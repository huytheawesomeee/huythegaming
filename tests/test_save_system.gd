extends "res://tests/test_case.gd"

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")

const MINER := {
	"id": "asteroid_miner",
	"name": "Asteroid Miner",
	"base_cost": 10,
	"cost_growth": 1.15,
	"base_production": 1,
}
const TEST_PATH := "user://test_save.json"


func _cleanup() -> void:
	for path in [TEST_PATH, TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _write_raw(text: String) -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_round_trip_preserves_state() -> void:
	_cleanup()
	var state := GameState.new([MINER])
	state.currency = BigNumber.new(1.5e7)
	state.total_earned = BigNumber.new(2.25e9)
	state.owned["asteroid_miner"] = 3

	assert_eq(SaveSystem.save_game(state, 1000.0, TEST_PATH), true, "save succeeds")
	var loaded := SaveSystem.load_game(TEST_PATH, [MINER])
	assert_eq(loaded.is_empty(), false, "load succeeds")

	var copy: RefCounted = loaded["state"]
	assert_near(copy.currency.to_float(), 1.5e7, 1.0, "currency")
	assert_near(copy.total_earned.to_float(), 2.25e9, 1.0, "total earned")
	assert_eq(copy.owned_count("asteroid_miner"), 3, "owned")
	assert_near(float(loaded["saved_at"]), 1000.0, 0.001, "saved_at")
	_cleanup()


func test_missing_file_returns_empty() -> void:
	_cleanup()
	assert_eq(SaveSystem.load_game(TEST_PATH, [MINER]).is_empty(), true)


func test_corrupt_file_returns_empty() -> void:
	_write_raw("{ this is not json")
	assert_eq(SaveSystem.load_game(TEST_PATH, [MINER]).is_empty(), true, "corrupt file")
	_cleanup()


func test_future_version_is_rejected() -> void:
	_write_raw(JSON.stringify({"version": 99, "saved_at": 0.0, "currency": {"m": 1.0, "e": 0},
		"total_earned": {"m": 1.0, "e": 0}, "owned": {}}))
	assert_eq(SaveSystem.load_game(TEST_PATH, [MINER]).is_empty(), true, "unknown future version")
	_cleanup()


func test_missing_fields_are_rejected() -> void:
	_write_raw(JSON.stringify({"version": 1, "currency": {"m": 1.0, "e": 0}}))
	assert_eq(SaveSystem.load_game(TEST_PATH, [MINER]).is_empty(), true, "incomplete save")
	_cleanup()


func test_migrates_version_zero_save() -> void:
	# Version 0 stored currency as a plain float and had no total_earned.
	_write_raw(JSON.stringify({"currency": 250.0, "owned": {"asteroid_miner": 2}}))
	var loaded := SaveSystem.load_game(TEST_PATH, [MINER])
	assert_eq(loaded.is_empty(), false, "legacy save loads")
	var copy: RefCounted = loaded["state"]
	assert_near(copy.currency.to_float(), 250.0, 0.001, "currency migrated")
	assert_near(copy.total_earned.to_float(), 250.0, 0.001, "total earned filled in")
	assert_eq(copy.owned_count("asteroid_miner"), 2, "owned migrated")
	_cleanup()


func test_save_overwrites_existing_file() -> void:
	_cleanup()
	var state := GameState.new([MINER])
	state.currency = BigNumber.new(5.0)
	SaveSystem.save_game(state, 1.0, TEST_PATH)
	state.currency = BigNumber.new(50.0)
	SaveSystem.save_game(state, 2.0, TEST_PATH)
	var copy: RefCounted = SaveSystem.load_game(TEST_PATH, [MINER])["state"]
	assert_near(copy.currency.to_float(), 50.0, 0.001, "second save wins")
	assert_eq(FileAccess.file_exists(TEST_PATH + ".tmp"), false, "temp file removed")
	_cleanup()
