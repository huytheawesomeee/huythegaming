extends ColorRect
## Pip's notebook: a page for every friend, event, universe and secret found, in
## four threads that together answer who put out the stars. Pages not found yet show a hint.

const THREADS := [["planet", "The planet"], ["crew", "The crew"], ["skies", "Other skies"], ["spark", "The spark"]]
const PAGE_COLOR := Color(0.16, 0.13, 0.27)

var _state: RefCounted
var _found: Array
var _list: VBoxContainer
var _scroll: ScrollContainer
var _tabs := {}


func open(state: RefCounted) -> void:
	_state = state
	_found = state.found_notes()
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
	var title := _label(column, "Pip's notebook", 34, Color(1, 0.84, 0.55), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var question := _label(column, "Who put out the stars?", 18, Color(0.75, 0.72, 0.85), false)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	for thread in THREADS:
		var pages: Array = state.note_defs.filter(func(def: Dictionary) -> bool: return def["thread"] == thread[0])
		var have := pages.filter(func(def: Dictionary) -> bool: return _found.has(def["id"])).size()
		var tab := Button.new()
		tab.toggle_mode = true
		tab.text = "%s  %d/%d" % [thread[1], have, pages.size()]
		tab.custom_minimum_size = Vector2(180, 44)
		tab.pressed.connect(_show_thread.bind(thread[0]))
		row.add_child(tab)
		_tabs[thread[0]] = tab
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(820, 420)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	_scroll.add_child(_list)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(160, 46)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(queue_free)
	column.add_child(close)
	_show_thread("spark")


## Found pages first, then the hints for the rest.
func _show_thread(thread: String) -> void:
	for key in _tabs:
		_tabs[key].button_pressed = key == thread
	for child in _list.get_children():
		child.queue_free()
	_scroll.scroll_vertical = 0
	var pages: Array = _state.note_defs.filter(func(def: Dictionary) -> bool: return def["thread"] == thread)
	for want_found in [true, false]:
		for def in pages:
			if _found.has(def["id"]) == want_found:
				_add_page(def, want_found)


func _add_page(def: Dictionary, is_found: bool) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PAGE_COLOR if is_found else PAGE_COLOR.darkened(0.45)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	_list.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	if is_found:
		_label(box, def["title"], 20, Color(1, 0.88, 0.65), true)
		_label(box, def["text"], 17, Color(0.93, 0.91, 0.98), false)
	else:
		var text: String = "? ? ?   " + def["hint"]
		if def.has("when"):
			var goal := int(def["when"]["amount"])
			text += "   (%d of %d)" % [mini(goal, int(_state.achievement_progress(def["when"]))), goal]
		_label(box, text, 16, Color(0.6, 0.57, 0.72), false)


func _label(parent: Control, text: String, font_size: int, font_color: Color, heading: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if heading:
		label.theme_type_variation = &"HeadingLabel"
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	parent.add_child(label)
	return label
