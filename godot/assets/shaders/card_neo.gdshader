// Neo card FRONT - flat, thick black outline, 45-degree wedges, framed cover with a hard
// offset shadow. Same language as card_back_neo.gdshader: same cream, same wedge colour, same ink,
// same outline width and corner radius, same wedge cuts (mirrored, as on a real card turned over).
// The two accent colours (wedges, year banner) come from the CardLook, not from this material.
//
// Parameters are the same as before (card_size, cover_rect, cover_texture, card_bg, banner_color,
// cover_border, ink_color, card_corner_radius, cover_corner_radius) plus a few optional ones.
// Everything is drawn in design units (card width = 500), so it scales with the card.
// Reuses vintage_common.gdshaderinc for its helpers (sd_round_box, hash21, vnoise, rot...).
shader_type canvas_item;

#include "res://assets/shaders/vintage_common.gdshaderinc"
#include "res://assets/shaders/card_foil_common.gdshaderinc"

group_uniforms Driven_by_code_do_not_edit;
uniform vec2 card_size = vec2(140.0, 210.0);
uniform vec4 cover_rect = vec4(0.0, 0.0, 0.0, 0.0);   // px in card space: x, y, w, h (album art area)
uniform sampler2D cover_texture : hint_default_white;
uniform bool has_cover = false;
uniform float card_corner_radius = 38.0;
uniform float cover_corner_radius = 8.0;
uniform vec4 banner_rect = vec4(0.0, 0.0, 0.0, 0.0);   // px in card space; zero = no banner
uniform float banner_scale = 1.0;                         // verdict pop
uniform int banner_verdict = 0;                           // 0 = none, 1 = right, 2 = wrong
uniform vec4 badge_rect = vec4(0.0, 0.0, 0.0, 0.0);    // px in card space; zero = no genre badge
// Accent colours: picked in the CardLook ("Colours" group), written here by Card.gd.
uniform vec4 wedge_color  : source_color = vec4(0.000, 0.843, 0.922, 1.0);  // cyan: corner wedges + placeholder
uniform vec4 banner_color : source_color = vec4(0.549, 0.275, 0.949, 1.0);  // purple: year banner fill
uniform vec4 badge_color  : source_color = vec4(0.957, 0.922, 0.839, 1.0);  // cream: genre badge fill
group_uniforms;
// The year banner is drawn here and nowhere else (the label sits on top of it). Its rect comes
// from CardLook.year_banner_rect; its fill is banner_color, or a verdict colour after the reveal.
uniform vec4 verdict_ok_color : source_color = vec4(0.176, 0.804, 0.373, 1.0);
uniform vec4 verdict_ko_color : source_color = vec4(1.000, 0.165, 0.427, 1.0);

// Defaults match card_back_neo.gdshader so both sides of a card use the same colours.
uniform vec4 card_bg      : source_color = vec4(0.957, 0.922, 0.839, 1.0);  // cream
uniform vec4 cover_border : source_color = vec4(0.067, 0.067, 0.075, 1.0);  // cover frame + shadow
uniform vec4 ink_color    : source_color = vec4(0.067, 0.067, 0.075, 1.0);  // card outline + banner outline

// Design units (card width = 500). NOTE: card_corner_radius used to be in pixels; it is in
// design units now, like the back, so the two corners match at any card size.
uniform float card_border_width = 11.0;     // same thick outline as the back
uniform float cover_frame_width = 6.0;      // black frame around the art
uniform float cover_shadow_offset = 8.0;    // hard offset shadow of the cover (and 70% on the banner)
uniform float banner_border_width = 5.0;
uniform float wedge_scale : hint_range(0.0, 1.5) = 1.0;  // size of the wedges (0 = none)
uniform bool show_screws = false;           // the back's corner screws; needs free corners to look good

const float INNER_GAP = 13.0;               // cream gap between the outline and the wedges
const float SCREW_INSET = 62.0;

varying vec2 v_px;
// The node's modulate reaches the shader only through the vertex colour: writing COLOR in
// fragment() would drop it, so a dimmed or faded card would stay opaque.
varying float v_modulate_alpha;
void vertex() {
	v_px = VERTEX;
	v_modulate_alpha = COLOR.a;
}

