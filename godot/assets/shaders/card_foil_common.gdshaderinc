// =============================================================================
// Shared Multi-Layer Holographic Foil Engine for Card Shaders
// =============================================================================
// Embedded directly inside the card shaders (`card_neo.gdshader`,
// `card_front_vintage.gdshader`, and `card_text_foil.gdshader`) so that foil
// lives between and within the physical print layers of the card:
//   - Underneath drop shadows and black comic-book ink outlines
//   - Selectively on Paper, Wedges/Stripes, Year Banner, Cover Art / Vinyl LP
//   - Optionally on Raised Frame Bevels (Rim) and Hot-Stamped Typography
// =============================================================================

group_uniforms Holographic_Foil;
uniform bool foil_active = false;
// 0: Rainbow Sheen (MTG Traditional Foil)
// 1: Cosmos Galaxy (Pokémon WotC Holo Rare)
// 2: Secret Prismatic (Yu-Gi-Oh 1st Edition Secret Rare)
// 3: Starlight Crosshatch (Yu-Gi-Oh Starlight / Quarter Century Secret)
// 4: Etched Relief (MTG Modern Horizons 2 Etched Foil)
// 5: Reverse Pillar (Pokémon EX Series Reverse Holo)
// 6: Ghost Ethereal (Yu-Gi-Oh Ghost Rare)
// 7: Mosaic Duel (Yu-Gi-Oh Shatterfoil / Duel Terminal)
// 8: Gold Star Glitter (Pokémon Gold Star / Hyper Rare Gold)
// 9: Oil Slick Raised (MTG Phyrexia Oil Slick Raised Foil)
uniform int foil_pattern : hint_range(0, 9) = 0;
uniform float foil_intensity : hint_range(0.0, 2.0) = 1.0;
uniform float sparkle_intensity : hint_range(0.0, 3.0) = 1.0;
uniform float pattern_scale : hint_range(0.1, 5.0) = 1.0;
uniform float pattern_speed : hint_range(0.0, 5.0) = 0.5;
uniform float shimmer_speed : hint_range(0.0, 3.0) = 0.5;
uniform int foil_blend_mode : hint_range(0, 3) = 0;
uniform vec4 foil_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 glint_color : source_color = vec4(1.0, 0.96, 0.82, 1.0);
uniform float rainbow_saturation : hint_range(0.0, 2.0) = 1.0;
uniform float foil_contrast : hint_range(0.5, 3.0) = 1.2;

group_uniforms Foil_Layers;
uniform float foil_paper_weight : hint_range(0.0, 2.0) = 0.25;
uniform float foil_wedge_weight : hint_range(0.0, 2.0) = 0.85;
uniform float foil_banner_weight : hint_range(0.0, 2.0) = 0.55;
uniform float foil_art_weight : hint_range(0.0, 2.0) = 1.0;
uniform float foil_rim_weight : hint_range(0.0, 2.0) = 0.0;
uniform float foil_over_glint : hint_range(0.0, 2.0) = 0.25;

group_uniforms Foil_Reactivity;
uniform float card_tilt = 0.0;
uniform vec2 motion_offset = vec2(0.0, 0.0);
uniform vec2 light_pos = vec2(0.5, 0.35);
uniform float custom_time = 0.0;
group_uniforms;

struct FoilSample {
	vec3 color;     // Iridescent diffraction RGB
	float metallic; // Metallic base anodization weight [0..1]
	float specular; // Directional diffraction sheen [0..1.5]
	float glint;    // Pinpoint 4-point star / diamond sparkle [0..2]
};

