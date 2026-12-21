extends "res://tests/test_case.gd"
## Achievement unlocking. Uses a small fixed content set.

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
		"milestones": [
			{"id": "miner_25", "name": "Asteroid Belt", "generator": "asteroid_miner", "owned": 25, "multiplier": 2},
		],
		"achievements": [
			{"id": "first", "name": "First", "type": "owned", "generator": "asteroid_miner", "amount": 1},
			{"id": "earn_1k", "name": "1K", "type": "total_earned", "amount": 1000},
			{"id": "upgrade_1", "name": "Upgrade", "type": "upgrades_bought", "amount": 1},
			{"id": "milestone_1", "name": "Milestone", "type": "milestones", "amount": 1},
			{"id": "collapse_1", "name": "Collapse", "type": "collapses", "amount": 1},
			{"id": "dm_2", "name": "DM", "type": "dark_matter", "amount": 2},
		],
		"config": {"prestige_threshold": 1000.0, "prestige_threshold_growth": 2.0, "dark_matter_bonus": 0.25},
	}


func test_nothing_unlocked_at_start() -> void:
	var state: RefCounted = GameState.new(_content())
	state.check_achievements()
	assert_eq(state.achieved_achievements, [], "no achievements")


func test_owned_unlocks_on_purchase_and_is_reported_once() -> void:
	var state: RefCounted = GameState.new(_content())
	state.buy("asteroid_miner")
	assert_true(state.is_achievement_unlocked("first"), "first generator")
	assert_eq(state.take_new_achievements(), ["first"], "reported")
	assert_eq(state.take_new_achievements(), [], "reported only once")


func test_total_earned_unlocks_during_advance() -> void:
	var state: RefCounted = GameState.new(_content())
	state.owned["asteroid_miner"] = 100
	state.advance(9.0)
	assert_true(not state.is_achievement_unlocked("earn_1k"), "900 earned is short")
	state.advance(1.0)
	assert_true(state.is_achievement_unlocked("earn_1k"), "1000 earned")


func test_total_earned_works_beyond_float_range() -> void:
	var state: RefCounted = GameState.new(_content())
	state.total_earned = BigNumber.new(1.0, 400)
	state.check_achievements()
	assert_true(state.is_achievement_unlocked("earn_1k"), "huge totals still compare")


func test_upgrade_and_milestone_types() -> void:
	var state: RefCounted = GameState.new(_content())
	state.currency = BigNumber.new(1e6)
	state.buy_upgrade("sharper_drills")
	assert_true(state.is_achievement_unlocked("upgrade_1"), "upgrade bought")
	state.buy_many("asteroid_miner", 25)
	assert_true(state.is_achievement_unlocked("milestone_1"), "milestone reached")


func test_collapse_and_dark_matter_types_survive_prestige() -> void:
	var state: RefCounted = GameState.new(_content())
	state.run_earned = BigNumber.new(4000.0)
	state.prestige()
	assert_true(state.is_achievement_unlocked("collapse_1"), "collapsed")
	assert_true(state.is_achievement_unlocked("dm_2"), "2 dark matter")
	assert_true(state.is_achievement_unlocked("first") == false, "unrelated stays locked")
	state.buy("asteroid_miner")
	state.run_earned = BigNumber.new(4000.0 * 2.0)
	state.prestige()
	assert_eq(state.achieved_achievements.count("collapse_1"), 1, "kept, not duplicated")
	assert_true(state.is_achievement_unlocked("first"), "achievements are permanent")


func test_secrets_unlock_only_through_unlock_secret() -> void:
	var content := _content()
	content["achievements"].append({"id": "gentle_please", "name": "Gentle", "type": "secret", "amount": 1, "secret": true})
	var state: RefCounted = GameState.new(content)
	state.check_achievements()
	assert_true(not state.is_achievement_unlocked("gentle_please"), "never unlocks by itself")
	assert_true(state.unlock_secret("gentle_please"), "unlocks once")
	assert_true(not state.unlock_secret("gentle_please"), "not twice")
	assert_true(state.take_new_achievements().has("gentle_please"), "announced")
	assert_true(not state.unlock_secret("first_light"), "only secret types")
