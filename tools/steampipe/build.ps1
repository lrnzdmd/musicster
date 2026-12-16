# Builds the Windows depot of Musicster and, once the game has its own App ID, uploads it with
# steamcmd (docs/STEAM_MULTIPLAYER_PLAN.md, Phase 6).
#
#   Stage and verify only (works today, no App ID needed):
#     powershell -ExecutionPolicy Bypass -File tools/steampipe/build.ps1 -Godot "C:\path\Godot_v4.7.2-stable_win64_console.exe"
#   Stage, write the VDFs and upload (needs the Steamworks App ID, the depot ID and steamcmd):
#     ... -AppId 1234560 -DepotId 1234561 -SteamCmd "C:\steamcmd\steamcmd.exe" -SteamUser builder -Upload [-SetLive beta]
#
# Output (gitignored): tools/steampipe/output/content (the depot), output/scripts (the VDFs),
# output/logs (steamcmd's build output).
param(
	[Parameter(Mandatory = $true)][string]$Godot,
	[int]$AppId = 0,
	[int]$DepotId = 0,
	[string]$Description = "",
	[string]$SetLive = "",
	[string]$SteamCmd = "",
	[string]$SteamUser = "",
	[switch]$Upload
)

$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$repo = Resolve-Path (Join-Path $here "..\..")
$project = Join-Path $repo "godot"
$output = Join-Path $here "output"
$content = Join-Path $output "content"
$scripts = Join-Path $output "scripts"
$logs = Join-Path $output "logs"

# What the depot must hold, and what must never be in it (plan, Phase 6).
$required = @(
	"Musicster.exe",
	"Musicster.pck",
	"libaac_audio.windows.template_release.x86_64.dll",
	"libgodotsteam.windows.template_release.x86_64.dll",
	"steam_api64.dll"
)
$forbidden = @("steam_appid.txt", "*.console.exe", "*.pdb")

# 1. The AAC library is built, not committed: a fresh clone has to run scons first.
$aac = Join-Path $project "bin\libaac_audio.windows.template_release.x86_64.dll"
if (-not (Test-Path $aac)) { throw "missing $aac - build it with scons in godot/src/aac_audio (docs/DEVELOPER_GUIDE.md section 3)" }

# 2. A clean release export into the staging folder.
if (Test-Path $output) { Remove-Item -Recurse -Force $output }
New-Item -ItemType Directory -Force $content, $scripts, $logs | Out-Null
& $Godot --headless --path $project --export-release "Windows Desktop" (Join-Path $content "Musicster.exe") | Out-Null
if (-not (Test-Path (Join-Path $content "Musicster.exe"))) { throw "export failed: no Musicster.exe in $content" }

# 3. Verify the depot's contents.
$problems = @()
foreach ($name in $required) {
	if (-not (Test-Path (Join-Path $content $name))) { $problems += "missing: $name" }
}
foreach ($pattern in $forbidden) {
	Get-ChildItem $content -Recurse -Filter $pattern | ForEach-Object { $problems += "must not ship: $($_.Name)" }
}
if ($problems.Count -gt 0) { throw ("depot check failed:`n  " + ($problems -join "`n  ")) }
$size = (Get-ChildItem $content -Recurse | Measure-Object -Property Length -Sum).Sum / 1MB
Write-Host ("Depot staged and verified: {0} ({1:N1} MB)" -f $content, $size)

# 4. Without the App ID the job ends here: the VDFs need the real IDs.
if ($AppId -le 0 -or $DepotId -le 0) {
	Write-Host "No -AppId / -DepotId: VDFs not written, nothing uploaded (TODO until Musicster has its App ID)."
	exit 0
}
if ([string]::IsNullOrWhiteSpace($Description)) {
	$version = (Select-String -Path (Join-Path $project "project.godot") -Pattern '^config/version="(.*)"').Matches.Groups[1].Value
	$Description = "Musicster $version"
}
$values = @{
	"{{APP_ID}}" = "$AppId"; "{{DEPOT_ID}}" = "$DepotId"; "{{DESCRIPTION}}" = $Description;
	"{{CONTENT_ROOT}}" = $content; "{{BUILD_OUTPUT}}" = $logs; "{{SET_LIVE}}" = $SetLive
}
foreach ($pair in @(@("app_build.vdf.template", "app_build_$AppId.vdf"), @("depot_build.vdf.template", "depot_build_$DepotId.vdf"))) {
	$text = Get-Content (Join-Path $here $pair[0]) -Raw
	foreach ($key in $values.Keys) { $text = $text.Replace($key, $values[$key]) }
	[IO.File]::WriteAllText((Join-Path $scripts $pair[1]), $text, [Text.UTF8Encoding]::new($false))
}
$appVdf = Join-Path $scripts "app_build_$AppId.vdf"
Write-Host "VDFs written to $scripts"

# 5. Upload.
if (-not $Upload) {
	Write-Host "Not uploaded (no -Upload). To upload: steamcmd +login <user> +run_app_build `"$appVdf`" +quit"
	exit 0
}
if (-not (Test-Path $SteamCmd)) { throw "-SteamCmd must point to steamcmd.exe" }
if ([string]::IsNullOrWhiteSpace($SteamUser)) { throw "-SteamUser is required to upload (a Steamworks account with build rights; Steam Guard will ask for a code the first time)" }
& $SteamCmd +login $SteamUser +run_app_build $appVdf +quit
if ($LASTEXITCODE -ne 0) { throw "steamcmd failed with exit code $LASTEXITCODE (logs in $logs)" }
Write-Host "Uploaded. Set the build live on a branch in Steamworks (or pass -SetLive <beta branch>)."
