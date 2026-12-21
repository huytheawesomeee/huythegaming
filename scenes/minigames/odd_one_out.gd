extends "res://scenes/minigames/minigame.gd"
## One planet is a slightly different colour. Find it! Each find makes the next one harder.
## A wrong click costs 2 seconds.

const SECONDS := 20.0
const GRID := 4
const CELL := 86.0

var _planet: Texture2D
var _odd := 0
var _base := Color.WHITE
var _tint := Color.WHITE
var _found := 0


func start() -> void:
	_planet = tex("planet.png")
	time_left = SECONDS
	_new_round()


func _new_round() -> void:
	_odd = rng.randi_range(0, GRID * GRID - 1)
	var hue := rng.randf()
	var difference := maxf(0.05, 0.25 - _found * 0.016)
	_base = Color.from_hsv(hue, 0.55, 0.95)
	_tint = Color.from_hsv(hue, 0.55, 0.95 - difference)


func _center(i: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2((AREA.x - GRID * CELL) / 2.0 + CELL / 2.0, 40.0 + CELL / 2.0) + Vector2(i % GRID, i / GRID) * CELL


func _process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		finish(stars_for(_found, [5, 9, 13]))
		return
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var pos: Variant = click_at(event)
	if pos == null:
		return
	for i in GRID * GRID:
		if _center(i).distance_to(pos) < CELL / 2.0:
			if i == _odd:
				_found += 1
				_new_round()
			else:
				time_left -= 2.0
			return


func _draw() -> void:
	for i in GRID * GRID:
		draw_tex(_planet, _center(i), 74.0, _tint if i == _odd else _base)
	draw_hud("Found %d    %ds" % [_found, ceili(maxf(time_left, 0.0))])
