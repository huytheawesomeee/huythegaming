extends Control
## Connects the game state to the UI: ticks the simulation, autosaves, handles
## buying and prestige, and adds feedback (count-up, pulses, floating text,
## squash, shake and sound) for purchases, milestones and achievements.

const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")
const Requests = preload("res://core/requests.gd")
const Content = preload("res://core/content.gd")
const BigNumber = preload("res://core/big_number.gd")
const FloatingText = preload("res://scenes/floating_text.gd")
const Guide = preload("res://core/guide.gd")
const StoryPlayer = preload("res://scenes/story_player.gd")
const CapsuleOpening = preload("res://scenes/capsule_opening.gd")
const Arcade = preload("res://scenes/arcade.gd")
const DeskMode = preload("res://scenes/desk_mode.gd")
const Settings = preload("res://core/settings.gd")
const SettingsPanel = preload("res://scenes/settings_panel.gd")
const UniversePicker = preload("res://scenes/universe_picker.gd")
const ShareCard = preload("res://scenes/share_card.gd")
const Wardrobe = preload("res://scenes/wardrobe.gd")
const Notebook = preload("res://scenes/notebook.gd")

## Cosmic events. The open ones all come once, in random order, before any repeats.
## Others wait for what their notebook hint asks ("when" in data/notes.json).
const EVENTS := ["meteor_shower", "supernova", "rogue_planet", "party", "whale", "trader", "wormhole", "sneeze", "sale", "ducks"]
const EVENT_ART_DIR := "res://art/sprites/events/"
const DUCKS := 7
## An event comes this soon after the player completes its path.
const PATH_EVENT_DELAY := 12.0
## A pat this soon after a sneeze counts as "bless you".
const BLESS_SECONDS := 8.0

## Set by the title screen before this scene enters the tree.
var save_path := "user://save.json"
const AUTOSAVE_INTERVAL := 30.0
const COUNT_UP_SPEED := 6.0
const SFX_FILES := {
	"buy": "res://audio/buy.wav",
	"upgrade": "res://audio/upgrade.wav",
	"milestone": "res://audio/milestone.wav",
	"collapse": "res://audio/collapse.wav",
}
const GENERATOR_ICON_DIR := "res://art/sprites/generators/"
const FALLBACK_ICON := "res://art/sprites/generators/asteroid_miner.png"
const UPGRADE_BADGE_DIR := "res://art/sprites/upgrades/"
const UI_ICON_DIR := "res://art/sprites/ui/"
## Shown in place of anything not found yet, so its shape gives nothing away.
const UNKNOWN_ICON := "res://art/sprites/ui/unknown.png"
const STAR_ICON := "res://art/sprites/star.png"
const STORY_DIR := "res://art/story/"
const COMPANION_DIR := "res://art/sprites/companions/"
const CAPSULE_ICON := "res://art/sprites/capsule.png"
## Seconds before the first falling star, so new players meet one early.
const FIRST_COMET_DELAY := 30.0
const COMET_SECONDS := 9.0
## Seconds with no mouse or key input before Pip naps.
const NAP_SECONDS := 600.0
## The panels and buttons refresh this often. The stardust count-up runs every frame.
const REFRESH_INTERVAL := 0.1
## Locked upgrades shown after the buyable ones, as a preview of what comes next.
const LOCKED_PREVIEW := 3
const HOW_TO_PLAY := """Generators make stardust every second. Buy them with stardust; each one costs a bit more than the last. The Buy toggle buys 1, 10, or as many as you can afford (Max).

Upgrades (Upgrades tab) multiply what generators make. New ones unlock as you own more generators.

Milestones: owning 25 of a generator doubles it for good.

Collapse: when a run has earned enough stardust, the Collapse button lights up. Pressing it resets your generators and upgrades, and gives Dark Matter. Each Dark Matter adds +25% to all production, forever, so the next run goes faster. You then choose which universe to wake up in; each has its own rule.

Perks (Perks tab) cost Dark Matter but never lower its bonus.

Pip's notebook (Story tab): friends, events, universes and secrets each leave a page. Find them all to learn who put out the stars. A page you are missing gives a hint: some events come by themselves, others wait until you do something.

Goal: own 5 Quasar Wells, then buy The Big Bang to see the ending. You can keep playing after.

The game saves every 30 seconds and when you quit, and keeps earning (up to 8 hours) while it is closed."""
## Buy amounts for the toggle. 0 means "as many as you can afford".
const BUY_MODES := [1, 10, 0]

const COLOR_COST := Color(0.45, 0.3, 0.6)
const COLOR_GAIN := Color(0.2, 0.5, 0.35)
const COLOR_MILESTONE := Color(0.85, 0.5, 0.15)

var state: RefCounted
var _content: Dictionary = {}
var _autosave_timer := 0.0
var _cosmos_timer := 0.0
## Generator id -> {"label": Label, "button": Button, "icon": TextureRect}
var _generator_rows: Dictionary = {}
## Per-generator timer, so each owned generator pulses once a second.
var _row_timers: Dictionary = {}
## Upgrade id -> Button
var _upgrade_buttons: Dictionary = {}
var _buy_all_button: Button
## Visible upgrade ids in display order, so the list is only reordered when it changes.
var _shown_upgrades: Array = []
var _refresh_timer := 0.0
var _guide_label: Label
var _guide_banner: Control
## The control the current guide step points at, glowing until the step changes.
var _guide_target: CanvasItem
var _guide_tween: Tween
## Perk id -> Button
var _perk_buttons: Dictionary = {}
var _perk_balance_label: Label
var _prestige_dialog: ConfirmationDialog
var _achievement_tiles: Dictionary = {}
var _award_detail: Label
var _award_selected := ""
## Chapters waiting to be shown. One plays at a time: each one decodes a video every frame.
var _story_queue: Array = []
var _story_open: Node
var _story_tiles: Array = []
var _dm_box: Control
var _shard_label: Label
var _capsule_buttons: Dictionary = {}
var _friend_tiles: Dictionary = {}
var _comet_timer := FIRST_COMET_DELAY
var _idle_time := 0.0
var _secret_grid: GridContainer
var _event_timer := 0.0
## One {"panel", "label", "bar"} per request slot.
var _request_cards: Array = []
var _power_bar: HBoxContainer
var _power_buttons: Dictionary = {}
var _challenge_buttons: Dictionary = {}
var _give_up_button: Button
var _rng := RandomNumberGenerator.new()
var _dm_label: Label
## log10 of the displayed stardust. Moves towards the real value so numbers count up.
var _shown_log := 0.0
## Running tweens keyed by the node they animate, so a new one replaces the old.
var _tweens: Dictionary = {}
var _sfx: Dictionary = {}
var _buy_mode := 1
var _desk := DeskMode.new()
var _music: AudioStreamPlayer
var _picker: Node
## The dance party's song (from data/songs.json), or {} when none plays.
var _party: Dictionary = {}
var _party_player: AudioStreamPlayer
var _party_time := 0.0
## Songs still to come before any repeats.
var _party_queue: Array = []
## Holds the Dress up and Share buttons.
var _corner: HBoxContainer
var _event_queue: Array = []
## Event whose path was just completed, coming next.
var _path_event := ""
## Seconds left to say bless you after a sneeze.
var _bless_timer := 0.0
## The last letters typed, for the secret word.
var _typed := ""
var _notebook_button: Button
var _notes_known := 0
var _fps_label: Label
## Longest frame since the last FPS reading, in seconds: shows hitches an average hides.
var _slowest_frame := 0.0
var _fps_timer := 0.0

@onready var _margin: MarginContainer = $Margin
@onready var _top_bar: HBoxContainer = $Margin/Root/TopBar
@onready var _currency_label: Label = $Margin/Root/TopBar/Header
@onready var _rate_label: Label = $Margin/Root/TopBar/Rate
@onready var _cosmos: Control = $Margin/Root/Columns/Left/Cosmos
@onready var _generator_list: VBoxContainer = $Margin/Root/Columns/Left/GeneratorsScroll/Generators
@onready var _upgrade_list: VBoxContainer = $Margin/Root/Columns/Side/Tabs/Upgrades/List
@onready var _upgrade_grid: GridContainer = $Margin/Root/Columns/Side/Tabs/Upgrades/List/Grid
@onready var _achievement_grid: GridContainer = $Margin/Root/Columns/Side/Tabs/Achievements/Grid
@onready var _story_grid: GridContainer = $Margin/Root/Columns/Side/Tabs/Story/Grid
@onready var _friends_list: VBoxContainer = $Margin/Root/Columns/Side/Tabs/Friends/List
@onready var _friends_grid: GridContainer = $Margin/Root/Columns/Side/Tabs/Friends/List/Grid
@onready var _tabs: TabContainer = $Margin/Root/Columns/Side/Tabs
@onready var _perk_list: VBoxContainer = $Margin/Root/Columns/Side/Tabs/DarkMatter/List
@onready var _prestige_button: Button = $Margin/Root/Columns/Side/PrestigeButton


