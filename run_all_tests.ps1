# Run every standalone (non peer-to-peer) test suite headless and summarize.
#
# HARNESS DISPATCH (see _live_count_runner.gd header). There are three kinds of
# suite in tests/*.gd and they are NOT interchangeable:
#
#   STYLE A - exposes `static func run_all_tests()`. Run as a SCENE through
#             _live_count_runner.tscn so project.godot autoloads (GameManager,
#             AccessibilityManager, ...) are instantiated exactly as in a real
#             launch. The runner prints `LIVECOUNT <suite> passed=N failed=N`.
#             Suites that `extends Node` (no MainLoop) will HANG FOREVER under
#             --script, which is why this dispatch exists.
#
#   STYLE B - `extends SceneTree`, self-runs from _init() -> _run_tests(), and
#             has no run_all_tests(). Must be run with --script. Prints
#             `Passed: N | Failed: N`.
#
#   P2P     - two coordinated processes; skipped here, see the run_*.ps1 gates.
#
# Classification is done by INSPECTING each file, not by a hardcoded list, so
# newly added suites are picked up automatically.
#
# Usage: powershell -ExecutionPolicy Bypass -File run_all_tests.ps1

$godot = if (Test-Path "C:\Godot\godot.exe.exe") { "C:\Godot\godot.exe.exe" } else { "C:\Users\joshu\OneDrive\Desktop\Godot game\godot.exe.exe" }
$project = $PSScriptRoot

# HERMETIC CLASS CACHE: freeze Godot's global_script_class_cache.cfg and
# uid_cache.bin read-only for the whole run so the live editor's background
# import (and any concurrent test boot) cannot truncate them mid-read -- the
# root cause of flaky "class not found" SCRIPT ERRORs. See
# tools/class_cache_lock.ps1 for the full rationale. Restored in the finally
# block below so the editor can resume normal imports afterwards.
. "$PSScriptRoot\tools\class_cache_lock.ps1"
Lock-ClassCache -ProjectPath $project
$logdir = Join-Path $env:TEMP "aetherial_tests"
Remove-Item -Path $logdir -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $logdir | Out-Null

# Peer-to-peer acceptance gates need two coordinated processes (see repo .ps1 runners).
$skip = @("aether_warden_raid", "bond_acceptance", "guild_acceptance", "network_foundation", "resonance_squad")

# Per-suite wall-clock ceiling. The in-engine watchdog is 45s; this is the
# outer backstop so one wedged suite cannot stall the whole run.
$perSuiteTimeout = 300

$results = @()
$totalPassed = 0
$totalFailed = 0

function Invoke-WithTimeout($exe, $argList, $envVars, $outFile, $timeoutSec) {
	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = $exe
	$psi.Arguments = $argList
	$psi.UseShellExecute = $false
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	foreach ($k in $envVars.Keys) { $psi.EnvironmentVariables[$k] = $envVars[$k] }

	$p = New-Object System.Diagnostics.Process
	$p.StartInfo = $psi
	$null = $p.Start()
	$stdout = $p.StandardOutput.ReadToEndAsync()
	$stderr = $p.StandardError.ReadToEndAsync()

	if (-not $p.WaitForExit($timeoutSec * 1000)) {
		try { $p.Kill($true) } catch { }
		"TIMEOUT after ${timeoutSec}s" | Out-File -FilePath $outFile -Encoding utf8
		return "TIMEOUT"
	}
	($stdout.Result + "`n" + $stderr.Result) | Out-File -FilePath $outFile -Encoding utf8
	return "DONE"
}

