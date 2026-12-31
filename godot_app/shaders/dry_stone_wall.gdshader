shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Lightweight procedural Mallorca dry-stone masonry shader (Mobile Vulkan / PowerVR friendly).
// Renders staggered running-bond stone courses, recessed mortar joints, subtle block color
// variation, limestone grain, and base contact AO on retaining walls, pilasters, and parapets.

uniform vec4 stone_light : source_color = vec4(0.64, 0.58, 0.48, 1.0);
uniform vec4 stone_warm : source_color = vec4(0.56, 0.48, 0.38, 1.0);
uniform vec4 stone_dark : source_color = vec4(0.41, 0.36, 0.30, 1.0);
uniform vec4 mortar_color : source_color = vec4(0.24, 0.21, 0.18, 1.0);
uniform float course_height_m : hint_range(0.12, 0.8) = 0.28;
uniform float block_width_m : hint_range(0.3, 1.6) = 0.68;
uniform float ao_strength : hint_range(0.0, 0.6) = 0.26;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_srgb_color;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

vec3 srgb_to_linear(vec3 c) {
	return mix(
		pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)),
		c * (1.0 / 12.92),
		lessThan(c, vec3(0.04045))
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_srgb_color = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float is_top = smoothstep(0.55, 0.85, n.y);

	// Triplanar-style wall coordinates selecting horizontal axis along the road wall face.
	float horiz = mix(v_world_pos.z, v_world_pos.x, step(abs(n.x), abs(n.z)));
	float row_f = v_world_pos.y / course_height_m;
	float row_id = floor(row_f);
	float row_v = fract(row_f);

	// Running-bond staggered stone courses with slight organic wobble.
	float wobble = (value_noise(vec2(horiz * 1.6, v_world_pos.y * 2.2)) - 0.5) * 0.14;
	float col_f = horiz / block_width_m + mod(row_id, 2.0) * 0.5 + wobble;
	float col_id = floor(col_f);
	float col_u = fract(col_f);

	float block_rand = hash21(vec2(col_id, row_id));
	float grain = value_noise(vec2(horiz * 3.8, v_world_pos.y * 4.2));

	// Mortar joint mask (softly suppressed on top coping faces).
	float h_joint = min(smoothstep(0.0, 0.10, row_v), smoothstep(0.0, 0.10, 1.0 - row_v));
	float v_joint = min(smoothstep(0.0, 0.07, col_u), smoothstep(0.0, 0.07, 1.0 - col_u));
	float stone_mask = mix(h_joint * v_joint, 1.0, is_top);

	vec3 base_stone = mix(stone_dark.rgb, stone_light.rgb, block_rand);
	base_stone = mix(base_stone, stone_warm.rgb, smoothstep(0.35, 0.78, grain) * 0.42);
	base_stone *= mix(0.88, 1.06, grain);

	// Subtle vertex-color tint compatibility (still honors sRGB->linear when vertices are colored).
	vec3 vtx_lin = srgb_to_linear(clamp(v_srgb_color, vec3(0.0), vec3(1.0)));
	float vtx_luma = dot(vtx_lin, vec3(0.299, 0.587, 0.114));
	base_stone *= mix(0.82, 1.08, clamp(vtx_luma * 1.45, 0.0, 1.0));

	vec3 col = mix(mortar_color.rgb, base_stone, stone_mask);

	// Top coping caps slightly lighter & dustier; recessed lower courses darker via crevice AO.
	col = mix(col, stone_light.rgb * 1.05, is_top * 0.35);
	float edge_ao = mix(1.0 - ao_strength, 1.0, stone_mask);
	col *= edge_ao;

	// Lightweight mortar-groove normal relief.
	float g_y = (row_v - 0.5) * (1.0 - stone_mask) * 0.32 * (1.0 - is_top);
	float g_x = (col_u - 0.5) * (1.0 - stone_mask) * 0.25 * (1.0 - is_top);
	vec3 perturbed = normalize(n + vec3(g_x, g_y, (grain - 0.5) * 0.12));
	NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(perturbed, 0.0)).xyz), 0.35));

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.95, 0.84, stone_mask);
	SPECULAR = 0.10;
}
