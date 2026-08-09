# Section 21.2 Resonance Squad acceptance gate (Windows PowerShell 5.1).
#
# Two SEPARATE Godot processes on loopback must BOTH print "PARTY VERIFIED"
# and exit 0. Shared mechanics live in tools/gate_lib.ps1.
#
# Usage: powershell -ExecutionPolicy Bypass -File run_resonance_squad_acceptance.ps1

. (Join-Path $PSScriptRoot "tools\gate_lib.ps1")

exit (Invoke-P2PGate `
	-Name "resonance_squad" `
	-ProjectPath $PSScriptRoot `
	-TestScript "res://tests/test_resonance_squad.gd" `
	-Token "PARTY VERIFIED" `
	-PreferredPort 19141 `
	-TimeoutSeconds 40 `
	-PassDetail "both instances printed PARTY VERIFIED with matching cross-player resonance and reaction over loopback")
