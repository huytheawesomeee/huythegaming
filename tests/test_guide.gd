extends "res://tests/test_case.gd"
## The step-by-step guide. Uses the real content, since the steps name real generators.

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")
const Content = preload("res://core/content.gd")
const Guide = preload("res://core/guide.gd")

var _content: Dictionary = Content.load_all()


func _state() -> RefCounted:
	return GameState.new(_content)


func test_starts_on_the_first_step() -> void:
	var state := _state()
	assert_eq(Guide.current_id(state), "buy_miner", "first step")
	assert_true(not Guide.current_text(state).is_empty(), "has text")


func test_each_early_step_completes_from_play() -> void:
	var state := _state()
	state.buy("asteroid_miner")
	assert_eq(Guide.current_id(state), "ten_miners", "after the first miner")
	state.currency = BigNumber.new(1e6)
	state.buy_many("asteroid_miner", 9)
	assert_eq(Guide.current_id(state), "first_upgrade", "after ten miners")
	state.buy_upgrade("sharper_drills")
	assert_eq(Guide.current_id(state), "probe", "after an upgrade")
	state.buy("orbital_probe")
	assert_eq(Guide.current_id(state), "milestone", "after a probe")


func test_old_progress_skips_several_steps() -> void:
	var state := _state()
	state.prestige_count = 2
	state.achieved_milestones.append("asteroid_miner_25")
	state.owned["asteroid_miner"] = 30
	state.owned["orbital_probe"] = 1
	state.purchased_upgrades.append("sharper_drills")
	state.check_achievements()
	assert_eq(Guide.current_id(state), "perk", "skips to the first step not done")


func test_never_goes_back_after_a_collapse() -> void:
	var state := _state()
	state.buy("asteroid_miner")
	state.dark_matter = 0.0
	state.run_earned = BigNumber.new(state.current_prestige_threshold())
	state.prestige()
	assert_true(state.guide_step >= 1, "owning no miner after a collapse does not reset the guide")


func test_hide_ends_the_guide() -> void:
	var state := _state()
	state.hide_guide()
	assert_eq(Guide.current_text(state), "", "no hint")
	state.check_achievements()
	assert_eq(Guide.current_text(state), "", "stays hidden")
