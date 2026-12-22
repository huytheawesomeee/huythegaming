extends RefCounted
## Loads content definitions from the data folder.

const GENERATORS_PATH := "res://data/generators.json"
const UPGRADES_PATH := "res://data/upgrades.json"
const MILESTONES_PATH := "res://data/milestones.json"
const ACHIEVEMENTS_PATH := "res://data/achievements.json"
const PERKS_PATH := "res://data/perks.json"
const CONFIG_PATH := "res://data/config.json"
const STORY_PATH := "res://data/story.json"
const COMPANIONS_PATH := "res://data/companions.json"
const CAPSULES_PATH := "res://data/capsules.json"
const VARIANTS_PATH := "res://data/variants.json"
const CHALLENGES_PATH := "res://data/challenges.json"
const UNIVERSES_PATH := "res://data/universes.json"
const SONGS_PATH := "res://data/songs.json"
const OUTFITS_PATH := "res://data/outfits.json"
const NOTES_PATH := "res://data/notes.json"


## Returns every content definition as one Dictionary:
## {"generators", "upgrades", "milestones", "achievements", "perks", "story", "companions", "capsules", "variants", "challenges", "universes", "songs", "outfits", "notes": Array, "config": Dictionary}
static func load_all() -> Dictionary:
	return {
		"generators": _load_array(GENERATORS_PATH),
		"upgrades": _load_array(UPGRADES_PATH),
		"milestones": _load_array(MILESTONES_PATH),
		"achievements": _load_array(ACHIEVEMENTS_PATH),
		"perks": _load_array(PERKS_PATH),
		"story": _load_array(STORY_PATH),
		"companions": _load_array(COMPANIONS_PATH),
		"capsules": _load_array(CAPSULES_PATH),
		"variants": _load_array(VARIANTS_PATH),
		"challenges": _load_array(CHALLENGES_PATH),
		"universes": _load_array(UNIVERSES_PATH),
		"songs": _load_array(SONGS_PATH),
		"outfits": _load_array(OUTFITS_PATH),
		"notes": _load_array(NOTES_PATH),
		"config": _load_dict(CONFIG_PATH),
	}


static func _load_array(path: String) -> Array:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_ARRAY:
		push_error("Could not read array from %s" % path)
		return []
	return parsed


static func _load_dict(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Could not read object from %s" % path)
		return {}
	return parsed
