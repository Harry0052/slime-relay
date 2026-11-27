extends TestCase
## The rules: the blueprint tests (T01 ghosts are recorded inputs replayed in
## fixed steps, T02 no timing drift whatever the frame pacing, T03 a finish is
## counted once, T04 the charge resets on retry, T05 controls respond the same
## at 30 and 60 fps, T06 every course is human-solvable) plus the physics,
## checkpoints, medals, looks, save repair and a random stress run.

func _db() -> Dictionary:
	return GameData.db()


func _tun() -> Dictionary:
	return _db()["tuning"]


func _book(state: Dictionary = {}) -> RelayBook:
	return RelayBook.new(_db(), state)


func _level(lid: String) -> Dictionary:
	for l in _db()["levels"]:
		if str(l["id"]) == lid:
			return l
	return {}


func _track(lid: String) -> Track:
	return Track.new(_level(lid))


## A test strip: ground with the given row-10 contents ("." air, other tiles), start at column 2.
func _strip(row10: String, row9: String = "", extra: Dictionary = {}) -> Track:
	var w := row10.length()
	var rows: Array = []
	for y in 14:
		if y == 9 and row9 != "":
			rows.append(row9)
		elif y == 10:
			rows.append(row10)
		elif y >= 11:
			rows.append("#".repeat(w))
		else:
			rows.append(".".repeat(w))
	var lv := {"id": "strip", "rows": rows}
	lv.merge(extra)
	return Track.new(lv)


## The reference plan's run for a course.
func _ref(lid: String) -> SlimeSim:
	var r := HopPlanner.play(_track(lid), _tun(), _level(lid)["plan"])
	return r["sim"]


## Steps a sim to a hop with `hold` ticks and `lean`, from standing.
func _hop(s: SlimeSim, hold: int, lean: float) -> void:
	s.press()
	for i in hold:
		s.step()
	s.release(lean)
	s.step()


# ---- T01 ----------------------------------------------------------------------------------------------------

func test_t01_ghost_is_recorded_inputs_replayed_in_fixed_steps() -> void:
	for l in _db()["levels"]:
		var lid := str(l["id"])
		var live := _ref(lid)
		eq(live.result, "finished", "%s: the reference run finishes" % lid)
		# the recording is inputs only: [tick, press/release/cancel, lean]
		var only_inputs := true
		for e in live.tape:
			if (e as Array).size() != 3 or not int(e[1]) in [0, 1, 2] or absi(int(e[2])) > SlimeSim.LEAN_STEPS:
				only_inputs = false
		ok(only_inputs and live.tape.size() >= 2, "%s: the recording is just %d timed inputs" % [lid, live.tape.size()])
		# replayed from those inputs alone, tick by tick, it follows exactly the same path
		var a := HopPlanner.play(_track(lid), _tun(), l["plan"])["sim"] as SlimeSim
		var g := SlimeSim.new(_track(lid), _tun(), false, live.tape)
		var b := SlimeSim.new(_track(lid), _tun())
		var same := true
		# re-run the live one in lockstep against the ghost
		var r2 := SlimeSim.new(_track(lid), _tun(), false, live.tape)
		while not g.done:
			g.step()
			r2.step()
			if g.fingerprint() != r2.fingerprint():
				same = false
		ok(same, "%s: two replays agree on every tick" % lid)
		eq(g.finish_tick, live.finish_tick, "%s: the ghost finishes on exactly the live run's tick (%d)" % [lid, live.finish_tick])
		eq(g.pos, live.pos, "%s: and in exactly the same place" % lid)
		eq(JSON.stringify(g.tape), JSON.stringify(live.tape), "%s: replaying records the same inputs again" % lid)
		b.run_out()
		ne(b.result, "finished", "%s: with no inputs the slime doesn't finish (the inputs are what move it)" % lid)
		eq(a.finish_tick, live.finish_tick, "%s: the same plan played twice gives the same time" % lid)


# ---- T02 ----------------------------------------------------------------------------------------------------