// ---------- helpers (the shared include already has sd_round_box, hash21, vnoise, rot) ----------
float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

// signed distance of a triangle (negative inside), any winding
float sd_tri(vec2 p, vec2 a, vec2 b, vec2 c) {
	vec2 e0 = b - a;
	vec2 e1 = c - b;
	vec2 e2 = a - c;
	float s = (e0.x * e1.y - e0.y * e1.x > 0.0) ? 1.0 : -1.0;
	float d0 = dot(p - a, normalize(vec2(e0.y, -e0.x)) * s);
	float d1 = dot(p - b, normalize(vec2(e1.y, -e1.x)) * s);
	float d2 = dot(p - c, normalize(vec2(e2.y, -e2.x)) * s);
	return max(d0, max(d1, d2));
}

// anti-aliased coverage from a signed distance (negative = inside)
float cov(float d, float aa) {
	return 1.0 - smoothstep(-aa, aa, d);
}

// tapered groove highlight, same as the back
float groove(float r, float a, float ac, float rk, float hw, float len, float curve, float aa) {
	float da = mod(a - ac + 3.14159265, 6.2831853) - 3.14159265;
	float t = clamp(abs(da) / len, 0.0, 1.0);
	float taper = sqrt(max(1.0 - t * t, 0.0));
	float dist = abs(r - (rk + curve * da)) - hw * taper;
	dist = max(dist, (abs(da) - len) * r);
	return cov(dist, aa);
}

vec3 draw_screw(vec3 col, vec2 q, vec2 c, float ang, float aa, vec3 black, vec3 cream) {
	vec2 pp = q - c;
	float r = length(pp);
	col = mix(col, black, cov(r - 24.0, aa));
	col = mix(col, cream, cov(r - 15.0, aa));
	vec2 rp = rot(pp, ang);
	float slot = max(abs(rp.y) - 2.6, abs(rp.x) - 13.0);
	return mix(col, black, cov(slot, aa));
}

// shown inside the frame while no cover texture is set: the back's record, in miniature.
// When foil is active on the art layer, the corner background and center label shimmer with the
// TCG holo pattern while the black vinyl disc exhibits real anisotropic conical LP diffraction
// along its concentric grooves!
vec3 placeholder(vec2 lp, float side, float aa, vec3 accent, vec3 black, vec3 cream, FoilSample fs) {
	float R = side * 0.42;
	float r = length(lp);
	float a = atan(lp.y, lp.x);

	vec3 c_accent = foil_apply_surface(accent, fs, foil_art_weight * 1.15, 0.45);
	vec3 c_cream = foil_apply_surface(cream, fs, foil_art_weight * 0.85, 0.35);

	// Glossy black vinyl body with concentric conical diffraction flares when foiled
	vec3 c_black = black;
	if (foil_active && foil_art_weight > 0.001 && foil_intensity > 0.001) {
		float light_ang = atan(light_pos.y - 0.48, light_pos.x - 0.5) + card_tilt * 1.2;
		float cone = pow(abs(cos(a - light_ang)), 5.0);
		float micro_ring = 0.65 + 0.35 * sin(r * 0.90 - card_tilt * 2.5);
		float w_vinyl = clamp(foil_art_weight * foil_intensity, 0.0, 1.6);
		vec3 lp_sheen = (fs.color * (0.28 + 0.82 * cone) * micro_ring
				+ glint_color.rgb * (pow(cone, 3.0) * 0.45 + fs.glint * 0.55)) * w_vinyl;
		c_black = clamp(black + lp_sheen * 0.68, 0.0, 1.0);
	}

	vec3 c = c_accent;
	c = mix(c, c_cream, cov(r - (R + side * 0.012), aa));
	c = mix(c, c_black, cov(r - R, aa));
	float g = 0.0;
	if (r < R && r > R * 0.3) {
		for (int k = 0; k < 3; k++) {
			float fk = float(k);
			float rk = R * (0.55 + 0.14 * fk);
			float len = 0.45 + 0.10 * fk;
			float hw = R * 0.03;
			g = max(g, groove(r, a, -2.4, rk, hw, len, R * 0.064, aa));
			g = max(g, groove(r, a, 0.7, rk, hw, len * 0.9, -R * 0.064, aa));
		}
	}
	vec3 c_groove = foil_apply_surface(cream, fs, foil_art_weight * 1.35, 0.25);
	c = mix(c, c_groove, g);
	c = mix(c, c_accent, cov(r - R * 0.32, aa));
	c = mix(c, black, cov(r - R * 0.06, aa));
	return c;
}

