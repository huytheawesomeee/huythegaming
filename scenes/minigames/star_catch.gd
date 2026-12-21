extends "res://scenes/minigames/minigame.gd"
## Move Pip with the mouse to catch falling stars. Rocks cost 2.

const SECONDS := 30.0

var _pip: Texture2D
var _star: Texture2D
var _rock: Texture2D
var _x := AREA.x / 2.0
var _items: Array = []
var _spawn := 0.0
var _score := 0


func start() -> void:
	_pip = tex("generators/asteroid_miner.png")
	_star = tex("star.png")
	_rock = tex("planet.png")
	time_left = SECONDS


func _process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		finish(stars_for(_score, [8, 15, 22]))
		return
	_x = clampf(get_local_mouse_position().x, 30.0, AREA.x - 30.0)
	_spawn -= delta
	if _spawn <= 0.0:
		_spawn = rng.randf_range(0.35, 0.7)
		_items.append({
			"pos": Vector2(rng.randf_range(20.0, AREA.x - 20.0), -20.0),
			"speed": rng.randf_range(140.0, 220.0) + (SECONDS - time_left) * 4.0,
			"rock": rng.randf() < 0.25,
		})
	var catcher := Rect2(_x - 34.0, AREA.y - 72.0, 68.0, 52.0)
	var kept: Array = []
	for item in _items:
		item["pos"] = item["pos"] + Vector2(0.0, item["speed"] * delta)
		if catcher.has_point(item["pos"]):
			_score = maxi(0, _score + (-2 if item["rock"] else 1))
		elif item["pos"].y < AREA.y + 30.0:
			kept.append(item)
	_items = kept
	queue_redraw()


func _draw() -> void:
	for item in _items:
		if item["rock"]:
			draw_tex(_rock, item["pos"], 30.0, Color(0.55, 0.45, 0.4))
		else:
			draw_tex(_star, item["pos"], 28.0)
	draw_tex(_pip, Vector2(_x, AREA.y - 46.0), 64.0)
	draw_hud("Stars %d    %ds" % [_score, ceili(time_left)])
