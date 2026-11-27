class_name RelayBook
extends RefCounted
## The player's progress (MedalSave + LocalGhost storage). For every course:
## the best run - its time in ticks and its inputs, so it replays exactly as a
## ghost - and the best medal (1 bronze for finishing, 2 silver, 3 gold: never
## goes down). Courses open in order; slime looks open with the medal total.
## A finished run is recorded once, by its run number (T03). On load every
## stored ghost is replayed, and one that doesn't finish in exactly its
## stored time (an edited save, or a course that has changed) is dropped.
## `s` is the "relay" dictionary in the save, edited in place.

const MEDAL_NAMES := ["", "Bronze", "Silver", "Gold"]

var db: Dictionary
var s: Dictionary
var _tracks: Dictionary = {}


func _init(p_db: Dictionary, state: Dictionary) -> void:
	db = p_db
	s = state
	repair()


func levels() -> Array:
	return db["levels"]


func level(lid: String) -> Dictionary:
	for l in levels():
		if str(l["id"]) == lid:
			return l
	return {}


func index_of(lid: String) -> int:
	for i in levels().size():
		if str(levels()[i]["id"]) == lid:
			return i
	return -1


func next_id(lid: String) -> String:
	var i := index_of(lid)
	return str(levels()[i + 1]["id"]) if i >= 0 and i + 1 < levels().size() else ""


func track(lid: String) -> Track:
	if not _tracks.has(lid):
		_tracks[lid] = Track.new(level(lid))
	return _tracks[lid]


func tuning() -> Dictionary:
	return db["tuning"]


func unlocked(lid: String) -> bool:
	var i := index_of(lid)
	return i == 0 or (i > 0 and medal(str(levels()[i - 1]["id"])) > 0)


func medal(lid: String) -> int:
	return int(s["medals"].get(lid, 0))


func total_medals() -> int:
	var n := 0
	for l in levels():
		n += medal(str(l["id"]))
	return n


func finished_count() -> int:
	var n := 0
	for l in levels():
		n += int(medal(str(l["id"])) > 0)
	return n


func has_best(lid: String) -> bool:
	return (s["best"] as Dictionary).has(lid)


## The best time in ticks (or -1).
func best_ticks(lid: String) -> int:
	return int(s["best"][lid]["ticks"]) if has_best(lid) else -1


func best_tape(lid: String) -> Array:
	return s["best"][lid]["tape"] if has_best(lid) else []


func best_checkpoints(lid: String) -> bool:
	return bool(s["best"][lid]["cp"]) if has_best(lid) else false


## A ghost of the best run, ready to step alongside a new one (or null).
func ghost(lid: String) -> SlimeSim:
	if not has_best(lid):
		return null
	var g := SlimeSim.new(track(lid), tuning(), best_checkpoints(lid), best_tape(lid))
	g.record_path = true
	return g


## The medal a time earns: 3 gold, 2 silver, 1 bronze (any finish).
func medal_for(lid: String, ticks: int) -> int:
	var lv := level(lid)
	var t := float(ticks) / 60.0
	if t <= float(lv.get("gold", 0.0)) + 0.0001:
		return 3
	if t <= float(lv.get("silver", 0.0)) + 0.0001:
		return 2
	return 1


## Records a finished run. Returns {"medal", "best_medal", "new_best", "first", "delta" (s vs the old best, or 0),
## "looks" (newly opened), "opened" (the next course, if it just opened), "repeat" (already recorded)}.
func record(run_no: int, lid: String, sim: SlimeSim) -> Dictionary:
	var out := {"medal": 0, "best_medal": medal(lid), "new_best": false, "first": false, "delta": 0.0, "looks": [], "opened": "", "repeat": false}
	if sim == null or sim.result != "finished" or sim.finish_tick < 0 or level(lid).is_empty():
		return out
	if run_no <= int(s["last_run"]):
		out["repeat"] = true
		return out
	s["last_run"] = run_no
	var looks_before := open_looks()
	var nxt := next_id(lid)
	var was_open := nxt != "" and unlocked(nxt)
	var m := medal_for(lid, sim.finish_tick)
	out["medal"] = m
	out["first"] = medal(lid) == 0
	var old := best_ticks(lid)
	if old >= 0:
		out["delta"] = float(sim.finish_tick - old) / 60.0
	if old < 0 or sim.finish_tick < old:
		out["new_best"] = true
		s["best"][lid] = {"ticks": sim.finish_tick, "tape": sim.tape.duplicate(true), "cp": sim.checkpoints_on}
	if m > medal(lid):
		s["medals"][lid] = m
	out["best_medal"] = medal(lid)
	for l in open_looks():
		if not looks_before.has(l):
			out["looks"].append(l)
	if nxt != "" and not was_open and unlocked(nxt):
		out["opened"] = nxt
	return out


