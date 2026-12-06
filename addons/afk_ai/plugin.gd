@tool
extends EditorPlugin
## Adds the "AFK AI" dock. The panel is dock.gd; the talking to AFK AI is afk_client.gd.

var _dock: Control


func _enter_tree() -> void:
	_dock = preload("dock.gd").new()
	_dock.name = "AFK AI"
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)


func _exit_tree() -> void:
	if _dock:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null
