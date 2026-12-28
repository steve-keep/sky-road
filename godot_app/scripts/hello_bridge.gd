extends Node

# UI label that displays the Rust greeting.
# Instantiated via the Rust GDExtension class from solride_core.

var _label: Label

func _ready() -> void:
	var label := Label.new()
	label.text = "Loading..."
	label.size = Vector2(400, 80)
	label.position = Vector2(760, 500)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)
	_label = label
	# Instantiate the Rust GDExtension class and invoke hello_solride()
	var rust := SolRideCore.new()
	_label.text = rust.hello_solride()
	rust.free()
