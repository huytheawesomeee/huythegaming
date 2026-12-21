extends ColorRect
## Full-screen Star Capsule opening. The capsule drops in, then opens in a way
## that matches the friend's rarity:
## - common: a quick wobble and a pop;
## - rare: it spins up into the air and bursts in a ring of light;
## - epic: it rattles, the screen shakes, lightning flashes, then it cracks;
## - legendary: a long, slow build in gold, a double flash and falling gold.
## The friend then appears with its name, rarity and level. A shiny variant
## gets its recolour, a sparkle ring and its own line. "Yay!" closes it.

signal burst(rarity: String)

const CAPSULE := "res://art/sprites/capsule.png"
const SPARK := "res://art/sprites/ui/shard.png"
const PORTRAIT_DIR := "res://art/sprites/companions/"
const VARIANT_SHADER = preload("res://scenes/variant.gdshader")
const RARITY_COLORS := {
	"common": Color(0.8, 0.84, 0.9),
	"rare": Color(0.45, 0.72, 1.0),
	"epic": Color(0.78, 0.5, 1.0),
	"legendary": Color(1.0, 0.8, 0.32),
}

var _center := Vector2.ZERO
var _tint := Color.WHITE


## result is GameState.open_capsule()'s return value; def, capsule and variant are definitions.
func play(result: Dictionary, def: Dictionary, capsule: Dictionary = {}, variant: Dictionary = {}) -> void:
	color = Color(0.04, 0.03, 0.09, 0.0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	await get_tree().process_frame
	_center = size / 2.0
	var rarity: String = def["rarity"]
	_tint = RARITY_COLORS.get(rarity, Color.WHITE)
	create_tween().tween_property(self, "color:a", 0.93, 0.3)

	var shell := _sprite(CAPSULE, 240.0)
	var shell_tint: Array = capsule.get("tint", [1.0, 1.0, 1.0])
	shell.self_modulate = Color(shell_tint[0], shell_tint[1], shell_tint[2])
	shell.scale = Vector2(0.3, 0.3)
	shell.position.y -= 120.0
	var drop := create_tween()
	drop.tween_property(shell, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	drop.parallel().tween_property(shell, "position:y", shell.position.y + 120.0, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await drop.finished

	match rarity:
		"rare":
			await _open_rare(shell)
		"epic":
			await _open_epic(shell)
		"legendary":
			await _open_legendary(shell)
		_:
			await _open_common(shell)
	_reveal(result, def, variant)


func _open_common(shell: TextureRect) -> void:
	await _wobble(shell, 6, 0.07, 0.6).finished
	burst.emit("common")
	_flash(0.6, 0.4)
	_pop_shell(shell)
	_sparks(16, 160.0, 360.0)


func _open_rare(shell: TextureRect) -> void:
	await _wobble(shell, 6, 0.08, 0.5).finished
	var spin := create_tween()
	spin.tween_property(shell, "rotation", TAU * 2.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	spin.parallel().tween_property(shell, "position:y", shell.position.y - 60.0, 0.9)
	spin.parallel().tween_property(shell, "self_modulate", shell.self_modulate * Color(1.6, 1.8, 2.2), 0.9)
	await spin.finished
	burst.emit("rare")
	_flash(0.75, 0.5)
	_pop_shell(shell)
	_ring(3.2, 0.9)
	_sparks(28, 220.0, 520.0)


func _open_epic(shell: TextureRect) -> void:
	await _wobble(shell, 14, 0.12, 1.3).finished
	_screen_shake(10.0, 0.6)
	for i in 3:
		_flash(0.9, 0.12, Color(1.0, 1.0, 1.0))
		await get_tree().create_timer(0.18).timeout
	burst.emit("epic")
	_flash(0.85, 0.6)
	_pop_shell(shell)
	_ring(3.6, 1.0)
	_ring(2.4, 0.7)
	_sparks(40, 240.0, 600.0)


func _open_legendary(shell: TextureRect) -> void:
	var warm := create_tween()
	warm.tween_property(self, "color", Color(0.16, 0.11, 0.03, 0.95), 2.2)
	var rise := create_tween()
	rise.tween_property(shell, "position:y", shell.position.y - 40.0, 2.2).set_trans(Tween.TRANS_SINE)
	rise.parallel().tween_property(shell, "self_modulate", Color(2.2, 1.9, 1.1), 2.2)
	await _wobble(shell, 20, 0.14, 2.2).finished
	burst.emit("legendary")
	_flash(1.0, 0.25, Color(1.0, 1.0, 0.9))
	await get_tree().create_timer(0.3).timeout
	_flash(0.9, 0.8)
	_screen_shake(14.0, 0.7)
	_pop_shell(shell)
	_ring(4.0, 1.2)
	_sparks(60, 260.0, 680.0)
	_gold_rain()
	var banner := _label(self, "LEGENDARY!", 64, _tint)
	banner.size = Vector2(size.x, 90.0)
	banner.position = Vector2(0.0, 40.0)
	banner.pivot_offset = banner.size / 2.0
	banner.scale = Vector2(2.5, 2.5)
	banner.modulate.a = 0.0
	var zoom := create_tween()
	zoom.tween_property(banner, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	zoom.parallel().tween_property(banner, "modulate:a", 1.0, 0.3)


## The friend appears in front of a soft, breathing glow in the rarity colour.
func _reveal(result: Dictionary, def: Dictionary, variant: Dictionary) -> void:
	var shiny := float(variant.get("boost", 1.0)) > 1.0
	var halo := _sprite("", 480.0)
	halo.texture = _glow_texture(_tint)
	halo.position.y -= 50.0
	halo.modulate.a = 0.0
	create_tween().tween_property(halo, "modulate:a", 0.9, 0.4)
	var breathe := create_tween().set_loops()
	breathe.tween_property(halo, "scale", Vector2(1.08, 1.08), 1.4).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(halo, "scale", Vector2.ONE, 1.4).set_trans(Tween.TRANS_SINE)

	var portrait := _sprite(PORTRAIT_DIR + def["id"] + ".png", 260.0)
	portrait.material = variant_material(variant)
	portrait.position.y -= 50.0
	portrait.scale = Vector2.ZERO
	create_tween().tween_property(portrait, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var bob := create_tween().set_loops()
	bob.tween_property(portrait, "position:y", portrait.position.y - 8.0, 1.2).set_trans(Tween.TRANS_SINE)
	bob.tween_property(portrait, "position:y", portrait.position.y, 1.2).set_trans(Tween.TRANS_SINE)
	if shiny:
		_shiny_orbit()

	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(560, 0)
	info.position = Vector2(_center.x - 280.0, _center.y + 95.0)
	info.add_theme_constant_override("separation", 6)
	info.modulate.a = 0.0
	add_child(info)
	_label(info, String(def["rarity"]).to_upper(), 16, _tint)
	_label(info, def["name"], 40, Color(1.0, 0.92, 0.75))
	var headline: String
	if result["new"]:
		headline = "A new friend!"
	elif result.get("new_variant", false):
		headline = "New look found!"
	else:
		headline = "Level %d!" % int(result["level"])
	_label(info, headline, 20, Color.WHITE)
	if shiny:
		_label(info, "Shiny %s: boost x%s" % [variant["name"], str(variant["boost"])], 18, Color(1.0, 0.75, 0.95))
	_label(info, def.get("description", ""), 15, Color(0.75, 0.72, 0.85))
	var close := Button.new()
	close.text = "Yay!"
	close.custom_minimum_size = Vector2(180, 46)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(queue_free)
	info.add_child(close)
	var show_info := create_tween()
	show_info.tween_interval(0.5)
	show_info.tween_property(info, "modulate:a", 1.0, 0.4)


## A shader material for a shiny variant, or null for Classic.
static func variant_material(variant: Dictionary) -> ShaderMaterial:
	if variant.is_empty() or float(variant.get("boost", 1.0)) <= 1.0:
		return null
	var material := ShaderMaterial.new()
	material.shader = VARIANT_SHADER
	var tint: Array = variant.get("tint", [1.0, 1.0, 1.0])
	material.set_shader_parameter("hue_shift", float(variant.get("hue_shift", 0.0)))
	material.set_shader_parameter("tint", Vector3(tint[0], tint[1], tint[2]))
	material.set_shader_parameter("rainbow", bool(variant.get("rainbow", false)))
	material.set_shader_parameter("shimmer", float(variant.get("shimmer", 0.0)))
	return material


# --- Effects ----------------------------------------------------------------

## Rocks the capsule side to side, harder each time, glowing toward the rarity colour.
func _wobble(shell: TextureRect, steps: int, max_angle: float, seconds: float) -> Tween:
	var tween := create_tween()
	for i in steps:
		var angle := max_angle * float(i + 1) / steps
		tween.tween_property(shell, "rotation", angle if i % 2 == 0 else -angle, seconds / steps)
	tween.parallel().tween_property(shell, "modulate", Color(1.0 + _tint.r * 0.6, 1.0 + _tint.g * 0.6, 1.0 + _tint.b * 0.6), seconds)
	return tween


func _pop_shell(shell: TextureRect) -> void:
	var gone := create_tween()
	gone.tween_property(shell, "scale", Vector2(1.8, 1.8), 0.25)
	gone.parallel().tween_property(shell, "modulate:a", 0.0, 0.25)


func _flash(strength: float, seconds: float, flash_color: Color = Color(-1, 0, 0)) -> void:
	var flash := ColorRect.new()
	var c := _tint if flash_color.r < 0.0 else flash_color
	flash.color = Color(c.r, c.g, c.b, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var tween := create_tween()
	tween.tween_property(flash, "color:a", strength, 0.06)
	tween.tween_property(flash, "color:a", 0.0, seconds)
	tween.tween_callback(flash.queue_free)


func _sparks(count: int, min_distance: float, max_distance: float) -> void:
	for i in count:
		var spark := _sprite(SPARK, randf_range(16.0, 38.0))
		spark.modulate = _tint.lerp(Color.WHITE, randf() * 0.5)
		var direction := Vector2.from_angle(randf() * TAU)
		var seconds := randf_range(0.7, 1.2)
		var fly := create_tween()
		fly.tween_property(spark, "position", spark.position + direction * randf_range(min_distance, max_distance), seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fly.parallel().tween_property(spark, "modulate:a", 0.0, seconds)
		fly.parallel().tween_property(spark, "rotation", randf_range(-3.0, 3.0), seconds)
		fly.tween_callback(spark.queue_free)


## An expanding ring of light around the capsule.
func _ring(scale_to: float, seconds: float) -> void:
	var ring := _sprite("", 200.0)
	ring.texture = _ring_texture(_tint)
	ring.scale = Vector2(0.2, 0.2)
	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector2(scale_to, scale_to), seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ring, "modulate:a", 0.0, seconds)
	tween.tween_callback(ring.queue_free)


func _screen_shake(strength: float, seconds: float) -> void:
	var tween := create_tween()
	var steps := int(seconds / 0.04)
	for i in steps:
		var falloff := 1.0 - float(i) / steps
		tween.tween_property(self, "position", Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * falloff, 0.04)
	tween.tween_property(self, "position", Vector2.ZERO, 0.04)


## Gold sparks drifting down from the top of the screen.
func _gold_rain() -> void:
	for i in 40:
		var spark := _sprite(SPARK, randf_range(12.0, 26.0))
		spark.modulate = Color(1.0, 0.85, 0.4)
		spark.position = Vector2(randf() * size.x, -40.0 - randf() * 300.0)
		var fall := create_tween()
		var seconds := randf_range(2.0, 3.5)
		fall.tween_property(spark, "position:y", size.y + 40.0, seconds)
		fall.parallel().tween_property(spark, "rotation", randf_range(-6.0, 6.0), seconds)
		fall.tween_callback(spark.queue_free)


## Little sparkles circling a shiny friend.
func _shiny_orbit() -> void:
	for i in 8:
		var spark := _sprite(SPARK, 22.0)
		spark.modulate = Color(1.0, 0.8, 1.0)
		var angle := TAU * i / 8.0
		var orbit := create_tween().set_loops()
		orbit.tween_method(func(t: float) -> void:
			spark.position = _center + Vector2(0, -50) + Vector2.from_angle(angle + t) * Vector2(160, 120) - spark.size / 2.0,
			0.0, TAU, 4.0)


func _glow_texture(tint: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(tint.r, tint.g, tint.b, 0.75))
	gradient.set_color(1, Color(tint.r, tint.g, tint.b, 0.0))
	return _radial(gradient)


func _ring_texture(tint: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.7, 0.85, 1.0])
	gradient.colors = PackedColorArray([Color(tint, 0.0), Color(tint, 0.0), Color(tint, 0.9), Color(tint, 0.0)])
	return _radial(gradient)


func _radial(gradient: Gradient) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## A centred, unscaled picture of the given width, its pivot in the middle.
func _sprite(path: String, width: float) -> TextureRect:
	var sprite := TextureRect.new()
	if not path.is_empty() and ResourceLoader.exists(path):
		sprite.texture = load(path)
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.size = Vector2(width, width)
	sprite.pivot_offset = sprite.size / 2.0
	sprite.position = _center - sprite.size / 2.0
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sprite)
	return sprite


func _label(parent: Control, text: String, font_size: int, font_color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if font_size >= 40:
		label.theme_type_variation = &"HeadingLabel"
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	parent.add_child(label)
	return label
