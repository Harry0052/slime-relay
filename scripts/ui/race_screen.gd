extends Screen
## A race. Press and hold anywhere on the course to charge, slide the finger
## to lean, let go to hop. The clock starts with the first press; the sim runs
## in fixed 1/60 s ticks (SimClock), so the same inputs always give the same
## run at any frame rate (T02, T05). The best run races alongside as a ghost,
## replayed from its recorded inputs (T01). A finish is recorded once (T03);
## a fall, spikes, a zapper or the 15 s limit end the run with the reason and
## a one-tap Retry, which starts a brand-new run with an empty charge (T04).

const LEAN_PX := 70.0       # how far to slide for a full lean

var book: RelayBook
var lid: String = ""
var lv: Dictionary
var track: Track
var tun: Dictionary
var sim: SlimeSim
var ghost: SlimeSim
var clock := SimClock.new()
var run_no: int = 0
var started: bool = false
var finger_down: bool = false
var need_lift: bool = false
var lean: float = 0.0
var last_tape: Array = []
var last_cp: bool = false
var _x0: float = 0.0
var _t: float = 0.0
var _done: bool = false
var _leaving: bool = false
var _view: CourseView
var _pad: Pad
var _timer: Label
var _info: Label
var _status: Label
var _meter: Meter
var _coach: Coach
var _coach_wait: float = 0.0
var _burst: Burst


## The whole course and the meter under it: hold anywhere here.
class Pad extends VBoxContainer:
	var screen: Variant

	func _init(p: Variant) -> void:
		screen = p
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 2)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				screen.finger_press(mb.position)
			else:
				screen.finger_release(mb.position)
			accept_event()
		elif event is InputEventMouseMotion:
			screen.finger_move((event as InputEventMouseMotion).position)
			accept_event()


## The charge bar and the lean arrow under the course.
class Meter extends Control:
	var charge: float = 0.0
	var lean: float = 0.0
	var active: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 34)

	func _draw() -> void:
		var w := minf(size.x - 24.0, 360.0)
		var r := Rect2((size.x - w) * 0.5, 6, w, 14)
		Draw.rounded_rect(self, r, Pal.NAVY_DEEP, 7.0)
		if charge > 0.0:
			Draw.rounded_rect(self, Rect2(r.position, Vector2(maxf(14.0, r.size.x * charge), r.size.y)), Pal.SLIME if charge < 1.0 else Pal.PEACH, 7.0)
		Draw.rounded_outline(self, r, Color(1, 1, 1, 0.3), 7.0, 1.5)
		# the lean: a marker under the bar, left = back, right = forward
		var cx := r.get_center().x + lean * w * 0.25
		var col := Pal.INK if active else Color(Pal.INK, 0.35)
		draw_line(Vector2(r.get_center().x, r.end.y + 3), Vector2(r.get_center().x, r.end.y + 9), Color(1, 1, 1, 0.35), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(cx, r.end.y + 2), Vector2(cx + 6, r.end.y + 11), Vector2(cx - 6, r.end.y + 11)]), col)


