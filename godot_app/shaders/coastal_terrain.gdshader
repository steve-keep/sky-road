shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Stylized Mediterranean triplanar coastal terrain shader (ADR-001, ADR-003).
// Mid-value palette-clamped albedos prevent clipping under direct coastal sunlight
// while keeping crisp limestone cliff strata, grass ledges, and warm coastal sand.

uniform vec4 sand_color : source_color = vec4(0.73, 0.62, 0.44, 1.0);
uniform vec4 grass_color : source_color = vec4(0.30, 0.43, 0.20, 1.0);
uniform vec4 dry_grass_color : source_color = vec4(0.52, 0.46, 0.26, 1.0);
uniform vec4 cliff_light_color : source_color = vec4(0.66, 0.60, 0.51, 1.0);
uniform vec4 cliff_dark_color : source_color = vec4(0.40, 0.35, 0.30, 1.0);
uniform float sea_level_y : hint_range(-10.0, 10.0) = 0.0;
uniform float sand_max_height : hint_range(0.5, 25.0) = 4.8;
uniform float cliff_slope_start : hint_range(0.05, 0.9) = 0.24;
uniform float cliff_slope_end : hint_range(0.15, 0.98) = 0.52;
uniform float macro_scale : hint_range(0.005, 0.15) = 0.042;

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

float triplanar_band_noise(vec3 wp, vec3 wn, float scale) {
	vec3 bw = pow(abs(wn), vec3(3.0));
	bw /= max(bw.x + bw.y + bw.z, 0.0001);
	float nx = value_noise(vec2(wp.z * scale, wp.y * scale * 2.4));
	float ny = value_noise(vec2(wp.xz * scale));
	float nz = value_noise(vec2(wp.x * scale, wp.y * scale * 2.4));
	return nx * bw.x + ny * bw.y + nz * bw.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_shoulder_mask = COLOR.r;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float up_dot = clamp(abs(n.y), 0.0, 1.0);
	float slope = 1.0 - up_dot;
	float h = v_world_pos.y - sea_level_y;

	float macro = triplanar_band_noise(v_world_pos, n, macro_scale);
	float detail = triplanar_band_noise(v_world_pos, n, macro_scale * 3.1);

	// Distinct stepped limestone strata + crevice darkening on steep cliff walls.
	float strata_wave = sin(v_world_pos.y * 0.78 + macro * 3.4) * 0.5 + 0.5;
	float strata_fine = sin(v_world_pos.y * 2.1 + detail * 2.0) * 0.5 + 0.5;
	float rock_band = smoothstep(0.28, 0.72, mix(strata_wave, macro, 0.35));
	vec3 rock_col = mix(cliff_dark_color.rgb, cliff_light_color.rgb, rock_band);
	rock_col *= mix(0.84, 1.04, strata_fine);

	// Rich Mediterranean grass & warm dry straw patches on gentle slopes.
	float grass_mix = smoothstep(0.32, 0.74, macro * 0.75 + detail * 0.25);
	vec3 flat_col = mix(grass_color.rgb, dry_grass_color.rgb, grass_mix);

	// Warm coastal sand near sea level.
	float sand_mask = 1.0 - smoothstep(sand_max_height * 0.30, sand_max_height + macro * 2.0, h);
	flat_col = mix(flat_col, sand_color.rgb, sand_mask);

	// Slope-driven transition into limestone cliff faces.
	float cliff_mask = smoothstep(cliff_slope_start, cliff_slope_end, slope + (macro - 0.5) * 0.12);
	vec3 albedo = mix(flat_col, rock_col, cliff_mask);

	// Subtle limestone gravel blend + AO darkening right next to road shoulders/walls.
	vec3 gravel_col = mix(dry_grass_color.rgb, cliff_dark_color.rgb, 0.55);
	float shoulder_t = clamp(v_shoulder_mask, 0.0, 1.0);
	albedo = mix(albedo, gravel_col, shoulder_t * 0.70);
	albedo *= mix(1.0, 0.80, shoulder_t);

	ALBEDO = albedo;
	ROUGHNESS = mix(0.92, 0.84, cliff_mask);
	SPECULAR = 0.12;
}
