extends Node
## Player settings, stored as versioned JSON in the user folder.

signal changed

const VERSION := 1
const DEFAULTS := {
	"mouse_sensitivity": 0.0025,
	"stick_sensitivity": 2.8,
	"invert_y": false,
	"rumble": true,
	"fullscreen": true,
	"sharp": true,
	"bindings": {},
}

var path := "user://settings.json"
var values: Dictionary = DEFAULTS.duplicate(true)


func _ready() -> void:
	load_from_disk()


func get_value(key: String) -> Variant:
	return values[key]


func set_value(key: String, value: Variant) -> void:
	values[key] = value
	save_to_disk()
	changed.emit()


func load_from_disk() -> void:
	values = DEFAULTS.duplicate(true)
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	var status := json.parse(FileAccess.get_file_as_string(path))
	var parsed: Variant = json.data if status == OK else null
	if not parsed is Dictionary or int(parsed.get("version", 0)) != VERSION:
		push_warning("Ignoring unreadable settings file: %s" % path)
		return
	for key: String in DEFAULTS:
		if parsed.has(key) and typeof(parsed[key]) == typeof(DEFAULTS[key]):
			values[key] = parsed[key]


func save_to_disk() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write settings: %s" % error_string(FileAccess.get_open_error()))
		return
	var data := values.duplicate(true)
	data["version"] = VERSION
	file.store_string(JSON.stringify(data, "\t"))
