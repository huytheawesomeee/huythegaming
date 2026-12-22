extends "res://tests/test_case.gd"
## Pip's requests, friend powers and boosts, and challenge runs.

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")
const Requests = preload("res://core/requests.gd")
const Content = preload("res://core/content.gd")

const TEST_PATH := "user://test_play.json"


func _content() -> Dictionary:
	return {
		"generators": [
			{"id": "asteroid_miner", "name": "Asteroid Miner", "base_cost": 10, "cost_growth": 1.15, "base_production": 1},
			{"id": "orbital_probe", "name": "Orbital Probe", "base_cost": 100, "cost_growth": 1.15, "base_production": 10},
			{"id": "solar_collector", "name": "Solar Collector", "base_cost": 1000, "cost_growth": 1.15, "base_production": 100},
			{"id": "comet_harvester", "name": "Comet Harvester", "base_cost": 10000, "cost_growth": 1.15, "base_production": 1000},
		],
		"upgrades": [
			{"id": "sharper_drills", "name": "Sharper Drills", "cost": 10, "target": "asteroid_miner", "multiplier": 2},
		],
		"companions": [
			{"id": "bolt", "name": "Bolt", "rarity": "common", "kind": "maker", "target": "asteroid_miner", "bonus": 0.25,
				"power": {"name": "Drill Frenzy", "effect": "boost", "target": "asteroid_miner", "multiplier": 5, "seconds": 30, "cooldown": 300}},
			{"id": "old_pip", "name": "Old Pip", "rarity": "legendary", "kind": "maker", "target": "all", "bonus": 0.05,
				"power": {"name": "Remember", "effect": "instant", "seconds": 600, "cooldown": 1200}},
		],
		"challenges": [
			{"id": "bare_hands", "name": "Bare Hands", "rule": "no_upgrades", "description": "x", "reward": 0.1},
			{"id": "small_sky", "name": "Small Sky", "rule": "three_kinds", "description": "x", "reward": 0.1},
			{"id": "heavy_time", "name": "Heavy Time", "rule": "half_speed", "description": "x", "reward": 0.15},
			{"id": "alone", "name": "Alone", "rule": "no_friends", "description": "x", "reward": 0.1},
		],
		"config": {
			"starting_stardust": 1e6, "prestige_threshold": 10.0,
			"shard_rewards": {"comet": 1, "request": 2},
		},
	}


func _state() -> RefCounted:
	var state: RefCounted = GameState.new(_content())
	state.rng.seed = 3
	return state


func test_new_game_has_three_different_requests() -> void:
	var state := _state()
	assert_eq(state.requests.size(), Requests.SLOTS, "three requests")
	var kinds: Array = state.requests.map(func(r: Dictionary) -> String: return r["kind"])
	for kind in kinds:
		assert_eq(kinds.count(kind), 1, "%s only once" % kind)
	assert_true(not kinds.has("powers"), "no power request without a friend")


func test_finishing_a_request_pays_and_replaces_it() -> void:
	var state := _state()
	state.requests = [{"kind": "own", "generator": "asteroid_miner", "target": 2}]
	state.buy("asteroid_miner")
	assert_eq(state.requests.size(), 1, "not done at 1 of 2")
	state.buy("asteroid_miner")
	assert_eq(state.star_shards, 2, "request reward paid")
	assert_eq(state.take_new_requests().size(), 1, "reported once")
	assert_eq(state.requests.size(), Requests.SLOTS, "topped back up")
	assert_true(not state.requests.has({"kind": "own", "generator": "asteroid_miner", "target": 2}), "finished one removed")


func test_star_and_earn_requests_track_progress() -> void:
	var state := _state()
	state.requests = [{"kind": "stars", "start": 0, "target": 2}, {"kind": "earn", "target_log": 7.0}]
	state.add_shards("comet")
	assert_near(Requests.progress(state, state.requests[0]), 0.5, 0.001, "one of two stars")
	state.add_shards("golden_comet")
	state.check_achievements()
	assert_true(not state.requests.has({"kind": "stars", "start": 0, "target": 2}), "stars request done")
	state.run_earned = BigNumber.new(1.0, 7)
	state.check_achievements()
	assert_true(not state.requests.has({"kind": "earn", "target_log": 7.0}), "earn request done at 10M")


