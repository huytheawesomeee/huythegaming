extends "res://tests/test_case.gd"
## Uses a small fixed content set, so these tests do not change when balance changes.

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")


func _content() -> Dictionary:
	return {
		"generators": [
			{"id": "asteroid_miner", "name": "Asteroid Miner", "base_cost": 10, "cost_growth": 1.15, "base_production": 1},
			{"id": "orbital_probe", "name": "Orbital Probe", "base_cost": 150, "cost_growth": 1.15, "base_production": 10},
		],
		"upgrades": [
			{"id": "sharper_drills", "name": "Sharper Drills", "cost": 100, "target": "asteroid_miner", "multiplier": 2},
			{"id": "probe_vectoring", "name": "Probe Vectoring", "cost": 1500, "target": "orbital_probe", "multiplier": 2,
				"requires_generator": "asteroid_miner", "requires_owned": 10},
			{"id": "cosmic_alignment", "name": "Cosmic Alignment", "cost": 500, "target": "all", "multiplier": 1.5},
		],
		"milestones": [
			{"id": "miner_25", "name": "Asteroid Belt", "generator": "asteroid_miner", "owned": 25, "multiplier": 2},
		],
		"config": {"prestige_threshold": 1000.0, "prestige_threshold_growth": 2.0, "dark_matter_bonus": 0.25},
	}


func _new_state() -> RefCounted:
	return GameState.new(_content())


func _set_currency(state: RefCounted, amount: float) -> void:
	state.currency = BigNumber.new(amount)


# --- Generators -------------------------------------------------------------

func test_starts_with_starting_stardust_and_no_generators() -> void:
	var state := _new_state()
	assert_near(state.currency.to_float(), 10.0, 0.0001, "starting stardust")
	assert_eq(state.owned_count("asteroid_miner"), 0, "owned")


func test_new_game_can_buy_first_generator() -> void:
	# Regression: with zero starting stardust the game could never start.
	var state := _new_state()
	assert_eq(state.can_buy("asteroid_miner"), true, "first miner affordable at start")
	assert_eq(state.buy("asteroid_miner"), true, "buy succeeds")
	assert_true(state.production_per_second().to_float() > 0.0, "production starts")


func test_first_cost_is_base_cost() -> void:
	var state := _new_state()
	assert_near(state.cost_of("asteroid_miner").to_float(), 10.0, 0.0001)


func test_cost_scales_with_owned_count() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 10
	# 10 * 1.15^10
	assert_near(state.cost_of("asteroid_miner").to_float(), 40.4556, 0.001)


func test_cannot_buy_without_funds() -> void:
	var state := _new_state()
	_set_currency(state, 0.0)
	assert_eq(state.buy("asteroid_miner"), false, "buy result")
	assert_eq(state.owned_count("asteroid_miner"), 0, "owned unchanged")


func test_buy_spends_cost_and_adds_generator() -> void:
	var state := _new_state()
	_set_currency(state, 25.0)
	assert_eq(state.buy("asteroid_miner"), true, "buy result")
	assert_eq(state.owned_count("asteroid_miner"), 1, "owned")
	assert_near(state.currency.to_float(), 15.0, 0.0001, "currency after spending 10")


func test_buy_unknown_generator_fails() -> void:
	var state := _new_state()
	_set_currency(state, 1000.0)
	assert_eq(state.buy("does_not_exist"), false)


func test_production_scales_with_owned() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 3
	assert_near(state.production_per_second().to_float(), 3.0, 0.0001)


func test_advance_produces_per_second() -> void:
	var state := _new_state()
	_set_currency(state, 0.0)
	state.owned["asteroid_miner"] = 2
	state.advance(1.0)
	assert_near(state.currency.to_float(), 2.0, 0.0001, "two miners for one second")
	assert_near(state.total_earned.to_float(), 2.0, 0.0001, "total earned")
	assert_near(state.run_earned.to_float(), 2.0, 0.0001, "run earned")


func test_advance_is_independent_of_frame_size() -> void:
	var one_big_step := _new_state()
	one_big_step.owned["asteroid_miner"] = 1
	one_big_step.advance(2.0)

	var many_small_steps := _new_state()
	many_small_steps.owned["asteroid_miner"] = 1
	for i in 200:
		many_small_steps.advance(0.01)

	assert_near(many_small_steps.currency.to_float(), one_big_step.currency.to_float(), 0.0001)


func test_long_frame_matches_many_short_frames() -> void:
	var long_frame := _new_state()
	long_frame.owned["asteroid_miner"] = 3
	long_frame.advance(3600.0)

	var short_frames := _new_state()
	short_frames.owned["asteroid_miner"] = 3
	for i in 36000:
		short_frames.advance(0.1)

	assert_near(long_frame.currency.to_float(), short_frames.currency.to_float(), 0.5, "same stardust")
	assert_near(long_frame.currency.to_float(), 10.0 + 3.0 * 3600.0, 0.5, "an hour of three miners")


