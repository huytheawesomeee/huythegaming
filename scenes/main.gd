extends Control
## Connects the game state to the UI: ticks the simulation, autosaves, handles
## buying and prestige, and adds feedback (count-up, pulses, floating text,
## squash, shake and sound) for purchases, milestones and achievements.

const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")
const Content = preload("res://core/content.gd")
const BigNumber = preload("res://core/big_number.gd")
const FloatingText = preload("res://scenes/floating_text.gd")

const SAVE_PATH := "user://save.json"
const AUTOSAVE_INTERVAL := 30.0
const COUNT_UP_SPEED := 6.0
const SFX_FILES := {
	"buy": "res://audio/buy.wav",
	"upgrade": "res://audio/upgrade.wav",
	"milestone": "res://audio/milestone.wav",
	"collapse": "res://audio/collapse.wav",
}
const GENERATOR_ICON := "res://art/sprites/miner.png"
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
## Perk id -> Button
var _perk_buttons: Dictionary = {}
var _perk_balance_label: Label
var _prestige_dialog: ConfirmationDialog
var _reset_dialog: ConfirmationDialog
## log10 of the displayed stardust. Moves towards the real value so numbers count up.
var _shown_log := 0.0
## Running tweens keyed by the node they animate, so a new one replaces the old.
var _tweens: Dictionary = {}
var _sfx: Dictionary = {}
var _buy_mode := 1

@onready var _margin: MarginContainer = $Margin
@onready var _currency_label: Label = $Margin/Root/Header
@onready var _stats_label: Label = $Margin/Root/Stats
@onready var _cosmos: Control = $Margin/Root/Columns/Left/Cosmos
@onready var _generator_list: VBoxContainer = $Margin/Root/Columns/Left/GeneratorsScroll/Generators
@onready var _upgrade_list: VBoxContainer = $Margin/Root/Columns/Side/Tabs/Upgrades/List
@onready var _milestones_label: Label = $Margin/Root/Columns/Side/Tabs/Milestones/Text
@onready var _achievements_label: Label = $Margin/Root/Columns/Side/Tabs/Achievements/Text
@onready var _tabs: TabContainer = $Margin/Root/Columns/Side/Tabs
@onready var _perk_list: VBoxContainer = $Margin/Root/Columns/Side/Tabs/DarkMatter/List
@onready var _prestige_button: Button = $Margin/Root/Columns/Side/PrestigeButton
@onready var _reset_button: Button = $Margin/Root/Columns/Side/ResetButton
@onready var _status_label: Label = $Margin/Root/StatusLabel


func _ready() -> void:
	_content = Content.load_all()
	_setup_sfx()

	var loaded := SaveSystem.load_game(SAVE_PATH, _content)
	if loaded.is_empty():
		state = GameState.new(_content)
		_status_label.text = "Starting a new game."
	else:
		state = loaded["state"]
		var elapsed := Time.get_unix_time_from_system() - float(loaded["saved_at"])
		var gained: RefCounted = state.apply_offline_progress(elapsed)
		state.take_new_milestones()
		state.check_achievements()
		state.take_new_achievements()
		_status_label.text = "Welcome back. You earned %s while away." % gained.to_display_string() if not gained.is_zero() else "Welcome back."

	_shown_log = _target_log()
	_build_buy_mode_toggle()
	_build_generator_rows()
	_build_upgrade_buttons()
	_build_perk_buttons()

	_prestige_dialog = ConfirmationDialog.new()
	_prestige_dialog.title = "Collapse into a black hole?"
	_prestige_dialog.confirmed.connect(_on_prestige_confirmed)
	add_child(_prestige_dialog)

	_reset_dialog = ConfirmationDialog.new()
	_reset_dialog.title = "Reset all progress?"
	_reset_dialog.dialog_text = "This deletes your save, including Dark Matter, perks, milestones and achievements.\nIt cannot be undone."
	_reset_dialog.confirmed.connect(_on_reset_confirmed)
	add_child(_reset_dialog)

	_prestige_button.pressed.connect(_on_prestige_pressed)
	_reset_button.pressed.connect(_reset_dialog.popup_centered)
	_refresh()


func _process(delta: float) -> void:
	state.advance(delta)
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		_save()
	_update_count_up(delta)
	_update_production_pulses(delta)
	_announce_milestones()
	_announce_achievements()
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state != null:
		_save()


# --- Setup ------------------------------------------------------------------

func _setup_sfx() -> void:
	for key in SFX_FILES:
		var player := AudioStreamPlayer.new()
		player.stream = load(SFX_FILES[key])
		add_child(player)
		_sfx[key] = player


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
		icon.texture = load(GENERATOR_ICON)
		icon.custom_minimum_size = Vector2(48, 48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.pivot_offset = Vector2(24, 24)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)

		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)

		var button := Button.new()
		button.custom_minimum_size = Vector2(260, 44)
		button.pressed.connect(_on_buy_generator_pressed.bind(id))
		row.add_child(button)

		_generator_list.add_child(row)
		_generator_rows[id] = {"label": label, "button": button, "icon": icon}
		_row_timers[id] = 0.0