func test_power_boosts_then_cools_down() -> void:
	var state := _state()
	state.companions = {"bolt": 1}
	state.buy("asteroid_miner")
	var before: float = state.production_per_second().to_float()
	assert_eq(state.use_power("bolt")["name"], "Drill Frenzy", "power used")
	assert_near(state.production_per_second().to_float(), before * 5.0, 0.001, "miners x5")
	assert_eq(state.use_power("bolt"), {}, "cooling down")
	state.advance(31.0)
	assert_near(state.production_per_second().to_float(), before, 0.001, "boost ended")
	state.advance(300.0)
	assert_true(state.can_use_power("bolt"), "ready again")
	assert_eq(int(state.stats["powers"]), 1, "counted for requests")


func test_instant_power_adds_production() -> void:
	var state := _state()
	state.companions = {"old_pip": 1}
	state.buy("asteroid_miner")
	var per_second: float = state.production_per_second().to_float()
	var start: float = state.currency.to_float()
	var power: Dictionary = state.use_power("old_pip")
	assert_near(state.currency.to_float() - start, per_second * 600.0, 0.01, "ten minutes of stardust")
	assert_near(power["amount"].to_float(), per_second * 600.0, 0.01, "amount reported")


func test_challenge_rules_apply_only_while_active() -> void:
	var state := _state()
	state.choose_next_challenge("bare_hands")
	assert_true(state.can_buy_upgrade("sharper_drills"), "next run's rule not active yet")
	state.run_earned = BigNumber.new(1.0, 3)
	state.prestige()
	assert_eq(state.active_challenge, "bare_hands", "starts at the collapse")
	assert_true(not state.can_buy_upgrade("sharper_drills"), "no upgrades in Bare Hands")
	state.give_up_challenge()
	assert_true(state.can_buy_upgrade("sharper_drills"), "giving up lifts the rule")
	assert_eq(state.completed_challenges, [], "no reward for giving up")


func test_small_sky_heavy_time_and_alone() -> void:
	var state := _state()
	state.active_challenge = "small_sky"
	for id in ["asteroid_miner", "orbital_probe", "solar_collector"]:
		assert_true(state.buy(id), "%s allowed" % id)
	assert_true(not state.can_buy("comet_harvester"), "a fourth kind is blocked")
	assert_true(state.buy("asteroid_miner"), "more of an owned kind is fine")
	state.active_challenge = "heavy_time"
	var heavy: float = state.production_per_second().to_float()
	state.active_challenge = ""
	assert_near(heavy, state.production_per_second().to_float() * 0.5, 0.001, "Heavy Time halves production")
	state.companions = {"bolt": 1}
	state.active_challenge = "alone"
	assert_true(not state.can_use_power("bolt"), "no powers when Alone")
	assert_near(state.generator_multiplier("asteroid_miner"), 1.0, 0.001, "no friend boost when Alone")


func test_finished_challenge_gives_permanent_bonus() -> void:
	var state := _state()
	state.active_challenge = "heavy_time"
	state.run_earned = BigNumber.new(1.0, 3)
	state.prestige()
	assert_eq(state.completed_challenges, ["heavy_time"], "finished at the collapse")
	assert_eq(state.active_challenge, "", "next run is normal")
	assert_near(state.challenge_bonus(), 0.15, 0.001, "+15% for good")
	assert_true(not state.choose_next_challenge("heavy_time"), "can't pick a finished challenge")


