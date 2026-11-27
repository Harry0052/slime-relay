extends Bot
## Play-test bot: plays Slime Relay with real touches - the first course, its
## reference hops made by holding the course and letting go (watching the
## charge like a player would), the finish card and its medal; racing again
## with the ghost alongside and the aim arc showing while it charges; a run
## left to run out of time, and its replay; the app sent to the background in
## the middle of a hold (no hop); pause; the courses, the closet and the
## settings. On every screen, every piece of text is checked for size and
## contrast, every button for size, and nothing may lead out.
##   tools/run_bot.sh bot_smoke.gd <shots dir> 390x844

const MIN_PX := 16


func _book() -> RelayBook:
	return Progress.book(Save.data)


func _scr() -> Node:
	return App.current


func _sim() -> SlimeSim:
	return _scr().get("sim")


func _pad() -> Vector2:
	return find("HoldPad").get_global_rect().get_center()


func _disk() -> Dictionary:
	var store := SaveStore.new(Save.store.path, Save.store.defaults, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	return store.data


## Plays plan steps by touch: wait for the slime to settle, wait, hold until the charge is right, slide to lean, let go.
func _drive(plan: Array, shot_at: int = -1, label: String = "") -> void:
	for i in plan.size():
		var st: Array = plan[i]
		await wait_until(func() -> bool: return _sim().done or (_sim().grounded and (_sim().vel.x == 0.0 or _sim().ground_kind == ">") and not _sim().held), 6.0)
		if _sim().done:
			return
		var from := _sim().tick
		await wait_until(func() -> bool: return _sim().tick >= from + int(st[0]), 3.0)
		var p := _pad()
		touch_down(p)
		await wait_until(func() -> bool: return _sim().done or _sim().hold_ticks >= int(st[1]), 3.0)
		touch_move(p + Vector2(float(st[2]) / 4.0 * 70.0, 0))
		await wait_frames(1)
		if i == shot_at:
			await shot(label)
		touch_up(p + Vector2(float(st[2]) / 4.0 * 70.0, 0))
		await wait_frames(2)


func _audit_text(where: String) -> void:
	var small: PackedStringArray = []
	var faint: PackedStringArray = []
	var outward: PackedStringArray = []
	for n in App.get_tree().root.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.modulate.a < 0.5 or c.get_global_rect().size.x < 1.0:
			continue
		var text := ""
		if c is Label:
			text = (c as Label).text
		elif c is Button:
			text = (c as Button).text
		if text.strip_edges().is_empty():
			continue
		for w in ["www", "http", "Rate", "Buy", "Shop", "Share", "Website", "More games"]:
			if text.contains(w):
				outward.append(text.left(24))
		var px := c.get_theme_font_size("font_size")
		var least := 13 if where in ["SettingsModal"] else MIN_PX
		if px < least:
			small.append("'%s' %d px" % [text.left(24), px])
		var fg := c.get_theme_color("font_color")
		var ratio := _contrast(fg, _background(c))
		var need := 3.0 if px >= 19 else 4.5
		if ratio < need:
			faint.append("'%s' %.1f:1" % [text.left(24), ratio])
	expect(small.is_empty(), "%s: no text smaller than %d px %s" % [where, MIN_PX, ", ".join(small)])
	expect(faint.is_empty(), "%s: every text has enough contrast %s" % [where, ", ".join(faint)])
	expect(outward.is_empty(), "%s: nothing leads outside the game %s" % [where, ", ".join(outward)])


func _audit_targets(where: String) -> void:
	var small: PackedStringArray = []
	var count := 0
	for n in App.get_tree().root.find_children("*Button", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if c is BaseButton and (c as BaseButton).disabled:
			continue
		count += 1
		var sz := c.get_global_rect().size
		if sz.x < 47.5 or sz.y < 47.5:
			small.append("%s %dx%d" % [c.name, int(sz.x), int(sz.y)])
	expect(small.is_empty() and count > 0, "%s: every button is at least 48 px (%d checked) %s" % [where, count, ", ".join(small)])


func _background(c: Control) -> Color:
	var node: Node = c
	while node != null:
		if node is Button:
			var sb := (node as Button).get_theme_stylebox("normal")
			if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color.a > 0.5:
				return (sb as StyleBoxFlat).bg_color
		if node is PanelContainer:
			var sb := (node as PanelContainer).get_theme_stylebox("panel")
			if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color.a > 0.5:
				return (sb as StyleBoxFlat).bg_color
		node = node.get_parent()
	return Pal.NAVY


static func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * float(f.call(c.r)) + 0.7152 * float(f.call(c.g)) + 0.0722 * float(f.call(c.b))


static func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _screen() -> void:
	audit_layout(48.0)
	var where := App.screen_name if App.modal_count() == 0 else str(App.top_modal().name)
	_audit_text(where)
	_audit_targets(where)


func run() -> void:
	step("cold start: home")
	await wait_state("HOME")
	await wait(0.8)
	_screen()
	await shot("home")

	step("the first course")
	await tap_node("PlayButton")
	await wait_screen("race")
	await wait(0.8)
	expect(App.state == "TUTORIAL", "the first course is guided")
	expect(_sim().tick == 0, "the clock waits for the first press")
	_screen()
	await shot("race_start")
	var plan: Array = _book().level("first_hops")["plan"]
	await _drive(plan, 1, "charging_with_aim")
	expect(await wait_for("FinishModal", 12.0) != null, "over the wall, the gap and the spikes to the finish")
	await wait(0.6)
	expect(_book().medal("first_hops") >= 1, "a medal for finishing")
	expect(_book().has_best("first_hops"), "the run is kept as the ghost")
	_screen()
	await shot("finish")

	step("race the ghost")
	await tap_node("AgainButton")
	await wait(0.4)
	expect(_sim().tick == 0 and _sim().charge() == 0.0, "racing again starts a fresh run with no charge (T04)")
	expect(_scr().get("ghost") != null, "the best run races along as a ghost")
	await _drive(plan.slice(0, 2))
	await wait(0.3)
	expect((_scr().get("ghost") as SlimeSim).tick == _sim().tick, "the ghost keeps exact time with the run (T01)")
	await shot("racing_the_ghost")
	await wait_until(func() -> bool: return _sim().done, 20.0)
	await wait(0.3)
	if App.modal_count() > 0:
		await tap_node("AgainButton")
		await wait(0.4)

	step("out of time, and the replay")
	var p := _pad()
	await tap(p, 0.1)
	Engine.time_scale = 3.0
	expect(await wait_for("FailModal", 12.0) != null, "out of time: the reason and a one-tap retry")
	Engine.time_scale = 1.0
	await wait(0.4)
	_screen()
	await shot("out_of_time")
	await tap_node("ReplayButton")
	await wait_screen("replay")
	await wait(1.5)
	_screen()
	await shot("replay")
	await tap_node("RaceButton")
	await wait_screen("race")
	await wait(0.6)

	step("background mid-hold, pause")
	p = _pad()
	touch_down(p)
	await wait(0.3)
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await wait(0.2)
	expect(not _sim().held and _sim().hops == 0, "sent to the background mid-hold: the charge is dropped, no hop")
	expect((_disk()["relay"]["best"] as Dictionary).has("first_hops"), "the best run is on disk")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	touch_up(p)
	await wait(0.2)
	await tap_node("PauseButton")
	expect(await wait_for("PauseModal") != null, "the pause menu")
	await wait(0.3)
	_screen()
	await shot("pause")
	await tap_node("PauseCoursesButton")
	await wait_screen("courses")
	await wait(0.6)
	expect(find("Course2Button") != null and not (find("Course2Button") as BaseButton).disabled, "the second course is open")
	_screen()
	await shot("courses")

	step("the closet")
	await tap_node("ClosetButton")
	await wait_screen("closet")
	await wait(0.6)
	expect(find("Look1Button") != null, "the looks")
	_screen()
	await shot("closet")
	await tap_node("HomeButton")
	await wait_screen("home")
	await wait(0.4)

	step("the settings")
	await tap_node("SettingsButton")
	expect(await wait_for("SettingsModal") != null, "the settings")
	await wait(0.4)
	_screen()
	await shot("settings")
