extends Screen
## Home: the title over a slime hopping a little course with its ghost, one big
## PLAY/CONTINUE button, the courses and the closet, and the settings.


class Demo extends Control:
	var _t: float = 0.0
	var look: Dictionary

	func _init(l: Dictionary) -> void:
		look = l
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 190)

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := 2.0
		var ground := h - 30.0
		var b := Pal.biome("meadow")
		Draw.rounded_rect(self, Rect2(16, ground, w - 32, 22), b["block"], 8.0)
		Draw.rounded_rect(self, Rect2(16, ground, w - 32, 8), b["top"], 4.0)
		var calm := App.reduced_motion()
		var period := 1.6
		for g in 2:
			var tt := fmod(_t + (0.0 if g == 0 else 0.25), period * 3.0)
			var hop := int(tt / period)
			var u := fmod(tt, period) / period
			var air := clampf((u - 0.35) / 0.65, 0.0, 1.0)
			var x0 := w * (0.18 + hop * 0.24)
			var x := x0 + air * w * 0.24
			var y := ground - sin(air * PI) * h * 0.55
			var sx := 1.0
			var sy := 1.0
			if not calm:
				if u < 0.35:
					sx = 1.0 + 0.3 * u / 0.35
					sy = 1.0 - 0.3 * u / 0.35
				else:
					sy = 1.0 + 0.2 * sin(air * PI)
					sx = 1.0 - 0.1 * sin(air * PI)
			if calm:
				x = w * (0.45 + g * 0.12)
				y = ground
			draw_set_transform(Vector2(x, y), 0.0, Vector2(k, k))
			RelayArt.slime(self, Vector2.ZERO, look, sx, sy, 1.0, 1.0 if g == 0 else 0.38)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	var book := Progress.book(Save.data)
	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)
	var top := UI.hbox(8)
	col.add_child(top)
	var badge := UI.badge("%d medals" % book.total_medals(), Pal.NAVY_SOFT, Pal.INK, 17)
	badge.name = "ProgressBadge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(badge)
	top.add_child(UI.spacer(true))
	var settings := UI.icon_button("gear", 56.0, "secondary")
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: Panels.open_settings())
	top.add_child(settings)
	var logo := UI.vbox(0)
	logo.name = "Logo"
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(logo)
	logo.add_child(UI.snug(UI.fit(UI.title("SLIME", 64.0 / UI.text_scale, Pal.SLIME)), 0.8))
	logo.add_child(UI.snug(UI.fit(UI.title("RELAY", 64.0 / UI.text_scale, Pal.PEACH)), 0.8))
	col.add_child(Demo.new(book.look()))
	var started := book.finished_count() > 0 or bool(Save.data["tutorial_complete"])
	var play := UI.button("CONTINUE" if started else "PLAY", "primary", "play")
	play.name = "PlayButton"
	play.custom_minimum_size.y = 80
	play.pressed.connect(func() -> void:
		App.go("race", {"level": str(book.s["last"]) if started else str(book.levels()[0]["id"])}))
	col.add_child(play)
	Fx.rise_in(play, 0.05)
	var row := UI.hbox(10)
	col.add_child(row)
	var courses := UI.button("Courses", "secondary", "grid")
	courses.name = "CoursesButton"
	courses.custom_minimum_size.y = 64
	courses.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	courses.pressed.connect(func() -> void: App.go("courses", {}))
	row.add_child(courses)
	var closet := UI.button("Closet", "secondary", "shirt")
	closet.name = "ClosetButton"
	closet.custom_minimum_size.y = 64
	closet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	closet.pressed.connect(func() -> void: App.go("closet", {}))
	row.add_child(closet)


func on_back() -> bool:
	return false
