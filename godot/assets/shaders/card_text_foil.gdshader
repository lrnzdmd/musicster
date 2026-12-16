shader_type canvas_item;

// Hot-stamped metallic & prismatic foil shader for Card Labels (Year, Title, Artist).
// Preserves the crisp black glyph outline (where vertex COLOR is dark ink) while turning
// the interior glyph fill into hot-stamped gold/prismatic foil synchronized with the card.

#include "res://assets/shaders/vintage_common.gdshaderinc"
#include "res://assets/shaders/card_foil_common.gdshaderinc"

uniform vec2 label_offset = vec2(0.0);
uniform vec2 card_size = vec2(140.0, 210.0);
uniform float foil_text_weight : hint_range(0.0, 2.0) = 1.0;

varying vec4 v_vertex_col;
varying vec2 v_card_px;

void vertex() {
	v_vertex_col = COLOR;
	v_card_px = VERTEX + label_offset;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float alpha = tex.a * v_vertex_col.a;
	if (alpha <= 0.0001) {
		discard;
	}
	vec3 base_rgb = v_vertex_col.rgb * tex.rgb;
	float lum = dot(v_vertex_col.rgb, vec3(0.299, 0.587, 0.114));
	// Label outline pass uses dark ink vertex color (lum < 0.25); fill pass uses light color.
	float is_fill = smoothstep(0.22, 0.48, lum);

	if (foil_active && foil_text_weight > 0.001 && is_fill > 0.001) {
		float u = max(card_size.x, 1.0) / 500.0;
		vec2 q = v_card_px / u;
		vec2 size = card_size / u;
		FoilSample fs = foil_evaluate(q, size, 1.0 / u);

		// Diagonal micro-grating shimmer across the stamped letters
		float diag_shimmer = 0.5 + 0.5 * sin((q.x - q.y) * 0.45 + card_tilt * 3.5);
		vec3 stamp_base = mix(vec3(1.0, 0.90, 0.58), fs.color, 0.75);
		vec3 stamp_col = stamp_base * (0.62 + 0.65 * fs.specular + 0.25 * diag_shimmer)
				+ glint_color.rgb * (0.20 + fs.glint * 0.85);
		float w = clamp(foil_text_weight * foil_intensity, 0.0, 1.3) * is_fill;
		base_rgb = mix(base_rgb, clamp(stamp_col, 0.0, 1.0), clamp(w, 0.0, 1.0));
	}

	COLOR = vec4(base_rgb, alpha);
}
