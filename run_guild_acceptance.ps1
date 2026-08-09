# Section 21.3 Guild acceptance gate (Windows PowerShell 5.1).
#
# Two SEPARATE Godot processes on loopback must BOTH print "GUILD VERIFIED"
# and exit 0. Shared mechanics live in tools/gate_lib.ps1.
#
# GUILD_PERSIST=false keeps the gate from writing to the player's real guild
# save file.
#
# Usage: powershell -ExecutionPolicy Bypass -File run_guild_acceptance.ps1

. (Join-Path $PSScriptRoot "tools\gate_lib.ps1")

exit (Invoke-P2PGate `
	-Name "guild" `
	-ProjectPath $PSScriptRoot `
	-TestScript "res://tests/test_guild_acceptance.gd" `
	-Token "GUILD VERIFIED" `
	-PreferredPort 19143 `
	-TimeoutSeconds 40 `
	-ExtraEnv @{ GUILD_PERSIST = "false" } `
	-PassDetail "both processes converged their guild views over RPC with no resync loop")
