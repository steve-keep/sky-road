shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Subtle vertex wind sway for GPU-instanced MultiMeshInstance3D foliage (US-3.2).
// INSTANCE_CUSTOM.r carries per-instance phase offset so clusters never sway in lockstep.

uniform float sway_strength : hint_range(0.0, 0.45) = 0.10;
uniform float sway_speed : hint_range(0.2, 4.0) = 1.45;
uniform float roughness_val : hint_range(0.2, 1.0) = 0.78;
uniform float tint_variation : hint_range(0.0, 0.25) = 0.08;

varying float v_height_t;
varying float v_phase;

void vertex() {
	float h = max(0.0, VERTEX.y);
	v_height_t = clamp(h * 0.35, 0.0, 1.0);
	v_phase = INSTANCE_CUSTOM.r;
	float t = TIME * sway_speed + v_phase * 6.28318;
	float gust = sin(t) * 0.65 + cos(t * 1.7 + VERTEX.x * 0.9) * 0.35;
	VERTEX.x += gust * sway_strength * v_height_t;
	VERTEX.z += sin(t * 0.8 + 1.2) * sway_strength * 0.5 * v_height_t;
}

void fragment() {
	vec3 base = COLOR.rgb;
	// Subtle warm sunlit lift at upper crown tips + gentle per-instance chroma variety.
	float crown_lift = 1.0 + v_height_t * 0.14;
	float inst_shift = 1.0 + (v_phase - 0.5) * tint_variation * 2.0;
	ALBEDO = clamp(base * crown_lift * inst_shift, vec3(0.0), vec3(1.0));
	ROUGHNESS = roughness_val;
	SPECULAR = 0.16;
}