try {
Write-Host ""
Write-Host ("{0,-38} {1,-8} {2,7} {3,7}  {4}" -f "SUITE", "HARNESS", "PASSED", "FAILED", "STATUS")
Write-Host ("-" * 82)

foreach ($t in Get-ChildItem "$project\tests\test_*.gd" | Sort-Object Name) {
	$base = $t.BaseName
	$skipIt = $false
	foreach ($s in $skip) { if ($base -like "*$s*") { $skipIt = $true } }
	if ($skipIt) { continue }

	$src = Get-Content $t.FullName -Raw
	# Classification (see _live_count_runner.gd header for the two-style model):
	#   * A suite exposing `static func run_all_tests` is a Style-A suite driven by
	#     the _live_count_runner SCENE harness (autoloads registered). The runner
	#     calls S.run_all_tests() directly. This is the common case
	#     (test_ui_gating, test_discovery_event_flow, test_movement_abilities, ...).
	#   * A suite that `extends SceneTree` with NO run_all_tests self-runs from its
	#     own _init() and must be launched with --script, where the suite's
	#     SceneTree IS the main loop (test_save_load_roundtrip).
	#   * test_stonewarren_hub is a hybrid: it `extends SceneTree` AND has
	#     run_all_tests(), but its run_all_tests() is async (the D3 ceremony test
	#     awaits frames so a HeroCardView's `await ready` resolves). The scene
	#     runner cannot drive a static async coroutine, so it must run via --script
	#     where the suite's own SceneTree drives it. List such hybrids explicitly.
	$hasRunAll = $src -match 'static func run_all_tests'
	# test_stonewarren_hub has `run_all_tests` but it is a non-static async coroutine
	# (uses `await` for D3 ceremony frame), so it must run via --script where the
	# SceneTree main loop is live and deferred/awaited calls resolve correctly.
	# test_moplet_feet_slot is likewise `extends SceneTree` with an async
	# run_all_tests(); dispatched through the scene harness it is never awaited and
	# trips the 45s watchdog, so run it via --script where its _init drives the
	# coroutine to completion.
	$scriptStyleExceptions = @("test_stonewarren_hub", "test_moplet_feet_slot", "test_codex_coverage", "test_protagonist_gear", "test_wall_delve_climb", "test_unified_save_load", "test_aetherfall")
	$useScript = (-not $hasRunAll) -or ($scriptStyleExceptions -contains $base)
	$out = Join-Path $logdir ($base + ".txt")

	if (-not $useScript) {
		$harness = "scene"
		$rc = Invoke-WithTimeout $godot ("--headless --path `"$project`" res://_live_count_runner.tscn") @{ "LIVE_TARGET" = $base } $out $perSuiteTimeout
	} else {
		$harness = "script"
		$rc = Invoke-WithTimeout $godot ("--headless --path `"$project`" --script res://tests/$($t.Name)") @{} $out $perSuiteTimeout
	}

	$txt = Get-Content $out -Raw -ErrorAction SilentlyContinue
	$passed = $null
	$failed = $null
	$status = "UNKNOWN"

	if ($rc -eq "TIMEOUT") {
		$status = "TIMEOUT"
	} elseif ($txt -match 'LIVECOUNT\s+\S+\s+passed=(\d+)\s+failed=(\d+)') {
		$passed = [int]$matches[1]; $failed = [int]$matches[2]
		$status = if ($failed -eq 0) { "PASS" } else { "FAIL" }
	} elseif ($txt -match 'Passed:\s*(\d+)\s*\|\s*Failed:\s*(\d+)') {
		$passed = [int]$matches[1]; $failed = [int]$matches[2]
		$status = if ($failed -eq 0) { "PASS" } else { "FAIL" }
	} elseif ($txt -match 'MODEL SKIN CONTRACT:\s*(\d+)\s+Passed,\s*(\d+)\s+Failed') {
		$passed = [int]$matches[1]; $failed = [int]$matches[2]
		$status = if ($failed -eq 0) { "PASS" } else { "FAIL" }
	} elseif ($txt -match 'RESULT:\s*(\d+)\s+passed,\s*(\d+)\s+failed') {
		$passed = [int]$matches[1]; $failed = [int]$matches[2]
		$status = if ($failed -eq 0) { "PASS" } else { "FAIL" }
	} elseif ($txt -match 'WATCHDOG') {
		$status = "WATCHDOG"
	} elseif ($txt -match 'SCRIPT ERROR') {
		$status = "ERROR"
	}

	# A suite that emitted a result line but executed ZERO assertions is not a
	# pass — it almost always means every test aborted early (e.g. a stale
	# get_node() path returning null). Never score 0/0 as PASS; flag it loudly.
	if ($null -ne $passed -and ($passed + $failed) -eq 0) {
		$status = "FAIL(0 ASSERTS)"
	}

	if ($null -ne $passed) { $totalPassed += $passed; $totalFailed += $failed }

	$pStr = if ($null -ne $passed) { $passed } else { "-" }
	$fStr = if ($null -ne $failed) { $failed } else { "-" }
	Write-Host ("{0,-38} {1,-8} {2,7} {3,7}  {4}" -f $base, $harness, $pStr, $fStr, $status)

	$results += [pscustomobject]@{ Suite = $base; Harness = $harness; Passed = $passed; Failed = $failed; Status = $status }
}

Write-Host ("-" * 82)
$suiteCount = $results.Count
# @(...) is required: a Where-Object matching exactly ONE object returns a bare
# PSCustomObject whose .Count is $null, not 1. Here that direction only
# over-reports failures (badCount would jump to $suiteCount), but the same
# pattern silently produced a FALSE GREEN in run_all_acceptance_gates.ps1.
$okCount = @($results | Where-Object { $_.Status -eq "PASS" }).Count
$badCount = $suiteCount - $okCount
Write-Host ("{0,-38} {1,-8} {2,7} {3,7}  {4}" -f "TOTAL ($suiteCount suites)", "", $totalPassed, $totalFailed, "$okCount pass / $badCount not-pass")
Write-Host ""
if ($badCount -gt 0) {
	Write-Host "NOT PASSING:"
	$results | Where-Object { $_.Status -ne "PASS" } | ForEach-Object { Write-Host ("  {0,-38} {1}" -f $_.Suite, $_.Status) }
	Write-Host ""
}
Write-Host "Peer-to-peer gates NOT run here (use the dedicated runners):"
Write-Host "  run_network_acceptance.ps1  run_resonance_squad_acceptance.ps1  run_raid_acceptance.ps1"
Write-Host "  run_guild_acceptance.ps1    run_bond_acceptance.ps1"
Write-Host "Logs: $logdir"
} finally {
	# Always thaw the class cache so the editor can resume normal imports and
	# the frozen read-only files do not leak into later work. Restoring the
	# backed-up good copy also heals any partial write the editor may have
	# started before we locked.
	Unlock-ClassCache
}

if ($badCount -gt 0) { exit 1 } else { exit 0 }
