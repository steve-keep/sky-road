extends Node
class_name RouteCatalogService

# Bridges SolRideCore.list_routes() from Rust without duplicating route metadata in GDScript.

var _core: Object = null


func _init(core_instance: Object = null) -> void:
	_core = core_instance


func ensure_core() -> Object:
	if _core == null and ClassDB.class_exists("SolRideCore"):
		_core = ClassDB.instantiate("SolRideCore")
	return _core


func list_routes() -> Array:
	var core := ensure_core()
	if core != null and core.has_method("list_routes"):
		return core.call("list_routes")
	return []


func hello_greeting() -> String:
	var core := ensure_core()
	if core != null and core.has_method("hello_solride"):
		return str(core.call("hello_solride"))
	return ""
