extends ColorRect
## Arcade overlay: ten small mini games that pay Star Shards while the idle game runs behind.
## Each game pays shards for its stars, then rests for a while
## (minigame_shards and minigame_cooldown in data/config.json). A resting game can still be played for fun.

const GAME_DIR := "res://scenes/minigames/"
const ICON_DIR := "res://art/sprites/"
const GAMES := [
	{"id": "star_catch", "name": "Star Catch", "info": "Move Pip with the mouse to catch falling stars. Rocks cost 2.", "icon": "generators/asteroid_miner.png"},
	{"id": "memory", "name": "Friend Pairs", "info": "Flip cards to find the six pairs of robot friends in as few tries as you can.", "icon": "companions/bolt.png"},
	{"id": "constellation", "name": "Connect the Stars", "info": "Click the stars in order, 1 to 12, as fast as you can.", "icon": "star.png"},
	{"id": "asteroid_whack", "name": "Asteroid Whack", "info": "Tap the asteroids before they slip away. Golden stars are worth 3.", "icon": "planet.png"},
	{"id": "echo", "name": "Planet Echo", "info": "Watch the planets light up, then click them in the same order.", "icon": "companions/echo.png"},
	{"id": "forge_timing", "name": "Forge Timing", "info": "Click to stop the spark inside the gold zone. Five rounds.", "icon": "generators/star_forge.png"},
	{"id": "comet_dodge", "name": "Comet Dodge", "info": "Steer the probe with the mouse and dodge comets for 25 seconds.", "icon": "generators/orbital_probe.png"},
	{"id": "slide_puzzle", "name": "Sliding Sky", "info": "Slide the tiles back into the painting. Click a tile next to the gap.", "icon": "generators/galactic_engine.png"},
	{"id": "star_count", "name": "Star Count", "info": "Stars flash for a moment. How many were there?", "icon": "companions/frost.png"},
	{"id": "odd_one_out", "name": "Odd Planet", "info": "One planet is a slightly different colour. Find it, again and again.", "icon": "generators/nebula_siphon.png"},
]

var state: RefCounted
var _on_change: Callable
var _body: VBoxContainer
var _status_labels: Dictionary = {}
var _status_timer := 0.0


func open(game_state: RefCounted, on_change: Callable) -> void:
	state = game_state
	_on_change = on_change
	color = Color(0.03, 0.02, 0.08, 0.94)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Above the orbiting generator icons, like the story overlay.
	z_index = 50
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 560)
	center.add_child(panel)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	panel.add_child(_body)
	_show_menu()


func _clear() -> void:
	_status_labels.clear()
	for child in _body.get_children():
		child.queue_free()


func _header(title: String, button_text: String, action: Callable) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.theme_type_variation = &"HeadingLabel"
	label.add_theme_font_size_override("font_size", 28)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button := Button.new()
	button.text = button_text
	button.pressed.connect(action)
	row.add_child(button)
	_body.add_child(row)


func _note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))
	_body.add_child(label)
	return label


func _show_menu() -> void:
	_clear()
	_header("Arcade", "Close", _close)
	_note("Play while your stardust grows. A game pays up to %d Star Shards, then rests for %d minutes. You can still play a resting game for fun." % [int(state.minigame_shards[3]), int(state.minigame_cooldown / 60.0)])
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_body.add_child(grid)
	for game in GAMES:
		var card := Button.new()
		card.custom_minimum_size = Vector2(128, 190)
		card.tooltip_text = game["info"]
		card.pressed.connect(_play.bind(game))
		var box := VBoxContainer.new()
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(box)
		var icon := TextureRect.new()
		icon.texture = load(ICON_DIR + game["icon"])
		icon.custom_minimum_size = Vector2(84, 84)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon)
		var name_label := Label.new()
		name_label.text = game["name"]
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(name_label)
		var status := Label.new()
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status.add_theme_font_size_override("font_size", 13)
		status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(status)
		_status_labels[game["id"]] = status
		grid.add_child(card)
	_refresh_status()


func _refresh_status() -> void:
	for id in _status_labels:
		var label: Label = _status_labels[id]
		var wait: float = state.game_cooldown(id)
		label.text = "Ready: %d shards" % int(state.minigame_shards[3]) if wait <= 0.0 else "Rests %d:%02d" % [int(wait) / 60, int(wait) % 60]
		label.add_theme_color_override("font_color", Color(1, 0.84, 0.55) if wait <= 0.0 else Color(0.6, 0.6, 0.7))


func _process(delta: float) -> void:
	_status_timer += delta
	if _status_timer >= 0.5 and not _status_labels.is_empty():
		_status_timer = 0.0
		_refresh_status()


func _play(game: Dictionary) -> void:
	_clear()
	_header(game["name"], "All games", _show_menu)
	var wait: float = state.game_cooldown(game["id"])
	_note(game["info"] + ("" if wait <= 0.0 else "  (Resting: this round is just for fun.)"))
	var holder := CenterContainer.new()
	_body.add_child(holder)
	var minigame: Control = load(GAME_DIR + game["id"] + ".gd").new()
	minigame.finished.connect(_on_finished.bind(game))
	holder.add_child(minigame)


func _on_finished(stars: int, game: Dictionary) -> void:
	var resting: bool = state.game_cooldown(game["id"]) > 0.0
	var paid: int = state.finish_minigame(game["id"], stars)
	_on_change.call()
	_clear()
	_header(game["name"], "All games", _show_menu)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in 3:
		var star := TextureRect.new()
		star.texture = load(ICON_DIR + "star.png")
		star.custom_minimum_size = Vector2(96, 96)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.modulate = Color(1, 0.9, 0.5) if i < stars else Color(0.2, 0.18, 0.3)
		row.add_child(star)
	_body.add_child(row)
	var text := "+%d Star Shard%s!" % [paid, "" if paid == 1 else "s"]
	if stars == 0:
		text = "No stars this time. Try again!"
	elif paid == 0 and resting:
		text = "Nice! This game is resting, so no shards this time."
	var result := _note(text)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_font_size_override("font_size", 24)
	result.add_theme_color_override("font_color", Color(1, 0.88, 0.6))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	var again := Button.new()
	again.text = "Play again"
	again.pressed.connect(_play.bind(game))
	buttons.add_child(again)
	var back := Button.new()
	back.text = "All games"
	back.pressed.connect(_show_menu)
	buttons.add_child(back)
	_body.add_child(buttons)


func _close() -> void:
	queue_free()