// Opalescent thin-film interference spectrum (avoids muddy browns or harsh primary RGB)
vec3 foil_spectrum(float phase) {
	vec3 raw = 0.5 + 0.5 * cos(6.2831853 * (phase + vec3(0.00, 0.31, 0.64)));
	// Shift toward luminous opalescent cyan, orchid magenta, royal sapphire, and warm champagne gold
	vec3 opal = mix(vec3(0.22, 0.86, 0.96), vec3(0.96, 0.38, 0.82), raw.r);
	opal = mix(opal, vec3(1.00, 0.88, 0.44), raw.g * 0.68);
	opal = mix(opal, vec3(0.36, 0.96, 0.72), raw.b * 0.45);
	return mix(raw, opal, 0.58);
}

vec3 foil_adjust_sat_cont(vec3 col, float sat, float cont) {
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 c = mix(vec3(luma), col, sat);
	return clamp((c - 0.5) * cont + 0.5, 0.0, 1.5);
}

// 2D Voronoi crystal shard helper for Shatterfoil / Mosaic Duel
// Returns vec4(min_dist1, edge_dist, cell_id.x, cell_id.y)
vec4 foil_voronoi(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float m_d1 = 8.0;
	float m_d2 = 8.0;
	vec2 best_id = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 id = n + g;
			vec2 o = vec2(hash21(id + 1.3), hash21(id + 57.7));
			vec2 r = g + (0.15 + 0.70 * o) - f;
			// Angular Chebyshev + Euclidean blend for crystalline shard edges
			float d = mix(length(r), max(abs(r.x), abs(r.y)) * 1.15, 0.35);
			if (d < m_d1) {
				m_d2 = m_d1;
				m_d1 = d;
				best_id = id;
			} else if (d < m_d2) {
				m_d2 = d;
			}
		}
	}
	return vec4(m_d1, m_d2 - m_d1, best_id.x, best_id.y);
}

// One octave of WotC Cosmos Holo bokeh discs + 4-point cross-stars
void foil_cosmos_octave(vec2 uv, float grid_sz, float seed_off, float tilt_val, vec2 l_pos, float t_val,
		inout vec3 accum_col, inout float accum_spec, inout float accum_glint) {
	vec2 guv = uv * grid_sz;
	vec2 gid = floor(guv);
	vec2 gf = fract(guv) - 0.5;

	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 neighbor = vec2(float(dx), float(dy));
			vec2 cid = gid + neighbor;
			float rnd = hash21(cid + seed_off);
			if (rnd < 0.32) {
				continue;
			}
			vec2 center = (vec2(hash21(cid + seed_off + 11.1), hash21(cid + seed_off + 47.9)) - 0.5) * 0.65;
			vec2 delta = gf - neighbor - center;
			float dist = length(delta);

			// Each holo spot has its own optimum diffraction tilt angle
			float opt_angle = hash21(cid + seed_off + 83.3) * 6.2831853;
			vec2 cell_world = (cid + 0.5) / grid_sz;
			float inc = dot(l_pos - cell_world, vec2(cos(opt_angle), sin(opt_angle))) * 2.2 + tilt_val * 2.0 + t_val * 0.45;
			float flash = pow(0.5 + 0.5 * sin(inc), 3.0);

			if (rnd > 0.66) {
				// Bokeh Hologram Circle / Ring
				float radius = 0.18 + 0.24 * hash21(cid + seed_off + 29.4);
				float disc = smoothstep(radius, radius * 0.72, dist);
				float ring = smoothstep(radius * 0.55, radius * 0.85, dist) * disc;
				vec3 c_hue = foil_spectrum(rnd * 3.7 + dist * 1.4 + tilt_val * 1.0);
				float w = (disc * 0.65 + ring * 0.55) * (0.25 + 0.95 * flash);
				accum_col += c_hue * w;
				accum_spec += w * 0.75;
			} else {
				// 4-Point Diffraction Star Flare
				float rx = exp(-abs(delta.x) * 26.0) * exp(-abs(delta.y) * 4.2);
				float ry = exp(-abs(delta.y) * 26.0) * exp(-abs(delta.x) * 4.2);
				float core = smoothstep(0.14, 0.0, dist);
				float star = (rx + ry) * 0.95 + core * 1.25;
				vec3 s_hue = foil_spectrum(rnd * 5.1 + tilt_val * 1.2);
				float sw = star * (0.20 + 1.15 * flash);
				accum_col += s_hue * sw;
				accum_spec += sw * 0.6;
				accum_glint += (rx + ry + core) * pow(flash, 2.0) * 0.85;
			}
		}
	}
}

