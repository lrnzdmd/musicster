# Card Shader Redesign & Unified Geometry Architecture

> **Document Status:** Completed implementation; preparing to merge branch into main  
> **Author:** Antigravity (Pair Programming with Dr. GanjaWeed)  
> **Target Scope:** `godot/scenes/ui/Card.tscn`, `godot/scenes/ui/Card.gd`, `godot/assets/shaders/*`, `godot/core/ThemeManager.gd`, `godot/data/models/CardLook.gd` (new), `godot/data/card_looks/*.tres` (new), `godot/tests/test_*`  
> **Branch:** `agents/card-shader-redesign`

---

## 1. Verified Current State & Codebase Analysis

### 1.1 Context & Current Card Architecture
In Musicster today, a musical playing card is instantiated via `res://scenes/ui/Card.tscn`, driven by `Card.gd` (`class_name CardUI`). It currently hosts two conflicting visual pipelines within a single scene tree:
1. **Neo Punk (and Neo Cool)**: Rendered primarily through `CardFront`, a deep hierarchy of Godot `PanelContainer` and `MarginContainer` nodes styled via theme `StyleBoxFlat` variations declared in `themes/neo.tres` (`CardFace`, `CardBack`, `CardCover`, `CardRim`, `CardShadow`, `CardYearBanner`, `CardYearOk`, `CardYearKo`, etc.).
2. **Retro (Vintage Vinyl Sleeve)**: Rendered through `RetroFront`, an alternate container tree. Both the front and back surfaces are shaded procedurally by `card_front_vintage.gdshader`, `card_back_vintage.gdshader`, and their shared include `vintage_common.gdshaderinc`. Because standard Godot `canvas_item` shaders do not affect child nodes, the retro front employs two distinct passes:
   - **Pass 1 (Paper + Stripes)**: Attached to `RetroFront` (underneath child labels and cover frames), rendering aged paper and diagonal bands.
   - **Pass 2 (Wear Overlay)**: Attached to `RetroWear` (a sibling `ColorRect` rendered on top of the entire tree), drawing consumed ink, cracks, spots, creases, and scratches.

### 1.2 Codebase Verification of Existing Pain Points
A comprehensive audit of `Card.tscn`, `Card.gd`, and the shaders reveals concrete architectural deficiencies:

- **Dual Geometry Ownership & Manual CPU Synchronization**:
  Godot UI containers decide the node layout, while procedural shaders draw the visual elements. Consequently, `Card.gd` is burdened with continuous manual synchronization:
  - In `_sync_front_params()`, `Card.gd` calculates the local pixel rectangle of `retro_cover` relative to `retro_front` via an affine matrix inverse (`retro_front.get_global_transform().affine_inverse() * retro_cover.get_global_transform()`), pushing `cover_rect` into both `_retro_paper_material` and `_retro_wear_material`.
  - In `_sync_back_card_size()`, `card_size` is pushed to `_retro_back_material` on every resize.
  - In `_on_retro_front_visibility_changed()`, `_sync_front_params` is scheduled via `call_deferred` to wait for container layout passes.
- **Redundant Decor & Stripe Implementations**:
  - The diagonal corner bands exist in **three separate places**: `card_front_vintage.gdshader`, `card_back_vintage.gdshader`, and `RetroCardDecor.gd`.
  - In `RetroCardDecor.gd`, the bands march along `+perpendicular` from the bottom-right anchor, walking *out* of the card rather than into it—rendering zero pixels inside its clip region!
  - Aging paper fibers are duplicated between `RetroCardDecor.gd` (`_draw_fibers`) and the shader include `vintage_common.gdshaderinc` (`vint_wear_layers`).
- **Bloated DOM Tree**:
  Each card carries two complete front hierarchies plus marquee wrappers: `CardFront` (6 nodes), `RetroFront` (12 nested container nodes: `RetroStack`, `RetroDecor`, `RetroMargin`, `RetroVBox`, `RetroHeader`, `RetroCoverArea`, `RetroCoverAspect`, `RetroFrameOuter`, `RetroFrameMid`, `RetroCover`, `RetroArt`, `RetroArtistLabel`, `RetroTitleLabel`), plus `RetroWear`, `ShadowPanel`, and `GoldenRimHighlight`. At runtime, `_wrap_marquee()` dynamically reparents labels into new clipping Controls, mutating the scene tree on the fly.
- **Excessive Per-Pixel GPU Cost**:
  The vintage shaders calculate dozens of iterations of `fbm`, `vnoise`, Voronoi `crackle`, `spots`, and `scratch` per pixel every frame, even though the visual output is static per song.
  **Crucial Bug in `card_front_vintage.gdshader`**: In line 52, `vint_paper(q, qf, px, depth, wear, off, feat)` is evaluated unconditionally on *every* fragment, even when `overlay_pass == true`. In Pass 2, this entire procedural paper calculation is executed solely to supply a base paper color for ink wear, doubling the math overhead of the front pass.
