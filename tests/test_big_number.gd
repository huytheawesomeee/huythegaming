extends "res://tests/test_case.gd"

const BigNumber = preload("res://core/big_number.gd")


func test_normalizes_mantissa_into_one_to_ten() -> void:
	var n = BigNumber.new(1234.0)
	assert_near(n.mantissa, 1.234, 0.000001, "mantissa")
	assert_eq(n.exponent, 3, "exponent")


func test_normalizes_small_values() -> void:
	var n = BigNumber.new(0.05)
	assert_near(n.mantissa, 5.0, 0.000001, "mantissa")
	assert_eq(n.exponent, -2, "exponent")


func test_zero_and_negative_become_zero() -> void:
	assert_true(BigNumber.new(0.0).is_zero(), "zero")
	assert_true(BigNumber.new(-5.0).is_zero(), "negative input clamps to zero")


func test_add_same_magnitude() -> void:
	var sum = BigNumber.new(2.0).add(BigNumber.new(3.0))
	assert_near(sum.to_float(), 5.0, 0.000001)


func test_add_carries_into_next_exponent() -> void:
	var sum = BigNumber.new(9.0).add(BigNumber.new(9.0))
	assert_near(sum.to_float(), 18.0, 0.000001)
	assert_eq(sum.exponent, 1, "carry")


func test_add_ignores_negligible_operand() -> void:
	var big = BigNumber.new(1e20)
	var sum = big.add(BigNumber.new(1.0))
	assert_eq(sum.cmp(big), 0, "1 added to 1e20 is lost to precision")


func test_sub_returns_difference() -> void:
	var diff = BigNumber.new(1500.0).sub(BigNumber.new(500.0))
	assert_near(diff.to_float(), 1000.0, 0.001)


func test_sub_clamps_negative_to_zero() -> void:
	var diff = BigNumber.new(5.0).sub(BigNumber.new(10.0))
	assert_true(diff.is_zero(), "subtraction below zero gives zero")


func test_mul_and_mul_float() -> void:
	var product = BigNumber.new(2e5).mul(BigNumber.new(3e4))
	assert_near(product.to_float(), 6e9, 1.0)
	assert_near(BigNumber.new(4.0).mul_float(2.5).to_float(), 10.0, 0.0001)


func test_cmp_orders_values() -> void:
	assert_eq(BigNumber.new(1.0).cmp(BigNumber.new(2.0)), -1, "1 < 2")
	assert_eq(BigNumber.new(1e10).cmp(BigNumber.new(9.0)), 1, "exponent decides")
	assert_eq(BigNumber.new(7.0).cmp(BigNumber.new(7.0)), 0, "equal")
	assert_eq(BigNumber.new(0.0).cmp(BigNumber.new(0.5)), -1, "zero is least")


func test_display_small_values() -> void:
	assert_eq(BigNumber.new(0.0).to_display_string(), "0")
	assert_eq(BigNumber.new(999.0).to_display_string(), "999")
	assert_eq(BigNumber.new(0.5).to_display_string(), "0.50")
	assert_eq(BigNumber.new(11.5).to_display_string(), "11.5", "one decimal under 100")
	assert_eq(BigNumber.new(11.96).to_display_string(), "11.9", "floored, never rounded up")
	assert_eq(BigNumber.new(12.0).to_display_string(), "12", "whole numbers stay whole")
	assert_eq(BigNumber.new(150.7).to_display_string(), "150", "integers from 100")


func test_display_suffixes() -> void:
	assert_eq(BigNumber.new(1234.0).to_display_string(), "1.23K")
	assert_eq(BigNumber.new(4.5e6).to_display_string(), "4.50M")
	assert_eq(BigNumber.new(9.99e8).to_display_string(), "999.00M")


func test_display_scientific_beyond_suffixes() -> void:
	assert_eq(BigNumber.new(1e36).to_display_string(), "1.00e36")


func test_dict_round_trip() -> void:
	var original = BigNumber.new(7.25e12)
	var data: Dictionary = original.to_dict()
	var copy = BigNumber.new(float(data["m"]), int(data["e"]))
	assert_eq(copy.cmp(original), 0, "round trip keeps the value")


func test_log10_value() -> void:
	assert_near(BigNumber.new(1000.0).log10_value(), 3.0, 0.000001, "1e3")
	assert_near(BigNumber.new(2.5e40).log10_value(), 40.39794, 0.00001, "beyond float range")
	assert_true(BigNumber.new(0.0).log10_value() == -INF, "zero is -INF")
