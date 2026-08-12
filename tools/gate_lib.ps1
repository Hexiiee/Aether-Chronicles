# Shared harness for the two-process peer-to-peer acceptance gates.
#
# Every gate (network / resonance_squad / raid / guild / bond) launches a host
# and a client as two SEPARATE Godot processes on loopback and passes only when
# BOTH print the gate's verification token. This library centralises the parts
# that were previously copy-pasted into each runner and were the source of the
# gate's intermittent failures:
#
#   1. HARDCODED PORTS. Every runner pinned one port (19140/19141/19142, with
#      resonance+guild sharing 19141 and raid+bond sharing 19142). ENet sets
#      SO_REUSEADDR, so create_server SUCCEEDS even when another socket already
#      holds the port -- Windows then delivers the datagrams to only one of the
#      sockets and the gate fails with no indication that the port was hijacked.
#      We now allocate a port verified free via an EXCLUSIVE bind probe, which
#      is the only probe that detects a co-bound SO_REUSEADDR squatter.
#   2. BLIND `Start-Sleep -Seconds 1` HANDSHAKE. Replaced with a real readiness
#      probe: we wait until the host has actually bound the UDP port.
#   3. NO STRAGGLER CLEANUP. On timeout the runners left the host/client (and
#      their Godot children) alive, holding the port and poisoning every later
#      run in a 20x sweep or an all-gates sequence. We now kill the process TREE.
#   4. SHARED LOG PATHS. All runs wrote to the same %TEMP% files, so a stale log
#      could be read as if it belonged to the current run. Each run now gets its
#      own directory.
#   5. TEXT-ONLY VERDICT. Passing required only that the token appeared in the
#      log; a process that printed the token and then died non-zero still
#      counted as a pass. The exit code is now part of the verdict.
#
# Windows PowerShell 5.1 compatible (no ternary / null-coalescing operators).

# --- godot binary -----------------------------------------------------------
function Get-GodotBinary {
	$candidates = @(
		"C:\godot\godot.exe.exe",
		"C:\Users\joshu\OneDrive\Desktop\Godot game\godot.exe.exe"
	)
	if ($env:GODOT_BIN) { $candidates = @($env:GODOT_BIN) + $candidates }
	foreach ($c in $candidates) {
		if (Test-Path -LiteralPath $c) { return $c }
	}
	throw "Godot binary not found. Looked in: $($candidates -join '; '). Set `$env:GODOT_BIN to override."
}

# --- port allocation --------------------------------------------------------
## Returns $true only when NOTHING else holds the UDP port.
##
## Two independent checks, because neither alone is sufficient on Windows:
##
##   1. Get-NetUDPEndpoint is authoritative and address-family agnostic. Godot's
##      ENet binds IPv6 dual-stack ("[::]:port"), so an IPv4-only bind probe
##      reports such a port as FREE even though it is very much taken.
##   2. An exclusive bind additionally catches a plain SO_REUSEADDR squatter in
##      the window before the endpoint table surfaces it. A NON-exclusive bind
##      cannot be used here: it would succeed alongside an existing
##      SO_REUSEADDR socket, which is exactly the silent hijack we are guarding
##      against.
function Test-UdpPortFree {
	param([Parameter(Mandatory = $true)][int]$Port)
	try {
		$ep = Get-NetUDPEndpoint -LocalPort $Port -ErrorAction SilentlyContinue
		if ($ep) { return $false }
	} catch { }
	$u = $null
	try {
		$u = New-Object System.Net.Sockets.UdpClient
		$u.Client.ExclusiveAddressUse = $true
		$u.Client.Bind((New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, $Port)))
		return $true
	} catch {
		return $false
	} finally {
		if ($u -ne $null) { $u.Close() }
	}
}

## Read-only "has the host bound the port yet?" probe used for the launch
## handshake.
##
## This MUST NOT bind anything. An earlier version used the exclusive-bind probe
## above and became the bug it was meant to detect: repeatedly binding the gate
## port on IPv4 stole the client's datagrams from the dual-stack ENet server.
function Test-UdpPortBound {
	param([Parameter(Mandatory = $true)][int]$Port)
	try {
		$ep = Get-NetUDPEndpoint -LocalPort $Port -ErrorAction SilentlyContinue
		if ($ep) { return $true }
	} catch { }
	return $false
}

## Allocate a UDP port that is verified free.
## $Preferred is honoured when it is available so local debugging keeps the
## familiar port; otherwise we fall back to a random high port and say so.
function Get-FreeUdpPort {
	param([int]$Preferred = 0, [int]$Attempts = 50)
	if ($Preferred -gt 0 -and (Test-UdpPortFree -Port $Preferred)) { return $Preferred }
	for ($i = 0; $i -lt $Attempts; $i++) {
		$p = Get-Random -Minimum 20000 -Maximum 60000
		if (Test-UdpPortFree -Port $p) { return $p }
	}
	throw "Could not find a free UDP port after $Attempts attempts."
}