func next_run_no() -> int:
	return int(s["last_run"]) + 1


# ---- looks -------------------------------------------------------------------------------------

func looks() -> Array:
	return db["looks"]


func look_info(id: String) -> Dictionary:
	for l in looks():
		if str(l["id"]) == id:
			return l
	return looks()[0]


func open_looks() -> Array:
	return looks().filter(func(l: Dictionary) -> bool: return total_medals() >= int(l["opens_at"])).map(func(l: Dictionary) -> String: return str(l["id"]))


func look() -> Dictionary:
	return look_info(str(s["look"]))


func set_look(id: String) -> bool:
	if not open_looks().has(id):
		return false
	s["look"] = id
	return true


func biome_name(id: String) -> String:
	for b in db["biomes"]:
		if str(b["id"]) == id:
			return str(b["name"])
	return id


# ---- repair ------------------------------------------------------------------------------------

func repair() -> void:
	for key in ["best", "medals"]:
		if typeof(s.get(key)) != TYPE_DICTIONARY:
			s[key] = {}
	for lid in (s["medals"] as Dictionary).keys():
		var v: Variant = s["medals"][lid]
		if level(str(lid)).is_empty() or not (typeof(v) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(v)):
			s["medals"].erase(lid)
		else:
			s["medals"][lid] = clampi(int(v), 0, 3)
	for lid in (s["best"] as Dictionary).keys():
		var e: Variant = s["best"][lid]
		if level(str(lid)).is_empty() or typeof(e) != TYPE_DICTIONARY or not _ghost_ok(str(lid), e):
			s["best"].erase(lid)
			continue
		# a best run always earns at least the medal its time is worth
		var m := medal_for(str(lid), int(e["ticks"]))
		if m > medal(str(lid)):
			s["medals"][lid] = m
	s["last_run"] = _num(s.get("last_run"))
	if typeof(s.get("look")) != TYPE_STRING or not open_looks().has(str(s["look"])):
		s["look"] = str(looks()[0]["id"])
	if typeof(s.get("last")) != TYPE_STRING or level(str(s["last"])).is_empty():
		s["last"] = str(levels()[0]["id"])


## A stored ghost is kept only if its inputs replay to a finish on exactly its stored tick.
func _ghost_ok(lid: String, e: Dictionary) -> bool:
	if not (typeof(e.get("ticks")) in [TYPE_INT, TYPE_FLOAT]) or typeof(e.get("tape")) != TYPE_ARRAY:
		return false
	var tape: Array = []
	var last := -1
	for ev in e["tape"]:
		if typeof(ev) != TYPE_ARRAY or (ev as Array).size() != 3:
			return false
		for x in ev:
			if not (typeof(x) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(x)):
				return false
		var t := int(ev[0])
		if t < last or t < 0 or not int(ev[1]) in [0, 1, 2] or absi(int(ev[2])) > SlimeSim.LEAN_STEPS:
			return false
		last = t
		tape.append([t, int(ev[1]), int(ev[2])])
	var cp := bool(e.get("cp", false)) if typeof(e.get("cp")) == TYPE_BOOL else false
	var g := SlimeSim.new(track(lid), tuning(), cp, tape)
	g.record_path = false
	g.run_out()
	if g.result != "finished" or g.finish_tick != int(e["ticks"]):
		return false
	e.clear()
	e["ticks"] = g.finish_tick
	e["tape"] = tape
	e["cp"] = cp
	return true


static func _num(v: Variant) -> int:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) and float(v) >= 0.0:
		return int(v)
	return 0
