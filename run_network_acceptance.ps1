# Phase 6 network acceptance gate (Windows PowerShell 5.1 compatible).
#
# Launches the host and client as two SEPARATE Godot processes on loopback and
# passes only when BOTH printed "NETWORK VERIFIED" *and* both exited 0.
#
# The mechanics (free-port allocation, host-bound readiness probe, process-tree
# cleanup, per-run log isolation, exit-code checking) live in tools/gate_lib.ps1
# and are shared by all five peer-to-peer gates. See that file for why each
# piece exists.
#
# Usage:  powershell -ExecutionPolicy Bypass -File run_network_acceptance.ps1
#         $env:NET_PORT = 19140   # optional; auto-falls back if that port is busy

. (Join-Path $PSScriptRoot "tools\gate_lib.ps1")

exit (Invoke-P2PGate `
	-Name "network" `
	-ProjectPath $PSScriptRoot `
	-TestScript "res://tests/test_network_foundation.gd" `
	-Token "NETWORK VERIFIED" `
	-PreferredPort 19140 `
	-TimeoutSeconds 40)