func _enter() -> void:
	book = Progress.book(Save.data)
	lid = str(screen_args.get("level", ""))
	if book.level(lid).is_empty() or not book.unlocked(lid):
		lid = str(book.levels()[0]["id"])
	lv = book.level(lid)
	track = book.track(lid)
	tun = book.tuning()
	book.s["last"] = lid
	Save.flush()
	Audio.play_music("race")
	var safe := UI.safe_area(10.0, 640.0)
	add_child(safe)
	var col := UI.vbox(4)
	safe.add_child(col)
	var top := UI.hbox(8)
	col.add_child(top)
	var pause := UI.icon_button("pause", 56.0, "secondary")
	pause.name = "PauseButton"
	pause.pressed.connect(func() -> void: App.pause())
	top.add_child(pause)
	var mid := UI.vbox(0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(mid)
	var title := UI.fit(UI.label("%d. %s" % [book.index_of(lid) + 1, str(lv["name"])], 18, Pal.INK_SOFT, true))
	mid.add_child(title)
	_timer = UI.title("0.00", 34, Pal.INK)
	_timer.name = "Timer"
	mid.add_child(_timer)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(56, 56)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	_info = UI.label("", 16, Pal.INK_SOFT, true)
	_info.name = "InfoLine"
	col.add_child(_info)
	_pad = Pad.new(self)
	_pad.name = "HoldPad"
	col.add_child(_pad)
	var inner := _pad
	_view = CourseView.new()
	_view.name = "Course"
	_view.track = track
	_view.biome = Pal.biome(str(lv.get("biome", "meadow")))
	inner.add_child(_view)
	_meter = Meter.new()
	_meter.name = "Meter"
	inner.add_child(_meter)
	_status = UI.body("", 17, Pal.INK)
	_status.name = "StatusLine"
	_status.custom_minimum_size.y = 50
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(_status)
	_burst = Burst.new()
	add_child(_burst)
	_coach = Coach.new()
	_coach.max_width = 260.0
	_coach.bubble_color = Pal.CREAM
	_coach.text_color = Pal.INK_DARK
	add_child(_coach)
	new_run()


# ---- runs ---------------------------------------------------------------------------------------------------

func new_run() -> void:
	sim = SlimeSim.new(track, tun, bool(Save.setting("checkpoints", false)))
	ghost = book.ghost(lid)
	run_no = book.next_run_no()
	started = false
	_done = false
	clock.reset()
	need_lift = finger_down     # a finger still down from before must lift first: the charge starts empty (T04)
	finger_down = false
	lean = 0.0
	_view.runners = [{"sim": sim, "look": book.look(), "alpha": 1.0, "trail": Color(1, 1, 1, 0.0), "tag": ""}]
	if ghost != null:
		_view.runners.append({"sim": ghost, "look": book.look(), "alpha": 0.38, "trail": Color(1, 1, 1, 0.0), "tag": "BEST"})
	_view.follow = sim
	_view.aim = PackedVector2Array()
	_view.snap_camera()
	_burst.clear()
	App.set_state("TUTORIAL" if not bool(Save.data["tutorial_complete"]) and book.index_of(lid) == 0 else "PLAYING")
	_say("Hold anywhere to charge, let go to hop!" if not bool(Save.data["tutorial_complete"]) else "Hold to charge, let go to hop. Slide to lean.")
	_refresh()


func run_started() -> bool:
	return started and not _done


## One tap: a fresh run right here (no scene reload).
func retry() -> void:
	if _leaving:
		return
	new_run()
	Audio.play("retry", -6.0)


func finger_press(_at: Vector2) -> void:
	if _done or _leaving or need_lift or App.modal_count() > 0 or App.is_paused():
		return
	finger_down = true
	_x0 = _at.x
	lean = 0.0
	sim.press()
	if not started:
		started = true
		clock.reset()
	Audio.play("charge", -10.0)


func finger_move(at: Vector2) -> void:
	if not finger_down:
		return
	lean = clampf((at.x - _x0) / LEAN_PX, -1.0, 1.0)


func finger_release(_at: Vector2) -> void:
	if need_lift:
		need_lift = false
		return
	if not finger_down:
		return
	finger_down = false
	if not _done:
		sim.release(lean)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and finger_down and sim != null:
		# the app went away mid-hold: let go without hopping
		finger_down = false
		sim.cancel()


func _process(delta: float) -> void:
	_t += delta
	_view.t = _t
	_view.calm = App.reduced_motion()
	if started and not _done and sim != null:
		var n := clock.advance(delta)
		for i in n:
			sim.step()
			if ghost != null:
				ghost.step()
			_events()
			if sim.done:
				_ended()
				break
	if App.reduced_motion():
		_view.snap_camera()
	else:
		_view.update_camera(delta)
	_update_aim()
	_meter.charge = sim.charge() if sim != null and sim.held else 0.0
	_meter.lean = lean if finger_down else 0.0
	_meter.active = finger_down
	_meter.queue_redraw()
	_timer.text = "%.2f" % (sim.tick / 60.0) if sim != null else "0.00"
	_coach_wait -= delta
	if _coach_wait <= 0.0:
		_coach_wait = 0.25
		_update_coach()
	_view.queue_redraw()


func _events() -> void:
	for e in sim.events:
		match str(e["type"]):
			"hop":
				Audio.play("hop", -4.0 + 4.0 * float(e["charge"]))
				App.haptic(10)
			"land":
				if float(e["speed"]) > 300.0:
					Audio.play("land", -8.0)
					if not App.reduced_motion():
						_burst.dust(_view.get_global_rect().position + _view.to_local_pt(e["at"]), Pal.biome(str(lv.get("biome", "meadow")))["top"], 5)
			"bounce":
				Audio.play("boing", -4.0)
			"checkpoint":
				Audio.play("flag", -4.0)
				_say("Checkpoint!")
			"die":
				Audio.play("splat", -2.0)
				App.haptic(40)
				if sim.checkpoints_on and not sim.done:
					_say(_why(str(e["why"])) + " Back to the flag - the clock keeps going.")
	sim.events.clear()
	if ghost != null:
		ghost.events.clear()


func _update_aim() -> void:
	_view.aim = PackedVector2Array()
	if sim == null or _done or not finger_down or not sim.held or not sim.grounded:
		return
	var c := sim.clone()
	c.release(lean)
	c.step()
	for i in 90:
		c.events.clear()
		c.step()
		_view.aim.append(c.pos)
		if c.done or c.grounded or c.respawn_wait > 0:
			break
	_view.aim_color = Color(1, 1, 1, 0.95) if not c.done or c.result == "finished" else Color(Pal.CORAL, 0.95)


# ---- the end of a run -------------------------------------------------------------------------------------

func _why(r: String) -> String:
	match r:
		"fell":
			return "Fell off!"
		"spikes":
			return "Ouch, spikes!"
		"zap":
			return "Zapped!"
		"time":
			return "Out of time!"
	return ""


func _ended() -> void:
	if _done:
		return
	_done = true
	finger_down = false
	last_tape = sim.tape.duplicate(true)
	last_cp = sim.checkpoints_on
	App.set_state("RESULTS")
	if sim.result == "finished":
		_finished()
	else:
		_failed()


func _finished() -> void:
	var res := book.record(run_no, lid, sim)
	if not bool(Save.data["tutorial_complete"]):
		Save.data["tutorial_complete"] = true
	Save.flush()
	Audio.play("finish")
	App.haptic(30)
	if not App.reduced_motion():
		var c := _view.get_global_rect().position + _view.to_local_pt(sim.pos)
		_burst.confetti(c, [Pal.SLIME, Pal.LAVENDER, Pal.PEACH, Pal.BERRY], 36)
	_refresh()
	var m := KitModal.new("Finished!", false, 380.0)
	m.name = "FinishModal"
	var big := UI.title("%.2f s" % sim.seconds(), 46, Pal.INK)
	big.name = "FinishTime"
	m.add(big)
	var row := MedalRow.new(int(res["medal"]))
	row.name = "Medals"
	m.add(row)
	var lines: PackedStringArray = []
	lines.append("%s medal%s" % [RelayBook.MEDAL_NAMES[int(res["medal"])], "" if int(res["medal"]) == 3 else " - gold is %.1f s" % float(lv.get("gold", 0.0))])
	if bool(res["new_best"]) and not bool(res["first"]) and float(res["delta"]) < 0.0:
		lines.append("New best, %.2f s faster! It's your ghost now." % -float(res["delta"]))
	elif bool(res["new_best"]):
		lines.append("Your best run - it'll race you as a ghost.")
	elif float(res["delta"]) > 0.0:
		lines.append("%.2f s behind your best." % float(res["delta"]))
	var l := UI.body("\n".join(lines), 18, Pal.INK)
	l.name = "FinishLine"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.add(l)
	for look_id in res["looks"]:
		m.add(UI.label("New slime look: %s!" % str(book.look_info(str(look_id))["name"]), 18, Pal.PEACH, true))
	if str(res["opened"]) != "":
		m.add(UI.label("%s is open!" % str(book.level(str(res["opened"]))["name"]), 18, Pal.SLIME, true))
	m.add_button("Race again", "primary", "again", Callable(), "retry")
	var nxt := book.next_id(lid)
	if nxt != "" and book.unlocked(nxt):
		m.add_button("Next course", "secondary", "next", Callable(), "forward")
	m.add_button("Watch replay", "secondary", "replay", Callable(), "eye")
	m.add_button("Courses", "ghost", "courses", Callable(), "grid")
	App.push_modal(m)
	_after(await m.closed)


func _failed() -> void:
	Save.flush()
	if sim.result == "time":
		Audio.play("buzz", -4.0)
	var m := KitModal.new(_why(sim.result), false, 370.0)
	m.name = "FailModal"
	var tip := ""
	match sim.result:
		"fell":
			tip = "The slime dropped into a gap. Hold a little longer, or slide right to lean forward, for a longer hop."
		"spikes":
			tip = "Hop over the spikes - the dotted arc shows where you'll land before you let go."
		"zap":
			tip = "Zappers switch on and off on a steady beat. Wait for the beam to go dotted, then hop through."
		_:
			tip = "15 seconds are up. Big hops are quickest - and you can start charging in the air."
	var l := UI.body(tip, 18, Pal.INK)
	l.name = "FailLine"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.add(l)
	m.add_button("Retry", "primary", "again", Callable(), "retry")
	m.add_button("Watch replay", "secondary", "replay", Callable(), "eye")
	m.add_button("Courses", "ghost", "courses", Callable(), "grid")
	App.push_modal(m)
	_after(await m.closed)


func _after(choice: String) -> void:
	if not is_inside_tree():
		return
	match choice:
		"again":
			retry()
		"next":
			_leaving = true
			App.go("race", {"level": book.next_id(lid)}, true)
		"replay":
			_leaving = true
			App.go("replay", {"level": lid, "tape": last_tape, "cp": last_cp})
		_:
			_leaving = true
			App.go("courses", {})


class MedalRow extends Control:
	var m: int

	func _init(p: int) -> void:
		m = p
		custom_minimum_size = Vector2(220, 64)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in 3:
			var c := Vector2(size.x * 0.5 + (i - 1) * 62.0, size.y * 0.5)
			RelayArt.medal(self, c, 20.0, i + 1 if i < m else 0)


func on_back() -> bool:
	App.pause()
	return true


# ---- view --------------------------------------------------------------------------------------------------

func _say(t: String) -> void:
	_status.text = t


func _refresh() -> void:
	var parts: PackedStringArray = []
	if book.has_best(lid):
		parts.append("Best %.2f s" % (book.best_ticks(lid) / 60.0))
	parts.append("Gold %.1f s" % float(lv.get("gold", 0.0)))
	parts.append("limit %d s" % int(round(track.limit_ticks / 60.0)))
	if bool(Save.setting("checkpoints", false)):
		parts.append("checkpoints on")
	_info.text = "   ·   ".join(parts)


func _update_coach() -> void:
	if _coach == null or not is_inside_tree():
		return
	if App.state != "TUTORIAL" or _done or App.modal_count() > 0 or _view.size.y < 10.0:
		_coach.hide_hint()
		return
	var at := _view.get_global_rect().position + _view.to_local_pt(sim.pos + Vector2(0, -30))
	if not finger_down:
		_coach.gap = 50.0
		_coach.show_hint("Hold to charge", at, "hold", "above")
	elif sim.charge() < 0.5:
		_coach.show_hint("Keep holding...", at, "hold", "above")
	else:
		_coach.show_hint("Let go to hop!", at, "tap", "above")
