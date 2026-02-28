class_name InputDefaults
extends Node


static func ensure_default_actions() -> void:
	_ensure_action("move_up", [KEY_W, KEY_UP])
	_ensure_action("move_down", [KEY_S, KEY_DOWN])
	_ensure_action("move_left", [KEY_A, KEY_LEFT])
	_ensure_action("move_right", [KEY_D, KEY_RIGHT])
	_ensure_action("interact", [KEY_E, KEY_ENTER, KEY_SPACE])
	_ensure_action("pause", [KEY_ESCAPE])
	var alt_enter := InputEventKey.new()
	alt_enter.physical_keycode = KEY_ENTER as Key
	alt_enter.alt_pressed = true
	_ensure_action("toggle_fullscreen", [KEY_F11, alt_enter])


static func _ensure_action(action_name: StringName, keycodes_or_events: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)

	var existing := InputMap.action_get_events(action_name)
	var existing_keys := {}
	for event in existing:
		if event is InputEventKey and event.physical_keycode != 0:
			existing_keys[_key_sig(event)] = true

	for item in keycodes_or_events:
		var event: InputEventKey = null
		if item is int:
			event = InputEventKey.new()
			event.physical_keycode = item as Key
		elif item is InputEventKey:
			event = item
		if event == null or event.physical_keycode == 0:
			continue

		var sig := _key_sig(event)
		if existing_keys.has(sig):
			continue
		InputMap.action_add_event(action_name, event)


static func _key_sig(event: InputEventKey) -> String:
	return "%s|%s|%s|%s|%s" % [
		int(event.physical_keycode),
		event.alt_pressed,
		event.ctrl_pressed,
		event.shift_pressed,
		event.meta_pressed,
	]
