shader_type canvas_item;

// Coral-to-teal gradient capsule button shader for StartRideCTA (DLS v3 section 5.4).

uniform vec2 panel_size = vec2(320.0, 64.0);
uniform vec4 color_start : source_color = vec4(1.0, 0.478, 0.478, 1.0);
uniform vec4 color_end : source_color = vec4(0.18, 0.769, 0.714, 1.0);
uniform float brightness : hint_range(0.5, 1.4) = 1.0;
uniform float border_width : hint_range(0.0, 8.0) = 0.0;
uniform vec4 border_color : source_color = vec4(1.0, 1.0, 1.0, 0.85);
uniform vec4 border_color_end : source_color = vec4(1.0, 0.541, 0.541, 0.9);
uniform float subtle_inner_highlight : hint_range(0.0, 0.4) = 0.14;

float capsule_sdf(vec2 p, vec2 b, float rad) {
	vec2 q = abs(p) - b + vec2(rad);
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
}

void fragment() {
	vec2 safe_size = max(panel_size, vec2(1.0));
	vec2 p = (UV - 0.5) * safe_size;
	vec2 b = safe_size * 0.5;
	float rad = min(b.x, b.y);
	float d = capsule_sdf(p, b, rad);

	float t = clamp(UV.x, 0.0, 1.0);
	vec3 grad_rgb = mix(color_start.rgb, color_end.rgb, t) * brightness;
	float top_gloss = (1.0 - smoothstep(0.0, 0.55, UV.y)) * subtle_inner_highlight;
	grad_rgb = mix(grad_rgb, vec3(1.0), top_gloss);

	float outer_mask = 1.0 - smoothstep(-0.75, 0.75, d);
	float border_mask = 0.0;
	vec4 active_border = mix(border_color, border_color_end, t);
	if (border_width > 0.01) {
		border_mask = smoothstep(-border_width - 0.75, -border_width + 0.75, d);
	}

	vec3 out_rgb = mix(grad_rgb, active_border.rgb, border_mask * active_border.a);
	COLOR = vec4(out_rgb, outer_mask);
}
