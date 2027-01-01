shader_type sky;

// Stylized Mediterranean sky & cloud shader (Godot 4.3+ Mobile-safe).
// Fixes from raw pack:
//   - Fixed reversed clamp(0.0, 1.0, val) calls on sun_glow, moon_glow, and night_blend.
//   - Guarded horizon/cloud_density/starfield divisions and pow() bases against NaN on PowerVR/Vulkan Mobile.
//   - Added repeat_enable + filter_linear + hint_default_black sampler hints for safe fallback when slots are empty.
//   - Skips night noise texture taps during daytime and skips parallax cloud second-tap during AT_CUBEMAP_PASS.
//   - Added sky_energy & ground_bottom_color uniforms calibrated to lookdev/mediterranean_coast_env.tres.

group_uniforms Sky;
uniform vec4 sky_day : source_color = vec4(0.2471, 0.3961, 0.6627, 1.0);
uniform vec4 horizon_day : source_color = vec4(0.8941, 0.6902, 0.5412, 1.0);
uniform vec4 horizon_sunset : source_color = vec4(0.9529, 0.5882, 0.3686, 1.0);
uniform vec4 sky_sunset : source_color = vec4(0.1765, 0.2392, 0.4314, 1.0);
uniform vec4 horizon_night : source_color = vec4(0.10, 0.13, 0.22, 1.0);
uniform vec4 sky_night : source_color = vec4(0.05, 0.08, 0.15, 1.0);
uniform vec4 ground_bottom_color : source_color = vec4(0.0824, 0.1686, 0.2980, 1.0);
uniform float sky_energy : hint_range(0.0, 2.0, 0.01) = 0.88;
uniform float day_night_mix : hint_range(-1.0, 1.0, 0.05) = 0.22;
uniform bool use_directional_light = true;
uniform vec3 sun_direction_override = vec3(0.877, 0.216, 0.428);
uniform float horizon_exponent : hint_range(0.5, 8.0, 0.1) = 2.2;
uniform float sunset_amount_exponent : hint_range(0.2, 4.0, 0.1) = 1.35;
uniform float night_amount_exponent : hint_range(1.0, 8.0, 0.1) = 4.0;

group_uniforms Clouds;
uniform sampler2D cloud_tex_01 : filter_linear, repeat_enable, hint_default_black;
uniform sampler2D cloud_tex_02 : filter_linear, repeat_enable, hint_default_black;
uniform vec4 cloud_color : source_color = vec4(1.0, 0.8902, 0.8078, 1.0);
uniform vec4 cloud_shadow_color : source_color = vec4(0.3137, 0.2941, 0.4510, 1.0);
uniform vec4 cloud_sun_tint : source_color = vec4(1.0, 0.7686, 0.5333, 1.0);
uniform vec2 cloud_tiling = vec2(0.85, 0.85);
uniform vec2 wind_speed = vec2(0.18, 0.06);
uniform float cloud_density : hint_range(0.0, 1.0, 0.01) = 0.48;
uniform float cloud_depth : hint_range(0.0, 4.0, 0.1) = 1.4;
uniform float cloud_shape_exponent : hint_range(0.2, 5.0, 0.1) = 1.25;
uniform float cloud_occlude_exponent : hint_range(0.2, 4.0, 0.1) = 1.0;

group_uniforms Stars;
uniform sampler2D night_noise_01 : filter_linear, repeat_enable, hint_default_black;
uniform sampler2D night_noise_02 : filter_linear, repeat_enable, hint_default_black;

group_uniforms Sun;
uniform float sun_scale : hint_range(0.005, 0.2, 0.001) = 0.044;
uniform float sun_strength : hint_range(0.0, 16.0, 0.1) = 5.4;
uniform vec4 sun_color : source_color = vec4(1.0, 0.8235, 0.6078, 1.0);

group_uniforms Moon;
uniform float moon_scale : hint_range(0.005, 0.15, 0.001) = 0.025;
uniform float moon_strength : hint_range(0.0, 10.0, 0.1) = 1.2;
uniform vec4 moon_color : source_color = vec4(0.5, 0.55, 0.7, 1.0);

float safe_pow(float x, float e) {
	if (x <= 0.0) {
		return 0.0;
	}
	return pow(max(x, 0.00001), e);
}

float plane_intersection(vec3 origin, vec3 normal, vec3 ray_start, vec3 ray_dir) {
	float denom = dot(ray_dir, normal);
	if (abs(denom) < 0.001) {
		return -1.0;
	}
	return dot(origin - ray_start, normal) / denom;
}

