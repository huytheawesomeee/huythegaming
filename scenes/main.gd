extends Control
## Connects the game state to the UI: ticks the simulation, autosaves, and handles buying.

const GameState = preload("res://core/game_state.gd")
const SaveSystem = preload("res://core/save_system.gd")
const Content = preload("res://core/content.gd")

const SAVE_PATH := "user://save.json"
const AUTOSAVE_INTERVAL := 30.0

var state: RefCounted
var _definitions: Array = []
var _autosave_timer := 0.0

@onready var _currency_label: Label = $Layout/CurrencyLabel
@onready var _rate_label: Label = $Layout/RateLabel
@onready var _buy_button: Button = $Layout/BuyButton
@onready var _status_label: Label = $Layout/StatusLabel
@onready var _reset_button: Button = $Layout/ResetButton


func _ready() -> void:
	_definitions = Content.load_generators()
	var loaded := SaveSystem.load_game(SAVE_PATH, _definitions)
	if loaded.is_empty():
		state = GameState.new(_definitions)
		_status_label.text = "Starting a new game."
	else:
		state = loaded["state"]
		var elapsed := Time.get_unix_time_from_system() - float(loaded["saved_at"])
		var gained: RefCounted = state.apply_offline_progress(elapsed)
		_status_label.text = "Welcome back. You earned %s while away." % gained.to_display_string() if not gained.is_zero() else "Welcome back."

	_buy_button.pressed.connect(_on_buy_pressed)
	_reset_button.pressed.connect(_on_reset_pressed)
	_refresh()


func _process(delta: float) -> void:
	state.advance(delta)
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		_save()
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state != null:
		_save()


func _on_buy_pressed() -> void:
	var id: String = _definitions[0]["id"]
	if state.buy(id):
		_status_label.text = "Bought %s." % _definitions[0]["name"]
	_refresh()


func _on_reset_pressed() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	state = GameState.new(_definitions)
	_status_label.text = "Progress reset."
	_refresh()


func _save() -> void:
	if not SaveSystem.save_game(state, Time.get_unix_time_from_system(), SAVE_PATH):
		push_error("Failed to write save to %s" % SAVE_PATH)


func _refresh() -> void:
	var def: Dictionary = _definitions[0]
	var id: String = def["id"]
	_currency_label.text = "Stardust: %s" % state.currency.to_display_string()
	_rate_label.text = "%s/s" % state.production_per_second().to_display_string()
	_buy_button.text = "Buy %s (cost %s) - owned %d" % [
		def["name"],
		state.cost_of(id).to_display_string(),
		state.owned_count(id),
	]
	_buy_button.disabled = not state.can_buy(id)
