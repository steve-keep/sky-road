extends Node
class_name RouteCatalogService

# Bridges SolRideCore.list_routes() from Rust without duplicating route metadata in GDScript.
# Feeds generated route_meta.json files from res:// or user:// into SolRideCore so Rust remains
# the single source of truth for parsing, validation, and segment clamping.

var _core: Object = null
var _meta_synced: bool = false


func _init(core_instance: Object = null) -> void:
	_core = core_instance


func ensure_core() -> Object:
	if _core == null and ClassDB.class_exists("SolRideCore"):
		_core = ClassDB.instantiate("SolRideCore")
	return _core


func list_routes() -> Array:
	var core := ensure_core()
	if core == null or not core.has_method("list_routes"):
		return []
	var routes: Array = core.call("list_routes")
	if not _meta_synced and core.has_method("register_route_meta"):
		_sync_route_meta_overrides(core, routes)
		_meta_synced = true
		routes = core.call("list_routes")
	return routes


func _sync_route_meta_overrides(core: Object, routes: Array) -> void:
	for entry in routes:
		if not (entry is Dictionary):
			continue
		var route_id: String = str((entry as Dictionary).get("id", ""))
		if route_id.is_empty():
			continue
		var loaded: bool = false
		var candidates: Array[String] = [
			"res://routes/%s/route_meta.json" % route_id,
			"user://routes/%s/route_meta.json" % route_id,
		]
		for meta_path in candidates:
			if not FileAccess.file_exists(meta_path):
				continue
			var f := FileAccess.open(meta_path, FileAccess.READ)
			if f == null:
				continue
			var json_text: String = f.get_as_text()
			if bool(core.call("register_route_meta", route_id, json_text)):
				_safe_log("INFO", "CATALOG", "Loaded route_meta: " + meta_path + " (source=real)")
				loaded = true
				break
			_safe_log("WARN", "CATALOG", "Rejected invalid route_meta: " + meta_path)
		if not loaded:
			_safe_log("INFO", "CATALOG", "Using fallback stub metadata for route=" + route_id)


func _safe_log(level: String, tag: String, msg: String) -> void:
	if not is_inside_tree():
		return
	var logger := get_node_or_null("/root/AppLogger")
	if logger != null and logger.has_method("log_msg"):
		logger.call("log_msg", level, tag, msg)


func hello_greeting() -> String:
	var core := ensure_core()
	if core != null and core.has_method("hello_solride"):
		return str(core.call("hello_solride"))
	return ""
