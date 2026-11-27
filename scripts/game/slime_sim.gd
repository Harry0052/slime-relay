class_name SlimeSim
extends RefCounted
## The slime on a course (SlimeJumpMotor + ChargeIndicator + FinishTimer).
## Pure and fixed-step: everything moves in whole 1/60 s ticks, and the only
## things that change a run are press and release inputs, each stamped with the
## tick it was applied on. So a run can be replayed exactly from its inputs
## (InputReplay / LocalGhost: T01), and frame rate never changes the result
## (the screen turns frame time into ticks with SimClock: T02, T05).
##
## Hold to charge (a full charge takes `charge_ticks`), let go to hop: the
## charge sets the hop's height and length, and the lean picked by sliding the
## finger sets how far forward it goes. A hop happens if the slime is on the
## ground (or just left it); let go a moment before landing and it hops as
## soon as it lands. Trampolines bounce, slides carry you right. Spikes and
## zappers end the run, and so does falling; with beginner checkpoints on, you
## go back to the last flag instead (the clock keeps running). Crossing the
## finish line ends the run once, on the tick it happens (T03).

const DT := 1.0 / 60.0
const HW := 11.0          # half the slime's width
const HH := 18.0          # the slime's height
const LEAN_STEPS := 4     # the lean is stored as a whole number -4..4 (quarters)

var track: Track
var tun: Dictionary
var checkpoints_on: bool = false
var tick: int = 0
var pos: Vector2          # feet: bottom middle
var vel: Vector2 = Vector2.ZERO
var grounded: bool = true
var ground_kind: String = "#"
var coyote: int = 0
var held: bool = false
var hold_ticks: int = 0
var buffer: int = 0
var buf_charge: float = 0.0
var buf_lean: int = 0
var hops: int = 0
var deaths: int = 0
var cp: int = -1
var respawn_wait: int = 0
var done: bool = false
var result: String = ""   # "finished" | "fell" | "spikes" | "zap" | "time"
var finish_tick: int = -1
var land_tick: int = -100
var land_speed: float = 0.0
var air_vx: float = 0.0   # the hop's forward speed: a slime that bumps a wall slides up it and carries on over the top
var tape: Array = []      # [[tick, 1 = press / 0 = release / 2 = cancel, lean -4..4], ...]: this run's inputs
var events: Array[Dictionary] = []
var path: PackedVector2Array = PackedVector2Array()
var record_path: bool = true

var _replay: Array = []   # inputs to play back
var _replay_i: int = 0
var _pending: Array = []  # live inputs waiting for the next tick


func _init(p_track: Track, p_tun: Dictionary, p_checkpoints: bool = false, replay: Array = []) -> void:
	track = p_track
	tun = p_tun
	checkpoints_on = p_checkpoints
	pos = track.start
	_replay = replay
	path.append(pos)


## A copy that carries on from exactly this state (the planner uses it to try hops).
func clone() -> SlimeSim:
	var s := SlimeSim.new(track, tun, checkpoints_on)
	for k in ["tick", "pos", "vel", "grounded", "ground_kind", "coyote", "held", "hold_ticks", "buffer", "buf_charge", "buf_lean", "hops", "deaths", "cp", "respawn_wait", "done", "result", "finish_tick", "land_tick", "land_speed", "air_vx"]:
		s.set(k, get(k))
	s.tape = tape.duplicate(true)
	s.record_path = false
	s.path = PackedVector2Array()
	return s


# ---- input --------------------------------------------------------------------------------------------------

## Live input: applied (and stamped) on the next tick.
func press() -> void:
	_pending.append([1, 0])


func release(lean: float) -> void:
	_pending.append([0, quantize(lean)])


## Lets go of a hold without hopping (the app went to the background mid-hold).
func cancel() -> void:
	_pending.append([2, 0])


static func quantize(lean: float) -> int:
	return clampi(int(round(clampf(lean, -1.0, 1.0) * LEAN_STEPS)), -LEAN_STEPS, LEAN_STEPS)


