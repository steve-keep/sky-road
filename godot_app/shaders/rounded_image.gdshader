shader_type canvas_item;

// Aspect-cover rounded image shader for the right-hand scenic preview pane of HeroRouteCard.

uniform vec2 panel_size = vec2(480.0, 360.0);
// Corner radii in px: (top_right, bottom_right, top_left, bottom_left)
uniform vec4 corner_radii = vec4(24.0, 24.0, 0.0, 0.0);
uniform float bottom_scrim_alpha : hint_range(0.0, 1.0) = 0.42;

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

	float tex_aspect = TEXTURE_PIXEL_SIZE.y / max(TEXTURE_PIXEL_SIZE.x, 0.00001);
	float rect_aspect = safe_size.x / safe_size.y;
	vec2 sample_uv = UV;
	if (rect_aspect > tex_aspect) {
		float scale_y = tex_aspect / rect_aspect;
		sample_uv.y = (sample_uv.y - 0.5) * scale_y + 0.5;
	} else {
		float scale_x = rect_aspect / tex_aspect;
		sample_uv.x = (sample_uv.x - 0.5) * scale_x + 0.5;
	}

	vec4 tex = texture(TEXTURE, sample_uv);
	float scrim = smoothstep(0.52, 1.0, UV.y) * bottom_scrim_alpha;
	vec3 rgb = mix(tex.rgb, vec3(0.055, 0.075, 0.095), scrim);
	float outer_mask = 1.0 - smoothstep(-0.75, 0.75, d);
	COLOR = vec4(rgb, tex.a * outer_mask * COLOR.a);
}
