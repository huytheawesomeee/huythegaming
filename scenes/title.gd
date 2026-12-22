extends Control
## Title screen: painted background, title music and three save slots. Each slot
## shows its progress and starts or continues the game in that slot.

const Content = preload("res://core/content.gd")
const SaveSystem = preload("res://core/save_system.gd")
const GameState = preload("res://core/game_state.gd")
const Settings = preload("res://core/settings.gd")
const SettingsPanel = preload("res://scenes/settings_panel.gd")
const MAIN_SCENE := "res://scenes/main.tscn"

var _content: Dictionary
var _slot_list: VBoxContainer
var _delete_dialog: ConfirmationDialog
var _delete_slot := 0


func _ready() -> void:
	Settings.load_settings()
	_content = Content.load_all()
	# The game was called Cosmic Incremental; its saves lived in a folder of that name.
	SaveSystem.import_legacy_saves(OS.get_user_data_dir().get_base_dir().path_join("Cosmic Incremental"), "user://")

	var background := TextureRect.new()
	background.texture = load("res://art/sprites/title.jpg")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var music := AudioStreamPlayer.new()
	var stream: AudioStream = load("res://audio/music/title.mp3")
	stream.loop = true
	music.stream = stream
	music.bus = &"Music"
	add_child(music)
	music.play()

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	column.offset_left = -600
	column.offset_right = -40
	column.offset_top = 70
	column.offset_bottom = -40
	add_child(column)

	var title := Label.new()
	title.text = ProjectSettings.get_setting("application/config/name")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(1, 0.84, 0.55))
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.2))
	title.add_theme_constant_override("outline_size", 10)
	column.add_child(title)

	var tagline := Label.new()
	tagline.text = "Help Pip relight a fading universe."
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(tagline)

	_slot_list = VBoxContainer.new()
	_slot_list.add_theme_constant_override("separation", 12)
	column.add_child(_slot_list)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 12)
	column.add_child(bottom_row)
	var settings := Button.new()
	settings.text = "Settings"
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings.pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	bottom_row.add_child(settings)
	var quit := Button.new()
	quit.text = "Quit"
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit.custom_minimum_size = Vector2(0, 40)
	quit.pressed.connect(get_tree().quit)
	bottom_row.add_child(quit)

	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "Delete this save?"
	_delete_dialog.dialog_text = "This deletes everything in the slot. It cannot be undone."
	_delete_dialog.confirmed.connect(func() -> void:
		DirAccess.remove_absolute(SaveSystem.slot_path(_delete_slot))
		DirAccess.remove_absolute(SaveSystem.slot_path(_delete_slot) + ".tmp")
		_build_slots())
	add_child(_delete_dialog)

	_build_slots()


func _build_slots() -> void:
	for child in _slot_list.get_children():
		child.queue_free()
	for slot in range(1, SaveSystem.SLOT_COUNT + 1):
		var loaded := SaveSystem.load_game(SaveSystem.slot_path(slot), _content)
		var panel := PanelContainer.new()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		panel.add_child(row)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size = Vector2(200, 0)
		var unreadable := loaded.is_empty() and FileAccess.file_exists(SaveSystem.slot_path(slot))
		var summary := "Can't read this save. A new game keeps a copy of it." if unreadable else "Empty"
		info.text = "Slot %d\n%s" % [slot, slot_summary(loaded["state"]) if not loaded.is_empty() else summary]
		row.add_child(info)

		var play := Button.new()
		play.text = "New game" if loaded.is_empty() else "Continue"
		play.custom_minimum_size = Vector2(120, 44)
		play.pressed.connect(_start.bind(slot))
		row.add_child(play)

		if not loaded.is_empty():
			var delete := Button.new()
			delete.text = "Delete"
			delete.custom_minimum_size = Vector2(80, 44)
			delete.pressed.connect(func() -> void:
				_delete_slot = slot
				_delete_dialog.popup_centered())
			row.add_child(delete)
		_slot_list.add_child(panel)


## One or two lines of progress for a saved game.
func slot_summary(state) -> String:
	var chapter := ""
	for def in _content["story"]:
		if def["achievement"] == "" or def["achievement"] in state.achieved_achievements:
			chapter = def["title"]
	var played := GameState.duration_text(state.play_seconds)
	var line := "%s stardust  ·  %d collapses  ·  %s played" % [
		state.total_earned.to_display_string(), state.prestige_count, played]
	return line + "\nChapter: %s%s" % [chapter, "  ·  Finished!" if state.finished else ""]


func _start(slot: int) -> void:
	var main: Node = load(MAIN_SCENE).instantiate()
	main.save_path = SaveSystem.slot_path(slot)
	var tree := get_tree()
	tree.root.add_child(main)
	tree.current_scene = main
	queue_free()
