// Paper and wear SHARED between the front and the back of the retro card (Godot 4.x,
// canvas_item shader include). One single place for: paper colours, the wear map, grain,
// fibres, spots, cracks, crease, scratches, edge. Front and back call the same functions with
// the same uniforms and the same paper_seed, so one card wears the same on both sides.
//
// Use (in the main shader, right after `shader_type canvas_item;`):
//   #include "res://assets/shaders/vintage_common.gdshaderinc"

group_uniforms Driven_by_code_do_not_edit;
uniform float corner_radius = 16.0;                    // design units (card is 500 units wide)
uniform float paper_seed = 3.7;                        // same value on front and back
group_uniforms;
uniform float wear_amount : hint_range(0.0, 2.0) = 1.1;
uniform float ink_wear : hint_range(0.0, 1.0) = 0.55;      // how much it "eats" the ink
uniform float grain_strength : hint_range(0.0, 1.0) = 0.5; // paper grain over the ink
uniform float crack_strength : hint_range(0.0, 1.0) = 0.5; // craquelure-style cracks
uniform float crease_strength : hint_range(0.0, 1.0) = 0.5; // the fold in the paper

uniform vec4 paper_ivory : source_color = vec4(0.925, 0.878, 0.757, 1.0);
uniform vec4 paper_beige : source_color = vec4(0.855, 0.769, 0.616, 1.0);
uniform vec4 paper_ochre : source_color = vec4(0.800, 0.640, 0.340, 1.0);
uniform vec4 paper_cream : source_color = vec4(0.960, 0.925, 0.830, 1.0);
uniform vec4 edge_tan    : source_color = vec4(0.741, 0.525, 0.298, 1.0); // board showing at the edge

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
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

// "over" compositing with non-premultiplied alpha
vec4 over(vec4 top, vec4 bottom) {
	float a = top.a + bottom.a * (1.0 - top.a);
	vec3 c = (top.rgb * top.a + bottom.rgb * bottom.a * (1.0 - top.a)) / max(a, 0.0001);
	return vec4(c, a);
}

float band(float x, float a, float w, float aa) {
	return smoothstep(a - aa, a + aa, x) * (1.0 - smoothstep(a + w - aa, a + w + aa, x));
}

float fiber(vec2 q, float ang, vec2 freq, float thr) {
	float n = vnoise(rot(q, ang) * freq);
	return smoothstep(thr, thr + 0.15, n);
}

float spots(vec2 q, float cell, float prob, float maxr) {
	maxr = min(maxr, cell * 0.28);
	vec2 id = floor(q / cell);
	vec2 f = fract(q / cell) * cell;
	float h = hash21(id);
	float h2 = hash21(id + 17.3);
	float h3 = hash21(id + 41.9);
	float on = step(1.0 - prob, h);
	float hs = clamp((h - (1.0 - prob)) / prob, 0.0, 1.0);
	float r = mix(0.5, maxr, hs * hs);
	vec2 c = vec2(0.3 + 0.4 * h2, 0.3 + 0.4 * h3) * cell;
	float dist = length(f - c) + (vnoise(q * 2.0) - 0.5) * r * 0.6;
	return on * (1.0 - smoothstep(r * 0.4, r, dist));
}

float scratch(vec2 q, float ang, float sd) {
	vec2 r = rot(q, ang);
	float n = vnoise(vec2(r.x * 0.045, r.y * 0.0025) + sd);
	float ln = 1.0 - smoothstep(0.0, 0.04, abs(n - 0.5));
	float zone = smoothstep(0.55, 0.75, fbm(q * 0.012 + sd * 3.0));
	return ln * zone;
}

// distance to the edges of a Voronoi grid: ~0 on the "cracks"
float crackle(vec2 p) {
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vec2(hash21(ip + g), hash21(ip + g + 31.7));
			float dd = length(g + o - fp);
			if (dd < f1) {
				f2 = f1;
				f1 = dd;
			} else if (dd < f2) {
				f2 = dd;
			}
		}
	}
	return f2 - f1;
}

