# Card Look Editor Guide (for artists)

Everything that makes a card look the way it does for one **card skin** lives in ONE resource:
`godot/data/card_looks/<skin>.tres` (`neo.tres`, `vintage.tres`). Since 2026-10-18 the look no longer
follows the UI theme: `data/card_skins/catalog.tres` lists the skins and each player picks one in
Settings (`docs/ARCHITECTURE.md`, "Card skins").

## 1. What you edit, and where

Open the `.tres` in the inspector. It has two kinds of values and nothing else:

| Group | What it is |
| :--- | :--- |
| **Materials** — `front_material`, `back_material`, `wear_material` | The shader materials that paint each face. Click one to edit wear, outline widths, wedge size... The accent colours (wedges, banner) are in the **Colours** group below. |
| **Silhouette & Cover**, **Header & Text Layout** | Where things sit: card corner radius, cover rect, year banner, title/artist rects and alignment. |

Rects are in **design units**: the card is 500 wide, 750 tall (a 140 px card has 0.28 px per
unit). They keep their meaning at any card size.

A look with a `wear_material` is laid out as the vintage sleeve (framed cover, note pip). A look
without one is the comic front. `wear_material` is a second pass over the labels: leave it empty
unless the shader needs it.

## 2. Previewing: the editor shows the game's card

Open `scenes/ui/Card.tscn`. The card resolves the same look the game uses for the default theme
(autoloads do not run in the editor, so it cannot follow the Settings theme) and **repaints as
you edit** the look or any of its materials. There is no hidden step between what you see and
what ships: the code path is the same.

To preview another look (e.g. `retro.tres`) drag it into the `Card` node's `Card Look` slot. It is
an override for previews: leave it empty in committed scenes so the theme decides.

Coloured guides (cover, year, artist, title) are drawn over the card in the editor only.

## Text: rects and style

All three lines (year, title, artist) are configured in the look:
- **Where:** `year_text_rect`, `title_text_rect`, `artist_text_rect` (and alignment) in
  "Header & Text Layout". The year rect is independent from `year_banner_rect`, the block the shader
  draws behind it.
- **How:** **Text Style** group, one `CardTextStyle` per line: font (empty = the theme role's font),
  size in px, colour, outline size and colour. Click a style to edit it.
The editor card follows every change. Defaults for new looks come from the theme roles `CardYear`,
`CardTitle`, `CardArtist`, which only supply the font when a style leaves it empty.

## 3. The year banner is a shader

The neo year banner (coloured block, outline, hard shadow) is painted by `card_neo.gdshader`;
there is no panel and no theme role for it. Its **position** is `year_banner_rect` in the look; its
**fill** is the look's `banner_color` (see "Colours" below), its outline the front material's
`ink_color` and `banner_border_width`, and `verdict_ok_color` / `verdict_ko_color` give the fill
after a reveal. The `YearBanner` node in `Card.tscn` only positions the year label on top of it.

## Colours: pickers on the look (shared with the UI palette)

The **Colours** group of the look holds the neo card's two accents, which are also the palette tokens of `themes/neo.tres` (`test_theme_system` checks that the card look and the UI theme stay in sync):
- `wedge_color` (default cyan `#00D7EB`): the corner wedges of the front **and** of the back, and the
  placeholder record shown while a card has no cover. One value, so the two faces always match.
- `banner_color` (default purple `#8C46F2`): the year banner. The colour of the year text is
  `year_style.font_color` under **Text Style** (cream on the purple banner).

`Card.gd` writes both into each card's copy of the materials (`wedge_color` on front and back,
`banner_color` on the front), which is why those uniforms sit under "Driven by code do not edit"
and the authored materials carry no copy of them. Retro looks ignore them (their shaders have
their own paper colours). The editor card repaints as you move the picker.

Editor guides: `Card` has a **Show Layout Guides** checkbox (Editor Preview group) to hide the
coloured rectangles drawn over the card in the scene view.

## 4. "Driven by code do not edit"

Each shader lists, under this inspector group, the uniforms `Card.gd` writes for every card
(`card_size`, `cover_rect`, `cover_texture`, `paper_seed`, hover/verdict blend, and the corner
radii that come from the look). Editing them has no lasting effect: change the corner radius in
the look's **Silhouette & Cover** instead.

## 5. The materials are never written by the game

Each card works on its own copy of the materials, so playing or previewing never dirties the
`.tres`. Only your inspector edits change it. The card also strips its runtime materials from
`Card.tscn` when the editor saves it, so saving the scene does not embed them.

## 6. Visual verification (real window, not headless)

    PREVIEW_THEME=retro PREVIEW_OUT=/tmp/retro.png godot --path godot res://tools/card_preview.tscn
    PREVIEW_THEME=neo   PREVIEW_OUT=/tmp/neo.png   godot --path godot res://tools/card_preview.tscn

Then, because the editor is not the shipped game, check a real export (AGENTS.md).
