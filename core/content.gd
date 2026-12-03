extends RefCounted
## Loads content definitions from the data folder.

const GENERATORS_PATH := "res://data/generators.json"


## Returns the generator definitions, or an empty array if the file is missing or invalid.
static func load_generators(path: String = GENERATORS_PATH) -> Array:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_ARRAY:
		push_error("Could not read generator definitions from %s" % path)
		return []
	return parsed
