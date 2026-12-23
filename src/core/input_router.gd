extends Node
## Owns every input action: default bindings, remapping, device detection,
## button prompt names and rumble.

signal device_changed(device: Device)
signal bindings_changed

enum Device { KEYBOARD, PLAYSTATION, XBOX }

const DEADZONE := 0.18

## action: [label, keyboard/mouse event, gamepad event]
## Event form: ["key", keycode], ["mouse", button], ["button", button], ["axis", axis, sign]
var actions := {
	"move_forward": ["Move forward", ["key", KEY_W], ["axis", JOY_AXIS_LEFT_Y, -1]],
	"move_back": ["Move back", ["key", KEY_S], ["axis", JOY_AXIS_LEFT_Y, 1]],
	"move_left": ["Move left", ["key", KEY_A], ["axis", JOY_AXIS_LEFT_X, -1]],
	"move_right": ["Move right", ["key", KEY_D], ["axis", JOY_AXIS_LEFT_X, 1]],
	"sprint": ["Sprint", ["key", KEY_SHIFT], ["button", JOY_BUTTON_A]],
	"walk": ["Walk slowly", ["key", KEY_ALT], []],
	"jump": ["Jump", ["key", KEY_SPACE], ["button", JOY_BUTTON_X]],
	"crouch": ["Crouch", ["key", KEY_C], ["button", JOY_BUTTON_LEFT_STICK]],
	"interact": ["Get in or out", ["key", KEY_F], ["button", JOY_BUTTON_Y]],
	"accelerate": ["Accelerate", ["key", KEY_W], ["axis", JOY_AXIS_TRIGGER_RIGHT, 1]],
	"brake": ["Brake and reverse", ["key", KEY_S], ["axis", JOY_AXIS_TRIGGER_LEFT, 1]],
	"handbrake": ["Handbrake", ["key", KEY_SPACE], ["button", JOY_BUTTON_RIGHT_SHOULDER]],
	"camera_reset": ["Centre camera", ["mouse", MOUSE_BUTTON_MIDDLE], ["button", JOY_BUTTON_RIGHT_STICK]],
	"pause": ["Pause", ["key", KEY_ESCAPE], ["button", JOY_BUTTON_START]],
	"look_left": ["Look left", [], ["axis", JOY_AXIS_RIGHT_X, -1]],
	"look_right": ["Look right", [], ["axis", JOY_AXIS_RIGHT_X, 1]],
	"look_up": ["Look up", [], ["axis", JOY_AXIS_RIGHT_Y, -1]],
	"look_down": ["Look down", [], ["axis", JOY_AXIS_RIGHT_Y, 1]],
	"debug_stats": ["Performance overlay", ["key", KEY_F3], ["button", JOY_BUTTON_BACK]],
}

## These two groups are never active together, so they may share inputs.
const DRIVING := ["accelerate", "brake", "handbrake"]
const ON_FOOT := ["move_forward", "move_back", "sprint", "walk", "jump", "crouch"]

var device := Device.KEYBOARD


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	apply_bindings()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	for id in Input.get_connected_joypads():
		_set_device(_device_for_joypad(id))


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		_set_device(Device.KEYBOARD)
	elif event is InputEventMouseMotion and event.relative.length() > 3.0:
		_set_device(Device.KEYBOARD)
	elif event is InputEventJoypadButton:
		_set_device(_device_for_joypad(event.device))
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		_set_device(_device_for_joypad(event.device))


func apply_bindings() -> void:
	var overrides: Dictionary = Settings.get_value("bindings")
	for action: String in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action, DEADZONE)
		InputMap.action_erase_events(action)
		for slot in ["kb", "pad"]:
			var spec := binding(action, slot, overrides)
			if not spec.is_empty():
				InputMap.action_add_event(action, event_from_spec(spec))
	bindings_changed.emit()


## slot is "kb" or "pad".
func binding(action: String, slot: String, overrides: Variant = null) -> Array:
	var saved: Dictionary = overrides if overrides != null else Settings.get_value("bindings")
	var key := "%s/%s" % [action, slot]
	if saved.has(key):
		var spec: Array = saved[key].duplicate()
		for i in range(1, spec.size()):
			spec[i] = int(spec[i])  # JSON turns integers into floats
		return spec
	return actions[action][1 if slot == "kb" else 2]


func rebind(action: String, slot: String, spec: Array) -> void:
	var overrides: Dictionary = Settings.get_value("bindings").duplicate(true)
	# Swap with whatever already uses this input, so two actions never share it.
	var previous := binding(action, slot, overrides)
	for other: String in actions:
		if other != action and _clash(action, other) and binding(other, slot, overrides) == spec:
			overrides["%s/%s" % [other, slot]] = previous
	overrides["%s/%s" % [action, slot]] = spec
	Settings.set_value("bindings", overrides)
	apply_bindings()


