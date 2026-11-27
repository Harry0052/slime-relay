class_name HopPlanner
extends RefCounted
## A careful, human-paced player for checking courses (T06). It thinks in hops:
## wait a moment after landing (at least a fifth of a second, a human reaction),
## hold for some ticks, slide the finger to a lean, let go. A plan is a list of
## those [wait, hold, lean -4..4] steps. A hop only counts if holding anything
## up to 3 ticks (1/20 s) shorter or longer also lands safely, so no step needs frame-perfect
## timing. `search()` finds a fixed plan with a beam search; `play()` follows
## one. `choose()` is the closed-loop player: like a person, it looks at where
## the slime actually is and picks a safe, forgiving hop from there, so
## `autopilot()` can run a course with sloppy, jittered timing on every hop.

const WAITS := [12, 24, 40]
const HOLDS := [3, 7, 11, 15, 19, 23, 27, 31, 36]
const LEANS := [-4, -2, 0, 2, 4]
const SLOP := 3
const NODE_CAP := 300


## Steps on from a release until the next moment a player would act: the
## slime has hopped and landed and settled (or is riding a slide), or a
## trampoline has thrown it up. Returns "node", "finished", "dead" or "stuck".
static func to_node(s: SlimeSim, hops_before: int) -> String:
	var since := 0
	while since < NODE_CAP:
		s.events.clear()
		s.step()
		since += 1
		if s.done:
			return "finished" if s.result == "finished" else "dead"
		for e in s.events:
			if str(e["type"]) == "die":
				return "dead"
		if s.hops == hops_before:
			if s.buffer == 0 and not s.held:
				return "stuck"      # let go too long before landing: no hop
			continue
		for e in s.events:
			if str(e["type"]) == "bounce":
				return "node"
		if s.grounded and (s.ground_kind == ">" or s.vel.x == 0.0):
			return "node"
	return "stuck"


## One step of a plan from a node: wait, press, hold, release with a lean.
## A hold of 0 means no hop at all: ride along (a trampoline's bounce, a slide)
## to the next moment to act.
static func do_step(s: SlimeSim, wait: int, hold: int, lean_q: int) -> String:
	if hold == 0:
		return ride(s)
	s.events.clear()
	for i in wait:
		s.step()
		if s.done:
			return "finished" if s.result == "finished" else "dead"
	for e in s.events:
		if str(e["type"]) == "die":
			return "dead"
	var before := s.hops
	s.press()
	for i in hold:
		s.step()
		if s.done:
			return "finished" if s.result == "finished" else "dead"
	s.release(float(lean_q) / SlimeSim.LEAN_STEPS)
	return to_node(s, before)


## No input: steps until the next bounce or until the slime settles somewhere new.
static func ride(s: SlimeSim) -> String:
	var from := s.pos
	var since := 0
	while since < NODE_CAP:
		s.events.clear()
		s.step()
		since += 1
		if s.done:
			return "finished" if s.result == "finished" else "dead"
		for e in s.events:
			if str(e["type"]) == "die":
				return "dead"
			if str(e["type"]) == "bounce" and since > 2:
				return "node" if s.pos.distance_to(from) > 12.0 else "stuck"
		if s.grounded and since > 2 and (s.ground_kind == ">" and since >= 12 or s.vel.x == 0.0 and s.ground_kind != ">"):
			return "node" if s.pos.distance_to(from) > 12.0 else "stuck"
	return "stuck"


## Follows a plan from the start. Returns {"result", "sim", "steps_done"}.
static func play(track: Track, tun: Dictionary, plan: Array) -> Dictionary:
	var s := SlimeSim.new(track, tun)
	var r := "node"
	var n := 0
	for st in plan:
		r = do_step(s, int(st[0]), int(st[1]), int(st[2]))
		n += 1
		if r != "node":
			break
	if r == "node":
		s.run_out()
		r = "finished" if s.result == "finished" else "dead"
	return {"result": r, "sim": s, "steps_done": n}


## Does a step still land safely if the hold is a little shorter or longer?
static func forgiving(s: SlimeSim, wait: int, hold: int, lean_q: int) -> bool:
	if hold == 0:
		return true
	for h in range(hold - SLOP, hold + SLOP + 1):
		if h < 1 or h == hold:
			continue
		var c := s.clone()
		var r := do_step(c, wait, h, lean_q)
		if r == "dead" or r == "stuck":
			return false
		# and from where that sloppier hop lands, the run can still go on
		if r == "node" and not _can_go_on(c, wait, false):
			return false
	return true


