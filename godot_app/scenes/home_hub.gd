extends Control

# Home Hub boot screen (zero login).
# Attaches HelloBridge to prove the Godot–Rust gdext bridge end-to-end.

func _ready() -> void:
	var bridge := preload("res://scripts/hello_bridge.gd").new()
	add_child(bridge)
