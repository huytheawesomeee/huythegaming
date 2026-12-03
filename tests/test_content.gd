extends "res://tests/test_case.gd"
## Checks the real data files for broken references and invalid values.

const Content = preload("res://core/content.gd")

var _content: Dictionary = Content.load_all()


func _ids(defs: Array) -> Array:
	var ids: Array = []
	for def in defs:
		ids.append(def["id"])
	return ids


func _has_generator(id: String) -> bool:
	for def in _content["generators"]:
		if def["id"] == id:
			return true
	return false


func test_all_files_load() -> void:
	assert_eq(_content["generators"].size(), 10, "10 generators")
	assert_true(_content["upgrades"].size() > 0, "upgrades present")
	assert_true(_content["milestones"].size() > 0, "milestones present")
	assert_true(_content["config"].has("prestige_threshold"), "config present")


func test_generator_ids_are_unique_and_values_valid() -> void:
	var ids := _ids(_content["generators"])
	for id in ids:
		assert_eq(ids.count(id), 1, "unique id %s" % id)
	for def in _content["generators"]:
		assert_true(float(def["base_cost"]) > 0.0, "%s base_cost > 0" % def["id"])
		assert_true(float(def["base_production"]) > 0.0, "%s base_production > 0" % def["id"])
		assert_true(float(def["cost_growth"]) > 1.0, "%s cost_growth > 1" % def["id"])


func test_generator_costs_increase_down_the_list() -> void:
	var previous := 0.0
	for def in _content["generators"]:
		var cost := float(def["base_cost"])
		assert_true(cost > previous, "%s costs more than the one before" % def["id"])
		previous = cost


func test_upgrade_targets_and_requirements_exist() -> void:
	var ids := _ids(_content["upgrades"])
	for id in ids:
		assert_eq(ids.count(id), 1, "unique upgrade id %s" % id)
	for def in _content["upgrades"]:
		var target: String = def["target"]
		assert_true(target == "all" or _has_generator(target), "%s target exists" % def["id"])
		assert_true(float(def["multiplier"]) > 1.0, "%s multiplier > 1" % def["id"])
		assert_true(float(def["cost"]) > 0.0, "%s cost > 0" % def["id"])
		if def.has("requires_generator"):
			assert_true(_has_generator(def["requires_generator"]), "%s requirement exists" % def["id"])
			assert_true(int(def["requires_owned"]) > 0, "%s requirement count > 0" % def["id"])


func test_milestones_reference_real_generators() -> void:
	var ids := _ids(_content["milestones"])
	for id in ids:
		assert_eq(ids.count(id), 1, "unique milestone id %s" % id)
	for def in _content["milestones"]:
		assert_true(_has_generator(def["generator"]), "%s generator exists" % def["id"])
		assert_true(int(def["owned"]) > 0, "%s threshold > 0" % def["id"])
		assert_true(float(def["multiplier"]) > 1.0, "%s multiplier > 1" % def["id"])


func test_config_values_are_sane() -> void:
	var config: Dictionary = _content["config"]
	assert_true(float(config["prestige_threshold"]) > 0.0, "threshold > 0")
	assert_true(float(config["dark_matter_bonus"]) > 0.0, "dark matter bonus > 0")


func test_starting_stardust_buys_first_generator() -> void:
	# Otherwise a new game (or a new run after prestige) can never start producing.
	var config: Dictionary = _content["config"]
	var first: Dictionary = _content["generators"][0]
	assert_true(float(config["starting_stardust"]) >= float(first["base_cost"]),
		"starting stardust covers the first generator")
