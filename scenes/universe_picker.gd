extends ColorRect
## Shown after a collapse: pick one of the universes on offer for the next run.
## It stays until one is picked. An offer is saved, so quitting here doesn't lose it.

const CosmosPanel = preload("res://scenes/cosmos_panel.gd")

signal picked(universe_id: String)


func open(offer: Array) -> void:
	color = Color(0.03, 0.02, 0.08, 0.95)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	center.add_child(column)
	var title := Label.new()
	title.text = "Where should Pip wake up?"
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	column.add_child(row)
	for def in offer:
		row.add_child(_card(def))


func _card(def: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var picture := CosmosPanel.new()
	box.add_child(picture)
	# Its sky sits 10 layers back, which would put it behind this card.
	picture.z_index = 11
	picture.custom_minimum_size = Vector2(320, 180)
	picture.ready.connect(picture.set_sky.bind(1.0, def))
	var name_label := Label.new()
	name_label.text = def["name"]
	name_label.theme_type_variation = &"HeadingLabel"
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var info := Label.new()
	info.text = def["description"]
	info.custom_minimum_size = Vector2(320, 78)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var button := Button.new()
	button.text = "Wake up here"
	button.custom_minimum_size = Vector2(0, 46)
	button.pressed.connect(func() -> void:
		picked.emit(def["id"])
		queue_free())
	box.add_child(button)
	return panel
