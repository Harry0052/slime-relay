extends Bot
## Captures the store-listing screenshots at full device resolution (portrait).
##   tools/run_bot.sh bot_store_shots.gd store/screenshots 430x932
## (Helpers here must not be named _start or _finish: those belong to Bot.)

const SIZE := Vector2i(1290, 2796)


func _book() -> RelayBook:
	return Progress.book(Save.data)


func _scr() -> Node:
	return App.current


func _level(lid: String) -> Dictionary:
	return _book().level(lid)


## Finishes every course before this one with its reference run (courses open in order).
func _open_up_to(lid: String) -> void:
	var b := _book()
	for l in b.levels():
		if str(l["id"]) == lid:
			break
		if b.medal(str(l["id"])) == 0:
			var r := HopPlanner.play(b.track(str(l["id"])), b.tuning(), l["plan"])
			b.record(b.next_run_no(), str(l["id"]), r["sim"])
	Save.data["tutorial_complete"] = true
	Save.flush()


## A run of the course from inputs (a sloppy autopilot run, so the best-run ghost is ahead).
func _tape(lid: String, seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var r := HopPlanner.autopilot(_book().track(lid), _book().tuning(), rng)
	return (r["sim"] as SlimeSim).tape


## Opens a race and plays `tape` in it up to `secs`, then holds still for the picture.
func _stage(lid: String, tape: Array, secs: float, with_best: bool) -> void:
	_open_up_to(lid)
	if with_best and not _book().has_best(lid):
		var r := HopPlanner.play(_book().track(lid), _book().tuning(), _level(lid)["plan"])
		_book().record(_book().next_run_no(), lid, r["sim"])
		Save.flush()
	App.go("race", {"level": lid}, true)
	await wait_screen("race")
	await wait(0.6)
	var s := SlimeSim.new(_book().track(lid), _book().tuning(), false, tape)
	_scr().set("sim", s)
	var view: CourseView = _scr().get("_view")
	view.runners[0]["sim"] = s
	view.follow = s
	_scr().set("started", true)
	await wait_until(func() -> bool: return s.tick >= int(secs * 60.0) or s.done, 30.0)
	_scr().set("started", false)
	await wait(0.4)


func run() -> void:
	await wait_state("HOME")
	_open_up_to("bounce_hill")
	App.go("home", {}, true)
	await wait_screen("home")
	await wait(1.5)
	await shot_hires("01_slime_relay", SIZE)

	# hold to charge, slide to lean, the arc shows the landing
	App.go("race", {"level": "first_hops"}, true)
	await wait_screen("race")
	await wait(0.6)
	var pad := find("HoldPad").get_global_rect().get_center()
	touch_down(pad)
	await wait_until(func() -> bool: return (_scr().get("sim") as SlimeSim).hold_ticks >= 26, 3.0)
	touch_move(pad + Vector2(40, 0))
	await wait(0.15)
	await shot_hires("02_hold_and_let_go", SIZE)
	touch_up(pad + Vector2(40, 0))
	await wait(0.3)

	await _stage("bounce_hill", _tape("bounce_hill", 5), 3.1, true)
	await shot_hires("03_race_your_best_ghost", SIZE)
	await _stage("jelly_slide", _tape("jelly_slide", 3), 2.2, false)
	await shot_hires("04_slides_and_jelly_caves", SIZE)
	var fin := HopPlanner.play(_book().track("relay_finale"), _book().tuning(), _level("relay_finale")["plan"])
	await _stage("relay_finale", (fin["sim"] as SlimeSim).tape, 4.6, false)
	await shot_hires("05_trampolines_and_zappers", SIZE)

	# a gold medal and a new look
	_open_up_to("zap_tunnel")
	App.go("race", {"level": "zap_tunnel"}, true)
	await wait_screen("race")
	await wait(0.5)
	var ref := HopPlanner.play(_book().track("zap_tunnel"), _book().tuning(), _level("zap_tunnel")["plan"])
	var s2 := SlimeSim.new(_book().track("zap_tunnel"), _book().tuning(), false, (ref["sim"] as SlimeSim).tape)
	_scr().set("sim", s2)
	(_scr().get("_view") as CourseView).runners[0]["sim"] = s2
	(_scr().get("_view") as CourseView).follow = s2
	_scr().set("started", true)
	expect(await wait_for("FinishModal", 20.0) != null, "the finish card")
	await wait(1.2)
	await shot_hires("06_gold_medals_and_new_looks", SIZE)

	_open_up_to("relay_finale")
	_book().set_look("berry")
	Save.flush()
	App.go("courses", {}, true)
	await wait_screen("courses")
	await wait(1.0)
	await shot_hires("07_six_courses_three_biomes", SIZE)
	App.go("closet", {}, true)
	await wait_screen("closet")
	await wait(1.0)
	await shot_hires("08_slime_looks", SIZE)