// ---------- shared fields ----------
vec2 vint_offset() {
	return vec2(paper_seed * 37.0, paper_seed * 19.0);
}

// silhouette with an irregular edge
float vint_alpha(float d, vec2 qf, vec2 off, float feat, float aa) {
	return 1.0 - smoothstep(-aa, aa, d + (fbm(qf * 0.35 + off) - 0.5) * 2.2 * feat);
}

// wear map: strongest on the perimeter and the corners
float vint_wear(vec2 q, vec2 size, float depth, vec2 off) {
	vec2 p = q - size * 0.5;
	float edge_w = 1.0 - smoothstep(0.0, 90.0, depth);
	float corner_w = 1.0 - smoothstep(0.0, 150.0, length(size * 0.5 - abs(p)));
	float blotch = fbm(q * 0.02 + off * 0.3);
	return clamp((edge_w * 0.55 + corner_w * 0.55) * (0.5 + blotch) * wear_amount, 0.0, 1.0);
}

// the bare paper colour (with grain) at a point
vec3 vint_paper(vec2 q, vec2 qf, vec2 px, float depth, float wear, vec2 off, float feat) {
	float n1 = fbm(q * 0.006 + off);
	float n2 = fbm(q * 0.015 + off * 1.7 + 11.0);
	vec3 col = mix(paper_ivory.rgb, paper_beige.rgb, smoothstep(0.35, 0.7, n1));
	col = mix(col, paper_ochre.rgb, smoothstep(0.5, 0.78, n2) * 0.38);
	col = mix(col, col * vec3(0.80, 0.66, 0.45), wear * 0.6);

	float rag = depth + (fbm(qf * 0.5 + off) - 0.5) * 5.0 * feat;
	float chip = (1.0 - smoothstep(0.5 * feat, 3.5 * feat, rag)) * (0.4 + 0.6 * wear);
	col = mix(col, paper_cream.rgb, chip * 0.8);

	float g1 = hash21(floor(px) + off) - 0.5;
	float g2 = vnoise(qf * 1.3 + off) - 0.5;
	float g3 = fbm(qf * 0.35 + off * 1.3) - 0.5;
	col *= 1.0 + g1 * 0.07 + g2 * 0.06 + g3 * 0.05;
	return col;
}

