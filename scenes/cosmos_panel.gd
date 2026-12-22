extends Control
## The animated scene at the top of the game: a painted planet and one icon for each kind of generator you own, circling the planet. Each
## generator sends a stardust dot into the planet when it produces, and the planet
## shows the stardust earned each second. Animations are Tweens, one CPU particle
## emitter and plain maths in _process, so they stay cheap.

const FloatingText = preload("res://scenes/floating_text.gd")
const SKY_SHADER = preload("res://scenes/sky.gdshader")
const PARTICLE_CAP := 14
const ORBIT_ICON := 56.0
const DOT_SIZE := 16.0
## Pokes this close together count as one streak; POKE_STREAK of them is the secret.
const POKE_GAP := 0.8
const POKE_STREAK := 10

## The size the scene is drawn for. A smaller panel (Desk Mode) shrinks the planet and orbits.
const FULL_SIZE := Vector2(760, 240)
const PLANET_SIZE := 150.0

## Emitted when the planet has been poked POKE_STREAK times in a row.
signal planet_poked
## Emitted on every click on the planet.
signal planet_clicked

var _planet: TextureRect
## Outfit ids shown on the planet.
var _worn: Array = []
var _sky: ShaderMaterial
var _sparkles: CPUParticles2D
var _star_texture: Texture2D
## id -> TextureRect, in the order the generators were added.
var _orbiters := {}
var _time := 0.0
var _pokes := 0
var _last_poke := -10.0
var _napper: TextureRect
var _zzz: Tween
var _lyric: Label
## Beats per minute while a dance party runs, else 0.
var _dance_bpm := 0.0


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(0, 240)

	var background := TextureRect.new()
	background.texture = load("res://art/sprites/background.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.z_index = -10
	_sky = ShaderMaterial.new()
	_sky.shader = SKY_SHADER
	background.material = _sky
	add_child(background)

	_star_texture = load("res://art/sprites/star.png")
	_planet = _sprite("res://art/sprites/planet.png", PLANET_SIZE)
	_planet.mouse_filter = Control.MOUSE_FILTER_STOP
	_planet.gui_input.connect(_on_planet_input)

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

	_lyric = Label.new()
	_lyric.theme_type_variation = &"HeadingLabel"
	_lyric.add_theme_font_size_override("font_size", 26)
	_lyric.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
	_lyric.add_theme_color_override("font_outline_color", Color(0.12, 0.1, 0.25))
	_lyric.add_theme_constant_override("outline_size", 10)
	_lyric.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lyric.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_lyric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lyric.z_index = 4
	_lyric.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_lyric.offset_top = 8.0
	add_child(_lyric)

	resized.connect(_layout)
	_layout()
	_start_idle_animations()


## light: 0 (nearly black) to 1 (fully relit). universe: its definition, or {} for the first one.
func set_sky(light: float, universe: Dictionary) -> void:
	var tint: Array = universe.get("tint", [1.0, 1.0, 1.0])
	_sky.set_shader_parameter("light", light)
	_sky.set_shader_parameter("hue_shift", float(universe.get("hue_shift", 0.0)))
	_sky.set_shader_parameter("tint", Vector3(tint[0], tint[1], tint[2]))
	# self_modulate, because the pulse and poke animations use modulate.
	_planet.self_modulate = Color(tint[0], tint[1], tint[2]) * lerpf(0.45, 1.0, light)
	_planet.self_modulate.a = 1.0


## Dresses the planet. An outfit picture is 1.6 times the planet's width, centred on it.
func set_outfits(ids: Array) -> void:
	if ids == _worn:
		return
	_worn = ids.duplicate()
	for child in _planet.get_children():
		child.queue_free()
	for id in ids:
		_add_outfit(id)
		if ResourceLoader.exists("res://art/sprites/outfits/%s_back.png" % id):
			_add_outfit(id + "_back").show_behind_parent = true


func _add_outfit(file_name: String) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = load("res://art/sprites/outfits/%s.png" % file_name)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_planet.add_child(picture)
	picture.anchor_left = -0.3
	picture.anchor_top = -0.3
	picture.anchor_right = 1.3
	picture.anchor_bottom = 1.3
	return picture


## "Ah... ah... CHOO!" Returns the seconds until the sneeze itself.
func sneeze() -> float:
	var wind_up := create_tween()
	for i in 2:
		wind_up.tween_callback(show_gain.bind("Ah..."))
		wind_up.tween_property(_planet, "scale", Vector2(1.08 + 0.06 * i, 1.08 + 0.06 * i), 0.7)
	wind_up.tween_callback(show_gain.bind("CHOO!"))
	wind_up.tween_callback(pulse.bind(2.0))
	wind_up.tween_property(_planet, "scale", Vector2(1.25, 0.8), 0.06)
	wind_up.tween_property(_planet, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	return 1.4


## Everything bounces to the beat under disco lights until stop_dance().
func start_dance(bpm: float) -> void:
	_dance_bpm = bpm
	_sky.set_shader_parameter("party", 1.0)


func stop_dance() -> void:
	_dance_bpm = 0.0
	_sky.set_shader_parameter("party", 0.0)
	_lyric.text = ""
	_layout()
	for icon in _orbiters.values():
		if icon != _napper:
			icon.rotation = 0.0


## Karaoke: shows the line, sung up to this share of its letters.
func show_lyric(line: String, sung: float) -> void:
	_lyric.text = line
	_lyric.visible_ratio = sung


func _sprite(path: String, side: float) -> TextureRect:
	return _texture_rect(load(path), side)


func _texture_rect(texture: Texture2D, side: float) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	# Expand mode first: otherwise the texture's own size is the minimum and wins.
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.custom_minimum_size = Vector2(side, side)
	node.size = Vector2(side, side)
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node


func _layout() -> void:
	if _planet == null:
		return
	var w := size.x
	var h := size.y
	var side := PLANET_SIZE * _fit().y
	_planet.custom_minimum_size = Vector2(side, side)
	_planet.size = Vector2(side, side)
	_place(_planet, Vector2(w * 0.5, h * 0.5))
	_sparkles.position = _planet.position + _planet.size / 2.0


func _fit() -> Vector2:
	return (size / FULL_SIZE).min(Vector2.ONE)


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


## Brightens the planet and fires a sparkle burst. Called on each production pulse.
func pulse(strength: float = 1.0) -> void:
	_sparkles.amount = maxi(4, int(PARTICLE_CAP * strength))
	_sparkles.restart()
	_sparkles.emitting = true
	var flash := create_tween()
	flash.tween_property(_planet, "modulate", Color(1.25, 1.2, 1.1), 0.08)
	flash.tween_property(_planet, "modulate", Color.WHITE, 0.4).set_trans(Tween.TRANS_SINE)


## Shows one orbiting icon for each generator id in icons (id -> Texture2D).
## Ids already shown keep their orbit; ids no longer owned (after a collapse) go.
func set_generators(icons: Dictionary) -> void:
	for id in _orbiters.keys():
		if not icons.has(id):
			_orbiters[id].queue_free()
			_orbiters.erase(id)
	for id in icons:
		if _orbiters.has(id):
			continue
		var icon := _texture_rect(icons[id], ORBIT_ICON)
		icon.pivot_offset = icon.size / 2.0
		_orbiters[id] = icon
	_process(0.0)


## Sends a stardust dot from that generator's icon into the planet.
func send_stardust(id: String) -> void:
	if not _orbiters.has(id):
		return
	var from: Vector2 = _orbiters[id].position + _orbiters[id].size / 2.0
	var dot := _texture_rect(_star_texture, DOT_SIZE)
	dot.modulate = Color(1.0, 0.9, 0.5)
	dot.z_index = 2
	dot.position = from - dot.size / 2.0
	var target := _planet_center() - dot.size / 2.0
	var tween := create_tween()
	tween.tween_property(dot, "position", target, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(dot, "scale", Vector2(0.4, 0.4), 0.55)
	tween.finished.connect(dot.queue_free)
	var bump := create_tween()
	bump.tween_property(_orbiters[id], "scale", Vector2(1.25, 1.25), 0.08)
	bump.tween_property(_orbiters[id], "scale", Vector2.ONE, 0.25)


## Shows "+amount" rising from the top of the planet.
func show_gain(text: String) -> void:
	var label: Label = FloatingText.new()
	label.z_index = 3
	add_child(label)
	label.show_message(text, _planet_center() - Vector2(0, _planet.size.y * 0.15), Color(0.95, 0.75, 0.3))


func _on_planet_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	planet_clicked.emit()
	_pokes = _pokes + 1 if _time - _last_poke <= POKE_GAP else 1
	_last_poke = _time
	var squish := create_tween()
	squish.tween_property(_planet, "scale", Vector2(1.12, 0.9), 0.06)
	squish.tween_property(_planet, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if _pokes < POKE_STREAK:
		return
	_pokes = 0
	var blush := create_tween()
	blush.tween_property(_planet, "modulate", Color(1.5, 0.75, 0.8), 0.15)
	blush.parallel().tween_property(_planet, "rotation", 0.25, 0.08)
	blush.tween_property(_planet, "rotation", -0.25, 0.12)
	blush.tween_property(_planet, "rotation", 0.0, 0.1)
	blush.tween_property(_planet, "modulate", Color.WHITE, 1.2)
	var label: Label = FloatingText.new()
	label.z_index = 3
	add_child(label)
	label.show_message("Hey!", _planet_center() - Vector2(0, _planet.size.y * 0.6), Color(1.0, 0.6, 0.7))
	planet_poked.emit()


## Pip (the Asteroid Miner icon) dozes off: tilted, dimmed, with "Z"s rising.
## Returns false if Pip isn't on screen to nap.
func start_nap() -> bool:
	if _napper != null or not _orbiters.has("asteroid_miner"):
		return false
	_napper = _orbiters["asteroid_miner"]
	_napper.rotation = 0.45
	_napper.modulate = Color(0.7, 0.7, 0.85)
	_zzz = create_tween().set_loops()
	_zzz.tween_callback(_float_z)
	_zzz.tween_interval(1.2)
	return true


## Wakes Pip with a stretch. Returns true if Pip was napping.
func end_nap() -> bool:
	if _napper == null:
		return false
	_zzz.kill()
	if is_instance_valid(_napper):
		_napper.modulate = Color.WHITE
		var stretch := _napper.create_tween()
		stretch.tween_property(_napper, "rotation", 0.0, 0.2)
		stretch.tween_property(_napper, "scale", Vector2(0.9, 1.3), 0.15)
		stretch.tween_property(_napper, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_napper = null
	return true


func _float_z() -> void:
	if not is_instance_valid(_napper):
		return
	var z := Label.new()
	z.text = "z" if randf() < 0.5 else "Z"
	z.theme_type_variation = &"HeadingLabel"
	z.add_theme_font_size_override("font_size", 28)
	z.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	z.add_theme_color_override("font_outline_color", Color(0.12, 0.1, 0.25))
	z.add_theme_constant_override("outline_size", 6)
	z.position = Vector2(_napper.size.x * 0.65, -8.0)
	_napper.add_child(z)
	var rise := z.create_tween()
	rise.tween_property(z, "position", z.position + Vector2(18, -34), 1.8)
	rise.parallel().tween_property(z, "modulate:a", 0.0, 1.8)
	rise.tween_callback(z.queue_free)


func _planet_center() -> Vector2:
	return _planet.position + _planet.size / 2.0


func _process(delta: float) -> void:
	_time += delta
	var beat := _time * _dance_bpm / 60.0
	if _dance_bpm > 0.0:
		_planet.position.y = (size.y - _planet.size.y) * 0.5 - absf(sin(PI * beat)) * 10.0
	var center := _planet_center()
	var fit := _fit()
	var i := 0
	for id in _orbiters:
		# Tilted ellipses: inner orbits are faster. Icons behind the planet draw under it.
		var rx := (105.0 + 28.0 * i) * fit.x
		var ry := (34.0 + 6.0 * i) * fit.y
		var angle := _time * 0.6 / (1.0 + i * 0.35) + i * 2.4
		var icon: TextureRect = _orbiters[id]
		icon.position = center + Vector2(cos(angle) * rx, sin(angle) * ry) - icon.size / 2.0
		icon.z_index = 1 if sin(angle) > 0.0 else -1
		if _dance_bpm > 0.0 and icon != _napper:
			icon.position.y -= absf(sin(PI * (beat + i * 0.5))) * 12.0
			icon.rotation = sin(PI * beat) * 0.3
		i += 1
