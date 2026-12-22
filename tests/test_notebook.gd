extends "res://tests/test_case.gd"
## Planet outfits, the trader, the new challenge rules, and Pip's notebook.

const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")
const Content = preload("res://core/content.gd")

const TEST_PATH := "user://test_notebook.json"


func test_outfits_cost_shards_and_share_slots() -> void:
	var state: RefCounted = GameState.new(Content.load_all())
	state.star_shards = 7
	assert_true(state.buy_outfit("googly_eyes"), "affordable")
	assert_eq(state.outfits_worn, ["googly_eyes"], "put on at once")
	assert_true(not state.buy_outfit("googly_eyes"), "not twice")
	assert_true(not state.buy_outfit("crown"), "too dear")
	state.outfits_owned = ["googly_eyes", "sunglasses", "red_nose"]
	state.toggle_outfit("sunglasses")
	state.toggle_outfit("red_nose")
	assert_eq(state.outfits_worn, ["sunglasses", "red_nose"], "one per slot")
	state.toggle_outfit("red_nose")
	assert_eq(state.outfits_worn, ["sunglasses"], "taken off")
	SaveSystem.save_game(state, 1.0, TEST_PATH)
	var copy: RefCounted = SaveSystem.load_game(TEST_PATH, Content.load_all())["state"]
	assert_eq([copy.outfits_owned, copy.outfits_worn], [state.outfits_owned, state.outfits_worn], "saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_older_save_gets_an_empty_wardrobe() -> void:
	var data: Dictionary = SaveSystem.to_dict(GameState.new(Content.load_all()), 1.0)
	data["version"] = 11
	data.erase("outfits_owned")
	data.erase("outfits_worn")
	var migrated := SaveSystem.migrate(data)
	assert_eq([migrated["version"], migrated["outfits_owned"], migrated["outfits_worn"]], [SaveSystem.SAVE_VERSION, [], []], "migrated")


func test_trader_always_gives_something() -> void:
	var state: RefCounted = GameState.new(Content.load_all())
	var outfits := 0
	for i in 200:
		var shards: int = state.star_shards
		var gift: Dictionary = state.trader_gift()
		if gift.has("outfit"):
			outfits += 1
		else:
			assert_true(gift["shards"] > 0 and state.star_shards >= shards + gift["shards"], "shards paid")
	assert_eq(outfits, state.outfit_defs.size(), "gives each outfit once, then only shards")


func test_sale_and_new_challenge_rules() -> void:
	var state: RefCounted = GameState.new(Content.load_all())
	var plain: float = state.cost_of("asteroid_miner").to_float()
	state.add_boost("Sale", GameState.GENERATOR_COST, 0.5, 10.0)
	assert_near(state.cost_of("asteroid_miner").to_float(), plain * 0.5, 0.001, "half price")
	state.advance(11.0)
	assert_near(state.cost_of("asteroid_miner").to_float(), plain, 0.001, "sale over")
	state.active_challenge = "greedy_shop"
	assert_near(state.cost_of("asteroid_miner").to_float(), plain * 3.0, 0.001, "three times the price")
	state.achieved_milestones = [state.milestones[0]["id"]]
	var boosted: float = state.generator_multiplier(state.milestones[0]["generator"])
	state.active_challenge = "forgetful"
	assert_true(state.generator_multiplier(state.milestones[0]["generator"]) < boosted, "milestones ignored")


func test_last_page_needs_every_other_page() -> void:
	var state: RefCounted = GameState.new(Content.load_all())
	assert_eq(state.found_notes(), [], "empty at the start")
	state.mark_seen("whale")
	assert_eq(state.found_notes(), ["p_whale"], "an event leaves a page")
	for def in state.companion_defs:
		state.companions[def["id"]] = 1
	for def in state.outfit_defs:
		state.outfits_owned.append(def["id"])
	for def in state.universe_defs:
		state.stats["visited_" + def["id"]] = 1
	for def in state.challenge_defs:
		state.completed_challenges.append(def["id"])
	for def in state.achievements:
		if def["id"] != "whale_song":
			state.achieved_achievements.append(def["id"])
	for event_name in load("res://scenes/main.gd").EVENTS:
		state.mark_seen(event_name)
	assert_true(not state.found_notes().has("the_truth"), "one page missing")
	state.unlock_secret("whale_song")
	assert_eq(state.found_notes().size(), state.note_defs.size(), "all found, so the last page too")
