extends PanelContainer
## Desk Mode: shrinks the game to a small strip above the taskbar that stays on top
## of other windows. This panel is the strip's left side (stardust, Buy, Expand);
## the space picture fills the rest. It hides the rest of the game screen rather
## than rebuilding it, and puts everything back on leave().

signal buy_pressed
signal expand_pressed

const STRIP := Vector2i(900, 160)
## The strip runs beside other programs, so it draws less often.
const STRIP_FPS := 30

var active := false
var stardust: Label
var status: Label
var buy: Button
var _hidden: Array = []
var _margins: Dictionary = {}
var _cosmos_height := 0.0
var _window_before: Dictionary = {}


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(330, 0)
	tooltip_text = "Drag to move"
	mouse_default_cursor_shape = Control.CURSOR_MOVE
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	stardust = Label.new()
	stardust.theme_type_variation = &"HeadingLabel"
	stardust.add_theme_font_size_override("font_size", 28)
	box.add_child(stardust)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 14)
	status.add_theme_color_override("font_color", Color(0.72, 0.68, 0.82))
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(status)
	var row := HBoxContainer.new()
	box.add_child(row)
	for entry in [["", "Upgrades first, then the best generator you can afford", buy_pressed], ["Expand", "Back to the full game", expand_pressed]]:
		var button := Button.new()
		button.text = entry[0]
		button.tooltip_text = entry[1]
		button.custom_minimum_size = Vector2(0, 54)
		button.add_theme_font_size_override("font_size", 15)
		var target: Signal = entry[2]
		button.pressed.connect(func() -> void: target.emit())
		row.add_child(button)
	buy = row.get_child(0)
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	buy.expand_icon = true


## Says exactly what a press buys, or what to save up for.
func show_purchase(purchase: Dictionary, icon: Texture2D) -> void:
	buy.disabled = not purchase["can_buy"]
	buy.text = "%s %s\n%s stardust" % ["Buy" if purchase["can_buy"] else "Next:", purchase["label"], purchase["cost"].to_display_string()]
	buy.icon = icon


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_window().start_drag()


## The strip's place on a screen: bottom centre, bigger on high-resolution screens.
static func strip_rect(usable: Rect2i) -> Rect2i:
	var zoom := minf(maxf(1.0, usable.size.y / 1080.0), usable.size.x / float(STRIP.x))
	var strip_size := Vector2i(Vector2(STRIP) * zoom)
	return Rect2i(usable.position + Vector2i((usable.size.x - strip_size.x) / 2, usable.size.y - strip_size.y), strip_size)


## margin is the game screen's outer container and cosmos the space picture inside it.
func enter(margin: MarginContainer, cosmos: Control) -> void:
	if active:
		return
	active = true
	_hidden.clear()
	var keep: Control = cosmos
	while keep != margin:
		for sibling in keep.get_parent().get_children():
			if sibling is Control and sibling != keep and sibling != self and sibling.visible:
				_hidden.append(sibling)
				sibling.visible = false
		keep = keep.get_parent()
	for side in ["left", "top", "right", "bottom"]:
		_margins[side] = margin.get_theme_constant("margin_" + side)
		margin.add_theme_constant_override("margin_" + side, 4)
	_cosmos_height = cosmos.custom_minimum_size.y
	cosmos.custom_minimum_size.y = 0.0
	cosmos.size_flags_vertical = Control.SIZE_EXPAND_FILL
	visible = true

	var window := get_window()
	_window_before = {"mode": window.mode, "scale_size": window.content_scale_size}
	await _set_window_mode(window, Window.MODE_WINDOWED)
	_window_before["size"] = window.size
	_window_before["position"] = window.position
	window.borderless = true
	window.always_on_top = true
	window.content_scale_size = STRIP
	var rect := strip_rect(DisplayServer.screen_get_usable_rect(window.current_screen))
	window.size = rect.size
	window.position = rect.position
	Engine.max_fps = STRIP_FPS


func leave(margin: MarginContainer, cosmos: Control) -> void:
	# No size yet means enter() is still waiting for fullscreen to close.
	if not active or not _window_before.has("size"):
		return
	active = false
	visible = false
	for control in _hidden:
		control.visible = true
	for side in _margins:
		margin.add_theme_constant_override("margin_" + side, _margins[side])
	cosmos.custom_minimum_size.y = _cosmos_height
	cosmos.size_flags_vertical = Control.SIZE_FILL

	var window := get_window()
	window.always_on_top = false
	window.borderless = false
	window.content_scale_size = _window_before["scale_size"]
	window.size = _window_before["size"]
	window.position = _window_before["position"]
	Engine.max_fps = 0
	_set_window_mode(window, _window_before["mode"])


func _set_window_mode(window: Window, mode: Window.Mode) -> void:
	if window.mode == mode:
		return
	window.mode = mode
	# macOS animates in and out of fullscreen and ignores size changes until it is done.
	if OS.get_name() == "macOS":
		await get_tree().create_timer(1.0).timeout
