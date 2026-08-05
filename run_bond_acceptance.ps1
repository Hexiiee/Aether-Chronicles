# Phase 6 (Section 21.4) bond acceptance gate runner (Windows PowerShell 5.1).
# Launches host + client as two SEPARATE Godot processes on loopback and checks
# BOTH print "BOND VERIFIED". Exits 0 only if both converge + survive reconnect.
# Persistence is disabled (BOND_PERSIST=false) so the two processes don't clobber user://.
#
# Usage:  powershell -ExecutionPolicy Bypass -File run_bond_acceptance.ps1

$godot = "C:\Users\joshu\OneDrive\Desktop\Godot game\godot.exe.exe"
$project = $PSScriptRoot
$port = if ($env:NET_PORT) { $env:NET_PORT } else { "19142" }
$test = "res://tests/test_bond_acceptance.gd"
$tmp = $env:TEMP
$hostOut = Join-Path $tmp "bond_host.txt"
$clientOut = Join-Path $tmp "bond_client.txt"

function Run-Role($role, $out) {
	$redirect = " > `"$out`" 2>&1"
	$args2 = "--headless --path `"$project`" --script `"$test`""
	$cmd = "set `"ROLE=$role`" && set `"NET_PORT=$port`" && set `"BOND_PERSIST=false`" && `"$godot`" $args2$redirect"
	Start-Process -FilePath cmd -ArgumentList "/c", $cmd -NoNewWindow -PassThru
}

$h = Run-Role "host" $hostOut
Start-Sleep -Seconds 1
$c = Run-Role "client" $clientOut

$timeout = 50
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

Write-Host "================ BOND HOST OUTPUT ================"
Write-Host $hostLog
Write-Host "================ BOND CLIENT OUTPUT =============="
Write-Host $clientLog

$hostOk = $hostLog -match "BOND VERIFIED"
$clientOk = $clientLog -match "BOND VERIFIED"

if ($hostOk -and $clientOk) {
	Write-Host "ACCEPTANCE: PASS - both processes formed/leveled/persisted a bond over RPC with no resync loop."
	exit 0
} else {
	Write-Host "ACCEPTANCE: FAIL - host_ok=$hostOk client_ok=$clientOk"
	exit 1
}
