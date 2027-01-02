shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized Mediterranean triplanar & biome-splat coastal terrain shader (ADR-001, ADR-003).
// When use_mask_tex is true, blends directly from terrain_mask.png emitted by solride_map_cli:
//   R = normalized distance from road edge (0 = shoulder gravel, 1 = open terrain)
//   G = slope steepness from DEM normal (0 = gentle grass, 1 = steep limestone cliff)
//   B = coastal/water proximity (1 = beach sand & damp shore)
// Eliminates periodic sin(y) contour stripes via domain-warped world-space noise breakup.

uniform vec4 sand_color : source_color = vec4(0.71, 0.60, 0.44, 1.0);
uniform vec4 damp_sand_color : source_color = vec4(0.49, 0.40, 0.30, 1.0);
uniform vec4 grass_color : source_color = vec4(0.20, 0.35, 0.15, 1.0);
uniform vec4 olive_scrub_color : source_color = vec4(0.32, 0.40, 0.20, 1.0);
uniform vec4 dry_grass_color : source_color = vec4(0.49, 0.42, 0.25, 1.0);
uniform vec4 cliff_light_color : source_color = vec4(0.64, 0.56, 0.46, 1.0);
uniform vec4 cliff_warm_color : source_color = vec4(0.52, 0.43, 0.33, 1.0);
uniform vec4 cliff_dark_color : source_color = vec4(0.28, 0.25, 0.22, 1.0);
uniform vec4 crevice_color : source_color = vec4(0.16, 0.15, 0.14, 1.0);
uniform vec4 gravel_color : source_color = vec4(0.54, 0.48, 0.39, 1.0);

uniform bool use_mask_tex = false;
// Linear data texture (do NOT add source_color hint so Vulkan preserves exact R/G/B weights).
uniform sampler2D terrain_mask_tex : filter_linear, repeat_disable;
uniform vec2 terrain_origin_xz = vec2(0.0, 0.0);
uniform vec2 terrain_span_xz = vec2(1.0, 1.0);
uniform vec2 terrain_texel_size = vec2(0.0, 0.0);

uniform float sea_level_y : hint_range(-10.0, 10.0) = 0.0;
uniform float sand_max_height : hint_range(0.5, 25.0) = 5.2;
uniform float cliff_slope_start : hint_range(0.05, 0.9) = 0.11;
uniform float cliff_slope_end : hint_range(0.15, 0.98) = 0.30;
uniform float macro_scale : hint_range(0.005, 0.15) = 0.028;
uniform float detail_scale : hint_range(0.02, 0.4) = 0.11;
uniform float bump_strength : hint_range(0.0, 1.0) = 0.56;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
// R = road shoulder proximity (1 = gravel edge), G = cliff slope, B = coastal shore proximity.
varying vec3 v_terrain_attr;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.62 * value_noise(p);
	v += 0.38 * value_noise(p * 2.11 + vec2(19.3, 11.7));
	return v;
}

