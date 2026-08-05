# Capture the 2.5D visual-regression screenshot set.
#
#   powershell -File tools\take_25d_screenshots.ps1 -Prefix before
#   powershell -File tools\take_25d_screenshots.ps1 -Prefix after
#
# Must run WINDOWED (no --headless): the headless dummy rasteriser produces an
# empty image. Each shot is an independent engine process so one crash cannot
# poison the rest of the set.

param(
    [Parameter(Mandatory = $true)][string]$Prefix,
    [string]$Godot = "C:\godot\godot.exe.exe"
)

$ErrorActionPreference = "Continue"
$ProjectDir = Split-Path -Parent $PSScriptRoot
$OutDir = Join-Path $ProjectDir "docs\screenshots"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$Shots = @(
    @{ name = "delve_surface"; scene = "res://scenes/world/aetherling_delve_demo.tscn"; action = "" },
    @{ name = "delve_burrowed"; scene = "res://scenes/world/aetherling_delve_demo.tscn"; action = "delve" },
    @{ name = "delve_angled"; scene = "res://scenes/world/aetherling_delve_demo.tscn"; action = "spin" },
    @{ name = "arena_wide"; scene = "res://scenes/combat/combat_arena_25d.tscn"; action = "" },
    @{ name = "arena_overlap"; scene = "res://scenes/combat/combat_arena_25d.tscn"; action = "overlap" }
)

$LogPath = Join-Path $OutDir "$Prefix`_capture_log.txt"
Remove-Item -LiteralPath $LogPath -ErrorAction SilentlyContinue

foreach ($shot in $Shots) {
    $out = Join-Path $OutDir "$Prefix`_$($shot.name).png"
    $env:SHOT_SCENE = $shot.scene
    $env:SHOT_OUT = $out.Replace("\", "/")
    $env:SHOT_ACTION = $shot.action
    $env:SHOT_LABEL = "$Prefix/$($shot.name)"
    $env:SHOT_WARMUP = "45"

    Write-Host "[shot] $Prefix/$($shot.name) <- $($shot.scene) action='$($shot.action)'"
    $raw = & $Godot --path $ProjectDir --resolution 1280x720 "res://tools/screenshot_runner.tscn" 2>&1 | Out-String
    Add-Content -LiteralPath $LogPath -Value "===== $Prefix/$($shot.name) =====`n$raw"
    ($raw -split "`r?`n") | Where-Object { $_ -match "SHOT (OK|PROBE|ERROR|WARN)" } | ForEach-Object { Write-Host "   $_" }

    if (-not (Test-Path -LiteralPath $out)) {
        Write-Warning "MISSING OUTPUT: $out"
    }
}

Remove-Item Env:SHOT_SCENE, Env:SHOT_OUT, Env:SHOT_ACTION, Env:SHOT_LABEL, Env:SHOT_WARMUP -ErrorAction SilentlyContinue
Write-Host "`nScreenshots written to $OutDir (log: $LogPath)"
