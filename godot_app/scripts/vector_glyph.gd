extends Control
class_name VectorGlyph

# Crisp geometric vector icons drawn with CanvasItem primitives so Android TV and headless Linux
# never render missing emoji tofu boxes.

enum Kind {
	BATTERY,
	BLUETOOTH,
	WIFI,
	ROUTE_LINK,
	ELEVATION,
	CLOCK,
	GRADE,
	PIN,
	PLAY_CIRCLE,
	CYCLIST,
	SPARKLE,
}

var kind: Kind = Kind.BATTERY:
	set(value):
		kind = value
		queue_redraw()

var glyph_color: Color = Color.WHITE:
	set(value):
		glyph_color = value
		queue_redraw()


static func create(icon_kind: Kind, icon_size: float = 20.0, col: Color = DesignTokens.TEXT_PRIMARY) -> VectorGlyph:
	var g := VectorGlyph.new()
	g.kind = icon_kind
	g.glyph_color = col
	g.custom_minimum_size = Vector2(icon_size, icon_size)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


func _draw() -> void:
	var s := minf(size.x, size.y)
	var ox := (size.x - s) * 0.5
	var oy := (size.y - s) * 0.5
	var o := Vector2(ox, oy)
	var lw := maxf(s * 0.085, 1.5)
	var c := glyph_color

	match kind:
		Kind.BATTERY:
			draw_rect(Rect2(o + Vector2(s * 0.12, s * 0.30), Vector2(s * 0.66, s * 0.40)), c, false, lw)
			draw_rect(Rect2(o + Vector2(s * 0.80, s * 0.40), Vector2(s * 0.08, s * 0.20)), c, true)
			draw_rect(Rect2(o + Vector2(s * 0.21, s * 0.39), Vector2(s * 0.38, s * 0.22)), c, true)
		Kind.BLUETOOTH:
			var cx := ox + s * 0.5
			draw_polyline(
				PackedVector2Array([
					Vector2(cx - s * 0.22, oy + s * 0.34),
					Vector2(cx + s * 0.20, oy + s * 0.68),
					Vector2(cx, oy + s * 0.86),
					Vector2(cx, oy + s * 0.14),
					Vector2(cx + s * 0.20, oy + s * 0.32),
					Vector2(cx - s * 0.22, oy + s * 0.66),
				]),
				c,
				lw,
				true
			)
		Kind.WIFI:
			var base := o + Vector2(s * 0.5, s * 0.74)
			draw_arc(base, s * 0.16, deg_to_rad(-135.0), deg_to_rad(-45.0), 12, c, lw, true)
			draw_arc(base, s * 0.34, deg_to_rad(-135.0), deg_to_rad(-45.0), 16, c, lw, true)
			draw_arc(base, s * 0.52, deg_to_rad(-135.0), deg_to_rad(-45.0), 20, c, lw, true)
			draw_circle(base + Vector2(0.0, s * 0.03), maxf(s * 0.06, 1.5), c)
		Kind.ROUTE_LINK:
			draw_arc(o + Vector2(s * 0.30, s * 0.68), s * 0.16, 0.0, TAU, 14, c, lw, true)
			draw_arc(o + Vector2(s * 0.70, s * 0.32), s * 0.16, 0.0, TAU, 14, c, lw, true)
			draw_line(o + Vector2(s * 0.41, s * 0.57), o + Vector2(s * 0.59, s * 0.43), c, lw, true)
		Kind.ELEVATION:
			draw_polyline(
				PackedVector2Array([
					o + Vector2(s * 0.10, s * 0.76),
					o + Vector2(s * 0.38, s * 0.38),
					o + Vector2(s * 0.56, s * 0.58),
					o + Vector2(s * 0.88, s * 0.24),
				]),
				c,
				lw,
				true
			)
			draw_polyline(
				PackedVector2Array([
					o + Vector2(s * 0.68, s * 0.24),
					o + Vector2(s * 0.88, s * 0.24),
					o + Vector2(s * 0.88, s * 0.44),
				]),
				c,
				lw,
				true
			)
		Kind.CLOCK:
			var center := o + Vector2(s * 0.5, s * 0.5)
			draw_arc(center, s * 0.38, 0.0, TAU, 20, c, lw, true)
			draw_line(center, center + Vector2(0.0, -s * 0.22), c, lw, true)
			draw_line(center, center + Vector2(s * 0.18, s * 0.08), c, lw, true)
		Kind.GRADE:
			draw_polyline(
				PackedVector2Array([
					o + Vector2(s * 0.12, s * 0.72),
					o + Vector2(s * 0.84, s * 0.28),
				]),
				c,
				lw,
				true
			)
			draw_polyline(
				PackedVector2Array([
					o + Vector2(s * 0.62, s * 0.28),
					o + Vector2(s * 0.84, s * 0.28),
					o + Vector2(s * 0.84, s * 0.50),
				]),
				c,
				lw,
				true
			)
			draw_line(o + Vector2(s * 0.12, s * 0.78), o + Vector2(s * 0.88, s * 0.78), c, lw * 0.85, true)
		Kind.PIN:
			var pc := o + Vector2(s * 0.5, s * 0.40)
			draw_arc(pc, s * 0.24, deg_to_rad(150.0), deg_to_rad(390.0), 16, c, lw, true)
			draw_line(pc + Vector2(-s * 0.21, s * 0.12), o + Vector2(s * 0.5, s * 0.88), c, lw, true)
			draw_line(pc + Vector2(s * 0.21, s * 0.12), o + Vector2(s * 0.5, s * 0.88), c, lw, true)
			draw_circle(pc, s * 0.08, c)
		Kind.PLAY_CIRCLE:
			var cc := o + Vector2(s * 0.5, s * 0.5)
			draw_arc(cc, s * 0.40, 0.0, TAU, 22, c, lw, true)
			draw_colored_polygon(
				PackedVector2Array([
					o + Vector2(s * 0.42, s * 0.32),
					o + Vector2(s * 0.68, s * 0.50),
					o + Vector2(s * 0.42, s * 0.68),
				]),
				c
			)
		Kind.CYCLIST:
			draw_cyclist_bike(self, o + Vector2(s * 0.5, s * 0.58), s * 0.90, 0.0, c, c, lw * 0.9)
		Kind.SPARKLE:
			var sc := o + Vector2(s * 0.5, s * 0.5)
			draw_colored_polygon(
				PackedVector2Array([
					sc + Vector2(0.0, -s * 0.38),
					sc + Vector2(s * 0.10, -s * 0.10),
					sc + Vector2(s * 0.38, 0.0),
					sc + Vector2(s * 0.10, s * 0.10),
					sc + Vector2(0.0, s * 0.38),
					sc + Vector2(-s * 0.10, s * 0.10),
					sc + Vector2(-s * 0.38, 0.0),
					sc + Vector2(-s * 0.10, -s * 0.10),
				]),
				c
			)