float triplanar_noise(vec3 wp, vec3 wn, float scale, float y_scale) {
	vec3 bw = abs(wn);
	bw = bw * bw;
	bw /= max(bw.x + bw.y + bw.z, 0.0001);
	float nx = fbm2(vec2(wp.z * scale, wp.y * scale * y_scale));
	float ny = value_noise(wp.xz * scale);
	float nz = fbm2(vec2(wp.x * scale, wp.y * scale * y_scale));
	return nx * bw.x + ny * bw.y + nz * bw.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_terrain_attr = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float up_dot = clamp(n.y, 0.0, 1.0);
	float slope = 1.0 - up_dot;
	float h = v_world_pos.y - sea_level_y;

	// Broad non-periodic domain-warped world-space noise breaks up slopes with zero striping.
	float macro = triplanar_noise(v_world_pos, n, macro_scale, 1.15);
	vec3 warped_pos = v_world_pos + vec3(macro * 14.0, (macro - 0.5) * 8.0, (1.0 - macro) * 14.0);
	float rock_broad = triplanar_noise(warped_pos, n, detail_scale * 0.55, 1.35);
	float ground_med = value_noise(v_world_pos.xz * detail_scale + vec2(macro * 3.1, -macro * 2.4));

	// Blend directly from high-precision splat mask texture when present (skips vertex COLOR upload).
	// Otherwise fall back to per-vertex attributes (procedural mesh / unmasked SRHT).
	float mask_shoulder = 0.0;
	float slope_cliff = smoothstep(cliff_slope_start, cliff_slope_end, slope + (macro - 0.5) * 0.16);
	float mask_cliff = slope_cliff;
	float height_shore = 1.0 - smoothstep(sand_max_height * 0.18, sand_max_height + macro * 2.4, h);
	float mask_shore = height_shore;

	if (use_mask_tex) {
		vec2 uv_raw = clamp((v_world_pos.xz - terrain_origin_xz) / max(terrain_span_xz, vec2(1.0)), vec2(0.0), vec2(1.0));
		vec2 mask_uv = mix(terrain_texel_size * 0.5, vec2(1.0) - terrain_texel_size * 0.5, uv_raw);
		vec3 splat = texture(terrain_mask_tex, mask_uv).rgb;
		// R = 0 right next to road edge (shoulder gravel), R = 1 open terrain.
		mask_shoulder = 1.0 - smoothstep(0.05, 0.42, splat.r + (ground_med - 0.5) * 0.08);
		// G = DEM normal slope steepness blended with fine per-fragment normal detail.
		float combined_cliff = mix(splat.g, slope_cliff, 0.42);
		mask_cliff = smoothstep(0.16, 0.64, combined_cliff + (macro - 0.5) * 0.16);
		// B = coastal / water proximity mask.
		mask_shore = clamp(max(splat.b, height_shore * 0.72), 0.0, 1.0);
	} else {
		mask_shoulder = clamp(v_terrain_attr.r, 0.0, 1.0);
		mask_cliff = clamp(max(slope_cliff, v_terrain_attr.g * 0.92), 0.0, 1.0);
		mask_shore = clamp(max(height_shore, v_terrain_attr.b * 0.85), 0.0, 1.0);
	}

	// Organic limestone rock faces: warped patchy strata & subtle weathering, NO sine bands.
	float patch_t = smoothstep(0.24, 0.78, mix(macro, rock_broad, 0.55));
	float warm_t = smoothstep(0.36, 0.76, rock_broad * 0.72 + ground_med * 0.28);
	vec3 rock_base = mix(cliff_dark_color.rgb, cliff_light_color.rgb, patch_t);
	rock_base = mix(rock_base, cliff_warm_color.rgb, warm_t * 0.48);

	// Soft irregular rock crevice shading driven by domain-warped rock breakup.
	float crevice_axis = mix(warped_pos.z, warped_pos.x, step(abs(n.x), abs(n.z)));
	float fracture = abs(value_noise(vec2(crevice_axis * 0.095, warped_pos.y * 0.085)) - 0.5) * 2.0;
	float cavity_ao = smoothstep(0.08, 0.42, fracture) * mix(0.76, 1.0, rock_broad);
	vec3 rock_col = mix(crevice_color.rgb, rock_base, mix(0.42, 1.0, cavity_ao));
	rock_col *= mix(0.90, 1.06, ground_med);

	// Mediterranean olive grass, maquis scrub, and sunlit dry straw patches on gentle slopes.
	float scrub_patch = smoothstep(0.32, 0.72, ground_med * 0.62 + macro * 0.38);
	float dry_patch = smoothstep(0.40, 0.80, macro * 0.74 + ground_med * 0.26);
	vec3 flat_col = mix(grass_color.rgb, olive_scrub_color.rgb, scrub_patch);
	flat_col = mix(flat_col, dry_grass_color.rgb, dry_patch * 0.68);
	flat_col *= mix(0.88, 1.07, ground_med);

	// Coastal sand & pebble transition driven by B mask + smooth waterline darkening.
	vec3 shore_col = mix(sand_color.rgb, cliff_light_color.rgb * 0.90, smoothstep(0.50, 0.88, ground_med) * 0.42);
	float damp_mask = 1.0 - smoothstep(0.0, 1.75, h);
	shore_col = mix(shore_col, damp_sand_color.rgb, damp_mask * 0.74);
	flat_col = mix(flat_col, shore_col, mask_shore);

	// Slope blend with subtle olive scrub pockets on cliff shelves.
	float cliff_moss = smoothstep(0.52, 0.80, rock_broad) * (1.0 - smoothstep(0.45, 0.82, slope)) * step(2.0, h);
	vec3 albedo = mix(flat_col, rock_col, mask_cliff);
	albedo = mix(albedo, olive_scrub_color.rgb * 0.88, cliff_moss * 0.30);
	// Subtle slope darkening preserves faceted rock silhouette contrast on distant mountain ridges.
	albedo *= mix(1.0, 0.82, smoothstep(0.28, 0.72, slope));

	// Warm compacted limestone gravel blend along the road shoulder (R mask or vertex fallback).
	vec3 gravel_varied = gravel_color.rgb * mix(0.92, 1.08, ground_med);
	albedo = mix(albedo, gravel_varied, mask_shoulder * 0.78);
	albedo *= mix(1.0, 0.84, mask_shoulder);

	// Non-periodic rock normal breakup (no sinusoidal contour ripples).
	float b_x = (rock_broad - 0.5) * bump_strength * mask_cliff;
	float b_y = (fracture - 0.45) * bump_strength * 0.42 * mask_cliff;
	float b_z = (ground_med - 0.5) * bump_strength * 0.75 * mask_cliff;
	vec3 perturbed_world = normalize(n + vec3(b_x, b_y, b_z));
	vec3 perturbed_view = normalize((VIEW_MATRIX * vec4(perturbed_world, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, perturbed_view, mix(0.10, 0.48, mask_cliff)));

	ALBEDO = clamp(albedo, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.92, 0.82, mask_cliff * cavity_ao);
	SPECULAR = mix(0.09, 0.14, mask_cliff);
}
