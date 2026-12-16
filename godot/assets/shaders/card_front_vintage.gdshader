// Retro card front — aged 1970s paper sleeve.
//
// ONE shader, TWO passes (the `overlay_pass` uniform):
//   overlay_pass = false -> on `RetroFront` (under the labels and the frames): OPAQUE paper
//                         + the diagonal stripes.
//   overlay_pass = true  -> on `RetroWear`, a transparent sibling drawn on top of everything:
//                         ONLY THE WEAR.
// Paper and wear come from vintage_common.gdshaderinc, the SAME file the back uses: same
// colours, same wear map, same layers, same paper_seed => same paper.
shader_type canvas_item;

#include "res://assets/shaders/vintage_common.gdshaderinc"
#include "res://assets/shaders/card_foil_common.gdshaderinc"

uniform bool overlay_pass = false;
group_uniforms Driven_by_code_do_not_edit;
uniform vec2 card_size = vec2(140.0, 210.0);           // real pixels of RetroFront
uniform vec4 cover_rect = vec4(-1.0, -1.0, 0.0, 0.0);  // x, y, w, h in pixels (RetroFront local space)
uniform sampler2D cover_texture : hint_default_white;
uniform bool has_cover = false;
uniform vec4 note_pip_rect = vec4(0.0, 0.0, 0.0, 0.0); // x, y, w, h px (RetroFront local)
uniform float verdict_blend : hint_range(0.0, 1.0) = 0.0;
uniform int verdict_mode = 0; // 0=none,1=OK,2=KO
uniform float hover_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 frame_rect = vec4(0.0, 0.0, 0.0, 0.0);    // px: the look's cover_rect, where the inner ring sits
uniform float frame_thickness = 10.71;                 // design units: CardLook.cover_frame_thickness
uniform vec4 badge_rect = vec4(0.0, 0.0, 0.0, 0.0);    // px (RetroFront local); zero = no genre badge
uniform vec4 badge_color : source_color = vec4(0.94, 0.89, 0.78, 1.0); // fill, from CardLook.genre_badge_color
group_uniforms;
// The genre badge is an ink stamp: this ring of note ink around the fill, in design units.
uniform float badge_ring_width = 6.0;

// Two concentric rings frame the cover, with paper between them and the art: the outer one sits
// `frame_thickness` outside the look's cover_rect, the inner one on it, and the art starts
// `frame_thickness` inside. Design units (the card is 500 wide).
uniform float frame_line_width = 7.14;
uniform vec4 frame_outer_color : source_color = vec4(0.651, 0.227, 0.180, 1.0); // brick red
uniform vec4 frame_inner_color : source_color = vec4(0.122, 0.435, 0.420, 1.0); // teal
uniform float frame_outer_radius = 17.86;
uniform float frame_inner_radius = 14.29;
uniform float cover_wear : hint_range(0.0, 1.0) = 0.35; // how much wear lands on the cover art
uniform float cover_corner_radius = 4.0;               // design units
uniform vec4 note_ink_color : source_color = vec4(0.12, 0.12, 0.12, 1.0);

// Interactive uniforms (Phase 4).
uniform vec4 verdict_ok_color : source_color = vec4(0.18, 0.78, 0.34, 1.0);
uniform vec4 verdict_ko_color : source_color = vec4(0.91, 0.22, 0.27, 1.0);
uniform vec4 hover_rim_color : source_color = vec4(1.0, 0.85, 0.2, 1.0);
uniform float hover_rim_thickness = 7.0; // design-ish px in card local? scaled by u internally

// Diagonal bands in the bottom-right corner (bottom-left -> top-right), drawn in pass 1.
// If RetroDecor already draws its own bands, set draw_stripes = false.
uniform bool draw_stripes = true;
uniform float stripe_width = 26.0;                     // design units, per band (5 bands)
uniform vec4 stripe_red     : source_color = vec4(0.729, 0.200, 0.133, 1.0); // the one furthest from the corner
uniform vec4 stripe_orange  : source_color = vec4(0.851, 0.435, 0.141, 1.0);
uniform vec4 stripe_mustard : source_color = vec4(0.839, 0.667, 0.200, 1.0);
uniform vec4 stripe_teal    : source_color = vec4(0.176, 0.427, 0.510, 1.0);
uniform vec4 stripe_navy    : source_color = vec4(0.114, 0.200, 0.322, 1.0); // the one nearest the corner

