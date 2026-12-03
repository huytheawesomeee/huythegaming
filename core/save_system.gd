extends RefCounted
## Versioned JSON save file with migrations and atomic writes.
##
## Version history:
##   0 (implicit): currency stored as a plain float, no total_earned
##   1: currency and total_earned stored as {"m": mantissa, "e": exponent}

const BigNumber = preload("res://core/big_number.gd")
const GameState = preload("res://core/game_state.gd")

const SAVE_VERSION := 1
const DEFAULT_PATH := "user://save.json"


## Converts the state to a save dictionary. saved_at is Unix time in seconds.
static func to_dict(state, saved_at: float) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"saved_at": saved_at,
		"currency": state.currency.to_dict(),
		"total_earned": state.total_earned.to_dict(),
		"owned": state.owned.duplicate(),
	}


## Writes the state to path. The data goes to a temp file first, so a crash
## mid-write cannot corrupt the existing save. Returns true on success.
static func save_game(state, saved_at: float, path: String = DEFAULT_PATH) -> bool:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(to_dict(state, saved_at)))
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(temp_path, path) == OK


## Loads a save. Returns {"state": GameState, "saved_at": float}, or an empty
## Dictionary if there is no save, it is unreadable, or its version is unsupported.
static func load_game(path: String = DEFAULT_PATH, definitions: Array = []) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Save file is not valid JSON: %s" % path)
		return {}
	var data := migrate(parsed)
	if data.is_empty():
		return {}
	var state: RefCounted = GameState.new(definitions)
	state.currency = _number_from(data["currency"])
	state.total_earned = _number_from(data["total_earned"])
	for id in data["owned"]:
		if state.owned.has(id):
			state.owned[id] = int(data["owned"][id])
	return {"state": state, "saved_at": float(data["saved_at"])}


## Brings a save dictionary up to SAVE_VERSION. Returns an empty Dictionary for
## saves from a newer game version or with missing fields.
static func migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 0))
	if version < 0 or version > SAVE_VERSION:
		return {}
	if version == 0:
		data = _migrate_0_to_1(data)
		if data.is_empty():
			return {}
	for key in ["currency", "total_earned", "owned", "saved_at"]:
		if not data.has(key):
			return {}
	return data


static func _migrate_0_to_1(data: Dictionary) -> Dictionary:
	if not data.has("currency") or typeof(data["currency"]) != TYPE_FLOAT and typeof(data["currency"]) != TYPE_INT:
		return {}
	var currency := float(data["currency"])
	data["currency"] = BigNumber.new(currency).to_dict()
	data["total_earned"] = data["currency"]
	data["saved_at"] = float(data.get("saved_at", 0.0))
	data["owned"] = data.get("owned", {})
	data["version"] = 1
	return data


static func _number_from(d: Dictionary) -> RefCounted:
	return BigNumber.new(float(d["m"]), int(d["e"]))
