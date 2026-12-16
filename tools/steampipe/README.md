# SteamPipe build (Phase 6 of `docs/STEAM_MULTIPLAYER_PLAN.md`)

Builds the Windows depot of Musicster and uploads it once the game has its own Steamworks App ID.
Not part of the Godot project (like `tools/steam_spike/`).

| File | What |
| :--- | :--- |
| `build.ps1` | release export into `output/content`, depot check, VDFs, optional `steamcmd` upload |
| `app_build.vdf.template`, `depot_build.vdf.template` | the SteamPipe scripts, `{{…}}` filled by `build.ps1` |
| `rich_presence_italian.vdf`, `rich_presence_english.vdf` | Rich Presence tokens (`SteamService.PRESENCE_TOKENS`), uploaded in Steamworks |

## Today (no App ID)

```powershell
powershell -ExecutionPolicy Bypass -File tools/steampipe/build.ps1 -Godot "<path>\Godot_v4.7.2-stable_win64_console.exe"
```

Exports the "Windows Desktop" preset as **release** into `tools/steampipe/output/content` and checks it:
`Musicster.exe`, `Musicster.pck`, the release `libaac_audio` and `libgodotsteam` DLLs and
`steam_api64.dll` are there; no `steam_appid.txt`, no `*.console.exe`, no `*.pdb`. The preset already
leaves `tests/`, `tools/` and `addons/musicster_tuning/` out of the `.pck`. Build `libaac_audio`
(release) with scons first on a fresh clone.

Player data is not in the depot and never touched by an update: decks, settings and caches live in
`user://` (`%APPDATA%\Godot\app_userdata\Musicster\`).

## With the App ID (TODO)

```powershell
... -AppId <app> -DepotId <depot> -SteamCmd "C:\steamcmd\steamcmd.exe" -SteamUser <builder> -Upload [-SetLive beta]
```

Writes `output/scripts/app_build_<app>.vdf` + `depot_build_<depot>.vdf` and runs
`steamcmd +login <user> +run_app_build <vdf> +quit`. Use a dedicated Steamworks account with build
rights only; Steam Guard asks for a code on the first login. Never set a build live on `default`
from the script: upload to a `beta` branch, test it there, then publish in Steamworks.
