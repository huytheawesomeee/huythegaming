extends Control
## The animated scene at the top of the game: a painted planet that breathes and
## sways, a twinkling star, a slowly turning asteroid, and a sparkle burst that
## fires on each production pulse. Animations are Tweens and one CPU particle
## emitter, so they stay cheap.

const PARTICLE_CAP := 14

var _planet: TextureRect
var _star: TextureRect
var _asteroid: TextureRect
var _sparkles: CPUParticles2D


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(0, 240)

	var background := TextureRect.new()
	background.texture = load("res://art/sprites/background.png")
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	_asteroid = _sprite("res://art/sprites/asteroid.png", 52)
	_star = _sprite("res://art/sprites/star.png", 60)
	_planet = _sprite("res://art/sprites/planet.png", 170)

	_sparkles = CPUParticles2D.new()
	_sparkles.emitting = false
	_sparkles.one_shot = true
	_sparkles.explosiveness = 0.7
	_sparkles.amount = PARTICLE_CAP
	_sparkles.lifetime = 0.9
	_sparkles.direction = Vector2.ZERO
	_sparkles.spread = 180.0
	_sparkles.gravity = Vector2.ZERO
	_sparkles.initial_velocity_min = 40.0
	_sparkles.initial_velocity_max = 110.0
	_sparkles.scale_amount_min = 2.0
	_sparkles.scale_amount_max = 4.5
	_sparkles.color = Color(1.0, 0.85, 0.45)
	add_child(_sparkles)

	resized.connect(_layout)
	_layout()
	_start_idle_animations()


func _sprite(path: String, side: float) -> TextureRect:
	var node := TextureRect.new()
	node.texture = load(path)
	node.custom_minimum_size = Vector2(side, side)
	node.size = Vector2(side, side)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node


func _layout() -> void:
	if _planet == null:
		return
	var w := size.x
	var h := size.y
	_place(_planet, Vector2(w * 0.38, h * 0.52))
	_place(_star, Vector2(w * 0.82, h * 0.24))
	_place(_asteroid, Vector2(w * 0.8, h * 0.74))
	_sparkles.position = _planet.position + _planet.size / 2.0


func _place(node: Control, center: Vector2) -> void:
	node.position = center - node.size / 2.0
	node.pivot_offset = node.size / 2.0


func _start_idle_animations() -> void:
	# Planet: gentle breathing and a slow sway.
	var breathe := create_tween().set_loops()
	breathe.tween_property(_planet, "scale", Vector2(1.03, 1.03), 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	breathe.tween_property(_planet, "scale", Vector2.ONE, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var sway := create_tween().set_loops()
	sway.tween_property(_planet, "rotation", 0.04, 4.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sway.tween_property(_planet, "rotation", -0.04, 4.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# Star: twinkle.
	var twinkle := create_tween().set_loops()
	twinkle.tween_property(_star, "modulate:a", 0.45, 1.3).set_trans(Tween.TRANS_SINE)
	twinkle.tween_property(_star, "modulate:a", 1.0, 1.3).set_trans(Tween.TRANS_SINE)

	# Asteroid: slow turn.
	var turn := create_tween().set_loops()
	turn.tween_property(_asteroid, "rotation", TAU, 40.0).from(0.0)


## Brightens the planet and fires a sparkle burst. Called on each production pulse.
func pulse(strength: float = 1.0) -> void:
	_sparkles.amount = maxi(4, int(PARTICLE_CAP * strength))
	_sparkles.restart()
	_sparkles.emitting = true
	var flash := create_tween()
	flash.tween_property(_planet, "modulate", Color(1.25, 1.2, 1.1), 0.08)
	flash.tween_property(_planet, "modulate", Color.WHITE, 0.4).set_trans(Tween.TRANS_SINE)
