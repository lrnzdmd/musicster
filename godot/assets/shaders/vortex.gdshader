shader_type canvas_item;

// Swirl & Motion Parameters
uniform float speed : hint_range(0.01, 1.0) = 0.14;
uniform float swirl_strength : hint_range(0.5, 5.0) = 2.8;
uniform float wave_intensity : hint_range(0.1, 2.0) = 0.6;

// Casino Green Velvet Palette (faithful to BalatroTheme.cpp)
uniform vec4 color_dark : source_color = vec4(0.016, 0.038, 0.024, 1.0);       // Perimeter edge shadow
uniform vec4 color_felt_dark : source_color = vec4(0.038, 0.088, 0.058, 1.0);  // Deep casino green felt
uniform vec4 color_felt_mid : source_color = vec4(0.075, 0.165, 0.105, 1.0);   // Rich mid velvet green
uniform vec4 color_highlight : source_color = vec4(0.105, 0.220, 0.145, 1.0);  // Tone-on-tone swirl highlight

// Vignette Controls
uniform float vignette_radius : hint_range(0.5, 2.0) = 1.35;
uniform float vignette_softness : hint_range(0.1, 1.0) = 0.22;

// Felt Texture & Scanlines
uniform float scanline_strength : hint_range(0.0, 0.2) = 0.035;
uniform float noise_strength : hint_range(0.0, 0.2) = 0.025;

// Trigonometry-free hash (Dave Hoskins): the grain runs on every pixel.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
    // Screen-space centered UV preserving aspect ratio
    vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
    vec2 uv = (FRAGCOORD.xy - 0.5 * res) / min(res.x, res.y);

    // Calm hypnotic swirl
    float t = TIME * speed;
    float r = length(uv);
    float theta = atan(uv.y, uv.x);
    theta += swirl_strength / (r + 0.35) + sin(r * 4.2 - t * 1.4) * wave_intensity;
    vec2 p = vec2(cos(theta), sin(theta)) * r;

    // Harmonic warping passes
    for (int i = 1; i <= 3; i++) {
        float fi = float(i);
        p += vec2(
            sin(p.y * 3.4 * fi + t * 0.9 + fi) / (fi * 2.2),
            cos(p.x * 3.4 * fi - t * 0.7 + fi) / (fi * 2.2)
        );
    }

    // Swirl wave values
    float val = sin(p.x * 3.8) * cos(p.y * 3.8);
    val = smoothstep(-0.55, 0.55, val);

    // Tone-on-tone casino green blending
    vec3 col = mix(color_felt_dark.rgb, color_felt_mid.rgb, val);
    float edge = abs(sin(p.x * 3.8) * cos(p.y * 3.8));
    float highlight = smoothstep(0.0, 0.065, edge);
    col = mix(color_highlight.rgb, col, highlight);

    // Deep peripheral vignette to keep table center focused
    float vig = smoothstep(vignette_radius, vignette_softness, length(uv * vec2(0.85, 1.0)));
    col = mix(color_dark.rgb, col, vig);

    // Subtle CRT scanlines (3-pixel period)
    float scanline = sin(FRAGCOORD.y * 2.0943951);
    col -= scanline_strength * (0.5 + 0.5 * scanline);

    // Felt micro-grain noise
    float noise = (hash(FRAGCOORD.xy) - 0.5) * noise_strength;
    col += noise;

    COLOR = vec4(col, COLOR.a);
}