func _ready() -> void:
	_content = Content.load_all()
	_setup_sfx()

	var loaded := SaveSystem.load_game(save_path, _content)
	if loaded.is_empty():
		# Keep a save we can't read (damaged, or from a newer version) instead of autosaving over it.
		if FileAccess.file_exists(save_path):
			DirAccess.rename_absolute(save_path, save_path + ".broken")
		state = GameState.new(_content)
		_show_story.call_deferred(_content["story"][0])
	else:
		state = loaded["state"]
		var elapsed := Time.get_unix_time_from_system() - float(loaded["saved_at"])
		var gained: RefCounted = state.apply_offline_progress(elapsed)
		if not gained.is_zero():
			_float_at.call_deferred(_cosmos, "Welcome back! +%s" % gained.to_display_string(), COLOR_GAIN)
		state.take_new_milestones()
		state.check_achievements()
		state.take_new_achievements()

	_shown_log = _target_log()
	_build_buy_mode_toggle()
	_build_generator_rows()
	_build_upgrade_buttons()
	_build_perk_buttons()
	_build_achievement_tiles()
	_build_story_tiles()
	_build_friend_tiles()
	_build_tabs()
	_cosmos.planet_poked.connect(_unlock_secret.bind("gentle_please"))
	_cosmos.planet_clicked.connect(_on_planet_clicked)
	_notes_known = state.found_notes().size()
	_build_requests()
	_build_power_bar()
	_build_challenge_buttons()
	_event_timer = float(_content["config"].get("first_event", 120))

	_prestige_dialog = ConfirmationDialog.new()
	_prestige_dialog.title = "Collapse into a black hole?"
	_prestige_dialog.confirmed.connect(_on_prestige_confirmed)
	add_child(_prestige_dialog)

	_prestige_button.pressed.connect(_on_prestige_pressed)
	_prestige_button.icon = _load_icon(UI_ICON_DIR + "dark_matter.png")
	_prestige_button.expand_icon = true
	_build_guide()
	_build_desk_mode()
	_refresh()


func _process(delta: float) -> void:
	_update_fps(delta)
	_refresh_timer += delta
	state.advance(delta)
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		_save()
		if Time.get_time_dict_from_system()["hour"] in [2, 3]:
			_unlock_secret("night_owl")
	_update_count_up(delta)
	_update_production_pulses(delta)
	_update_comets(delta)
	_update_events(delta)
	_announce_requests()
	_idle_time += delta
	if _idle_time >= NAP_SECONDS:
		_cosmos.start_nap()
	_announce_milestones()
	_announce_achievements()
	_offer_universe_choice()
	_currency_label.text = _shown_currency_text()
	if _refresh_timer >= REFRESH_INTERVAL:
		_refresh()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventMouseMotion:
		_idle_time = 0.0
		if _cosmos.end_nap():
			_unlock_secret("let_it_rest")
	if event is InputEventKey and event.pressed and not event.echo and event.unicode > 0:
		_typed = (_typed + char(event.unicode)).to_lower().right(3)
		if _typed == "pip":
			_float_at(_cosmos, "Pip: Yes? That's me!", COLOR_MILESTONE)
			_unlock_secret("secret_word")


func _on_planet_clicked() -> void:
	if not _party.is_empty():
		_unlock_secret("dance_partner")
	if _bless_timer > 0.0:
		_bless_timer = 0.0
		_float_at(_cosmos, "Thank you!", Color(1.0, 0.75, 0.8))
		_unlock_secret("bless_you")


func _unlock_secret(achievement_id: String) -> void:
	if state.unlock_secret(achievement_id):
		_save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state != null:
		_save()


# --- Setup ------------------------------------------------------------------

func _setup_sfx() -> void:
	for key in SFX_FILES:
		var player := AudioStreamPlayer.new()
		player.stream = load(SFX_FILES[key])
		player.bus = &"Sfx"
		add_child(player)
		_sfx[key] = player


	_music = AudioStreamPlayer.new()
	var stream: AudioStream = load("res://audio/music/title.mp3")
	stream.loop = true
	_music.stream = stream
	_music.bus = &"Music"
	# Quieter than on the title screen, and faded in, since it plays for hours.
	_music.volume_db = -40.0
	add_child(_music)
	_music.play()
	create_tween().tween_property(_music, "volume_db", -9.0, 3.0)
	_party_player = AudioStreamPlayer.new()
	_party_player.bus = &"Music"
	_party_player.volume_db = -5.0
	add_child(_party_player)


func _play(key: String) -> void:
	if _sfx.has(key) and _sfx[key].stream != null:
		_sfx[key].play()


func _build_buy_mode_toggle() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	var caption := Label.new()
	caption.text = "Buy:"
	bar.add_child(caption)
	var group := ButtonGroup.new()
	for mode in BUY_MODES:
		var toggle := Button.new()
		toggle.text = "Max" if mode == 0 else "x%d" % mode
		toggle.toggle_mode = true
		toggle.button_group = group
		toggle.custom_minimum_size = Vector2(64, 32)
		toggle.button_pressed = mode == _buy_mode
		toggle.pressed.connect(func() -> void: _buy_mode = mode)
		bar.add_child(toggle)
	# Place it between the cosmos panel and the generator list.
	var left := _cosmos.get_parent()
	left.add_child(bar)
	left.move_child(bar, _cosmos.get_index() + 1)


## How many the row button buys in the current mode (at least 1, for display).
func _buy_amount(id: String) -> int:
	if _buy_mode == 0:
		return maxi(1, state.max_affordable(id))
	return _buy_mode


func _build_generator_rows() -> void:
	for def in _content["generators"]:
		var id: String = def["id"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var icon := TextureRect.new()
		icon.texture = _load_icon(GENERATOR_ICON_DIR + id + ".png")
		icon.custom_minimum_size = Vector2(56, 56)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.pivot_offset = Vector2(28, 28)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)

		var text_box := VBoxContainer.new()
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.alignment = BoxContainer.ALIGNMENT_CENTER
		text_box.add_theme_constant_override("separation", 4)
		text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(text_box)
		var name_row := HBoxContainer.new()
		name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_box.add_child(name_row)
		var label := Label.new()
		label.text = def["name"]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(label)
		var count := Label.new()
		count.add_theme_color_override("font_color", Color(1, 0.84, 0.55))
		name_row.add_child(count)
		# Progress toward this generator's next milestone (which doubles it for good).
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 6)
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", _flat_box(Color(0.2, 0.17, 0.3)))
		bar.add_theme_stylebox_override("fill", _flat_box(Color(0.95, 0.75, 0.4)))
		text_box.add_child(bar)

		var button := Button.new()
		button.custom_minimum_size = Vector2(170, 44)
		button.icon = _load_icon(STAR_ICON)
		button.add_theme_constant_override("icon_max_width", 20)
		button.pressed.connect(_on_buy_generator_pressed.bind(id))
		row.add_child(button)

		_generator_list.add_child(row)
		_generator_rows[id] = {"row": row, "label": label, "count": count, "bar": bar, "button": button, "icon": icon}
		_row_timers[id] = 0.0


func _build_upgrade_buttons() -> void:
	_buy_all_button = Button.new()
	_buy_all_button.text = "Buy all"
	_buy_all_button.custom_minimum_size = Vector2(0, 36)
	_buy_all_button.pressed.connect(_on_buy_all_upgrades_pressed)
	_upgrade_list.add_child(_buy_all_button)
	_upgrade_list.move_child(_buy_all_button, 0)
	for def in _content["upgrades"]:
		var id: String = def["id"]
		var button := Button.new()
		button.custom_minimum_size = Vector2(96, 96)
		button.tooltip_text = "%s\n%s" % [def["name"], def.get("description", "")]
		button.icon = _upgrade_icon(def)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("icon_disabled_color", Color(0.45, 0.42, 0.5))
		button.pressed.connect(_on_buy_upgrade_pressed.bind(id))
		button.visible = false
		var badge := TextureRect.new()
		badge.texture = _load_icon(UPGRADE_BADGE_DIR + _upgrade_kind(def) + ".png")
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.size = Vector2(26, 26)
		badge.position = Vector2(66, 4)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(badge)
		_upgrade_grid.add_child(button)
		_upgrade_buttons[id] = button


## An upgrade tile shows the generator it boosts; all-generator and finale ones show their badge.
func _upgrade_icon(def: Dictionary) -> Texture2D:
	var target: String = def.get("target", GameState.ALL_GENERATORS)
	if target == GameState.ALL_GENERATORS or def.get("type", "") == "finale":
		return _load_icon(UPGRADE_BADGE_DIR + _upgrade_kind(def) + ".png")
	return _load_icon(GENERATOR_ICON_DIR + target + ".png")


