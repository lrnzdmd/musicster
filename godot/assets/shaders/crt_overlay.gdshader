shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.15;
uniform float scanline_frequency : hint_range(100.0, 1080.0) = 540.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.35;
uniform float vignette_radius : hint_range(0.3, 1.2) = 0.85;
uniform float curvature : hint_range(0.0, 0.05) = 0.006;
uniform float rgb_shift : hint_range(0.0, 0.01) = 0.0012;

vec2 curve_uv(vec2 uv) {
    vec2 delta = uv - 0.5;
    float dist = dot(delta, delta);
    return uv + delta * dist * curvature;
}

void fragment() {
    vec2 uv;
    if (curvature > 0.00001) {
        uv = curve_uv(SCREEN_UV);
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
            COLOR = vec4(0.0, 0.0, 0.0, 1.0);
            return;
        }
    } else {
        uv = SCREEN_UV;
    }

    vec3 col;
    if (rgb_shift > 0.00001) {
        float r = texture(screen_texture, uv + vec2(rgb_shift, 0.0)).r;
        float g = texture(screen_texture, uv).g;
        float b = texture(screen_texture, uv - vec2(rgb_shift, 0.0)).b;
        col = vec3(r, g, b);
    } else {
        col = texture(screen_texture, uv).rgb;
    }

    if (scanline_strength > 0.0001) {
        float scanline = sin(uv.y * scanline_frequency * 3.14159265);
        col *= 1.0 - (scanline_strength * (0.5 + 0.5 * scanline));
    }

    if (vignette_strength > 0.0001) {
        vec2 vig_uv = (uv - 0.5) * vec2(1.15, 1.0);
        float vig = smoothstep(vignette_radius, vignette_radius - 0.45, length(vig_uv));
        col *= mix(1.0 - vignette_strength, 1.0, vig);
    }

    COLOR = vec4(col, 1.0);
}