static func draw_cyclist_bike(
	canvas: CanvasItem,
	wheel_center: Vector2,
	bike_width: float,
	angle_rad: float,
	frame_color: Color,
	wheel_color: Color,
	line_w: float = 2.2
) -> void:
	var r := bike_width * 0.18
	var rear_local := Vector2(-bike_width * 0.28, -r)
	var front_local := Vector2(bike_width * 0.28, -r)
	var bb_local := Vector2(-bike_width * 0.02, -r * 0.92)
	var seat_local := Vector2(-bike_width * 0.14, -r * 2.35)
	var stem_local := Vector2(bike_width * 0.16, -r * 2.45)
	var bar_local := Vector2(bike_width * 0.24, -r * 2.30)

	var rot := func(v: Vector2) -> Vector2:
		return wheel_center + v.rotated(angle_rad)

	canvas.draw_arc(rot.call(rear_local), r, 0.0, TAU, 16, wheel_color, line_w, true)
	canvas.draw_arc(rot.call(front_local), r, 0.0, TAU, 16, wheel_color, line_w, true)
	# Frame triangle + fork + seat/handlebars
	canvas.draw_line(rot.call(rear_local), rot.call(bb_local), frame_color, line_w, true)
	canvas.draw_line(rot.call(rear_local), rot.call(seat_local), frame_color, line_w, true)
	canvas.draw_line(rot.call(bb_local), rot.call(seat_local), frame_color, line_w, true)
	canvas.draw_line(rot.call(bb_local), rot.call(stem_local), frame_color, line_w, true)
	canvas.draw_line(rot.call(seat_local), rot.call(stem_local), frame_color, line_w, true)
	canvas.draw_line(rot.call(stem_local), rot.call(front_local), frame_color, line_w, true)
	canvas.draw_line(rot.call(stem_local), rot.call(bar_local), frame_color, line_w, true)
	# Saddle
	canvas.draw_line(
		rot.call(seat_local + Vector2(-r * 0.45, -r * 0.18)),
		rot.call(seat_local + Vector2(r * 0.38, -r * 0.18)),
		frame_color,
		line_w * 1.15,
		true
	)
