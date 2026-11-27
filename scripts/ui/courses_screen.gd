extends Screen
## The courses, biome by biome, each with its best medal and time and the
## gold and silver times to beat; the next course opens when the one before is
## finished. Beginner checkpoints can be switched on here as well as in the
## settings.


class CourseCard extends Button:
	var book: RelayBook
	var lid: String

	func _init(b: RelayBook, p: String) -> void:
		book = b
		lid = p
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(200, 92)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var open := book.unlocked(lid)
		var lv := book.level(lid)
		var r := Rect2(Vector2.ZERO, size)
		Draw.rounded_rect(self, r, Pal.NAVY_SOFT if open else Pal.NAVY_DEEP, 16.0)
		if open and book.medal(lid) == 0:
			Draw.rounded_outline(self, r.grow(-1), Pal.SLIME, 16.0, 2.5)
		if UI.font_display == null:
			return
		var ink := Pal.INK if open else Pal.INK_SOFT
		Draw.text(self, UI.font_display, Vector2(34, size.y * 0.5), str(book.index_of(lid) + 1), 30, ink)
		var name_x := 64.0
		draw_string(UI.font_bold, Vector2(name_x, 38), str(lv["name"]), HORIZONTAL_ALIGNMENT_LEFT, size.x - name_x - 70, UI.fs(20), ink)
		var sub := ""
		if not open:
			sub = "Finish course %d to open" % book.index_of(lid)
		elif book.has_best(lid):
			sub = "Best %.2f s  ·  gold %.1f s" % [book.best_ticks(lid) / 60.0, float(lv.get("gold", 0.0))]
		else:
			sub = "Gold %.1f s  ·  silver %.1f s" % [float(lv.get("gold", 0.0)), float(lv.get("silver", 0.0))]
		draw_string(UI.font, Vector2(name_x, 68), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - name_x - 70, UI.fs(16), Pal.INK_SOFT)
		var mc := Vector2(size.x - 38, size.y * 0.5)
		if open:
			RelayArt.medal(self, mc, 16.0, book.medal(lid))
		else:
			draw_set_transform(mc - Vector2(12, 12), 0.0, Vector2.ONE)
			KitIcon.paint(self, "lock", Pal.INK_SOFT)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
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
	var title := UI.fit(UI.title("Courses", 30, Pal.INK))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var closet := UI.icon_button("shirt", 56.0, "secondary")
	closet.name = "ClosetButton"
	closet.tooltip_text = "Slime closet"
	closet.pressed.connect(func() -> void: App.go("closet", {}))
	head.add_child(closet)
	var count := UI.label("%d of %d finished   ·   %d medals" % [book.finished_count(), book.levels().size(), book.total_medals()], 18, Pal.INK_SOFT, true)
	count.name = "CourseCount"
	col.add_child(count)
	var body := UI.vbox(10)
	col.add_child(UI.scroll(body))
	var first := ""
	for bi in GameData.db()["biomes"]:
		body.add_child(UI.label(str(bi["name"]), 22, Pal.biome(str(bi["id"]))["top"] if str(bi["id"]) != "sky" else Pal.PEACH, true))
		for l in book.levels():
			if str(l.get("biome", "")) != str(bi["id"]):
				continue
			var lid := str(l["id"])
			var card := CourseCard.new(book, lid)
			card.name = "Course%dButton" % (book.index_of(lid) + 1)
			card.disabled = not book.unlocked(lid)
			card.pressed.connect(func() -> void: App.go("race", {"level": lid}))
			body.add_child(card)
			if first == "" and book.unlocked(lid) and book.medal(lid) == 0:
				first = lid
	var tog := KitToggle.new(bool(Save.setting("checkpoints", false)))
	tog.name = "CheckpointsToggle"
	tog.toggled.connect(func(on: bool) -> void:
		Save.set_setting("checkpoints", on)
		Save.flush())
	var row := UI.row("Beginner checkpoints (a fall puts you back at the last flag)", tog, "flag")
	body.add_child(row)
	var target := first if first != "" else str(book.s["last"])
	var go := UI.button("Race %s" % str(book.level(target)["name"]), "primary", "play")
	go.name = "RaceNextButton"
	go.custom_minimum_size.y = 64
	go.pressed.connect(func() -> void: App.go("race", {"level": target}))
	col.add_child(go)


func on_back() -> bool:
	App.go("home", {})
	return true
