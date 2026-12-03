# PC-Free isolated lightweight test launcher for Windows.
# Requires GitHub CLI (gh), authenticated with Codespaces scope, and mstsc.exe.
$ErrorActionPreference = "Stop"
$Codespace = "effective-robot-96xx596475vg37w4q"
$WebRemotePort = 18006
$WebLocalPort = 8807
$RdpRemotePort = 13389
$RdpLocalPort = 13389
$LogDir = Join-Path $env:LOCALAPPDATA "PC-Free-Test"

function Fail([string]$Message) {
    Write-Host "PC-Free Test: $Message" -ForegroundColor Red
    Read-Host "Press Enter to close"
    exit 1
}
function Test-LocalPort([int]$Port) {
    $client = [System.Net.Sockets.TcpClient]::new()
    try {
        $result = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        if (-not $result.AsyncWaitHandle.WaitOne(1000)) { return $false }
        $client.EndConnect($result)
        return $true
    } catch { return $false } finally { $client.Dispose() }
}
function Stop-OldPcFreeTunnels() {
    # Only stop gh.exe processes forwarding this exact Codespace's PC-Free ports.
    # This runs only when the Codespace was not Available at launcher start.
    $expected = @(
        "codespace ports forward 18006:$WebLocalPort",
        "codespace ports forward 13389:$RdpLocalPort"
    )
    $ghProcesses = Get-CimInstance Win32_Process -Filter "Name = 'gh.exe'" -ErrorAction SilentlyContinue
    foreach ($item in $ghProcesses) {
        $line = [string]$item.CommandLine
        if ($line -and $line.Contains($Codespace) -and
            ($expected | Where-Object { $line.Contains($_) })) {
            Write-Host "Closing an old PC-Free tunnel process (PID $($item.ProcessId))..." -ForegroundColor Yellow
            Stop-Process -Id $item.ProcessId -Force -ErrorAction SilentlyContinue
        }
    }
    Start-Sleep -Seconds 1
}
function Start-PortTunnel([int]$RemotePort, [int]$LocalPort, [string]$Name) {
    $listener = Get-NetTCPConnection -LocalPort $LocalPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($listener) {
        $owner = Get-Process -Id $listener.OwningProcess -ErrorAction SilentlyContinue
        if (-not $owner -or $owner.ProcessName -ne "gh") {
            Fail "Local port $LocalPort is already used by another application. Close it and retry."
        }
        Write-Host "$Name tunnel already has a local listener on port $LocalPort." -ForegroundColor DarkGray
        return $null
    }
    $ghPath = (Get-Command gh).Source
    $outLog = Join-Path $LogDir "$Name-tunnel.log"
    $errLog = Join-Path $LogDir "$Name-tunnel-error.log"
    $process = Start-Process -FilePath $ghPath -ArgumentList @("codespace", "ports", "forward", "$($RemotePort):$LocalPort", "-c", $Codespace) -WindowStyle Hidden -PassThru -RedirectStandardOutput $outLog -RedirectStandardError $errLog
    for ($i = 0; $i -lt 45; $i++) {
        if (Test-LocalPort $LocalPort) { return $process }
        if ($process.HasExited) { break }
        Start-Sleep -Seconds 1
    }
    Fail "$Name tunnel did not start. Check $outLog and $errLog"
}

Write-Host "PC-Free Test - One-click Windows connection" -ForegroundColor Cyan
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Fail "GitHub CLI is not installed. Install it from https://cli.github.com/" }
if (-not (Get-Command mstsc.exe -ErrorAction SilentlyContinue)) { Fail "Microsoft Remote Desktop (mstsc.exe) was not found on this computer." }
& gh auth status *> $null
if ($LASTEXITCODE -ne 0) { Fail "GitHub CLI is not authenticated. Run 'gh auth login' and 'gh auth refresh -s codespace'." }
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

Write-Host "[1/5] Checking Codespace..." -ForegroundColor Cyan
$state = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
if ($LASTEXITCODE -ne 0) { Fail "Cannot read Codespace status. Check GitHub authentication and Codespaces access." }
$state = "$state".Trim()
if ($state -ne "Available") {
    Stop-OldPcFreeTunnels
    Write-Host "Starting Codespace (current state: $state)..." -ForegroundColor Yellow
    & gh api -X POST "user/codespaces/$Codespace/start" *> $null
    if ($LASTEXITCODE -ne 0) {
        $check = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
        if ($LASTEXITCODE -ne 0 -or "$check".Trim() -notin @("Available", "Starting", "Queued", "Provisioning")) {
            Fail "GitHub could not start the Codespace. Check Codespaces access and billing."
        }
    }
}
$ready = $false
for ($i = 0; $i -lt 180; $i++) {
    $state = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
    if ($LASTEXITCODE -eq 0 -and "$state".Trim() -eq "Available") { $ready = $true; break }
    Start-Sleep -Seconds 5
}
if (-not $ready) { Fail "Codespace did not become available within 15 minutes." }

