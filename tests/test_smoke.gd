extends "res://tests/test_case.gd"
## Smoke tests that confirm the harness runs and the project skeleton is present.


func test_harness_runs() -> void:
	assert_true(true, "the runner called a test method")


func test_main_scene_exists() -> void:
	assert_true(ResourceLoader.exists("res://scenes/main.tscn"), "main scene is missing")


func test_game_screen_builds() -> void:
	var path := "user://test_smoke_main.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = path
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	assert_true(main.state != null, "game state created")
	assert_true(main._secret_grid != null and main._secret_grid.get_child_count() > 0, "Secrets row built")
	main._process(1.0)
	main._refresh()
	main.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_unreadable_save_is_kept_aside() -> void:
	var path := "user://test_smoke_broken.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"version\": 999}")
	file.close()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = path
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	assert_true(FileAccess.file_exists(path + ".broken"), "unreadable save renamed, not overwritten")
	assert_true(not FileAccess.file_exists(path), "slot is free for the new game")
	main.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".broken"))


func test_story_chapters_show_one_at_a_time() -> void:
	var path := "user://test_smoke_story.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = path
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main._story_queue.clear()
	if is_instance_valid(main._story_open):
		main._story_open.free()
	var before: int = main.get_child_count()
	main._show_story(main._content["story"][1])
	main._show_story(main._content["story"][2])
	assert_eq(main.get_child_count(), before + 1, "only one chapter overlay open")
	assert_eq(main._story_queue.size(), 1, "the other chapter waits")
	main._story_queue.clear()
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_dance_party_doubles_production_until_it_ends() -> void:
	var path := "user://test_smoke_party.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = path
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main._start_party()
	assert_eq(main.state.global_multiplier(), 2.0, "x2 during the party")
	assert_true(main._music.stream_paused, "background music waits")
	main._update_party(float(main._party["lines"][1][0]) + 0.1)
	assert_eq(main._cosmos._lyric.text, main._party["lines"][1][1], "second line shows")
	main._update_party(999.0)
	assert_eq(main.state.global_multiplier(), 1.0, "back to normal after")
	assert_true(not main._music.stream_paused, "background music is back")
	main._story_queue.clear()
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_every_event_starts_and_its_visitors_can_be_clicked() -> void:
	var path := "user://test_smoke_events.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = path
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	for event_name in main.EVENTS:
		main._start_event(event_name)
		assert_eq(int(main.state.stats["seen_" + event_name]), 1, "%s is remembered" % event_name)
		for child in main._cosmos.get_children():
			if child is TextureButton and not child.is_queued_for_deletion():
				child.pressed.emit()
	assert_true(main.state.is_achievement_unlocked("whale_song"), "petting the whale is a secret")
	main._bless_timer = 5.0
	main._on_planet_clicked()
	assert_true(main.state.is_achievement_unlocked("bless_you") and main.state.is_achievement_unlocked("dance_partner"), "planet secrets")
	main._story_queue.clear()
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_a_completed_path_brings_its_event_next() -> void:
	var path := "user://test_smoke_path.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = path
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main._event_timer = 0.0
	main._update_events(0.1)
	assert_true(not main.state.stats.has("seen_whale"), "a random event, not the whale")
	main.state.owned["comet_harvester"] = 10
	main._refresh()
	main._update_events(main.PATH_EVENT_DELAY)
	assert_true(main.state.stats.has("seen_whale"), "the whale comes soon after")
	main._story_queue.clear()
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