- **Rigid & Scattered Effects System**:
  Adding visual effects (card foil, verdict glow, theft dissolve) currently requires adding extra `Panel` or `ColorRect` nodes, authoring new theme variations, and swapping stylebox properties at runtime.

### 1.3 Audit of CardUI Consumers Across the Project
Every usage of `CardUI` and `Card.tscn` across the codebase has been inspected:

| Consumer | Location | Usage & API Contract |
| :--- | :--- | :--- |
| **`GameScene`** | `scenes/app/GameScene.gd` | Holds stage mystery card (`%MysteryCard`). Calls `setup(null, false, false)`, `flip_to_back()`, `flip_to_front()`, `reveal(true)`, `show_verdict(is_valid)`. Manages flight tweens to/from timeline, detaches card as `top_level` during flight to bypass `CenterContainer` sort flushes, and resets visuals via `_reset_mystery_card_visuals()`. |
| **`TimelineView`** | `scenes/ui/TimelineView.gd` | Instantiates `Card.tscn` for timeline cards (`c_node.setup(p_card.card, true, p_card.starting)`). Handles pending mystery card placements via `_add_placed_card_node()` (`setup(null, false, false)`), `reveal_placed_card()`, right-click recall input, and connects `c_node.clicked`. |
| **`MusicabandaScene`** | `scenes/app/MusicabandaScene.gd` | Instantiates 4 option cards in `options_row`. Calls `card.setup(..., true)`, connects `card.clicked`, sets `card.tooltip_text`. **Directly accesses label properties**: `card.title_lbl.modulate.a = 0.0` and `card.artist_lbl.modulate.a = 0.0` during distortion effects! Loops crazy scale pulses via tweens. |
| **`MusicQuizScene`** | `scenes/app/MusicQuizScene.gd` | Instantiates option cards in `options_row`. Calls `card.setup(..., true)`, connects `card.clicked`, sets `card.tooltip_text`, calls `card.show_verdict(correct)`. |
| **`DeckViewModal`** | `scenes/overlays/DeckViewModal.gd` | Contains `preview_card` (`find_child("PreviewCard")`). Calls `preview_card.setup(card, true, false)` and `preview_card.reveal(false)`. |
| **`test_card_labels`** | `tests/test_card_labels.gd` | Asserts `card.year_lbl.text`, `card.title_lbl.text`, `card.artist_lbl.text`. |
| **`test_theme_system`** | `tests/test_theme_system.gd` | Asserts presence and validity of styleboxes: `CardFace`, `CardBack`, `CardCover`, `CardRim`, `CardShadow`, `CardTag`, `CardYearBanner`, `CardYearOk`, `CardYearKo`. Asserts label roles: `CardTitle`, `CardArtist`, `CardYear`, `CardPip`, `CardQuestion`, `CardStartTag`. |
| **`test_opponent_seat`** | `tests/test_opponent_seat.gd` | Instantiates `Card.tscn`. Explicitly calls `card.find_child("PatternRect")` and checks `card.flip_lbl.text == "CLICCA PER GIRARE"`. |
| **`test_scene_loading`** | `tests/test_scene_loading.gd` | Instantiates `res://scenes/ui/Card.tscn` and adds to tree. |
| **`tools/card_geom`** | `tools/card_geom.gd` | Resolves and prints exact bounding boxes of all card children under retro theme. |
| **`tools/card_preview`** | `tools/card_preview.gd` | Renders cards under selected theme to PNG via `SubViewport` for visual verification. |

### 1.4 Inherited Architectural Constraints (ARCHITECTURE §6)
1. **Container Layout Resets**: When hosted inside containers (`CenterContainer`, `HBoxContainer`), Godot re-asserts child `position`, `rotation`, and `scale` on every sort cycle.
2. **Strict Positioning Rule**: `Card.gd` must **NEVER** assign its own `position`. Only the parent container or explicit flight tweens orchestrated by `GameScene` may reposition the card node.
3. **Animation Boundary**: All card-level juice animations must operate strictly on `scale` (with centered `pivot_offset`), shadow offsets, and shader uniform values.
4. **Design Canvas Coordinates**: Design space is 1920×1080 with `canvas_items` stretch. The standard card is **140×210** pixels (5:7 aspect ratio).

---

## 2. Resource Design (`CardLook.gd`)

### 2.1 Single Source of Truth
All visual styling, geometry, frame definitions, band measurements, and text placement coordinates will be governed by a single custom Resource: `CardLook` (`res://data/models/CardLook.gd`).
A theme simply points to a corresponding `.tres` file (e.g., `res://data/card_looks/retro.tres` and `res://data/card_looks/neo.tres`).

