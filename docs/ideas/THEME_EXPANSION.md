# Theme System Expansion: Architecture & Roadmap

> **Status: ABANDONED (2026-10-13).** The owner dropped the scope of this plan:
> for now we are only making Godot's own theme system work well for `Control`
> nodes (roles, variations, no inline overrides). Theming non-Control visuals
> (card backs, note pips, the felt table, shaders, layout metrics) is **not**
> planned, and nothing here should be implemented without a new decision.
> Kept for history. See `docs/HANDOUT.md` for the current direction.

> **Status:** Proposal / Draft Idea  
> **Target:** `godot/core/ThemeManager.gd`, `godot/themes/`, `godot/scenes/ui/Card.*`, `godot/scenes/ui/BackgroundRenderer.*`, `godot/scenes/overlays/SettingsModal.*`  
> **Authors:** Dr. GanjaWeed & Antigravity  

---

## 1. Context & Motivation

In Musicster, the UI styling is currently governed by Godot Theme resources (`.tres`) placed in `godot/themes/` (e.g. `classic.tres`, `neo.tres`, `neo-cool.tres`). `ThemeManager.gd` acts as a runtime theme switcher that walks the scene tree (`_retheme_descendants`) and listens to `node_added` to apply the active `Theme` to all `Control` nodes.

While this works cleanly for standard Godot widgets (Buttons, Labels, PanelContainers with `theme_type_variation`), **a standard `.tres` Theme alone cannot style non-Control game elements or parametric visuals**.

Specifically:
1. **Card Appearance (`CardUI`)**:
   - The card back texture (`card_back_pattern.png`) is hardcoded in `Card.tscn`.
   - Procedural card pips (`NOTE_PIPS = ["♪", "♫", "♩", "♬"]`) are hardcoded in `Card.gd`.
   - Shadow offsets (`SHADOW_REST = (5, 5)`, `SHADOW_HOVER = (9, 9)`), hover scale factors, default vinyl placeholder textures, and golden rim styles are static constants.
2. **Match & Table Atmosphere (`TableBackground` & `Main`)**:
   - `BackgroundRenderer.gd` procedurally draws the game table with hardcoded dark emerald green (`#0F2517`), lime accents, electric purple blobs, and fixed vortex spirals. When switching to *Neo Punk* or *Neo Cool*, the table remains in the Balatro classic palette.
   - `Main.tscn` uses hardcoded background colors and shader materials for the felt crossfades.
3. **Layout & Density**:
   - Slot separations in `TimelineView`, HUD paddings, and card minimum sizes (`140x210`) are distributed across scene files or GDScript code.
4. **Theme Registration & Discovery**:
   - `ThemeManager.THEMES` is a static dictionary.
   - `SettingsModal.gd` relies on hardcoded string formatting (`"Classico (Balatro)" if t_name == "classic" else ...`) to display human-readable names. Adding a new theme requires touching multiple files.

---

## 2. Architectural Vision: The Theme Manifest (`MusicsterTheme`)

Instead of treating a theme purely as a naked Godot `Theme` resource, we elevate it into a composite **Theme Definition / Manifest** (either an `@export` `Resource` class or a structured descriptor):

```gdscript
class_name MusicsterTheme
extends Resource

@export_group("Identity")
@export var id: String = "classic"
@export var display_name: String = "Classico (Balatro)"
@export var ui_theme: Theme = preload("res://themes/classic.tres")

@export_group("Card Styling")
@export var card_back_texture: Texture2D
@export var card_default_cover: Texture2D
@export var card_pips: Array[String] = ["♪", "♫", "♩", "♬"]
@export var card_shadow_rest: Vector2 = Vector2(5.0, 5.0)
@export var card_shadow_hover: Vector2 = Vector2(9.0, 9.0)
@export var card_hover_scale: Vector2 = Vector2(1.035, 1.035)
@export var card_rim_color: Color = Color(1.0, 0.84, 0.0, 0.8)

@export_group("Table & Environment")
@export var table_base_color: Color = Color("#0F2517")
@export var table_accent_primary: Color = Color("#2DE170")
@export var table_accent_secondary: Color = Color("#8A2BE2")
@export var table_ink_color: Color = Color("#101010")
@export var table_shader_material: ShaderMaterial = null

@export_group("Layout Tokens")
@export var card_size: Vector2 = Vector2(140.0, 210.0)
@export var timeline_slot_gap: int = 8
```

