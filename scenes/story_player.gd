extends ColorRect
## Full-screen overlay that shows one story chapter: its title, a looping
## animated painting (art/story/<id>.ogv, over its still <id>.jpg) and its text. "Continue" closes it.
## A newly unlocked chapter also plays a short celebration tune.

const VIDEO_DIR := "res://art/story/"
const CELEBRATE_MUSIC := "res://audio/music/chapter.mp3"
const CELEBRATE_SECONDS := 12.0


func show_chapter(def: Dictionary, celebrate := false) -> void:
	if celebrate and ResourceLoader.exists(CELEBRATE_MUSIC):
		var music := AudioStreamPlayer.new()
		music.stream = load(CELEBRATE_MUSIC)
		music.bus = &"Music"
		add_child(music)
		music.play()
		# The track is a minute long; play its opening, then fade out.
		var fade := create_tween()
		fade.tween_interval(CELEBRATE_SECONDS)
		fade.tween_property(music, "volume_db", -40.0, 2.0)
		fade.tween_callback(music.stop)
	color = Color(0.05, 0.04, 0.1, 1.0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Above the orbiting generator icons, which use z_index to pass behind the planet.
	z_index = 50

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := Label.new()
	title.text = def["title"]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(1, 0.84, 0.55))
	box.add_child(title)

	# The still painting sits under the clip, so the chapter still shows a picture if video can't play.
	var frame := TextureRect.new()
	frame.custom_minimum_size = Vector2(640, 360)
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var still: String = VIDEO_DIR + def["id"] + ".jpg"
	if ResourceLoader.exists(still):
		frame.texture = load(still)
	box.add_child(frame)
	var path: String = VIDEO_DIR + def["id"] + ".ogv"
	if ResourceLoader.exists(path):
		var video := VideoStreamPlayer.new()
		video.stream = load(path)
		video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		video.expand = true
		video.loop = true
		video.autoplay = true
		frame.add_child(video)

	var text := Label.new()
	text.text = def["text"]
	text.custom_minimum_size = Vector2(640, 0)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

	var close := Button.new()
	close.text = "Continue"
	close.custom_minimum_size = Vector2(200, 44)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(queue_free)
	box.add_child(close)
