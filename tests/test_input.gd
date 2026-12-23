extends "res://tests/case.gd"

func router() -> Node:
	return tree.root.get_node("InputRouter")

func settings() -> Node:
	return tree.root.get_node("Settings")

func test_rebinding_swaps_and_survives_reload() -> void:
	router().reset_bindings()
	router().rebind("jump", "pad", ["button", JOY_BUTTON_A])  # sprint owns this
	check(router().binding("jump", "pad") == ["button", JOY_BUTTON_A], "jump not rebound")
	check(router().binding("sprint", "pad") == ["button", JOY_BUTTON_X], "old owner not swapped")
	settings().load_from_disk()
	router().apply_bindings()
	check(router().binding("jump", "pad") == ["button", JOY_BUTTON_A], "binding lost after reload")
	router().reset_bindings()
	check(router().binding("jump", "pad") == ["button", JOY_BUTTON_X], "reset failed")

func test_corrupt_settings_fall_back_to_defaults() -> void:
	var file := FileAccess.open(settings().path, FileAccess.WRITE)
	file.store_string("not json")
	file.close()
	settings().load_from_disk()
	check(settings().get_value("rumble") == true, "defaults not restored")

func test_controller_events_drive_actions() -> void:
	router().reset_bindings()
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = -1.0
	Input.parse_input_event(stick)
	var cross := InputEventJoypadButton.new()
	cross.button_index = JOY_BUTTON_A
	cross.pressed = true
	Input.parse_input_event(cross)
	Input.flush_buffered_events()
	check(Input.get_vector("move_left", "move_right", "move_forward", "move_back").y < -0.9, "stick ignored")
	check(Input.is_action_pressed("sprint"), "Cross does not sprint")
	var centred: InputEventJoypadMotion = stick.duplicate()
	centred.axis_value = 0.0
	Input.parse_input_event(centred)
	var released: InputEventJoypadButton = cross.duplicate()
	released.pressed = false
	Input.parse_input_event(released)
	Input.flush_buffered_events()

func test_prompts_match_device() -> void:
	var names = router().get_script()
	check(names.spec_name(["button", JOY_BUTTON_A], 1) == "Cross", "PlayStation prompt")
	check(names.spec_name(["button", JOY_BUTTON_A], 2) == "A", "Xbox prompt")
	check(names.spec_name(["key", KEY_SPACE], 0) == "Space", "keyboard prompt")
