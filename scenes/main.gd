extends Control
## Connects the game state to the UI: ticks the simulation, autosaves, and handles buying and prestige.

const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")
const Content = preload("res://core/content.gd")
const BigNumber = preload("res://core/big_number.gd")

const SAVE_PATH := "user://save.json"
const AUTOSAVE_INTERVAL := 30.0

var state: RefCounted
var _content: Dictionary = {}
var _autosave_timer := 0.0
## Generator id -> {"label": Label, "button": Button}
var _generator_rows: Dictionary = {}
## Upgrade id -> Button
var _upgrade_buttons: Dictionary = {}
var _prestige_dialog: ConfirmationDialog

@onready var _currency_label: Label = $Margin/Root/Header
@onready var _stats_label: Label = $Margin/Root/Stats
@onready var _generator_list: VBoxContainer = $Margin/Root/Columns/GeneratorsScroll/Generators
@onready var _upgrade_list: VBoxContainer = $Margin/Root/Columns/Side/UpgradesScroll/Upgrades
@onready var _milestones_label: Label = $Margin/Root/Columns/Side/MilestonesLabel
@onready var _prestige_button: Button = $Margin/Root/Columns/Side/PrestigeButton
@onready var _reset_button: Button = $Margin/Root/Columns/Side/ResetButton
@onready var _status_label: Label = $Margin/Root/StatusLabel


func _ready() -> void:
	_content = Content.load_all()
	var loaded := SaveSystem.load_game(SAVE_PATH, _content)
	if loaded.is_empty():
		state = GameState.new(_content)
		_status_label.text = "Starting a new game."
	else:
		state = loaded["state"]
		var elapsed := Time.get_unix_time_from_system() - float(loaded["saved_at"])
		var gained: RefCounted = state.apply_offline_progress(elapsed)
		state.take_new_milestones()
		_status_label.text = "Welcome back. You earned %s while away." % gained.to_display_string() if not gained.is_zero() else "Welcome back."

	_build_generator_rows()
	_build_upgrade_buttons()

	_prestige_dialog = ConfirmationDialog.new()
	_prestige_dialog.title = "Collapse into a black hole?"
	_prestige_dialog.confirmed.connect(_on_prestige_confirmed)
	add_child(_prestige_dialog)

	_prestige_button.pressed.connect(_on_prestige_pressed)
	_reset_button.pressed.connect(_on_reset_pressed)
	_refresh()


func _process(delta: float) -> void:
	state.advance(delta)
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		_save()
	_announce_milestones()
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state != null:
		_save()


# --- Building the lists -----------------------------------------------------

func _build_generator_rows() -> void:
	for def in _content["generators"]:
		var id: String = def["id"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)

		var button := Button.new()
		button.custom_minimum_size = Vector2(300, 44)
		button.pressed.connect(_on_buy_generator_pressed.bind(id))
		row.add_child(button)

		_generator_list.add_child(row)
		_generator_rows[id] = {"label": label, "button": button}


func _build_upgrade_buttons() -> void:
	for def in _content["upgrades"]:
		var id: String = def["id"]
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 44)
		button.tooltip_text = def.get("description", "")
		button.pressed.connect(_on_buy_upgrade_pressed.bind(id))
		_upgrade_list.add_child(button)
		_upgrade_buttons[id] = button


# --- Actions ----------------------------------------------------------------

func _on_buy_generator_pressed(id: String) -> void:
	if state.buy(id):
		_status_label.text = "Bought %s." % _generator_name(id)
	_refresh()


func _on_buy_upgrade_pressed(id: String) -> void:
	if state.buy_upgrade(id):
		_status_label.text = "Upgraded: %s." % state.upgrade_def(id)["name"]
	_refresh()


func _on_prestige_pressed() -> void:
	var gain: float = state.prestige_gain()
	_prestige_dialog.dialog_text = (
		"You will gain %d Dark Matter (+%d%% production).\n"
		+ "Generators and upgrades reset. Milestones are kept."
	) % [int(gain), int(round(state.dark_matter_bonus * gain * 100.0))]
	_prestige_dialog.popup_centered()


func _on_prestige_confirmed() -> void:
	var gain: float = state.prestige()
	if gain > 0.0:
		_status_label.text = "Collapsed. +%d Dark Matter." % int(gain)
		_save()
	_refresh()


func _on_reset_pressed() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	state = GameState.new(_content)
	_status_label.text = "Progress reset."
	_refresh()


func _announce_milestones() -> void:
	for id in state.take_new_milestones():
		_status_label.text = "Milestone reached: %s (production doubled)." % _milestone_name(id)


func _save() -> void:
	if not SaveSystem.save_game(state, Time.get_unix_time_from_system(), SAVE_PATH):
		push_error("Failed to write save to %s" % SAVE_PATH)


# --- Refreshing the display -------------------------------------------------

func _refresh() -> void:
	_currency_label.text = "Stardust: %s" % state.currency.to_display_string()
	_stats_label.text = "%s/s   |   Run: %s   |   Dark Matter: %d (+%d%% production)   |   Collapses: %d" % [
		state.production_per_second().to_display_string(),
		state.run_earned.to_display_string(),
		int(state.dark_matter),
		int(round((state.global_multiplier() - 1.0) * 100.0)),
		state.prestige_count,
	]

	for def in _content["generators"]:
		var id: String = def["id"]
		var row: Dictionary = _generator_rows[id]
		var count: int = state.owned_count(id)
		(row["label"] as Label).text = "%s  x%d  (%s/s each, x%.1f)" % [
			def["name"],
			count,
			BigNumber.new(float(def["base_production"]) * state.generator_multiplier(id)).to_display_string(),
			state.generator_multiplier(id),
		]
		var button: Button = row["button"]
		button.text = "Buy for %s" % state.cost_of(id).to_display_string()
		button.disabled = not state.can_buy(id)

	for def in _content["upgrades"]:
		_refresh_upgrade_button(def)

	_milestones_label.text = _milestone_text()
	_prestige_button.text = "Collapse into Black Hole (+%d Dark Matter)" % int(state.prestige_gain())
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


func _milestone_text() -> String:
	var lines: Array[String] = ["Milestones (permanent):"]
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


func _generator_name(id: String) -> String:
	return state.generator_def(id).get("name", id)


func _milestone_name(id: String) -> String:
	for def in _content["milestones"]:
		if def["id"] == id:
			return def["name"]
	return id
