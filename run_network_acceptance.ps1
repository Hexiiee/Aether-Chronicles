# Phase 6 acceptance gate runner (Windows PowerShell 5.1 compatible).
# Launches the host and client as two SEPARATE Godot processes on loopback,
# then checks BOTH printed "NETWORK VERIFIED". Exits 0 only if both pass.
#
# Usage:  powershell -ExecutionPolicy Bypass -File run_network_acceptance.ps1

# Auto-detect the Godot binary; fall back to the known install location.
$godot = if (Test-Path "C:\godot\godot.exe.exe") { "C:\godot\godot.exe.exe" } else { "C:\Users\joshu\OneDrive\Desktop\Godot game\godot.exe.exe" }
$project = $PSScriptRoot
$port = if ($env:NET_PORT) { $env:NET_PORT } else { "19140" }
$test = "res://tests/test_network_foundation.gd"
$tmp = $env:TEMP
$hostOut = Join-Path $tmp "net_host.txt"
$clientOut = Join-Path $tmp "net_client.txt"

function Run-Role($role, $out) {
	$redirect = " > `"$out`" 2>&1"
	$args2 = "--headless --path `"$project`" --script `"$test`""
	# Windows PowerShell 5.1 has no Start-Process -Environment, so inject vars via cmd.
	$cmd = "set `"ROLE=$role`" && set `"NET_PORT=$port`" && `"$godot`" $args2$redirect"
	Start-Process -FilePath cmd -ArgumentList "/c", $cmd -NoNewWindow -PassThru
}

# Start host, give it a moment to bind, then start client.
$h = Run-Role "host" $hostOut
Start-Sleep -Seconds 1
$c = Run-Role "client" $clientOut

# Wait for both processes to exit (each quits after verifying).
$timeout = 40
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

$hostOk = $hostLog -match "NETWORK VERIFIED"
$clientOk = $clientLog -match "NETWORK VERIFIED"

if ($hostOk -and $clientOk) {
	Write-Host "ACCEPTANCE: PASS - both processes printed NETWORK VERIFIED with matching member lists and counters on loopback."
	exit 0
} else {
	Write-Host "ACCEPTANCE: FAIL - host_ok=$hostOk client_ok=$clientOk"
	exit 1
}