### 2.2 Design Space Units (500-Unit Base)
Following the convention established by the vintage shaders:
- The coordinate space is normalized such that **width = 500 design units**.
- For a 5:7 aspect card, **height = 750 design units**.
- The conversion factor is `u = card_size.x / 500.0` (for 140×210 px, `u = 0.28`).
- All geometry rects, frame thicknesses, and stripe offsets are authored in design units.

### 2.3 Resource Field Specification
Below is the complete definition of exported properties, grouped for the Godot inspector, along with the verified default values for `retro.tres` (extracted directly from current measurements in `card_geom.gd` and shader constants):

```gdscript
class_name CardLook
extends Resource

# =============================================================================
# 1. CARD SILHOUETTE & BASE GEOMETRY
# =============================================================================
@export_group("Card Base")
## Outer corner radius of the card in design units (card width = 500).
@export var corner_radius: float = 16.0
## Overall design size (standard 5:7 ratio).
@export var design_size: Vector2 = Vector2(500.0, 750.0)

# =============================================================================
# 2. COVER ART GEOMETRY & FRAMES
# =============================================================================
@export_group("Cover Art")
## Bounding box of the album art area in design units.
## Current retro: rel_pos (19.0, 51.5), size (102.0, 102.0) -> / 0.28:
@export var cover_rect: Rect2 = Rect2(67.86, 183.93, 364.29, 364.29)
## Corner radius of the album art cutout.
@export var cover_corner_radius: float = 4.0
## Number of concentric frames drawn around the cover art.
@export var cover_frame_count: int = 3
## Thickness of outer, middle, and inner cover frames in design units (each ~10.7u / 3px).
@export var cover_frame_thickness: float = 10.71
## Wear reduction factor over the cover art (1.0 = full wear, 0.35 = protected).
@export_range(0.0, 1.0) var cover_wear_reduction: float = 0.35

# =============================================================================
# 3. CONCENTRIC RULES & BORDERS (BACK & FRONT)
# =============================================================================
@export_group("Concentric Rules")
## Number of concentric rules around the perimeter (back sleeve has 4).
@export var rule_count: int = 4
## Distance from the outer edge to the first rule.
@export var rule_margin: float = 24.0
## Thickness of each line rule.
@export var rule_thickness: float = 6.5
## Gap between concentric rules.
@export var rule_gap: float = 3.5

# =============================================================================
# 4. DIAGONAL STRIPES / BANDS
# =============================================================================
@export_group("Stripes")
@export var stripes_enabled: bool = true
## Width of each diagonal stripe in design units.
@export var stripe_width: float = 26.0
## Distance of the first band from the corner.
@export var stripe_start_offset: float = 20.0
## Angle in radians (default ~45 degrees / -0.62 rad).
@export var stripe_angle: float = 0.785398

# =============================================================================
# 5. PROCEDURAL NOTE PIP & YEAR BANNER SHAPE
# =============================================================================
@export_group("Header Graphics")
@export var note_pip_enabled: bool = true
## Rect for the musical note mark in design units (rel_pos 115, 15, size 15, 19).
@export var note_pip_rect: Rect2 = Rect2(410.71, 53.57, 53.57, 67.86)
## Rect of the year banner background shape in design units.
@export var year_banner_rect: Rect2 = Rect2(35.71, 21.43, 367.86, 132.14)
@export var year_banner_corner_radius: float = 8.0

# =============================================================================
# 6. TEXT RECTANGLES & TYPOGRAPHY LAYOUT
# =============================================================================
@export_group("Text Layout")
## Layout rect for Year label in design units.
@export var year_text_rect: Rect2 = Rect2(35.71, 21.43, 367.86, 132.14)
@export var year_h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
@export var year_v_align: VerticalAlignment = VERTICAL_ALIGNMENT_CENTER

## Layout rect for Artist label in design units (available width 120px = 428.57u).
@export var artist_text_rect: Rect2 = Rect2(35.71, 578.57, 428.57, 82.14)
@export var artist_h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
@export var artist_v_align: VerticalAlignment = VERTICAL_ALIGNMENT_CENTER
@export var artist_marquee_enabled: bool = true

## Layout rect for Title label in design units.
@export var title_text_rect: Rect2 = Rect2(35.71, 667.86, 428.57, 67.86)
@export var title_h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
@export var title_v_align: VerticalAlignment = VERTICAL_ALIGNMENT_CENTER
@export var title_marquee_enabled: bool = true

# =============================================================================
# 7. COLOR PALETTE & INKS
# =============================================================================
@export_group("Palette - Paper & Inks")
@export var paper_ivory: Color = Color(0.925, 0.878, 0.757, 1.0)
@export var paper_beige: Color = Color(0.855, 0.769, 0.616, 1.0)
@export var paper_ochre: Color = Color(0.800, 0.640, 0.340, 1.0)
@export var paper_cream: Color = Color(0.960, 0.925, 0.830, 1.0)
@export var edge_tan: Color = Color(0.741, 0.525, 0.298, 1.0)
@export var note_ink: Color = Color(0.12, 0.12, 0.12, 1.0)

@export_group("Palette - Stripes")
@export var stripe_colors: Array[Color] = [
	Color(0.114, 0.200, 0.322, 1.0), # navy
	Color(0.176, 0.427, 0.510, 1.0), # teal
	Color(0.839, 0.667, 0.200, 1.0), # mustard
	Color(0.851, 0.435, 0.141, 1.0), # orange
	Color(0.729, 0.200, 0.133, 1.0), # red
]

@export_group("Palette - Frame Rules")
@export var rule_colors: Array[Color] = [
	Color(0.686, 0.231, 0.141, 1.0), # brick
	Color(0.824, 0.404, 0.145, 1.0), # orange
	Color(0.808, 0.620, 0.157, 1.0), # mustard
	Color(0.145, 0.380, 0.392, 1.0), # teal
]

@export_group("Palette - Verdicts & Highlights")
@export var verdict_ok_color: Color = Color(0.18, 0.78, 0.34, 1.0)
@export var verdict_ko_color: Color = Color(0.91, 0.22, 0.27, 1.0)
@export var hover_rim_color: Color = Color(1.0, 0.85, 0.2, 1.0)

# =============================================================================
# 8. WEAR & AGING PARAMETERS
# =============================================================================
@export_group("Wear & Aging")
@export_range(0.0, 2.0) var wear_amount: float = 1.1
@export_range(0.0, 1.0) var ink_wear: float = 0.32
@export_range(0.0, 1.0) var grain_strength: float = 0.5
@export_range(0.0, 1.0) var crack_strength: float = 0.5
@export_range(0.0, 1.0) var crease_strength: float = 0.5

# =============================================================================
# 9. SHADOW & INTERACTION
# =============================================================================
@export_group("Interaction & Shadow")
@export var shadow_rest_offset: Vector2 = Vector2(5.0, 5.0)
@export var shadow_hover_offset: Vector2 = Vector2(9.0, 9.0)
@export var shadow_color: Color = Color(0.0, 0.0, 0.0, 0.45)
@export var hover_scale: Vector2 = Vector2(1.035, 1.035)
@export var hover_rim_thickness: float = 7.14 # 2px in 500u
```

