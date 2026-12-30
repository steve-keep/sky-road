extends Node

# Persistent runtime logger autoload (accessed globally as `AppLogger`).
# NOTE: Intentionally omits `class_name` so it does not collide with the autoload singleton name.

const APP_LOG_PATH: String = "user://solride_debug.log"
const GODOT_LOG_PATH: String = "user://godot.log"
const EXPORT_LOG_PATH: String = "user://solride_export.log"
const MAX_RING_LINES: int = 400
const MAX_GODOT_LOG_BYTES: int = 16384

var _lines: Array[String] = []


func _ready() -> void:
	log_info("BOOT", "SolRide logger initialized")
	log_info("SYS", _build_system_summary())


func log_info(tag: String, message: String) -> void:
	_record("INFO", tag, message)


func log_warn(tag: String, message: String) -> void:
	_record("WARN", tag, message)


func log_error(tag: String, message: String) -> void:
	_record("ERROR", tag, message)


func _record(level: String, tag: String, message: String) -> void:
	var ts := "%.3f" % (float(Time.get_ticks_msec()) / 1000.0)
	var line := "[%ss] [%s] [%s] %s" % [ts, level, tag, message]
	_lines.append(line)
	if _lines.size() > MAX_RING_LINES:
		_lines.remove_at(0)
	print(line)
	_append_to_file(line)


func _append_to_file(line: String) -> void:
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(APP_LOG_PATH) else FileAccess.WRITE
	var file := FileAccess.open(APP_LOG_PATH, mode)
	if file == null:
		return
	if mode == FileAccess.READ_WRITE:
		file.seek_end()
	file.store_line(line)
	file.flush()


func get_combined_report() -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("=== SolRide Mallorca Diagnostic Log ===")
	parts.append(_build_system_summary())
	parts.append("")
	parts.append("--- App Session Log (%s) ---" % APP_LOG_PATH)
	if _lines.is_empty():
		parts.append("(no session entries yet)")
	else:
		for line in _lines:
			parts.append(line)

	parts.append("")
	parts.append("--- Godot Engine Log (%s) ---" % GODOT_LOG_PATH)
	var engine_tail := _read_file_tail(GODOT_LOG_PATH, MAX_GODOT_LOG_BYTES)
	if engine_tail.is_empty():
		parts.append("(empty or unavailable)")
	else:
		parts.append(engine_tail)

	return "\n".join(parts)


func export_report() -> Dictionary:
	var report := get_combined_report()
	var saved_paths: PackedStringArray = PackedStringArray()
	var last_err := ""

	var user_file := FileAccess.open(EXPORT_LOG_PATH, FileAccess.WRITE)
	if user_file != null:
		user_file.store_string(report)
		user_file.flush()
		saved_paths.append(ProjectSettings.globalize_path(EXPORT_LOG_PATH))
	else:
		last_err = "Could not write %s" % EXPORT_LOG_PATH

	# Also attempt saving to Downloads for easy file sharing on Android / desktop.
	var dl_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if not dl_dir.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		var dl_path := dl_dir.path_join("solride_debug_%s.log" % stamp)
		var dl_file := FileAccess.open(dl_path, FileAccess.WRITE)
		if dl_file != null:
			dl_file.store_string(report)
			dl_file.flush()
			saved_paths.append(dl_path)

	if saved_paths.is_empty():
		return {"ok": false, "path": "", "error": last_err}
	return {"ok": true, "path": "\n".join(saved_paths), "error": ""}


func clear_logs() -> void:
	_lines.clear()
	var file := FileAccess.open(APP_LOG_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string("")
		file.flush()
	log_info("LOGS", "Session log cleared")


func _read_file_tail(path: String, max_bytes: int) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var length := file.get_length()
	if length > max_bytes:
		file.seek(length - max_bytes)
	var text := file.get_as_text()
	if length > max_bytes:
		return "...(truncated to last %d bytes)...\n%s" % [max_bytes, text]
	return text


func _build_system_summary() -> String:
	var ver := Engine.get_version_info()
	var core_exists := ClassDB.class_exists("SolRideCore")
	var core_methods: PackedStringArray = PackedStringArray()
	if core_exists:
		for m in ["hello_solride", "list_routes", "load_road_spline", "load_route_fallback_spline", "sample_road_spline"]:
			if ClassDB.class_has_method("SolRideCore", m):
				core_methods.append(m)
	var vp_size := Vector2.ZERO
	if get_viewport() != null:
		vp_size = get_viewport().get_visible_rect().size
	var active_scene := ""
	if get_tree() != null and get_tree().current_scene != null:
		active_scene = get_tree().current_scene.scene_file_path
	return (
		"Godot %s | OS=%s %s | Model=%s | Renderer=%s | GPU=%s | Viewport=%dx%d | Scene=%s | SolRideCore=%s [%s]"
		% [
			str(ver.get("string", "?")),
			OS.get_name(),
			OS.get_version(),
			OS.get_model_name(),
			RenderingServer.get_current_rendering_method(),
			RenderingServer.get_video_adapter_name(),
			int(vp_size.x),
			int(vp_size.y),
			active_scene,
			str(core_exists),
			",".join(core_methods),
		]
	)
