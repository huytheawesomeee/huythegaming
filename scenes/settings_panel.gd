extends ColorRect
## Settings overlay, opened from the title screen and the game. Changes apply at
## once and are saved when it closes.

const Settings = preload("res://core/settings.gd")


func _ready() -> void:
	color = Color(0.03, 0.02, 0.08, 0.9)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Settings"
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)
	_add_slider(box, "Music", "music")
	_add_slider(box, "Sound effects", "sfx")
	_add_toggle(box, "Fullscreen", "fullscreen")
	_add_toggle(box, "Show frame rate", "show_fps")
	var close := Button.new()
	close.text = "Done"
	close.custom_minimum_size = Vector2(0, 44)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus()


func _add_slider(box: Control, text: String, key: String) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(150, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Settings.values[key]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var amount := Label.new()
	amount.custom_minimum_size = Vector2(56, 0)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.text = _percent(slider.value)
	row.add_child(amount)
	slider.value_changed.connect(func(value: float) -> void:
		amount.text = _percent(value)
		Settings.set_value(key, value))
	box.add_child(row)


func _percent(value: float) -> String:
	return "Off" if value <= 0.0 else "%d%%" % roundi(value * 100.0)


func _add_toggle(box: Control, text: String, key: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.button_pressed = Settings.values[key]
	toggle.toggled.connect(func(on: bool) -> void: Settings.set_value(key, on))
	box.add_child(toggle)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Settings.save_settings()
	queue_free()