### 2.4 Separation of Concerns: Geometry vs. Typography
- **`CardLook.tres` (Geometry & Look)**: Owns rect boundaries, alignments, frame rules, band measurements, shader parameters, and color palettes.
- **`Theme.tres` (Typography & Text Styling)**: `themes/retro.tres` and `themes/neo.tres` retain full ownership of fonts, font sizes, font outlines, and base text colors via `CardTitle`, `CardArtist`, and `CardYear`.
- **Why Font Size Does Not Scale with Design Units**:
  The design canvas uses `canvas_items` stretch at 1920×1080. The card itself has a fixed native footprint of 140×210 pixels. In scenes where cards are resized to fit tight spaces (e.g., `MusicabandaScene` or `MusicQuizScene`), the container row applies an adaptive uniform scale factor (`card.scale = Vector2(scale_factor, scale_factor)`). The card Control itself is **not** resized pixel-wise; its geometry remains 140×210 while Godot's Forward+ 2D renderer scales vector fonts and shader quads in Vulkan. Thus, keeping fixed font sizes in theme roles is 100% robust and prevents text reflow jitter.

---

## 3. Shader Architecture & Pipeline Design

### 3.1 Shader Responsibilities & Elimination of Node Overhead
In the redesigned architecture, shaders take over drawing **everything that is not text**:
1. Card silhouette with irregular aging alpha.
2. Base paper texture, grain, and color gradients.
3. Outer concentric frames and decorative rules.
4. Diagonal corner bands and striping.
5. Album cover frame borders and corner rounding.
6. **Album Cover Sampling**: The cover art is passed as a `sampler2D cover_texture` uniform. The shader masks and samples the album art directly within `cover_rect`, eliminating the need for `TextureRect` and nested aspect/margin containers.
7. Procedural musical note pip mark.
8. Year banner background shape and verdict color tinting.
9. Interactive hover rim and selection highlights.

