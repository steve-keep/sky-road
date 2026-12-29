extends Node
class_name TrainerLinkService

# Wraps SolRideCore trainer FSM transitions so HomeHub, TrainerStatusPill, and TrainerPairingModal
# consume one single source of truth.

signal state_changed(state: Dictionary)

var _core: Object = null
var _current_state: Dictionary = {
	"kind": "disconnected",
	"label": "Connect Trainer",
	"device_id": "",
	"device_name": "",
	"signal_bars": 0,
	"is_demo": false,
	"can_start_ride": true,
	"scan_timeout_s": 10,
	"reconnect_attempt": 0,
	"error": "",
	"devices": [],
}


func _init(core_instance: Object = null) -> void:
	_core = core_instance


func ensure_core() -> Object:
	if _core == null and ClassDB.class_exists("SolRideCore"):
		_core = ClassDB.instantiate("SolRideCore")
	return _core


func get_state() -> Dictionary:
	var core := ensure_core()
	if core != null and core.has_method("get_trainer_state"):
		_current_state = core.call("get_trainer_state")
	return _current_state


func start_scan() -> Dictionary:
	var core := ensure_core()
	if core != null and core.has_method("start_scan"):
		_current_state = core.call("start_scan")
	else:
		_current_state = _with_state("scanning", "Searching...", "")
	state_changed.emit(_current_state)
	return _current_state


func simulate_discover_devices() -> Array:
	var core := ensure_core()
	var devices: Array = []
	if core != null and core.has_method("simulate_discover_devices"):
		devices = core.call("simulate_discover_devices")
		_current_state = core.call("get_trainer_state")
	state_changed.emit(_current_state)
	return devices


func simulate_permission_denied() -> Dictionary:
	var core := ensure_core()
	if core != null and core.has_method("simulate_permission_denied"):
		_current_state = core.call("simulate_permission_denied")
	else:
		_current_state = _with_state(
			"permission_denied",
			"Bluetooth Off",
			"Allow Bluetooth permissions in System Settings to scan for trainers."
		)
	state_changed.emit(_current_state)
	return _current_state


func simulate_scan_timeout() -> Dictionary:
	var core := ensure_core()
	if core != null and core.has_method("simulate_scan_timeout"):
		_current_state = core.call("simulate_scan_timeout")
	else:
		_current_state = _with_state(
			"disconnected",
			"Connect Trainer",
			"No trainers found. Wake your trainer by pedaling and close competing apps."
		)
	state_changed.emit(_current_state)
	return _current_state


func select_trainer(device_id: String) -> Dictionary:
	var core := ensure_core()
	if core != null and core.has_method("select_trainer"):
		_current_state = core.call("select_trainer", device_id)
	state_changed.emit(_current_state)
	return _current_state


func enable_demo_mode() -> Dictionary:
	var core := ensure_core()
	if core != null and core.has_method("enable_demo_mode"):
		_current_state = core.call("enable_demo_mode")
	else:
		_current_state = _with_state("demo", "DEMO Mode", "")
		_current_state["is_demo"] = true
	state_changed.emit(_current_state)
	return _current_state


func disconnect_trainer() -> Dictionary:
	var core := ensure_core()
	if core != null and core.has_method("disconnect_trainer"):
		_current_state = core.call("disconnect_trainer")
	else:
		_current_state = _with_state("disconnected", "Connect Trainer", "")
	state_changed.emit(_current_state)
	return _current_state


func _with_state(kind: String, label: String, err: String) -> Dictionary:
	var copy := _current_state.duplicate(true)
	copy["kind"] = kind
	copy["label"] = label
	copy["error"] = err
	copy["is_demo"] = (kind == "demo")
	copy["signal_bars"] = 0
	return copy
