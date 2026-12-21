extends ColorRect
## Full-screen Star Capsule opening: the capsule drops in, shakes harder and
## glows in the rarity colour, bursts in a flash of stars, then the companion
## pops out with its name, rarity and new level. "Yay!" closes it.

signal burst

const CAPSULE := "res://art/sprites/capsule.png"
const SPARK := "res://art/sprites/ui/shard.png"
const PORTRAIT_DIR := "res://art/sprites/companions/"
const RARITY_COLORS := {
	"common": Color(0.8, 0.84, 0.9),
	"rare": Color(0.45, 0.72, 1.0),
	"epic": Color(0.78, 0.5, 1.0),
	"legendary": Color(1.0, 0.8, 0.32),
}

var _center := Vector2.ZERO


## result is GameState.open_capsule()'s return value; def is the companion's definition.
func play(result: Dictionary, def: Dictionary) -> void:
	color = Color(0.04, 0.03, 0.09, 0.0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	await get_tree().process_frame
	_center = size / 2.0
	var tint: Color = RARITY_COLORS.get(def["rarity"], Color.WHITE)

	var fade := create_tween()
	fade.tween_property(self, "color:a", 0.93, 0.3)

	# 1. The capsule drops in, then shakes harder and glows.
	var capsule := _sprite(CAPSULE, 240.0)
	capsule.scale = Vector2(0.3, 0.3)
	capsule.position.y -= 120.0
	var drop := create_tween()
	drop.tween_property(capsule, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	drop.parallel().tween_property(capsule, "position:y", capsule.position.y + 120.0, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await drop.finished

	var shake := create_tween()
	for i in 12:
		var strength := 0.04 + 0.02 * i
		shake.tween_property(capsule, "rotation", strength if i % 2 == 0 else -strength, 0.08)
	shake.parallel().tween_property(capsule, "modulate", Color(1.0 + tint.r, 1.0 + tint.g, 1.0 + tint.b), 0.96)
	await shake.finished

	# 2. Burst: flash, the capsule swells and fades, stars fly out.
	burst.emit()
	var flash := ColorRect.new()
	flash.color = Color(tint.r, tint.g, tint.b, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var pop := create_tween()
	pop.tween_property(flash, "color:a", 0.85, 0.08)
	pop.tween_property(flash, "color:a", 0.0, 0.6)
	var gone := create_tween()
	gone.tween_property(capsule, "scale", Vector2(1.8, 1.8), 0.25)
	gone.parallel().tween_property(capsule, "modulate:a", 0.0, 0.25)
	for i in 28:
		var star := _sprite(SPARK, randf_range(16.0, 38.0))
		star.modulate = tint.lerp(Color.WHITE, randf() * 0.5)
		var direction := Vector2.from_angle(randf() * TAU)
		var fly := create_tween()
		fly.tween_property(star, "position", star.position + direction * randf_range(220.0, 520.0), randf_range(0.7, 1.2)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fly.parallel().tween_property(star, "modulate:a", 0.0, 1.2)
		fly.parallel().tween_property(star, "rotation", randf_range(-3.0, 3.0), 1.2)
		fly.tween_callback(star.queue_free)

	# 3. The companion appears in front of a soft, breathing glow in the rarity colour.
	var halo := _sprite("", 480.0)
	halo.texture = _glow_texture(tint)
	halo.position.y -= 50.0
	halo.modulate.a = 0.0
	var glow := create_tween()
	glow.tween_property(halo, "modulate:a", 0.9, 0.4)
	var breathe := create_tween().set_loops()
	breathe.tween_property(halo, "scale", Vector2(1.08, 1.08), 1.4).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(halo, "scale", Vector2.ONE, 1.4).set_trans(Tween.TRANS_SINE)

	var portrait := _sprite(PORTRAIT_DIR + def["id"] + ".png", 260.0)
	portrait.position.y -= 50.0
	portrait.scale = Vector2.ZERO
	var appear := create_tween()
	appear.tween_property(portrait, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var bob := create_tween().set_loops()
	bob.tween_property(portrait, "position:y", portrait.position.y - 8.0, 1.2).set_trans(Tween.TRANS_SINE)
	bob.tween_property(portrait, "position:y", portrait.position.y, 1.2).set_trans(Tween.TRANS_SINE)

	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(560, 0)
	info.position = Vector2(_center.x - 280.0, _center.y + 95.0)
	info.add_theme_constant_override("separation", 6)
	info.modulate.a = 0.0
	add_child(info)
	_label(info, String(def["rarity"]).to_upper(), 16, tint)
	_label(info, def["name"], 40, Color(1.0, 0.92, 0.75))
	var headline := "A new friend!" if result["new"] else "Level %d!" % int(result["level"])
	_label(info, headline, 20, Color.WHITE)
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


func _glow_texture(tint: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(tint.r, tint.g, tint.b, 0.75))
	gradient.set_color(1, Color(tint.r, tint.g, tint.b, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## A centred, unscaled picture of the given width, its pivot in the middle.
func _sprite(path: String, width: float) -> TextureRect:
	var sprite := TextureRect.new()
	if ResourceLoader.exists(path):
		sprite.texture = load(path)
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.size = Vector2(width, width)
	sprite.pivot_offset = sprite.size / 2.0
	sprite.position = _center - sprite.size / 2.0
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sprite)
	return sprite


func _label(parent: Control, text: String, font_size: int, font_color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	parent.add_child(label)
