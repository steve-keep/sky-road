extends Node

# Persistent runtime logger autoload (accessed at /root/AppLogger).
# Kept intentionally simple and explicitly typed for maximum Godot 4.3 Android compatibility.
# NOTE: Omits `class_name` so it never collides with the autoload singleton name.

const APP_LOG_PATH: String = "user://solride_debug.log"
const GODOT_LOG_PATH: String = "user://godot.log"
const EXPORT_LOG_PATH: String = "user://solride_export.log"
const MAX_RING_LINES: int = 400
const MAX_GODOT_LOG_BYTES: int = 16384

var _lines: Array[String] = []


func _ready() -> void:
	log_info("BOOT", "SolRide logger initialized")
	log_info("SYS", build_system_summary())


func log_info(tag: String, message: String) -> void:
	record_entry("INFO", tag, message)


func log_warn(tag: String, message: String) -> void:
	record_entry("WARN", tag, message)


func log_error(tag: String, message: String) -> void:
	record_entry("ERROR", tag, message)


func record_entry(level: String, tag: String, message: String) -> void:
	var secs: float = float(Time.get_ticks_msec()) / 1000.0
	var line: String = "[" + ("%.3f" % secs) + "s] [" + level + "] [" + tag + "] " + message
	_lines.append(line)
	if _lines.size() > MAX_RING_LINES:
		_lines.remove_at(0)
	print(line)
	_append_to_file(line)


func _append_to_file(line: String) -> void:
	var file: FileAccess = null
	if FileAccess.file_exists(APP_LOG_PATH):
		file = FileAccess.open(APP_LOG_PATH, FileAccess.READ_WRITE)
		if file != null:
			file.seek_end()
	else:
		file = FileAccess.open(APP_LOG_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(line)
	file.flush()


func get_combined_report() -> String:
	var out: String = "=== SolRide Mallorca Diagnostic Log ===\n"
	out += build_system_summary() + "\n\n"
	out += "--- App Session Log (" + APP_LOG_PATH + ") ---\n"
	if _lines.is_empty():
		var saved: String = _read_file_tail(APP_LOG_PATH, MAX_GODOT_LOG_BYTES)
		if saved.is_empty():
			out += "(no session entries yet)\n"
		else:
			out += saved + "\n"
	else:
		for line in _lines:
			out += line + "\n"

	out += "\n--- Godot Engine Log (" + GODOT_LOG_PATH + ") ---\n"
	var engine_tail: String = _read_file_tail(GODOT_LOG_PATH, MAX_GODOT_LOG_BYTES)
	if engine_tail.is_empty():
		out += "(empty or unavailable)\n"
	else:
		out += engine_tail + "\n"
	return out


func export_report() -> Dictionary:
	var report: String = get_combined_report()
	var saved_paths: PackedStringArray = PackedStringArray()
	var last_err: String = ""

	var user_file: FileAccess = FileAccess.open(EXPORT_LOG_PATH, FileAccess.WRITE)
	if user_file != null:
		user_file.store_string(report)
		user_file.flush()
		saved_paths.append(ProjectSettings.globalize_path(EXPORT_LOG_PATH))
	else:
		last_err = "Could not write " + EXPORT_LOG_PATH

	var dl_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if not dl_dir.is_empty():
		var stamp: String = Time.get_datetime_string_from_system().replace(":", "-")
		var dl_path: String = dl_dir.path_join("solride_debug_" + stamp + ".log")
		var dl_file: FileAccess = FileAccess.open(dl_path, FileAccess.WRITE)
		if dl_file != null:
			dl_file.store_string(report)
			dl_file.flush()
			saved_paths.append(dl_path)

	if saved_paths.is_empty():
		return {"ok": false, "path": "", "error": last_err}
	return {"ok": true, "path": "\n".join(saved_paths), "error": ""}


func clear_logs() -> void:
	_lines.clear()
	var file: FileAccess = FileAccess.open(APP_LOG_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string("")
		file.flush()
	log_info("LOGS", "Session log cleared")


func _read_file_tail(path: String, max_bytes: int) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var length: int = file.get_length()
	if length > max_bytes:
		file.seek(length - max_bytes)
	var text: String = file.get_as_text()
	if length > max_bytes:
		return "...(truncated to last " + str(max_bytes) + " bytes)...\n" + text
	return text


func build_system_summary() -> String:
	var ver: Dictionary = Engine.get_version_info()
	var core_exists: bool = ClassDB.class_exists(&"SolRideCore")
	var method_list: PackedStringArray = PackedStringArray()
	var core_methods: Array[StringName] = [
		&"hello_solride",
		&"list_routes",
		&"load_road_spline",
		&"load_route_fallback_spline",
		&"sample_road_spline",
	]
	if core_exists:
		for m in core_methods:
			if ClassDB.class_has_method(&"SolRideCore", m):
				method_list.append(String(m))

	var vp_w: int = 0
	var vp_h: int = 0
	var vp: Viewport = get_viewport()
	if vp != null:
		var rect: Rect2 = vp.get_visible_rect()
		vp_w = int(rect.size.x)
		vp_h = int(rect.size.y)

	var active_scene: String = ""
	var tree: SceneTree = get_tree()
	if tree != null and tree.current_scene != null:
		active_scene = tree.current_scene.scene_file_path

	var render_cfg: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "?"))
	var driver_name: String = str(ProjectSettings.get_setting("rendering/rendering_device/driver", "?"))
	var gpu_name: String = RenderingServer.get_video_adapter_name()
	var api_ver: String = RenderingServer.get_video_adapter_api_version()

	return (
		"Godot " + str(ver.get("string", "?"))
		+ " | OS=" + OS.get_name() + " " + OS.get_version()
		+ " | Model=" + OS.get_model_name()
		+ " | Renderer=" + render_cfg + "/" + driver_name
		+ " | GPU=" + gpu_name + " (" + api_ver + ")"
		+ " | Viewport=" + str(vp_w) + "x" + str(vp_h)
		+ " | Scene=" + active_scene
		+ " | SolRideCore=" + str(core_exists)
		+ " [" + ",".join(method_list) + "]"
	)
