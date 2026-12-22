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
	assert_true(_content["achievements"].size() > 0, "achievements present")
	assert_true(_content["config"].has("prestige_threshold"), "config present")


func test_generator_ids_are_unique_and_values_valid() -> void:
	var ids := _ids(_content["generators"])
	for id in ids:
		assert_eq(ids.count(id), 1, "unique id %s" % id)
	for def in _content["generators"]:
		assert_true(float(def["base_cost"]) > 0.0, "%s base_cost > 0" % def["id"])
		assert_true(float(def["base_production"]) > 0.0, "%s base_production > 0" % def["id"])
		assert_true(float(def["cost_growth"]) > 1.0, "%s cost_growth > 1" % def["id"])
		assert_true(str(def.get("description", "")) != "", "%s has a description" % def["id"])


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
	var types := ["multiplier", "synergy", "finale"]
	for def in _content["upgrades"]:
		var kind: String = def.get("type", "multiplier")
		assert_true(types.has(kind), "%s has a known type" % def["id"])
		assert_true(float(def["cost"]) > 0.0, "%s cost > 0" % def["id"])
		if def.has("requires_generator"):
			assert_true(_has_generator(def["requires_generator"]), "%s requirement exists" % def["id"])
			assert_true(int(def["requires_owned"]) > 0, "%s requirement count > 0" % def["id"])
		if kind == "finale":
			continue
		var target: String = def["target"]
		assert_true(target == "all" or _has_generator(target), "%s target exists" % def["id"])
		if kind == "synergy":
			assert_true(_has_generator(def["source"]), "%s source exists" % def["id"])
			assert_true(def["source"] != target, "%s source differs from target" % def["id"])
			assert_true(float(def["bonus_per_source"]) > 0.0, "%s bonus > 0" % def["id"])
		else:
			assert_true(float(def["multiplier"]) > 1.0, "%s multiplier > 1" % def["id"])
		if def.has("requires_types_owned"):
			var kinds := int(def["requires_types_owned"])
			assert_true(kinds >= 1 and kinds <= _content["generators"].size(), "%s types requirement reachable" % def["id"])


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


func test_achievements_are_valid_and_reachable() -> void:
	var ids := _ids(_content["achievements"])
	var types := ["total_earned", "owned", "upgrades_bought", "milestones", "collapses", "dark_matter", "finished", "secret", "companion",
		"companions_met", "outfits", "slots_worn", "challenges", "owned_exactly", "notes", "note"]
	var companion_ids := _ids(_content["companions"])
	for def in _content["achievements"]:
		var id: String = def["id"]
		assert_eq(ids.count(id), 1, "unique achievement id %s" % id)
		# The id becomes the Steam API name, which allows only these characters.
		assert_true(id.is_valid_identifier(), "%s is a valid API name" % id)
		assert_true(types.has(def["type"]), "%s has a known type" % id)
		assert_true(float(def["amount"]) > 0.0, "%s amount > 0" % id)
		assert_true(not String(def.get("description", "")).is_empty(), "%s has a description" % id)
		if def["type"] == "owned":
			assert_true(_has_generator(def["generator"]), "%s generator exists" % id)
		if def["type"] == "companion":
			assert_true(companion_ids.has(def["companion"]), "%s companion exists" % id)
		if def["type"] == "upgrades_bought":
			assert_true(int(def["amount"]) <= _content["upgrades"].size(), "%s is reachable" % id)
		if def["type"] == "milestones":
			assert_true(int(def["amount"]) <= _content["milestones"].size(), "%s is reachable" % id)


func test_perks_are_valid() -> void:
	var ids := _ids(_content["perks"])
	var effects := ["starting_stardust", "offline_hours", "generator_cost", "upgrade_cost", "dark_matter_bonus"]
	for def in _content["perks"]:
		var id: String = def["id"]
		assert_eq(ids.count(id), 1, "unique perk id %s" % id)
		assert_true(effects.has(def["effect"]), "%s has a known effect" % id)
		assert_true(float(def["cost"]) >= 1.0, "%s costs at least 1 Dark Matter" % id)
		var value := float(def["value"])
		if def["effect"] in ["generator_cost", "upgrade_cost"]:
			assert_true(value > 0.0 and value < 1.0, "%s is a discount" % id)
		else:
			assert_true(value > 0.0, "%s value > 0" % id)


