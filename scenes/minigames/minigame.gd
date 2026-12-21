extends Control
## Base for the arcade mini games: a fixed play area drawn with _draw().
## A game calls finish(stars) once, with 0 to 3 stars; the arcade pays the shards.

signal finished(stars: int)

const AREA := Vector2(640, 400)
const SPRITES := "res://art/sprites/"

var rng := RandomNumberGenerator.new()
var time_left := 0.0
var _over := false


func _ready() -> void:
	rng.randomize()
	custom_minimum_size = AREA
	size = AREA
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	start()


## Set up the game. Games override this.
func start() -> void:
	pass


func finish(stars: int) -> void:
	if _over:
		return
	_over = true
	set_process(false)
	finished.emit(clampi(stars, 0, 3))


func is_over() -> bool:
	return _over


## One star for each threshold the score reaches.
static func stars_for(score: float, thresholds: Array) -> int:
	var stars := 0
	for threshold in thresholds:
		if score >= float(threshold):
			stars += 1
	return stars


static func tex(path: String) -> Texture2D:
	return load(SPRITES + path) as Texture2D


## A left click (or tap) in the play area, or null.
static func click_at(event: InputEvent) -> Variant:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return event.position
	return null


func draw_tex(texture: Texture2D, center: Vector2, px: float, tint := Color.WHITE) -> void:
	draw_texture_rect(texture, Rect2(center - Vector2(px, px) / 2.0, Vector2(px, px)), false, tint)


func draw_text(text: String, pos: Vector2, font_size := 18, color := Color.WHITE, width := -1.0) -> void:
	var align := HORIZONTAL_ALIGNMENT_LEFT if width < 0.0 else HORIZONTAL_ALIGNMENT_CENTER
	draw_string(get_theme_default_font(), pos, text, align, width, font_size, color)


func draw_hud(text: String) -> void:
	draw_text(text, Vector2(14, 26), 18, Color(1, 0.84, 0.55))
