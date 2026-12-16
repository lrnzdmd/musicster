# Developer tools

Command-line and render tools for developers. Artists do not need anything in this folder:
their entry points are the showcases one level up (`tools/juice_showcase.tscn`,
`tools/card_showcase.tscn`) and `docs/ARTIST_GUIDE.md`.

| Tool | What it does | Run |
| :--- | :--- | :--- |
| `theme_audit.tscn` | Dumps the **resolved** look of every Control in every scene, to diff a theme change | `godot --headless --path godot res://tools/dev/theme_audit.tscn` (`docs/ARCHITECTURE.md` §5) |
| `ui_render.gd` | Renders every modal and a solo Classic match to PNG; needs a real window | `godot --path godot --resolution 1920x1080 -s res://tools/dev/ui_render.gd` |
| `card_preview.tscn` | Renders card fronts and backs to PNG for one skin/theme (`PREVIEW_SKIN`, `PREVIEW_THEME`, `PREVIEW_OUT`) | `godot --path godot res://tools/dev/card_preview.tscn` |
| `card_benchmark.tscn` | Prints card frame times for a theme (`BENCHMARK_THEME`) | `godot --path godot res://tools/dev/card_benchmark.tscn` |
| `genre_backfill.gd` | Fills the genre of an existing decks folder from iTunes | `godot --headless --path godot --script res://tools/dev/genre_backfill.gd -- [--dir=<decks>] [--only=a.json] [--dry-run] [--verbose]` |
| `migrate_theme.py` | One-off bulk migration of scene overrides to theme variations (historical) | `python3 godot/tools/dev/migrate_theme.py <scene.tscn> <mapping.json>` |
| `map_gamescene.json` | The mapping file `migrate_theme.py` used for `GameScene.tscn` (historical) | — |

`tools/theme_build.gd` stays one level up: it applies a palette to the themes and is part of
the artists' colour workflow (`docs/ARTIST_GUIDE.md` §2).
