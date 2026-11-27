extends TestCase
## Boots the real main scene headless and walks the whole flow: BOOT -> HOME
## -> PLAY (the first course, guided: TUTORIAL) -> the reference hops played
## through the screen's own finger handlers -> the finish card (medal, best
## run and its ghost saved) -> race again (the ghost races along; a finger
## held through a retry must lift first: T04) -> a run that runs out of time
## -> its replay -> pause (the clock stops) -> the app closed and reopened
## (CONTINUE, the ghost still there) -> the courses -> the closet -> settings
## -> reset progress.

var _main: Node


func _wait(cond: Callable, max_frames: int = 3000) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())


func _button(node_name: String) -> BaseButton:
	for n in tree.root.find_children(node_name, "BaseButton", true, false):
		if (n as BaseButton).is_visible_in_tree():
			return n
	return null


func _press(node_name: String) -> bool:
	var b := _button(node_name)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await tree.process_frame
	return true


func _disk() -> Dictionary:
	var store := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	return store.data


func _boot() -> void:
	App.reset_for_tests()
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	add(_main)


func _close_app() -> void:
	Save.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_main.queue_free()
	await tree.process_frame
	await tree.process_frame
	App.reset_for_tests()


func _on(screen: String) -> bool:
	return await _wait(func() -> bool: return App.screen_name == screen and not App.transitioning)


func _modal(n: String) -> bool:
	return await _wait(func() -> bool: return App.modal_count() > 0 and App.top_modal().name == n)


func _scr() -> Node:
	return App.current


func _sim() -> SlimeSim:
	return _scr().get("sim")


## Plays a plan through the race screen's finger handlers, watching the sim like a player watches the slime.
func _drive(plan: Array) -> bool:
	for st in plan:
		var w := int(st[0])
		var h := int(st[1])
		if not await _wait(func() -> bool: return _sim().done or (_sim().grounded and (_sim().vel.x == 0.0 or _sim().ground_kind == ">") and not _sim().held)):
			return false
		if _sim().done:
			return true
		var from := _sim().tick
		await _wait(func() -> bool: return _sim().tick >= from + w)
		_scr().call("finger_press", Vector2(200, 300))
		await _wait(func() -> bool: return _sim().done or _sim().hold_ticks >= h)
		_scr().call("finger_move", Vector2(200 + float(st[2]) / 4.0 * 70.0, 300))
		_scr().call("finger_release", Vector2(200, 300))
		await _wait(func() -> bool: return _sim().done or _sim().hops > 0 and not _sim().grounded or _sim().tick > from + w + h + 10)
	return true


