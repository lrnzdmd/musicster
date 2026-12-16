shader_type canvas_item;

uniform vec4 shine_color : source_color = vec4(1.0, 0.96, 0.75, 0.85);
uniform float shine_speed : hint_range(0.1, 5.0) = 0.6;
uniform float shine_width : hint_range(0.01, 0.5) = 0.14;
uniform float shine_angle : hint_range(-1.57, 1.57) = 0.45;
uniform float shine_interval : hint_range(0.5, 10.0) = 3.2;
uniform vec2 control_size = vec2(600.0, 100.0);

varying vec2 vert_pos;

void vertex() {
    vert_pos = VERTEX;
}

void fragment() {
    vec4 col = COLOR;
    if (col.a > 0.001) {
        vec2 norm_pos = vert_pos / max(control_size, vec2(1.0));
        float t = mod(TIME, shine_interval) * shine_speed;
        
        // Slanted projection across the element
        vec2 dir = vec2(cos(shine_angle), sin(shine_angle));
        float proj = dot(norm_pos - vec2(0.5), dir);
        
        // Sweep progress across [-0.75, 0.75]
        float sweep = (t - 0.5) * 2.4;
        float dist = abs(proj - sweep);
        
        if (dist < shine_width) {
            float intensity = smoothstep(shine_width, 0.0, dist);
            // Additive golden gleam
            col.rgb += shine_color.rgb * (intensity * shine_color.a);
        }
    }
    COLOR = col;
}
