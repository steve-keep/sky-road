shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized Mediterranean ocean shader (US-1.3).
// Opaque mid-to-deep saturated blues avoid washing out against the horizon on Mobile Vulkan.

uniform vec4 shallow_color : source_color = vec4(0.086, 0.663, 0.714, 1.0);
uniform vec4 mid_color : source_color = vec4(0.059, 0.416, 0.635, 1.0);
uniform vec4 deep_color : source_color = vec4(0.039, 0.239, 0.451, 1.0);
uniform vec4 foam_color : source_color = vec4(0.84, 0.91, 0.94, 1.0);
uniform float wave_speed : hint_range(0.05, 1.5) = 0.36;
uniform float wave_scale : hint_range(0.005, 0.25) = 0.048;
uniform float wave_height : hint_range(0.0, 0.6) = 0.12;
uniform float coast_x_ref : hint_range(-1000.0, 1000.0) = 28.0;
uniform float shallow_band_m : hint_range(12.0, 260.0) = 95.0;

varying vec3 v_world_pos;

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
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 uv1 = v_world_pos.xz * wave_scale + vec2(t * 0.50, t * 0.24);
	vec2 uv2 = v_world_pos.xz * (wave_scale * 1.85) + vec2(-t * 0.38, t * 0.58);
	float n1 = wave_noise(uv1);
	float n2 = wave_noise(uv2);
	float ripple = mix(n1, n2, 0.5);

	// Distance-from-coast depth ramp: vibrant turquoise near shore fading into deep cobalt sea.
	float coast_dist = max(0.0, v_world_pos.x - coast_x_ref);
	float depth_t = clamp(coast_dist / shallow_band_m, 0.0, 1.0);
	vec3 base_col = mix(shallow_color.rgb, mid_color.rgb, smoothstep(0.0, 0.36, depth_t));
	base_col = mix(base_col, deep_color.rgb, smoothstep(0.28, 1.0, depth_t));

	// Subtle cool Fresnel sheen (kept restrained so grazing sea stays rich blue, not white).
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	base_col = mix(base_col, vec3(0.24, 0.53, 0.78), fresnel * 0.16);

	// Restrained shoreline foam & delicate open-water glint lines.
	float shore_band = (1.0 - smoothstep(0.0, 0.09, depth_t));
	float foam_pulse = sin(depth_t * 42.0 - t * 2.8 + ripple * 4.0) * 0.5 + 0.5;
	float shore_foam = smoothstep(0.62, 0.90, shore_band * 1.05 + foam_pulse * shore_band * 0.35);
	float crest_foam = smoothstep(0.84, 0.95, ripple) * (1.0 - depth_t * 0.4) * 0.22;
	float foam = clamp(max(shore_foam, crest_foam), 0.0, 1.0);

	ALBEDO = mix(base_col, foam_color.rgb, foam * 0.65);
	vec3 wave_n_world = normalize(vec3((n1 - 0.5) * 0.28, 1.0, (n2 - 0.5) * 0.28));
	vec3 wave_n_view = normalize((VIEW_MATRIX * vec4(wave_n_world, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, wave_n_view, 0.38));
	ROUGHNESS = mix(0.32, 0.72, foam);
	SPECULAR = 0.28;
	ALPHA = 1.0;
}