func test_full_screen_flow_and_state_machine() -> void:
	Save.path_override = temp_path("flow")
	App.clock.synthetic = true
	App.clock.reset()
	Engine.time_scale = 4.0
	_boot()
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "boots to HOME")
	ok(App.state_log.has("BOOT>HOME"), "BOOT>HOME transition recorded")
	ok(await _press("PlayButton"), "PLAY")
	ok(await _on("race"), "the first course")
	eq(App.state, "TUTORIAL", "the first course is guided")
	eq(_sim().tick, 0, "the clock waits for the first press")
	for i in 20:
		await tree.process_frame
	eq(_sim().tick, 0, "still waiting")
	var lv: Dictionary = Progress.book(Save.data).level("first_hops")
	ok(await _drive(lv["plan"]), "the reference hops, by finger")
	ok(await _modal("FinishModal"), "the finish card")
	eq(_sim().result, "finished", "finished")
	eq(App.state, "RESULTS", "RESULTS")
	var bk := Progress.book(Save.data)
	ge(bk.medal("first_hops"), 1, "a medal")
	ok(bk.has_best("first_hops"), "the best run is kept")
	ok(bool(Save.data["tutorial_complete"]), "the guide is done")
	ok((_disk()["relay"]["best"] as Dictionary).has("first_hops"), "and it's on disk at once")
	ok(bk.unlocked("bounce_hill"), "the next course opened")
	var best_ticks := bk.best_ticks("first_hops")

	# ---- race again: the ghost races along; a held finger must lift first (T04)
	ok(await _press("AgainButton"), "Race again")
	ok(await _wait(func() -> bool: return App.modal_count() == 0 and _sim().tick == 0), "a fresh run at once")
	eq((_scr().get("_view").runners as Array).size(), 2, "with the best run's ghost")
	ne(_scr().get("ghost"), null, "the ghost is there")
	_scr().call("finger_press", Vector2(200, 300))
	await _wait(func() -> bool: return _sim().hold_ticks >= 20)
	gt(_sim().charge(), 0.3, "charging")
	_scr().call("retry")
	eq(_sim().charge(), 0.0, "a retry starts with an empty charge (T04)")
	ok(bool(_scr().get("need_lift")), "the finger still down has to lift")
	_scr().call("finger_press", Vector2(200, 300))
	for i in 10:
		await tree.process_frame
	no(_sim().held, "so it can't start charging")
	_scr().call("finger_release", Vector2(200, 300))
	no(bool(_scr().get("need_lift")), "lifted")

	# ---- a run that runs out of time, and its replay
	_scr().call("finger_press", Vector2(200, 300))
	_scr().call("finger_release", Vector2(200, 300))
	ok(await _modal("FailModal"), "out of time: the reason and a retry")
	eq(_sim().result, "time", "the 15 s limit")
	eq(App.state, "RESULTS", "RESULTS")
	eq(Progress.book(Save.data).best_ticks("first_hops"), best_ticks, "a failed run changes nothing")
	ok(await _press("ReplayButton"), "Watch replay")
	ok(await _on("replay"), "the replay")
	ok(await _wait(func() -> bool: return not bool(_scr().get("playing")), 6000), "it plays to the end")
	eq((_scr().get("you") as SlimeSim).result, "time", "rebuilt from its inputs, it runs out of time just the same")
	ok(await _press("RaceButton"), "back to racing")
	ok(await _on("race"), "the race")

	# ---- pause stops the clock
	_scr().call("finger_press", Vector2(200, 300))
	_scr().call("finger_release", Vector2(200, 300))
	await _wait(func() -> bool: return _sim().tick > 5)
	App.pause()
	eq(App.state, "PAUSED", "paused")
	ok(tree.paused, "the scene tree is frozen")
	var t := _sim().tick
	for i in 20:
		await tree.process_frame
	eq(_sim().tick, t, "the race clock stops")
	App.resume()
	ok(await _wait(func() -> bool: return App.state == "PLAYING"), "resumed")

	# ---- closed and reopened
	await _close_app()
	_boot()
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "reopened")
	ok(await _press("PlayButton"), "CONTINUE")
	ok(await _on("race"), "the race")
	eq(str(_scr().get("lid")), "first_hops", "the last course")
	ne(_scr().get("ghost"), null, "with its ghost")
	eq(Progress.book(Save.data).best_ticks("first_hops"), best_ticks, "the same best time")

	# ---- the courses and the closet
	App.go("courses", {})
	ok(await _on("courses"), "the courses")
	no(_button("Course2Button").disabled, "course 2 is open")
	ok(_button("Course3Button").disabled, "course 3 isn't")
	App.go("closet", {})
	ok(await _on("closet"), "the closet")
	var b := Progress.book(Save.data)
	if b.open_looks().has("grape"):
		ok(await _press("Look2Button"), "a new look")
		eq(Progress.book(Save.data).look()["id"], "grape", "worn")
		eq(str(_disk()["relay"]["look"]), "grape", "and saved")
	else:
		ok(_button("Look2Button").disabled, "the second look is still locked")

	# ---- settings
	App.go("home", {})
	ok(await _on("home"), "home")
	ok(await _press("SettingsButton"), "the gear")
	ok(await _modal("SettingsModal"), "the settings")

	# ---- reset progress
	Save.reset_progress()
	var b3 := Progress.book(Save.data)
	eq(b3.total_medals(), 0, "no medals after a reset")
	no(b3.has_best("first_hops"), "and no ghosts")

	Engine.time_scale = 1.0
	App.reset_for_tests()
	App.clock.synthetic = false
	App.clock.reset()
	Save.path_override = ""
