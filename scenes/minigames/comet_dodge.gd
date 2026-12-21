extends "res://scenes/minigames/minigame.gd"
## Steer the probe with the mouse and dodge comets for 25 seconds. Three hits and it's over.

const SECONDS := 25.0

var _ship: Texture2D
var _star: Texture2D
var _pos := Vector2(120, 200)
var _comets: Array = []
var _spawn := 0.0
var _lives := 3
var _hurt := 0.0
var _alive := 0.0


func start() -> void:
	_ship = tex("generators/orbital_probe.png")
	_star = tex("star.png")


func _process(delta: float) -> void:
	_alive += delta
	if _alive >= SECONDS:
		finish(_lives)
		return
	_hurt = maxf(0.0, _hurt - delta)
	var mouse := get_local_mouse_position()
	_pos = Vector2(clampf(mouse.x, 20.0, AREA.x - 20.0), clampf(mouse.y, 20.0, AREA.y - 20.0))
	_spawn -= delta
	if _spawn <= 0.0:
		_spawn = maxf(0.22, 0.75 - _alive * 0.02)
		_comets.append({
			"pos": Vector2(AREA.x + 30.0, rng.randf_range(15.0, AREA.y - 15.0)),
			"vel": Vector2(-(200.0 + _alive * 12.0) * rng.randf_range(0.8, 1.2), rng.randf_range(-40.0, 40.0)),
			"r": rng.randf_range(11.0, 17.0),
		})
	var kept: Array = []
	for comet in _comets:
		comet["pos"] = comet["pos"] + comet["vel"] * delta
		if _hurt <= 0.0 and comet["pos"].distance_to(_pos) < comet["r"] + 16.0:
			_lives -= 1
			_hurt = 1.0
			if _lives <= 0:
				finish(stars_for(_alive, [8, 16]))
				return
		elif comet["pos"].x > -60.0:
			kept.append(comet)
	_comets = kept
	queue_redraw()


func _draw() -> void:
	for comet in _comets:
		var r: float = comet["r"]
		draw_line(comet["pos"], comet["pos"] - comet["vel"] * 0.18, Color(0.6, 0.8, 1, 0.35), r)
		draw_tex(_star, comet["pos"], r * 2.4, Color(0.75, 0.88, 1))
	var blink := 0.35 if _hurt > 0.0 and int(_hurt * 10.0) % 2 == 0 else 1.0
	draw_tex(_ship, _pos, 48.0, Color(1, 1, 1, blink))
	draw_hud("Lives %d    %ds" % [_lives, ceili(SECONDS - _alive)])
