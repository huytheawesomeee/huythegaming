extends "res://scenes/minigames/minigame.gd"
## Watch the planets light up, then click them in the same order. Each round adds one more.

const COLORS := [Color(1, 0.45, 0.4), Color(0.45, 0.7, 1), Color(0.5, 1, 0.55), Color(1, 0.85, 0.4)]
const POSITIONS := [Vector2(320, 100), Vector2(450, 215), Vector2(320, 330), Vector2(190, 215)]
const STEP := 0.6
const WIN_ROUNDS := 8

var _planet: Texture2D
var _sequence: Array[int] = []
var _typed := 0
var _showing := true
var _show_time := 0.0
var _lit := -1
var _lit_time := 0.0


func start() -> void:
	_planet = tex("planet.png")
	_next_round()


func _next_round() -> void:
	_sequence.append(rng.randi_range(0, 3))
	_typed = 0
	_showing = true
	_show_time = -0.8


func _process(delta: float) -> void:
	if _showing:
		_show_time += delta
		var step := int(floor(_show_time / STEP))
		_lit = -1
		if _show_time >= 0.0 and step < _sequence.size() and fmod(_show_time, STEP) < 0.4:
			_lit = _sequence[step]
		if step >= _sequence.size():
			_showing = false
	elif _lit_time > 0.0:
		_lit_time -= delta
		if _lit_time <= 0.0:
			_lit = -1
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var pos: Variant = click_at(event)
	if pos == null or _showing:
		return
	for k in 4:
		if POSITIONS[k].distance_to(pos) > 55.0:
			continue
		_lit = k
		_lit_time = 0.25
		if k != _sequence[_typed]:
			finish(stars_for(_sequence.size() - 1, [3, 5, 7]))
		else:
			_typed += 1
			if _typed == _sequence.size():
				if _sequence.size() >= WIN_ROUNDS:
					finish(3)
				else:
					_next_round()
		return


func _draw() -> void:
	for k in 4:
		var lit := k == _lit
		draw_tex(_planet, POSITIONS[k], 112.0 if lit else 100.0, COLORS[k] if lit else COLORS[k].darkened(0.6))
	draw_hud("Round %d    %s" % [_sequence.size(), "Watch..." if _showing else "Your turn"])
