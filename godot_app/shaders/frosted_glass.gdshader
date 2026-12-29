shader_type canvas_item;

// Lightweight mip-assisted frosted glass shader for Godot 4.3 Mobile renderer.
// Supports per-corner radii, translucent tint, and solid or gradient rim borders.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 panel_size = vec2(400.0, 200.0);
// Corner radii in px: (top_right, bottom_right, top_left, bottom_left)
uniform vec4 corner_radii = vec4(16.0, 16.0, 16.0, 16.0);
uniform vec4 tint_color : source_color = vec4(0.102, 0.133, 0.169, 0.66);
uniform float blur_lod : hint_range(0.0, 5.0) = 2.4;
uniform float blur_spread_px : hint_range(0.0, 12.0) = 3.5;

uniform float border_width : hint_range(0.0, 8.0) = 1.0;
uniform vec4 border_color : source_color = vec4(1.0, 1.0, 1.0, 0.18);
uniform vec4 border_color_end : source_color = vec4(1.0, 1.0, 1.0, 0.18);
uniform bool use_gradient_border = false;

uniform float glow_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(0.18, 0.769, 0.714, 0.45);
uniform vec4 glow_color_end : source_color = vec4(1.0, 0.541, 0.541, 0.45);

float rounded_box_sdf(vec2 p, vec2 b, vec4 r) {
	vec2 r_xy = (p.x > 0.0) ? r.xy : r.zw;
	float rad = (p.y > 0.0) ? r_xy.y : r_xy.x;
	rad = min(rad, min(b.x, b.y));
	vec2 q = abs(p) - b + vec2(rad);
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
}

void fragment() {
	vec2 safe_size = max(panel_size, vec2(1.0));
	vec2 p = (UV - 0.5) * safe_size;
	vec2 b = safe_size * 0.5;
	float d = rounded_box_sdf(p, b, corner_radii);

	// Soft 9-tap mip-assisted blur (keeps 60 fps on mid-tier Android TV / tablet GPUs).
	vec2 texel = SCREEN_PIXEL_SIZE * blur_spread_px;
	vec3 bg = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb * 0.24;
	bg += textureLod(screen_tex, SCREEN_UV + vec2( texel.x,  0.0), blur_lod).rgb * 0.11;
	bg += textureLod(screen_tex, SCREEN_UV + vec2(-texel.x,  0.0), blur_lod).rgb * 0.11;
	bg += textureLod(screen_tex, SCREEN_UV + vec2( 0.0,  texel.y), blur_lod).rgb * 0.11;
	bg += textureLod(screen_tex, SCREEN_UV + vec2( 0.0, -texel.y), blur_lod).rgb * 0.11;
	bg += textureLod(screen_tex, SCREEN_UV + vec2( texel.x,  texel.y) * 0.8, blur_lod).rgb * 0.08;
	bg += textureLod(screen_tex, SCREEN_UV + vec2(-texel.x,  texel.y) * 0.8, blur_lod).rgb * 0.08;
	bg += textureLod(screen_tex, SCREEN_UV + vec2( texel.x, -texel.y) * 0.8, blur_lod).rgb * 0.08;
	bg += textureLod(screen_tex, SCREEN_UV + vec2(-texel.x, -texel.y) * 0.8, blur_lod).rgb * 0.08;

	vec3 fill_rgb = mix(bg, tint_color.rgb, tint_color.a);

	float outer_mask = 1.0 - smoothstep(-0.75, 0.75, d);
	float border_mask = 0.0;
	vec4 active_border = border_color;
	if (border_width > 0.01) {
		border_mask = smoothstep(-border_width - 0.75, -border_width + 0.75, d);
		if (use_gradient_border) {
			float t = clamp(UV.x * 0.85 + UV.y * 0.15, 0.0, 1.0);
			active_border = mix(border_color, border_color_end, t);
		}
	}

	// Optional subtle inner glow along rim for focused glass cards.
	vec3 surface_rgb = fill_rgb;
	if (glow_strength > 0.01) {
		float gt = clamp(UV.x * 0.85 + UV.y * 0.15, 0.0, 1.0);
		vec3 gcol = mix(glow_color.rgb, glow_color_end.rgb, gt);
		float inner_rim = smoothstep(-18.0, 0.0, d) * (1.0 - border_mask);
		surface_rgb = mix(surface_rgb, gcol, inner_rim * glow_strength * 0.28);
	}

	vec3 out_rgb = mix(surface_rgb, active_border.rgb, border_mask * active_border.a);
	float out_a = max(outer_mask, 0.0);
	COLOR = vec4(out_rgb, out_a);
}