# --- process tree cleanup ---------------------------------------------------
## Kill a process and every descendant.
##
## Start-Process returns the cmd.exe wrapper PID, not the Godot PID, so killing
## the returned process alone leaves Godot running and holding the gate port.
function Stop-ProcessTree {
	param([Parameter(Mandatory = $true)][int]$ProcessId)
	$children = @()
	try {
		$children = @(Get-CimInstance -ClassName Win32_Process -Filter "ParentProcessId=$ProcessId" -ErrorAction SilentlyContinue)
	} catch { $children = @() }
	foreach ($c in $children) {
		Stop-ProcessTree -ProcessId ([int]$c.ProcessId)
	}
	try {
		Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
	} catch { }
}

# --- gate runner ------------------------------------------------------------
## Run one two-process peer-to-peer acceptance gate.
##
## Returns 0 on pass and 1 on fail, and prints the same HOST/CLIENT OUTPUT
## sections plus the "ACCEPTANCE: PASS|FAIL" line the previous runners printed,
## so run_all_acceptance_gates.ps1 / run_20x_acceptance.ps1 keep working
## unchanged. A "GATE DIAG:" line is added carrying the machine-readable cause.
function Invoke-P2PGate {
	param(
		[Parameter(Mandatory = $true)][string]$Name,
		[Parameter(Mandatory = $true)][string]$ProjectPath,
		[Parameter(Mandatory = $true)][string]$TestScript,
		[Parameter(Mandatory = $true)][string]$Token,
		[int]$PreferredPort = 0,
		[int]$TimeoutSeconds = 40,
		[double]$StaggerSeconds = 1.0,
		[string]$PassDetail = "",
		[hashtable]$ExtraEnv = @{}
	)

	$godot = Get-GodotBinary

	# HERMETIC CLASS CACHE: freeze Godot's global_script_class_cache.cfg and
	# uid_cache.bin read-only for this gate's window so the two concurrent Godot
	# processes (and the live editor's background import) cannot truncate them
	# mid-read -- the root cause of flaky "class not found" SCRIPT ERRORs. See
	# tools/class_cache_lock.ps1. Restored in the finally block below.
	. "$PSScriptRoot\class_cache_lock.ps1"
	Lock-ClassCache -ProjectPath $ProjectPath

	# Honour an explicit NET_PORT request, but never let a busy pinned port turn
	# into the silent hijack described at the top of this file.
	$requested = $PreferredPort
	if ($env:NET_PORT) { $requested = [int]$env:NET_PORT }
	$port = Get-FreeUdpPort -Preferred $requested
	$portNote = ""
	if ($requested -gt 0 -and $port -ne $requested) {
		$portNote = " (requested $requested was BUSY - auto-selected a free port)"
		Write-Host "NOTE: UDP $requested is in use by another process; using $port instead."
	}

	# Per-run log directory: no cross-run contamination, ever.
	$runDir = Join-Path ([System.IO.Path]::GetTempPath()) ("gate_{0}_{1}" -f $Name, [guid]::NewGuid().ToString("N").Substring(0, 8))
	New-Item -ItemType Directory -Path $runDir -Force | Out-Null
	$hostOut = Join-Path $runDir "host.txt"
	$clientOut = Join-Path $runDir "client.txt"

	$procs = @()
	$sw = [System.Diagnostics.Stopwatch]::StartNew()
	$reasons = @()

	try {
		# --- launch a role ---------------------------------------------------
		$launch = {
			param($role, $out)
			$envSets = "set `"ROLE=$role`" && set `"NET_PORT=$port`""
			foreach ($k in $ExtraEnv.Keys) { $envSets += " && set `"$k=$($ExtraEnv[$k])`"" }
			$gargs = "--headless --path `"$ProjectPath`" --script `"$TestScript`""
			$cmd = "$envSets && `"$godot`" $gargs > `"$out`" 2>&1"
			$p = Start-Process -FilePath cmd -ArgumentList "/c", $cmd -NoNewWindow -PassThru
			# Touching .Handle caches the process handle. Without this,
			# Start-Process -PassThru objects can report a NULL ExitCode after
			# the process ends, which would silently weaken the verdict.
			$null = $p.Handle
			return $p
		}

		$h = & $launch "host" $hostOut
		$procs += $h

		# --- launch stagger ----------------------------------------------------
		# Give the host a head start, but deliberately do NOT block until it has
		# finished binding. The two headless Godot boots must OVERLAP: a boot
		# costs ~2s here, so waiting for the host's bind before even launching
		# the client serialises them and pushes the client's connect ~2s later.
		# Gates whose host runs a scripted sequence rather than waiting for a
		# peer (the bond gate's disconnect/reconnect cycle) then finish before
		# the client ever arrives -- that change alone failed the bond gate 3/3.
		#
		# Starting the client marginally early is harmless: ENet retries its
		# connection attempts (verified -- a client launched a full 3s before the
		# host still converges).
		$staggerDeadline = $sw.Elapsed.TotalSeconds + $StaggerSeconds
		while ($sw.Elapsed.TotalSeconds -lt $staggerDeadline) {
			if (Test-UdpPortBound -Port $port) { break }   # host already up: go now
			if ($h.HasExited) { break }
			Start-Sleep -Milliseconds 100
		}

		$c = & $launch "client" $clientOut
		$procs += $c

		# --- wait for both to exit -------------------------------------------
		# The bind observation is diagnostic only and runs alongside the wait, so
		# it can never delay the client launch.
		$bindSeconds = -1.0
		$timedOut = $false
		$deadline = $sw.Elapsed.TotalSeconds + $TimeoutSeconds
		while ($true) {
			if ($bindSeconds -lt 0 -and (Test-UdpPortBound -Port $port)) {
				$bindSeconds = $sw.Elapsed.TotalSeconds
			}
			if ($h.HasExited -and $c.HasExited) { break }
			if ($sw.Elapsed.TotalSeconds -ge $deadline) { $timedOut = $true; break }
			Start-Sleep -Milliseconds 200
		}
		if ($bindSeconds -lt 0) { $reasons += "host_never_bound_udp_$port" }

		if ($timedOut) {
			$reasons += "timeout_after_${TimeoutSeconds}s"
			foreach ($p in $procs) {
				if (-not $p.HasExited) { Stop-ProcessTree -ProcessId $p.Id }
			}
			Start-Sleep -Milliseconds 500   # let the redirected handles flush/close
		}

		$hostExit = -1
		$clientExit = -1
		if ($h.HasExited) { $hostExit = $h.ExitCode }
		if ($c.HasExited) { $clientExit = $c.ExitCode }

		# --- read logs --------------------------------------------------------
		$hostLog = "(no output)"
		$clientLog = "(no output)"
		if (Test-Path -LiteralPath $hostOut) {
			$hostLog = Get-Content -LiteralPath $hostOut -Raw
			if (-not $hostLog) { $hostLog = "(empty)" }
		}
		if (Test-Path -LiteralPath $clientOut) {
			$clientLog = Get-Content -LiteralPath $clientOut -Raw
			if (-not $clientLog) { $clientLog = "(empty)" }
		}

		Write-Host "================ HOST OUTPUT ================"
		Write-Host $hostLog
		Write-Host "================ CLIENT OUTPUT =============="
		Write-Host $clientLog

		# --- verdict ----------------------------------------------------------
		# Both the token AND a clean exit are required. Token-only was the old
		# behaviour and would pass a process that verified then crashed.
		$hostToken = ($hostLog -match [regex]::Escape($Token))
		$clientToken = ($clientLog -match [regex]::Escape($Token))
		if (-not $hostToken) { $reasons += "host_missing_token" }
		if (-not $clientToken) { $reasons += "client_missing_token" }
		if ($hostExit -ne 0) { $reasons += "host_exit_$hostExit" }
		if ($clientExit -ne 0) { $reasons += "client_exit_$clientExit" }

		$ok = $hostToken -and $clientToken -and ($hostExit -eq 0) -and ($clientExit -eq 0)

		$diag = "GATE DIAG: gate={0} port={1}{2} host_bound_at={3:N1}s elapsed={4:N1}s host_exit={5} client_exit={6} host_token={7} client_token={8} logs={9}" -f `
			$Name, $port, $portNote, $bindSeconds, $sw.Elapsed.TotalSeconds, $hostExit, $clientExit, $hostToken, $clientToken, $runDir
		Write-Host $diag

		if ($ok) {
			$detail = $PassDetail
			if (-not $detail) { $detail = "both processes printed $Token" }
			Write-Host "ACCEPTANCE: PASS - $detail (both exited 0 on loopback UDP $port)."
			# Logs are only interesting when something went wrong; a 20x sweep
			# would otherwise leave 20 directories behind per gate.
			Remove-Item -LiteralPath $runDir -Recurse -Force -ErrorAction SilentlyContinue
			return 0
		} else {
			Write-Host ("ACCEPTANCE: FAIL - host_ok={0} client_ok={1} causes=[{2}]" -f $hostToken, $clientToken, ($reasons -join ","))
			Write-Host "Full logs preserved at: $runDir"
			return 1
		}
	} finally {
		# Never leave a Godot process holding the gate port, on any exit path.
		foreach ($p in $procs) {
			try {
				if (-not $p.HasExited) { Stop-ProcessTree -ProcessId $p.Id }
			} catch { }
		}
		# Always thaw the class cache (restores the backed-up good copy) so the
		# editor can resume normal imports and the frozen read-only files do not
		# leak into later gates or work.
		Unlock-ClassCache
	}
}
