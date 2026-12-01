# PC-Free one-click launcher for Windows.
# Requires GitHub CLI (gh), authenticated with Codespaces scope, and mstsc.exe.
$ErrorActionPreference = "Stop"
$Codespace = "ominous-parakeet-6vpp5gv797r73r6r5"
$RemoteCommand = "cd /workspaces/PC-Free && bash scripts/start.sh"
$LocalPort = 3391
$LogDir = Join-Path $env:LOCALAPPDATA "PC-Free"
$TunnelLog = Join-Path $LogDir "rdp-tunnel.log"
$TunnelErrorLog = Join-Path $LogDir "rdp-tunnel-error.log"

function Fail([string]$Message) {
    Write-Host "PC-Free: $Message" -ForegroundColor Red
    Read-Host "Press Enter to close"
    exit 1
}
function Test-LocalPort([int]$Port) {
    $client = [System.Net.Sockets.TcpClient]::new()
    try {
        $result = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        if (-not $result.AsyncWaitHandle.WaitOne(700)) { return $false }
        $client.EndConnect($result)
        return $true
    } catch { return $false } finally { $client.Dispose() }
}

Write-Host "PC-Free - One-click Windows connection" -ForegroundColor Cyan
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Fail "GitHub CLI is not installed. Install it once from https://cli.github.com/"
}
if (-not (Get-Command mstsc.exe -ErrorAction SilentlyContinue)) {
    Fail "Microsoft Remote Desktop (mstsc.exe) was not found on this Windows computer."
}
& gh auth status *> $null
if ($LASTEXITCODE -ne 0) {
    Fail "GitHub CLI is not authenticated. Run 'gh auth login' once, then 'gh auth refresh -s codespace'."
}

Write-Host "[1/4] Checking Codespace..." -ForegroundColor Cyan
$state = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
if ($LASTEXITCODE -ne 0) {
    Fail "Cannot read Codespace status. Run 'gh auth refresh -s codespace' and confirm access to this Codespace."
}
$state = "$state".Trim()
if ($state -ne "Available") {
    Write-Host "Starting Codespace (current state: $state)..." -ForegroundColor Yellow
    & gh api -X POST "user/codespaces/$Codespace/start" *> $null
    if ($LASTEXITCODE -ne 0) {
        $check = & gh api "user/codespaces/$Codespace" --jq .state 2>$null
        if ($LASTEXITCODE -ne 0 -or "$check".Trim() -notin @("Available","Starting","Queued","Provisioning")) {
            Fail "GitHub could not start the Codespace. Check your Codespaces access and billing."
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

Write-Host "[2/4] Starting Windows from its existing persistent disk..." -ForegroundColor Cyan
& gh codespace ssh -c $Codespace -- bash -lc $RemoteCommand
if ($LASTEXITCODE -ne 0) {
    Fail "Windows startup failed. The existing disk was not intentionally deleted. Review the error above."
}

Write-Host "[3/4] Establishing secure RDP tunnel..." -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$listener = Get-NetTCPConnection -LocalPort $LocalPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($listener) {
    $owner = Get-Process -Id $listener.OwningProcess -ErrorAction SilentlyContinue
    if (-not $owner -or $owner.ProcessName -ne "gh") {
        Fail "Local port $LocalPort is already used by another application. Close that application and retry."
    }
} else {
    $ghPath = (Get-Command gh).Source
    $tunnel = Start-Process -FilePath $ghPath -ArgumentList @("codespace","ports","forward","3389:$LocalPort","-c",$Codespace) -WindowStyle Hidden -PassThru -RedirectStandardOutput $TunnelLog -RedirectStandardError $TunnelErrorLog
}
$portReady = $false
for ($i = 0; $i -lt 60; $i++) {
    if (Test-LocalPort $LocalPort) { $portReady = $true; break }
    if ($tunnel -and $tunnel.HasExited) { break }
    Start-Sleep -Seconds 1
}
if (-not $portReady) { Fail "Secure RDP tunnel did not become ready. See $TunnelLog" }

Write-Host "[4/4] Opening Microsoft Remote Desktop..." -ForegroundColor Green
Start-Process -FilePath "mstsc.exe" -ArgumentList "/v:127.0.0.1:$LocalPort"
Write-Host "Connection launched. Keep the tunnel process running in the background." -ForegroundColor Green
Write-Host "On the first RDP login, you may need to enter your Windows credentials and accept the certificate prompt."
Start-Sleep -Seconds 3
