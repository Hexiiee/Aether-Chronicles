# Section 21.4 Bond acceptance gate (Windows PowerShell 5.1).
#
# Two SEPARATE Godot processes on loopback must BOTH print "BOND VERIFIED"
# and exit 0. Shared mechanics live in tools/gate_lib.ps1.
#
# BOND_PERSIST=false keeps the gate from writing to the player's real bond
# save file.
#
# Usage: powershell -ExecutionPolicy Bypass -File run_bond_acceptance.ps1

. (Join-Path $PSScriptRoot "tools\gate_lib.ps1")

exit (Invoke-P2PGate `
	-Name "bond" `
	-ProjectPath $PSScriptRoot `
	-TestScript "res://tests/test_bond_acceptance.gd" `
	-Token "BOND VERIFIED" `
	-PreferredPort 19144 `
	-TimeoutSeconds 50 `
	-ExtraEnv @{ BOND_PERSIST = "false" } `
	-PassDetail "both processes formed/leveled/persisted a bond over RPC with no resync loop")
