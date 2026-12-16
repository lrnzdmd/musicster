# EOS Multiplayer Plan

Plan for the transition from Steamworks to **Epic Online Services (EOS)** for online lobbies, public room browsing, and P2P NAT punchthrough on itch.io and standalone releases.

---

## 1. Context & Motivation

Following the decision to release Musicster as a free standalone game on itch.io (rather than Steam), the Steam-specific lobby and P2P networking infrastructure has been replaced by Epic Online Services (EOS).

### Why EOS?
- **100% Free Forever:** No fees, no royalties (royalties apply only to Unreal Engine over $1M; Musicster is 100% Godot).
- **Store & Platform Agnostic:** Works for standalone desktop builds, itch.io, GOG, or anywhere else.
- **Full P2P Matchmaking & Traversal:** Provides public/private lobbies, search filters, and automatic NAT punchthrough / TURN relay without requiring dedicated game servers or players opening router ports.
- **Zero-Login for Players:** Using EOS Connect with `Device ID` authentication, players do not need an Epic Games account or the Epic Games Launcher. A unique anonymous ID is created automatically.

---

## 2. Architecture & Components

The implementation mirrors the existing `NetTransport` architecture:

```
core/
├── EosService.gd            # Autoload: initializes EOS, loads credentials, connects Device ID
└── net/
    ├── NetTransport.gd      # Base transport abstraction
    ├── EosTransport.gd      # EOS Lobby + EOSGMultiplayerPeer (P2P relay)
    ├── EnetTransport.gd     # Local LAN / direct IP fallback
    └── SteamTransport.gd    # Legacy Steam transport
```

### Components
1. **`addons/epic-online-services-godot/`**:
   The `EOSG` GDExtension plugin (v2.3.1 by `3ddelano`), providing:
   - `EOSGMultiplayerPeer`: High-level Godot 4 `MultiplayerPeer` implementation over EOS P2P.
   - `HPlatform`: Platform initialization and lifecycle.
   - `HAuth`: Connect interface for anonymous Device ID authentication.
   - `HLobbies`: High-level lobby creation, search, joining, and attribute management.
2. **`core/EosService.gd`**:
   Autoload singleton managing the lifecycle of EOS.
   - Reads credentials from `user://eos_config.json` (developer override) or `res://data/eos/config.json`.
   - The game writes `user://eos_config.json` itself: when it is missing or has no valid keys, the shipped `res://data/eos/config.json` is copied there. A user file with valid keys is left alone. Players never edit a file.
   - Validates that credentials are populated and not default placeholders.
   - If offline or missing credentials, cleanly disables itself so `NetworkManager` uses `EnetTransport`.
3. **`core/net/EosTransport.gd`**:
   Subclasses `NetTransport`.
   - `open_host()`: creates an `EOSGMultiplayerPeer` host and registers a public lobby via `HLobbies`.
   - `join_lobby()`: joins the lobby by its string ID and connects `EOSGMultiplayerPeer` to the host's Product User ID (`owner_product_user_id`).
   - `request_room_list()`: queries public lobbies with `game == "musicster"` and `version == game_version()`.
   - Pure functions (`build_lobby_data`, `parse_lobby_data`, `room_with_code`, `joinable_only`) match `SteamTransport` semantics.
4. **`core/NetworkManager.gd`**:
   - `has_online_rooms()` checks `EosService.is_available` first (with Steam as fallback).
   - `host_room()`, `join_lobby()`, and `request_room_list()` route seamlessly through `EosTransport`.

---

## 3. Epic Developer Portal Setup Guide for Dr. GanjaWeed

To enable online lobbies for players, Dr. GanjaWeed needs to generate free credentials:

1. Log in to [dev.epicgames.com/portal](https://dev.epicgames.com/portal/).
2. Create an **Organization** (if not already present).
3. Click **Create Product** and name it **Musicster**.
4. Navigate to **Product Settings**:
   - Copy **Product ID**.
5. In **Sandboxes** (default: `Live`):
   - Copy **Sandbox ID**.
   - Copy **Deployment ID**.
6. Under **Epic Games Services** > **Clients**:
   - Click **Add Client**: Name: `MusicsterClient`, Client Policy: `GameServices` or `Peer2Peer`.
   - Copy **Client ID** and **Client Secret**.
7. Paste these keys into `godot/data/eos/config.json` (or `user://eos_config.json`):
   ```json
   {
       "product_name": "Musicster",
       "product_version": "0.5.0",
       "product_id": "...",
       "sandbox_id": "...",
       "deployment_id": "...",
       "client_id": "...",
       "client_secret": "...",
       "encryption_key": ""
   }
   ```
8. When launching the game, `EosService` will log:
   `EosService: on, logged in as <Nickname> (PUID: ...)`
   and the online lobby browser in `PlayModal` will show live online rooms!
