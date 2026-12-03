extends "res://tests/test_case.gd"
## Loads every game script, so a parse error in a scene script fails the
## suite. Unit tests alone do not load scenes/main.gd, so without this a
## broken UI script would pass.

const FOLDERS := ["res://core", "res://scenes"]


func test_every_game_script_compiles() -> void:
	for folder in FOLDERS:
		var dir := DirAccess.open(folder)
		assert_true(dir != null, "can open %s" % folder)
		if dir == null:
			continue
		for file_name in dir.get_files():
			if not file_name.ends_with(".gd"):
				continue
			var path: String = folder.path_join(file_name)
			# A script with syntax errors still loads, but cannot be instantiated.
			var script := load(path) as GDScript
			assert_true(script != null and script.can_instantiate(), "%s compiles" % path)
