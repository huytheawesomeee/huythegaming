extends RefCounted
## Player settings, shared by every save slot and kept in their own file.

const DEFAULTS := {"music": 0.8, "sfx": 0.8, "fullscreen": false, "show_fps": false}

static var path := "user://settings.cfg"
static var values: Dictionary = DEFAULTS.duplicate()


## Reads the file, ignoring anything missing or of the wrong type, and applies it.
static func load_settings() -> void:
	values = DEFAULTS.duplicate()
	var file := ConfigFile.new()
	if file.load(path) == OK:
		for key in DEFAULTS:
			var value: Variant = file.get_value("settings", key, DEFAULTS[key])
			if typeof(value) == typeof(DEFAULTS[key]):
				values[key] = value
	apply()


static func set_value(key: String, value: Variant) -> void:
	values[key] = value
	apply()


static func save_settings() -> void:
	var file := ConfigFile.new()
	for key in values:
		file.set_value("settings", key, values[key])
	if file.save(path) != OK:
		push_warning("Could not save settings to %s" % path)


static func apply() -> void:
	_set_volume("Music", values["music"])
	_set_volume("Sfx", values["sfx"])
	var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	# Only on a change, so a window the player maximized is left alone.
	if values["fullscreen"] != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED)


static func _set_volume(bus_name: String, volume: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_volume_db(bus, linear_to_db(clampf(volume, 0.0, 1.0)))
	AudioServer.set_bus_mute(bus, volume <= 0.0)
