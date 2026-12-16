shader_type canvas_item;

uniform vec4 dot_color : source_color = vec4(0.0627, 0.0627, 0.0627, 0.14);
uniform float spacing : hint_range(5.0, 50.0) = 20.0;
uniform float dot_radius : hint_range(1.0, 10.0) = 3.2;

void fragment() {
    vec2 pos = FRAGCOORD.xy;
    vec2 grid_pos = mod(pos, vec2(spacing)) - vec2(spacing * 0.5);
    float dist = length(grid_pos);
    if (dist > dot_radius + 0.6) {
        discard;
    }
    float alpha = 1.0 - smoothstep(dot_radius - 0.6, dot_radius + 0.6, dist);
    COLOR = vec4(dot_color.rgb, dot_color.a * alpha);
}
