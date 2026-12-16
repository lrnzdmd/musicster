shader_type canvas_item;

// The marker of a bet on the Classic timeline (scenes/ui/components/BetToken.tscn): a square
// panel that draws one of six music objects in the bettor's colour, with a round plate in the
// middle where the name and the order of the bet are written (those are Labels of BetToken, not
// drawn here). Everything is signed distance fields, so the token stays sharp at any size.
//
// The bettor's colour is data (`primary_color`); the plate and the lines are the theme's
// (`accent_color`, `ink_color`, set by BetToken from its theme type); the shape and the finish
// are the exports of BetToken.

// 0 vinyl record, 1 guitar pick, 2 compact disc, 3 speaker cone, 4 snare drum, 5 tambourine.
uniform int token_type : hint_range(0, 5) = 0;
uniform vec4 primary_color : source_color = vec4(0.85, 0.15, 0.2, 1.0);
uniform vec4 accent_color : source_color = vec4(0.957, 0.922, 0.839, 1.0);
uniform vec4 ink_color : source_color = vec4(0.067, 0.067, 0.075, 1.0);
// The dark outline of the token, as a share of its half-side.
uniform float border_width : hint_range(0.0, 0.2) = 0.05;
// The diagonal sheen across the face; 0 is matte.
uniform float shine_intensity : hint_range(0.0, 1.0) = 0.35;
// The plate in the middle, in half-sides from the centre of the square. BetToken fits it to each
// shape and keeps its labels inside it.
uniform vec2 plate_center = vec2(0.0, 0.0);
uniform float plate_radius : hint_range(0.2, 0.9) = 0.56;
// How far and how dark the drop shadow under the token is.
uniform vec2 shadow_offset = vec2(0.04, 0.07);
uniform float shadow_alpha : hint_range(0.0, 1.0) = 0.38;

float sd_circle(vec2 p, float r) {
	return length(p) - r;
}

// Equilateral triangle pointing down, with rounded corners: the guitar pick.
float sd_pick(vec2 p) {
	const float k = 1.7320508;
	float r = 0.56;
	p.y = -p.y - 0.06;
	p.x = abs(p.x) - r;
	p.y = p.y + r / k;
	if (p.x + k * p.y > 0.0) {
		p = vec2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
	}
	p.x -= clamp(p.x, -2.0 * r, 0.0);
	return -length(p) * sign(p.y) - 0.2;
}

// A thin line on a circle of radius `at`, 0..1 (for rings and grooves).
float ring(float r, float at, float half_width) {
	return smoothstep(0.015, 0.0, abs(r - at) - half_width);
}

// `count` small discs of radius `size` evenly around a circle of radius `at`, 0..1.
float dots(vec2 p, float at, float count, float size, float phase) {
	float sector = TAU / count;
	float angle = atan(p.y, p.x) + phase;
	float nearest = (floor(angle / sector + 0.5)) * sector - phase;
	vec2 centre = vec2(cos(nearest), sin(nearest)) * at;
	return smoothstep(0.015, 0.0, length(p - centre) - size);
}

// The silhouette of the token: negative inside. All round but the pick.
float shape_distance(vec2 p) {
	if (token_type == 1) {
		// The pick is drawn a little larger than its unit shape, so the plate fits in it, and
		// lowered, so its flat top stays inside the square.
		return sd_pick((p - vec2(0.0, 0.1)) / 1.17) * 1.17;
	}
	return sd_circle(p, 0.82);
}

