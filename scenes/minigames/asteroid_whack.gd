extends "res://scenes/minigames/minigame.gd"
## Tap the asteroids before they slip back down. Golden stars are worth 3.

const SECONDS := 25.0

var _rock: Texture2D
var _star: Texture2D
var _cell := -1
var _last := -1
var _golden := false
var _life := 0.0
var _life_max := 1.0
var _gap := 0.6
var _score := 0


func start() -> void:
	_rock = tex("planet.png")
	_star = tex("star.png")
	time_left = SECONDS


func _center(i: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(AREA.x / 2.0 + (i % 3 - 1) * 150.0, 115.0 + (i / 3) * 110.0)


func _process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		finish(stars_for(_score, [8, 14, 20]))
		return
	if _cell >= 0:
		_life -= delta
		if _life <= 0.0:
			_cell = -1
			_gap = rng.randf_range(0.15, 0.5)
	else:
		_gap -= delta
		if _gap <= 0.0:
			while _cell < 0 or _cell == _last:
				_cell = rng.randi_range(0, 8)
			_last = _cell
			_golden = rng.randf() < 0.12
			_life_max = lerpf(1.1, 0.55, 1.0 - time_left / SECONDS)
			_life = _life_max
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var pos: Variant = click_at(event)
	if pos != null and _cell >= 0 and _center(_cell).distance_to(pos) < 48.0:
		_score += 3 if _golden else 1
		_cell = -1
		_gap = rng.randf_range(0.15, 0.4)


func _draw() -> void:
	for i in 9:
		draw_circle(_center(i) + Vector2(0, 28), 46.0, Color(0.1, 0.08, 0.2))
	if _cell >= 0:
		var grow := clampf((_life_max - _life) / 0.12, 0.3, 1.0)
		if _golden:
			draw_tex(_star, _center(_cell), 80.0 * grow, Color(1, 0.85, 0.3))
		else:
			draw_tex(_rock, _center(_cell), 84.0 * grow, Color(0.75, 0.6, 0.5))
	draw_hud("Hits %d    %ds" % [_score, ceili(time_left)])