// Local pixel coordinates: they work both on a ColorRect and on a PanelContainer's stylebox.
varying vec2 v_px;
// The node's modulate reaches the shader only through the vertex colour: writing COLOR in
// fragment() would drop it, so a dimmed or faded card would stay opaque.
varying float v_modulate_alpha;
void vertex() {
	v_px = VERTEX;
	v_modulate_alpha = COLOR.a;
}

void fragment() {
	// --- scale: everything in "design units" (card is 500 units wide); detail >= ~1 px ---
	float u = card_size.x / 500.0;
	float px_u = 1.0 / u;
	float feat = max(1.0, px_u);
	float aa = 0.75 * px_u;
	vec2 px = v_px;
	vec2 q = px / u;
	vec2 qf = q / feat;
	vec2 size = card_size / u;
	vec2 p = q - size * 0.5;
	vec2 off = vint_offset();

	float d = sd_round_box(p, size * 0.5, corner_radius);
	if (d > 4.0 * feat + aa || v_modulate_alpha <= 0.0) {
		discard;
	}
	float depth = -d;
	float alpha = vint_alpha(d, qf, off, feat, aa);
	if (alpha <= 0.0) {
		discard;
	}
	float wear = vint_wear(q, size, depth, off);

	if (!overlay_pass) {
		// ============ PASS 1: paper + bands + internal multi-layer foil ============
		FoilSample fs = foil_evaluate(q, size, feat);
		vec3 paper = vint_paper(q, qf, px, depth, wear, off, feat);
		vec3 col = foil_apply_surface(paper, fs, foil_paper_weight, 0.42);
		// Cover art sampled directly in the shader; keep aspect ratio and center inside cover_rect.
		if (cover_rect.z > 0.0) {
			vec2 tex_sz = vec2(textureSize(cover_texture, 0));
			vec2 cover_sz = cover_rect.zw;
			float scale = (tex_sz.x > 0.0 && tex_sz.y > 0.0) ? min(cover_sz.x / tex_sz.x, cover_sz.y / tex_sz.y) : 1.0;
			vec2 draw_sz = tex_sz * scale;
			vec2 c_off = (cover_sz - draw_sz) * 0.5;
			vec2 uv = (px - (cover_rect.xy + c_off)) / draw_sz;
			if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
				vec2 lp = px - (cover_rect.xy + c_off + draw_sz * 0.5);
				float dd = sd_round_box(lp, draw_sz * 0.5, cover_corner_radius * u);
				if (dd < 0.0) {
					vec3 art_c = texture(cover_texture, uv).rgb;
					col = foil_apply_art(art_c, fs, foil_art_weight);
				}
			}
		}
		// The cover frame: two printed rings, the outer brick red, the inner teal.
		if (frame_rect.z > 0.0 && frame_line_width > 0.0) {
			vec4 fr = frame_rect / u;
			vec2 fc = fr.xy + fr.zw * 0.5;
			float d_outer = sd_round_box(q - fc, fr.zw * 0.5 + vec2(frame_thickness), frame_outer_radius);
			float d_inner = sd_round_box(q - fc, fr.zw * 0.5, frame_inner_radius);
			float on_outer = smoothstep(aa, -aa, d_outer) * smoothstep(-aa, aa, d_outer + frame_line_width);
			float on_inner = smoothstep(aa, -aa, d_inner) * smoothstep(-aa, aa, d_inner + frame_line_width);
			vec3 f_outer = foil_apply_surface(frame_outer_color.rgb, fs, foil_rim_weight, 0.5);
			vec3 f_inner = foil_apply_surface(frame_inner_color.rgb, fs, foil_rim_weight, 0.5);
			col = mix(col, f_outer, on_outer);
			col = mix(col, f_inner, on_inner);
		}
		// Procedural note pip (replaces RetroNoteIcon Control).
		if (note_pip_rect.z > 0.0) {
			vec2 lp = px - note_pip_rect.xy;
			float w = note_pip_rect.z;
			float h = note_pip_rect.w;
			if (lp.x >= 0.0 && lp.x <= w && lp.y >= 0.0 && lp.y <= h) {
				float head_r = w * 0.26;
				vec2 head_c = vec2(head_r * 1.25, h - head_r * 1.2);
				float stem_x = head_c.x + head_r * 0.92;
				vec2 stem_top = vec2(stem_x, h * 0.12);
				float stem_half = max(0.5, w * 0.05);
				float on_stem = (abs(lp.x - stem_x) <= stem_half &&
				                 lp.y >= stem_top.y && lp.y <= head_c.y) ? 1.0 : 0.0;
				float on_head = (length(lp - head_c) <= head_r) ? 1.0 : 0.0;
				vec2 f0 = stem_top;
				vec2 f1 = stem_top + vec2(head_r * 1.5, head_r * 0.7);
				vec2 f2 = stem_top + vec2(head_r * 1.15, head_r * 1.7);
				vec2 f3 = stem_top + vec2(0.0, head_r * 1.0);
				vec2 pts[4] = vec2[](f0, f1, f2, f3);
				bool in_flag = false;
				int j = 3;
				for (int i = 0; i < 4; j = i, i++) {
					if (((pts[i].y > lp.y) != (pts[j].y > lp.y)) &&
					    (lp.x < (pts[j].x - pts[i].x) * (lp.y - pts[i].y) / (pts[j].y - pts[i].y) + pts[i].x)) {
						in_flag = !in_flag;
					}
				}
				float on_flag = in_flag ? 1.0 : 0.0;
				if (on_stem > 0.0 || on_head > 0.0 || on_flag > 0.0) {
					col = foil_apply_surface(note_ink_color.rgb, fs, foil_banner_weight, 0.45);
				}
			}
		}
		// Genre badge: an ink stamp painted after the cover, so it can sit on the art's corner;
		// Card.gd lays the family's icon on it. The wear pass ages it like the rest of the sleeve.
		if (badge_rect.z > 0.0) {
			vec4 gr = badge_rect / u;
			vec2 gc = gr.xy + gr.zw * 0.5;
			float grad = min(gr.z, gr.w) * 0.5;
			float dist = length(q - gc);
			col = mix(col, note_ink_color.rgb, 1.0 - smoothstep(grad - aa, grad + aa, dist));
			col = mix(col, badge_color.rgb, 1.0 - smoothstep(grad - badge_ring_width - aa, grad - badge_ring_width + aa, dist));
		}
		if (draw_stripes) {
			float s = ((size.x + size.y) - (q.x + q.y)) * 0.70710678;
			s += (vnoise(q * 0.1 + off * 0.5) - 0.5) * feat;
			float in_s = smoothstep(-aa, aa, s) * (1.0 - smoothstep(-aa, aa, s - 5.0 * stripe_width));
			int idx = int(clamp(floor(s / stripe_width), 0.0, 4.0));
			vec3 sc = stripe_navy.rgb;
			if (idx == 1) sc = stripe_teal.rgb;
			else if (idx == 2) sc = stripe_mustard.rgb;
			else if (idx == 3) sc = stripe_orange.rgb;
			else if (idx == 4) sc = stripe_red.rgb;
			sc = foil_apply_surface(sc, fs, foil_wedge_weight, 0.55);
			float dens = 0.85 + 0.15 * fbm(q * 0.05 + off * 3.0);
			col = mix(col, sc, in_s * dens * 0.95);
		}
		// Hover rim glow.
		if (hover_glow > 0.0) {
			float rim = smoothstep(-hover_rim_thickness, 0.0, d);
			col = mix(col, hover_rim_color.rgb, rim * hover_glow * 0.85);
		}
		// Verdict flash (green/red) over the whole card.
		if (verdict_blend > 0.0 && verdict_mode > 0) {
			vec3 vc = (verdict_mode == 1) ? verdict_ok_color.rgb : verdict_ko_color.rgb;
			col = mix(col, vc, verdict_blend * 0.22);
		}
		COLOR = vec4(col, alpha * v_modulate_alpha);
	} else {
		// ============ PASS 2: wear over everything ============
		// the cover gets less wear so it stays readable
		float in_cover = smoothstep(-1.0, 1.0, min(
			min(px.x - cover_rect.x, cover_rect.x + cover_rect.z - px.x),
			min(px.y - cover_rect.y, cover_rect.y + cover_rect.w - px.y)));
		float cw = mix(1.0, cover_wear, in_cover);
		float sw = mix(1.0, 0.7, in_cover);
		// Paper base is approximated in the wear pass: full vint_paper() is not needed here,
	// which used to run unconditionally and double the front math.
	vec3 paper = paper_cream.rgb;
	vec4 ov = vint_wear_layers(px, q, qf, size, p, off, depth, wear, feat, px_u, paper, cw, sw);
		COLOR = vec4(ov.rgb, ov.a * alpha * v_modulate_alpha);
	}
}