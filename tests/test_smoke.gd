extends "res://tests/test_case.gd"
## Smoke tests that confirm the harness runs and the project skeleton is present.


func test_harness_runs() -> void:
	assert_true(true, "the runner called a test method")


func test_main_scene_exists() -> void:
	assert_true(ResourceLoader.exists("res://scenes/main.tscn"), "main scene is missing")
