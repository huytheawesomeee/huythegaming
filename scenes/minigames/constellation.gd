extends "res://scenes/minigames/minigame.gd"
## Click the stars in order, 1 to 12, as fast as you can. A wrong star adds a second.

const COUNT := 12
const LIMIT := 30.0

var _star: Texture2D
var _points: Array[Vector2] = []
var _next := 0
var _elapsed := 0.0


func start() -> void:
	_star = tex("star.png")
	var tries := 0
	while _points.size() < COUNT:
		tries += 1
		var p := Vector2(rng.randf_range(40.0, AREA.x - 40.0), rng.randf_range(60.0, AREA.y - 30.0))
		var free := true
		for q in _points:
			if q.distance_to(p) < (70.0 if tries < 5000 else 30.0):
				free = false
		if free:
			_points.append(p)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= LIMIT:
		finish(0)
		return
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var pos: Variant = click_at(event)
	if pos == null:
		return
	if _points[_next].distance_to(pos) < 26.0:
		_next += 1
		if _next == COUNT:
			finish(stars_for(-_elapsed, [-LIMIT, -18.0, -12.0]))
		return
	for i in range(_next + 1, COUNT):
		if _points[i].distance_to(pos) < 26.0:
			_elapsed += 1.0


func _draw() -> void:
	for i in range(1, _next):
		draw_line(_points[i - 1], _points[i], Color(1, 0.84, 0.55, 0.8), 3.0)
	for i in COUNT:
		var done := i < _next
		draw_tex(_star, _points[i], 34.0 if done else 30.0, Color(1, 0.9, 0.5) if done else Color(0.8, 0.85, 1))
		draw_text(str(i + 1), _points[i] + Vector2(-20, -20), 15, Color.WHITE, 40.0)
	draw_hud("Next: %d    %.1fs" % [mini(_next + 1, COUNT), LIMIT - _elapsed])