func _build_upgrade_buttons() -> void:
	for def in _content["upgrades"]:
		var id: String = def["id"]
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 44)
		button.tooltip_text = def.get("description", "")
		button.pressed.connect(_on_buy_upgrade_pressed.bind(id))
		_upgrade_list.add_child(button)
		_upgrade_buttons[id] = button


func _build_perk_buttons() -> void:
	_tabs.set_tab_title(_perk_list.get_parent().get_index(), "Dark Matter")
	_perk_balance_label = Label.new()
	_perk_balance_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_perk_balance_label.custom_minimum_size = Vector2(360, 0)
	_perk_list.add_child(_perk_balance_label)
	for def in _content["perks"]:
		var id: String = def["id"]
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 52)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(_on_buy_perk_pressed.bind(id))
		_perk_list.add_child(button)
		_perk_buttons[id] = button


# --- Actions ----------------------------------------------------------------

func _on_buy_generator_pressed(id: String) -> void:
	var amount := _buy_amount(id)
	var cost_text: String = state.bulk_cost(id, amount).to_display_string()
	var button: Button = _generator_rows[id]["button"]
	if state.buy_many(id, amount):
		_status_label.text = "Bought %d %s." % [amount, _generator_name(id)]
		_play("buy")
		_squash(button)
		_float_at(_generator_rows[id]["label"], "-%s" % cost_text, COLOR_COST)
	_refresh()


func _on_buy_upgrade_pressed(id: String) -> void:
	var button: Button = _upgrade_buttons[id]
	if state.buy_upgrade(id):
		_status_label.text = "Upgraded: %s." % state.upgrade_def(id)["name"]
		_play("upgrade")
		_squash(button)
		_float_at(button, "Upgraded!", COLOR_GAIN)
	_refresh()


func _on_buy_perk_pressed(id: String) -> void:
	var button: Button = _perk_buttons[id]
	if state.buy_perk(id):
		_status_label.text = "Perk bought: %s." % state.perk_def(id)["name"]
		_play("upgrade")
		_squash(button)
		_float_at(button, "Perk!", COLOR_MILESTONE)
	_refresh()


func _on_prestige_pressed() -> void:
	var gain: float = state.prestige_gain()
	_prestige_dialog.dialog_text = (
		"You will gain %d Dark Matter (+%d%% production).\n"
		+ "Generators and upgrades reset. Milestones, perks and achievements are kept."
	) % [int(gain), int(round(state.dark_matter_bonus_per_unit() * gain * 100.0))]
	_prestige_dialog.popup_centered()


func _on_prestige_confirmed() -> void:
	var gain: float = state.prestige()
	if gain > 0.0:
		_status_label.text = "Collapsed. +%d Dark Matter." % int(gain)
		_play("collapse")
		_shake(10.0)
		_cosmos.pulse(1.0)
		_float_at(_cosmos, "+%d Dark Matter" % int(gain), COLOR_MILESTONE)
		_save()
	_refresh()


func _on_reset_confirmed() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	state = GameState.new(_content)
	_status_label.text = "Progress reset."
	_refresh()


func _announce_milestones() -> void:
	for id in state.take_new_milestones():
		var milestone_name := _milestone_name(id)
		_status_label.text = "Milestone reached: %s (production doubled)." % milestone_name
		_play("milestone")
		_shake(6.0)
		_float_at(_cosmos, "Milestone: %s" % milestone_name, COLOR_MILESTONE)


func _announce_achievements() -> void:
	for id in state.take_new_achievements():
		var achievement_name: String = _find_def(_content["achievements"], id).get("name", id)
		_status_label.text = "Achievement unlocked: %s." % achievement_name
		_play("milestone")
		_float_at(_cosmos, "Achievement: %s" % achievement_name, COLOR_GAIN)


func _save() -> void:
	if not SaveSystem.save_game(state, Time.get_unix_time_from_system(), SAVE_PATH):
		push_error("Failed to write save to %s" % SAVE_PATH)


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

	if state.production_per_second().is_zero():
		return
	_cosmos_timer += delta
	if _cosmos_timer >= 1.0:
		_cosmos_timer -= 1.0
		_cosmos.pulse(0.5)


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
func _float_at(control: Control, message: String, color: Color) -> void:
	var local: Vector2 = control.get_global_rect().get_center() - get_global_rect().position
	var label: Label = FloatingText.new()
	add_child(label)
	label.show_message(message, local - Vector2(0, control.size.y / 2.0), color)


