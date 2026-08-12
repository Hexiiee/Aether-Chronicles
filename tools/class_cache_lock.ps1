# Freeze Godot's per-project class/uid cache so concurrent test boots and the
# live editor's background import cannot truncate it mid-read -- the root cause
# of intermittent "class not found" / "Cannot open" SCRIPT ERRORs in headless
# runs.
#
# WHY THIS IS NEEDED
# ------------------
# Godot's `global_script_class_cache.cfg` (the `class_name` registry) and
# `uid_cache.bin` (script UID -> path map) live in `<project>/.godot/`. The
# editor rewrites them during background import, and a headless test process
# reads them at boot to resolve global classes / script UIDs. When a test boots
# while the editor (or another Godot process) is mid-write, the test reads a
# TRUNCATED cache -> a class/UID fails to resolve -> a flaky SCRIPT ERROR that
# disappears on the next run. This is non-deterministic and is exactly what made
# "green" unreproducible.
#
# We regenerate the cache ONCE (the editor's import pass, or a prior clean run)
# and then mark the two files READ-ONLY for the whole test run. Godot headless
# does not persist these files (verified: a headless --quit run leaves their
# timestamps untouched), so freezing them is safe -- the in-memory registry is
# still built from the frozen, complete cache, and no process can corrupt it.
#
# USAGE
# -----
#   . "$PSScriptRoot/class_cache_lock.ps1"        # dot-source (defines functions)
#   Lock-ClassCache -ProjectPath $project         # freeze + backup (call once)
#   try { ... run every suite / gate ... }
#   finally { Unlock-ClassCache }                 # restore good cache + unlock
#
# State is carried in environment variables (not $script: vars) so the pair
# works correctly no matter how the functions are dot-sourced / nested.

function Lock-ClassCache {
	param([Parameter(Mandatory = $true)][string]$ProjectPath)

	$godotDir = Join-Path $ProjectPath ".godot"
	if (-not (Test-Path -LiteralPath $godotDir)) { return }

	$candidates = @("global_script_class_cache.cfg", "uid_cache.bin")
	$files = @()
	foreach ($c in $candidates) {
		$fp = Join-Path $godotDir $c
		if (Test-Path -LiteralPath $fp) { $files += $fp }
	}
	if ($files.Count -eq 0) { return }

	# Back up the known-good cache FIRST, so even if something held a write
	# handle open before we locked, we can restore a complete file at the end.
	$backupDir = Join-Path ([System.IO.Path]::GetTempPath()) ("aetherial_cache_bak_" + [guid]::NewGuid().ToString("N").Substring(0, 8))
	New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
	foreach ($fp in $files) {
		Copy-Item -LiteralPath $fp -Destination (Join-Path $backupDir (Split-Path $fp -Leaf)) -Force
	}

	# Sanity check: a zero-byte or missing cache is the corrupt state we are
	# trying to prevent. Warn loudly instead of silently shipping a broken run.
	foreach ($fp in $files) {
		$item = Get-Item -LiteralPath $fp
		if ($item.Length -eq 0) {
			Write-Warning ("Class cache '$fp' is 0 bytes -- regenerate it via an editor import before running the harness.")
		}
	}

	# Freeze: mark read-only so no process (test boot or editor import) can
	# truncate it for the duration of the run.
	foreach ($fp in $files) {
		$item = Get-Item -LiteralPath $fp
		$item.Attributes = $item.Attributes -bor [System.IO.FileAttributes]::ReadOnly
	}

	# Carry state in env vars (scope-safe across dot-sourcing / nesting).
	$env:__CCC_FILES = $files -join "|"
	$env:__CCC_BACKUP = $backupDir
	Write-Host ("[class-cache] frozen read-only: " + ($files -join ", "))
}

function Unlock-ClassCache {
	if (-not $env:__CCC_FILES) { return }

	$files = $env:__CCC_FILES -split "\|"
	$backupDir = $env:__CCC_BACKUP

	if ($backupDir -and (Test-Path -LiteralPath $backupDir)) {
		foreach ($fp in $files) {
			$bak = Join-Path $backupDir (Split-Path $fp -Leaf)
			if (Test-Path -LiteralPath $bak) {
				# Clear read-only before overwriting, then restore the good copy.
				$item = Get-Item -LiteralPath $fp
				$item.Attributes = $item.Attributes -band -bnot [System.IO.FileAttributes]::ReadOnly
				Copy-Item -LiteralPath $bak -Destination $fp -Force
			}
		}
		Remove-Item -LiteralPath $backupDir -Recurse -Force -ErrorAction SilentlyContinue
	} else {
		foreach ($fp in $files) {
			$item = Get-Item -LiteralPath $fp
			$item.Attributes = $item.Attributes -band -bnot [System.IO.FileAttributes]::ReadOnly
		}
	}

	Remove-Item Env:__CCC_FILES -ErrorAction SilentlyContinue
	Remove-Item Env:__CCC_BACKUP -ErrorAction SilentlyContinue
	Write-Host ("[class-cache] restored + unlocked: " + ($files -join ", "))
}