// The wear layers to lay OVER ink and text. Returns non-premultiplied RGBA (the alpha is NOT
// multiplied by the silhouette: the caller does that).
//   paper = the bare paper colour at that point (needed to "repaint" the missing ink)
//   cw / sw = wear reduction (1.0 = full; < 1.0 over the cover art)
vec4 vint_wear_layers(vec2 px, vec2 q, vec2 qf, vec2 size, vec2 p, vec2 off,
		float depth, float wear, float feat, float px_u, vec3 paper, float cw, float sw) {
	vec4 ov = vec4(0.0);

	// 1. consumed ink: repaints the paper (only visible over ink)
	float loss_n = fbm(qf * 0.09 + off * 2.0);
	float loss = smoothstep(0.62, 0.9, loss_n + wear * 0.30);
	float pin = step(1.0 - (0.01 + wear * 0.03), hash21(floor(px * 0.5) + off));
	float ink_a = clamp(loss * 0.85 + pin * 0.7, 0.0, 1.0) * ink_wear * cw;
	ov = over(vec4(paper, ink_a), ov);

	// 2. paper grain coming through the ink
	float tooth = step(0.80, hash21(floor(px) + off * 1.3)) * 0.35 * grain_strength;
	ov = over(vec4(paper_cream.rgb, tooth * cw), ov);

	// 3. fibres
	float fd = clamp(fiber(qf + off, 0.35, vec2(0.9, 0.06), 0.74) + fiber(qf + off * 2.0, -1.1, vec2(0.8, 0.05), 0.76), 0.0, 1.0);
	float fl = fiber(qf + off * 3.0, 1.9, vec2(0.7, 0.05), 0.78);
	ov = over(vec4(0.30, 0.20, 0.10, fd * 0.14 * cw), ov);
	ov = over(vec4(paper_cream.rgb, fl * 0.35 * cw), ov);

	// 4. spots (foxing) and dust
	float fox = clamp(spots(q + off, 30.0, 0.12, 3.5 * feat) + spots(q * 0.9 + off * 2.0, 70.0, 0.10, 6.0 * feat) * 0.5, 0.0, 1.0);
	ov = over(vec4(0.45, 0.30, 0.16, fox * 0.38 * cw), ov);
	float dust = spots(q * 1.1 + off * 4.0, 17.0, 0.06, 1.0 * feat);
	ov = over(vec4(0.20, 0.15, 0.11, dust * 0.5 * cw), ov);

	// 5. cracks, concentrated where the paper is most worn
	if (crack_strength > 0.001 && cw > 0.001) {
		float crack_zone = smoothstep(0.64, 0.82, fbm(q * 0.012 + off * 4.0) + wear * 0.45);
		if (crack_zone > 0.001) {
			vec2 cp = q / 62.0 + (vec2(vnoise(q * 0.04 + off), vnoise(q * 0.04 + off + 7.0)) - 0.5) * 0.5;
			float crack_w = max(0.014, px_u / 62.0);
			float crack = 1.0 - smoothstep(0.0, crack_w, crackle(cp));
			ov = over(vec4(0.33, 0.22, 0.12, crack * crack_zone * 0.6 * crack_strength * cw), ov);
		}
	}

	// 6. crease: soft shadow band + bright thread
	if (crease_strength > 0.001 && cw > 0.001) {
		float ca = (hash21(vec2(paper_seed, 1.7)) - 0.5) * 1.2;
		vec2 cr = rot(p, ca);
		float cpos = (hash21(vec2(paper_seed, 4.2)) - 0.5) * size.y * 0.5;
		float cdist = abs(cr.y - cpos + (vnoise(vec2(cr.x * 0.02, paper_seed)) - 0.5) * 14.0);
		if (cdist < 7.0 * feat) {
			float cbreak = smoothstep(0.35, 0.65, vnoise(vec2(cr.x * 0.015 + paper_seed * 5.0, 3.0)));
			float crease_dark = (1.0 - smoothstep(0.0, 6.0 * feat, cdist)) * 0.10;
			float crease_light = (1.0 - smoothstep(0.0, 1.0 * feat, abs(cdist - 2.0 * feat))) * 0.30;
			ov = over(vec4(0.35, 0.25, 0.15, crease_dark * cbreak * crease_strength * cw), ov);
			ov = over(vec4(1.0, 0.97, 0.88, crease_light * cbreak * crease_strength * cw), ov);
		}
	}

	// 7. fine (light) scratches and a few dark marks
	if (sw > 0.001) {
		float s1 = scratch(qf + off, 0.6, paper_seed);
		float s2 = scratch(qf + off, -0.9, paper_seed + 5.0);
		ov = over(vec4(0.96, 0.92, 0.82, s1 * 0.6 * sw), ov);
		ov = over(vec4(0.20, 0.15, 0.10, s2 * 0.3 * sw), ov);
	}

	// 8. edge: irregular thread of board showing through
	float rim_w = max(mix(1.0, 3.2, wear), 1.4 * px_u);
	if (depth < rim_w + 3.0 * feat) {
		float rim = 1.0 - smoothstep(rim_w * 0.35, rim_w, depth + (fbm(qf * 0.4 + off * 5.0) - 0.5) * 3.0 * feat);
		ov = over(vec4(edge_tan.rgb, rim * 0.85), ov);
	}

	return ov;
}