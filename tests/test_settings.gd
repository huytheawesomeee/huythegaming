extends "res://tests/test_case.gd"
## Player settings and Desk Mode.

const BigNumber = preload("res://core/big_number.gd")
const Settings = preload("res://core/settings.gd")
const DeskMode = preload("res://scenes/desk_mode.gd")


func test_settings_are_saved_and_applied() -> void:
	var real_path: String = Settings.path
	Settings.path = "user://test_settings.cfg"
	Settings.set_value("music", 0.0)
	Settings.set_value("sfx", 0.5)
	Settings.save_settings()
	Settings.values = {}
	Settings.load_settings()
	assert_eq(Settings.values["music"], 0.0, "music volume kept")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "0 mutes music")
	assert_near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Sfx")), linear_to_db(0.5), 0.01, "effects volume applied")

	var file := FileAccess.open(Settings.path, FileAccess.WRITE)
	file.store_string("[settings]\nmusic=\"loud\"\n")
	file.close()
	Settings.load_settings()
	assert_eq(Settings.values, Settings.DEFAULTS, "bad values fall back to the defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = real_path


func test_strip_fits_the_screen() -> void:
	for usable in [Rect2i(0, 0, 1366, 728), Rect2i(-2560, 25, 2560, 1400), Rect2i(0, 0, 800, 600)]:
		var strip: Rect2i = DeskMode.strip_rect(usable)
		assert_true(usable.encloses(strip), "%s inside %s" % [strip, usable])
		assert_eq(strip.end.y, usable.end.y, "sits on the bottom edge")


func test_desk_mode_round_trip() -> void:
	var path := "user://test_desk.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = path
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(main)
	main._story_queue.clear()
	var scale_size := root.content_scale_size
	main._enter_desk_mode()
	assert_true(main._desk.visible and not main._tabs.is_visible_in_tree() and main._cosmos.is_visible_in_tree(), "only the strip shows")
	main._show_story(main._content["story"][1])
	assert_eq(main._story_queue.size(), 1, "chapters wait while in the strip")
	main._refresh()
	assert_true(not main._guide_banner.visible, "refreshing does not bring the guide back")
	main._leave_desk_mode()
	assert_true(not main._desk.visible and main._tabs.is_visible_in_tree() and main._top_bar.visible, "full screen is back")
	assert_eq(root.content_scale_size, scale_size, "scaling restored")
	assert_eq(main._cosmos.custom_minimum_size.y, 240.0, "space picture restored")
	assert_eq(main._story_queue.size(), 0, "the waiting chapter plays")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_buy_everything_never_buys_the_finale() -> void:
	var state: RefCounted = load("res://core/game_state.gd").new(load("res://core/content.gd").load_all())
	assert_true(state.buy_everything(), "buys the first miner")
	assert_true(not state.buy_everything(), "nothing left to afford")
	state.currency = BigNumber.new(1.0, 40)
	state.buy_everything()
	state.currency = BigNumber.new(1.0, 60)
	state.buy_everything()
	assert_true(not state.finished, "The Big Bang stays a deliberate click")
	assert_true(state.currency.cmp(BigNumber.new(0.0)) >= 0, "never overspends")
