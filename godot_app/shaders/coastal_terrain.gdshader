shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized Mediterranean triplanar coastal terrain shader (ADR-001, ADR-003).
// Mobile Vulkan / PowerVR optimized: ~10 noise evaluations per pixel (down from ~72)
// using 2-octave triplanar fBm + analytic limestone strata normal relief while preserving
// crisp Mallorca limestone bands, crevice AO, grass/maquis scrub breakup, and damp shoreline sand.

uniform vec4 sand_color : source_color = vec4(0.71, 0.59, 0.42, 1.0);
uniform vec4 damp_sand_color : source_color = vec4(0.49, 0.40, 0.29, 1.0);
uniform vec4 grass_color : source_color = vec4(0.24, 0.38, 0.17, 1.0);
uniform vec4 olive_scrub_color : source_color = vec4(0.35, 0.42, 0.22, 1.0);
uniform vec4 dry_grass_color : source_color = vec4(0.50, 0.43, 0.24, 1.0);
uniform vec4 cliff_light_color : source_color = vec4(0.64, 0.56, 0.46, 1.0);
uniform vec4 cliff_warm_color : source_color = vec4(0.56, 0.45, 0.34, 1.0);
uniform vec4 cliff_dark_color : source_color = vec4(0.31, 0.27, 0.23, 1.0);
uniform vec4 crevice_color : source_color = vec4(0.18, 0.16, 0.15, 1.0);

uniform float sea_level_y : hint_range(-10.0, 10.0) = 0.0;
uniform float sand_max_height : hint_range(0.5, 25.0) = 4.6;
uniform float cliff_slope_start : hint_range(0.05, 0.9) = 0.20;
uniform float cliff_slope_end : hint_range(0.15, 0.98) = 0.46;
uniform float macro_scale : hint_range(0.005, 0.15) = 0.032;
uniform float bump_strength : hint_range(0.0, 1.0) = 0.46;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_shoulder_mask;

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
	v += 0.38 * value_noise(p * 2.13 + vec2(17.1, 9.7));
	return v;
}

float triplanar_fbm2(vec3 wp, vec3 wn, float scale, float y_stretch) {
	vec3 bw = abs(wn);
	bw = bw * bw;
	bw /= max(bw.x + bw.y + bw.z, 0.0001);
	float nx = fbm2(vec2(wp.z * scale, wp.y * scale * y_stretch));
	float ny = value_noise(wp.xz * scale);
	float nz = fbm2(vec2(wp.x * scale, wp.y * scale * y_stretch));
	return nx * bw.x + ny * bw.y + nz * bw.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_shoulder_mask = COLOR.r;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float up_dot = clamp(n.y, 0.0, 1.0);
	float slope = 1.0 - up_dot;
	float h = v_world_pos.y - sea_level_y;

	float macro = triplanar_fbm2(v_world_pos, n, macro_scale, 1.5);
	float med = value_noise(v_world_pos.xz * (macro_scale * 3.1) + vec2(11.3, 23.7));

	// Vertical fissure channel using dominant cliff horizontal axis (1 sample).
	float cliff_axis = mix(v_world_pos.z, v_world_pos.x, step(abs(n.x), abs(n.z)));
	float fissure = abs(value_noise(vec2(cliff_axis * 0.14 + macro * 0.65, v_world_pos.y * 0.045)) - 0.5) * 2.0;
	float crack = smoothstep(0.06, 0.34, fissure);

	// Stepped Mallorca limestone strata + warm ochre variation + crevice AO.
	float strata_phase = v_world_pos.y * 0.72 + macro * 4.2;
	float strata_major = sin(strata_phase) * 0.5 + 0.5;
	float strata_shelf = smoothstep(0.22, 0.76, strata_major);
	float strata_micro = sin(v_world_pos.y * 2.2 + med * 3.0) * 0.5 + 0.5;
	float rock_h = clamp((strata_shelf * 0.55 + macro * 0.25 + med * 0.20) * mix(0.45, 1.0, crack), 0.0, 1.0);

	vec3 rock_base = mix(cliff_dark_color.rgb, cliff_light_color.rgb, strata_shelf);
	rock_base = mix(rock_base, cliff_warm_color.rgb, smoothstep(0.38, 0.78, macro) * 0.55);
	rock_base *= mix(0.76, 1.08, strata_micro * 0.5 + rock_h * 0.5);
	float cavity_ao = smoothstep(0.14, 0.66, rock_h);
	vec3 rock_col = mix(crevice_color.rgb, rock_base, mix(0.30, 1.0, cavity_ao));

	// Lush olive/Mediterranean grass blended with dry straw and darker maquis scrub patches.
	float scrub_patch = smoothstep(0.34, 0.70, med * 0.68 + macro * 0.32);
	float dry_patch = smoothstep(0.42, 0.78, macro * 0.8 + med * 0.2);
	vec3 flat_col = mix(grass_color.rgb, olive_scrub_color.rgb, scrub_patch);
	flat_col = mix(flat_col, dry_grass_color.rgb, dry_patch * 0.72);
	flat_col *= mix(0.84, 1.08, med);

	// Coastal sand & pebble transition near sea level with damp waterline darkening.
	float sand_mask = 1.0 - smoothstep(sand_max_height * 0.25, sand_max_height + macro * 2.4, h);
	vec3 shore_col = mix(sand_color.rgb, cliff_light_color.rgb * 0.88, smoothstep(0.55, 0.90, med) * 0.45);
	float damp_mask = 1.0 - smoothstep(0.0, 1.65, h);
	shore_col = mix(shore_col, damp_sand_color.rgb, damp_mask * 0.78);
	flat_col = mix(flat_col, shore_col, sand_mask);

	// Slope-driven transition into cliff limestone, letting thin grass cling to flat ledges.
	float ledge_moss = smoothstep(0.60, 0.88, strata_major) * (1.0 - smoothstep(0.55, 0.86, slope)) * step(2.5, h);
	float cliff_mask = smoothstep(cliff_slope_start, cliff_slope_end, slope + (macro - 0.5) * 0.16);
	vec3 albedo = mix(flat_col, rock_col, cliff_mask);
	albedo = mix(albedo, olive_scrub_color.rgb * 0.88, ledge_moss * 0.34);

	// Warm compacted gravel shoulder blend + contact AO right beside retaining walls/curbs.
	vec3 gravel_col = mix(dry_grass_color.rgb, cliff_dark_color.rgb, 0.48);
	float shoulder_t = clamp(v_shoulder_mask, 0.0, 1.0);
	albedo = mix(albedo, gravel_col, shoulder_t * 0.78);
	albedo *= mix(1.0, 0.74, shoulder_t);

	// Fast analytic strata + fissure normal perturbation (zero extra triplanar noise lookups).
	float strata_slope = cos(strata_phase) * 0.72 * bump_strength * cliff_mask;
	float crag_bump = (med - 0.5) * bump_strength * 0.55 * cliff_mask;
	vec3 perturb = vec3(crag_bump, -strata_slope, (crack - 0.65) * bump_strength * 0.45 * cliff_mask);
	vec3 perturbed_world = normalize(n + perturb);
	vec3 perturbed_view = normalize((VIEW_MATRIX * vec4(perturbed_world, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, perturbed_view, mix(0.14, 0.68, cliff_mask)));

	ALBEDO = clamp(albedo, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.92, 0.80, cliff_mask * cavity_ao);
	SPECULAR = mix(0.10, 0.16, cliff_mask);
}
