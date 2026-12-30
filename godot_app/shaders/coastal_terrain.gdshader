shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Stylized Mediterranean triplanar coastal terrain shader (ADR-001, ADR-003).
// Driven automatically by world-space normal (slope) and elevation (y relative to sea level).

uniform vec4 sand_color : source_color = vec4(0.894, 0.808, 0.627, 1.0);
uniform vec4 grass_color : source_color = vec4(0.557, 0.651, 0.376, 1.0);
uniform vec4 dry_grass_color : source_color = vec4(0.753, 0.694, 0.455, 1.0);
uniform vec4 cliff_light_color : source_color = vec4(0.871, 0.835, 0.761, 1.0);
uniform vec4 cliff_dark_color : source_color = vec4(0.698, 0.659, 0.580, 1.0);
uniform float sea_level_y : hint_range(-10.0, 10.0) = 0.0;
uniform float sand_max_height : hint_range(0.5, 25.0) = 5.5;
uniform float cliff_slope_start : hint_range(0.1, 0.9) = 0.34;
uniform float cliff_slope_end : hint_range(0.2, 0.98) = 0.62;
uniform float macro_scale : hint_range(0.005, 0.15) = 0.032;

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
	vec3 bw = abs(wn);
	bw = pow(bw, vec3(3.0));
	bw /= max(bw.x + bw.y + bw.z, 0.0001);
	float nx = value_noise(vec2(wp.z * scale, wp.y * scale * 2.2));
	float ny = value_noise(wp.xz * scale);
	float nz = value_noise(vec2(wp.x * scale, wp.y * scale * 2.2));
	return nx * bw.x + ny * bw.y + nz * bw.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Vertex color R carries an optional road-shoulder blend mask (0 = free terrain, 1 = near shoulder).
	v_shoulder_mask = COLOR.r;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float up_dot = clamp(abs(n.y), 0.0, 1.0);
	float slope = 1.0 - up_dot;
	float h = v_world_pos.y - sea_level_y;

	float macro = triplanar_band_noise(v_world_pos, n, macro_scale);
	float strata = sin(v_world_pos.y * 0.65 + macro * 2.8) * 0.5 + 0.5;
	// Softly stepped stylized tonal bands for limestone rock (no noisy micro-relief).
	float rock_step = smoothstep(0.32, 0.68, mix(strata, macro, 0.45));
	vec3 rock_col = mix(cliff_dark_color.rgb, cliff_light_color.rgb, rock_step);

	// Broad sunlit grass breakup between fresh sage grass and warm dry straw.
	float grass_mix = smoothstep(0.36, 0.72, macro + h * 0.004);
	vec3 flat_col = mix(grass_color.rgb, dry_grass_color.rgb, grass_mix);

	// Coastal sand near sea level fading smoothly into coastal grass.
	float sand_mask = 1.0 - smoothstep(sand_max_height * 0.35, sand_max_height + macro * 2.4, h);
	flat_col = mix(flat_col, sand_color.rgb, sand_mask);

	// Blend flat ground into steep Mallorca limestone cliffs.
	float cliff_mask = smoothstep(cliff_slope_start, cliff_slope_end, slope + (macro - 0.5) * 0.08);
	vec3 albedo = mix(flat_col, rock_col, cliff_mask);

	// Blend road shoulder edges into warm limestone gravel to avoid harsh floating seams.
	vec3 gravel_col = mix(dry_grass_color.rgb, cliff_light_color.rgb, 0.55);
	albedo = mix(albedo, gravel_col, clamp(v_shoulder_mask * 0.65, 0.0, 0.65));

	ALBEDO = albedo;
	ROUGHNESS = mix(0.86, 0.78, cliff_mask);
	SPECULAR = 0.22;
}
