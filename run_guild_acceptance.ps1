# Phase 6 (Section 21.3) guild acceptance gate runner (Windows PowerShell 5.1).
# Launches host + client as two SEPARATE Godot processes on loopback and checks
# BOTH print "GUILD VERIFIED". Exits 0 only if both converge. Persistence is
# disabled (GUILD_PERSIST=false) so the two processes don't clobber user://.
#
# Usage:  powershell -ExecutionPolicy Bypass -File run_guild_acceptance.ps1

$godot = "C:\Users\joshu\OneDrive\Desktop\Godot game\godot.exe.exe"
$project = $PSScriptRoot
$port = if ($env:NET_PORT) { $env:NET_PORT } else { "19141" }
$test = "res://tests/test_guild_acceptance.gd"
$tmp = $env:TEMP
$hostOut = Join-Path $tmp "guild_host.txt"
$clientOut = Join-Path $tmp "guild_client.txt"

function Run-Role($role, $out) {
	$redirect = " > `"$out`" 2>&1"
	$args2 = "--headless --path `"$project`" --script `"$test`""
	$cmd = "set `"ROLE=$role`" && set `"NET_PORT=$port`" && set `"GUILD_PERSIST=false`" && `"$godot`" $args2$redirect"
	Start-Process -FilePath cmd -ArgumentList "/c", $cmd -NoNewWindow -PassThru
}

$h = Run-Role "host" $hostOut
Start-Sleep -Seconds 1
$c = Run-Role "client" $clientOut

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

Write-Host "================ GUILD HOST OUTPUT ================"
Write-Host $hostLog
Write-Host "================ GUILD CLIENT OUTPUT =============="
Write-Host $clientLog

$hostOk = $hostLog -match "GUILD VERIFIED"
$clientOk = $clientLog -match "GUILD VERIFIED"

if ($hostOk -and $clientOk) {
	Write-Host "ACCEPTANCE: PASS - both processes converged their guild views over RPC with no resync loop."
	exit 0
} else {
	Write-Host "ACCEPTANCE: FAIL - host_ok=$hostOk client_ok=$clientOk"
	exit 1
}
