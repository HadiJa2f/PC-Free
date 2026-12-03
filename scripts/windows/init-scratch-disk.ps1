# Runs INSIDE the Windows guest (as SYSTEM, at startup).
# Initializes and formats the disposable scratch disk as S: when Windows sees it as blank (RAW).
# The scratch disk lives under /tmp on the Codespace host and is recreated empty whenever /tmp
# is cleared, so this script must be safe to run at every boot.
#
# Safety rules built in:
#   - does nothing if S: already exists;
#   - does nothing unless exactly ONE disk is RAW (the system disk is never RAW).
$ErrorActionPreference = 'Stop'

if (Get-Volume -DriveLetter S -ErrorAction SilentlyContinue) { exit 0 }

$rawDisks = @(Get-Disk | Where-Object { $_.PartitionStyle -eq 'RAW' })
if ($rawDisks.Count -ne 1) { exit 0 }

$disk = $rawDisks[0]
if ($disk.IsOffline)  { Set-Disk -Number $disk.Number -IsOffline  $false }
if ($disk.IsReadOnly) { Set-Disk -Number $disk.Number -IsReadOnly $false }

Initialize-Disk -Number $disk.Number -PartitionStyle GPT
New-Partition -DiskNumber $disk.Number -UseMaximumSize -DriveLetter S |
    Format-Volume -FileSystem NTFS -NewFileSystemLabel 'Scratch' -Confirm:$false | Out-Null
