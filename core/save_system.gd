extends RefCounted
## Versioned JSON save file with migrations and atomic writes.
##
## Version history:
##   0 (implicit): currency stored as a plain float, no total_earned
##   1: currency and total_earned stored as {"m": mantissa, "e": exponent}
##   2: adds run_earned, dark_matter, prestige_count, purchased_upgrades,
##      achieved_milestones
##   3: adds achieved_achievements
##   4: adds purchased_perks (Dark Matter spent is worked out from their costs)
##   5: adds play_seconds, finished
##   6: adds guide_step
##   7: adds star_shards, companions, capsules_opened
##   8: adds companion_variants
##   9: adds stats, requests, power_cooldowns, active_challenge, next_challenge,
##      completed_challenges
##  10: adds game_cooldowns
##  11: adds universe, universe_offer
##  12: adds outfits_owned, outfits_worn

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")

const SAVE_VERSION := 12
const DEFAULT_PATH := "user://save.json"
const SLOT_COUNT := 3


## Copies slot saves from old_dir into new_dir, never overwriting one that
## exists. Returns how many were copied.
static func import_legacy_saves(old_dir: String, new_dir: String) -> int:
	var copied := 0
	for slot in range(1, SLOT_COUNT + 1):
		var file_name := slot_path(slot).get_file()
		var source := old_dir.path_join(file_name)
		var target := new_dir.path_join(file_name)
		if FileAccess.file_exists(source) and not FileAccess.file_exists(target):
			if DirAccess.copy_absolute(source, target) == OK:
				copied += 1
	return copied


## Save file for slot 1..SLOT_COUNT. Slot 1 is the old single save, so it still loads.
static func slot_path(slot: int) -> String:
	return DEFAULT_PATH if slot == 1 else "user://save_%d.json" % slot

const _REQUIRED_KEYS := [
	"currency", "total_earned", "run_earned", "dark_matter", "prestige_count",
	"owned", "purchased_upgrades", "achieved_milestones", "achieved_achievements",
	"purchased_perks", "play_seconds", "finished", "guide_step", "saved_at",
	"star_shards", "companions", "companion_variants", "capsules_opened",
	"stats", "requests", "power_cooldowns", "active_challenge", "next_challenge", "completed_challenges",
	"game_cooldowns", "universe", "universe_offer", "outfits_owned", "outfits_worn",
]


## Converts the state to a save dictionary. saved_at is Unix time in seconds.
static func to_dict(state, saved_at: float) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"saved_at": saved_at,
		"currency": state.currency.to_dict(),
		"total_earned": state.total_earned.to_dict(),
		"run_earned": state.run_earned.to_dict(),
		"dark_matter": state.dark_matter,
		"prestige_count": state.prestige_count,
		"owned": state.owned.duplicate(),
		"purchased_upgrades": state.purchased_upgrades.duplicate(),
		"achieved_milestones": state.achieved_milestones.duplicate(),
		"achieved_achievements": state.achieved_achievements.duplicate(),
		"purchased_perks": state.purchased_perks.duplicate(),
		"play_seconds": state.play_seconds,
		"finished": state.finished,
		"guide_step": state.guide_step,
		"star_shards": state.star_shards,
		"companions": state.companions.duplicate(),
		"companion_variants": state.companion_variant_ids.duplicate(true),
		"capsules_opened": state.capsules_opened,
		"stats": state.stats.duplicate(),
		"requests": state.requests.duplicate(true),
		"power_cooldowns": state.power_cooldowns.duplicate(),
		"game_cooldowns": state.game_cooldowns.duplicate(),
		"active_challenge": state.active_challenge,
		"next_challenge": state.next_challenge,
		"completed_challenges": state.completed_challenges.duplicate(),
		"universe": state.universe,
		"universe_offer": state.universe_offer.duplicate(),
		"outfits_owned": state.outfits_owned.duplicate(),
		"outfits_worn": state.outfits_worn.duplicate(),
	}


## Writes the state to path. The data goes to a temp file first, so a crash
## mid-write cannot corrupt the existing save. Returns true on success.
static func save_game(state, saved_at: float, path: String = DEFAULT_PATH) -> bool:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(to_dict(state, saved_at)))
	var write_error := file.get_error()
	file.close()
	# A short write (disk full) must never replace the good save.
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		return false
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(temp_path, path) == OK