Write-Host "[2/6] Updating test scripts from reduce-disk-usage..." -ForegroundColor Cyan
& gh codespace ssh -c $Codespace -- "cd /workspaces/PC-Free && git pull --ff-only origin reduce-disk-usage"
if ($LASTEXITCODE -ne 0) { Fail "Could not update the test workspace. Existing Windows data was not changed." }

Write-Host "[3/6] Starting Windows from its existing test disk..." -ForegroundColor Cyan
& gh codespace ssh -c $Codespace -- bash /workspaces/PC-Free/scripts/start-test.sh
if ($LASTEXITCODE -ne 0) { Fail "Windows startup command failed. The existing test disk was not intentionally deleted. Review the error above." }

Write-Host "[4/6] Opening the test Windows web viewer and waiting for Windows to finish booting..." -ForegroundColor Cyan
$null = Start-PortTunnel -RemotePort $WebRemotePort -LocalPort $WebLocalPort -Name "web"
$webReady = $false
for ($i = 0; $i -lt 60; $i++) {
    try {
        $response = Invoke-WebRequest -Uri "http://127.0.0.1:$WebLocalPort/" -UseBasicParsing -TimeoutSec 4
        if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 400) { $webReady = $true; break }
    } catch {}
    Start-Sleep -Seconds 2
}
if (-not $webReady) { Fail "Windows web viewer did not respond on port $WebLocalPort." }
Start-Process "http://127.0.0.1:$WebLocalPort/"
Write-Host "Web viewer opened. Waiting for the guest RDP service to become reachable..." -ForegroundColor Yellow
Write-Host "Keep this launcher and the web viewer open. This can take several minutes." -ForegroundColor Yellow

$RemoteWait = @'
python3 - <<'PY'
import socket
import time

# RDP X.224 Connection Request with an RDP Negotiation Request.
request = bytes.fromhex("030000130ee000000000000100080003000000")
deadline = time.monotonic() + 600
last_error = "no RDP negotiation response"

while time.monotonic() < deadline:
    try:
        with socket.create_connection(("127.0.0.1", 13389), timeout=4) as sock:
            sock.settimeout(4)
            sock.sendall(request)
            response = sock.recv(64)
            # A real RDP X.224 Connection Confirm includes a negotiation
            # response (type 0x02) or an explicit negotiation failure (0x03).
            if (len(response) >= 19 and response[0:2] == b"\x03\x00"
                    and response[5] == 0xD0 and response[11] in (0x02, 0x03)):
                if response[11] == 0x02:
                    print("Windows RDP completed its X.224 negotiation and is ready.")
                    raise SystemExit(0)
                last_error = "RDP returned a negotiation failure"
            else:
                last_error = "TCP connected, but the response was not a complete RDP negotiation"
    except (OSError, TimeoutError) as exc:
        last_error = str(exc)
    time.sleep(5)

print("Timed out waiting for a valid RDP negotiation:", last_error)
raise SystemExit(1)
PY
'@
$RemoteWait | & gh codespace ssh -c $Codespace -- bash
if ($LASTEXITCODE -ne 0) { Fail "Windows did not make its RDP service ready within 10 minutes. The web viewer is still available at http://127.0.0.1:$WebLocalPort/ . Check its screen before retrying." }

Write-Host "[5/6] Establishing secure test RDP tunnel..." -ForegroundColor Cyan
$null = Start-PortTunnel -RemotePort $RdpRemotePort -LocalPort $RdpLocalPort -Name "rdp"
if (-not (Test-LocalPort $RdpLocalPort)) { Fail "The local RDP tunnel is not accepting connections on port $RdpLocalPort." }

Write-Host "[6/6] Opening Microsoft Remote Desktop..." -ForegroundColor Green
Start-Process -FilePath "mstsc.exe" -ArgumentList "/v:127.0.0.1:$RdpLocalPort"
Write-Host "Connection launched. Keep the GitHub CLI tunnel running in the background." -ForegroundColor Green
Write-Host "On the first RDP login, you may need to enter the Windows guest credentials and accept the certificate prompt."
Start-Sleep -Seconds 3