## Achievements as a wall of pictures: dark until unlocked. Hovering or clicking a
## tile shows its name, description and progress in the box above the grid.
## Secret achievements get their own row under a "Secrets" heading.
func _build_achievement_tiles() -> void:
	var grid := _achievement_grid
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	grid.get_parent().remove_child(grid)
	_award_detail = Label.new()
	_award_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_award_detail.custom_minimum_size = Vector2(0, 72)
	_award_detail.add_theme_color_override("font_color", Color(1, 0.88, 0.65))
	column.add_child(_award_detail)
	column.add_child(grid)
	var heading := Label.new()
	heading.text = "Secrets"
	heading.theme_type_variation = &"HeadingLabel"
	heading.add_theme_font_size_override("font_size", 22)
	column.add_child(heading)
	_secret_grid = GridContainer.new()
	_secret_grid.columns = grid.columns
	_secret_grid.add_theme_constant_override("h_separation", 10)
	_secret_grid.add_theme_constant_override("v_separation", 10)
	column.add_child(_secret_grid)
	$Margin/Root/Columns/Side/Tabs/Achievements.add_child(column)
	for def in _content["achievements"]:
		var tile := TextureRect.new()
		tile.custom_minimum_size = Vector2(56, 56)
		tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		var id: String = def["id"]
		tile.mouse_entered.connect(_select_award.bind(id))
		tile.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed:
				_select_award(id))
		(_secret_grid if def.get("secret", false) else _achievement_grid).add_child(tile)
		_achievement_tiles[def["id"]] = tile


func _achievement_icon(def: Dictionary) -> Texture2D:
	if def.has("generator"):
		return _load_icon(GENERATOR_ICON_DIR + def["generator"] + ".png")
	match def.get("type", ""):
		"collapses", "dark_matter":
			return _load_icon(UI_ICON_DIR + "dark_matter.png")
		"upgrades_bought":
			return _load_icon(UPGRADE_BADGE_DIR + "tier.png")
		"milestones":
			return _load_icon(UPGRADE_BADGE_DIR + "global.png")
		"finished":
			return _load_icon(UPGRADE_BADGE_DIR + "finale.png")
		"companion":
			return _load_icon(COMPANION_DIR + def["companion"] + ".png")
		"companions_met":
			return _load_icon(CAPSULE_ICON)
		"notes", "note":
			return _load_icon(UI_ICON_DIR + "story.png")
		"outfits":
			return _load_icon(UI_ICON_DIR + "shard.png")
	return _load_icon(STAR_ICON)


## The story as a gallery of paintings; locked chapters are question marks so players see more is coming.
func _build_story_tiles() -> void:
	var scroll := _story_grid.get_parent()
	scroll.remove_child(_story_grid)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(column)
	_notebook_button = Button.new()
	_notebook_button.icon = _load_icon(UI_ICON_DIR + "story.png")
	_notebook_button.expand_icon = true
	_notebook_button.custom_minimum_size = Vector2(0, 56)
	_notebook_button.pressed.connect(_open_notebook)
	column.add_child(_notebook_button)
	column.add_child(_story_grid)
	for index in _content["story"].size():
		var chapter: Dictionary = _content["story"][index]
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(200, 140)
		tile.expand_icon = true
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_color_override("icon_disabled_color", Color.WHITE)
		tile.pressed.connect(func() -> void: _show_story(chapter))
		_story_grid.add_child(tile)
		_story_tiles.append(tile)


## The Friends tab: one button per capsule type, then every companion (a question mark until found).
func _build_friend_tiles() -> void:
	var capsules := GridContainer.new()
	capsules.columns = 2
	capsules.add_theme_constant_override("h_separation", 8)
	capsules.add_theme_constant_override("v_separation", 8)
	_friends_list.add_child(capsules)
	_friends_list.move_child(capsules, 0)
	for def in _content["capsules"]:
		var button := Button.new()
		button.icon = _load_icon(CAPSULE_ICON)
		button.expand_icon = true
		button.custom_minimum_size = Vector2(0, 72)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 15)
		var tint := _capsule_tint(def)
		for key in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			button.add_theme_color_override(key, tint)
		button.add_theme_color_override("icon_disabled_color", tint * Color(0.45, 0.45, 0.5))
		button.text = "%s\n%d shards" % [def["name"], int(def["cost"])]
		button.tooltip_text = "%s\nEvery %dth capsule is Rare or better." % [def["description"], state.capsule_pity]
		button.pressed.connect(_on_open_capsule_pressed.bind(def["id"]))
		capsules.add_child(button)
		_capsule_buttons[def["id"]] = button
	for def in _content["companions"]:
		var tile := VBoxContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(96, 96)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(portrait)
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(label)
		_friends_grid.add_child(tile)
		_friend_tiles[def["id"]] = {"tile": tile, "portrait": portrait, "label": label, "variant": ""}


func _capsule_tint(def: Dictionary) -> Color:
	var tint: Array = def.get("tint", [1.0, 1.0, 1.0])
	return Color(tint[0], tint[1], tint[2])




func _build_tabs() -> void:
	# Five tabs must fit the side panel without scroll arrows.
	_tabs.add_theme_constant_override("icon_max_width", 20)
	_tabs.add_theme_font_size_override("font_size", 15)
	var tabs := [
		["Upgrades", UPGRADE_BADGE_DIR + "tier.png"],
		["Awards", STAR_ICON],
		["Story", UI_ICON_DIR + "story.png"],
		["Perks", UI_ICON_DIR + "dark_matter.png"],
		["Friends", UI_ICON_DIR + "shard.png"],
	]
	for index in tabs.size():
		_tabs.set_tab_title(index, tabs[index][0])
		_tabs.set_tab_icon(index, _load_icon(tabs[index][1]))


func _build_perk_buttons() -> void:
	_perk_balance_label = Label.new()
	_perk_balance_label.add_theme_color_override("font_color", Color(0.8, 0.7, 1.0))
	_perk_list.add_child(_perk_balance_label)
	for def in _content["perks"]:
		var id: String = def["id"]
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 52)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.tooltip_text = def["description"]
		button.pressed.connect(_on_buy_perk_pressed.bind(id))
		_perk_list.add_child(button)
		_perk_buttons[id] = button


func _build_guide() -> void:
	var panel := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	_guide_label = Label.new()
	_guide_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.6))
	row.add_child(_guide_label)
	var hide := Button.new()
	hide.text = "Hide"
	hide.flat = true
	hide.add_theme_color_override("font_color", Color(0.6, 0.56, 0.7))
	hide.pressed.connect(func() -> void:
		state.hide_guide()
		_refresh())
	row.add_child(hide)
	_top_bar.add_sibling(panel)
	_guide_banner = panel

	var rules := AcceptDialog.new()
	rules.title = "How to play"
	rules.dialog_text = HOW_TO_PLAY
	add_child(rules)

	_dm_box = HBoxContainer.new()
	var dm_icon := TextureRect.new()
	dm_icon.texture = _load_icon(UI_ICON_DIR + "dark_matter.png")
	dm_icon.custom_minimum_size = Vector2(36, 36)
	dm_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dm_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dm_box.add_child(dm_icon)
	_dm_label = Label.new()
	_dm_label.add_theme_font_size_override("font_size", 22)
	_dm_label.add_theme_color_override("font_color", Color(0.8, 0.7, 1.0))
	_dm_box.add_child(_dm_label)
	_top_bar.add_child(_dm_box)

	var shard_box := HBoxContainer.new()
	shard_box.tooltip_text = "Star Shards: catch falling stars, reach milestones and achievements, and collapse to earn them. Open capsules in the Friends tab."
	var shard_icon := TextureRect.new()
	shard_icon.texture = _load_icon(UI_ICON_DIR + "shard.png")
	shard_icon.custom_minimum_size = Vector2(36, 36)
	shard_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shard_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shard_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	shard_box.add_child(shard_icon)
	_shard_label = Label.new()
	_shard_label.add_theme_font_size_override("font_size", 22)
	_shard_label.add_theme_color_override("font_color", Color(0.7, 0.88, 1.0))
	_shard_label.mouse_filter = Control.MOUSE_FILTER_PASS
	shard_box.add_child(_shard_label)
	_top_bar.add_child(shard_box)

	var arcade_button := Button.new()
	arcade_button.text = "Arcade"
	arcade_button.icon = _load_icon("res://art/sprites/star.png")
	arcade_button.expand_icon = true
	arcade_button.custom_minimum_size = Vector2(118, 46)
	arcade_button.tooltip_text = "Mini games that pay Star Shards"
	arcade_button.pressed.connect(_open_arcade)
	_top_bar.add_child(arcade_button)
	var desk_button := Button.new()
	desk_button.text = "Desk Mode"
	desk_button.tooltip_text = "Shrink to a small strip that stays on top while you do other things"
	desk_button.pressed.connect(_enter_desk_mode)
	_top_bar.add_child(desk_button)
	var settings_button := Button.new()
	settings_button.text = "Settings"
	settings_button.pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	_top_bar.add_child(settings_button)
	# A long list of boosts must not push the buttons off the screen.
	_rate_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_top_bar.add_child(_icon_button("help.png", "How to play", rules.popup_centered))
	_top_bar.add_child(_icon_button("home.png", "Save and go to the main menu", func() -> void:
		_save()
		get_tree().change_scene_to_file("res://scenes/title.tscn")))