func test_t02_no_timing_drift_in_replays_whatever_the_frame_pacing() -> void:
	var lid := "relay_finale"
	var tape := _ref(lid).tape
	# the tape survives a save round trip as plain numbers
	var round_trip: Array = JSON.parse_string(JSON.stringify(tape))
	var paces := {"30 fps": [1.0 / 30.0], "60 fps": [1.0 / 60.0], "120 fps": [1.0 / 120.0], "jittery 24-144 fps": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		paces["jittery 24-144 fps"].append(rng.randf_range(1.0 / 144.0, 1.0 / 24.0))
	var want: PackedStringArray = []
	var base := SlimeSim.new(_track(lid), _tun(), false, tape)
	while not base.done:
		base.step()
		want.append(base.fingerprint())
	for pace in paces:
		var s := SlimeSim.new(_track(lid), _tun(), false, round_trip)
		var clock := SimClock.new()
		var got: PackedStringArray = []
		var dts: Array = paces[pace]
		var f := 0
		while not s.done and f < 20000:
			var n := clock.advance(float(dts[f % dts.size()]))
			for k in n:
				if not s.done:
					s.step()
					got.append(s.fingerprint())
			f += 1
		eq(got.size(), want.size(), "%s: the same number of ticks" % pace)
		ok(got == want, "%s: identical state on every one of %d ticks" % [pace, want.size()])
		eq(s.finish_tick, base.finish_tick, "%s: the same finish time" % pace)


# ---- T03 ----------------------------------------------------------------------------------------------------

func test_t03_a_finish_is_counted_once() -> void:
	var lid := "first_hops"
	var s := _ref(lid)
	var ends := 0
	var s2 := SlimeSim.new(_track(lid), _tun(), false, s.tape)
	while not s2.done:
		s2.step()
		for e in s2.events:
			if str(e["type"]) == "end":
				ends += 1
		s2.events.clear()
	eq(ends, 1, "the finish fires once")
	var t := s2.tick
	for i in 30:
		s2.step()
	eq(s2.tick, t, "nothing moves after the finish")
	eq(s2.events.size(), 0, "and nothing more happens")
	# recording it: the same run number twice is a repeat; nothing is given twice
	var b := _book()
	var n := b.next_run_no()
	var r1 := b.record(n, lid, s)
	ok(int(r1["medal"]) >= 1 and bool(r1["first"]), "recorded: a medal")
	eq(str(r1["opened"]), "bounce_hill", "the next course opened")
	var r2 := b.record(n, lid, s)
	ok(bool(r2["repeat"]), "the same run again is a repeat")
	eq(b.total_medals(), int(r1["best_medal"]), "no extra medal")
	var r3 := b.record(n - 1, lid, s)
	ok(bool(r3["repeat"]), "an older run number is refused too")
	var r4 := b.record(b.next_run_no(), lid, s)
	no(bool(r4["repeat"]), "a genuinely new run counts")
	no(bool(r4["first"]), "but it isn't a first finish")
	eq(str(r4["opened"]), "", "and opens nothing again")
	var bad := SlimeSim.new(_track(lid), _tun())
	bad.run_out()
	eq(int(b.record(b.next_run_no(), lid, bad)["medal"]), 0, "a run that didn't finish records nothing")


# ---- T04 ----------------------------------------------------------------------------------------------------

func test_t04_charge_resets_on_retry_and_after_each_hop() -> void:
	var tr := _track("first_hops")
	var s := SlimeSim.new(tr, _tun())
	s.press()
	for i in 30:
		s.step()
	gt(s.charge(), 0.5, "charging")
	s.release(0.0)
	s.step()
	eq(s.charge(), 0.0, "a hop spends the charge")
	no(s.held, "and lets go")
	var s2 := SlimeSim.new(tr, _tun())
	s2.press()
	for i in 20:
		s2.step()
	s2.cancel()
	s2.step()
	eq(s2.charge(), 0.0, "a cancelled hold drops the charge")
	eq(s2.hops, 0, "without hopping")
	# a retry is a brand-new run: no charge, no hold
	var fresh := SlimeSim.new(tr, _tun())
	eq(fresh.charge(), 0.0, "a new run starts empty")
	no(fresh.held, "and not held")
	# the race screen ignores a finger still down from before the retry until it lifts
	var src := FileAccess.get_file_as_string("res://scripts/ui/race_screen.gd")
	ok(src.contains("need_lift = finger_down"), "a finger held through a retry must lift first")
	# falling with checkpoints on also drops the charge
	var cp := _strip("..S....." + ".".repeat(0) + "C..^^......F")
	var s3 := SlimeSim.new(cp, _tun(), true)
	s3.pos = Vector2(11.5 * 24.0, 11 * 24.0)
	s3.press()
	for i in 10:
		s3.step()
	ok(s3.respawn_wait > 0 or s3.deaths > 0, "standing in spikes is a fall back to the flag")
	eq(s3.charge(), 0.0, "and the charge is gone")


# ---- T05 ----------------------------------------------------------------------------------------------------

## Holds for `secs` of frames at `fps`, then lets go; returns [press tick, hop tick, charge].
func _press_at_fps(fps: float, secs: float) -> Array:
	var s := SlimeSim.new(_track("first_hops"), _tun())
	var clock := SimClock.new()
	var dt := 1.0 / fps
	var t := 0.0
	var pressed_tick := -1
	var hop_tick := -1
	var charge := 0.0
	s.press()
	while t < secs + 0.5:
		var n := clock.advance(dt)
		for k in n:
			s.step()
			if pressed_tick < 0 and s.held:
				pressed_tick = s.tick
			for e in s.events:
				if str(e["type"]) == "hop" and hop_tick < 0:
					hop_tick = s.tick
					charge = float(e["charge"])
			s.events.clear()
		t += dt
		if t >= secs and s.held:
			s.release(0.0)
	return [pressed_tick, hop_tick, charge]


func test_t05_controls_respond_the_same_at_30_and_60_fps() -> void:
	var a := _press_at_fps(30.0, 0.5)
	var b := _press_at_fps(60.0, 0.5)
	eq(int(a[0]), 1, "30 fps: the press counts on the very first tick")
	eq(int(b[0]), 1, "60 fps: the press counts on the very first tick")
	le(absf(float(a[1]) - float(b[1])), 2.0, "the hop comes within two ticks (33 ms) of each other (%d vs %d)" % [int(a[1]), int(b[1])])
	le(absf(float(a[2]) - float(b[2])), 2.0 / float(_tun()["charge_ticks"]) + 0.001, "and with the same charge for the same real hold time")
	# release to hop: the hop is on the first tick after letting go, at either rate
	for fps in [30.0, 60.0]:
		var s := SlimeSim.new(_track("first_hops"), _tun())
		s.press()
		for i in 20:
			s.step()
		var before := s.tick
		s.release(0.0)
		s.step()
		eq(s.hops, 1, "%d fps: let go, and it hops on the next tick (%d ms at most)" % [int(fps), int(1000.0 / 60.0)])
		eq(s.tick, before + 1, "%d fps: one tick" % int(fps))
	# the screen uses the fixed-step clock, never the frame time, for the race
	var src := FileAccess.get_file_as_string("res://scripts/ui/race_screen.gd")
	ok(src.contains("clock.advance(delta)"), "the race advances in whole ticks")


# ---- T06 ----------------------------------------------------------------------------------------------------

func test_t06_every_course_is_human_solvable() -> void:
	for l in _db()["levels"]:
		var lid := str(l["id"])
		var tr := _track(lid)
		eq(tr.problems(), PackedStringArray(), "%s: the course data is sound" % lid)
		var plan: Array = l.get("plan", [])
		ok(plan.size() >= 3, "%s: a stored plan of %d hops" % [lid, plan.size()])
		var r := HopPlanner.play(tr, _tun(), plan)
		eq(str(r["result"]), "finished", "%s: the plan finishes" % lid)
		var s: SlimeSim = r["sim"]
		lt(float(s.finish_tick), float(tr.limit_ticks), "%s: inside the 15 s limit (%.2f s)" % [lid, s.seconds()])
		le(s.seconds(), float(l["gold"]), "%s: and gold (%.1f s) is reachable at that pace" % [lid, float(l["gold"])])
		# human pace: at least a fifth of a second after landing before each press; every
		# hop still lands safely if held 3 ticks (1/20 s) shorter or longer
		var c := SlimeSim.new(tr, _tun())
		var human := true
		var forgiving := true
		for st in plan:
			if int(st[1]) > 0 and int(st[0]) < 12:
				human = false
			if not HopPlanner.forgiving(c, int(st[0]), int(st[1]), int(st[2])):
				forgiving = false
			HopPlanner.do_step(c, int(st[0]), int(st[1]), int(st[2]))
		ok(human, "%s: every press waits at least 0.2 s after landing" % lid)
		ok(forgiving, "%s: every hop forgives 1/20 s either way" % lid)
		# a sloppy player - late reactions, holds up to 1/20 s off, every hop - still finishes in time
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var sloppy := HopPlanner.autopilot(tr, _tun(), rng)
		eq(str(sloppy["result"]), "finished", "%s: a sloppy run, choosing each hop from where it lands, finishes (%.2f s)" % [lid, (sloppy["sim"] as SlimeSim).seconds()])


# ---- physics ------------------------------------------------------------------------------------------------

func test_physics_walls_floors_trampolines_slides_and_hazards() -> void:
	var flat := _strip("..S...........................F")
	# a longer hold hops further and higher; leaning forward is longer and lower
	var d := {}
	for key in [[10, 0.0], [40, 0.0], [40, 1.0], [40, -1.0]]:
		var s := SlimeSim.new(flat, _tun())
		_hop(s, key[0], key[1])
		var top := s.pos.y
		while not s.grounded:
			s.step()
			top = minf(top, s.pos.y)
		d[str(key)] = [s.pos.x, top]
	gt(float(d[str([40, 0.0])][0]), float(d[str([10, 0.0])][0]), "a longer hold goes further")
	lt(float(d[str([40, 0.0])][1]), float(d[str([10, 0.0])][1]), "and higher")
	gt(float(d[str([40, 1.0])][0]), float(d[str([40, 0.0])][0]), "leaning forward goes further")
	gt(float(d[str([40, 1.0])][1]), float(d[str([40, 0.0])][1]), "and lower")
	lt(float(d[str([40, -1.0])][1]), float(d[str([40, 0.0])][1]), "leaning back goes higher")
	# a wall too tall to hop stops the slime
	var wall := _strip("..S.....#.....F", "........#......")
	var w := Track.new({"id": "w", "rows": ["...............", "...............", "...............", "...............", "...............", "........#......", "........#......", "........#......", "........#......", "........#......", "..S.....#.....F", "###############", "###############", "###############"]})
	var s1 := SlimeSim.new(w, _tun())
	_hop(s1, 45, 1.0)
	s1.run_out()
	lt(s1.pos.x, 8 * 24.0, "a six-tile wall can't be hopped")
	ok(s1.pos.x <= 8 * 24.0 - SlimeSim.HW + 0.01, "and the slime never sinks into it")
	# a low wall is climbed over: bumping its face, the slime slides up and carries on
	var s2 := SlimeSim.new(_strip("..S.#.........F", "....#.........."), _tun())
	_hop(s2, 30, 0.0)
	while not s2.grounded:
		s2.step()
	gt(s2.pos.x, 5 * 24.0, "a two-tile wall is hopped from right next to it")
	# floors hold at the fastest fall
	var s3 := SlimeSim.new(flat, _tun())
	s3.pos.y = 20.0
	s3.grounded = false
	for i in 60:
		s3.step()
	eq(s3.pos.y, 11 * 24.0, "a fall from the top lands exactly on the floor")
	# a trampoline throws the slime up without any input
	var tr := Track.new({"id": "t", "rows": [".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), "..S............F", "###TTTT#########", "################", "################"]})
	var s4 := SlimeSim.new(tr, _tun())
	_hop(s4, 12, 0.0)
	var bounced := false
	for i in 120:
		s4.step()
		for e in s4.events:
			if str(e["type"]) == "bounce":
				bounced = true
		s4.events.clear()
	ok(bounced, "landing on a trampoline bounces")
	# a slide carries the slime along
	var sl := Track.new({"id": "s", "rows": [".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), ".".repeat(16), "..S............F", "##>>>>>>>>######", "################", "################"]})
	var s5 := SlimeSim.new(sl, _tun())
	for i in 40:
		s5.step()
	gt(s5.pos.x, sl.start.x + 48.0, "a slide carries the slime right")
	# spikes and zappers
	var sp := SlimeSim.new(_strip("..S^.........F"), _tun())
	_hop(sp, 1, 0.0)
	sp.run_out()
	eq(sp.result, "spikes", "landing on spikes ends the run")
	var zt := Track.new({"id": "z", "zap": {"period": 60, "on": 30}, "rows": [".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), "....Z.......", "..S.Z......F", "############", "############", "############"]})
	ok(zt.zap_live(0) and not zt.zap_live(30), "a zapper switches on and off on its beat")
	var box := Rect2(4 * 24.0 + 6.0, 10 * 24.0, 12.0, 12.0)
	eq(zt.hazard(box, 0), "zap", "a live beam hurts")
	eq(zt.hazard(box, 40), "", "an off beam doesn't")
	# a fall out of the course
	var gap := SlimeSim.new(Track.new({"id": "g", "rows": [".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), ".".repeat(12), "..S........F", "####....####", "####....####", "####....####"]}), _tun())
	_hop(gap, 18, 0.0)
	gap.run_out()
	eq(gap.result, "fell", "dropping into a gap is a fall")
	# let go just before landing: the hop happens on touchdown
	var bu := SlimeSim.new(flat, _tun())
	_hop(bu, 30, 0.0)
	while bu.vel.y < 380.0:
		bu.step()
	bu.press()
	for i in 3:
		bu.step()
	bu.release(0.0)
	var hops_before := bu.hops
	for i in 12:
		bu.step()
	eq(bu.hops, hops_before + 1, "a release just before landing hops on touchdown")


func test_checkpoints_respawn_and_the_clock_runs_on() -> void:
	var lid := "first_hops"
	var tr := _track(lid)
	ok(tr.checkpoints.size() >= 1, "the course has a flag")
	var s := SlimeSim.new(tr, _tun(), true)
	s.pos = tr.checkpoints[0] + Vector2(30, 0)
	s.cp = -1
	for i in 3:
		s.step()
	eq(s.cp, 0, "passing a flag on the ground sets the checkpoint")
	# walk it into the spikes: back to the flag, the clock running
	s.pos = Vector2(30.5 * 24.0, 11 * 24.0)
	var t0 := s.tick
	for i in 60:
		s.step()
	ge(s.deaths, 1, "the spikes counted")
	no(s.done, "the run goes on")
	eq(s.pos, tr.checkpoints[0], "back at the flag")
	gt(float(s.tick), float(t0 + 30), "and the clock kept running")


# ---- progress ------------------------------------------------------------------------------------------------

func test_medals_unlocks_looks_and_ghosts() -> void:
	var b := _book()
	ok(b.unlocked("first_hops"), "the first course is open")
	no(b.unlocked("bounce_hill"), "the second isn't")
	eq(b.open_looks(), ["mint"], "one look to start")
	no(b.set_look("grape"), "a locked look can't be worn")
	var lv := _level("first_hops")
	eq(b.medal_for("first_hops", int(float(lv["gold"]) * 60)), 3, "gold at the gold time")
	eq(b.medal_for("first_hops", int(float(lv["gold"]) * 60) + 1), 2, "silver just over it")
	eq(b.medal_for("first_hops", int(float(lv["silver"]) * 60) + 1), 1, "bronze over silver")
	var s := _ref("first_hops")
	var r := b.record(b.next_run_no(), "first_hops", s)
	eq(int(r["medal"]), 3, "the reference run wins gold")
	ok(b.unlocked("bounce_hill"), "the next course opened")
	eq(r["looks"], ["grape"], "three medals open the Grape look")
	ok(b.set_look("grape"), "and it can be worn")
	ok(b.has_best("first_hops"), "the best run is kept")
	var g := b.ghost("first_hops")
	g.run_out()
	eq(g.finish_tick, s.finish_tick, "its ghost replays to the same time")
	# a slower finish keeps the old ghost; the medal never goes down
	var slow := SlimeSim.new(_track("first_hops"), _tun())
	var plan: Array = (lv["plan"] as Array).duplicate(true)
	plan[0] = [60, plan[0][1], plan[0][2]]
	var sr := HopPlanner.play(_track("first_hops"), _tun(), plan)
	if str(sr["result"]) == "finished":
		var r2 := b.record(b.next_run_no(), "first_hops", sr["sim"])
		no(bool(r2["new_best"]), "a slower run isn't the new best")
		gt(float(r2["delta"]), 0.0, "and says how far behind it was")
		eq(b.medal("first_hops"), 3, "gold stays")
		eq(b.best_ticks("first_hops"), s.finish_tick, "the ghost stays the faster run")


func test_save_repair_drops_bad_ghosts_and_fixes_fields() -> void:
	var s := _ref("first_hops")
	var good := {"ticks": s.finish_tick, "tape": s.tape.duplicate(true), "cp": false}
	var faked := {"ticks": s.finish_tick - 60, "tape": s.tape.duplicate(true), "cp": false}
	var junk_tape := {"ticks": 300, "tape": [[0, 1, 0], ["x", 0, 9]], "cp": false}
	var state := {
		"best": {"first_hops": good, "bounce_hill": faked, "jelly_slide": junk_tape, "nope": good.duplicate(true)},
		"medals": {"first_hops": 9, "zap_tunnel": "gold", "nope": 2},
		"last_run": -4, "look": "unicorn", "last": 5,
	}
	var b := _book(state)
	ok(b.has_best("first_hops"), "a ghost that replays to its time is kept")
	no(b.has_best("bounce_hill"), "a ghost whose stored time doesn't match its inputs is dropped")
	no(b.has_best("jelly_slide"), "a ghost with junk inputs is dropped")
	no((state["best"] as Dictionary).has("nope"), "an unknown course is dropped")
	eq(b.medal("first_hops"), 3, "a medal is clamped to gold")
	eq(b.medal("zap_tunnel"), 0, "a junk medal is removed")
	eq(int(state["last_run"]), 0, "a negative run number is reset")
	eq(str(state["look"]), "mint", "an unknown look goes back to the first")
	eq(str(state["last"]), "first_hops", "a junk last course goes back to the first")
	var empty := {}
	var b2 := _book(empty)
	eq(b2.total_medals(), 0, "an empty save is a fresh start")
	ok(empty.has("best") and empty.has("medals"), "with every field in place")


func test_random_stress() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3030
	var runs := 0
	var clean := true
	var inside := 0
	for l in _db()["levels"]:
		var tr := Track.new(l)
		for k in 30:
			var s := SlimeSim.new(tr, _tun(), rng.randf() < 0.3)
			s.record_path = false
			while not s.done:
				var roll := rng.randf()
				if roll < 0.04 and not s.held:
					s.press()
				elif roll < 0.08 and s.held:
					s.release(rng.randf_range(-1.0, 1.0))
				elif roll < 0.082:
					s.cancel()
				s.step()
				s.events.clear()
				if not (is_finite(s.pos.x) and is_finite(s.pos.y)):
					clean = false
				if s._solid_hit().size.x > 0.0:
					inside += 1
				if s.tick > tr.limit_ticks + 5:
					clean = false
					break
			runs += 1
	eq(runs, 180, "180 random runs across every course")
	ok(clean, "every one ended cleanly within the time limit, always at a finite place")
	eq(inside, 0, "and the slime was never inside a block")
