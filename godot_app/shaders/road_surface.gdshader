shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Mobile/Vulkan-safe sun-bleached Mediterranean road surface shader.
// Zero texture fetches (pure lightweight ALU noise) to keep PowerVR shader_warmup_2f fast.
// Expects continuous ribbon UVs: UV.x in [0..1] across ribbon width, UV.y = cumulative meters.

group_uniforms Palette;
uniform vec4 asphalt_base_color : source_color = vec4(0.425, 0.410, 0.390, 1.0);
uniform vec4 asphalt_aggregate_color : source_color = vec4(0.555, 0.530, 0.495, 1.0);
uniform vec4 shoulder_gravel_color : source_color = vec4(0.670, 0.612, 0.510, 1.0);
uniform vec4 edge_line_color : source_color = vec4(0.865, 0.855, 0.815, 1.0);
uniform vec4 center_line_color : source_color = vec4(0.905, 0.720, 0.335, 1.0);

group_uniforms Geometry;
uniform float road_half_width_m : hint_range(2.0, 8.0) = 5.0;
uniform float ribbon_half_width_m : hint_range(2.5, 9.0) = 5.55;
uniform float shoulder_blend_width : hint_range(0.02, 0.20) = 0.085;
uniform float edge_line_width_m : hint_range(0.08, 0.30) = 0.16;
uniform float center_line_width_m : hint_range(0.08, 0.30) = 0.18;
uniform float dash_length_m : hint_range(2.0, 20.0) = 5.5;
uniform float dash_period_m : hint_range(4.0, 32.0) = 12.0;

group_uniforms Surface;
uniform float noise_scale : hint_range(0.05, 2.0) = 0.42;
uniform float grain_strength : hint_range(0.0, 0.35) = 0.15;
uniform float wear_strength : hint_range(0.0, 0.50) = 0.26;
uniform float line_chip_strength : hint_range(0.0, 0.80) = 0.38;
uniform float base_roughness : hint_range(0.40, 1.0) = 0.84;
uniform float wear_roughness_drop : hint_range(0.0, 0.35) = 0.24;
uniform float ao_strength : hint_range(0.0, 0.50) = 0.10;
uniform float specular_level : hint_range(0.0, 0.50) = 0.19;

varying vec3 v_world_pos;
varying float v_u;
varying float v_dist_m;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float tarmac_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_u = UV.x;
	v_dist_m = UV.y;
}

void fragment() {
	float u = v_u;
	float abs_lat_m = abs(u - 0.5) * (ribbon_half_width_m * 2.0);
	float fw_lat = max(fwidth(abs_lat_m), 0.015);
	float fw_dist = max(fwidth(v_dist_m), 0.02);

	// Multi-scale sun-bleached asphalt grain + subtle longitudinal weathering streaks.
	float n_macro = tarmac_noise(v_world_pos.xz * (noise_scale * 0.16));
	float n_mid = tarmac_noise(v_world_pos.xz * noise_scale);
	float n_fine = tarmac_noise(v_world_pos.xz * (noise_scale * 6.8));
	float n_streak = tarmac_noise(vec2(abs_lat_m * 3.1, v_dist_m * 0.11));

	vec3 asphalt = mix(asphalt_base_color.rgb, asphalt_aggregate_color.rgb, n_mid * 0.62 + n_fine * 0.38);
	float grit = (n_fine - 0.5) * 0.65 + (n_macro - 0.5) * 0.55;
	asphalt *= (1.0 + grit * grain_strength);

	// Twin worn tire tracks in each lane scaled proportionally to road_half_width_m.
	float track_d1 = abs(abs_lat_m - road_half_width_m * 0.36);
	float track_d2 = abs(abs_lat_m - road_half_width_m * 0.66);
	float wear_band = exp(-track_d1 * track_d1 * 5.2) + exp(-track_d2 * track_d2 * 4.8) * 0.72;
	wear_band = clamp(wear_band * (0.72 + n_streak * 0.45), 0.0, 1.0);
	asphalt *= (1.0 - wear_band * wear_strength * 0.45);

	// Soft faded edge lines inset ~0.50 m inside road_half_width_m.
	float edge_center_m = road_half_width_m - 0.50;
	float half_edge_w = edge_line_width_m * 0.5;
	float edge_mask = 1.0 - smoothstep(half_edge_w - fw_lat, half_edge_w + fw_lat, abs(abs_lat_m - edge_center_m));

	// Dashed amber-yellow centerline using continuous meter-based UV.y.
	float half_center_w = center_line_width_m * 0.5;
	float center_lat = 1.0 - smoothstep(half_center_w - fw_lat, half_center_w + fw_lat, abs_lat_m);
	float phase_m = mod(v_dist_m, dash_period_m);
	float dash_in = smoothstep(0.0, fw_dist, phase_m);
	float dash_out = 1.0 - smoothstep(dash_length_m - fw_dist, dash_length_m + fw_dist, phase_m);
	float center_mask = center_lat * dash_in * dash_out;

	// Chipped & weathered road paint breakup so stripes sit naturally inside the asphalt.
	float chip_noise = tarmac_noise(vec2(u * 38.0, v_dist_m * 2.1));
	float chip_fade = tarmac_noise(vec2(u * 7.0, v_dist_m * 0.28));
	float paint_keep = clamp(1.0 - smoothstep(0.45, 0.85, chip_noise) * line_chip_strength, 0.15, 1.0);
	paint_keep *= mix(0.76, 0.96, chip_fade);

	vec3 col = mix(asphalt, edge_line_color.rgb, edge_mask * paint_keep * 0.86);
	col = mix(col, center_line_color.rgb, center_mask * paint_keep * 0.88);

	// Subtle neutral gutter AO near the road edge (kept gentle to avoid blue sunset shadow crush).
	float norm_edge = clamp(abs_lat_m / max(road_half_width_m, 0.5), 0.0, 1.0);
	float gutter_ao = 1.0 - smoothstep(0.78, 1.0, norm_edge) * ao_strength;
	col *= gutter_ao;

	// Feathered limestone gravel shoulder blend along the outer ribbon margins.
	float shoulder_edge_m = road_half_width_m + 0.04;
	float feather_m = max(shoulder_blend_width * ribbon_half_width_m * 2.0, 0.18);
	float gravel_noise = (tarmac_noise(v_world_pos.xz * 2.3) - 0.5) * 0.26;
	float gravel_t = smoothstep(shoulder_edge_m - feather_m * 0.55, shoulder_edge_m + feather_m * 0.55, abs_lat_m + gravel_noise);
	vec3 gravel = shoulder_gravel_color.rgb * (0.90 + n_fine * 0.22);
	col = mix(col, gravel, gravel_t);

	// Polished tire tracks catch low golden-hour sunset highlights while gravel stays matte.
	float paint_amt = max(edge_mask, center_mask) * paint_keep;
	float rough = base_roughness - wear_band * wear_roughness_drop + n_mid * 0.06 - paint_amt * 0.08;
	rough = mix(rough, 0.95, gravel_t);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.45, 0.98);
	SPECULAR = mix(specular_level * (1.0 + wear_band * 0.35), 0.06, gravel_t);
}
