extends "res://scenes/minigames/minigame.gd"
## Slide the tiles back into the painting: click a tile next to the gap.

const N := 3
const TILE := 120.0
const ORIGIN := Vector2(50, 30)
const LIMIT := 150.0
const GAP_TILE := 8

var _image: Texture2D
var _tiles: Array[int] = []
var _moves := 0
var _elapsed := 0.0


func start() -> void:
	_image = tex("title.jpg")
	for i in N * N:
		_tiles.append(i)
	var previous := -1
	while _is_solved():
		for step in 60:
			var gap := _tiles.find(GAP_TILE)
			var options := _neighbours(gap).filter(func(p: int) -> bool: return p != previous)
			var pick: int = options[rng.randi_range(0, options.size() - 1)]
			previous = gap
			_swap(gap, pick)


func _neighbours(p: int) -> Array:
	var result: Array = []
	@warning_ignore("integer_division")
	var row := p / N
	var col := p % N
	if row > 0: result.append(p - N)
	if row < N - 1: result.append(p + N)
	if col > 0: result.append(p - 1)
	if col < N - 1: result.append(p + 1)
	return result


func _swap(a: int, b: int) -> void:
	var t := _tiles[a]
	_tiles[a] = _tiles[b]
	_tiles[b] = t


func _is_solved() -> bool:
	for i in _tiles.size():
		if _tiles[i] != i:
			return false
	return true


func _rect(p: int) -> Rect2:
	@warning_ignore("integer_division")
	return Rect2(ORIGIN + Vector2(p % N, p / N) * TILE, Vector2(TILE, TILE))


## The square middle of the painting, cut into N x N pieces.
func _source(tile: int) -> Rect2:
	var image_size := _image.get_size()
	var side := minf(image_size.x, image_size.y)
	var corner := (image_size - Vector2(side, side)) / 2.0
	var piece := side / N
	@warning_ignore("integer_division")
	return Rect2(corner + Vector2(tile % N, tile / N) * piece, Vector2(piece, piece))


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
	var gap := _tiles.find(GAP_TILE)
	for p in _neighbours(gap):
		if _rect(p).has_point(pos):
			_swap(gap, p)
			_moves += 1
			if _is_solved():
				finish(stars_for(-_moves, [-100000, -60, -35]))
			return


func _draw() -> void:
	for p in _tiles.size():
		var rect := _rect(p)
		if _tiles[p] == GAP_TILE:
			draw_rect(rect, Color(0.08, 0.06, 0.16))
		else:
			draw_texture_rect_region(_image, rect.grow(-2.0), _source(_tiles[p]))
	var side := minf(_image.get_size().x, _image.get_size().y)
	draw_texture_rect_region(_image, Rect2(450, 70, 150, 150), Rect2((_image.get_size() - Vector2(side, side)) / 2.0, Vector2(side, side)))
	draw_text("Goal", Vector2(450, 245), 16, Color(0.8, 0.8, 0.9), 150.0)
	draw_hud("Moves %d    %ds" % [_moves, ceili(LIMIT - _elapsed)])
