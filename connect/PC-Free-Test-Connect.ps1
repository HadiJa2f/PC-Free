# One-click launcher for the isolated lightweight Codespace test.
$ErrorActionPreference = "Stop"
$Codespace = "stunning-space-barnacle-qvxx4qvg76v52xpgj"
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
        $client.Connect("127.0.0.1", $Port)
        return $true
    } catch { return $false } finally { $client.Dispose() }
}
function Start-Tunnel([int]$Remote, [int]$Local, [string]$Name) {
    $existing = Get-NetTCPConnection -LocalPort $Local -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) {
        $proc = Get-CimInstance Win32_Process -Filter "ProcessId = $($existing.OwningProcess)" -ErrorAction SilentlyContinue
        $expectedForward = "$($Remote):$($Local)"
        if ($proc -and $proc.Name -eq "gh.exe" -and $proc.CommandLine -and
            $proc.CommandLine.Contains($Codespace) -and
            $proc.CommandLine.Contains($expectedForward)) {
            Write-Host "$Name tunnel is already active." -ForegroundColor DarkGray
            return
        }
        Fail "Local port $Local is already occupied. Close the other application/tunnel and retry."
    }
    $gh = (Get-Command gh -ErrorAction Stop).Source
    $out = Join-Path $LogDir "$Name-tunnel.log"
    $err = Join-Path $LogDir "$Name-tunnel-error.log"
    $p = Start-Process -FilePath $gh -ArgumentList @("codespace","ports","forward","$($Remote):$($Local)","-c",$Codespace) -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    for ($i=0; $i -lt 45; $i++) {
        if (Test-LocalPort $Local) { return }
        if ($p.HasExited) { break }
        Start-Sleep -Seconds 1
    }
    Fail "$Name tunnel did not start. See $out and $err"
}

Write-Host "PC-Free Test - One-click Windows connection" -ForegroundColor Cyan
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Fail "GitHub CLI (gh) is not installed." }
if (-not (Get-Command mstsc.exe -ErrorAction SilentlyContinue)) { Fail "Microsoft Remote Desktop (mstsc.exe) was not found." }
& gh auth status *> $null
if ($LASTEXITCODE -ne 0) { Fail "GitHub CLI is not authenticated. Run gh auth login and gh auth refresh -s codespace." }
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

Write-Host "[1/5] Checking and starting the test Codespace..." -ForegroundColor Cyan
$state = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
if ($LASTEXITCODE -ne 0) { Fail "Cannot read test Codespace status. Check GitHub authentication." }
if ("$state".Trim() -ne "Available") {
    & gh api -X POST "user/codespaces/$Codespace/start" *> $null
    if ($LASTEXITCODE -ne 0) {
        $check = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
        if ($LASTEXITCODE -ne 0 -or "$check".Trim() -notin @("Available","Starting","Queued","Provisioning")) {
            Fail "GitHub could not start the test Codespace."
        }
    }
}
$ready = $false
for ($i=0; $i -lt 180; $i++) {
    $state = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
    if ($LASTEXITCODE -eq 0 -and "$state".Trim() -eq "Available") { $ready=$true; break }
    Start-Sleep -Seconds 5
}
if (-not $ready) { Fail "Test Codespace did not become available within 15 minutes." }

Write-Host "[2/6] Updating the test workspace scripts..." -ForegroundColor Cyan
& gh codespace ssh -c $Codespace -- bash -lc "cd /workspaces/PC-Free && git pull --ff-only origin reduce-disk-usage"
if ($LASTEXITCODE -ne 0) { Fail "Could not update the test workspace from branch reduce-disk-usage." }

Write-Host "[3/6] Starting Windows from its existing test disk..." -ForegroundColor Cyan
& gh codespace ssh -c $Codespace -- bash /workspaces/PC-Free/scripts/start-test.sh
if ($LASTEXITCODE -ne 0) { Fail "Windows startup/RDP readiness check failed. The script does not delete the disk." }

Write-Host "[4/6] Opening the private web viewer tunnel..." -ForegroundColor Cyan
Start-Tunnel -Remote $WebRemotePort -Local $WebLocalPort -Name "web"
Start-Process "http://127.0.0.1:$WebLocalPort/"

Write-Host "[5/6] Opening the private RDP tunnel..." -ForegroundColor Cyan
Start-Tunnel -Remote $RdpRemotePort -Local $RdpLocalPort -Name "rdp"
if (-not (Test-LocalPort $RdpLocalPort)) { Fail "RDP tunnel is not listening on local port $RdpLocalPort." }

Write-Host "[6/6] Launching Microsoft Remote Desktop..." -ForegroundColor Green
Start-Process -FilePath "mstsc.exe" -ArgumentList "/v:127.0.0.1:$RdpLocalPort"
Write-Host "Use Windows account Free-PC. The password is the one set inside the Windows guest." -ForegroundColor Green
Write-Host "Keep the launcher/tunnel processes running while using RDP."
Start-Sleep -Seconds 3
