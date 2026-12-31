shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized transparent Mediterranean ocean shader (Godot 4.3+ Mobile Vulkan reverse-Z safe).
// Uses depth_draw_never so underwater sand/seabed stays visible along the shallow band with
// smooth turquoise->cobalt depth transition and animated shoreline foam.

// Use nearest/no-repeat on depth texture to avoid mipmap bleeding across cliff silhouettes on Mobile Vulkan.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform vec4 shallow_color : source_color = vec4(0.086, 0.663, 0.714, 1.0);
uniform vec4 mid_color : source_color = vec4(0.059, 0.416, 0.635, 1.0);
uniform vec4 deep_color : source_color = vec4(0.039, 0.239, 0.451, 1.0);
uniform vec4 foam_color : source_color = vec4(0.84, 0.91, 0.94, 1.0);
uniform float wave_speed : hint_range(0.05, 1.5) = 0.36;
uniform float wave_scale : hint_range(0.005, 0.25) = 0.048;
uniform float wave_height : hint_range(0.0, 0.6) = 0.08;
uniform float max_depth_m : hint_range(2.0, 40.0) = 12.0;
uniform float foam_depth_m : hint_range(0.15, 3.0) = 1.15;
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

	// Fallback offshore depth estimate when reverse-Z depth hits far plane / no floor geometry.
	float coast_dist = max(0.0, v_world_pos.x - coast_x_ref);
	float fallback_depth_t = clamp(coast_dist / max(shallow_band_m, 1.0), 0.0, 1.0);
	float water_depth = fallback_depth_t * max_depth_m;

	// Godot 4.3+ Vulkan reverse-Z depth reconstruction using INV_PROJECTION_MATRIX.
	float has_depth = 0.0;
	float behind_terrain = 0.0;
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	if (raw_depth > 0.0001 && raw_depth < 0.9999) {
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
		vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		if (abs(view_pos.w) > 0.0001) {
			view_pos.xyz /= view_pos.w;
			float scene_dist = -view_pos.z;
			float frag_dist = -VERTEX.z;
			float measured = scene_dist - frag_dist;
			if (measured < 0.0) {
				behind_terrain = 1.0;
			} else if (measured < 250.0) {
				water_depth = measured;
				has_depth = 1.0;
			}
		}
	}

	float depth_t = clamp(water_depth / max(max_depth_m, 0.5), 0.0, 1.0);
	vec3 base_col = mix(shallow_color.rgb, mid_color.rgb, smoothstep(0.0, 0.36, depth_t));
	base_col = mix(base_col, deep_color.rgb, smoothstep(0.28, 1.0, depth_t));

	// Subtle cool Fresnel sheen (restrained so grazing sea stays rich cobalt, not white).
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	base_col = mix(base_col, vec3(0.24, 0.53, 0.78), fresnel * 0.16);

	// Animated shoreline foam driven by real reverse-Z water depth + delicate open-water crests.
	float edge_fade = mix(1.0, smoothstep(0.04, 0.35, water_depth), has_depth) * (1.0 - behind_terrain);
	float shore_band = (1.0 - smoothstep(0.05, max(foam_depth_m, 0.25), water_depth)) * edge_fade;
	float foam_pulse = sin(water_depth * 6.5 - t * 3.1 + ripple * 4.5) * 0.5 + 0.5;
	float shore_foam = smoothstep(0.45, 0.86, shore_band * 1.08 + foam_pulse * shore_band * 0.38);
	float crest_foam = smoothstep(0.84, 0.95, ripple) * (1.0 - depth_t * 0.4) * 0.20 * (1.0 - behind_terrain);
	float foam = clamp(max(shore_foam, crest_foam), 0.0, 1.0);

	ALBEDO = mix(base_col, foam_color.rgb, foam * 0.72);
	vec3 wave_n_world = normalize(vec3((n1 - 0.5) * 0.28, 1.0, (n2 - 0.5) * 0.28));
	vec3 wave_n_view = normalize((VIEW_MATRIX * vec4(wave_n_world, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, wave_n_view, 0.38));
	ROUGHNESS = mix(0.28, 0.72, foam);
	SPECULAR = 0.30;
	// Softly feather shoreline alpha to 0 at intersection to prevent cyan strips along rock/roads.
	float base_alpha = mix(0.32, 0.94, smoothstep(0.02, 0.24, depth_t)) * edge_fade;
	ALPHA = clamp(max(base_alpha, foam * 0.84 * edge_fade), 0.0, 1.0);
}
