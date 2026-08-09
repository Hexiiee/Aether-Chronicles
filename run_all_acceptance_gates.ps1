# Runs every two-process peer-to-peer acceptance gate in sequence and reports
# each gate's exit code + VERIFIED lines.
#
# Gates each allocate their own verified-free loopback UDP port at run time (see
# tools/gate_lib.ps1), so the old port collisions between resonance/guild and
# raid/bond no longer exist. They are still run SEQUENTIALLY to keep CPU
# contention from skewing the two-process handshakes.
#
# Usage: powershell -ExecutionPolicy Bypass -File run_all_acceptance_gates.ps1

$gates = @(
	@{ Name = "network";         Script = "run_network_acceptance.ps1";         Token = "NETWORK VERIFIED" },
	@{ Name = "resonance_squad"; Script = "run_resonance_squad_acceptance.ps1"; Token = "PARTY VERIFIED" },
	@{ Name = "raid";            Script = "run_raid_acceptance.ps1";            Token = "RAID VERIFIED" },
	@{ Name = "guild";           Script = "run_guild_acceptance.ps1";           Token = "GUILD VERIFIED" },
	@{ Name = "bond";            Script = "run_bond_acceptance.ps1";            Token = "BOND VERIFIED" }
)

$results = @()
foreach ($g in $gates) {
	Write-Host ""
	Write-Host ("##### GATE: {0}  ({1}) #####" -f $g.Name, $g.Script)
	$out = & powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $g.Script) 2>&1
	$code = $LASTEXITCODE
	$text = ($out | Out-String)

	# Count how many of the two processes printed the token.
	$tokenHits = ([regex]::Matches($text, [regex]::Escape($g.Token))).Count
	$acceptLine = ($text -split "`n" | Where-Object { $_ -match 'ACCEPTANCE:' } | Select-Object -First 1)
	if ($acceptLine) { Write-Host ("  " + $acceptLine.Trim()) }
	Write-Host ("  '{0}' occurrences: {1}   exit code: {2}" -f $g.Token, $tokenHits, $code)

	$results += [pscustomobject]@{
		Gate     = $g.Name
		Exit     = $code
		Verified = $tokenHits
		Ok       = ($code -eq 0)
	}
}

Write-Host ""
Write-Host "================ ACCEPTANCE GATE SUMMARY ================"
Write-Host ("{0,-18} {1,-6} {2,-10} {3}" -f "GATE", "EXIT", "VERIFIED", "RESULT")
foreach ($r in $results) {
	Write-Host ("{0,-18} {1,-6} {2,-10} {3}" -f $r.Gate, $r.Exit, $r.Verified, $(if ($r.Ok) { "PASS" } else { "FAIL" }))
}
# The @(...) wrapper is load-bearing. Without it, a Where-Object that matches
# exactly ONE object returns a bare PSCustomObject whose .Count evaluates to
# empty (not 1), so a single failing gate produced $failed = '' , printed
# "5/5 gates exited 0", and exited 0 -- reporting a false green. Only two or
# more simultaneous failures were ever detected.
$failed = @($results | Where-Object { -not $_.Ok }).Count
Write-Host ("{0}/{1} gates exited 0" -f ($results.Count - $failed), $results.Count)
if ($failed -gt 0) { exit 1 } else { exit 0 }