vec2 foil_ghost_parallax(vec2 size) {
	if (!foil_active || foil_pattern != 6 || foil_intensity <= 0.001) {
		return vec2(0.0);
	}
	vec2 l_delta = light_pos - vec2(0.5, 0.42);
	return (l_delta * 10.0 + vec2(card_tilt * 9.0, 0.0)) * clamp(foil_art_weight * foil_intensity, 0.0, 1.5);
}

FoilSample foil_evaluate(vec2 q, vec2 size, float feat) {
	FoilSample fs;
	fs.color = vec3(1.0);
	fs.metallic = 0.0;
	fs.specular = 0.0;
	fs.glint = 0.0;
	if (!foil_active || foil_intensity <= 0.001) {
		return fs;
	}

	vec2 uv = q / max(size, vec2(1.0));
	float t = custom_time * pattern_speed * shimmer_speed;
	float tilt = card_tilt + (motion_offset.x * 0.25 + motion_offset.y * 0.15);
	vec2 l_delta = uv - light_pos;
	float l_dist = length(l_delta * vec2(1.0, 1.35));
	float l_lobe = smoothstep(0.92, 0.0, l_dist);
	float l_beam = smoothstep(0.32, 0.0, abs(dot(l_delta, normalize(vec2(0.72, 0.69)))));

	// =========================================================================
	// 0: RAINBOW SHEEN (MTG Traditional Foil / 7th Edition)
	// =========================================================================
	if (foil_pattern == 0) {
		float wave = (uv.x * 0.85 + uv.y * 1.15) * 1.75 * pattern_scale
				- dot(l_delta, vec2(0.75, 0.66)) * 1.3 + tilt * 1.5 + sin(t * 0.5) * 0.12;
		fs.color = foil_spectrum(wave);
		fs.metallic = 0.58;
		fs.specular = (0.30 + 0.75 * l_beam + 0.35 * l_lobe);
		fs.glint = pow(l_beam, 3.0) * 0.45 * sparkle_intensity;
	}
	// =========================================================================
	// 1: COSMOS GALAXY (Pokémon WotC Holo Rare — Base Set 2 / Team Rocket / Neo)
	// =========================================================================
	else if (foil_pattern == 1) {
		vec3 c_col = vec3(0.0);
		float c_spec = 0.0;
		float c_glint = 0.0;
		vec2 par1 = l_delta * 0.02 + vec2(tilt * 0.02, 0.0);
		vec2 par2 = l_delta * 0.04 + vec2(tilt * 0.04, 0.0);
		foil_cosmos_octave((uv + par1) * pattern_scale, 5.5, 0.0, tilt, light_pos, t, c_col, c_spec, c_glint);
		foil_cosmos_octave((uv + par2) * pattern_scale, 9.5, 137.0, tilt * 1.1, light_pos, t * 1.05, c_col, c_spec, c_glint);

		// Deep cosmic background shimmer
		vec3 bg_nebula = foil_spectrum((uv.x + uv.y * 0.8) * 1.6 + tilt * 1.2) * (0.22 + 0.35 * l_lobe);
		fs.color = clamp(bg_nebula + c_col * 0.75, 0.0, 1.6);
		fs.metallic = 0.55;
		fs.specular = clamp(0.22 + c_spec * 0.65 + l_lobe * 0.25, 0.0, 1.4);
		fs.glint = clamp(c_glint * sparkle_intensity, 0.0, 2.2);
	}
	// =========================================================================
	// 2: SECRET PRISMATIC (Yu-Gi-Oh! 1st Edition Secret Rare)
	// =========================================================================
	else if (foil_pattern == 2) {
		// 45-degree fine diagonal laser slits + stepped column iridescence
		float slit_coord = (q.x - q.y) * 0.52 * pattern_scale + tilt * 3.5 + motion_offset.x * 1.2;
		float slits = pow(0.5 + 0.5 * sin(slit_coord), 5.0);
		float cross_break = 0.65 + 0.35 * sin((q.x + q.y) * 0.14 * pattern_scale);
		float laser = slits * cross_break;

		float prism_phase = (uv.x * 1.8 + uv.y * 1.2) * 2.4 * pattern_scale + tilt * 1.8 - dot(l_delta, vec2(0.7, 0.7)) * 1.2;
		fs.color = foil_spectrum(prism_phase + slits * 0.18);
		fs.metallic = 0.62;
		fs.specular = 0.25 + laser * 0.95 * (0.45 + 0.75 * l_lobe) + l_beam * 0.45;
		fs.glint = pow(laser, 2.0) * (0.4 + 0.8 * l_beam) * sparkle_intensity;
	}
	// =========================================================================
	// 3: STARLIGHT CROSSHATCH (Yu-Gi-Oh! Starlight Rare / Quarter Century Secret)
	// =========================================================================
	else if (foil_pattern == 3) {
		// Orthogonal woven brushed foil ribbons + 4-point diamond star bursts
		vec2 tile_uv = uv * vec2(14.0, 21.0) * pattern_scale;
		vec2 tid = floor(tile_uv);
		vec2 tf = fract(tile_uv) - 0.5;
		float checker = mod(tid.x + tid.y, 2.0);

		// Alternating horizontal vs vertical micro-brushed diffraction gratings
		float brush_h = 0.5 + 0.5 * sin(uv.y * 280.0 * pattern_scale + tilt * 3.0);
		float brush_v = 0.5 + 0.5 * sin(uv.x * 220.0 * pattern_scale - tilt * 3.0);
		float weave = mix(brush_h, brush_v, checker);
		float tile_flash = pow(0.5 + 0.5 * sin(tilt * 2.0 + checker * 1.9 + dot(l_delta, vec2(1.8, 1.4))), 2.5);

		// 4-point diamond star flares on a staggered grid
		vec2 star_uv = uv * vec2(7.0, 10.5) * pattern_scale;
		vec2 sid = floor(star_uv);
		vec2 sf = fract(star_uv) - 0.5;
		float s_seed = hash21(sid + 19.3);
		float s_flash = pow(0.5 + 0.5 * sin(s_seed * 6.28 + tilt * 2.5 + t * 0.5), 4.0);
		float d_star = (exp(-abs(sf.x) * 22.0) * exp(-abs(sf.y) * 3.8)
				+ exp(-abs(sf.y) * 22.0) * exp(-abs(sf.x) * 3.8)) * s_flash;

		fs.color = foil_spectrum((uv.x + uv.y) * 2.8 + checker * 0.22 + tilt * 1.6);
		fs.metallic = 0.65;
		fs.specular = 0.30 + weave * tile_flash * 0.85 + l_lobe * 0.35;
		fs.glint = d_star * 1.45 * sparkle_intensity;
	}
	// =========================================================================
	// 4: ETCHED RELIEF (MTG Modern Horizons 2 / Commander Legends Retro Etched)
	// =========================================================================
	else if (foil_pattern == 4) {
		// Sandblasted metallic micro-stipple & brushed champagne/bronze grain
		float micro1 = hash21(floor(q * 0.85 * pattern_scale));
		float micro2 = vnoise(q * vec2(0.45, 0.12) * pattern_scale);
		float facet_angle = micro1 * 6.2831853;
		vec2 facet_norm = vec2(cos(facet_angle), sin(facet_angle));
		vec2 view_dir = normalize(l_delta + vec2(tilt * 0.2, 0.001));
		float sparkle_hit = pow(max(0.0, dot(facet_norm, view_dir)), 8.0);

		vec3 gold_bronze = mix(vec3(0.92, 0.78, 0.48), vec3(1.0, 0.94, 0.76), micro2);
		vec3 irid_edge = foil_spectrum(uv.y * 1.5 + tilt * 1.0);
		fs.color = mix(gold_bronze, irid_edge, 0.25);
		fs.metallic = 0.78;
		fs.specular = 0.35 + micro2 * 0.35 + l_lobe * 0.45;
		fs.glint = sparkle_hit * 1.35 * sparkle_intensity;
	}
	// =========================================================================
	// 5: REVERSE PILLAR (Pokémon EX Series / Legendary Collection Reverse Holo)
	// =========================================================================
	else if (foil_pattern == 5) {
		// Vertical refractive light curtains + sweeping horizontal prism bar
		float col_x = uv.x * 11.0 * pattern_scale;
		float col_id = floor(col_x);
		float col_f = fract(col_x);
		float curtain = sin(col_f * 3.14159265);
		float col_phase = hash21(vec2(col_id, 4.2)) * 3.14 + tilt * 1.8 + (uv.x - light_pos.x) * 1.8;
		float pillar_active = pow(0.5 + 0.5 * sin(col_phase), 2.5) * curtain;

		float h_bar = smoothstep(0.22, 0.0, abs(uv.y - light_pos.y + sin(tilt) * 0.06));
		fs.color = foil_spectrum(uv.y * 2.2 + col_id * 0.18 + tilt * 1.2);
		fs.metallic = 0.62;
		fs.specular = 0.28 + pillar_active * 0.85 + h_bar * 0.55;
		fs.glint = pow(pillar_active * h_bar, 1.5) * 1.4 * sparkle_intensity;
	}
	// =========================================================================
	// 6: GHOST ETHEREAL (Yu-Gi-Oh! Ghost Rare — Stardust Dragon)
	// =========================================================================
	else if (foil_pattern == 6) {
		// 3D silver-platinum-cyan hologram with concentric refractive depth waves
		vec2 center_d = uv - vec2(0.5, 0.44) + l_delta * 0.06 + vec2(tilt * 0.04, 0.0);
		float rings = sin(length(center_d) * 28.0 * pattern_scale - t * 0.4 + tilt * 1.5);
		float chrome_wave = pow(0.5 + 0.5 * rings, 2.2);

		vec3 ghost_spec = foil_spectrum(length(center_d) * 2.4 + tilt * 1.0);
		fs.color = mix(vec3(0.86, 0.94, 1.0), ghost_spec, 0.42);
		fs.metallic = 0.82;
		fs.specular = 0.38 + chrome_wave * 0.65 + l_lobe * 0.35;
		fs.glint = pow(chrome_wave, 4.0) * l_lobe * 0.85 * sparkle_intensity;
	}
	// =========================================================================
	// 7: MOSAIC DUEL (Yu-Gi-Oh! Shatterfoil / Duel Terminal / Prismatic Collector)
	// =========================================================================
	else if (foil_pattern == 7) {
		// True Voronoi Cracked-Ice / Shattered Crystal Facets
		vec4 vor = foil_voronoi(uv * vec2(8.5, 12.5) * pattern_scale);
		vec2 shard_id = vor.zw;
		float edge_mask = smoothstep(0.01, 0.07, vor.y);

		float shard_seed = hash21(shard_id + 7.7);
		float shard_ang = shard_seed * 6.2831853;
		vec2 shard_norm = vec2(cos(shard_ang), sin(shard_ang));
		vec2 inc_vec = normalize(l_delta + vec2(tilt * 0.25 + motion_offset.x * 0.15, motion_offset.y * 0.15 + 0.001));
		float shard_flash = pow(max(0.0, dot(shard_norm, inc_vec)), 4.0);

		fs.color = foil_spectrum(shard_seed * 4.2 + tilt * 1.2);
		fs.metallic = 0.60 * edge_mask;
		fs.specular = (0.20 + shard_flash * 1.15) * edge_mask;
		fs.glint = pow(shard_flash, 3.0) * edge_mask * 1.35 * sparkle_intensity;
	}
	// =========================================================================
	// 8: GOLD STAR GLITTER (Pokémon Gold Star / Hyper Rare 24k Gold)
	// =========================================================================
	else if (foil_pattern == 8) {
		// 24k Imperial Gold metallic stock + multi-scale diamond stardust
		vec2 g_uv1 = q * 0.42 * pattern_scale;
		vec2 gid1 = floor(g_uv1);
		float g_seed1 = hash21(gid1);
		float g_hit1 = pow(0.5 + 0.5 * sin(g_seed1 * 6.283 + tilt * 3.0 + dot(l_delta, vec2(3.5, 2.5))), 8.0);

		// Larger 4-point star glints
		vec2 g_uv2 = uv * vec2(9.0, 13.5) * pattern_scale;
		vec2 gid2 = floor(g_uv2);
		vec2 gf2 = fract(g_uv2) - 0.5;
		float g_seed2 = hash21(gid2 + 53.1);
		float g_active2 = pow(0.5 + 0.5 * sin(g_seed2 * 6.283 + tilt * 2.5 + t * 0.5), 5.0);
		float star4 = (exp(-abs(gf2.x) * 24.0) * exp(-abs(gf2.y) * 4.0)
				+ exp(-abs(gf2.y) * 24.0) * exp(-abs(gf2.x) * 4.0)) * g_active2;

		vec3 gold_base = vec3(1.0, 0.84, 0.36);
		vec3 gold_shift = foil_spectrum(uv.x + uv.y + tilt * 1.0);
		fs.color = mix(gold_base, gold_shift, 0.28);
		fs.metallic = 0.85;
		fs.specular = 0.42 + l_beam * 0.55 + g_hit1 * 0.75;
		fs.glint = (g_hit1 * 1.1 + star4 * 1.6) * sparkle_intensity;
	}
	// =========================================================================
	// 9: OIL SLICK RAISED (MTG Phyrexia: All Will Be One Oil Slick Raised Foil)
	// =========================================================================
	else if (foil_pattern == 9) {
		// Domain-warped organic fluid thin-film contours on dark obsidian lacquer
		vec2 oil_p = uv * 3.4 * pattern_scale;
		float w1 = sin(oil_p.x * 2.8 + oil_p.y * 2.1 + t * 0.25 + tilt * 1.2);
		float w2 = cos(oil_p.y * 3.1 - oil_p.x * 2.3 - t * 0.2);
		vec2 warped = oil_p + vec2(w1, w2) * 0.38;

		float contour = sin(length(warped - light_pos * 2.0) * 6.0 + (warped.x + warped.y) * 1.8);
		float ridge = pow(0.5 + 0.5 * contour, 3.0);

		fs.color = foil_spectrum(contour * 0.75 + tilt * 1.0);
		fs.metallic = 0.88;
		fs.specular = ridge * 1.15 + l_lobe * 0.30;
		fs.glint = pow(ridge, 4.0) * 0.95 * sparkle_intensity;
	}

	fs.color = foil_adjust_sat_cont(fs.color * foil_tint.rgb, rainbow_saturation, foil_contrast);
	return fs;
}

