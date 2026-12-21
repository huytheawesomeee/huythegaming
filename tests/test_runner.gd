extends SceneTree
## Headless test runner. No external test framework is needed.
##
## Run from the project folder:
##   godot --headless --path . -s res://tests/test_runner.gd
##
## Exits with code 0 when every test passes, 1 otherwise.

const TESTS_DIR := "res://tests"
const SKIPPED_FILES := ["test_runner.gd", "test_case.gd"]


func _initialize() -> void:
	# Wait one frame so the root is ready: scenes a test adds then get _ready() at once.
	await process_frame
	var dir := DirAccess.open(TESTS_DIR)
	if dir == null:
		printerr("Cannot open %s" % TESTS_DIR)
		quit(1)
		return

	var total := 0
	var failed := 0
	var files := dir.get_files()
	files.sort()

	for file_name in files:
		if not file_name.begins_with("test_") or not file_name.ends_with(".gd"):
			continue
		if file_name in SKIPPED_FILES:
			continue

		var script := load(TESTS_DIR.path_join(file_name)) as GDScript
		if script == null or not script.can_instantiate():
			failed += 1
			print("FAIL  %s (script failed to compile; see errors above)" % file_name)
			continue
		var case = script.new()

		for method in case.get_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue

			total += 1
			case.current_test = method_name
			case.failures.clear()
			case.call(method_name)

			if case.failures.is_empty():
				print("PASS  %s::%s" % [file_name, method_name])
			else:
				failed += 1
				print("FAIL  %s::%s" % [file_name, method_name])
				for message in case.failures:
					print("      %s" % message)

	print("")
	print("%d test(s), %d failed" % [total, failed])
	quit(0 if failed == 0 else 1)
