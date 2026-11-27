extends Screen
## The slime closet: six looks, opened by the total number of medals. Tap an
## open look to wear it; it's what races (and what your ghost looks like).


class LookCard extends Button:
	var book: RelayBook
	var look: Dictionary
	var t: float = 0.0

	func _init(b: RelayBook, l: Dictionary) -> void:
		book = b
		look = l
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(150, 150)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _process(dt: float) -> void:
		t += dt
		queue_redraw()

	func _draw() -> void:
		var open := book.open_looks().has(str(look["id"]))
		var worn := str(book.look()["id"]) == str(look["id"])
		var r := Rect2(Vector2.ZERO, size)
		Draw.rounded_rect(self, r, Pal.NAVY_SOFT if open else Pal.NAVY_DEEP, 18.0)
		if worn:
			Draw.rounded_outline(self, r.grow(-1.5), Pal.SLIME, 18.0, 3.0)
		var hop := 0.0 if App.reduced_motion() or not worn else absf(sin(t * 3.0)) * 10.0
		var k := 2.2
		draw_set_transform(Vector2(size.x * 0.5, size.y * 0.58 - hop), 0.0, Vector2(k, k))
		var sq := 1.0 if hop > 1.0 or App.reduced_motion() or not worn else 1.0 - 0.15 * (1.0 - absf(sin(t * 3.0)) * 8.0) / 8.0
		RelayArt.slime(self, Vector2.ZERO, look, 2.0 - sq, sq, 0.0, 1.0 if open else 0.35, t)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if UI.font_bold == null:
			return
		Draw.text(self, UI.font_bold, Vector2(size.x * 0.5, size.y - 42), str(look["name"]), UI.fs(19), Pal.INK if open else Pal.INK_SOFT)
		var sub := "Wearing" if worn else ("Tap to wear" if open else "%d medals" % int(look["opens_at"]))
		Draw.text(self, UI.font, Vector2(size.x * 0.5, size.y - 18), sub, UI.fs(16), Pal.SLIME if worn else Pal.INK_SOFT)


func _enter() -> void:
	App.set_state("HOME")
	var book := Progress.book(Save.data)
	var safe := UI.safe_area(12.0, 640.0)
	add_child(safe)
	var col := UI.vbox(10)
	safe.add_child(col)
	var head := UI.hbox(10)
	col.add_child(head)
	var back := UI.icon_button("home", 56.0, "secondary")
	back.name = "HomeButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home", {}))
	head.add_child(back)
	var title := UI.fit(UI.title("Slime closet", 30, Pal.INK))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var courses := UI.icon_button("grid", 56.0, "secondary")
	courses.name = "CoursesButton"
	courses.pressed.connect(func() -> void: App.go("courses", {}))
	head.add_child(courses)
	var count := UI.label("%d medals   ·   %d of %d looks" % [book.total_medals(), book.open_looks().size(), book.looks().size()], 18, Pal.INK_SOFT, true)
	count.name = "LookCount"
	col.add_child(count)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	var body := UI.vbox(10)
	body.add_child(grid)
	body.add_child(UI.body("Bronze for finishing a course, silver and gold for quick times. Medals open new looks.", 17, Pal.INK_SOFT))
	col.add_child(UI.scroll(body))
	for i in book.looks().size():
		var l: Dictionary = book.looks()[i]
		var card := LookCard.new(book, l)
		card.name = "Look%dButton" % (i + 1)
		card.disabled = not book.open_looks().has(str(l["id"]))
		var id := str(l["id"])
		card.pressed.connect(func() -> void:
			var bk := Progress.book(Save.data)
			if bk.set_look(id):
				Save.flush()
				Audio.play("pop", -4.0)
				App.go("closet", {}, true))
		grid.add_child(card)


func on_back() -> bool:
	App.go("home", {})
	return true
