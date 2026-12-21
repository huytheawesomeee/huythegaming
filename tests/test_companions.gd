extends "res://tests/test_case.gd"
## Star Shards, Star Capsules and robot companions.

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")
const Content = preload("res://core/content.gd")

const TEST_PATH := "user://test_companions.json"


func _content() -> Dictionary:
	return {
		"generators": [
			{"id": "asteroid_miner", "name": "Asteroid Miner", "base_cost": 10, "cost_growth": 1.15, "base_production": 1},
			{"id": "orbital_probe", "name": "Orbital Probe", "base_cost": 100, "cost_growth": 1.15, "base_production": 10},
		],
		"milestones": [
			{"id": "miner_2", "name": "Two", "generator": "asteroid_miner", "owned": 2, "multiplier": 2},
		],
		"achievements": [
			{"id": "first_light", "name": "First Light", "type": "owned", "generator": "asteroid_miner", "amount": 1},
		],
		"companions": [
			{"id": "bolt", "name": "Bolt", "rarity": "common", "kind": "maker", "target": "asteroid_miner", "bonus": 0.25},
			{"id": "nova", "name": "Nova", "rarity": "legendary", "kind": "explorer", "target": "all", "bonus": 0.1},
		],
		"capsules": [
			{"id": "star", "name": "Star", "cost": 5},
			{"id": "makers", "name": "Makers", "cost": 7, "kind": "maker"},
			{"id": "cosmic", "name": "Cosmic", "cost": 20, "min_rarity": "rare"},
		],
		"config": {
			"starting_stardust": 1000, "prestige_threshold": 10.0, "capsule_cost": 5, "capsule_pity": 3,
			"companion_max_level": 2,
			"shard_rewards": {"comet": 1, "milestone": 2, "achievement": 1, "collapse": 3},
		},
	}


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng


func test_shards_come_from_milestones_achievements_comets_and_collapses() -> void:
	var state: RefCounted = GameState.new(_content())
	state.buy_many("asteroid_miner", 2)
	state.advance(0.2)
	state.check_achievements()
	assert_eq(state.star_shards, 3, "milestone 2 + achievement 1")
	assert_eq(state.add_shards("comet"), 1, "a comet gives 1")
	state.run_earned = BigNumber.new(1.0, 6)
	state.prestige()
	assert_eq(state.star_shards, 7, "a collapse gives 3")


func test_capsule_costs_shards_and_gives_a_companion() -> void:
	var state: RefCounted = GameState.new(_content())
	assert_eq(state.open_capsule(_rng()), {}, "no shards, no capsule")
	state.star_shards = 5
	var result: Dictionary = state.open_capsule(_rng())
	assert_eq(state.star_shards, 0, "cost paid")
	assert_eq(result["level"], 1, "first copy")
	assert_true(result["new"], "marked new")
	assert_eq(state.companion_level(result["id"]), 1, "companion owned")


func test_duplicates_level_up_until_max_then_leave_the_pool() -> void:
	var state: RefCounted = GameState.new(_content())
	state.star_shards = 100
	var rng := _rng()
	for i in 4:
		state.open_capsule(rng)
	assert_eq(state.companions, {"bolt": 2, "nova": 2}, "both maxed after four capsules")
	assert_eq(state.can_open_capsule(), false, "nothing left to give")
	assert_eq(state.star_shards, 80, "only opened capsules were paid for")


func test_pity_capsule_skips_common() -> void:
	var state: RefCounted = GameState.new(_content())
	state.star_shards = 100
	state.capsules_opened = 2
	var result: Dictionary = state.open_capsule(_rng())
	assert_eq(result["id"], "nova", "every third capsule here is Rare or better")


func test_companions_multiply_production() -> void:
	var state: RefCounted = GameState.new(_content())
	state.companions = {"bolt": 2, "nova": 1}
	state.companion_variant_ids = {"bolt": ["classic"], "nova": ["classic"]}
	assert_near(state.generator_multiplier("asteroid_miner"), 1.5 * 1.1, 0.0001, "bolt and nova")
	assert_near(state.generator_multiplier("orbital_probe"), 1.1, 0.0001, "nova only")