func test_offline_progress_adds_production_for_elapsed_time() -> void:
	var state := _new_state()
	_set_currency(state, 0.0)
	state.owned["asteroid_miner"] = 5
	var gained = state.apply_offline_progress(100.0)
	assert_near(gained.to_float(), 500.0, 0.001, "gained")
	assert_near(state.currency.to_float(), 500.0, 0.001, "currency")


func test_offline_progress_is_capped() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 1
	var gained = state.apply_offline_progress(1_000_000.0)
	assert_near(gained.to_float(), GameState.MAX_OFFLINE_SECONDS, 0.5, "capped at the maximum")


func test_offline_progress_ignores_negative_time() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 1
	assert_true(state.apply_offline_progress(-50.0).is_zero(), "negative elapsed gives nothing")


# --- Bulk buying ------------------------------------------------------------

func test_bulk_cost_of_one_is_next_cost() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 7
	assert_near(state.bulk_cost("asteroid_miner", 1).to_float(), state.cost_of("asteroid_miner").to_float(), 0.0001)


func test_bulk_cost_matches_buying_one_at_a_time() -> void:
	var single := _new_state()
	_set_currency(single, 1e6)
	for i in 10:
		single.buy("asteroid_miner")
	var spent_singly: float = 1e6 - single.currency.to_float()

	var bulk := _new_state()
	assert_near(bulk.bulk_cost("asteroid_miner", 10).to_float(), spent_singly, 0.01)


func test_buy_many_spends_and_adds() -> void:
	var state := _new_state()
	_set_currency(state, 1000.0)
	var cost: float = state.bulk_cost("asteroid_miner", 10).to_float()
	assert_eq(state.buy_many("asteroid_miner", 10), true, "buy result")
	assert_eq(state.owned_count("asteroid_miner"), 10, "owned")
	assert_near(state.currency.to_float(), 1000.0 - cost, 0.01, "currency")


func test_buy_many_refuses_when_short() -> void:
	var state := _new_state()
	_set_currency(state, 100.0)
	assert_eq(state.buy_many("asteroid_miner", 10), false, "203 needed, 100 held")
	assert_eq(state.owned_count("asteroid_miner"), 0, "nothing bought")


func test_max_affordable_is_exact() -> void:
	var state := _new_state()
	for amount in [9.0, 10.0, 100.0, 12345.0, 1e9]:
		_set_currency(state, amount)
		var count: int = state.max_affordable("asteroid_miner")
		if count > 0:
			assert_true(state.currency.cmp(state.bulk_cost("asteroid_miner", count)) >= 0, "can afford %d with %s" % [count, amount])
		assert_true(state.currency.cmp(state.bulk_cost("asteroid_miner", count + 1)) < 0, "cannot afford %d with %s" % [count + 1, amount])
	_set_currency(state, 9.0)
	assert_eq(state.max_affordable("asteroid_miner"), 0, "zero when short of one")


func test_max_affordable_handles_huge_balances() -> void:
	var state := _new_state()
	state.currency = BigNumber.new(1.0, 3000)
	var count: int = state.max_affordable("asteroid_miner")
	assert_true(count > 40000 and count <= GameState.MAX_BULK, "finite and bounded: %d" % count)


func test_bulk_buy_crosses_milestone() -> void:
	var state := _new_state()
	_set_currency(state, 1e6)
	state.buy_many("asteroid_miner", 30)
	assert_eq(state.is_milestone_achieved("miner_25"), true, "milestone reached by one bulk buy")


# --- Upgrades ---------------------------------------------------------------

func test_upgrade_doubles_target_production() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 1
	_set_currency(state, 100.0)
	assert_eq(state.buy_upgrade("sharper_drills"), true, "buy result")
	assert_near(state.production_per_second().to_float(), 2.0, 0.0001)


func test_upgrade_costs_currency_and_only_buys_once() -> void:
	var state := _new_state()
	_set_currency(state, 300.0)
	state.buy_upgrade("sharper_drills")
	assert_near(state.currency.to_float(), 200.0, 0.0001, "cost deducted")
	assert_eq(state.buy_upgrade("sharper_drills"), false, "second purchase refused")
	assert_near(state.currency.to_float(), 200.0, 0.0001, "no double charge")


func test_upgrade_locked_until_requirement_met() -> void:
	var state := _new_state()
	_set_currency(state, 1e6)
	assert_eq(state.is_upgrade_unlocked("probe_vectoring"), false, "locked with no miners")
	assert_eq(state.buy_upgrade("probe_vectoring"), false, "cannot buy while locked")


func test_upgrade_unlocks_when_requirement_met() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 10
	_set_currency(state, 1e6)
	assert_eq(state.is_upgrade_unlocked("probe_vectoring"), true, "unlocked at 10 miners")
	assert_eq(state.buy_upgrade("probe_vectoring"), true, "buy succeeds")