func test_tier_costs_rise_within_each_generator() -> void:
	var last_cost := {}
	for def in _content["upgrades"]:
		if def.get("type", "multiplier") != "multiplier" or def["target"] == "all":
			continue
		var target: String = def["target"]
		var cost := float(def["cost"])
		assert_true(cost > float(last_cost.get(target, 0.0)), "%s costs more than the tier before" % def["id"])
		last_cost[target] = cost


func test_every_upgrade_achievement_matches_upgrade_count() -> void:
	var count := 0
	for def in _content["upgrades"]:
		if def.get("type", "multiplier") != "finale":
			count += 1
	for def in _content["achievements"]:
		if def["id"] == "upgrades_all":
			assert_eq(int(def["amount"]), count, "upgrades_all needs every upgrade except the finale")


func test_exactly_one_finale() -> void:
	var finales := 0
	for def in _content["upgrades"]:
		if def.get("type", "multiplier") == "finale":
			finales += 1
	assert_eq(finales, 1, "one Big Bang")


func test_story_chapters_are_valid() -> void:
	var achievement_ids := _ids(_content["achievements"])
	assert_eq(_content["story"][0]["achievement"], "", "first chapter opens on a new game")
	for chapter in _content["story"]:
		var achievement: String = chapter["achievement"]
		assert_true(achievement == "" or achievement in achievement_ids, "%s achievement exists" % chapter["id"])
		assert_true(str(chapter["text"]) != "", "%s has text" % chapter["id"])
		assert_true(ResourceLoader.exists("res://art/story/%s.ogv" % chapter["id"]), "%s has a video" % chapter["id"])


func test_songs_are_valid() -> void:
	assert_true(not _content["songs"].is_empty(), "there are songs")
	for song in _content["songs"]:
		var last := -1.0
		for line in song["lines"]:
			assert_true(float(line[0]) > last and str(line[1]) != "", "%s lines are in order" % song["id"])
			last = float(line[0])
		assert_true(last < float(song["seconds"]) and float(song["bpm"]) > 0.0, "%s ends after its last line" % song["id"])
		var recording: AudioStream = load("res://audio/songs/%s.mp3" % song["id"])
		assert_true(recording != null and absf(recording.get_length() - float(song["seconds"])) < 0.5, "%s has a recording of that length" % song["id"])


func test_outfits_have_pictures_and_match_their_awards() -> void:
	var slots := {}
	for def in _content["outfits"]:
		slots[def["slot"]] = true
		assert_true(int(def["cost"]) > 0 and FileAccess.file_exists("res://art/sprites/outfits/%s.png" % def["id"]), "%s has a cost and a picture" % def["id"])
	for def in _content["achievements"]:
		if def["id"] == "outfits_all":
			assert_eq(int(def["amount"]), _content["outfits"].size(), "every outfit")
		if def["type"] == "slots_worn":
			assert_eq(int(def["amount"]), slots.size(), "one per slot")


## Every friend, event, universe, challenge and secret must lead to a page, and every page must be findable.
func test_notebook_covers_everything() -> void:
	var needs := {"companion": [], "seen": [], "visited": [], "challenge": [], "award": []}
	for def in _content["notes"]:
		if needs.has(def["type"]):
			needs[def["type"]].append(def[{"visited": "universe"}.get(def["type"], def["type"])])
	var events: Array = load("res://scenes/main.gd").EVENTS
	var same := func(a: Array, b: Array) -> bool:
		a.sort()
		b.sort()
		return a == b
	assert_true(same.call(needs["companion"], _ids(_content["companions"])), "a page for every friend")
	assert_true(same.call(needs["seen"], events.duplicate()), "a page for every event")
	assert_true(same.call(needs["visited"], _ids(_content["universes"])), "a page for every universe")
	assert_true(same.call(needs["challenge"], _ids(_content["challenges"])), "a page for every challenge")
	for id in needs["award"]:
		assert_true(_ids(_content["achievements"]).has(id), "award %s exists" % id)
	for def in _content["achievements"]:
		if def.get("secret", false) and def["type"] != "companion":
			assert_true(needs["award"].has(def["id"]), "a page for the secret %s" % def["id"])