## Beam search for a forgiving plan that finishes fastest. Returns {"ok", "plan", "ticks"}.
static func search(track: Track, tun: Dictionary, beam: int = 10, max_depth: int = 22, verbose: bool = false) -> Dictionary:
	var nodes: Array = [{"sim": SlimeSim.new(track, tun), "plan": []}]
	var best: Dictionary = {"ok": false, "plan": [], "ticks": 1 << 30}
	for depth in max_depth:
		var next: Dictionary = {}     # bucket -> node
		for nd in nodes:
			var base: SlimeSim = nd["sim"]
			var options: Array = [[0, 0, 0]]
			for w in WAITS:
				for h in HOLDS:
					for l in LEANS:
						options.append([w, h, l])
			for o in options:
				var w: int = o[0]
				var h: int = o[1]
				var l: int = o[2]
				if true:
					if true:
						var c := base.clone()
						var r := do_step(c, w, h, l)
						if r == "dead" or r == "stuck":
							continue
						if c.tick >= best["ticks"]:
							continue
						if not forgiving(base, w, h, l):
							continue
						var plan: Array = (nd["plan"] as Array) + [[w, h, l]]
						if r == "finished":
							best = {"ok": true, "plan": plan, "ticks": c.finish_tick}
							continue
						var key := "%d,%d,%s" % [int(c.pos.x / 12.0), int(c.pos.y / 12.0), str(c.grounded)]
						if not next.has(key) or int(next[key]["sim"].tick) > c.tick:
							next[key] = {"sim": c, "plan": plan}
		if next.is_empty():
			break
		var arr: Array = next.values()
		arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _score(a["sim"]) > _score(b["sim"]))
		nodes = arr.slice(0, beam)
		if verbose:
			print("depth %d: %d nodes, best x %.1f tiles at %.2f s" % [depth, arr.size(), (nodes[0]["sim"] as SlimeSim).pos.x / 24.0, (nodes[0]["sim"] as SlimeSim).tick / 60.0])
	return best


## The closed-loop choice from a node: the hop that gets furthest for the time
## it takes, among hops that land safely when held 3 ticks shorter or longer
## and that leave the slime somewhere it can safely hop on from. [] if none.
static func choose(s: SlimeSim, wait: int = 12) -> Array:
	var scored: Array = []
	for w in [wait, wait + 12, wait + 28, wait + 45]:
		for h in HOLDS:
			for l in LEANS:
				var c := s.clone()
				var r := do_step(c, w, h, l)
				if r == "dead" or r == "stuck":
					continue
				var score := (1000000.0 - c.tick) if r == "finished" else _score(c)
				scored.append([score, h, l, c, r, w])
	var c0 := s.clone()
	var r0 := ride(c0)
	if r0 == "node" or r0 == "finished":
		scored.append([(1000000.0 - c0.tick) if r0 == "finished" else _score(c0), 0, 0, c0, r0, 0])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for e in scored:
		if int(e[1]) > 0 and not forgiving(s, int(e[5]), int(e[1]), int(e[2])):
			continue
		if str(e[4]) == "node" and not _can_go_on(e[3], wait):
			continue
		return [int(e[5]), int(e[1]), int(e[2])]
	return []


## Is there any hop from here (a forgiving one, if `strict`) that doesn't end the run?
static func _can_go_on(s: SlimeSim, wait: int, strict: bool = true) -> bool:
	for h in HOLDS:
		for l in LEANS:
			var c := s.clone()
			var r := do_step(c, wait, h, l)
			if (r == "node" or r == "finished") and (not strict or forgiving(s, wait, h, l)):
				return true
	return false


## Plays a course choosing each hop from where the slime really is. With an rng,
## every hop is sloppy: the wait is 0-12 ticks longer and the hold up to 3 ticks
## off either way. Returns {"result", "sim", "plan" (what was actually done)}.
static func autopilot(track: Track, tun: Dictionary, rng: RandomNumberGenerator = null, max_steps: int = 40) -> Dictionary:
	var s := SlimeSim.new(track, tun)
	var plan: Array = []
	var r := "node"
	for i in max_steps:
		# a sloppy player reacts a little slower (and knows it), then holds a little off
		var react := 12 + (rng.randi_range(0, 12) if rng != null else 0)
		var st := choose(s, react)
		if st.is_empty():
			r = "stuck"
			break
		if rng != null and int(st[1]) > 0:
			st = [int(st[0]), maxi(1, int(st[1]) + rng.randi_range(-SLOP, SLOP)), int(st[2])]
		plan.append(st)
		r = do_step(s, int(st[0]), int(st[1]), int(st[2]))
		if r != "node":
			break
	return {"result": r, "sim": s, "plan": plan}


static func _score(s: SlimeSim) -> float:
	return s.pos.x - s.tick * 1.0
