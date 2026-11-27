class_name Track
extends RefCounted
## One course (TrackSegment), authored as rows of tiles that snap to a grid
## (data/tracks.json). Every tile is 24 units square, y grows down.
##   #  solid candy block          T  trampoline (solid; bounces you high)
##   >  slide (solid; carries you right)
##   ^  floor spikes (the lower part of the tile hurts; the hitbox is a little
##      smaller than the drawing, to be fair)
##   v  ceiling spikes (the upper part hurts)
##   Z  zapper (a beam that switches on and off on a fixed beat)
##   C  checkpoint flag (beginner mode respawns here)
##   S  start (the slime stands here)     F  finish line (its column)
##   .  air

const TILE := 24.0
const SOLID := ["#", "T", ">"]

var id: String
var rows: PackedStringArray = PackedStringArray()
var cols: int = 0
var nrows: int = 0
var start: Vector2               # the slime's feet
var finish_x: float = 0.0
var checkpoints: Array[Vector2] = []   # feet positions, left to right
var zap_period: int = 120
var zap_on: int = 60
var limit_ticks: int = 900       # 15 s at 60 ticks a second


func _init(level: Dictionary) -> void:
	id = str(level.get("id", ""))
	for r in level.get("rows", []):
		rows.append(str(r))
	nrows = rows.size()
	for r in rows:
		cols = maxi(cols, r.length())
	var z: Dictionary = level.get("zap", {})
	zap_period = maxi(2, int(z.get("period", 120)))
	zap_on = clampi(int(z.get("on", 60)), 1, zap_period - 1)
	limit_ticks = int(round(float(level.get("limit", 15.0)) * 60.0))
	for y in nrows:
		for x in cols:
			match at(x, y):
				"S":
					start = Vector2((x + 0.5) * TILE, (y + 1) * TILE)
				"F":
					if finish_x == 0.0:
						finish_x = (x + 0.5) * TILE
				"C":
					checkpoints.append(Vector2((x + 0.5) * TILE, (y + 1) * TILE))
	checkpoints.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)


func at(x: int, y: int) -> String:
	if y < 0 or y >= nrows or x < 0:
		return "."
	var r := rows[y]
	return r[x] if x < r.length() else "."


func solid(x: int, y: int) -> bool:
	if x < 0:
		return true            # the start of the course is a wall
	return SOLID.has(at(x, y))


func width() -> float:
	return cols * TILE


func height() -> float:
	return nrows * TILE


## Is the zapper beam on at this tick?
func zap_live(tick: int) -> bool:
	return tick % zap_period < zap_on


## Hazard boxes that overlap `box` at this tick: returns "spikes", "zap" or "".
func hazard(box: Rect2, tick: int) -> String:
	var x0 := int(floor(box.position.x / TILE))
	var x1 := int(floor(box.end.x / TILE))
	var y0 := int(floor(box.position.y / TILE))
	var y1 := int(floor(box.end.y / TILE))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var c := at(x, y)
			if c == "^":
				if Rect2(x * TILE + 5.0, y * TILE + TILE * 0.55, TILE - 10.0, TILE * 0.45).intersects(box):
					return "spikes"
			elif c == "v":
				if Rect2(x * TILE + 5.0, y * TILE, TILE - 10.0, TILE * 0.45).intersects(box):
					return "spikes"
			elif c == "Z" and zap_live(tick):
				if Rect2(x * TILE + TILE * 0.5 - 4.0, y * TILE, 8.0, TILE).intersects(box):
					return "zap"
	return ""


## Checks the authored data: a start on solid ground, a finish, equal rows, known tiles.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if nrows < 6:
		out.append("too few rows")
	for r in rows:
		if r.length() != cols:
			out.append("rows differ in length")
			break
		for ch in r:
			if not "#T>^vZCSF.".contains(ch):
				out.append("unknown tile '%s'" % ch)
	if start == Vector2.ZERO:
		out.append("no start")
	elif not solid(int(start.x / TILE), int(start.y / TILE)):
		out.append("the start is not on solid ground")
	if finish_x <= start.x:
		out.append("no finish after the start")
	for c in checkpoints:
		if not solid(int(c.x / TILE), int(c.y / TILE)):
			out.append("a checkpoint is not on solid ground")
	return out