## 0..1: how full the charge is.
func charge() -> float:
	return clampf(float(hold_ticks) / float(tun["charge_ticks"]), 0.0, 1.0)


func _apply(kind: int, lean_q: int) -> void:
	if kind == 1:
		if held:
			return
		held = true
		hold_ticks = 0
		tape.append([tick, 1, 0])
	elif kind == 2:
		if not held:
			return
		held = false
		hold_ticks = 0
		tape.append([tick, 2, 0])
	else:
		if not held:
			return
		held = false
		buf_charge = charge()
		buf_lean = lean_q
		buffer = int(tun["buffer_ticks"])
		hold_ticks = 0
		tape.append([tick, 0, lean_q])


# ---- stepping -----------------------------------------------------------------------------------------------

func step() -> void:
	if done:
		return
	while _replay_i < _replay.size() and int(_replay[_replay_i][0]) <= tick:
		var e: Array = _replay[_replay_i]
		if int(e[0]) == tick:
			_apply(int(e[1]), int(e[2]))
		_replay_i += 1
	for e in _pending:
		_apply(int(e[0]), int(e[1]))
	_pending.clear()
	if respawn_wait > 0:
		respawn_wait -= 1
		if respawn_wait == 0:
			_respawn()
		_tick_end()
		return
	if held:
		hold_ticks = mini(hold_ticks + 1, int(tun["charge_ticks"]))
	if buffer > 0 and (grounded or coyote > 0):
		_hop()
	_physics()
	if buffer > 0:
		buffer -= 1
	if done:
		return
	var why := track.hazard(_box().grow(-2.0), tick)
	if why != "":
		_die(why)
	elif pos.y > track.height() + 60.0:
		_die("fell")
	elif pos.x >= track.finish_x:
		_end("finished")
		finish_tick = tick
		return
	if not done and checkpoints_on and grounded and cp + 1 < track.checkpoints.size() and pos.x >= track.checkpoints[cp + 1].x - 12.0:
		cp += 1
		events.append({"type": "checkpoint", "at": pos})
	_tick_end()


func _tick_end() -> void:
	tick += 1
	if record_path and tick % 2 == 0:
		path.append(pos)
	if not done and tick >= track.limit_ticks:
		_end("time")


func _hop() -> void:
	var c := buf_charge
	# leaning forward makes a hop longer and lower (quicker); leaning back, shorter and higher
	var lean := float(buf_lean) / LEAN_STEPS
	var aim := 1.0 + float(tun["lean_aim"]) * lean
	var vy := lerpf(float(tun["hop_vy_min"]), float(tun["hop_vy_max"]), c) * (1.0 - float(tun["lean_lift"]) * lean)
	if ground_kind == "T":
		vy += float(tun["tramp_hop_bonus"])
	var carry := vel.x * float(tun["slide_carry"]) if ground_kind == ">" else 0.0
	vel = Vector2(lerpf(float(tun["hop_vx_min"]), float(tun["hop_vx_max"]), c) * aim + carry, -vy)
	air_vx = vel.x
	grounded = false
	coyote = 0
	buffer = 0
	hops += 1
	events.append({"type": "hop", "charge": c, "at": pos})