### 3.2 Solving the Pass Architecture & Eliminating Redundancy
- **Eliminating `RetroCardDecor.gd`**: The procedural stripes and paper fibers drawn by `RetroCardDecor` are completely retired. The shader handles stripes and fibers with consistent mathematical parameters.
- **Eliminating `RetroNoteIcon.gd`**: The procedural note icon in the top header is drawn directly in the shader inside `note_pip_rect`.
- **Eliminating CPU `cover_rect` Calculations**: Instead of computing affine inverses on every resize/visibility change, `cover_rect` is set once from `CardLook.cover_rect` (normalized to `[0..1]` or design units).
- **Fixing the Unconditional Paper Computation Bug**:
  In `card_front_vintage.gdshader`, `vint_paper()` is currently computed on line 52 regardless of `overlay_pass`. In the redesign:
  ```glsl
  if (overlay_pass) {
      // PASS 2: Only compute wear layers!
      // Paper color is either approximated from a cheap mix or sampled once.
      COLOR = vint_wear_layers(...);
  } else {
      // PASS 1: Compute paper + frames + cover texture + stripes.
      COLOR = ...;
  }
  ```

### 3.3 Interactive Feedback: Verdict & Hover as Shader Uniforms
Currently, `show_verdict(is_correct)` changes `year_banner.theme_type_variation` to `"CardYearOk"` or `"CardYearKo"`, and hover turns `GoldenRimHighlight.visible = true`.
In the new shader, these become animated uniforms:
```glsl
uniform float verdict_blend : hint_range(0.0, 1.0) = 0.0;
uniform int   verdict_mode = 0; // 0 = Normal, 1 = OK (Green), 2 = KO (Red)
uniform float hover_glow : hint_range(0.0, 1.0) = 0.0;
```
`Card.gd` tweens `verdict_blend` from `0.0` to `1.0` with an elastic ease-out, creating a smoother and richer flash than a sudden stylebox swap. Hover tweens `hover_glow` between `0.0` and `1.0`, rendering a luminous golden rim directly on the card edge without a separate `Panel` overlay.

---

## 4. `Card.gd` & Scene Graph Redesign

### 4.1 Unified Node Tree
Both `CardFront` and `RetroFront` are merged into a single, clean node structure. All 15+ container wrappers are dismantled:

```
Card (Control, script=Card.gd, @tool)
├── ShadowPanel (Panel, theme_type_variation="CardShadow")
├── CardSurface (ColorRect or Control with ShaderMaterial)
├── YearLabel (Label, theme_type_variation="CardYear")
├── TitleClip (Control, clip_contents=true)
│     └── TitleLabel (Label, theme_type_variation="CardTitle")
├── ArtistClip (Control, clip_contents=true)
│     └── ArtistLabel (Label, theme_type_variation="CardArtist")
└── EditorGuides (Control, visible only in Engine.is_editor_hint())
```

### 4.2 Script Simplification: What is Removed vs. What Remains

#### Removed from `Card.gd`:
- `const RETRO_THEMES`: Replaced by `ThemeManager.get_card_look(theme_name)`.
- `_sync_front_params()`: No more matrix `affine_inverse()` operations.
- `_sync_back_card_size()`: Handled cleanly in `_apply_card_look()`.
- `_wrap_marquee()`: No runtime DOM node instantiation or reparenting; `TitleClip` and `ArtistClip` are permanent scene nodes.
- `_active_year_banner()`, `_active_art_texture()`, `_active_default_cover()`: Single set of references.
- `_set_banner_variation()` and `_reset_banners()`: Replaced by shader uniform resets.

#### Retained in `Card.gd`:
- **Juice & Animations**: Hover scale tween (`HOVER_SCALE`), shadow offset tween (`_tween_shadow`), flip rotation (`_flip`).
- **Ping-Pong Marquee**: Driven cleanly inside `TitleClip` and `ArtistClip`. Bounds match `title_text_rect` and `artist_text_rect` from `CardLook`.
- **Public API Integrity**: `setup()`, `reveal()`, `flip_to_front()`, `flip_to_back()`, `show_verdict()`, `clicked` signal, `tooltip_text`.
- **Backward-Compatible Property Access**: `title_lbl`, `artist_lbl`, `year_lbl`, and `art_texture` (mapped to cover texture updates) remain available for external systems (`MusicabandaScene`, tests).

### 4.3 In-Editor Experience (`@tool` & Editor Guides)
- `Card.gd` is annotated with `@tool`.
- When an artist modifies `card_look` in the inspector (or selects a different `.tres`), `_apply_card_look()` executes immediately in editor:
  - Repositions `YearLabel`, `TitleClip`, `ArtistClip` to `rect.position * u` and `rect.size * u`.
  - Pushes updated colors and geometry to the `ShaderMaterial`.
- **`EditorGuides` Node**: An internal control that executes `_draw()` only when `Engine.is_editor_hint()` is true. It draws thin, colored wireframe outlines over the card canvas:
  - Cyan outline: `cover_rect` ("Cover Art")
  - Yellow outline: `year_text_rect` ("Year")
  - Magenta outline: `artist_text_rect` ("Artist")
  - Green outline: `title_text_rect` ("Title")
  *No gizmos or drag handles*: Rectangles remain strictly numeric in the inspector to avoid layout accidental drift.

---

