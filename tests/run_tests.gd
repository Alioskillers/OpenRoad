extends SceneTree
## Headless test runner: godot --headless --path . -s tests/run_tests.gd
## Runs every test_* method of every tests/test_*.gd script.

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var failures := 0
	var total := 0
	var settings := root.get_node("Settings")
	settings.path = "user://settings_test.json"  # never touch the player's settings
	settings.load_from_disk()
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var script: GDScript = load("res://tests/" + file)
		for method in script.get_script_method_list():
			if not method.name.begins_with("test_"):
				continue
			var case = script.new()
			case.tree = self
			total += 1
			await case.call(method.name)
			for problem: String in case.problems:
				failures += 1
				printerr("FAIL %s %s: %s" % [file, method.name, problem])
			case.cleanup()
	DirAccess.remove_absolute("user://settings_test.json")
	print("%d tests, %d failures" % [total, failures])
	quit(1 if failures > 0 else 0)
