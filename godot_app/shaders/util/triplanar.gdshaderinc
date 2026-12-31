// Reusable Mobile-safe triplanar mapping helpers for Godot 4.3+ `spatial` shaders.
// NOTE: Intentionally NOT `#include`d in `shaders/main.gdshader` (`shader_type sky`),
// because sky shaders evaluate `EYEDIR` rather than surface world positions/normals.

vec3 triplanar_blend_weights(vec3 world_normal, float sharpness) {
	vec3 w = abs(world_normal);
	float safe_sharp = max(sharpness, 0.5);
	w = vec3(
		w.x > 0.0 ? pow(w.x, safe_sharp) : 0.0,
		w.y > 0.0 ? pow(w.y, safe_sharp) : 0.0,
		w.z > 0.0 ? pow(w.z, safe_sharp) : 0.0
	);
	float sum = max(w.x + w.y + w.z, 0.0001);
	return w / sum;
}

vec4 sample_triplanar_rgba(sampler2D tex, vec3 world_pos, vec3 world_normal, float scale, float sharpness) {
	vec3 w = triplanar_blend_weights(world_normal, sharpness);
	vec4 x_proj = texture(tex, world_pos.zy * scale);
	vec4 y_proj = texture(tex, world_pos.xz * scale);
	vec4 z_proj = texture(tex, world_pos.xy * scale);
	return x_proj * w.x + y_proj * w.y + z_proj * w.z;
}

float sample_triplanar_r(sampler2D tex, vec3 world_pos, vec3 world_normal, float scale, float sharpness) {
	vec3 w = triplanar_blend_weights(world_normal, sharpness);
	float x_proj = texture(tex, world_pos.zy * scale).r;
	float y_proj = texture(tex, world_pos.xz * scale).r;
	float z_proj = texture(tex, world_pos.xy * scale).r;
	return x_proj * w.x + y_proj * w.y + z_proj * w.z;
}
