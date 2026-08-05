# Section 21.2 acceptance gate runner (Windows PowerShell 5.1 compatible).
# Launches the host (player A) and client (player B) as two SEPARATE Godot
# processes on loopback, then checks BOTH printed "PARTY VERIFIED" with
# matching resonance + reaction results. Exits 0 only if both pass.
#
# Usage:  powershell -ExecutionPolicy Bypass -File run_resonance_squad_acceptance.ps1

$godot = "C:\Users\joshu\OneDrive\Desktop\Godot game\godot.exe.exe"
$project = $PSScriptRoot
$port = if ($env:NET_PORT) { $env:NET_PORT } else { "19141" }
$test = "res://tests/test_resonance_squad.gd"
$tmp = $env:TEMP
$hostOut = Join-Path $tmp "res_squad_host.txt"
$clientOut = Join-Path $tmp "res_squad_client.txt"

function Run-Role($role, $out) {
	$redirect = " > `"$out`" 2>&1"
	$args2 = "--headless --path `"$project`" --script `"$test`""
	$cmd = "set `"ROLE=$role`" && set `"NET_PORT=$port`" && `"$godot`" $args2$redirect"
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

Write-Host "================ HOST OUTPUT ================"
Write-Host $hostLog
Write-Host "================ CLIENT OUTPUT =============="
Write-Host $clientLog

$hostOk = $hostLog -match "PARTY VERIFIED"
$clientOk = $clientLog -match "PARTY VERIFIED"

if ($hostOk -and $clientOk) {
	Write-Host "ACCEPTANCE: PASS - both instances printed PARTY VERIFIED with matching cross-player resonance and reaction over loopback."
	exit 0
} else {
	Write-Host "ACCEPTANCE: FAIL - host_ok=$hostOk client_ok=$clientOk"
	exit 1
}