void fragment() {
	// --- scale: everything in design units; details never thinner than ~1 px ---
	float u = card_size.x / 500.0;
	float px_u = 1.0 / u;
	float feat = max(1.0, px_u);
	float aa = 0.75 * px_u;
	vec2 q = v_px / u;
	vec2 qf = q / feat;
	vec2 size = card_size / u;
	vec2 p = q - size * 0.5;
	vec2 off = vint_offset();

	vec3 cream = card_bg.rgb;
	vec3 wedge = wedge_color.rgb;
	vec3 banner = banner_color.rgb;
	vec3 ink = ink_color.rgb;
	vec3 frame_c = cover_border.rgb;

	// --- card silhouette ---
	float d = sd_round_box(p, size * 0.5, card_corner_radius);
	float depth = -d;
	float alpha = cov(d, aa);
	if (alpha <= 0.0 || v_modulate_alpha <= 0.0) {
		discard;
	}

	// Evaluate the holographic foil field at this design coordinate
	FoilSample fs = foil_evaluate(q, size, feat);
	float rim_bevel_accum = 0.0;

	// --- LAYER 1: paper cardstock (foiled by foil_paper_weight, underneath everything) ---
	vec3 col = foil_apply_surface(cream, fs, foil_paper_weight, 0.38);

	// --- LAYER 2: wedges (foiled by foil_wedge_weight, underneath shadows & outlines) ---
	float ws = wedge_scale;
	float sd_a = sd_tri(q, vec2(size.x, 0.0), vec2(size.x - 294.0 * ws, 0.0), vec2(size.x, 294.0 * ws));
	float sd_b = sd_tri(q, vec2(size.x, size.y - 308.0 * ws), vec2(size.x, size.y), vec2(size.x - 308.0 * ws, size.y));
	float sd_c = sd_tri(q, vec2(0.0, size.y - 255.0 * ws), vec2(0.0, size.y), vec2(189.0 * ws, size.y));
	float wobble = (vnoise(qf * 0.08 + off) - 0.5) * 2.0 * feat;   // slight hand-cut edge
	float sd_y = min(min(sd_a, sd_b), sd_c) + wobble;
	sd_y = max(sd_y, card_border_width + INNER_GAP - depth);       // cream margin all around
	vec3 foiled_wedge = foil_apply_surface(wedge, fs, foil_wedge_weight, 0.52);
	col = mix(col, foiled_wedge, cov(sd_y, aa) * step(0.001, ws));

	// --- LAYER 3: optional corner screws (under banner and cover) ---
	if (show_screws) {
		col = draw_screw(col, q, vec2(SCREW_INSET, SCREW_INSET), 0.8, aa, ink, cream);
		col = draw_screw(col, q, vec2(size.x - SCREW_INSET, SCREW_INSET), -0.3, aa, ink, cream);
		col = draw_screw(col, q, vec2(SCREW_INSET, size.y - SCREW_INSET), -0.5, aa, ink, cream);
		col = draw_screw(col, q, vec2(size.x - SCREW_INSET, size.y - SCREW_INSET), 1.3, aa, ink, cream);
	}

	// --- LAYER 4: year banner (shadow casts OVER foiled paper/wedges; black border; foiled fill) ---
	vec4 br = banner_rect / u;
	if (br.z > 0.0) {
		vec2 bc = br.xy + br.zw * 0.5;
		vec2 bh = br.zw * 0.5 * banner_scale;
		float brad = min(cover_corner_radius, min(bh.x, bh.y));
		float so = cover_shadow_offset * 0.7 * banner_scale;
		vec3 bfill = banner_verdict == 1 ? verdict_ok_color.rgb : (banner_verdict == 2 ? verdict_ko_color.rgb : banner);
		float b_foil_w = banner_verdict == 0 ? foil_banner_weight : foil_banner_weight * 0.22;
		bfill = foil_apply_surface(bfill, fs, b_foil_w, 0.55);

		float d_b_outer = sd_round_box(q - bc, bh, brad);
		float d_b_inner = sd_round_box(q - bc, bh - vec2(banner_border_width), max(brad - banner_border_width, 1.0));
		col = mix(col, frame_c, cov(sd_round_box(q - bc - vec2(so), bh, brad), aa));
		col = mix(col, ink, cov(d_b_outer, aa));
		col = mix(col, bfill, cov(d_b_inner, aa));
		rim_bevel_accum = max(rim_bevel_accum, cov(d_b_outer + 1.5, aa) * (1.0 - cov(d_b_inner + 1.5, aa)));
	}

	// --- LAYER 5: cover (shadow casts OVER foiled paper/wedges; black frame; foiled art/vinyl) ---
	vec4 cr = cover_rect / u;
	if (cr.z > 0.0) {
		float fw = cover_frame_width;
		vec2 fit_sz = max(cr.zw - vec2(2.0 * fw), vec2(1.0));
		vec2 tex_sz = vec2(textureSize(cover_texture, 0));
		bool has_tex = has_cover && tex_sz.x > 1.5 && tex_sz.y > 1.5;
		vec2 img_sz = vec2(min(fit_sz.x, fit_sz.y));
		if (has_tex) {
			img_sz = tex_sz * min(fit_sz.x / tex_sz.x, fit_sz.y / tex_sz.y);
		}
		vec2 ic = cr.xy + cr.zw * 0.5;
		vec2 lp = q - ic;
		float rad = cover_corner_radius;
		float d_art = sd_round_box(lp, img_sz * 0.5, rad);
		float d_frame = sd_round_box(lp, img_sz * 0.5 + vec2(fw), rad + fw);
		float d_shadow = sd_round_box(lp - vec2(cover_shadow_offset), img_sz * 0.5 + vec2(fw), rad + fw);
		col = mix(col, frame_c, cov(d_shadow, aa));
		col = mix(col, frame_c, cov(d_frame, aa));
		float cov_art = cov(d_art, aa);
		if (cov_art > 0.0) {
			vec2 lp_par = lp + foil_ghost_parallax(size) * 0.5;
			vec3 art;
			if (!has_tex) {
				art = placeholder(lp_par, img_sz.x, aa, wedge, ink, cream, fs);
			} else {
				vec3 raw_art = texture(cover_texture, clamp(lp_par / img_sz + 0.5, vec2(0.0), vec2(1.0))).rgb;
				art = foil_apply_art(raw_art, fs, foil_art_weight);
			}
			col = mix(col, art, cov_art);
		}
		rim_bevel_accum = max(rim_bevel_accum, cov(d_frame + 1.5, aa) * (1.0 - cov(d_art + 1.5, aa)));
	}

	// --- LAYER 6: genre badge (painted after the cover, so it sits cleanly on the art's corner) ---
	vec4 gr = badge_rect / u;
	if (gr.z > 0.0) {
		vec2 gc = gr.xy + gr.zw * 0.5;
		float grad = min(gr.z, gr.w) * 0.5;
		float gso = cover_shadow_offset * 0.7;
		col = mix(col, frame_c, cov(length(q - gc - vec2(gso)) - grad, aa));
		col = mix(col, ink, cov(length(q - gc) - grad, aa));
		col = mix(col, badge_color.rgb, cov(length(q - gc) - (grad - banner_border_width), aa));
	}

	// --- LAYER 7: thick black outer outline, on top of everything ---
	float outer_border_mask = cov(depth - card_border_width, aa);
	col = mix(col, ink, outer_border_mask);
	float outer_rim_bevel = cov(depth - card_border_width, aa) * (1.0 - cov(depth - card_border_width * 0.45, aa));
	rim_bevel_accum = max(rim_bevel_accum, outer_rim_bevel);

	// Optional metallic / etched / gilded / oil-slick bevel on the black frames & borders
	col = foil_apply_rim_bevel(col, rim_bevel_accum, fs);

	// --- LAYER 8: top-layer pinpoint star glints inside the card border ---
	if (foil_active && foil_over_glint > 0.001 && foil_intensity > 0.001) {
		float inside_card = 1.0 - outer_border_mask;
		col += glint_color.rgb * fs.glint * foil_over_glint * foil_intensity * 0.42 * inside_card;
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), alpha * v_modulate_alpha);
}