## 5. Phased Implementation Roadmap

Each phase is self-contained, testable, and guarantees that the game remains fully playable at every step.

```mermaid
flowchart TD
    P0["Phase 0: Baseline & Metrics Collection"]
    P1["Phase 1: CardLook Resource & ThemeManager"]
    P2["Phase 2: Unified Node Tree & Direct Labels (Retro)"]
    P3["Phase 3: Shaders Draw Cover, Borders & Stripes"]
    P4["Phase 4: Shader Uniforms for Verdict & Hover"]
    P5["Phase 5: Editor Experience (@tool & Visual Guides)"]
    P6["Phase 6: Neo Punk Migration"]
    P7["Phase 7: Optimization, Bake Evaluation & Flip"]

    P0 --> P1 --> P2 --> P3 --> P4 --> P5 --> P6 --> P7
```

### Phase 0: Baseline & Metrics Collection
- **Scope**: Capture visual and performance baselines before touching code.
- **Actions**:
  1. Generate reference PNGs of current Retro and Neo cards using `tools/card_preview.tscn`.
  2. Measure current frame time / GPU draw calls on desktop window mode.
  3. Document existing test failures: `test_theme_system.tscn` (action button geometry).
- **Verification**: Baseline PNG artifacts saved in `scratch/`.
- **Breakage Risk**: Zero (read-only phase).

### Phase 1: CardLook Resource Definition & ThemeManager Integration
- **Scope**: Create `CardLook.gd`, author `res://data/card_looks/retro.tres`, connect to `ThemeManager`.
- **Actions**:
  1. Implement `CardLook.gd` with exported properties matching Section 2.
  2. Create `retro.tres` populated with current retro measurements.
  3. Extend `ThemeManager.gd` with `get_card_look(theme_name: String) -> CardLook`.
  4. Replace `RETRO_THEMES` in `Card.gd` with lookup to `ThemeManager`.
- **Verification**: Headless boot (`godot --headless --path godot --quit`); unit test asserting `ThemeManager.get_card_look("retro")` resolves.
- **Breakage Risk**: Low. Fallback to existing behavior if look resource is missing.

### Phase 2: Unified Node Tree & Direct Labels (Retro Validation)
- **Scope**: Flatten `Card.tscn` hierarchy; position labels directly from `CardLook`.
- **Actions**:
  1. Remove container maze (`RetroStack`, `RetroMargin`, `RetroVBox`, `RetroHeader`, etc.).
  2. Place `YearLabel`, `TitleClip`, `ArtistClip` as direct children of `CardUI`.
  3. In `Card.gd`, apply label positions from `CardLook` using `u = size.x / 500.0`.
  4. Adapt marquee code to use existing static clips without runtime `_wrap_marquee` reparenting.
- **Verification**: Run `tools/card_geom.tscn`—assert that label rectangles match baseline positions within 0.5px. Run `test_card_labels.tscn`.
- **Breakage Risk**: Marquee text clipping issues if label sizes are miscalculated.

### Phase 3: Shaders Draw Cover, Borders, Note & Stripes
- **Scope**: Transfer drawing of non-text visuals from nodes/scripts into shaders.
- **Actions**:
  1. Add `sampler2D cover_texture` uniform to `card_front_vintage.gdshader`; sample and round-mask inside `cover_rect`.
  2. Delete `RetroCardDecor.gd` and `RetroNoteIcon.gd` nodes.
  3. Draw procedural note mark and stripes directly in shader pass.
  4. Fix unconditional `vint_paper` calculation bug in `card_front_vintage.gdshader`.
- **Verification**: Run `tools/card_preview.tscn` under `PREVIEW_THEME=retro`; compare generated PNG with Phase 0 baseline.
- **Breakage Risk**: Visual drift in corner stripes or note pip if math formulas differ.

### Phase 4: Dynamic Uniforms for Verdict, Hover & Rim
- **Scope**: Replace stylebox swaps and overlay panels with shader uniforms.
- **Actions**:
  1. Add `verdict_blend`, `verdict_mode`, and `hover_glow` uniforms.
  2. In `Card.gd`, update `show_verdict()` to tween `verdict_blend`.
  3. Update hover callbacks to tween `hover_glow`.
  4. Remove `GoldenRimHighlight` Panel node.
- **Verification**: Run `GameScene` in solo mode; place correct and incorrect cards; observe elastic verdict flash and golden hover rim.
- **Breakage Risk**: Verdict colors looking washed out if blended additively instead of mixed in sRGB.

### Phase 5: Editor Experience (`@tool` & Visual Guides)
- **Scope**: Implement live editor updates and non-intrusive guide drawings.
- **Actions**:
  1. Add `@tool` to `Card.gd`.
  2. Implement `EditorGuides` child node with `_draw()` executing only in editor hint.
  3. Wire `card_look.changed` to trigger preview refresh in editor.
