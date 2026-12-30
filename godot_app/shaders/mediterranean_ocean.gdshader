shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized Mediterranean ocean shader (US-1.3).
// Mobile-friendly for Vulkan Forward Mobile (avoids heavy depth-buffer reads on tile GPUs).

uniform vec4 shallow_color : source_color = vec4(0.141, 0.757, 0.788, 1.0);
uniform vec4 mid_color : source_color = vec4(0.078, 0.467, 0.682, 1.0);
uniform vec4 deep_color : source_color = vec4(0.043, 0.271, 0.471, 1.0);
uniform vec4 foam_color : source_color = vec4(0.957, 0.980, 0.988, 1.0);
uniform float wave_speed : hint_range(0.05, 1.5) = 0.38;
uniform float wave_scale : hint_range(0.005, 0.25) = 0.045;
uniform float wave_height : hint_range(0.0, 0.6) = 0.14;
uniform float coast_x_ref : hint_range(-500.0, 500.0) = 16.0;
uniform float shallow_band_m : hint_range(8.0, 180.0) = 58.0;

varying vec3 v_world_pos;
varying float v_shore_t;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float wave_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float swell = sin(wp.x * 0.075 + t * 1.4) * 0.55 + cos(wp.z * 0.062 - t * 1.1) * 0.45;
	VERTEX.y += swell * wave_height;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Vertex color R encodes optional distance-to-shore mask (1 = shoreline, 0 = deep sea).
	v_shore_t = COLOR.r;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 uv1 = v_world_pos.xz * wave_scale + vec2(t * 0.55, t * 0.28);
	vec2 uv2 = v_world_pos.xz * (wave_scale * 1.75) + vec2(-t * 0.42, t * 0.61);
	float n1 = wave_noise(uv1);
	float n2 = wave_noise(uv2);
	float ripple = mix(n1, n2, 0.5);

	// Distance-based depth ramp so shallow turquoise bands hug the coast gracefully.
	float coast_dist = max(0.0, v_world_pos.x - coast_x_ref);
	float depth_from_x = clamp(coast_dist / shallow_band_m, 0.0, 1.0);
	float depth_t = clamp(mix(depth_from_x, 1.0 - v_shore_t, step(0.01, v_shore_t)), 0.0, 1.0);

	vec3 base_col = mix(shallow_color.rgb, mid_color.rgb, smoothstep(0.0, 0.42, depth_t));
	base_col = mix(base_col, deep_color.rgb, smoothstep(0.32, 1.0, depth_t));

	// Fresnel sky lift for bright Mediterranean sparkle at grazing angles.
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	base_col = mix(base_col, vec3(0.76, 0.92, 0.98), fresnel * 0.28);

	// Animated shoreline foam + occasional broad stylized wave crests.
	float shore_band = (1.0 - smoothstep(0.0, 0.16, depth_t));
	float foam_pulse = sin(depth_t * 28.0 - t * 3.0 + ripple * 4.5) * 0.5 + 0.5;
	float shore_foam = smoothstep(0.55, 0.85, shore_band * 1.2 + foam_pulse * shore_band * 0.45);
	float crest_foam = smoothstep(0.78, 0.91, ripple) * (1.0 - depth_t * 0.55) * 0.35;
	float foam = clamp(max(shore_foam, crest_foam), 0.0, 1.0);

	ALBEDO = mix(base_col, foam_color.rgb, foam * 0.88);
	// Perturb view-space normal slightly for sunlit water shimmer.
	vec3 wave_n_world = normalize(vec3((n1 - 0.5) * 0.26, 1.0, (n2 - 0.5) * 0.26));
	vec3 wave_n_view = normalize((VIEW_MATRIX * vec4(wave_n_world, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, wave_n_view, 0.42));
	ROUGHNESS = mix(0.14, 0.65, foam);
	SPECULAR = 0.62;
	ALPHA = 0.94;
}
