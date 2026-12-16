# Archived themes

These themes are no longer selectable in the game. The `.gdignore` next to this file keeps
Godot from importing them, so they cost nothing at edit or export time.

| Theme | Card look | What it was |
| :--- | :--- | :--- |
| `neo.tres` | `data/card_looks/_archive/neo.tres` | The original Neo Punk theme, superseded by `neo-dark.tres` |
| `retro.tres` | `data/card_looks/_archive/retro.tres` | Vintage vinyl-sleeve theme (formerly `classic`) |
| `neo-cool.tres` | shared the archived neo card look | Artists' "Midnight Cyan" experiment |

The game ships two themes: **`neo-dark.tres` (default)** and `neo-light.tres`.

## Restoring one

1. Move the `.tres` back to `godot/themes/` (and its card look back to `godot/data/card_looks/`).
2. Register it in `ThemeManager.THEMES` and `ThemeManager.CARD_LOOKS`.
3. Give it a display name in `SettingsModal.gd`.
4. Expect drift: the archived files no longer receive new theme roles, so check
   `tests/test_theme_system.tscn` against it before shipping.

The retro card code path (`CardUI._using_retro`, the `card_*_vintage` shaders) is still in the
code and is reached only through a `CardLook` that has a `wear_material`.
