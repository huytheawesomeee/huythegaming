extends "res://scenes/minigames/minigame.gd"
## Stars flash for a moment. How many were there? Five rounds.

const ROUNDS := 5
const SHOW := 1.6
const FIELD := Rect2(40, 50, 560, 240)

var _star: Texture2D
var _round := 0
var _correct := 0
var _points: Array[Vector2] = []
var _count := 0
var _show := 0.0
var _choices: Array[int] = []
var _picked := -1
var _feedback := 0.0


func start() -> void:
	_star = tex("star.png")
	_new_round()


func _new_round() -> void:
	_count = rng.randi_range(6 + _round * 2, 10 + _round * 3)
	_points.clear()
	var tries := 0
	while _points.size() < _count and tries < 5000:
		tries += 1
		var p := Vector2(rng.randf_range(FIELD.position.x, FIELD.end.x), rng.randf_range(FIELD.position.y, FIELD.end.y))
		var free := true
		for q in _points:
			if q.distance_to(p) < 34.0:
				free = false
		if free:
			_points.append(p)
	_count = _points.size()
	_choices = [_count]
	var offsets := [-3, -2, -1, 1, 2, 3]
	while _choices.size() < 4:
		var c: int = _count + offsets[rng.randi_range(0, offsets.size() - 1)]
		if c > 0 and not _choices.has(c):
			_choices.append(c)
	_choices.sort()
	_picked = -1
	_show = SHOW


func _choice_rect(i: int) -> Rect2:
	return Rect2(70 + i * 130, 320, 110, 50)


func _process(delta: float) -> void:
	if _show > 0.0:
		_show -= delta
	elif _feedback > 0.0:
		_feedback -= delta
		if _feedback <= 0.0:
			_round += 1
			if _round >= ROUNDS:
				finish(stars_for(_correct, [2, 3, 5]))
				return
			_new_round()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var pos: Variant = click_at(event)
	if pos == null or _show > 0.0 or _feedback > 0.0:
		return
	for i in _choices.size():
		if _choice_rect(i).has_point(pos):
			_picked = _choices[i]
			if _picked == _count:
				_correct += 1
			_feedback = 1.2
			return


func _draw() -> void:
	if _show > 0.0 or _feedback > 0.0:
		for p in _points:
			draw_tex(_star, p, 28.0, Color.WHITE if _show > 0.0 else Color(1, 1, 1, 0.4))
	if _show <= 0.0:
		draw_text("How many stars?" if _feedback <= 0.0 else "There were %d" % _count, Vector2(0, 300), 20, Color(0.85, 0.85, 0.95), AREA.x)
		for i in _choices.size():
			var rect := _choice_rect(i)
			var color := Color(0.2, 0.17, 0.4)
			if _feedback > 0.0 and _choices[i] == _count:
				color = Color(0.25, 0.55, 0.3)
			elif _feedback > 0.0 and _choices[i] == _picked:
				color = Color(0.6, 0.25, 0.25)
			draw_rect(rect, color)
			draw_text(str(_choices[i]), rect.position + Vector2(0, 34), 24, Color.WHITE, rect.size.x)
	draw_hud("Round %d/%d    Right %d" % [mini(_round + 1, ROUNDS), ROUNDS, _correct])
