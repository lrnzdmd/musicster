# Full-Shader Card: Rendering Every Card as a Rect With Shaders

> **Status: Proposal / Draft Idea — nothing implemented.**
> No code in this document has been written. It records an idea raised on 2026-10-14 and the
> honest cost of each part, so the next decision is informed rather than enthusiastic.
> `docs/HANDOUT.md` still describes what actually shipped.
>
> **Target:** `godot/scenes/ui/Card.tscn`, `godot/scenes/ui/Card.gd`,
> `godot/assets/shaders/`, `godot/themes/retro.tres`, `godot/themes/neo.tres`
> **Authors:** Dr. GanjaWeed & Antigravity

---

## 1. The idea

Today the retro card is already mostly shader-drawn, but it is a **hybrid**: the paper and
the wear come from shaders, while the layout is still made of real scene nodes.

| Today | Node | Owned by |
| :--- | :--- | :--- |
| paper, wear | `card_front_vintage.gdshader` + `card_back_vintage.gdshader`, both including `vintage_common.gdshaderinc` | shader |
| wear overlay | `RetroWear` (`ColorRect`, second pass) | shader |
| paper fibres, diagonal bands | `RetroCardDecor.gd` | script |
| note icon | `RetroNoteIcon.gd` | script |
| 3 concentric frames | `RetroFrameOuter` / `RetroFrameMid` / `RetroCover` styleboxes | theme role |
| album art | `RetroArt` (`TextureRect`) | theme role |
| year, artist, title | three `Label`s | theme role |
| marquee | runtime clipping `Control`s + `label.position.x` | script |

The proposal is to collapse all of it: **one shader, one or two rects, everything else gone.**
The stated motivations are that the card becomes one draw item, that the wear composites over
the text inside the same pass, and that the cover art belongs to the paper rather than sitting
on top of it.

## 2. What it buys, and what it costs, part by part

| Piece | Can live in the shader? | Difficulty | Note |
| :--- | :--- | :--- | :--- |
| cover art | yes | **easy** | `uniform sampler2D`, ~15 lines |
| paper, wear, frames, bands | yes | **already done** | the shaders exist |
| note icon, torn edge, verdict tint | yes | **easy** | SDFs and shapes |
| shadow, flip, hover, scale, focus | **no** | — | these are `Control` properties and must stay |
| marquee | yes | **trivial** | see §4 |
| **text** | yes | **medium → hard** | see §3 |

## 3. Text: three levels, and only one is really "writing text in the shader"

**Level 1 — `Label` plus a shader drawn over it.** This is what ships today: the text is a
child `Label`, the wear pass is a sibling drawn after it and eats its ink. Zero work, and it
already delivers most of the visual result.

**Level 2 — text as a texture, sampled by the shader.** Render the labels into an `Image` at a
multiple of the design size, hand it to the shader as a `uniform sampler2D`, and composite it
inside the same fragment as the paper and the wear. The marquee becomes a `scroll_x` uniform.
**This is the sweet spot.**

**Level 3 — a real glyph atlas (MSDF) sampled in the shader.** Take the atlas and the metrics
from the font, lay the run out, and draw glyph by glyph in the fragment. This is the literal
reading of "write the text in the shader", and it is the one that costs: no shaping, no bidi,
no automatic kerning, no `clip_text` or ellipsis, a per-card uniform array to upload, and font
data that has to be queried on the main thread. Exact APIs for pulling an MSDF atlas out of a
`FontFile` still need verifying.

**Level 3 buys nothing that matters here.** The goal is for the wear to eat the ink *inside
the same pass*, and Level 2 already does that, because there the text is inside the fragment.

## 4. The marquee gets simpler, which is the surprise

The marquee is today the most fragile code in the card: every label gets wrapped in a
runtime-created clipping `Control`, `label.size` and `position.x` are recomputed, the resting
alignment has to be remembered per label, and `size_flags` fight the `VBoxContainer`. Roughly
80 lines in `Card.gd`.

In a shader it is **one uniform**: `uv.x + scroll_x`, with a tween driving the value. The
wrapping, the clip and the centred resting state all disappear. It is the only part of this
proposal that gets *cheaper* rather than more expensive.

## 5. The cover art is the best value in the whole plan

`uniform sampler2D cover_tex : source_color` plus one `set_shader_parameter` per card when
`ArtCache` finishes downloading. The only real caveats are reimplementing what
`TextureRect.expand_mode` / `stretch_mode` do today (trivial in the fragment) and remembering
that the art has more life inside the real card than it had as a node of its own.

## 6. Costs that do not show up in the numbers

1. **The theme stops owning the card.** There is already a documented exception for the three
   retro shaders (ARCHITECTURE §5, "The one look that is not a role"). Full-shader makes the
   *entire* card that exception. To keep the invariant alive the palette would have to be
   pushed from theme roles into shader uniforms — one `set_shader_parameter` per colour, free
   at runtime, and arguably more consistent than today.
2. **Inspection gets worse.** Opening `Card.tscn` currently shows the structure. With
   everything in one shader, debugging becomes "look at a picture and guess". `tools/theme_audit.gd`
   and `tests/test_theme_system.tscn` would both need reworking.
3. **Memory (Level 2).** A 3× text texture is roughly 170 KB per card. Sharing identical
   strings mitigates it, but on a full timeline it is not free.
4. **The fragment cost does not go down.** One card becomes 1–2 draw items instead of ~8, which
   is cheaper in draw calls, but the heavy 5-octave `fbm` work is still per pixel. This risk is
   already flagged in `HANDOUT.md`; full-shader does not remove it, it only reshapes it.
5. **Reimplementing what `Label` gives away.** Subpixel positioning, hinting, ellipsis,
   overflow behaviour, and text selection are all free today and all have to be rebuilt by
   hand at Level 3.

## 7. Proposed phases

**Phase 1 — cover art in the front shader.** Add the sampler, drop `RetroArt` and `RetroCover`.
Small and fully reversible, and it immediately answers the real question: does the text read
worse once it is no longer a separate object? Half a day.

**Phase 2 — text at Level 2.** Text as a texture plus a `scroll_x` uniform, and the ~80 lines
of marquee scaffolding deleted. This is the big one, but the hard part is texture lifetime and
resolution, not the shader.

**Phase 3 — Level 3, only if justified.** Only worth it if the text ever needs to be
selectable or indexable. It is not, today.

## 8. Verdict

Feasible, and Phase 1 plus Phase 2 deliver most of the idea at a fraction of the cost of doing
it "properly". Level 3 is the expensive reading of the question and the one with the least to
show for it.

Before starting, one question worth answering first: **do we still want an artist to be able to
redesign the card from `retro.tres` without touching GLSL?** Full-shader answers that no —
the roles become a way to pass colours to a shader. That is a legitimate choice, but it should
be made on purpose rather than discovered after the work is done.