func _build_desk_mode() -> void:
	var columns := _cosmos.get_parent().get_parent()
	columns.add_child(_desk)
	columns.move_child(_desk, 0)
	_desk.expand_pressed.connect(_leave_desk_mode)
	_desk.buy_pressed.connect(func() -> void:
		if not state.buy_next().is_empty():
			_play("buy")
			_cosmos.pulse(1.0)
		_refresh())
	_fps_label = Label.new()
	_fps_label.z_index = 70
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.add_theme_font_size_override("font_size", 13)
	_fps_label.position = Vector2(6, 2)
	add_child(_fps_label)


func _enter_desk_mode() -> void:
	_power_bar.visible = false
	_desk.enter(_margin, _cosmos)
	_refresh()


func _leave_desk_mode() -> void:
	_desk.leave(_margin, _cosmos)
	_power_bar.visible = not _desk.active
	_refresh()
	# Chapters that unlocked meanwhile had no room to play.
	if not _desk.active and not is_instance_valid(_story_open):
		_next_story()


func _update_fps(delta: float) -> void:
	_fps_label.visible = Settings.values["show_fps"]
	_slowest_frame = maxf(_slowest_frame, delta)
	_fps_timer += delta
	if _fps_timer >= 1.0:
		_fps_label.text = "%d fps, slowest frame %d ms" % [Engine.get_frames_per_second(), roundi(_slowest_frame * 1000.0)]
		_fps_timer = 0.0
		_slowest_frame = 0.0


## After a collapse, once any new chapter has been read. Also after loading a save made before choosing.
func _offer_universe_choice() -> void:
	if state.universe_offer.is_empty() or _desk.active or is_instance_valid(_picker) or is_instance_valid(_story_open):
		return
	var picker := UniversePicker.new()
	_picker = picker
	add_child(picker)
	picker.open(state.universe_offer.map(func(id: String) -> Dictionary: return GameState.find_def(state.universe_defs, id)))
	picker.picked.connect(func(id: String) -> void:
		state.choose_universe(id)
		_play("milestone")
		_save()
		_refresh())


func _open_share_card() -> void:
	var card := ShareCard.new()
	add_child(card)
	card.open(state, _orbit_icons())


func _open_wardrobe() -> void:
	var wardrobe := Wardrobe.new()
	add_child(wardrobe)
	wardrobe.open(state)
	wardrobe.changed.connect(func() -> void:
		_play("upgrade")
		_save()
		_refresh())


func _open_notebook() -> void:
	var notebook := Notebook.new()
	add_child(notebook)
	notebook.open(state)


## Says when a new page turns up. The last page opens by itself.
func _announce_notes() -> void:
	var found: Array = state.found_notes()
	_notebook_button.text = "Pip's notebook   %d of %d pages" % [found.size(), state.note_defs.size()]
	if found.size() > _notes_known:
		_float_at(_cosmos, "New page in Pip's notebook!", Color(0.8, 0.75, 1.0), Vector2(0, -40))
		if found.size() == state.note_defs.size() and not _desk.active:
			_open_notebook()
	_notes_known = found.size()
	if _path_event == "":
		_path_event = state.next_path_event()
		if _path_event != "":
			_event_timer = minf(_event_timer, PATH_EVENT_DELAY)
			_float_at(_cosmos, "Something is coming...", Color(0.8, 0.75, 1.0))


## Generator id -> icon, for each kind owned.
func _orbit_icons() -> Dictionary:
	var icons := {}
	for def in _content["generators"]:
		if state.owned_count(def["id"]) > 0:
			icons[def["id"]] = _generator_rows[def["id"]]["icon"].texture
	return icons


func _flat_box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(3)
	return box


func _open_arcade() -> void:
	var arcade := Arcade.new()
	add_child(arcade)
	arcade.open(state, _refresh)


func _icon_button(icon_file: String, tooltip: String, action: Callable) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = _load_icon(UI_ICON_DIR + icon_file)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.custom_minimum_size = Vector2(52, 52)
	button.tooltip_text = tooltip
	button.mouse_entered.connect(func() -> void: button.modulate = Color(1.25, 1.2, 1.0))
	button.mouse_exited.connect(func() -> void: button.modulate = Color.WHITE)
	button.pressed.connect(action)
	return button


## A chapter unlocks with its achievement; the first one ("") is always open.
func _story_unlocked(chapter: Dictionary) -> bool:
	return chapter["achievement"] == "" or chapter["achievement"] in state.achieved_achievements


## celebrate plays the quirky chapter tune: for chapters just unlocked, not replays.
func _show_story(chapter: Dictionary, celebrate := false) -> void:
	_story_queue.append([chapter, celebrate])
	if not is_instance_valid(_story_open):
		_next_story()


func _next_story() -> void:
	if _story_queue.is_empty() or not is_inside_tree() or _desk.active:
		return
	_end_party()
	var next: Array = _story_queue.pop_front()
	var player: ColorRect = StoryPlayer.new()
	add_child(player)
	_story_open = player
	# Deferred, so nothing is added while the whole screen is being freed.
	player.tree_exited.connect(_next_story, CONNECT_DEFERRED)
	# A new chapter plays its own tune.
	_music.stream_paused = next[1]
	player.tree_exited.connect(func() -> void: _music.stream_paused = false)
	player.show_chapter(next[0], next[1])


func _refresh_guide() -> void:
	var text := Guide.current_text(state)
	_guide_banner.visible = not text.is_empty() and not _desk.active
	_guide_label.text = text
	var target := _guide_target_for(Guide.current_id(state))
	if target == _guide_target:
		return
	if _guide_tween != null:
		_guide_tween.kill()
	if _guide_target != null and is_instance_valid(_guide_target):
		_guide_target.modulate = Color.WHITE
	_guide_target = target
	if target != null:
		# Its own tween, not _replace_tween(): a squash on the same button must not stop the glow.
		_guide_tween = create_tween().set_loops()
		var glow := _guide_tween
		glow.tween_property(target, "modulate", Color(1.5, 1.35, 0.8), 0.6).set_trans(Tween.TRANS_SINE)
		glow.tween_property(target, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE)


## The control a guide step points at. A step in another tab points at the tabs until that tab is open.
func _guide_target_for(step_id: String) -> CanvasItem:
	match step_id:
		"buy_miner", "ten_miners":
			return _generator_rows["asteroid_miner"]["button"]
		"first_upgrade":
			return _upgrade_buttons["sharper_drills"] if _tabs.current_tab == 0 else _tabs
		"probe":
			return _generator_rows["orbital_probe"]["button"]
		"collapse":
			return _prestige_button
		"perk":
			return _perk_list if _tabs.current_tab == _perk_list.get_parent().get_index() else _tabs
	return null


# --- Actions ----------------------------------------------------------------

func _on_buy_generator_pressed(id: String) -> void:
	var amount := _buy_amount(id)
	var cost_text: String = state.bulk_cost(id, amount).to_display_string()
	var button: Button = _generator_rows[id]["button"]
	if state.buy_many(id, amount):
		_play("buy")
		_squash(button)
		_float_at(_generator_rows[id]["label"], "-%s" % cost_text, COLOR_COST)
	_refresh()


func _on_buy_upgrade_pressed(id: String) -> void:
	var button: Button = _upgrade_buttons[id]
	if state.is_finale(id) and state.buy_upgrade(id):
		_play("collapse")
		_shake(14.0)
		_cosmos.pulse(1.0)
		_save()
		_show_ending()
	elif state.buy_upgrade(id):
		_play("upgrade")
		_squash(button)
		_float_at(button, "Upgraded!", COLOR_GAIN)
	_refresh()


func _on_buy_perk_pressed(id: String) -> void:
	var button: Button = _perk_buttons[id]
	if state.buy_perk(id):
		_play("upgrade")
		_squash(button)
		_float_at(button, "Perk!", COLOR_MILESTONE)
	_refresh()


func _on_buy_all_upgrades_pressed() -> void:
	var bought: int = state.buy_all_affordable_upgrades()
	if bought > 0:
		_play("upgrade")
		_squash(_buy_all_button)
		_float_at(_buy_all_button, "Upgraded x%d!" % bought, COLOR_GAIN)
	_refresh()


func _on_open_capsule_pressed(capsule_id: String) -> void:
	var result: Dictionary = state.open_capsule(_rng, capsule_id)
	if result.is_empty():
		return
	_save()
	_refresh()
	_play("upgrade")
	var opening: ColorRect = CapsuleOpening.new()
	opening.burst.connect(func(rarity: String) -> void:
		_play("collapse" if rarity == "legendary" else "milestone"))
	add_child(opening)
	opening.play(result, state.companion_def(result["id"]), state.capsule_def(capsule_id), state.variant_def(result["variant"]))


## Every so often a falling star (a Star Shard) crosses the space picture; click it to catch it.
func _update_comets(delta: float) -> void:
	# 0 in a universe with no falling stars: the timer stands still.
	_comet_timer -= delta * state.universe_value("comets")
	if _comet_timer > 0.0:
		return
	var interval: Array = _content["config"].get("comet_interval", [90, 150])
	_comet_timer = _rng.randf_range(float(interval[0]), float(interval[1]))
	_spawn_comet()


