// Retro card back - NEO style: flat cream card, thick black outline, yellow wedges,
// a vinyl record with cream groove highlights, a tonearm and four corner screws.
//
// Same contract as card_back_vintage.gdshader: assign it to the material of a
// PanelContainer/ColorRect and keep `card_size` equal to the real pixels of that node.
// Everything is drawn in "design units" (card 500 wide), so it scales with the card.
// Recommended ratio 5:7. Top elements anchor to the top, bottom ones to the bottom.
shader_type canvas_item;

group_uniforms Driven_by_code_do_not_edit;
uniform vec2 card_size = vec2(140.0, 210.0);
uniform float corner_radius = 38.0;       // design units
uniform float paper_seed = 3.7;           // only drives the tiny hand-cut wobble of the wedges
// Picked in the CardLook ("Colours" group) so the back always matches the front.
uniform vec4 wedge_color : source_color = vec4(0.000, 0.843, 0.922, 1.0);
group_uniforms;
uniform float border_width = 11.0;        // thick black outline, design units
uniform float grain : hint_range(0.0, 0.1) = 0.0;  // 0 = perfectly flat, like the reference

uniform vec4 neo_cream  : source_color = vec4(0.957, 0.922, 0.839, 1.0);
uniform vec4 neo_black  : source_color = vec4(0.067, 0.067, 0.075, 1.0);

// Layout (design units, card width = 500)
const float INNER_GAP = 13.0;             // cream gap between the outline and the yellow wedges
const float SCREW_INSET = 62.0;           // screw / pivot distance from the edges
const float RECORD_R = 218.0;
const float LABEL_R_FACTOR = 0.32;        // label radius relative to the record
const float HOLE_R = 13.0;

varying vec2 v_px;
// The node's modulate reaches the shader only through the vertex colour: writing COLOR in
// fragment() would drop it, so a dimmed or faded card would stay opaque.
varying float v_modulate_alpha;
void vertex() {
	v_px = VERTEX;
	v_modulate_alpha = COLOR.a;
}

// ---------- helpers ----------
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 qq = abs(p) - b + vec2(r);
	return length(max(qq, vec2(0.0))) + min(max(qq.x, qq.y), 0.0) - r;
}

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

// One tapered groove highlight: an arc of the record, thick in the middle, pointed at the tips.
//   ac = centre angle, rk = radius, hw = half thickness, len = half length (radians),
//   curve = how much the arc drifts in radius along its length (gives the swoosh)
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
	vec2 off = vec2(paper_seed * 37.0, paper_seed * 19.0);

	vec3 black = neo_black.rgb;
	vec3 cream = neo_cream.rgb;
	vec3 yellow = wedge_color.rgb;

	// --- card silhouette ---
	float d = sd_round_box(p, size * 0.5, corner_radius);
	float depth = -d;
	float alpha = cov(d, aa);
	if (alpha <= 0.0 || v_modulate_alpha <= 0.0) {
		discard;
	}

	vec3 col = cream;

	// --- three yellow wedges: top-left, bottom-left, bottom-right (cut at 45 degrees) ---
	float sd_a = sd_tri(q, vec2(0.0, 0.0), vec2(294.0, 0.0), vec2(0.0, 294.0));
	float sd_b = sd_tri(q, vec2(0.0, size.y - 308.0), vec2(0.0, size.y), vec2(308.0, size.y));
	float sd_c = sd_tri(q, vec2(size.x, size.y - 255.0), vec2(size.x, size.y), vec2(311.0, size.y));
	float wobble = (vnoise(qf * 0.08 + off) - 0.5) * 2.0 * feat;   // slight hand-cut edge
	float sd_y = min(min(sd_a, sd_b), sd_c) + wobble;
	sd_y = max(sd_y, border_width + INNER_GAP - depth);            // keep a cream margin all around
	col = mix(col, yellow, cov(sd_y, aa));

	// --- vinyl record ---
	vec2 centre = vec2(size.x * 0.5, size.y * 0.5 - 6.0);
	vec2 dp = q - centre;
	float r = length(dp);
	col = mix(col, cream, cov(r - (RECORD_R + 5.0), aa));          // thin cream ring around the disc
	col = mix(col, black, cov(r - RECORD_R, aa));

	// groove highlights: five tapered arcs, upper-left and lower-right
	if (r < RECORD_R && r > RECORD_R * 0.45) {
		float g = 0.0;
		float ang = atan(dp.y, dp.x);
		for (int k = 0; k < 5; k++) {
			float fk = float(k);
			float rk = RECORD_R * (0.50 + 0.10 * fk);
			float len = 0.42 + 0.12 * fk * (1.0 - 0.18 * fk);
			float hw = RECORD_R * 0.020;
			g = max(g, groove(r, ang, -2.4, rk, hw, len, 14.0, aa));
			g = max(g, groove(r, ang, 0.7, rk, hw, len * 0.9, -14.0, aa));
		}
		col = mix(col, cream, g);
	}

	// label and spindle hole
	col = mix(col, yellow, cov(r - RECORD_R * LABEL_R_FACTOR, aa));
	col = mix(col, black, cov(r - HOLE_R, aa));

	// --- tonearm: from the top-right pivot down to the record ---
	vec2 pivot = vec2(size.x - SCREW_INSET, SCREW_INSET);
	vec2 tip = centre + vec2(94.0, -8.0);
	float da = sd_segment(q, pivot, tip);
	col = mix(col, black, cov(da - 10.5, aa));                      // outline
	col = mix(col, cream, cov(da - 7.0, aa));                       // body
	vec2 head_a = mix(pivot, tip, 0.80);
	float dh = sd_segment(q, head_a, tip);
	col = mix(col, black, cov(dh - 13.0, aa));                      // headshell
	float dslot = sd_segment(q, mix(pivot, tip, 0.86), mix(pivot, tip, 0.95));
	col = mix(col, cream, cov(dslot - 3.0, aa));

	// pivot base (ring + dot)
	float rp = length(q - pivot);
	col = mix(col, black, cov(rp - 27.0, aa));
	col = mix(col, cream, cov(rp - 17.0, aa));
	col = mix(col, black, cov(rp - 7.0, aa));

	// --- three corner screws, each slot at its own angle ---
	col = draw_screw(col, q, vec2(SCREW_INSET, SCREW_INSET), 0.8, aa, black, cream);
	col = draw_screw(col, q, vec2(SCREW_INSET, size.y - SCREW_INSET), -0.5, aa, black, cream);
	col = draw_screw(col, q, vec2(size.x - SCREW_INSET, size.y - SCREW_INSET), 1.3, aa, black, cream);

	// --- thick black outline, on top of everything ---
	col = mix(col, black, cov(depth - border_width, aa));

	// optional paper grain (off by default: the style is flat)
	col *= 1.0 + (hash21(floor(v_px) + off) - 0.5) * grain;

	COLOR = vec4(clamp(col, 0.0, 1.0), alpha * v_modulate_alpha);
}
