# Builds the Phase 0 two-account test kit (docs/STEAM_MULTIPLAYER_PLAN.md, Phase 0).
#   powershell -File tools/steam_spike/build.ps1 -Godot "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
# Output: tools/steam_spike/build/ and tools/steam_spike/steam_spike_kit.zip (both gitignored).
# The GodotSteam libraries are copied from the game (godot/addons/godotsteam), never duplicated in git.
param([Parameter(Mandatory = $true)][string]$Godot)

$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$addons = Join-Path $here "addons"
$build = Join-Path $here "build"

if (Test-Path $addons) { Remove-Item -Recurse -Force $addons }
New-Item -ItemType Directory -Force $addons | Out-Null
Copy-Item -Recurse (Join-Path $here "..\..\godot\addons\godotsteam") $addons
if (Test-Path $build) { Remove-Item -Recurse -Force $build }
New-Item -ItemType Directory -Force $build | Out-Null

# The first run needs an import so Godot registers the extension, then the export.
& $Godot --headless --editor --path $here --quit | Out-Null
& $Godot --headless --path $here --export-debug "Windows Desktop" (Join-Path $build "Spike.exe") | Out-Null
if (-not (Test-Path (Join-Path $build "Spike.exe"))) { throw "export failed: no Spike.exe in $build" }

$zip = Join-Path $here "steam_spike_kit.zip"
Compress-Archive -Force -Path (Join-Path $build "*") -DestinationPath $zip
Write-Host "Kit ready: $zip"