// Applies foil to a graphic card layer (paper background, geometric wedges, or banner fill)
vec3 foil_apply_surface(vec3 base_col, FoilSample fs, float layer_weight, float color_preserve) {
	if (!foil_active || layer_weight <= 0.001 || foil_intensity <= 0.001) {
		return base_col;
	}
	float w = clamp(layer_weight * foil_intensity, 0.0, 2.0);

	// Pattern 9 (Oil Slick): darkens base into glossy obsidian lacquer with thin-film ridges
	if (foil_pattern == 9) {
		vec3 obsidian = base_col * 0.24;
		vec3 oil_layer = obsidian + fs.color * fs.specular * 0.85 + glint_color.rgb * fs.glint * 0.55;
		return mix(base_col, clamp(oil_layer, 0.0, 1.0), clamp(w, 0.0, 1.0));
	}

	// Metallic anodization: tints the base color with the iridescent spectrum while keeping its character
	float base_lum = dot(base_col, vec3(0.299, 0.587, 0.114));
	vec3 metallic_base = mix(fs.color * (0.45 + 0.65 * base_lum), base_col * (0.55 + 0.95 * fs.color), color_preserve);
	vec3 lit = mix(base_col, metallic_base, clamp(fs.metallic * w * 0.75, 0.0, 0.92));

	// Add directional diffraction sheen and star glints according to blend mode
	vec3 sheen = fs.color * fs.specular * 0.52 * w + glint_color.rgb * fs.glint * 0.55 * w;
	if (foil_blend_mode == 0) { // Screen
		lit = 1.0 - (1.0 - clamp(lit, 0.0, 1.0)) * (1.0 - clamp(sheen, 0.0, 1.0));
	} else if (foil_blend_mode == 1) { // Linear Dodge (Additive)
		lit = lit + sheen * 1.15;
	} else if (foil_blend_mode == 2) { // Overlay / Metallic
		lit = mix(lit, clamp(metallic_base * (0.75 + 0.85 * fs.specular) + glint_color.rgb * fs.glint * 0.5, 0.0, 1.0), clamp(w * 0.75, 0.0, 1.0));
	} else { // Soft Light
		lit = lit + sheen * 0.65;
	}
	return clamp(lit, 0.0, 1.0);
}