func _replace_tween(owner_node: Object) -> Tween:
	if _tweens.has(owner_node) and _tweens[owner_node].is_valid():
		_tweens[owner_node].kill()
	var tween := create_tween()
	_tweens[owner_node] = tween
	return tween


# --- Refreshing the display -------------------------------------------------

func _refresh() -> void:
	_currency_label.text = "Stardust: %s" % _shown_currency_text()
	var production: RefCounted = state.production_per_second()
	_stats_label.text = "%s/s   |   Run: %s   |   Dark Matter: %d (%d to spend, +%d%% production)   |   Collapses: %d" % [
		production.to_display_string(),
		state.run_earned.to_display_string(),
		int(state.dark_matter),
		int(state.available_dark_matter()),
		int(round((state.global_multiplier() - 1.0) * 100.0)),
		state.prestige_count,
	]

	for def in _content["generators"]:
		var id: String = def["id"]
		var row: Dictionary = _generator_rows[id]
		var count: int = state.owned_count(id)
		var multiplier: float = state.generator_multiplier(id)
		var per_second: RefCounted = BigNumber.new(float(def["base_production"]) * multiplier)
		(row["label"] as Label).text = "%s  x%d  (%s/s each, x%.1f)" % [
			def["name"],
			count,
			per_second.to_display_string(),
			multiplier,
		]
		var button: Button = row["button"]
		var amount := _buy_amount(id)
		button.text = "Buy %d for %s" % [amount, state.bulk_cost(id, amount).to_display_string()]
		button.disabled = not state.can_buy_many(id, amount)

	for def in _content["upgrades"]:
		_refresh_upgrade_button(def)

	_milestones_label.text = _milestone_text()
	_achievements_label.text = _achievement_text()
	_refresh_perks()
	var gain: float = state.prestige_gain()
	_prestige_button.text = "Collapse into Black Hole (+%d Dark Matter)\nNext Dark Matter at %s run stardust" % [
		int(gain),
		state.next_dark_matter_target().to_display_string(),
	]
	_prestige_button.disabled = not state.can_prestige()


func _refresh_upgrade_button(def: Dictionary) -> void:
	var id: String = def["id"]
	var button: Button = _upgrade_buttons[id]
	if state.is_upgrade_purchased(id):
		button.text = "%s - purchased" % def["name"]
		button.disabled = true
	elif not state.is_upgrade_unlocked(id):
		button.text = "%s - requires %s x%d" % [def["name"], _generator_name(def["requires_generator"]), int(def["requires_owned"])]
		button.disabled = true
	else:
		button.text = "%s - %s" % [def["name"], state.upgrade_cost(id).to_display_string()]
		button.disabled = not state.can_buy_upgrade(id)


func _refresh_perks() -> void:
	_perk_balance_label.text = (
		"%d Dark Matter to spend. Spending it does not lower its production bonus.\n"
		+ "Perks are permanent."
	) % int(state.available_dark_matter())
	for def in _content["perks"]:
		var id: String = def["id"]
		var button: Button = _perk_buttons[id]
		if state.is_perk_purchased(id):
			button.text = "%s - owned\n%s" % [def["name"], def["description"]]
			button.disabled = true
		else:
			button.text = "%s - %d Dark Matter\n%s" % [def["name"], int(def["cost"]), def["description"]]
			button.disabled = not state.can_buy_perk(id)


func _milestone_text() -> String:
	var lines: Array[String] = ["Kept after a collapse:"]
	for def in _content["milestones"]:
		var id: String = def["id"]
		if state.is_milestone_achieved(id):
			lines.append("[done] %s - %s x%d" % [def["name"], _generator_name(def["generator"]), int(def["multiplier"])])
		else:
			lines.append("%s - %s %d/%d owned" % [
				def["name"],
				_generator_name(def["generator"]),
				state.owned_count(def["generator"]),
				int(def["owned"]),
			])
	return "\n".join(lines)


func _achievement_text() -> String:
	var defs: Array = _content["achievements"]
	var lines: Array[String] = ["Unlocked %d of %d:" % [state.achieved_achievements.size(), defs.size()]]
	for def in defs:
		if state.is_achievement_unlocked(def["id"]):
			lines.append("[done] %s - %s" % [def["name"], def["description"]])
		else:
			lines.append("%s - %s (%s/%s)" % [
				def["name"],
				def["description"],
				BigNumber.new(state.achievement_progress(def)).to_display_string(),
				BigNumber.new(float(def["amount"])).to_display_string(),
			])
	return "\n".join(lines)


func _generator_name(id: String) -> String:
	return state.generator_def(id).get("name", id)


func _milestone_name(id: String) -> String:
	return _find_def(_content["milestones"], id).get("name", id)


func _find_def(defs: Array, id: String) -> Dictionary:
	for def in defs:
		if def["id"] == id:
			return def
	return {}
