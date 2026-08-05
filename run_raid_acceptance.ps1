# Section 21.1 acceptance gate runner (Windows PowerShell 5.1 compatible).
# Launches the host (player A) and client (player B) as two SEPARATE Godot
# processes on loopback, then checks BOTH printed "RAID VERIFIED" with matching
# phase transitions / weakness rotation / reward distribution. Exits 0 only if
# both pass.
#
# Usage:  powershell -ExecutionPolicy Bypass -File run_raid_acceptance.ps1

$godot = "C:\Users\joshu\OneDrive\Desktop\Godot game\godot.exe.exe"
$project = $PSScriptRoot
$port = if ($env:NET_PORT) { $env:NET_PORT } else { "19142" }
$test = "res://tests/test_aether_warden_raid.gd"
$tmp = $env:TEMP
$hostOut = Join-Path $tmp "aether_raid_host.txt"
$clientOut = Join-Path $tmp "aether_raid_client.txt"

function Run-Role($role, $out) {
	$redirect = " > `"$out`" 2>&1"
	$args2 = "--headless --path `"$project`" --script `"$test`""
	$cmd = "set `"ROLE=$role`" && set `"NET_PORT=$port`" && `"$godot`" $args2$redirect"
	Start-Process -FilePath cmd -ArgumentList "/c", $cmd -NoNewWindow -PassThru
}

$h = Run-Role "host" $hostOut
Start-Sleep -Seconds 1
$c = Run-Role "client" $clientOut

$timeout = 60
$elapsed = 0
while ($elapsed -lt $timeout) {
	Start-Sleep -Seconds 1
	$elapsed++
	$hDone = (Get-Process -Id $h.Id -ErrorAction SilentlyContinue) -eq $null
	$cDone = (Get-Process -Id $c.Id -ErrorAction SilentlyContinue) -eq $null
	if ($hDone -and $cDone) { break }
}

$hostLog = if (Test-Path $hostOut) { Get-Content $hostOut -Raw } else { "(no output)" }
$clientLog = if (Test-Path $clientOut) { Get-Content $clientOut -Raw } else { "(no output)" }

Write-Host "================ HOST OUTPUT ================"
Write-Host $hostLog
Write-Host "================ CLIENT OUTPUT =============="
Write-Host $clientLog

$hostOk = $hostLog -match "RAID VERIFIED"
$clientOk = $clientLog -match "RAID VERIFIED"

if ($hostOk -and $clientOk) {
	Write-Host "ACCEPTANCE: PASS - both instances printed RAID VERIFIED with matching phase transitions, weakness rotation, and reward distribution over loopback."
	exit 0
} else {
	Write-Host "ACCEPTANCE: FAIL - host_ok=$hostOk client_ok=$clientOk"
	exit 1
}