func _physics() -> void:
	vel.y = minf(vel.y + float(tun["gravity"]) * DT, float(tun["max_fall"]))
	if not grounded and vel.x == 0.0 and air_vx != 0.0:
		vel.x = air_vx     # stuck to a wall: try to carry on (blocked again while the wall is still there)
	var move := vel * DT
	var n := maxi(1, int(ceil(maxf(absf(move.x), absf(move.y)) / 6.0)))
	var was_grounded := grounded
	var landed := false
	var impact := 0.0
	for i in n:
		# across
		pos.x += move.x / n
		var hit := _solid_hit()
		if hit.size.x > 0.0:
			if move.x > 0.0:
				pos.x = hit.position.x - HW - 0.001
			elif move.x < 0.0:
				pos.x = hit.end.x + HW + 0.001
			vel.x = 0.0
			move.x = 0.0
		# up and down
		pos.y += move.y / n
		hit = _solid_hit()
		if hit.size.x > 0.0:
			if move.y > 0.0:
				pos.y = hit.position.y
				impact = vel.y
				landed = true
			else:
				pos.y = hit.end.y + HH + 0.001
			vel.y = 0.0
			move.y = 0.0
	# what's underfoot
	var under := _under()
	grounded = vel.y >= 0.0 and under != ""
	if grounded:
		ground_kind = under
		coyote = int(tun["coyote_ticks"])
		air_vx = 0.0
		if landed and not was_grounded:
			land_tick = tick
			land_speed = impact
			events.append({"type": "land", "speed": impact, "kind": under, "at": pos})
		if under == "T" and buffer == 0:
			# a trampoline throws you back up (a hop timed onto it goes higher)
			vel.y = -float(tun["tramp_vy"])
			vel.x *= 0.95
			air_vx = vel.x
			grounded = false
			events.append({"type": "bounce", "at": pos})
		elif under == ">":
			if landed and not was_grounded:
				vel.x = minf(vel.x, float(tun["slide_speed"]))
			vel.x = move_toward(vel.x, float(tun["slide_speed"]), float(tun["slide_accel"]))
		else:
			vel.x *= float(tun["landing_keep"]) if landed and not was_grounded else float(tun["ground_keep"])
			if absf(vel.x) < 2.0:
				vel.x = 0.0
	elif coyote > 0:
		coyote -= 1


func _box() -> Rect2:
	return Rect2(pos.x - HW, pos.y - HH, HW * 2.0, HH)


## The first solid tile the slime overlaps (zero-sized if none).
func _solid_hit() -> Rect2:
	var b := _box()
	var t := Track.TILE
	var x0 := int(floor((b.position.x + 0.0005) / t))
	var x1 := int(floor((b.end.x - 0.0005) / t))
	var y0 := int(floor((b.position.y + 0.0005) / t))
	var y1 := int(floor((b.end.y - 0.0005) / t))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if track.solid(x, y):
				return Rect2(x * t, y * t, t, t)
	return Rect2()


## The tile kind right under the feet ("" if none): the middle wins over the edges.
func _under() -> String:
	var t := Track.TILE
	var y := int(floor((pos.y + 0.5) / t))
	if absf(pos.y - y * t) > 0.01:
		return ""
	var mid := int(floor(pos.x / t))
	if track.solid(mid, y):
		return track.at(mid, y) if mid >= 0 else "#"
	for x in [int(floor((pos.x - HW + 0.5) / t)), int(floor((pos.x + HW - 0.5) / t))]:
		if track.solid(x, y):
			return track.at(x, y) if x >= 0 else "#"
	return ""


func _die(why: String) -> void:
	events.append({"type": "die", "why": why, "at": pos})
	if checkpoints_on:
		deaths += 1
		respawn_wait = int(tun["respawn_ticks"])
		vel = Vector2.ZERO
		held = false
		hold_ticks = 0
		buffer = 0
	else:
		_end(why)


func _respawn() -> void:
	pos = track.checkpoints[cp] if cp >= 0 else track.start
	vel = Vector2.ZERO
	air_vx = 0.0
	grounded = true
	ground_kind = "#"
	held = false
	hold_ticks = 0
	buffer = 0
	events.append({"type": "respawn", "at": pos})


func _end(why: String) -> void:
	done = true
	result = why
	held = false
	path.append(pos)
	events.append({"type": "end", "result": why})


## Runs to the end (replays and tests).
func run_out() -> String:
	while not done:
		step()
	return result


func seconds() -> float:
	return float(finish_tick if finish_tick >= 0 else tick) / 60.0


## A compact fingerprint of the whole state (tests compare runs with it).
func fingerprint() -> String:
	return "%d|%.6f,%.6f|%.6f,%.6f|%s|%d|%d|%s" % [tick, pos.x, pos.y, vel.x, vel.y, str(grounded), hold_ticks, hops, result]
