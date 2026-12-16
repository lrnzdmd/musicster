// Retro card back — aged 1970s paper sleeve.
//
// Paper and wear come from vintage_common.gdshaderinc, the SAME file the front uses: same
// colours, same wear map, same layers, same paper_seed => same paper. All that is left here
// is the back's own drawing: the frame of 4 concentric rules and the 4 diagonal bands.
//
// Use: assign the shader to the material of a PanelContainer/ColorRect and keep `card_size`
// equal to the real pixels of that node (Card.gd does it). Recommended ratio 5:7.
shader_type canvas_item;

#include "res://assets/shaders/vintage_common.gdshaderinc"

group_uniforms Driven_by_code_do_not_edit;
uniform vec2 card_size = vec2(140.0, 210.0);
group_uniforms;

// Inks (lightly desaturated)
uniform vec4 ink_brick   : source_color = vec4(0.686, 0.231, 0.141, 1.0);
uniform vec4 ink_orange  : source_color = vec4(0.824, 0.404, 0.145, 1.0);
uniform vec4 ink_mustard : source_color = vec4(0.808, 0.620, 0.157, 1.0);
uniform vec4 ink_teal    : source_color = vec4(0.145, 0.380, 0.392, 1.0);

// Geometry (design units)
const float FRAME_MARGIN = 24.0;   // distance of the first rule from the edge
const float LINE_W = 6.5;          // rule thickness
const float GAP_W = 3.5;           // cream gap between rules
const float STRIPE_W = 34.0;       // width of each diagonal band
const float STRIPE_START = 20.0;   // distance of the first band from the corner

varying vec2 v_px;
// The node's modulate reaches the shader only through the vertex colour: writing COLOR in
// fragment() would drop it, so a dimmed or faded card would stay opaque.
varying float v_modulate_alpha;
void vertex() {
	v_px = VERTEX;
	v_modulate_alpha = COLOR.a;
}

void fragment() {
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
	vec3 paper = vint_paper(q, qf, px, depth, wear, off, feat);
	vec3 col = paper;

	// ink density, slightly irregular like a silkscreen print
	float dens = 0.85 + 0.15 * fbm(q * 0.05 + off * 3.0);

	// --- frame: 4 concentric rules (brick, orange, ochre, teal) ---
	float wob = ((vnoise(q * 0.12 + off) - 0.5) * 1.1 + (vnoise(qf * 0.9 + off) - 0.5) * 0.35) * feat;
	float dd = depth + wob;
	float step_w = LINE_W + GAP_W;
	col = mix(col, ink_brick.rgb,   band(dd, FRAME_MARGIN,                LINE_W, aa) * dens * 0.95);
	col = mix(col, ink_orange.rgb,  band(dd, FRAME_MARGIN + step_w,       LINE_W, aa) * dens * 0.95);
	col = mix(col, ink_mustard.rgb, band(dd, FRAME_MARGIN + step_w * 2.0, LINE_W, aa) * dens * 0.95);
	col = mix(col, ink_teal.rgb,    band(dd, FRAME_MARGIN + step_w * 3.0, LINE_W, aa) * dens * 0.95);

	// --- diagonal bands in the bottom-right corner (bottom-left -> top-right) ---
	float s = ((size.x + size.y) - (q.x + q.y)) * 0.70710678;
	s += (vnoise(q * 0.1 + off * 0.5) - 0.5) * feat;
	float t = (s - STRIPE_START) / STRIPE_W;
	float in_s = smoothstep(-aa, aa, s - STRIPE_START) * (1.0 - smoothstep(-aa, aa, s - STRIPE_START - 4.0 * STRIPE_W));
	int idx = int(clamp(floor(t), 0.0, 3.0));
	vec3 sc = ink_brick.rgb;
	if (idx == 1) sc = ink_orange.rgb;
	else if (idx == 2) sc = ink_mustard.rgb;
	else if (idx == 3) sc = ink_teal.rgb;
	col = mix(col, sc, in_s * dens * 0.95);

	// --- wear: exactly the same as the front, laid over the ink ---
	vec4 ov = vint_wear_layers(px, q, qf, size, p, off, depth, wear, feat, px_u, paper, 1.0, 1.0);
	col = mix(col, ov.rgb, ov.a);

	COLOR = vec4(clamp(col, 0.0, 1.0), alpha * v_modulate_alpha);
}