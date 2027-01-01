extends RefCounted
class_name MallorcaPluginResolver

# Resolves optional visual assets/materials via the plugin architecture (ADR-008):
# 1. Active plugin slot: res://plugins/<active_plugin>/<slot>/<asset_name>
# 2. Base fallback slot: res://plugins/mallorca_base/<slot>/<asset_name>
# 3. Returns null when absent so procedural Mobile-safe fallbacks take over without crashing.

const BASE_PLUGIN_ID: String = "mallorca_base"

var _active_plugin_id: String = BASE_PLUGIN_ID
var _cache: Dictionary = {}


func _init(active_plugin_id: String = BASE_PLUGIN_ID) -> void:
	var cleaned: String = active_plugin_id.strip_edges()
	_active_plugin_id = cleaned if not cleaned.is_empty() else BASE_PLUGIN_ID


func get_active_plugin_id() -> String:
	return _active_plugin_id


func resolve_path(slot: String, asset_name: String) -> String:
	var cache_key: String = "%s/%s/%s" % [_active_plugin_id, slot, asset_name]
	if _cache.has(cache_key):
		return str(_cache[cache_key])

	var candidates: Array[String] = []
	if _active_plugin_id != BASE_PLUGIN_ID:
		candidates.append("res://plugins/%s/%s/%s" % [_active_plugin_id, slot, asset_name])
	candidates.append("res://plugins/%s/%s/%s" % [BASE_PLUGIN_ID, slot, asset_name])

	var found: String = ""
	for candidate in candidates:
		if ResourceLoader.exists(candidate):
			found = candidate
			break
	_cache[cache_key] = found
	return found


func resolve_shader(slot: String, asset_name: String, fallback_path: String = "") -> Shader:
	var resolved: String = resolve_path(slot, asset_name)
	if not resolved.is_empty():
		var res: Resource = ResourceLoader.load(resolved)
		if res is Shader:
			return res as Shader
	if not fallback_path.is_empty() and ResourceLoader.exists(fallback_path):
		var fb: Resource = ResourceLoader.load(fallback_path)
		if fb is Shader:
			return fb as Shader
	return null


func resolve_texture(slot: String, asset_name: String, fallback_path: String = "") -> Texture2D:
	var resolved: String = resolve_path(slot, asset_name)
	if not resolved.is_empty():
		var res: Resource = ResourceLoader.load(resolved)
		if res is Texture2D:
			return res as Texture2D
	if not fallback_path.is_empty() and ResourceLoader.exists(fallback_path):
		var fb: Resource = ResourceLoader.load(fallback_path)
		if fb is Texture2D:
			return fb as Texture2D
	return null


func resolve_material(slot: String, asset_name: String) -> Material:
	var resolved: String = resolve_path(slot, asset_name)
	if not resolved.is_empty():
		var res: Resource = ResourceLoader.load(resolved)
		if res is Material:
			return res as Material
	return null


func resolve_mesh(slot: String, asset_name: String) -> Mesh:
	var resolved: String = resolve_path(slot, asset_name)
	if not resolved.is_empty():
		var res: Resource = ResourceLoader.load(resolved)
		if res is Mesh:
			return res as Mesh
	return null


func resolve_scene(slot: String, asset_name: String) -> PackedScene:
	var resolved: String = resolve_path(slot, asset_name)
	if not resolved.is_empty():
		var res: Resource = ResourceLoader.load(resolved)
		if res is PackedScene:
			return res as PackedScene
	return null
