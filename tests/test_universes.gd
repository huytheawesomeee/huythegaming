extends "res://tests/test_case.gd"
## Universes chosen after a collapse, the relighting sky and the share card's text.

const BigNumber = preload("res://core/big_number.gd")
const Content = preload("res://core/content.gd")
const GameState = preload("res://core/game_state.gd")
const Requests = preload("res://core/requests.gd")
const SaveSystem = preload("res://core/save_system.gd")
const ShareCard = preload("res://scenes/share_card.gd")

const TEST_PATH := "user://test_universes.json"


func _state() -> RefCounted:
	return GameState.new(Content.load_all())


func _collapse(state: RefCounted) -> void:
	state.run_earned = BigNumber.new(state.current_prestige_threshold() * 1.01)
	state.prestige()


func _enter(state: RefCounted, id: String) -> void:
	state.universe_offer = [id]
	assert_true(state.choose_universe(id), "%s chosen" % id)


func test_collapse_offers_three_other_universes() -> void:
	var state := _state()
	assert_eq(state.universe_offer, [], "nothing to choose in a new game")
	_collapse(state)
	assert_eq(state.universe_offer.size(), 3, "three on offer")
	assert_true(not state.choose_universe("nowhere"), "only an offered one can be chosen")
	var picked: String = state.universe_offer[0]
	assert_true(state.choose_universe(picked), "chosen")
	assert_eq(state.universe_offer, [], "offer used up")
	for i in 20:
		_collapse(state)
		assert_true(state.universe == "", "the old rule ends with the collapse")
		assert_true(not state.universe_offer.has(picked), "never the one just left")
		picked = state.universe_offer[1]
		state.choose_universe(picked)


func test_universe_rules() -> void:
	var state := _state()
	var plain_cost: float = state.cost_of("asteroid_miner").to_float()
	var plain_upgrade: float = state.upgrade_cost("sharper_drills").to_float()
	var plain_finale: float = state.upgrade_cost("big_bang").to_float()
	_enter(state, "bargain_nebula")
	assert_near(state.cost_of("asteroid_miner").to_float(), plain_cost * 0.7, 0.001, "generators cheaper")
	assert_near(state.upgrade_cost("sharper_drills").to_float(), plain_upgrade * 1.5, 0.001, "upgrades dearer")
	assert_near(state.upgrade_cost("big_bang").to_float(), plain_finale, 1.0, "the ending costs the same")

	_enter(state, "little_giants")
	assert_near(state.generator_multiplier("asteroid_miner"), 4.0, 0.001, "small kinds stronger")
	assert_near(state.generator_multiplier("quasar_well"), 0.85, 0.001, "big kinds weaker")
	_enter(state, "friendly_cluster")
	state.power_cooldowns = {"bolt": 100.0}
	state.advance(10.0)
	assert_near(state.power_cooldown("bolt"), 80.0, 0.001, "powers recharge twice as fast")
	_enter(state, "quiet_deep")
	assert_near(state.global_multiplier(), 1.4, 0.001, "more production")
	assert_true(not Requests.is_possible(state, {"kind": "stars", "start": 0, "target": 2}), "no star requests without stars")


func test_choice_survives_a_save() -> void:
	var state := _state()
	_collapse(state)
	var offer: Array = state.universe_offer.duplicate()
	SaveSystem.save_game(state, 1.0, TEST_PATH)
	var loaded: RefCounted = SaveSystem.load_game(TEST_PATH, Content.load_all())["state"]
	assert_eq(loaded.universe_offer, offer, "still waiting for a choice")
	loaded.choose_universe(offer[0])
	SaveSystem.save_game(loaded, 1.0, TEST_PATH)
	loaded = SaveSystem.load_game(TEST_PATH, Content.load_all())["state"]
	assert_eq(loaded.universe, offer[0], "universe kept")

	var old: Dictionary = SaveSystem.to_dict(state, 1.0)
	old["version"] = 10
	old.erase("universe")
	old.erase("universe_offer")
	assert_eq(SaveSystem.migrate(old)["universe"], "", "version 10 saves start in the first universe")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_sky_relights_and_never_dims() -> void:
	var state := _state()
	assert_eq(state.relight(), 0.0, "dark at the start")
	var last := 0.0
	for exponent in [1, 3, 6, 9, 12]:
		state.total_earned = BigNumber.new(1.0, exponent)
		assert_true(state.relight() > last, "brighter at 1e%d" % exponent)
		last = state.relight()
	_collapse(state)
	assert_near(state.relight(), last, 0.0001, "a collapse keeps the light")
	state.total_earned = BigNumber.new(1.0, 400)
	assert_near(state.relight(), 0.9, 0.0001, "the rest waits for the Big Bang")
	state.finished = true
	assert_eq(state.relight(), 1.0, "fully lit at the end")


func test_share_card_names_the_rarest_shiny() -> void:
	var state := _state()
	assert_eq(ShareCard.rarest_shiny(state), "", "nothing without friends")
	state.companions = {"bolt": 1, "dot": 1}
	state.companion_variant_ids = {"bolt": ["classic", "rose_gold"], "dot": ["aurora"]}
	assert_eq(ShareCard.rarest_shiny(state), "Aurora Dot", "lowest drop weight wins")


func test_picker_waits_for_the_story() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = TEST_PATH
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main._story_queue.clear()
	_collapse(main.state)
	main._process(0.1)
	assert_true(is_instance_valid(main._story_open), "the collapse chapter opens")
	assert_true(not is_instance_valid(main._picker), "the choice waits for it")
	main._story_queue.clear()
	main._story_open.free()
	main._process(0.1)
	assert_true(is_instance_valid(main._picker), "then the choice opens")
	main._picker.picked.emit(main.state.universe_offer[0])
	assert_true(main.state.universe != "", "and applies")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
