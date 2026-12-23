class_name PauseMenu
extends CanvasLayer
## Pause screen with settings, rumble test and control remapping.

signal travel(id: String)

var city: City
var _places := VBoxContainer.new()
var _root := Control.new()
var _main := VBoxContainer.new()
var _controls := VBoxContainer.new()
var _rows := GridContainer.new()
var _resume: Button
var _controls_back: Button
var _waiting: Array = []  # [action, slot, button] while capturing a binding


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.06, 0.82)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(centre)
	for box: VBoxContainer in [_main, _controls, _places]:
		box.add_theme_constant_override("separation", 10)
		box.custom_minimum_size.x = 460
		centre.add_child(box)
	_build_main()
	_main.add_child(_credits())
	_build_controls()
	_build_places()
	InputRouter.bindings_changed.connect(_fill_rows)


## The car models' licence (CC BY 4.0) asks for their authors to be named.
func _credits() -> Label:
	var authors := {}
	for car: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/cars.json")).values():
		authors[car.author] = true
	var label := Label.new()
	label.text = "Car models from Sketchfab, CC BY 4.0, adapted:\n" + ", ".join(authors.keys())
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.modulate = Color(1, 1, 1, 0.6)
	return label


func toggle() -> void:
	_set_open(not _root.visible)


func _set_open(open: bool) -> void:
	_waiting = []
	_root.visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		_show_main()


func _input(event: InputEvent) -> void:
	if not _waiting.is_empty():
		_capture(event)
		return
	if event.is_action_pressed("pause"):
		toggle()
		get_viewport().set_input_as_handled()
	elif _root.visible and event.is_action_pressed("ui_cancel"):
		if _controls.visible or _places.visible:
			_show_main()
		else:
			toggle()
		get_viewport().set_input_as_handled()


func _capture(event: InputEvent) -> void:
	var action: String = _waiting[0]
	var slot: String = _waiting[1]
	var spec := InputRouter.spec_from_event(event)
	if spec.is_empty():
		return
	get_viewport().set_input_as_handled()
	var cancel: bool = spec == ["key", KEY_ESCAPE] or spec == ["button", JOY_BUTTON_START]
	var is_pad: bool = spec[0] == "button" or spec[0] == "axis"
	if not cancel and is_pad != (slot == "pad"):
		return
	_waiting = []
	if cancel:
		_fill_rows()
	else:
		InputRouter.rebind(action, slot, spec)


func _build_main() -> void:
	_title(_main, "Paused")
	_resume = _button(_main, "Resume", toggle)
	_button(_main, "Travel to…", _show_places)
	_button(_main, "Controls", _show_controls)
	_button(_main, "Test vibration", func() -> void:
		for id in Input.get_connected_joypads():
			Input.start_joy_vibration(id, 0.6, 1.0, 0.8))
	_toggle(_main, "Vibration", "rumble")
	_toggle(_main, "Invert camera up/down", "invert_y")
	_toggle(_main, "Fullscreen", "fullscreen")
	_toggle(_main, "Sharper picture (fewer FPS)", "sharp")
	_slider(_main, "Mouse sensitivity", "mouse_sensitivity", 0.0008, 0.006)
	_slider(_main, "Stick sensitivity", "stick_sensitivity", 1.0, 5.0)
	_button(_main, "Quit game", func() -> void: get_tree().quit())


func _build_controls() -> void:
	_title(_controls, "Controls")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 620)
	scroll.follow_focus = true
	_rows.columns = 3
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_controls.add_child(scroll)
	_button(_controls, "Restore defaults", InputRouter.reset_bindings)
	_controls_back = _button(_controls, "Back", _show_main)


func _build_places() -> void:
	_title(_places, "Travel to")
	if city:
		for id: String in city.interiors:
			_button(_places, (city.interiors[id] as Interior).title, func() -> void:
				toggle()
				travel.emit(id))
	_button(_places, "Back", _show_main)
	_places.visible = false


func _show_places() -> void:
	_main.visible = false
	_places.visible = true
	(_places.get_child(1) as Control).grab_focus()


func _fill_rows() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var index := focused.get_index() if focused and focused.get_parent() == _rows else -1
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for heading in ["Action", "Keyboard / mouse", "Controller"]:
		var label := Label.new()
		label.text = heading
		label.modulate = Color(1, 1, 1, 0.6)
		_rows.add_child(label)
	for action: String in InputRouter.actions:
		if action.begins_with("look_") or action == "pause":
			continue
		var name_label := Label.new()
		name_label.text = InputRouter.actions[action][0]
		name_label.custom_minimum_size.x = 260
		_rows.add_child(name_label)
		for slot: String in ["kb", "pad"]:
			var button := Button.new()
			button.custom_minimum_size.x = 210
			button.text = InputRouter.spec_name(InputRouter.binding(action, slot),
				InputRouter.Device.KEYBOARD if slot == "kb" else InputRouter.Device.PLAYSTATION)
			button.pressed.connect(func() -> void:
				button.text = "Press… (Esc / Options cancels)"
				_waiting = [action, slot, button])
			_rows.add_child(button)
	if index >= 0 and _controls.is_visible_in_tree():
		(_rows.get_child(index) as Control).grab_focus()


func _show_main() -> void:
	_controls.visible = false
	_places.visible = false
	_main.visible = true
	_resume.grab_focus()


func _show_controls() -> void:
	_main.visible = false
	_controls.visible = true
	_fill_rows()
	_controls_back.grab_focus()


func _title(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 40
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toggle(parent: Control, text: String, key: String) -> void:
	var check := CheckButton.new()
	check.text = text
	check.button_pressed = Settings.get_value(key)
	check.toggled.connect(func(on: bool) -> void: Settings.set_value(key, on))
	parent.add_child(check)


func _slider(parent: Control, text: String, key: String, low: float, high: float) -> void:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = (high - low) / 40.0
	slider.value = Settings.get_value(key)
	slider.value_changed.connect(func(v: float) -> void: Settings.set_value(key, v))
	parent.add_child(slider)