func test_companions_survive_collapse_and_save() -> void:
	var state: RefCounted = GameState.new(_content())
	state.companions = {"bolt": 1}
	state.star_shards = 4
	state.capsules_opened = 3
	state.buy_many("asteroid_miner", 50)
	state.advance(1.0)
	state.prestige()
	assert_eq(state.companions, {"bolt": 1}, "kept after collapse")
	SaveSystem.save_game(state, 1.0, TEST_PATH)
	var copy: RefCounted = SaveSystem.load_game(TEST_PATH, _content())["state"]
	assert_eq(copy.companions, {"bolt": 1}, "companions saved")
	assert_eq(copy.star_shards, state.star_shards, "shards saved")
	assert_eq(copy.capsules_opened, 3, "pity counter saved")
	DirAccess.remove_absolute(TEST_PATH)


func test_real_companion_data_is_valid() -> void:
	var content := Content.load_all()
	var state: RefCounted = GameState.new(content)
	assert_true(content["companions"].size() > 0, "has companions")
	for def in content["companions"]:
		assert_true(state.rarity_weights.has(def["rarity"]), "%s has a known rarity" % def["id"])
		var target: String = def["target"]
		assert_true(target == GameState.ALL_GENERATORS or not state.generator_def(target).is_empty(), "%s targets a real generator" % def["id"])
		assert_true(ResourceLoader.exists("res://art/sprites/companions/%s.png" % def["id"]), "%s has a portrait" % def["id"])


func _with_variants() -> Dictionary:
	var content := _content()
	content["variants"] = [
		{"id": "classic", "name": "Classic", "weight": 1, "boost": 1.0},
		{"id": "shiny", "name": "Shiny", "weight": 1000000, "boost": 2.0},
	]
	return content


func test_capsule_types_filter_the_pool() -> void:
	var state: RefCounted = GameState.new(_content())
	state.star_shards = 100
	for i in 2:
		assert_eq(state.open_capsule(_rng(), "makers").get("id"), "bolt", "maker capsule gives makers only")
	assert_eq(state.open_capsule(_rng(), "cosmic").get("id"), "nova", "cosmic capsule skips Common")
	assert_eq(state.star_shards, 100 - 14 - 20, "each capsule charges its own cost")
	assert_eq(state.can_open_capsule("makers"), false, "maker capsule empty once Bolt is complete")


func test_variants_drop_and_boost() -> void:
	var state: RefCounted = GameState.new(_with_variants())
	state.star_shards = 100
	var result: Dictionary = state.open_capsule(_rng())
	assert_eq(result["variant"], "shiny", "the heavy variant drops")
	assert_true(result["new_variant"], "first time is new")
	state.companions = {"bolt": 1}
	state.companion_variant_ids = {"bolt": ["classic", "shiny"]}
	assert_near(state.generator_multiplier("asteroid_miner"), 1.5, 0.0001, "best variant doubles the bonus")


func test_maxed_friend_only_drops_missing_variants() -> void:
	var state: RefCounted = GameState.new(_with_variants())
	state.star_shards = 100
	state.companions = {"bolt": 2, "nova": 2}
	state.companion_variant_ids = {"bolt": ["shiny"], "nova": ["classic", "shiny"]}
	var result: Dictionary = state.open_capsule(_rng())
	assert_eq(result, {"id": "bolt", "level": 2, "new": false, "variant": "classic", "new_variant": true}, "only the missing Classic is left")
	assert_eq(state.can_open_capsule(), false, "everything complete")


func test_real_capsules_and_variants_are_valid() -> void:
	var content := Content.load_all()
	var state: RefCounted = GameState.new(content)
	assert_eq(content["variants"][0]["id"], "classic", "Classic comes first")
	for capsule in content["capsules"]:
		assert_true(not state._capsule_pool(capsule).is_empty(), "%s can give a friend" % capsule["id"])


func test_secret_companion_waits_for_the_big_bang_and_its_capsule() -> void:
	var content := _content()
	content["companions"].append({"id": "old_pip", "name": "Old Pip", "rarity": "legendary", "kind": "maker",
		"target": "all", "bonus": 0.05, "capsule": "cosmic", "after_finish": true, "weight": 1000.0})
	content["achievements"].append({"id": "old_friend", "name": "Old Friend", "type": "companion", "companion": "old_pip", "amount": 1})
	var state: RefCounted = GameState.new(content)
	state.star_shards = 100
	assert_eq(state.open_capsule(_rng(), "cosmic").get("id"), "nova", "hidden before the Big Bang")
	state.finished = true
	assert_eq(state.open_capsule(_rng(), "makers").get("id"), "bolt", "never in other capsules")
	assert_eq(state.open_capsule(_rng(), "cosmic").get("id"), "old_pip", "its own weight wins in the Cosmic capsule")
	state.check_achievements()
	assert_true(state.is_achievement_unlocked("old_friend"), "finding it unlocks the secret award")