func test_new_fields_survive_save_and_load() -> void:
	var state := _state()
	state.stats = {"stars": 4, "powers": 1}
	state.power_cooldowns = {"bolt": 120.0}
	state.companions = {"bolt": 1}
	state.active_challenge = "alone"
	state.next_challenge = "bare_hands"
	state.completed_challenges = ["heavy_time"]
	state.requests = [{"kind": "stars", "start": 4, "target": 2}]
	assert_true(SaveSystem.save_game(state, 1.0, TEST_PATH), "saved")
	var copy: RefCounted = SaveSystem.load_game(TEST_PATH, _content())["state"]
	assert_eq(int(copy.stats["stars"]), 4, "stats kept")
	assert_near(copy.power_cooldown("bolt"), 120.0, 0.001, "cooldown kept")
	assert_eq([copy.active_challenge, copy.next_challenge, copy.completed_challenges], ["alone", "bare_hands", ["heavy_time"]], "challenges kept")
	assert_eq(int(copy.requests[0]["start"]), 4, "open request kept")
	assert_eq(copy.requests.size(), Requests.SLOTS, "topped up to three")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_real_powers_and_challenges_are_valid() -> void:
	var content := Content.load_all()
	var effects := ["boost", "stars", "instant"]
	var generator_ids: Array = content["generators"].map(func(d: Dictionary) -> String: return d["id"])
	for def in content["companions"]:
		var power: Dictionary = def.get("power", {})
		assert_true(effects.has(power.get("effect", "")), "%s has a known power" % def["id"])
		assert_true(float(power.get("cooldown", 0)) > 0.0, "%s power has a cooldown" % def["id"])
		if power.get("effect", "") == "boost":
			assert_true(power["target"] == "all" or generator_ids.has(power["target"]), "%s boost target exists" % def["id"])
	var rules := ["no_upgrades", "three_kinds", "half_speed", "no_friends", "triple_cost", "no_milestones"]
	for def in content["challenges"]:
		assert_true(rules.has(def["rule"]), "%s has a known rule" % def["id"])
		assert_true(float(def["reward"]) > 0.0, "%s has a reward" % def["id"])


func test_minigame_pays_then_rests() -> void:
	var state: RefCounted = _state()
	var shards: int = state.star_shards
	assert_eq(state.finish_minigame("memory", 0), 0, "no stars pays nothing")
	assert_eq(state.game_cooldown("memory"), 0.0, "a 0-star result does not start the rest")
	assert_eq(state.finish_minigame("memory", 5), 2, "stars are capped at 3, which pays 2")
	assert_eq(state.star_shards, shards + 2, "and is added")
	assert_eq(state.finish_minigame("memory", 3), 0, "a resting game pays nothing")
	assert_eq(state.finish_minigame("echo", 2), 1, "other games are not resting")
	state.advance(state.minigame_cooldown + 1.0)
	assert_eq(state.finish_minigame("memory", 1), 1, "pays again after its rest")


func test_minigame_rest_is_saved() -> void:
	var state: RefCounted = _state()
	state.finish_minigame("star_catch", 2)
	SaveSystem.save_game(state, 1.0, TEST_PATH)
	var loaded: RefCounted = SaveSystem.load_game(TEST_PATH, _content())["state"]
	assert_near(loaded.game_cooldown("star_catch"), state.minigame_cooldown, 1.0, "rest survives a save")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_every_minigame_runs() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var Arcade = load("res://scenes/arcade.gd")
	for game in Arcade.GAMES:
		var minigame: Control = load(Arcade.GAME_DIR + game["id"] + ".gd").new()
		var results: Array = []
		minigame.finished.connect(func(stars: int) -> void: results.append(stars))
		root.add_child(minigame)
		for i in 5:
			minigame._process(0.1)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = Vector2(320, 200)
		if minigame.has_method("_gui_input"):
			minigame._gui_input(click)
		minigame._process(200.0)
		minigame._process(200.0)
		assert_true(results.size() <= 1, "%s finishes at most once" % game["id"])
		for stars in results:
			assert_true(stars >= 0 and stars <= 3, "%s gives 0-3 stars" % game["id"])
		minigame.free()


func test_arcade_pays_shards() -> void:
	var state: RefCounted = _state()
	var shards: int = state.star_shards
	var Arcade = load("res://scenes/arcade.gd")
	var arcade: Node = Arcade.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(arcade)
	var changes: Array = []
	arcade.open(state, func() -> void: changes.append(true))
	arcade._play(Arcade.GAMES[0])
	arcade._on_finished(2, Arcade.GAMES[0])
	assert_eq(state.star_shards, shards + 1, "arcade pays the shards")
	assert_eq(changes.size(), 1, "main screen is told to refresh")
	arcade.free()
