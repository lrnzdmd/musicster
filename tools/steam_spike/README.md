# Steam spike (Phase 0 two-account test)

A tiny standalone Godot project, **not** part of the game, that checks what one Steam account on
one machine cannot: joining a lobby, RPCs both ways, guest peer ids and channel-3 throughput
through Steam's relay. Context and the steps to run it: `docs/STEAM_MULTIPLAYER_PLAN.md`,
"Resume here".

- `main.gd`: without arguments it hosts a friends-only lobby on App ID 480 and opens the invite
  dialog; with `+connect_lobby <id>`, or on an overlay invite while running, it joins. It logs
  everything to `spike_log.txt` next to the exe.
- `build.ps1 -Godot <console exe>`: copies GodotSteam from `godot/addons/godotsteam`, exports to
  `build/` and zips the kit to `steam_spike_kit.zip`.
