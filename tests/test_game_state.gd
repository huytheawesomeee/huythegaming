extends "res://tests/test_case.gd"

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")

const MINER := {
	"id": "asteroid_miner",
	"name": "Asteroid Miner",
	"base_cost": 10,
	"cost_growth": 1.15,
	"base_production": 1,
}


func _new_state() -> RefCounted:
	return GameState.new([MINER])


func _currency(state: RefCounted, amount: float) -> void:
	state.currency = BigNumber.new(amount)


func test_starts_with_zero_currency_and_no_generators() -> void:
	var state := _new_state()
	assert_true(state.currency.is_zero(), "currency")
	assert_eq(state.owned_count("asteroid_miner"), 0, "owned")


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
	assert_eq(state.buy("asteroid_miner"), false, "buy result")
	assert_eq(state.owned_count("asteroid_miner"), 0, "owned unchanged")


func test_buy_spends_cost_and_adds_generator() -> void:
	var state := _new_state()
	_currency(state, 25.0)
	assert_eq(state.buy("asteroid_miner"), true, "buy result")
	assert_eq(state.owned_count("asteroid_miner"), 1, "owned")
	assert_near(state.currency.to_float(), 15.0, 0.0001, "currency after spending 10")


func test_buy_unknown_generator_fails() -> void:
	var state := _new_state()
	_currency(state, 1000.0)
	assert_eq(state.buy("does_not_exist"), false)


func test_production_scales_with_owned() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 3
	assert_near(state.production_per_second().to_float(), 3.0, 0.0001)


func test_advance_produces_per_second() -> void:
	var state := _new_state()
	state.owned["asteroid_miner"] = 2
	state.advance(1.0)
	assert_near(state.currency.to_float(), 2.0, 0.0001, "two miners for one second")
	assert_near(state.total_earned.to_float(), 2.0, 0.0001, "total earned")


func test_advance_is_independent_of_frame_size() -> void:
	var one_big_step := _new_state()
	one_big_step.owned["asteroid_miner"] = 1
	one_big_step.advance(2.0)

	var many_small_steps := _new_state()
	many_small_steps.owned["asteroid_miner"] = 1
	for i in 200:
		many_small_steps.advance(0.01)

	assert_near(many_small_steps.currency.to_float(), one_big_step.currency.to_float(), 0.0001)


func test_offline_progress_adds_production_for_elapsed_time() -> void:
	var state := _new_state()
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