## One falling star across the space picture; a few are golden.
func _spawn_comet() -> void:
	var golden: bool = _rng.randf() < float(_content["config"].get("golden_comet_chance", 0.0))
	var glow := Color(2.0, 1.5, 0.4) if golden else Color(1.6, 1.6, 1.3)
	var base := Color(1.35, 1.05, 0.45) if golden else Color.WHITE
	var comet := TextureButton.new()
	comet.texture_normal = _load_icon(UI_ICON_DIR + "shard.png")
	comet.ignore_texture_size = true
	comet.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	comet.size = Vector2(64, 64)
	comet.pivot_offset = comet.size / 2.0
	comet.z_index = 5
	comet.tooltip_text = "A golden star! Make a wish." if golden else "Catch the falling star!"
	comet.modulate = base
	var area: Vector2 = _cosmos.size
	var start := Vector2(-64.0, _rng.randf_range(0.0, area.y * 0.4))
	var end := Vector2(area.x + 64.0, _rng.randf_range(area.y * 0.5, area.y - 64.0))
	comet.position = start
	_cosmos.add_child(comet)
	var fly := create_tween()
	fly.tween_property(comet, "position", end, COMET_SECONDS)
	fly.parallel().tween_property(comet, "rotation", TAU * 2.0, COMET_SECONDS)
	fly.tween_callback(comet.queue_free)
	var twinkle := create_tween().set_loops()
	twinkle.tween_property(comet, "modulate", glow, 0.35)
	twinkle.tween_property(comet, "modulate", base, 0.35)
	comet.tree_exited.connect(twinkle.kill)
	comet.pressed.connect(func() -> void:
		if golden:
			var wish: int = state.add_shards("golden_comet")
			_play("milestone")
			_float_at(comet, "Wish granted! +%d Star Shards" % wish, COLOR_MILESTONE)
			_unlock_secret("wish_granted")
		else:
			var amount: int = state.add_shards("comet")
			_play("buy")
			_float_at(comet, "+%d Star Shard" % amount, Color(0.7, 0.88, 1.0))
		comet.queue_free()
		_refresh())

func _on_prestige_pressed() -> void:
	var gain: float = state.prestige_gain()
	_prestige_dialog.dialog_text = (
		"You will gain %d Dark Matter (+%d%% production).\n"
		+ "Generators and upgrades reset. Milestones, perks and achievements are kept.\n"
		+ "Then you choose your next universe."
	) % [int(gain), int(round(state.dark_matter_bonus_per_unit() * gain * 100.0))]
	if state.active_challenge != "":
		var active: Dictionary = state.challenge_def(state.active_challenge)
		_prestige_dialog.dialog_text += "\nThis finishes the %s challenge: +%d%% production for good." % [active["name"], int(float(active["reward"]) * 100.0)]
	if state.next_challenge != "":
		_prestige_dialog.dialog_text += "\nYour next run is the %s challenge." % state.challenge_def(state.next_challenge)["name"]
	_prestige_dialog.popup_centered()


func _on_prestige_confirmed() -> void:
	var finishing: String = state.active_challenge
	var gain: float = state.prestige()
	if gain > 0.0:
		_end_party()
	if gain > 0.0 and finishing != "":
		_float_at(_cosmos, "Challenge complete: %s!" % state.challenge_def(finishing)["name"], COLOR_GAIN, Vector2(0, 36))
	if gain > 0.0:
		_play("collapse")
		_shake(10.0)
		_cosmos.pulse(1.0)
		_float_at(_cosmos, "+%d Dark Matter" % int(gain), COLOR_MILESTONE)
		_save()
	_refresh()


# --- Pip's requests, friend powers, events, challenges ---------------------

## Three small cards under the space picture, one per open request.
func _build_requests() -> void:
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	_cosmos.get_parent().add_child(strip)
	_cosmos.get_parent().move_child(strip, _cosmos.get_index() + 1)
	for i in Requests.SLOTS:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.tooltip_text = "Pip's request: finish it for %d Star Shards." % int(state.shard_rewards.get("request", 0))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 14)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(120, 0)
		box.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 6)
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", _flat_box(Color(0.2, 0.17, 0.3)))
		bar.add_theme_stylebox_override("fill", _flat_box(Color(0.6, 0.82, 1.0)))
		box.add_child(bar)
		strip.add_child(panel)
		_request_cards.append({"panel": panel, "label": label, "bar": bar})


func _refresh_requests() -> void:
	for i in _request_cards.size():
		var card: Dictionary = _request_cards[i]
		card["panel"].visible = i < state.requests.size()
		if card["panel"].visible:
			card["label"].text = Requests.text(state, state.requests[i])
			card["bar"].value = Requests.progress(state, state.requests[i])


func _announce_requests() -> void:
	var done: Array = state.take_new_requests()
	if done.is_empty():
		return
	_play("upgrade")
	_float_at(_cosmos, "Request done! +%d Star Shards" % (int(state.shard_rewards.get("request", 0)) * done.size()), Color(0.7, 0.88, 1.0), Vector2(0, -32))
	_refresh()


## Friend portraits in the corner of the space picture; click one to use its power.
func _build_power_bar() -> void:
	_power_bar = HBoxContainer.new()
	_power_bar.add_theme_constant_override("separation", 6)
	_power_bar.z_index = 6
	_cosmos.add_child(_power_bar)
	_power_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_power_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_corner = HBoxContainer.new()
	_corner.add_theme_constant_override("separation", 6)
	_corner.z_index = 6
	_cosmos.add_child(_corner)
	for entry in [["Dress up", "Outfits for the planet", _open_wardrobe], ["Share", "Make a picture of your universe", _open_share_card]]:
		var button := Button.new()
		button.text = entry[0]
		button.tooltip_text = entry[1]
		button.pressed.connect(entry[2])
		_corner.add_child(button)
	_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)


func _refresh_powers() -> void:
	var ids: Array = []
	for def in _content["companions"]:
		if state.companion_level(def["id"]) > 0 and def.has("power"):
			ids.append(def["id"])
	if ids != _power_buttons.keys():
		for button in _power_buttons.values():
			button.queue_free()
		_power_buttons.clear()
		for id in ids:
			var button := Button.new()
			# Not the button's own icon: the button's padding would leave it tiny.
			var portrait := TextureRect.new()
			portrait.texture = _load_icon(COMPANION_DIR + id + ".png")
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
			button.add_child(portrait)
			# Smaller once there are many, so they stay on one row.
			button.custom_minimum_size = Vector2(52, 52) if ids.size() <= 9 else Vector2(42, 42)
			button.pressed.connect(_on_power_pressed.bind(id))
			# The countdown sits on top of the portrait.
			var wait_label := Label.new()
			wait_label.name = "Wait"
			wait_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			wait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			wait_label.add_theme_font_size_override("font_size", 16)
			wait_label.add_theme_constant_override("outline_size", 6)
			wait_label.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.15))
			button.add_child(wait_label)
			_power_bar.add_child(button)
			_power_buttons[id] = button
	for id in ids:
		var button: Button = _power_buttons[id]
		var power: Dictionary = state.companion_def(id)["power"]
		var wait: float = state.power_cooldown(id)
		button.disabled = not state.can_use_power(id)
		(button.get_node("Wait") as Label).text = "%d" % ceili(wait) if wait > 0.0 else ""
		button.modulate = Color.WHITE if not button.disabled else Color(0.6, 0.6, 0.7)
		button.tooltip_text = "%s: %s
%s" % [power["name"], _power_text(power),
			"Friends can't help in the Alone challenge." if state.has_rule("no_friends") else ("Ready!" if wait <= 0.0 else "Ready in %d s" % ceili(wait))]


func _power_text(power: Dictionary) -> String:
	match power["effect"]:
		"boost":
			var target: String = "everything" if power["target"] == GameState.ALL_GENERATORS else _generator_name(power["target"])
			return "%s x%d for %d s" % [target, int(power["multiplier"]), int(power["seconds"])]
		"stars":
			return "%d falling stars at once" % int(power["count"])
		"instant":
			return "%d minutes of stardust at once" % int(float(power["seconds"]) / 60.0)
	return ""


func _on_power_pressed(id: String) -> void:
	var power: Dictionary = state.use_power(id)
	if power.is_empty():
		return
	_play("milestone")
	_cosmos.pulse(1.0)
	if power["effect"] == "stars":
		_spawn_stars(int(power["count"]))
	var message: String = "%s! %s" % [power["name"], _power_text(power)]
	if power.has("amount"):
		message = "%s! +%s stardust" % [power["name"], power["amount"].to_display_string()]
	_float_at(_cosmos, message, COLOR_MILESTONE)
	_refresh()


func _spawn_stars(count: int) -> void:
	for i in count:
		get_tree().create_timer(0.7 * i).timeout.connect(_spawn_comet)


