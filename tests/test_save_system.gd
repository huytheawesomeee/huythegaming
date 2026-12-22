extends "res://tests/test_case.gd"

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")

const TEST_PATH := "user://test_save.json"


func _content() -> Dictionary:
	return {
		"generators": [
			{"id": "asteroid_miner", "name": "Asteroid Miner", "base_cost": 10, "cost_growth": 1.15, "base_production": 1},
		],
		"upgrades": [
			{"id": "sharper_drills", "name": "Sharper Drills", "cost": 100, "target": "asteroid_miner", "multiplier": 2},
		],
		"milestones": [
			{"id": "miner_25", "name": "Asteroid Belt", "generator": "asteroid_miner", "owned": 25, "multiplier": 2},
		],
		"perks": [
			{"id": "stellar_seed", "name": "Stellar Seed", "cost": 1, "effect": "starting_stardust", "value": 1000},
		],
		"achievements": [
			{"id": "first_light", "name": "First Light", "type": "owned", "generator": "asteroid_miner", "amount": 1},
		],
		"companions": [
			{"id": "bolt", "name": "Bolt", "rarity": "common", "target": "asteroid_miner", "bonus": 0.25},
		],
		"config": {"prestige_threshold": 1000.0, "dark_matter_bonus": 0.25},
	}


