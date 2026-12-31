shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized Mediterranean asphalt road shader (Task 4).
// Decodes vertex COLOR from sRGB->linear, adds subtle tarmac tonal breakup and gutter edge AO.
// Paired with confirmed +Y (CW) quad winding in ride_sector.gd so sunlight shades the tarmac cleanly.

uniform float noise_scale : hint_range(0.05, 1.5) = 0.34;
uniform float ao_strength : hint_range(0.0, 0.6) = 0.24;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.085;

varying vec3 v_world_pos;
varying vec3 v_srgb_color;
varying float v_edge_u;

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

vec3 srgb_to_linear(vec3 c) {
	return mix(
		pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)),
		c * (1.0 / 12.92),
		lessThan(c, vec3(0.04045))
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_srgb_color = COLOR.rgb;
	v_edge_u = UV.x;
}

void fragment() {
	vec3 lin = srgb_to_linear(clamp(v_srgb_color, vec3(0.0), vec3(1.0)));
	float n_broad = tarmac_noise(v_world_pos.xz * noise_scale);
	float n_fine = tarmac_noise(v_world_pos.xz * (noise_scale * 4.6));
	float grit = mix(n_broad, n_fine, 0.48) - 0.5;

	// Edge AO darkening along both gutters (UV.x = 0 left edge, 1 right edge, 0.5 center markings).
	float edge_dist = abs(v_edge_u - 0.5) * 2.0;
	float gutter_ao = 1.0 - smoothstep(0.70, 1.0, edge_dist) * ao_strength;

	vec3 col = lin * (1.0 + grit * grain_strength) * gutter_ao;
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(0.86 - n_broad * 0.07, 0.76, 0.95);
	SPECULAR = 0.12;
}