## Every few minutes something happens in the sky. Nothing starts behind an open story chapter.
func _update_events(delta: float) -> void:
	_update_party(delta)
	_bless_timer -= delta
	if is_instance_valid(_story_open):
		return
	_event_timer -= delta * state.universe_value("events")
	if _event_timer > 0.0:
		return
	var next := _path_event
	if next == "":
		if _event_queue.is_empty():
			_event_queue = EVENTS.filter(state.is_event_open)
			_event_queue.shuffle()
		next = _event_queue.pop_back()
	_path_event = ""
	var interval: Array = _content["config"].get("event_interval", [180, 300])
	_event_timer = _rng.randf_range(float(interval[0]), float(interval[1]))
	_start_event(next)


func _start_event(event_name: String) -> void:
	state.mark_seen(event_name)
	match event_name:
		"meteor_shower":
			_float_at(_cosmos, "Meteor shower! Catch the stars!", Color(0.7, 0.88, 1.0))
			_spawn_stars(6)
		"supernova":
			state.add_boost("Supernova", GameState.ALL_GENERATORS, 3.0, 60.0)
			_play("collapse")
			_shake(8.0)
			_cosmos.pulse(2.0)
			_float_at(_cosmos, "Supernova! Everything x3 for 60 s", COLOR_MILESTONE)
		"rogue_planet":
			_spawn_rogue_planet()
		"party":
			_start_party()
		"whale":
			_spawn_whale()
		"trader":
			_spawn_trader()
		"wormhole":
			_spawn_wormhole()
		"sneeze":
			_start_sneeze()
		"sale":
			state.add_boost("Half-price sale", GameState.GENERATOR_COST, 0.5, 45.0)
			_play("milestone")
			_float_at(_cosmos, "Cosmic sale! Generators half price for 45 s", COLOR_MILESTONE)
		"ducks":
			_spawn_ducks()


## Something clickable that drifts across the space picture from right to left.
func _drifter(texture: Texture2D, side: float, seconds: float, tip: String) -> TextureButton:
	var node := TextureButton.new()
	node.texture_normal = texture
	node.ignore_texture_size = true
	node.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	node.size = Vector2(side, side)
	node.pivot_offset = node.size / 2.0
	node.z_index = 5
	node.tooltip_text = tip
	var area: Vector2 = _cosmos.size
	node.position = Vector2(area.x + 20.0, _rng.randf_range(10.0, maxf(10.0, area.y - side - 10.0)))
	_cosmos.add_child(node)
	var drift := node.create_tween()
	drift.tween_property(node, "position:x", -side - 20.0, seconds)
	drift.tween_callback(node.queue_free)
	return node


func _wobble(node: Control) -> void:
	var wobble := node.create_tween()
	wobble.tween_property(node, "scale", Vector2(1.2, 0.85), 0.05)
	wobble.tween_property(node, "scale", Vector2.ONE, 0.2)


## A space whale; petting it once is worth five minutes of stardust.
func _spawn_whale() -> void:
	var whale := _drifter(_load_icon(EVENT_ART_DIR + "whale.png"), 150.0, 26.0, "A space whale! It looks like it wants a pat.")
	_float_at(_cosmos, "Something very big swims by...", Color(0.6, 0.8, 1.0))
	whale.pressed.connect(func() -> void:
		_wobble(whale)
		var amount: RefCounted = state.grant_seconds(300.0)
		_play("milestone")
		_float_at(whale, "Wooooo! +%s stardust" % amount.to_display_string(), Color(0.6, 0.8, 1.0))
		_unlock_secret("whale_song"), CONNECT_ONE_SHOT)


## A travelling trader who gives a present: Star Shards, or sometimes an outfit.
func _spawn_trader() -> void:
	var trader := _drifter(_load_icon(EVENT_ART_DIR + "trader.png"), 110.0, 22.0, "The travelling trader has something for you.")
	_float_at(_cosmos, "\"The usual?\" A trader stops by", Color(0.8, 0.95, 0.65))
	trader.pressed.connect(func() -> void:
		_wobble(trader)
		var gift: Dictionary = state.trader_gift()
		_play("milestone")
		if gift.has("outfit"):
			_float_at(trader, "A present for the planet: %s!" % GameState.find_def(state.outfit_defs, gift["outfit"])["name"], COLOR_MILESTONE)
		else:
			_float_at(trader, "+%d Star Shards" % gift["shards"], Color(0.7, 0.88, 1.0))
		_refresh(), CONNECT_ONE_SHOT)


## A spinning hole; clicking it skips ten minutes ahead and readies every friend power.
func _spawn_wormhole() -> void:
	var hole := _drifter(_load_icon(UI_ICON_DIR + "dark_matter.png"), 96.0, 18.0, "A wormhole! Jump in?")
	_float_at(_cosmos, "A wormhole opens!", Color(0.8, 0.7, 1.0))
	var spin := hole.create_tween().set_loops()
	spin.tween_property(hole, "rotation", TAU, 3.0).from(0.0)
	hole.pressed.connect(func() -> void:
		var amount: RefCounted = state.grant_seconds(600.0)
		state.power_cooldowns.clear()
		_play("collapse")
		_shake(6.0)
		_float_at(hole, "10 minutes later... +%s, and all powers ready" % amount.to_display_string(), COLOR_MILESTONE)
		hole.queue_free()
		_refresh())


## The planet sneezes: a puff of stardust and a few loose stars.
func _start_sneeze() -> void:
	var sneeze := create_tween()
	sneeze.tween_interval(_cosmos.sneeze())
	sneeze.tween_callback(func() -> void:
		var amount: RefCounted = state.grant_seconds(120.0)
		_play("collapse")
		_shake(10.0)
		_float_at(_cosmos, "The planet sneezed! +%s stardust" % amount.to_display_string(), COLOR_GAIN)
		_spawn_stars(3)
		_bless_timer = BLESS_SECONDS)


## A parade of little ducks, each worth some stardust. Catching all of them is a secret.
func _spawn_ducks() -> void:
	_float_at(_cosmos, "Quack! A duck parade!", Color(1.0, 0.85, 0.35))
	var caught := [0]
	var line := create_tween()
	for i in DUCKS:
		line.tween_callback(func() -> void:
			var duck := _drifter(_load_icon(COMPANION_DIR + "captain_quack.png"), 58.0, 14.0, "Quack!")
			duck.pressed.connect(func() -> void:
				caught[0] += 1
				_play("buy")
				var amount: RefCounted = state.grant_seconds(30.0)
				_float_at(duck, "Quack! +%s" % amount.to_display_string(), Color(1.0, 0.85, 0.35))
				duck.queue_free()
				if caught[0] == DUCKS:
					_unlock_secret("ducks_in_a_row")))
		line.tween_interval(1.3)


## A silly song: the sky goes disco, everything bounces, and production doubles until it ends.
func _start_party() -> void:
	if not _party.is_empty():
		return
	if _party_queue.is_empty():
		_party_queue = _content["songs"].duplicate()
		_party_queue.shuffle()
	_party = _party_queue.pop_back()
	_party_time = 0.0
	var path := "res://audio/songs/%s.mp3" % _party["id"]
	# shortcut: songs without a recording use the chapter tune; drop once each has an MP3.
	_party_player.stream = load(path if ResourceLoader.exists(path) else "res://audio/music/chapter.mp3")
	_party_player.play()
	_music.stream_paused = true
	_cosmos.start_dance(float(_party["bpm"]))
	state.add_boost("Dance party", GameState.ALL_GENERATORS, 2.0, float(_party["seconds"]))
	_float_at(_cosmos, "Dance party! Everything x2: %s" % _party["title"], COLOR_MILESTONE)


func _update_party(delta: float) -> void:
	if _party.is_empty():
		return
	_party_time += delta
	if _party_time >= float(_party["seconds"]):
		_end_party()
		return
	var lines: Array = _party["lines"]
	for i in range(lines.size() - 1, -1, -1):
		var start := float(lines[i][0])
		if _party_time >= start:
			var end := float(lines[i + 1][0]) if i + 1 < lines.size() else float(_party["seconds"])
			# Fully shown a little before the next line, so there is time to read it.
			_cosmos.show_lyric(lines[i][1], minf(1.0, (_party_time - start) / ((end - start) * 0.7)))
			return


func _end_party() -> void:
	if _party.is_empty():
		return
	_party = {}
	_party_player.stop()
	_cosmos.stop_dance()
	_music.stream_paused = false
	state.boosts = state.boosts.filter(func(boost: Dictionary) -> bool: return boost["name"] != "Dance party")


## A purple planet drifts across; five clicks crack it open for three minutes of stardust.
func _spawn_rogue_planet() -> void:
	var planet := _drifter(load("res://art/sprites/planet.png"), 90.0, 20.0, "A rogue planet! Click it 5 times to crack it open.")
	planet.modulate = Color(0.75, 0.6, 1.25)
	_float_at(_cosmos, "A rogue planet drifts by...", Color(0.8, 0.7, 1.0))
	var hits := [0]
	planet.pressed.connect(func() -> void:
		hits[0] += 1
		_play("buy")
		_wobble(planet)
		if hits[0] < 5:
			return
		var amount: RefCounted = state.grant_seconds(180.0)
		_play("milestone")
		_float_at(planet, "Cracked! +%s stardust" % amount.to_display_string(), COLOR_GAIN)
		planet.queue_free()
		_refresh())


