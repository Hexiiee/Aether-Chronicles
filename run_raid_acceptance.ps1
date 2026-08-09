# Section 21.1 Aether Wardens raid acceptance gate (Windows PowerShell 5.1).
#
# Two SEPARATE Godot processes on loopback must BOTH print "RAID VERIFIED"
# and exit 0. Shared mechanics live in tools/gate_lib.ps1.
#
# Usage: powershell -ExecutionPolicy Bypass -File run_raid_acceptance.ps1

. (Join-Path $PSScriptRoot "tools\gate_lib.ps1")

exit (Invoke-P2PGate `
	-Name "raid" `
	-ProjectPath $PSScriptRoot `
	-TestScript "res://tests/test_aether_warden_raid.gd" `
	-Token "RAID VERIFIED" `
	-PreferredPort 19142 `
	-TimeoutSeconds 60 `
	-PassDetail "both instances printed RAID VERIFIED with matching phase transitions, weakness rotation, and reward distribution over loopback")
