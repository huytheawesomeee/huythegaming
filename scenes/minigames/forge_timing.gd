extends "res://scenes/minigames/minigame.gd"
## Click to stop the spark inside the gold zone. Five rounds; the zone shrinks and the spark speeds up.

const ROUNDS := 5
const BAR := Rect2(70, 190, 500, 28)

var _star: Texture2D
var _round := 0
var _pos := 0.0
var _dir := 1.0
var _center := 0.0
var _good := 0.0
var _points := 0
var _pause := 0.0
var _result := ""


func start() -> void:
	_star = tex("star.png")
	_new_zone()


func _new_zone() -> void:
	_good = 120.0 - _round * 18.0
	_center = rng.randf_range(BAR.position.x + _good, BAR.end.x - _good)
	_pos = 0.0
	_dir = 1.0


func _process(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			_round += 1
			if _round >= ROUNDS:
				finish(stars_for(_points, [4, 6, 8]))
				return
			_result = ""
			_new_zone()
	else:
		_pos += _dir * (0.55 + _round * 0.18) * delta
		if _pos > 1.0 or _pos < 0.0:
			_dir = -_dir
			_pos = clampf(_pos, 0.0, 1.0)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if click_at(event) == null or _pause > 0.0:
		return
	var miss := absf(BAR.position.x + _pos * BAR.size.x - _center)
	if miss < _good * 0.35 / 2.0:
		_points += 2
		_result = "Perfect!"
	elif miss < _good / 2.0:
		_points += 1
		_result = "Good"
	else:
		_result = "Miss"
	_pause = 0.8


func _draw() -> void:
	draw_rect(BAR, Color(0.15, 0.12, 0.3))
	draw_rect(Rect2(_center - _good / 2.0, BAR.position.y, _good, BAR.size.y), Color(1, 0.75, 0.3, 0.45))
	draw_rect(Rect2(_center - _good * 0.35 / 2.0, BAR.position.y, _good * 0.35, BAR.size.y), Color(1, 0.85, 0.4))
	draw_tex(_star, Vector2(BAR.position.x + _pos * BAR.size.x, BAR.get_center().y), 44.0)
	draw_text(_result, Vector2(0, 290), 34, Color(1, 0.88, 0.6), AREA.x)
	draw_text("Click when the spark is in the gold", Vector2(0, 150), 16, Color(0.8, 0.8, 0.9), AREA.x)
	draw_hud("Round %d/%d    Points %d" % [mini(_round + 1, ROUNDS), ROUNDS, _points])