// Applies foil inside the album cover art (preserving dark ink shadows while foiling midtones & highlights)
vec3 foil_apply_art(vec3 art_col, FoilSample fs, float art_weight) {
	if (!foil_active || art_weight <= 0.001 || foil_intensity <= 0.001) {
		return art_col;
	}
	float w = clamp(art_weight * foil_intensity, 0.0, 2.0);
	float lum = dot(art_col, vec3(0.299, 0.587, 0.114));

	// Pattern 6 (Ghost Ethereal): Yu-Gi-Oh Ghost Rare 3D silver-chrome spectral relief
	if (foil_pattern == 6) {
		float edge_relief = clamp(length(vec2(dFdx(lum), dFdy(lum))) * 6.5, 0.0, 1.0);
		vec3 silver_relief = fs.color * (0.35 + 0.75 * lum + 0.65 * edge_relief)
				+ glint_color.rgb * (fs.glint * 0.5 + edge_relief * 0.35);
		return mix(art_col, clamp(silver_relief, 0.0, 1.0), clamp(w * 0.82, 0.0, 0.95));
	}

	// Dark ink stays rich and deep; midtones & highlights catch metallic sheen and diffraction
	float ink_guard = smoothstep(0.03, 0.32, lum);
	float w_eff = w * (0.35 + 0.65 * ink_guard);
	return foil_apply_surface(art_col, fs, w_eff, 0.62);
}

// Applies hot-stamped / etched / oil-slick metallic bevel onto black borders & frames
vec3 foil_apply_rim_bevel(vec3 col, float bevel_mask, FoilSample fs) {
	if (!foil_active || foil_rim_weight <= 0.001 || foil_intensity <= 0.001 || bevel_mask <= 0.001) {
		return col;
	}
	float w = clamp(foil_rim_weight * foil_intensity, 0.0, 1.5) * bevel_mask;
	vec3 rim_metal = fs.color * (0.65 + 0.75 * fs.specular) + glint_color.rgb * (0.25 + fs.glint * 0.65);
	return mix(col, clamp(rim_metal, 0.0, 1.0), clamp(w, 0.0, 1.0));
}