## The challenge list at the bottom of the Perks tab.
func _build_challenge_buttons() -> void:
	var heading := Label.new()
	heading.text = "Challenges"
	heading.theme_type_variation = &"HeadingLabel"
	heading.add_theme_font_size_override("font_size", 22)
	_perk_list.add_child(heading)
	var note := Label.new()
	note.text = "Pick one for your next run. Collapse at the end of that run to keep its bonus for good."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Color(0.75, 0.72, 0.85))
	_perk_list.add_child(note)
	for def in _content["challenges"]:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 52)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(func() -> void:
			state.choose_next_challenge("" if state.next_challenge == def["id"] else def["id"])
			_refresh())
		_perk_list.add_child(button)
		_challenge_buttons[def["id"]] = button
	_give_up_button = Button.new()
	_give_up_button.text = "Give up this challenge (no bonus)"
	_give_up_button.pressed.connect(func() -> void:
		state.give_up_challenge()
		_refresh())
	_perk_list.add_child(_give_up_button)


func _refresh_challenges() -> void:
	for def in _content["challenges"]:
		var id: String = def["id"]
		var button: Button = _challenge_buttons[id]
		var status := "Click to play it next run"
		if state.completed_challenges.has(id):
			status = "Done"
		elif state.active_challenge == id:
			status = "This run"
		elif state.next_challenge == id:
			status = "Next run (click to cancel)"
		button.text = "%s  ·  +%d%% for good  ·  %s\n%s" % [def["name"], int(float(def["reward"]) * 100.0), status, def["description"]]
		button.disabled = state.completed_challenges.has(id) or state.active_challenge == id
	_give_up_button.visible = state.active_challenge != ""


func _announce_milestones() -> void:
	for id in state.take_new_milestones():
		var milestone_name := _milestone_name(id)
		_play("milestone")
		_shake(6.0)
		_float_at(_cosmos, "Milestone: %s" % milestone_name, COLOR_MILESTONE)


func _announce_achievements() -> void:
	var unlocked: Array = state.take_new_achievements()
	for index in unlocked.size():
		var achievement_name: String = GameState.find_def(_content["achievements"], unlocked[index]).get("name", unlocked[index])
		# Several can unlock at once, so stack their messages instead of overlapping them.
		_float_at(_cosmos, "Achievement: %s" % achievement_name, COLOR_GAIN, Vector2(0, 32 * index))
	if not unlocked.is_empty():
		_play("milestone")
	for chapter in _content["story"]:
		if chapter["achievement"] in unlocked:
			_show_story(chapter, true)


func _save() -> void:
	if not SaveSystem.save_game(state, Time.get_unix_time_from_system(), save_path):
		push_error("Failed to write save to %s" % save_path)


# --- Feedback ---------------------------------------------------------------

func _target_log() -> float:
	var value: float = state.currency.log10_value()
	return maxf(value, 0.0) if not is_inf(value) else 0.0


func _update_count_up(delta: float) -> void:
	var target := _target_log()
	_shown_log = lerpf(_shown_log, target, minf(1.0, delta * COUNT_UP_SPEED))


func _shown_currency_text() -> String:
	if state.currency.is_zero():
		return "0"
	if absf(_shown_log - _target_log()) < 0.0005:
		return state.currency.to_display_string()
	var whole := floorf(_shown_log)
	return BigNumber.new(pow(10.0, _shown_log - whole), int(whole)).to_display_string()


func _update_production_pulses(delta: float) -> void:
	for def in _content["generators"]:
		var id: String = def["id"]
		if state.owned_count(id) == 0:
			continue
		_row_timers[id] += delta
		if _row_timers[id] >= 1.0:
			_row_timers[id] -= 1.0
			_pulse_icon(_generator_rows[id]["icon"])
			_cosmos.send_stardust(id)

	_cosmos_timer += delta
	if _cosmos_timer < 1.0:
		return
	_cosmos_timer -= 1.0
	var per_second: RefCounted = state.production_per_second()
	if not per_second.is_zero():
		_cosmos.pulse(0.5)
		_cosmos.show_gain("+%s" % per_second.to_display_string())