static func _clash(a: String, b: String) -> bool:
	return not ((DRIVING.has(a) and ON_FOOT.has(b)) or (ON_FOOT.has(a) and DRIVING.has(b)))


func reset_bindings() -> void:
	Settings.set_value("bindings", {})
	apply_bindings()


static func event_from_spec(spec: Array) -> InputEvent:
	match spec[0]:
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = spec[1]
			return key
		"mouse":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = spec[1]
			return mouse
		"button":
			var button := InputEventJoypadButton.new()
			button.button_index = spec[1]
			button.device = -1
			return button
		"axis":
			var motion := InputEventJoypadMotion.new()
			motion.axis = spec[1]
			motion.axis_value = spec[2]
			motion.device = -1
			return motion
	push_error("Unknown binding: %s" % [spec])
	return null


## Returns [] when the event cannot be bound.
static func spec_from_event(event: InputEvent) -> Array:
	if event is InputEventKey and event.pressed and not event.echo:
		return ["key", event.physical_keycode]
	if event is InputEventMouseButton and event.pressed:
		return ["mouse", event.button_index]
	if event is InputEventJoypadButton and event.pressed:
		return ["button", event.button_index]
	if event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		return ["axis", event.axis, int(signf(event.axis_value))]
	return []


func prompt(action: String) -> String:
	var spec := binding(action, "kb" if device == Device.KEYBOARD else "pad")
	return spec_name(spec, device)


static func spec_name(spec: Array, for_device: Device) -> String:
	if spec.is_empty():
		return "—"
	var playstation := for_device != Device.XBOX
	match spec[0]:
		"key":
			return OS.get_keycode_string(spec[1])
		"mouse":
			return {1: "Left mouse", 2: "Right mouse", 3: "Middle mouse"}.get(spec[1], "Mouse %d" % spec[1])
		"button":
			var names := {
				JOY_BUTTON_A: ["Cross", "A"], JOY_BUTTON_B: ["Circle", "B"],
				JOY_BUTTON_X: ["Square", "X"], JOY_BUTTON_Y: ["Triangle", "Y"],
				JOY_BUTTON_BACK: ["Create", "View"], JOY_BUTTON_START: ["Options", "Menu"],
				JOY_BUTTON_LEFT_STICK: ["L3", "LS"], JOY_BUTTON_RIGHT_STICK: ["R3", "RS"],
				JOY_BUTTON_LEFT_SHOULDER: ["L1", "LB"], JOY_BUTTON_RIGHT_SHOULDER: ["R1", "RB"],
				JOY_BUTTON_DPAD_UP: ["D-pad up", "D-pad up"],
				JOY_BUTTON_DPAD_DOWN: ["D-pad down", "D-pad down"],
				JOY_BUTTON_DPAD_LEFT: ["D-pad left", "D-pad left"],
				JOY_BUTTON_DPAD_RIGHT: ["D-pad right", "D-pad right"],
				JOY_BUTTON_TOUCHPAD: ["Touchpad", "Touchpad"],
			}
			return names[spec[1]][0 if playstation else 1] if names.has(spec[1]) else "Button %d" % spec[1]
		"axis":
			match spec[1]:
				JOY_AXIS_TRIGGER_LEFT:
					return "L2" if playstation else "LT"
				JOY_AXIS_TRIGGER_RIGHT:
					return "R2" if playstation else "RT"
				JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y:
					return "Left stick"
				_:
					return "Right stick"
	return "?"


func rumble(weak: float, strong: float, seconds: float) -> void:
	if not Settings.get_value("rumble") or device == Device.KEYBOARD:
		return
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, weak, strong, seconds)


func joypad_summary() -> String:
	var names := PackedStringArray()
	for id in Input.get_connected_joypads():
		names.append(Input.get_joy_name(id))
	return ", ".join(names) if names else "no controller"


func _device_for_joypad(id: int) -> Device:
	var joy := Input.get_joy_name(id).to_lower()
	for hint in ["dualsense", "dualshock", "ps5", "ps4", "playstation", "sony"]:
		if joy.contains(hint):
			return Device.PLAYSTATION
	return Device.XBOX


func _set_device(value: Device) -> void:
	if value != device:
		device = value
		device_changed.emit(device)


func _on_joy_connection_changed(id: int, connected: bool) -> void:
	if connected:
		_set_device(_device_for_joypad(id))
	elif Input.get_connected_joypads().is_empty():
		_set_device(Device.KEYBOARD)