float get_cloud_height(sampler2D tex, vec2 uv) {
	if (cloud_density <= 0.001) {
		return 0.0;
	}
	float height = texture(tex, uv).r;
	float inv_d = 1.0 / max(cloud_density, 0.001);
	height = clamp((height - (1.0 - cloud_density)) * inv_d, 0.0, 1.0);
	return safe_pow(height, cloud_shape_exponent);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	bool has_light = use_directional_light && LIGHT0_ENABLED;
	vec3 fallback_dir = normalize(sun_direction_override);
	vec3 light_dir = has_light ? normalize(LIGHT0_DIRECTION) : fallback_dir;
	float blend = has_light ? light_dir.y : day_night_mix;

	float cloud_value = 0.0;
	float cloud_core = 0.0;
	if (dir.y > 0.015 && cloud_density > 0.001) {
		float raw_t = plane_intersection(vec3(0.0, 1.0, 0.0), vec3(0.0, -1.0, 0.0), vec3(0.0), dir);
		if (raw_t > 0.0) {
			float t = min(raw_t, 28.0);
			vec2 wind = wind_speed * TIME * 0.04;
			vec2 tiling = cloud_tiling * 0.2;
			vec2 cloud_uv1 = dir.xz * t * tiling + wind;
			vec2 cloud_uv2 = dir.xz * t * tiling + wind * 0.5;

			float height1 = get_cloud_height(cloud_tex_01, cloud_uv1);
			float height2 = get_cloud_height(cloud_tex_02, cloud_uv2);

			// Skip second parallax tap during cubemap radiance bakes for lower Mobile frame cost.
			if (!AT_CUBEMAP_PASS && cloud_depth > 0.01) {
				vec2 shift1 = dir.xz * height1 * cloud_depth * 0.06;
				vec2 shift2 = dir.xz * height2 * cloud_depth * 0.06;
				height1 = get_cloud_height(cloud_tex_01, cloud_uv1 + shift1);
				height2 = get_cloud_height(cloud_tex_02, cloud_uv2 + shift2);
			}

			cloud_core = clamp(height1 * height2, 0.0, 1.0);
			cloud_value = clamp(min(height1, mix(height1, cloud_core, 0.62)), 0.0, 1.0);
			cloud_value *= smoothstep(0.015, 0.20, dir.y);
		}
	}

	float cloud_occ = safe_pow(cloud_value, cloud_occlude_exponent);
	float cloud_occ_moon = safe_pow(cloud_value, cloud_occlude_exponent * 2.0);

	float sun_distance = clamp(1.0 - distance(dir, light_dir) - cloud_occ, 0.0, 1.0);
	float sun_disc = smoothstep(1.0 - sun_scale, 1.0, sun_distance);
	float sun_glow = clamp(safe_pow(sun_distance, 3.2) * 0.22, 0.0, 1.0);
	vec3 sun = sun_color.rgb * sun_strength * max(sun_disc, sun_glow);

	float moon_distance = clamp(1.0 - distance(dir, -light_dir) - cloud_occ_moon, 0.0, 1.0);
	float moon_disc = smoothstep(1.0 - moon_scale, 1.0, moon_distance);
	float moon_glow = clamp(safe_pow(moon_distance, 8.0) * 0.07, 0.0, 1.0);
	vec3 moon = moon_color.rgb * moon_strength * max(moon_disc, moon_glow);

	// Skip night noise texture fetches completely during daytime/sunset (saves 2 taps/px on PowerVR).
	float night_blend = clamp(-blend, 0.0, 1.0);
	float night_noise = 0.0;
	float stars = 0.0;
	if (night_blend > 0.001) {
		vec2 star_uv = dir.xz / (abs(dir.y) + 0.25);
		night_noise = texture(night_noise_02, star_uv).r;
		float star_sample = texture(night_noise_01, star_uv).r;
		stars = smoothstep(0.90, 0.96, star_sample);
		stars = clamp((stars - cloud_value * 2.0), 0.0, 1.0) * night_blend + night_noise * 0.01 * night_blend;
	}

	float day_t = safe_pow(clamp(blend, 0.0, 1.0), sunset_amount_exponent);
	float night_keep = safe_pow(clamp(1.0 + blend, 0.0, 1.0), night_amount_exponent);

	vec3 horizon_color = mix(horizon_sunset.rgb, horizon_day.rgb, day_t);
	horizon_color = mix(horizon_night.rgb, horizon_color, night_keep);

	vec3 sky_night_mix = sky_night.rgb * (night_noise * 0.5 + 0.5);
	vec3 sky_color = mix(sky_sunset.rgb, sky_day.rgb, day_t);
	sky_color = mix(sky_night_mix, sky_color, night_keep);

	float horizon_band = safe_pow(clamp(1.0 - abs(dir.y), 0.0, 1.0), horizon_exponent);
	vec3 sky = mix(sky_color, horizon_color, horizon_band);

	// Subtle warm golden-hour scattering halo around the sun azimuth along the horizon.
	float az_warm = safe_pow(clamp(dot(dir, light_dir) * 0.5 + 0.5, 0.0, 1.0), 4.0) * horizon_band;
	sky += horizon_sunset.rgb * az_warm * 0.24 * (1.0 - night_blend);

	// Stronger sunlit puffy cloud contrast: cool slate-lavender undersides vs warm peach/gold rims.
	float cloud_alpha = safe_pow(cloud_value, 0.72);
	float rim_factor = clamp((1.0 - cloud_core) * 0.65 + sun_distance * 0.75, 0.0, 1.0);
	float thickness_shade = smoothstep(0.08, 0.72, cloud_core);
	vec3 lit_cloud = mix(cloud_shadow_color.rgb, cloud_color.rgb, mix(0.55, 0.22, thickness_shade));
	lit_cloud = mix(lit_cloud, cloud_sun_tint.rgb * 1.18, smoothstep(0.28, 0.92, rim_factor));
	sky = mix(sky, lit_cloud, cloud_alpha * 0.88);
	sky += vec3(stars);

	// Ground hemisphere blend matching warm sunset sea horizon tone.
	if (dir.y < 0.0) {
		float g_t = smoothstep(0.0, 0.45, -dir.y);
		sky = mix(horizon_color * 0.82, ground_bottom_color.rgb, g_t);
	}

	if (has_light || !AT_CUBEMAP_PASS) {
		float above_horizon = smoothstep(-0.04, 0.08, dir.y);
		sky += sun * above_horizon;
		sky += moon * above_horizon * night_blend;
	}

	COLOR = max(sky * sky_energy, vec3(0.0));
}
