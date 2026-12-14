extends "res://tests/test_case.gd"
## Upgrade types and requirements. Uses a small fixed content set.

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")


func _content() -> Dictionary:
	return {
		"generators": [
			{"id": "a", "name": "A", "base_cost": 10, "cost_growth": 1.15, "base_production": 1},
			{"id": "b", "name": "B", "base_cost": 100, "cost_growth": 1.15, "base_production": 10},
			{"id": "c", "name": "C", "base_cost": 1000, "cost_growth": 1.15, "base_production": 100},
		],
		"upgrades": [
			{"id": "a_tier", "name": "A Tier", "cost": 500, "target": "a", "multiplier": 2,
				"requires_generator": "a", "requires_owned": 10},
			{"id": "a_to_b", "name": "Link", "type": "synergy", "cost": 50, "target": "b", "source": "a",
				"bonus_per_source": 0.01, "requires_generator": "b", "requires_owned": 5, "requires_source_owned": 20},
			{"id": "global_2", "name": "Global", "cost": 100, "target": "all", "multiplier": 1.5,
				"requires_types_owned": 2},
			{"id": "finale", "name": "Finale", "type": "finale", "cost": 1000,
				"requires_generator": "c", "requires_owned": 2},
		],
		"milestones": [],
		"achievements": [
			{"id": "done", "name": "Done", "type": "finished", "amount": 1},
		],
		"config": {"prestige_threshold": 1000.0, "dark_matter_bonus": 0.25},
	}


func _state() -> RefCounted:
	return GameState.new(_content())


func test_types_owned_requirement() -> void:
	var state := _state()
	state.owned["a"] = 3
	assert_eq(state.types_owned(), 1, "one type")
	assert_true(not state.is_upgrade_unlocked("global_2"), "needs two types")
	state.owned["c"] = 1
	assert_true(state.is_upgrade_unlocked("global_2"), "two types owned")


func test_synergy_needs_both_generators() -> void:
	var state := _state()
	state.owned["b"] = 5
	state.owned["a"] = 19
	assert_true(not state.is_upgrade_unlocked("a_to_b"), "source short")
	state.owned["a"] = 20
	assert_true(state.is_upgrade_unlocked("a_to_b"), "both met")


func test_synergy_adds_per_source_owned() -> void:
	var state := _state()
	state.owned["a"] = 40
	state.owned["b"] = 5
	state.purchased_upgrades.append("a_to_b")
	assert_near(state.generator_multiplier("b"), 1.4, 0.0001, "+1% x 40")
	assert_near(state.generator_multiplier("a"), 1.0, 0.0001, "source unchanged")
	state.owned["a"] = 100
	assert_near(state.generator_multiplier("b"), 2.0, 0.0001, "grows with the source")


func test_buyable_upgrades_are_unlocked_and_sorted_by_cost() -> void:
	var state := _state()
	state.owned["a"] = 20
	state.owned["b"] = 5
	assert_eq(state.buyable_upgrades(), ["a_to_b", "global_2", "a_tier"], "cheapest first, locked left out")
	state.purchased_upgrades.append("global_2")
	assert_eq(state.buyable_upgrades(), ["a_to_b", "a_tier"], "bought left out")


func test_buy_all_affordable_never_overspends() -> void:
	var state := _state()
	state.owned["a"] = 20
	state.owned["b"] = 5
	state.currency = BigNumber.new(200.0)
	assert_eq(state.buy_all_affordable_upgrades(), 2, "50 + 100 fit, 500 does not")
	assert_near(state.currency.to_float(), 50.0, 0.0001, "change left")
	assert_true(not state.is_upgrade_purchased("a_tier"), "too expensive")


func test_finale_ends_the_game_once() -> void:
	var state := _state()
	state.owned["c"] = 2
	state.currency = BigNumber.new(5000.0)
	assert_true(state.buy_upgrade("finale"), "affordable")
	assert_true(state.finished, "game finished")
	assert_true(state.is_achievement_unlocked("done"), "achievement unlocked")
	state.run_earned = BigNumber.new(1000.0)
	state.prestige()
	state.owned["c"] = 2
	assert_true(state.is_upgrade_purchased("finale"), "stays bought after a collapse")
	assert_true(not state.buyable_upgrades().has("finale"), "not offered again")


func test_buy_all_skips_the_finale() -> void:
	var state := _state()
	state.owned["c"] = 2
	state.currency = BigNumber.new(1e6)
	state.buy_all_affordable_upgrades()
	assert_true(not state.finished, "the ending needs its own click")


func test_finale_does_not_change_production() -> void:
	var state := _state()
	state.owned["c"] = 2
	state.currency = BigNumber.new(5000.0)
	var before: float = state.production_per_second().to_float()
	state.buy_upgrade("finale")
	assert_near(state.production_per_second().to_float(), before, 0.0001, "no multiplier")


func test_play_time_counts_only_advance() -> void:
	var state := _state()
	state.advance(2.5)
	state.apply_offline_progress(3600.0)
	assert_near(state.play_seconds, 2.5, 0.0001, "offline time not counted")
