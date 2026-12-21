extends "res://scenes/minigames/minigame.gd"
## Flip cards to find the six pairs of robot friends in as few tries as you can.

const FRIENDS := ["bolt", "dot", "pebble", "frost", "wisp", "ember"]
const CARD := Vector2(92, 100)
const COLUMNS := 4
const GAP := 12.0

var _faces: Array[Texture2D] = []
var _cards: Array[int] = []
var _matched: Array[bool] = []
var _open: Array[int] = []
var _tries := 0
var _wait := 0.0


func start() -> void:
	for friend in FRIENDS:
		_faces.append(tex("companions/%s.png" % friend))
	for index in FRIENDS.size():
		_cards.append(index)
		_cards.append(index)
	for i in range(_cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := _cards[i]
		_cards[i] = _cards[j]
		_cards[j] = swap
	for i in _cards.size():
		_matched.append(false)


func _card_rect(i: int) -> Rect2:
	var width := COLUMNS * (CARD.x + GAP) - GAP
	var origin := Vector2((AREA.x - width) / 2.0, 44.0)
	@warning_ignore("integer_division")
	return Rect2(origin + Vector2((i % COLUMNS) * (CARD.x + GAP), (i / COLUMNS) * (CARD.y + GAP)), CARD)


func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_open.clear()
			queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var pos: Variant = click_at(event)
	if pos == null or _wait > 0.0:
		return
	for i in _cards.size():
		if not _card_rect(i).has_point(pos) or _matched[i] or _open.has(i):
			continue
		_open.append(i)
		if _open.size() == 2:
			_tries += 1
			if _cards[_open[0]] == _cards[_open[1]]:
				_matched[_open[0]] = true
				_matched[_open[1]] = true
				_open.clear()
				if not _matched.has(false):
					finish(stars_for(-_tries, [-16, -12, -9]))
			else:
				_wait = 0.8
		queue_redraw()
		return


func _draw() -> void:
	for i in _cards.size():
		var rect := _card_rect(i)
		var face_up := _matched[i] or _open.has(i)
		draw_rect(rect, Color(0.93, 0.88, 0.78) if face_up else Color(0.2, 0.17, 0.4))
		draw_rect(rect, Color(1, 0.84, 0.55, 0.6), false, 2.0)
		if face_up:
			draw_tex(_faces[_cards[i]], rect.get_center(), 84.0, Color(1, 1, 1, 0.55) if _matched[i] else Color.WHITE)
		else:
			draw_text("?", rect.position + Vector2(0, 62), 34, Color(1, 0.84, 0.55), CARD.x)
	draw_hud("Tries %d" % _tries)