func _cleanup() -> void:
	for path in [TEST_PATH, TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _write_raw(text: String) -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_round_trip_preserves_full_state() -> void:
	_cleanup()
	var state: RefCounted = GameState.new(_content())
	state.currency = BigNumber.new(1.5e7)
	state.total_earned = BigNumber.new(2.25e9)
	state.run_earned = BigNumber.new(4.0e8)
	state.dark_matter = 3.0
	state.prestige_count = 3
	state.owned["asteroid_miner"] = 30
	state.purchased_upgrades.append("sharper_drills")
	state.achieved_milestones.append("miner_25")
	state.achieved_achievements.append("first_light")
	state.purchased_perks.append("stellar_seed")
	state.dark_matter_spent = 1.0
	state.play_seconds = 4321.0
	state.finished = true
	state.guide_step = 3

	assert_eq(SaveSystem.save_game(state, 1000.0, TEST_PATH), true, "save succeeds")
	var loaded := SaveSystem.load_game(TEST_PATH, _content())
	assert_eq(loaded.is_empty(), false, "load succeeds")

	var copy: RefCounted = loaded["state"]
	assert_near(copy.currency.to_float(), 1.5e7, 1.0, "currency")
	assert_near(copy.total_earned.to_float(), 2.25e9, 1.0, "total earned")
	assert_near(copy.run_earned.to_float(), 4.0e8, 1.0, "run earned")
	assert_near(copy.dark_matter, 3.0, 0.0001, "dark matter")
	assert_eq(copy.prestige_count, 3, "prestige count")
	assert_eq(copy.owned_count("asteroid_miner"), 30, "owned")
	assert_eq(copy.purchased_upgrades, ["sharper_drills"], "upgrades")
	assert_eq(copy.achieved_milestones, ["miner_25"], "milestones")
	assert_eq(copy.achieved_achievements, ["first_light"], "achievements")
	assert_eq(copy.purchased_perks, ["stellar_seed"], "perks")
	assert_near(copy.play_seconds, 4321.0, 0.001, "play time")
	assert_eq(copy.finished, true, "finished")
	assert_eq(copy.guide_step, 3, "guide step")
	assert_near(copy.available_dark_matter(), 2.0, 0.0001, "spent dark matter")
	assert_near(float(loaded["saved_at"]), 1000.0, 0.001, "saved_at")
	_cleanup()


func test_missing_file_returns_empty() -> void:
	_cleanup()
	assert_eq(SaveSystem.load_game(TEST_PATH, _content()).is_empty(), true)


func test_corrupt_file_returns_empty() -> void:
	_write_raw("{ this is not json")
	assert_eq(SaveSystem.load_game(TEST_PATH, _content()).is_empty(), true, "corrupt file")
	_cleanup()


func test_future_version_is_rejected() -> void:
	_write_raw(JSON.stringify({"version": 99, "saved_at": 0.0, "currency": {"m": 1.0, "e": 0}}))
	assert_eq(SaveSystem.load_game(TEST_PATH, _content()).is_empty(), true, "unknown future version")
	_cleanup()


func test_incomplete_current_save_is_rejected() -> void:
	_write_raw(JSON.stringify({"version": 2, "currency": {"m": 1.0, "e": 0}}))
	assert_eq(SaveSystem.load_game(TEST_PATH, _content()).is_empty(), true, "incomplete save")
	_cleanup()


func test_migrates_version_zero_save() -> void:
	# Version 0 stored currency as a plain float and had no total_earned.
	_write_raw(JSON.stringify({"currency": 250.0, "owned": {"asteroid_miner": 2}}))
	var loaded := SaveSystem.load_game(TEST_PATH, _content())
	assert_eq(loaded.is_empty(), false, "legacy save loads")
	var copy: RefCounted = loaded["state"]
	assert_near(copy.currency.to_float(), 250.0, 0.001, "currency migrated")
	assert_near(copy.total_earned.to_float(), 250.0, 0.001, "total earned filled in")
	assert_near(copy.run_earned.to_float(), 250.0, 0.001, "run earned filled in")
	assert_eq(copy.owned_count("asteroid_miner"), 2, "owned migrated")
	_cleanup()


func test_migrates_version_one_save() -> void:
	# Version 1 had currency and total_earned but no prestige data.
	_write_raw(JSON.stringify({
		"version": 1,
		"saved_at": 5.0,
		"currency": {"m": 2.5, "e": 2},
		"total_earned": {"m": 3.0, "e": 3},
		"owned": {"asteroid_miner": 4},
	}))
	var loaded := SaveSystem.load_game(TEST_PATH, _content())
	assert_eq(loaded.is_empty(), false, "v1 save loads")
	var copy: RefCounted = loaded["state"]
	assert_near(copy.run_earned.to_float(), 3000.0, 0.001, "run earned from total")
	assert_near(copy.dark_matter, 0.0, 0.0001, "no dark matter yet")
	assert_eq(copy.prestige_count, 0, "no collapses yet")
	assert_eq(copy.purchased_upgrades.size(), 0, "no upgrades yet")
	assert_eq(copy.owned_count("asteroid_miner"), 4, "owned kept")
	_cleanup()


func test_migrates_version_two_save() -> void:
	# Version 2 had prestige data but no achievements.
	_write_raw(JSON.stringify({
		"version": 2,
		"saved_at": 1.0,
		"currency": {"m": 1.0, "e": 0},
		"total_earned": {"m": 1.0, "e": 0},
		"run_earned": {"m": 1.0, "e": 0},
		"dark_matter": 2.0,
		"prestige_count": 1,
		"owned": {"asteroid_miner": 3},
		"purchased_upgrades": [],
		"achieved_milestones": [],
	}))
	var loaded := SaveSystem.load_game(TEST_PATH, _content())
	assert_eq(loaded.is_empty(), false, "v2 save loads")
	var copy: RefCounted = loaded["state"]
	assert_eq(copy.achieved_achievements, [], "starts with none")
	assert_eq(copy.purchased_perks, [], "no perks yet")
	assert_eq(copy.finished, false, "not finished")
	assert_eq(copy.guide_step, 0, "guide starts at the beginning")
	assert_near(copy.play_seconds, 0.0, 0.0001, "no play time recorded")
	assert_near(copy.available_dark_matter(), 2.0, 0.0001, "all dark matter available")
	assert_near(copy.dark_matter, 2.0, 0.0001, "dark matter kept")
	assert_eq(copy.star_shards, 5, "old saves get one capsule's worth of shards")
	assert_eq(copy.companions, {}, "no companions yet")
	copy.check_achievements()
	assert_eq(copy.achieved_achievements, ["first_light"], "earned ones unlock on the first check")
	_cleanup()


func test_unknown_content_ids_are_dropped_on_load() -> void:
	_write_raw(JSON.stringify({
		"version": 8,
		"saved_at": 1.0,
		"currency": {"m": 1.0, "e": 0},
		"total_earned": {"m": 1.0, "e": 0},
		"run_earned": {"m": 1.0, "e": 0},
		"dark_matter": 0.0,
		"prestige_count": 0,
		"owned": {"asteroid_miner": 1, "removed_generator": 9},
		"purchased_upgrades": ["removed_upgrade", "sharper_drills"],
		"achieved_milestones": ["removed_milestone"],
		"achieved_achievements": ["removed_achievement", "first_light"],
		"purchased_perks": ["removed_perk"],
		"play_seconds": 0.0,
		"finished": false,
		"guide_step": 0,
		"star_shards": 3,
		"companions": {"removed_companion": 2, "bolt": 99},
		"companion_variants": {"bolt": ["removed_variant"]},
		"capsules_opened": 4,
	}))
	var copy: RefCounted = SaveSystem.load_game(TEST_PATH, _content())["state"]
	assert_eq(copy.companions, {"bolt": copy.companion_max_level}, "unknown companion dropped, level clamped")
	assert_eq(copy.companion_variants("bolt"), ["classic"], "unknown variant falls back to Classic")
	assert_eq(copy.purchased_upgrades, ["sharper_drills"], "only known upgrades kept")
	assert_eq(copy.achieved_milestones, [], "unknown milestone dropped")
	assert_eq(copy.achieved_achievements, ["first_light"], "unknown achievement dropped")
	assert_eq(copy.purchased_perks, [], "unknown perk dropped")
	assert_near(copy.dark_matter_spent, 0.0, 0.0001, "and refunded")
	assert_eq(copy.owned.has("removed_generator"), false, "unknown generator ignored")
	_cleanup()


func test_save_overwrites_existing_file() -> void:
	_cleanup()
	var state: RefCounted = GameState.new(_content())
	state.currency = BigNumber.new(5.0)
	SaveSystem.save_game(state, 1.0, TEST_PATH)
	state.currency = BigNumber.new(50.0)
	SaveSystem.save_game(state, 2.0, TEST_PATH)
	var copy: RefCounted = SaveSystem.load_game(TEST_PATH, _content())["state"]
	assert_near(copy.currency.to_float(), 50.0, 0.001, "second save wins")
	assert_eq(FileAccess.file_exists(TEST_PATH + ".tmp"), false, "temp file removed")
	_cleanup()


func test_slot_paths() -> void:
	assert_eq(SaveSystem.slot_path(1), SaveSystem.DEFAULT_PATH, "slot 1 keeps the old save")
	var paths := {}
	for slot in range(1, SaveSystem.SLOT_COUNT + 1):
		paths[SaveSystem.slot_path(slot)] = true
	assert_eq(paths.size(), SaveSystem.SLOT_COUNT, "each slot has its own file")


func test_import_legacy_saves_copies_without_overwriting() -> void:
	var old_dir := "user://legacy_old"
	var new_dir := "user://legacy_new"
	DirAccess.make_dir_recursive_absolute(old_dir)
	DirAccess.make_dir_recursive_absolute(new_dir)
	for dir in [old_dir, new_dir]:
		for slot in [1, 2, 3]:
			DirAccess.remove_absolute(dir.path_join(SaveSystem.slot_path(slot).get_file()))
	_write_to(old_dir.path_join(SaveSystem.slot_path(1).get_file()), "old1")
	_write_to(old_dir.path_join(SaveSystem.slot_path(2).get_file()), "old2")
	_write_to(new_dir.path_join(SaveSystem.slot_path(2).get_file()), "new2")
	assert_eq(SaveSystem.import_legacy_saves(old_dir, new_dir), 1, "only the missing slot is copied")
	assert_eq(FileAccess.get_file_as_string(new_dir.path_join(SaveSystem.slot_path(1).get_file())), "old1", "slot 1 copied")
	assert_eq(FileAccess.get_file_as_string(new_dir.path_join(SaveSystem.slot_path(2).get_file())), "new2", "slot 2 kept")
	assert_eq(SaveSystem.import_legacy_saves(old_dir, new_dir), 0, "second run copies nothing")
	for dir in [old_dir, new_dir]:
		for slot in [1, 2, 3]:
			DirAccess.remove_absolute(dir.path_join(SaveSystem.slot_path(slot).get_file()))
		DirAccess.remove_absolute(dir)


func _write_to(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_leftover_temp_file_is_loaded() -> void:
	var path := "user://test_leftover.json"
	var state: RefCounted = GameState.new(_content())
	state.star_shards = 42
	assert_true(SaveSystem.save_game(state, 1.0, path), "saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".tmp"))
	var loaded := SaveSystem.load_game(path, _content())
	assert_eq(loaded.get("state", null) != null and loaded["state"].star_shards == 42, true, "temp file used when the save is missing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))


func test_save_folder_survives_renames() -> void:
	# The folder the released builds used by default. Changing it would hide every player's saves.
	assert_true(ProjectSettings.get_setting("application/config/use_custom_user_dir"), "folder does not follow the game's name")
	assert_true(OS.get_user_data_dir().ends_with("/Godot/app_userdata/Rekindle"), "folder is unchanged: %s" % OS.get_user_data_dir())
