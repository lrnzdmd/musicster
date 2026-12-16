shader_type canvas_item;
render_mode unshaded;

// Neon tape: diagonal grooves, travelling energy and a warm final-quarter pulse.
// Time is driven by the scene so host pauses freeze the animation too.
uniform float remaining : hint_range(0.0, 1.0) = 1.0;
uniform float animation_time = 0.0;
uniform float effects_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec4 cyan : source_color = vec4(0.0, 0.94, 1.0, 1.0);
uniform vec4 yellow : source_color = vec4(1.0, 0.9, 0.0, 1.0);
uniform vec4 pink : source_color = vec4(1.0, 0.16, 0.43, 1.0);

void fragment() {
	vec2 uv = UV;
	float time = animation_time * effects_strength;
	float urgency = 1.0 - smoothstep(0.2, 0.3, remaining);
	vec3 base = mix(cyan.rgb, yellow.rgb, smoothstep(0.0, 1.0, uv.x));
	base = mix(base, pink.rgb, urgency * 0.85);
	float grooves = smoothstep(0.48, 0.56, fract(uv.x * 42.0 - uv.y * 1.3 - time * 0.6));
	float energy = pow(max(0.0, sin(uv.x * 22.0 - time * 3.0)), 10.0);
	float pulse = (0.5 + 0.5 * sin(time * 5.0)) * urgency;
	float fill = 1.0 - smoothstep(remaining - 0.002, remaining + 0.002, uv.x);
	if (remaining <= 0.0) { fill = 0.0; }
	vec3 ink = vec3(0.035, 0.055, 0.07);
	vec3 lit = base * (0.65 + uv.y * 0.16 - grooves * 0.15 * effects_strength);
	lit += (energy * 0.17 + pulse * 0.12) * effects_strength;
	float core = exp(-abs(uv.y - 0.48) * 12.0);
	lit += core * 0.16;
	vec3 color = mix(ink, lit, fill);
	float head = exp(-abs(uv.x - remaining) * 500.0) * step(0.001, remaining);
	color += head * vec3(0.65, 0.7, 0.65);
	float rail = step(0.94, uv.y) + (1.0 - step(0.06, uv.y));
	color = mix(color, base * 0.55, min(1.0, rail));
	COLOR = vec4(color, 1.0);
}