- **Verification**: Open `Card.tscn` in Godot editor, adjust `year_text_rect` in inspector, observe labels and guide rectangles updating instantly.
- **Breakage Risk**: In-editor errors if singletons (`ThemeManager`, `SoundManager`) are accessed without `Engine.is_editor_hint()` guards.

### Phase 6: Neo Punk Migration
- **Scope**: Port Neo Punk (comic pop look) to the shader pipeline.
- **Actions**:
  1. Create `res://data/card_looks/neo.tres` (clean rounded rect, solid drop shadow, comic banner).
  2. Create `card_neo.gdshader` (or unified shader with styling parameters).
  3. Retire `CardFace`, `CardCover`, `CardYearBanner`, `CardRim` stylebox dependencies in `neo.tres`.
  4. Update `test_theme_system.gd` to test `CardLook` resource integrity instead of retired stylebox roles.
- **Verification**: `test_theme_system.tscn` passes clean; visual preview of Neo Punk matches Phase 0 baseline.
- **Breakage Risk**: Loss of quick theme tweaking in `neo.tres` if artists expect stylebox edits to work on cards.

### Phase 7: Optimization, Bake Evaluation & Optional Shader Flip
- **Scope**: Measure GPU draw costs and evaluate caching / 3D flip.
- **Actions**:
  1. Re-run GPU frame time benchmarks against Phase 0.
  2. If pixel fillrate is constrained on lower-end devices, evaluate paper bake (see Section 8).
  3. Evaluate transitioning 2D `scale:x` flip into a 3D vertex/fragment shader rotation.
- **Verification**: Final export build on Windows Desktop Forward+ platform.
- **Breakage Risk**: Increased memory usage if caching is implemented prematurely.

---

## 6. Testing, Verification & Export Integrity

### 6.1 Test Suite Matrix & Required Adjustments

| Test Suite | File | Expected Impact & Required Updates |
| :--- | :--- | :--- |
| **Theme System** | `tests/test_theme_system.gd` | Once Neo surfaces move to shaders, styleboxes `CardFace`, `CardBack`, `CardCover`, `CardRim`, `CardYearBanner`, `CardYearOk`, `CardYearKo` will no longer be styleboxes in `neo.tres`. We will create a dedicated `test_card_shader_look.gd` to validate `CardLook` integrity and update `test_theme_system` to focus on typography roles (`CardTitle`, `CardArtist`, etc.). |
| **Card Labels** | `tests/test_card_labels.gd` | Verify `year_lbl`, `title_lbl`, `artist_lbl` text assignments. |
| **Opponent Seat** | `tests/test_opponent_seat.gd` | Currently checks `card.find_child("PatternRect")` and `card.flip_lbl`. If the pattern texture and flip tag become shader-drawn, update this test to inspect the shader material parameters or preserve virtual accessors. |
| **Scene Loading** | `tests/test_scene_loading.gd` | Verifies `Card.tscn` instantiates cleanly and enters tree without warnings. |
| **Musicabanda Tests** | `tests/test_musicabanda_*.gd` | Asserts `card.title_lbl.modulate.a` and `card.artist_lbl.modulate.a` mask correctly. Must continue passing without modification. |

### 6.2 Visual Verification Protocol (Non-Headless)
Godot headless mode (`--headless`) disables rendering and shader execution completely. Visual verification cannot rely on headless tests alone:
- **Interactive Tool**: `res://tools/card_preview.tscn` renders real cards to an offscreen `SubViewport` and outputs an uncompressed PNG.
- **Verification Command**:
  ```bash
  PREVIEW_THEME=retro PREVIEW_OUT=/tmp/card_retro.png /Applications/Godot.app/Contents/MacOS/Godot --path godot res://tools/card_preview.tscn
  PREVIEW_THEME=neo PREVIEW_OUT=/tmp/card_neo.png /Applications/Godot.app/Contents/MacOS/Godot --path godot res://tools/card_preview.tscn
  ```
- Compare generated output against Phase 0 baselines using visual diffs.

### 6.3 Export & PCK Packaging Validation
Per `AGENTS.md`, missing shader dependencies in the exported PCK silently break the card.
- In `godot/export_presets.cfg`, `export_filter` is set to `"all_resources"`.
- Godot 4.7 packages `.gdshaderinc` files when they have associated `.uid` files and are referenced via `#include`.
- **Validation Step**: Produce a test export (`--export-release "Windows Desktop" /tmp/Musicster.exe`) and verify that `vintage_common.gdshaderinc`, all card shaders, and `res://data/card_looks/*.tres` are present in the packed PCK index.

---

## 7. Risks, Edge Cases & Hidden Dependencies