func test_all_target_upgrade_affects_every_generator() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 1
	state.owned["orbital_probe"] = 1
	assert_near(state.production_per_second().to_float(), 11.0, 0.0001, "before")
	_set_currency(state, 500.0)
	state.buy_upgrade("cosmic_alignment")
	assert_near(state.production_per_second().to_float(), 16.5, 0.0001, "after 1.5x")


# --- Milestones -------------------------------------------------------------

func test_milestone_triggers_at_threshold() -> void:
	var state := _new_state()
	_set_currency(state, 1e6)
	for i in 24:
		state.buy("asteroid_miner")
	assert_eq(state.is_milestone_achieved("miner_25"), false, "not yet at 24")
	state.buy("asteroid_miner")
	assert_eq(state.is_milestone_achieved("miner_25"), true, "achieved at 25")


func test_milestone_reported_once() -> void:
	var state := _new_state()
	_set_currency(state, 1e6)
	for i in 25:
		state.buy("asteroid_miner")
	assert_eq(state.take_new_milestones(), ["miner_25"], "first call reports it")
	assert_eq(state.take_new_milestones(), [], "second call is empty")


func test_milestone_doubles_generator_production() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 25
	var before: float = state.production_per_second().to_float()
	state.achieved_milestones.append("miner_25")
	assert_near(state.production_per_second().to_float(), before * 2.0, 0.001)


# --- Prestige ---------------------------------------------------------------

func test_prestige_gain_follows_square_root_thresholds() -> void:
	var state := _new_state()
	state.run_earned = BigNumber.new(500.0)
	assert_near(state.prestige_gain(), 0.0, 0.0001, "below threshold")
	state.run_earned = BigNumber.new(1000.0)
	assert_near(state.prestige_gain(), 1.0, 0.0001, "at threshold")
	state.run_earned = BigNumber.new(3999.0)
	assert_near(state.prestige_gain(), 1.0, 0.0001, "just under 4x")
	state.run_earned = BigNumber.new(4000.0)
	assert_near(state.prestige_gain(), 2.0, 0.0001, "4x threshold")


func test_threshold_grows_with_each_collapse() -> void:
	var state := _new_state()
	# Test content uses growth 2 (see _content config check below), so the second
	# collapse needs 2000 instead of 1000.
	state.prestige_count = 1
	state.run_earned = BigNumber.new(1000.0)
	assert_near(state.current_prestige_threshold(), 2000.0, 0.001, "threshold doubles")
	assert_eq(state.can_prestige(), false, "1000 is not enough after one collapse")
	state.run_earned = BigNumber.new(2000.0)
	assert_eq(state.can_prestige(), true, "2000 is enough")


func test_next_dark_matter_target() -> void:
	var state := _new_state()
	state.run_earned = BigNumber.new(500.0)
	assert_near(state.next_dark_matter_target().to_float(), 1000.0, 0.001, "first Dark Matter at the threshold")
	state.run_earned = BigNumber.new(1500.0)
	assert_near(state.next_dark_matter_target().to_float(), 4000.0, 0.001, "second at 4x")


func test_cannot_prestige_below_threshold() -> void:
	var state := _new_state()
	state.run_earned = BigNumber.new(999.0)
	assert_eq(state.can_prestige(), false)
	assert_eq(state.prestige(), 0.0, "no gain")
	assert_eq(state.prestige_count, 0, "count unchanged")


func test_prestige_resets_run_and_keeps_dark_matter() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 30
	state.purchased_upgrades.append("sharper_drills")
	state.achieved_milestones.append("miner_25")
	state.run_earned = BigNumber.new(4000.0)
	_set_currency(state, 50.0)

	var gain: float = state.prestige()
	assert_near(gain, 2.0, 0.0001, "gain")
	assert_near(state.dark_matter, 2.0, 0.0001, "dark matter")
	assert_eq(state.prestige_count, 1, "collapse count")
	assert_near(state.currency.to_float(), 10.0, 0.0001, "currency back to starting stardust")
	assert_true(state.run_earned.is_zero(), "run reset")
	assert_eq(state.owned_count("asteroid_miner"), 0, "generators reset")
	assert_eq(state.purchased_upgrades.size(), 0, "upgrades reset")
	assert_eq(state.achieved_milestones, ["miner_25"], "milestones kept")


func test_total_earned_survives_prestige() -> void:
	var state := _new_state()
	state.total_earned = BigNumber.new(9000.0)
	state.run_earned = BigNumber.new(1000.0)
	state.prestige()
	assert_near(state.total_earned.to_float(), 9000.0, 0.001)


func test_dark_matter_boosts_production() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 4
	var before: float = state.production_per_second().to_float()
	state.dark_matter = 4.0
	# 1 + 0.25 * 4 = 2
	assert_near(state.production_per_second().to_float(), before * 2.0, 0.001)
