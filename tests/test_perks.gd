extends "res://tests/test_case.gd"
## Dark Matter perks. Uses a small fixed content set.

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")


func _content() -> Dictionary:
	return {
		"generators": [
			{"id": "asteroid_miner", "name": "Asteroid Miner", "base_cost": 10, "cost_growth": 1.15, "base_production": 1},
		],
		"upgrades": [
			{"id": "sharper_drills", "name": "Sharper Drills", "cost": 100, "target": "asteroid_miner", "multiplier": 2},
		],
		"milestones": [],
		"perks": [
			{"id": "seed", "name": "Seed", "cost": 1, "effect": "starting_stardust", "value": 1000},
			{"id": "sleep", "name": "Sleep", "cost": 2, "effect": "offline_hours", "value": 8},
			{"id": "gravity", "name": "Gravity", "cost": 3, "effect": "generator_cost", "value": 0.9},
			{"id": "insight", "name": "Insight", "cost": 4, "effect": "upgrade_cost", "value": 0.75},
			{"id": "dense", "name": "Dense", "cost": 6, "effect": "dark_matter_bonus", "value": 0.1},
		],
		"config": {"prestige_threshold": 1000.0, "prestige_threshold_growth": 2.0,
			"dark_matter_bonus": 0.25, "starting_stardust": 10},
	}


func _state_with_dark_matter(amount: float) -> RefCounted:
	var state: RefCounted = GameState.new(_content())
	state.dark_matter = amount
	return state


func test_buying_spends_available_but_keeps_the_bonus() -> void:
	var state := _state_with_dark_matter(4.0)
	var before: float = state.global_multiplier()
	assert_true(state.buy_perk("gravity"), "affordable")
	assert_near(state.available_dark_matter(), 1.0, 0.0001, "3 spent")
	assert_near(state.global_multiplier(), before, 0.0001, "production bonus unchanged")


func test_cannot_buy_twice_or_without_funds() -> void:
	var state := _state_with_dark_matter(3.0)
	assert_true(not state.buy_perk("insight"), "4 costs more than 3")
	assert_true(state.buy_perk("seed"), "1 is affordable")
	assert_true(not state.buy_perk("seed"), "one-time")
	assert_true(not state.buy_perk("unknown"), "unknown perk")
	assert_near(state.available_dark_matter(), 2.0, 0.0001, "only one purchase charged")


func test_stellar_seed_applies_now_and_after_collapse() -> void:
	var state := _state_with_dark_matter(1.0)
	state.buy_perk("seed")
	assert_near(state.currency.to_float(), 1010.0, 0.001, "added at once")
	state.run_earned = BigNumber.new(1000.0)
	state.prestige()
	assert_near(state.currency.to_float(), 1010.0, 0.001, "new run starts with it")
	assert_true(state.is_perk_purchased("seed"), "perks survive collapse")


func test_long_sleep_raises_offline_cap() -> void:
	var state := _state_with_dark_matter(2.0)
	state.owned["asteroid_miner"] = 1
	state.buy_perk("sleep")
	var gained: RefCounted = state.apply_offline_progress(100.0 * 3600.0)
	# 1/s base, x1.5 from 2 Dark Matter.
	assert_near(gained.to_float(), 16.0 * 3600.0 * 1.5, 0.5, "capped at 16 hours")


func test_cost_discounts() -> void:
	var state := _state_with_dark_matter(7.0)
	state.buy_perk("gravity")
	state.buy_perk("insight")
	assert_near(state.cost_of("asteroid_miner").to_float(), 9.0, 0.0001, "generators 10% off")
	assert_near(state.bulk_cost("asteroid_miner", 2).to_float(), 9.0 + 9.0 * 1.15, 0.0001, "bulk too")
	assert_near(state.upgrade_cost("sharper_drills").to_float(), 75.0, 0.0001, "upgrades 25% off")


func test_dense_matter_adds_per_dark_matter() -> void:
	var state := _state_with_dark_matter(10.0)
	assert_near(state.global_multiplier(), 3.5, 0.0001, "10 x 25%")
	state.buy_perk("dense")
	assert_near(state.global_multiplier(), 4.5, 0.0001, "10 x 35%")