## Loads a save into a GameState built from content (see Content.load_all).
## Returns {"state": GameState, "saved_at": float}, or an empty Dictionary if
## there is no save, it is unreadable, or its version is unsupported.
static func load_game(path: String, content: Dictionary) -> Dictionary:
	# A crash between removing the old save and renaming the new one leaves only the temp file.
	if not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".tmp"):
		path += ".tmp"
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Save file is not valid JSON: %s" % path)
		return {}
	var data := migrate(parsed)
	if data.is_empty():
		return {}

	var state: RefCounted = GameState.new(content)
	state.currency = _number_from(data["currency"])
	state.total_earned = _number_from(data["total_earned"])
	state.run_earned = _number_from(data["run_earned"])
	state.dark_matter = float(data["dark_matter"])
	state.prestige_count = int(data["prestige_count"])
	for id in data["owned"]:
		if state.owned.has(id):
			state.owned[id] = int(data["owned"][id])
	state.purchased_upgrades = _known_ids(data["purchased_upgrades"], state.upgrades)
	state.achieved_milestones = _known_ids(data["achieved_milestones"], state.milestones)
	state.achieved_achievements = _known_ids(data["achieved_achievements"], state.achievements)
	state.purchased_perks = _known_ids(data["purchased_perks"], state.perks)
	state.play_seconds = float(data["play_seconds"])
	state.finished = bool(data["finished"])
	state.guide_step = int(data["guide_step"])
	state.star_shards = maxi(0, int(data["star_shards"]))
	state.capsules_opened = maxi(0, int(data["capsules_opened"]))
	for id in data["companions"]:
		if not state.companion_def(id).is_empty():
			state.companions[id] = clampi(int(data["companions"][id]), 1, state.companion_max_level)
			var variants: Array = _known_ids(data["companion_variants"].get(id, []), state.variant_defs)
			if variants.is_empty():
				variants = [state.variant_defs[0]["id"]]
			state.companion_variant_ids[id] = variants
	for key in data["stats"]:
		state.stats[key] = maxi(0, int(data["stats"][key]))
	for id in data["power_cooldowns"]:
		if not state.companion_def(id).is_empty():
			state.power_cooldowns[id] = maxf(0.0, float(data["power_cooldowns"][id]))
	for id in data["game_cooldowns"]:
		state.game_cooldowns[String(id)] = clampf(float(data["game_cooldowns"][id]), 0.0, state.minigame_cooldown)
	state.completed_challenges = _known_ids(data["completed_challenges"], state.challenge_defs)
	state.active_challenge = String(data["active_challenge"]) if not state.challenge_def(String(data["active_challenge"])).is_empty() else ""
	state.next_challenge = String(data["next_challenge"]) if not state.challenge_def(String(data["next_challenge"])).is_empty() else ""
	state.universe = String(data["universe"]) if not GameState.find_def(state.universe_defs, String(data["universe"])).is_empty() else ""
	state.universe_offer = _known_ids(data["universe_offer"], state.universe_defs)
	state.outfits_owned = _known_ids(data["outfits_owned"], state.outfit_defs)
	state.outfits_worn = _known_ids(data["outfits_worn"], state.outfit_defs)
	# Requests from the file replace the ones a new state starts with; fill_requests drops any that can't be finished.
	state.requests = data["requests"].filter(func(request) -> bool: return typeof(request) == TYPE_DICTIONARY)
	state.fill_requests()
	# Spending is recomputed from current perk costs, so a removed perk is refunded.
	var spent := 0.0
	for id in state.purchased_perks:
		spent += float(state.perk_def(id)["cost"])
	state.dark_matter_spent = minf(spent, state.dark_matter)
	return {"state": state, "saved_at": float(data["saved_at"])}