1. **Direct Property Access from Other Scenes**:
   - `MusicabandaScene.gd` explicitly manipulates `card.title_lbl.modulate.a` and `card.artist_lbl.modulate.a`.
   - `CardUI` MUST keep `title_lbl: Label` and `artist_lbl: Label` as public member variables with identical names.
2. **Tooltip Handling**:
   - `MusicabandaScene` and `MusicQuizScene` assign `card.tooltip_text`. Because `CardUI` inherits from `Control`, preserving `Control.tooltip_text` is automatic, provided mouse filters on child rects are set to `MOUSE_FILTER_IGNORE`.
3. **Container Sorting Fights**:
   - As documented in ARCHITECTURE §6, containers re-assert child positions. Because `YearLabel`, `TitleClip`, and `ArtistClip` will be direct children of `CardUI` (a plain `Control`), Godot containers will **never** sort or displace them. They stay strictly at their `CardLook` pixel offsets.
4. **Flip Animation Midway Swap**:
   - The Balatro flip tween scales `scale:x` from `1.0` down to `0.0`, swaps visibility/textures at the midpoint, and springs back out to `1.0`. In a shader-driven setup, this swap must update uniforms or texture samplers cleanly without causing a single-frame flash.

---

## 8. Open Decisions (To Decide with Dr. GanjaWeed)

The following design decisions are intentionally left open for alignment with Dr. GanjaWeed.

### Decision A: Visual Effects Scope & Text Layering

#### Context & Problem
We want to support rich visual effects:
- **Card Foil / Holographic Shimmer**
- **Verdict Glow Flash**
- **Theft Dissolve** (disintegrating particles when stolen)
- **Ink Wear Eating Text**: In vintage cards, aging paper eats away at the printed ink of the title and artist.

#### The Architectural Crossroads:
1. **Path 1: Labels Direct on Top of Shader (Lightweight)**
   - Labels sit in standard 2D space above `CardSurface`.
   - *Pros*: Zero render-target overhead; crystal-clear text; native TextServer fallback and font rendering.
   - *Cons*: Visual effects (foil shimmer, dissolve, ink wear) live in `CardSurface` and therefore render **underneath** the text. Text always looks cleanly printed on top unless an individual shader material is applied to each Label.
2. **Path 2: Full Composition Pass via SubViewport (Complete Visual Integration)**
   - Text is rendered into an internal `SubViewport` (or texture buffer); a master composite shader renders paper, text, foil, and wear in a single unified pass.
   - *Pros*: Holographic foil shines over text; wear chips away at text ink seamlessly; dissolve affects the whole card as a single unit.
   - *Cons*: Allocates a viewport/texture per card; increases VRAM usage; potential text blurring if viewport resolution doesn't match display pixel grid.

#### Strong Warning on `SCREEN_TEXTURE` & `CanvasGroup`
We advise **against** using `hint_screen_texture` or `CanvasGroup`:
- `CanvasGroup` forces Godot to allocate an offscreen backbuffer the size of the node bounding box on every frame, causing significant GPU blit overhead when multiple cards are on screen.
- `SCREEN_TEXTURE` requires a full-screen framebuffer copy, which causes severe fillrate penalties on integrated GPUs.

#### Antigravity Recommendation:
> **Start with Path 1**. Keep Labels as direct children over `CardSurface`.
> For ink wear on text, apply a lightweight `canvas_item` shader to the Labels that samples the same shared noise functions in card-local coordinates. This gives us 95% of the aesthetic fidelity at 10% of the technical complexity, with zero viewport allocation overhead.

---

### Decision B: Paper & Wear Baking vs. Procedural Evaluation

#### Context & Problem
Currently, `card_front_vintage.gdshader` executes multiple 5-octave FBMs, Voronoi crackle, and noise layers on every pixel, every frame. Because a song's card data (and seed) is completely static throughout a match, evaluating this heavy procedural pipeline 60 times per second is computational waste.

#### Options:
1. **Option 1: Bake Paper & Wear Once to Texture**
   - On card setup, render the base procedural paper and wear map once into a tiny `SubViewport` or `Image`, then sample it as a static texture during gameplay.
   - *Trade-off*: Seed quantization. If we pre-bake ~32 distinct wear texture variations, each card looks unique and peer synchronization remains deterministic, while frame cost drops to a simple texture fetch.
2. **Option 2: Keep Full Procedural Shaders (Optimized)**
   - Retain procedural execution, but optimize math: cut FBM octaves from 5 to 3 on mobile/low-end, and eliminate the unconditional `vint_paper` duplicate call in Pass 2.

#### Antigravity Recommendation:
> **Measure First**. Do NOT implement baking by default.
> In Phase 0, we must measure the real-world GPU frame times on desktop. If the optimized shader from Phase 3 easily maintains solid 60+ FPS across all 8 table seats, baking is unnecessary complexity. If GPU fillrate bottlenecks, we introduce the 32-seed bake cache as an optimization in Phase 7.
