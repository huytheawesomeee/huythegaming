extends ColorRect
## Outfits for the planet: buy with Star Shards, then click to put on or take off.

const CosmosPanel = preload("res://scenes/cosmos_panel.gd")

## Emitted after buying or changing something.
signal changed

var _state: RefCounted
var _cosmos: Control
var _shards: Label
## outfit id -> Button
var _buttons := {}


func open(state: RefCounted) -> void:
	_state = state
	color = Color(0.03, 0.02, 0.08, 0.95)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	var title := Label.new()
	title.text = "Dress up the planet"
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_shards = Label.new()
	_shards.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_shards)
	_cosmos = CosmosPanel.new()
	column.add_child(_cosmos)
	# Its sky sits 10 layers back, which would put it behind this overlay.
	_cosmos.z_index = 11
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	column.add_child(grid)
	for def in state.outfit_defs:
		var button := Button.new()
		button.custom_minimum_size = Vector2(150, 118)
		button.icon = _picture(def["id"])
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_font_size_override("font_size", 15)
		button.tooltip_text = def["description"]
		button.pressed.connect(_on_pressed.bind(def["id"]))
		grid.add_child(button)
		_buttons[def["id"]] = button
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(160, 46)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(queue_free)
	column.add_child(close)
	_refresh()


## The outfit alone, cropped from the see-through square it is painted on.
func _picture(id: String) -> Texture2D:
	var texture: Texture2D = load("res://art/sprites/outfits/%s.png" % id)
	var crop := AtlasTexture.new()
	crop.atlas = texture
	crop.region = texture.get_image().get_used_rect()
	return crop


func _on_pressed(id: String) -> void:
	if _state.outfits_owned.has(id):
		_state.toggle_outfit(id)
	else:
		_state.buy_outfit(id)
	_refresh()
	changed.emit()


func _refresh() -> void:
	_shards.text = "You have %d Star Shards. Outfits are just for fun, and show on your share picture." % _state.star_shards
	_cosmos.set_sky(maxf(0.35, _state.relight()), _state.universe_def())
	_cosmos.set_outfits(_state.outfits_worn)
	for def in _state.outfit_defs:
		var button: Button = _buttons[def["id"]]
		var owned: bool = _state.outfits_owned.has(def["id"])
		var status := "%d shards" % int(def["cost"])
		if owned:
			status = "Wearing" if _state.outfits_worn.has(def["id"]) else "Put on"
		button.text = "%s\n%s" % [def["name"], status]
		button.disabled = not owned and not _state.can_buy_outfit(def["id"])
