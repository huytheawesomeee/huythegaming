extends Label
## A short message that rises and fades out, then frees itself. Used for "-cost",
## "Upgraded!" and milestone announcements.

const RISE := 56.0
const DURATION := 1.0


## Shows the message with its centre at the given position in the parent's space.
func show_message(message: String, at: Vector2, color: Color) -> void:
	text = message
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 22)
	add_theme_color_override("font_color", color)
	add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	add_theme_constant_override("outline_size", 6)
	reset_size()
	position = at - Vector2(size.x / 2.0, 0)

	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", position.y - RISE, DURATION).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 0.0, DURATION).set_delay(DURATION * 0.4)
	tween.finished.connect(queue_free)