func _pulse_icon(icon: TextureRect) -> void:
	var tween := _replace_tween(icon)
	tween.tween_property(icon, "scale", Vector2(1.18, 1.18), 0.1).set_trans(Tween.TRANS_SINE)
	tween.tween_property(icon, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _squash(button: Button) -> void:
	button.pivot_offset = button.size / 2.0
	var tween := _replace_tween(button)
	tween.tween_property(button, "scale", Vector2(0.93, 0.93), 0.05)
	tween.tween_property(button, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shake(strength: float) -> void:
	var tween := _replace_tween(_margin)
	for i in 6:
		var offset := Vector2(randf_range(-strength, strength), randf_range(-strength, strength))
		tween.tween_property(_margin, "position", offset, 0.03)
	tween.tween_property(_margin, "position", Vector2.ZERO, 0.04)


## Shows a floating message above the centre of a control.
func _float_at(control: Control, message: String, color: Color, offset := Vector2.ZERO) -> void:
	var local: Vector2 = control.get_global_rect().get_center() - get_global_rect().position
	var at := local - Vector2(0, control.size.y / 2.0) + offset
	if _desk.active:
		# Messages rise about 60 px, so in the short strip they start near the bottom.
		at.y = size.y * 0.6
	var label: Label = FloatingText.new()
	add_child(label)
	label.show_message(message, at, color)


func _replace_tween(owner_node: Object) -> Tween:
	if _tweens.has(owner_node) and _tweens[owner_node].is_valid():
		_tweens[owner_node].kill()
	var tween := create_tween()
	_tweens[owner_node] = tween
	return tween


# --- Refreshing the display -------------------------------------------------

func _refresh() -> void:
	_refresh_timer = 0.0
	_currency_label.text = _shown_currency_text()
	var production: RefCounted = state.production_per_second()
	_rate_label.text = "+%s / s" % production.to_display_string()
	for boost in state.boosts:
		_rate_label.text += "   %s %ds" % [boost["name"], ceili(boost["seconds_left"])]
	if state.active_challenge != "":
		_rate_label.text += "   Challenge: %s" % state.challenge_def(state.active_challenge)["name"]
	_desk.stardust.text = _currency_label.text
	if _desk.active:
		var purchase: Dictionary = state.next_purchase()
		_desk.show_purchase(purchase, _load_icon(GENERATOR_ICON_DIR + purchase["generator"] + ".png" if purchase.has("generator") else UPGRADE_BADGE_DIR + "tier.png"))
	_desk.status.text = "Ready to collapse! Expand" if state.can_prestige() else _rate_label.text
	if state.universe != "":
		_rate_label.text += "   %s" % state.universe_def()["name"]
	_rate_label.tooltip_text = state.universe_def().get("description", "")
	_cosmos.set_sky(state.relight(), state.universe_def())
	_cosmos.set_generators(_orbit_icons())
	_cosmos.set_outfits(state.outfits_worn)
	_announce_notes()
	# Hidden during a party, when long lyrics need the space.
	_corner.visible = _party.is_empty() and not _desk.active

	var has_dark_matter: bool = state.prestige_count > 0 or state.dark_matter > 0.0
	_dm_box.visible = has_dark_matter
	_dm_label.text = str(int(state.available_dark_matter()))
	_dm_box.tooltip_text = "Dark Matter: %d (+%d%% production)" % [
		int(state.dark_matter), int(round((state.global_multiplier() - 1.0) * 100.0))]
	_tabs.set_tab_hidden(_perk_list.get_parent().get_index(), not has_dark_matter)

	# Show owned generators and the next one to buy; later ones stay hidden until then.
	var next_shown := false
	for def in _content["generators"]:
		var id: String = def["id"]
		var row: Dictionary = _generator_rows[id]
		var count: int = state.owned_count(id)
		row["row"].visible = count > 0 or not next_shown
		if count == 0:
			next_shown = true
		if not row["row"].visible:
			continue
		var multiplier: float = state.generator_multiplier(id)
		var per_second: RefCounted = BigNumber.new(float(def["base_production"]) * multiplier)
		(row["count"] as Label).text = "x%d" % count if count > 0 else ""
		row["row"].tooltip_text = "%s\n%s/s each" % [def.get("description", ""), per_second.to_display_string()]
		var bar: ProgressBar = row["bar"]
		var milestone := _next_milestone(id)
		bar.visible = not milestone.is_empty() and count > 0
		if bar.visible:
			bar.max_value = float(milestone["owned"])
			bar.value = float(count)
			row["row"].tooltip_text += "\nAt %d owned: x%d for good" % [int(milestone["owned"]), int(milestone["multiplier"])]
		var button: Button = row["button"]
		var amount := _buy_amount(id)
		var cost: String = state.bulk_cost(id, amount).to_display_string()
		button.text = cost if amount == 1 else "%d for %s" % [amount, cost]
		button.disabled = not state.can_buy_many(id, amount)

	_refresh_upgrades()
	_refresh_achievements()
	_refresh_story()
	_refresh_perks()
	_refresh_friends()
	_refresh_requests()
	_refresh_powers()
	_refresh_challenges()
	var gain: float = state.prestige_gain()
	_prestige_button.visible = state.can_prestige() or state.prestige_count > 0
	_prestige_button.text = "Collapse  +%d" % int(gain)
	_prestige_button.tooltip_text = "Collapse into a black hole for Dark Matter.\nNext Dark Matter at %s stardust this run." % state.next_dark_matter_target().to_display_string()
	_prestige_button.disabled = not state.can_prestige()
	_refresh_guide()


func _refresh_friends() -> void:
	_shard_label.text = str(state.star_shards)
	for id in _capsule_buttons:
		_capsule_buttons[id].disabled = not state.can_open_capsule(id)
	for def in _content["companions"]:
		var id: String = def["id"]
		var parts: Dictionary = _friend_tiles[id]
		var level: int = state.companion_level(id)
		var best: Dictionary = state.best_variant(id)
		if best.get("id", "") != parts["variant"]:
			parts["variant"] = best.get("id", "")
			parts["portrait"].material = CapsuleOpening.variant_material(best)
		parts["portrait"].texture = _load_icon(COMPANION_DIR + id + ".png" if level > 0 else UNKNOWN_ICON)
		parts["label"].text = "%s  Lv %d" % [def["name"], level] if level > 0 else ""
		if level == 0:
			parts["tile"].tooltip_text = "Not found yet (%s)" % def["rarity"]
			continue
		var found: Array = state.companion_variants(id).map(func(v: String) -> String: return state.variant_def(v).get("name", v))
		parts["tile"].tooltip_text = "%s (%s, %s)\n%s\nVariants: %s of %d" % [
			def["name"], def["rarity"], best.get("name", ""), def["description"], ", ".join(found), state.variant_defs.size()]


## The lowest milestone this generator has not reached yet, or {} when all are done.
func _next_milestone(generator_id: String) -> Dictionary:
	var best := {}
	for def in _content["milestones"]:
		if def["generator"] == generator_id and not state.is_milestone_achieved(def["id"]):
			if best.is_empty() or int(def["owned"]) < int(best["owned"]):
				best = def
	return best


func _select_award(id: String) -> void:
	_award_selected = id
	_refresh_achievements()


func _refresh_achievements() -> void:
	var earned := 0
	for def in _content["achievements"]:
		var tile: TextureRect = _achievement_tiles[def["id"]]
		var unlocked: bool = state.is_achievement_unlocked(def["id"])
		if unlocked:
			earned += 1
		var hidden: bool = not unlocked and def.get("secret", false)
		tile.texture = _load_icon(UNKNOWN_ICON) if hidden else _achievement_icon(def)
		tile.modulate = Color.WHITE if unlocked or hidden else Color(0.22, 0.2, 0.3)
		tile.tooltip_text = "%s\n%s" % [def["name"], def["description"]]
		if hidden:
			tile.tooltip_text = "???\nA secret. Keep exploring."
		elif not unlocked:
			tile.tooltip_text += "\n%s / %s" % [
				BigNumber.new(state.achievement_progress(def)).to_display_string(),
				BigNumber.new(float(def["amount"])).to_display_string()]
		else:
			tile.tooltip_text += "\nEarned!"
	var detail := "Earned %d of %d awards. Point at or click an award to see it." % [earned, _content["achievements"].size()]
	if _achievement_tiles.has(_award_selected):
		detail = _achievement_tiles[_award_selected].tooltip_text
	_award_detail.text = detail


func _refresh_story() -> void:
	for index in _story_tiles.size():
		var chapter: Dictionary = _content["story"][index]
		var tile: Button = _story_tiles[index]
		var open := _story_unlocked(chapter)
		tile.disabled = not open
		tile.text = chapter["title"] if open else ""
		tile.icon = _load_icon(STORY_DIR + chapter["id"] + ".jpg" if open else UNKNOWN_ICON)
		tile.tooltip_text = "" if open else "Unlocks: " + GameState.find_def(_content["achievements"], chapter["achievement"]).get("description", "")


## Shows buyable upgrades cheapest first, then a few locked ones as a preview.
func _refresh_upgrades() -> void:
	var shown: Array = state.buyable_upgrades()
	var locked: Array = []
	for def in _content["upgrades"]:
		var id: String = def["id"]
		if not state.is_upgrade_purchased(id) and not state.is_upgrade_unlocked(id):
			locked.append(id)
	state.sort_by_cost(locked)
	shown.append_array(locked.slice(0, LOCKED_PREVIEW))

	if shown != _shown_upgrades:
		_shown_upgrades = shown
		for id in _upgrade_buttons:
			_upgrade_buttons[id].visible = false
		for index in shown.size():
			var button: Button = _upgrade_buttons[shown[index]]
			button.visible = true
			_upgrade_grid.move_child(button, index)

	for id in shown:
		_refresh_upgrade_button(state.upgrade_def(id))
	var any_affordable := false
	for id in state.buyable_upgrades():
		if state.can_buy_upgrade(id):
			any_affordable = true
			break
	_buy_all_button.disabled = not any_affordable


func _refresh_upgrade_button(def: Dictionary) -> void:
	var id: String = def["id"]
	var button: Button = _upgrade_buttons[id]
	if not state.is_upgrade_unlocked(id):
		button.text = "Locked"
		button.tooltip_text = "%s\n%s\n%s" % [def["name"], def.get("description", ""), _requirement_text(def).capitalize()]
		button.disabled = true
	else:
		button.text = state.upgrade_cost(id).to_display_string()
		button.tooltip_text = "%s\n%s" % [def["name"], def.get("description", "")]
		button.disabled = not state.can_buy_upgrade(id)


func _requirement_text(def: Dictionary) -> String:
	var parts: Array[String] = []
	if def.has("requires_generator"):
		parts.append("%s x%d" % [_generator_name(def["requires_generator"]), int(def["requires_owned"])])
	if def.has("requires_source_owned"):
		parts.append("%s x%d" % [_generator_name(def["source"]), int(def["requires_source_owned"])])
	if def.has("requires_types_owned"):
		parts.append("%d kinds of generator" % int(def["requires_types_owned"]))
	return "needs " + ", ".join(parts)


func _refresh_perks() -> void:
	_perk_balance_label.text = "%d Dark Matter to spend" % int(state.available_dark_matter())
	for def in _content["perks"]:
		var id: String = def["id"]
		var button: Button = _perk_buttons[id]
		if state.is_perk_purchased(id):
			button.text = "%s  (owned)\n%s" % [def["name"], def["description"]]
			button.disabled = true
		else:
			button.text = "%s  ·  %d\n%s" % [def["name"], int(def["cost"]), def["description"]]
			button.disabled = not state.can_buy_perk(id)


## The ending: a full-screen card over the game. "Keep playing" closes it, and
## the game carries on as before.
func _show_ending() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.08, 0.07, 0.14, 0.92)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 50
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(640, 0)
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)

	var badge := TextureRect.new()
	badge.texture = _load_icon(UPGRADE_BADGE_DIR + "finale.png")
	badge.custom_minimum_size = Vector2(128, 128)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(badge)

	var title := Label.new()
	title.text = "The Big Bang"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 44)
	box.add_child(title)

	var story := Label.new()
	story.text = ("Every grain of stardust you gathered falls into a single point.\n"
		+ "For a moment there is nothing. Then there is light,\nand a new universe begins.")
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(story)

	var stats := Label.new()
	stats.text = "Time played: %s\nCollapses: %d\nStardust gathered: %s\nAchievements: %d of %d" % [
		GameState.duration_text(state.play_seconds),
		state.prestige_count,
		state.total_earned.to_display_string(),
		state.achieved_achievements.size(),
		_content["achievements"].size(),
	]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_color_override("font_color", Color(0.98, 0.9, 0.7))
	box.add_child(stats)

	var thanks := Label.new()
	thanks.text = "Thank you for playing."
	thanks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(thanks)

	var keep := Button.new()
	keep.text = "Keep playing"
	keep.custom_minimum_size = Vector2(220, 48)
	keep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	keep.pressed.connect(overlay.queue_free)
	box.add_child(keep)

	overlay.modulate.a = 0.0
	create_tween().tween_property(overlay, "modulate:a", 1.0, 1.5)


## Loads an icon, or the miner sprite if the file is missing (for example new content without art yet).
func _load_icon(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return load(FALLBACK_ICON)


## "tier", "synergy" or "global": picks the badge shown on an upgrade button.
func _upgrade_kind(def: Dictionary) -> String:
	if def.get("type", "multiplier") == "synergy":
		return "synergy"
	if def.get("type", "multiplier") == "finale":
		return "finale"
	if not def.has("target"):
		return "tier"
	if def["target"] == GameState.ALL_GENERATORS:
		return "global"
	return "tier"


func _generator_name(id: String) -> String:
	return state.generator_def(id).get("name", id)


func _milestone_name(id: String) -> String:
	return GameState.find_def(_content["milestones"], id).get("name", id)

