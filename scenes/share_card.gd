extends ColorRect
## Share picture: your sky, generators, friends and rarest shiny on one card, saved
## as a PNG in the Pictures folder. It holds no player name or other personal details.

const CosmosPanel = preload("res://scenes/cosmos_panel.gd")
const CapsuleOpening = preload("res://scenes/capsule_opening.gd")
const CARD_SIZE := Vector2i(1200, 675)
const COSMOS_ZOOM := 1.6
const COMPANION_DIR := "res://art/sprites/companions/"

var _viewport: SubViewport
var _status: Label
var _show_button: Button
var _saved_path := ""


## icons: generator id -> Texture2D for the generators owned.
func open(state: RefCounted, icons: Dictionary) -> void:
	color = Color(0.03, 0.02, 0.08, 0.95)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	_viewport = SubViewport.new()
	_viewport.size = CARD_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	_build_card(state, icons)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	var preview := TextureRect.new()
	preview.texture = _viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.custom_minimum_size = Vector2(CARD_SIZE) * 0.78
	column.add_child(preview)
	_status = Label.new()
	_status.text = "A picture of your universe, ready to share."
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	_add_button(row, "Save picture", _save)
	_show_button = _add_button(row, "Show in folder", func() -> void: OS.shell_show_in_file_manager(_saved_path))
	_show_button.visible = false
	_add_button(row, "Close", queue_free)


func _add_button(row: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(160, 46)
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _build_card(state: RefCounted, icons: Dictionary) -> void:
	var cosmos := CosmosPanel.new()
	_viewport.add_child(cosmos)
	cosmos.scale = Vector2.ONE * COSMOS_ZOOM
	cosmos.size = Vector2(CARD_SIZE) / COSMOS_ZOOM
	cosmos.set_sky(state.relight(), state.universe_def())
	cosmos.set_generators(icons)
	cosmos.set_outfits(state.outfits_worn)

	var heading := VBoxContainer.new()
	heading.position = Vector2(36, 24)
	heading.z_index = 10
	_viewport.add_child(heading)
	_text(heading, ProjectSettings.get_setting("application/config/name"), 46, Color(1, 0.84, 0.55), true)
	_text(heading, summary(state), 24, Color(0.95, 0.93, 1.0), false)

	var friends := HBoxContainer.new()
	friends.z_index = 10
	friends.add_theme_constant_override("separation", 10)
	_viewport.add_child(friends)
	# One row, however many friends there are.
	var side := minf(100.0, (CARD_SIZE.x - 72.0) / maxi(1, state.companions.size()) - 10.0)
	for def in state.companion_defs:
		if state.companion_level(def["id"]) == 0:
			continue
		var portrait := TextureRect.new()
		portrait.texture = load(COMPANION_DIR + def["id"] + ".png")
		portrait.custom_minimum_size = Vector2(side, side)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.material = CapsuleOpening.variant_material(state.best_variant(def["id"]))
		friends.add_child(portrait)
	friends.position = Vector2(36, CARD_SIZE.y - 24 - side)

	var shiny := rarest_shiny(state)
	if shiny != "":
		var note := VBoxContainer.new()
		note.position = Vector2(36, CARD_SIZE.y - 164)
		note.z_index = 10
		_viewport.add_child(note)
		_text(note, "Rarest friend: " + shiny, 22, Color(0.75, 0.9, 1.0), false)


func _text(parent: Control, text: String, font_size: int, font_color: Color, heading: bool) -> void:
	var label := Label.new()
	label.text = text
	if heading:
		label.theme_type_variation = &"HeadingLabel"
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.16))
	label.add_theme_constant_override("outline_size", 10)
	parent.add_child(label)


static func summary(state: RefCounted) -> String:
	var parts: Array = ["%d%% relit" % int(state.relight() * 100.0)]
	if not state.universe_def().is_empty():
		parts.append(state.universe_def()["name"])
	if state.prestige_count > 0:
		parts.append("%d collapse%s" % [state.prestige_count, "" if state.prestige_count == 1 else "s"])
	return "  ·  ".join(parts)


## "Aurora Nova" for the owned shiny with the lowest drop weight, or "" without one.
static func rarest_shiny(state: RefCounted) -> String:
	var best := ""
	var best_weight := INF
	for def in state.companion_defs:
		for id in state.companion_variants(def["id"]):
			var variant: Dictionary = state.variant_def(id)
			if id != state.variant_defs[0]["id"] and float(variant["weight"]) < best_weight:
				best_weight = float(variant["weight"])
				best = "%s %s" % [variant["name"], def["name"]]
	return best


func _save() -> void:
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if folder == "" or not DirAccess.dir_exists_absolute(folder):
		folder = OS.get_user_data_dir()
	var stamp := Time.get_datetime_string_from_system().replace("T", " ").replace(":", "-")
	var path := folder.path_join("Pips Pocket Cosmos %s.png" % stamp)
	var error := _viewport.get_texture().get_image().save_png(path)
	if error != OK:
		_status.text = "Couldn't save the picture to %s." % folder
		return
	_saved_path = path
	_status.text = "Saved to %s" % path
	_show_button.visible = true