// The face of the token, before the outline and the plate.
vec3 face_color(vec2 p, float d) {
	vec3 primary = primary_color.rgb;
	vec3 accent = accent_color.rgb;
	vec3 ink = ink_color.rgb;
	float r = length(p);
	float angle = atan(p.y, p.x);
	vec3 col = primary;
	if (token_type == 0) {
		// Vinyl: black with grooves; the player's colour is the label around the plate.
		col = vec3(0.07, 0.07, 0.08) + vec3(sin(r * 90.0) * 0.05);
		col = mix(col, primary, smoothstep(0.01, 0.0, r - 0.55));
		col = mix(col, vec3(0.03), ring(r, 0.555, 0.008));
	} else if (token_type == 1) {
		// Guitar pick: celluloid in the player's colour, an engraved line along the edge.
		col = mix(primary * 1.12, primary * 0.82, smoothstep(-0.6, 0.6, p.x - p.y));
		col = mix(col, accent, ring(-d, 0.15, 0.012));
	} else if (token_type == 2) {
		// Compact disc: silver with a rainbow that turns with the angle, the clear rim, and the
		// player's colour printed on the hub around the plate.
		vec3 silver = vec3(0.8, 0.82, 0.86);
		float hue = fract(angle / TAU * 2.0 + r * 0.6);
		vec3 rainbow = 0.5 + 0.5 * cos(TAU * (hue + vec3(0.0, 0.33, 0.67)));
		col = mix(silver, rainbow, 0.45) * (0.85 + 0.15 * sin(r * 40.0));
		col = mix(col, primary, smoothstep(0.01, 0.0, r - 0.5));
		col = mix(col, silver * 0.7, ring(r, 0.78, 0.008));
		col = mix(col, silver * 0.75, ring(r, 0.5, 0.006));
	} else if (token_type == 3) {
		// Speaker cone: the rubber surround, the cone in the player's colour with its ridges and
		// a shadow towards the middle, four screws on the frame.
		float surround = smoothstep(0.62, 0.64, r);
		float bulge = 0.5 + 0.5 * cos((r - 0.7) / 0.08 * PI);
		vec3 rubber = mix(ink * 1.6, vec3(0.32), bulge * 0.6);
		vec3 cone = primary * (0.5 + 0.5 * smoothstep(0.25, 0.62, r));
		cone *= 0.92 + 0.08 * sin(r * 55.0);
		col = mix(cone, rubber, surround);
		col = mix(col, accent, dots(p, 0.715, 4.0, 0.03, PI * 0.25) * surround);
	} else if (token_type == 4) {
		// Snare drum from above: the shell's hoop in the player's colour with its lugs, the white
		// head inside it.
		col = accent * 0.9;
		float hoop = smoothstep(0.66, 0.68, r);
		col = mix(col, primary, hoop);
		col = mix(col, vec3(0.78, 0.8, 0.84), dots(p, 0.745, 8.0, 0.045, 0.0) * hoop);
		col = mix(col, ink, ring(r, 0.67, 0.006));
	} else {
		// Tambourine: a wooden frame in the player's colour, five pairs of jingles, the skin inside.
		col = accent * 0.9;
		float frame = smoothstep(0.6, 0.62, r);
		col = mix(col, primary * (0.85 + 0.15 * sin(angle * 40.0)), frame);
		float jingle = dots(p, 0.72, 5.0, 0.1, PI * 0.5);
		col = mix(col, ink, dots(p, 0.72, 5.0, 0.115, PI * 0.5) * frame);
		col = mix(col, vec3(0.86, 0.87, 0.9) * (0.8 + 0.2 * p.y), jingle * frame);
		col = mix(col, vec3(0.45), dots(p, 0.72, 5.0, 0.025, PI * 0.5) * frame);
	}
	// A diagonal sheen across the face.
	if (shine_intensity > 0.001) {
		float sheen = smoothstep(0.34, 0.0, abs(p.x + p.y * 0.9 + 0.32)) * smoothstep(0.1, -0.5, p.y + p.x * 0.3);
		col += vec3(sheen * shine_intensity * 0.45);
	}
	return col;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = shape_distance(p);
	float aa = max(fwidth(d), 0.002);
	float body = smoothstep(aa, -aa, d);

	// The drop shadow, behind the token.
	float sd = shape_distance(p - shadow_offset);
	float shadow = shadow_alpha * smoothstep(0.1, -0.06, sd);
	float alpha = body + shadow * (1.0 - body);

	if (alpha <= 0.0001) {
		discard;
	}

	vec3 rgb;
	if (body > 0.0001) {
		// The face, then the dark outline of the whole token.
		vec3 col = mix(face_color(p, d), ink_color.rgb, smoothstep(-border_width - aa, -border_width + aa, d));

		// The plate in the middle: a dark ring, then the light disc inside it.
		float pd = length(p - plate_center) - plate_radius;
		float paa = max(fwidth(pd), 0.002);
		col = mix(col, ink_color.rgb, smoothstep(paa, -paa, pd));
		col = mix(col, accent_color.rgb, smoothstep(paa, -paa, pd + 0.03));

		rgb = (col * body + ink_color.rgb * shadow * (1.0 - body)) / alpha;
	} else {
		rgb = ink_color.rgb;
	}

	COLOR = vec4(rgb, alpha);
}