## Brings a save dictionary up to SAVE_VERSION. Returns an empty Dictionary for
## saves from a newer game version or with missing fields.
static func migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 0))
	if version < 0 or version > SAVE_VERSION:
		return {}
	while version < SAVE_VERSION:
		if version == 0:
			data = _migrate_0_to_1(data)
		elif version == 1:
			data = _migrate_1_to_2(data)
		elif version == 2:
			data = _migrate_2_to_3(data)
		elif version == 3:
			data = _migrate_3_to_4(data)
		elif version == 4:
			data = _migrate_4_to_5(data)
		elif version == 5:
			data = _migrate_5_to_6(data)
		elif version == 6:
			data = _migrate_6_to_7(data)
		elif version == 7:
			data = _migrate_7_to_8(data)
		elif version == 8:
			data = _migrate_8_to_9(data)
		elif version == 9:
			data = _migrate_9_to_10(data)
		elif version == 10:
			data = _migrate_10_to_11(data)
		elif version == 11:
			data = _migrate_11_to_12(data)
		else:
			return {}
		if data.is_empty():
			return {}
		version += 1
	for key in _REQUIRED_KEYS:
		if not data.has(key):
			return {}
	return data


static func _migrate_0_to_1(data: Dictionary) -> Dictionary:
	if not data.has("currency"):
		return {}
	var currency_type := typeof(data["currency"])
	if currency_type != TYPE_FLOAT and currency_type != TYPE_INT:
		return {}
	data["currency"] = BigNumber.new(float(data["currency"])).to_dict()
	data["total_earned"] = data["currency"]
	data["saved_at"] = float(data.get("saved_at", 0.0))
	data["owned"] = data.get("owned", {})
	data["version"] = 1
	return data


static func _migrate_1_to_2(data: Dictionary) -> Dictionary:
	if not data.has("total_earned"):
		return {}
	data["run_earned"] = data["total_earned"]
	data["dark_matter"] = 0.0
	data["prestige_count"] = 0
	data["purchased_upgrades"] = []
	data["achieved_milestones"] = []
	data["version"] = 2
	return data


static func _migrate_2_to_3(data: Dictionary) -> Dictionary:
	# Achievements already earned are unlocked again by the first check after loading.
	data["achieved_achievements"] = []
	data["version"] = 3
	return data


static func _migrate_3_to_4(data: Dictionary) -> Dictionary:
	data["purchased_perks"] = []
	data["version"] = 4
	return data


static func _migrate_4_to_5(data: Dictionary) -> Dictionary:
	data["play_seconds"] = 0.0
	data["finished"] = false
	data["version"] = 5
	return data


static func _migrate_5_to_6(data: Dictionary) -> Dictionary:
	# Steps the player has already done are skipped by the first advance_guide().
	data["guide_step"] = 0
	data["version"] = 6
	return data


static func _migrate_6_to_7(data: Dictionary) -> Dictionary:
	# A welcome gift: enough shards for one capsule.
	data["star_shards"] = 5
	data["companions"] = {}
	data["capsules_opened"] = 0
	data["version"] = 7
	return data


static func _migrate_7_to_8(data: Dictionary) -> Dictionary:
	# Friends found before variants existed are Classic; load fills that in.
	data["companion_variants"] = {}
	data["version"] = 8
	return data


static func _migrate_8_to_9(data: Dictionary) -> Dictionary:
	data["stats"] = {}
	data["requests"] = []
	data["power_cooldowns"] = {}
	data["active_challenge"] = ""
	data["next_challenge"] = ""
	data["completed_challenges"] = []
	data["version"] = 9
	return data


static func _migrate_9_to_10(data: Dictionary) -> Dictionary:
	data["game_cooldowns"] = {}
	data["version"] = 10
	return data


static func _migrate_10_to_11(data: Dictionary) -> Dictionary:
	data["universe"] = ""
	data["universe_offer"] = []
	data["version"] = 11
	return data


static func _migrate_11_to_12(data: Dictionary) -> Dictionary:
	data["outfits_owned"] = []
	data["outfits_worn"] = []
	data["version"] = 12
	return data


static func _number_from(d: Dictionary) -> RefCounted:
	return BigNumber.new(float(d["m"]), int(d["e"]))


## Keeps only ids that still exist in the content, so removed content does not break old saves.
static func _known_ids(ids: Array, defs: Array) -> Array:
	var known: Array = []
	for id in ids:
		for def in defs:
			if def["id"] == id and not known.has(id):
				known.append(id)
	return known