### Benefits of this Model
- **Single Source of Truth**: All theme assets (styles, textures, glyph sets, shader parameters) live together.
- **Clean Decoupling**: Game entities don't need to guess how to style themselves or fall back to constants.
- **Extensible & Mod-Friendly**: Adding a theme is as simple as creating a `res://themes/<theme_name>.tres` resource.
- **Zero-touch UI**: Settings dropdowns automatically reflect any discovered theme manifest.

---

## 3. Component Integration Details

### 3.1 Card Appearance (`CardUI`)
- **Card Back**: Replace static `PatternRect.texture` with the active theme's `card_back_texture`.
- **Procedural Pips**: `_apply_procedural_pips()` queries `ThemeManager.get_card_pips()` instead of `NOTE_PIPS`. Classic themes use musical symbols (`♪ ♫ ♩ ♬`), Cyberpunk/Neo themes can use geometric glyphs (`▲ ◆ ⬢ ◈` or neon vectors), and future retro themes can use arcade tokens.
- **Shadows & Scale**: Shadow offset tweens and hover scales pull from theme parameters.
- **Dynamic Re-theming**: `CardUI` listens to `ThemeManager.theme_changed`. If the theme swaps during an active match or in settings preview, all cards in play update their visuals seamlessly without rebuilding the node tree.

### 3.2 Match & Menu Environments
- **Procedural Table (`BackgroundRenderer.gd`)**:
  - Connects to `ThemeManager.theme_changed`.
  - Exposes an API `apply_theme(theme_data)`:
    - Sets `table_color`, `lime_color`, `purple_color`, `ink_black`.
    - Adjusts swirl ribbons and star sparkles to complement the theme palette.
- **Main Transition Canvas (`Main.gd`)**:
  - Updates `TableFeltBackground` and `TitleBackground` modulation colors based on the active theme's environment tokens.

### 3.3 Layout & Menu Elements
- **Timeline View**:
  - Slot gap between cards (`separation`) and empty slot `[+]` visual styles.
- **Cassette Player**:
  - Cassette chassis texture / accent color matching the active theme.
- **HUD & Modals**:
  - Retain strict Balatro semantic role compliance (`docs/ARCHITECTURE.md` §5), while leveraging theme-level border styles, corner radii, and color accents.

---

## 4. Phased Implementation Roadmap

### Phase 1: Core Architecture & Registration
1. Implement the `MusicsterTheme` Resource schema (or lightweight dictionary manifest).
2. Refactor `ThemeManager.gd`:
   - Support auto-discovery of themes inside `res://themes/`.
   - Maintain the active `MusicsterTheme` instance.
   - Expand `theme_changed` signal to pass the rich theme descriptor: `signal theme_changed(theme_data)`.
3. Refactor `SettingsModal.gd` to populate theme options dynamically from `ThemeManager.available_themes_info()`.

### Phase 2: Card Theming
1. Update `Card.gd`:
   - Bind card back texture, procedural pips, shadow parameters, and default cover texture to `ThemeManager`.
   - Hook into `ThemeManager.theme_changed` to refresh visuals on the fly.
2. Update `Card.tscn` to remove hardcoded placeholder assets.

### Phase 3: Table & Environment Theming
1. Update `BackgroundRenderer.gd` to bind table colors and accent tokens to `ThemeManager`.
2. Update `Main.gd` to harmonize root background cross-fades with theme tokens.
3. Tune presets for:
   - **Classic**: Emerald felt table, traditional musical pips, vintage card back pattern.
   - **Neo Punk**: High-contrast dark table with electric pink/neon cyan ribbons, tech glyph pips.
   - **Neo Cool**: Deep cold palette with ice-blue and lavender accents.

### Phase 4: Layout Metrics & Component Skins
1. Parameterize `TimelineView` card spacing and slot button sizes.
2. Optionally allow cassette player accent skinning.
3. Validate layout stability under 1920×1080 design canvas scaling.

### Phase 5: Tooling & Verification
1. Extend `godot/tools/theme_scaffold.gd` so it can bootstrap both the `.tres` Control theme and the `MusicsterTheme` manifest from palette tokens.
2. Verify with headless boot: `godot --headless --path godot --quit`.
3. Export and test across test scenes in `godot/tests/`.
