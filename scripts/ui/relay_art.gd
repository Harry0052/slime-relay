class_name RelayArt
extends RefCounted
## Everything on a course, drawn in code in course units (callers set the
## transform): the biome sky, candy blocks with frosting, trampolines (a
## striped pad), slides (moving chevrons), spikes (triangles), zappers (a
## zig-zag beam when live, a dashed outline when off), checkpoint flags, the
## finish line (checks) and the slime itself - squashing while it charges,
## stretching as it flies and splatting when it lands, in any of its looks.


static func sky(ci: CanvasItem, rect: Rect2, b: Dictionary, cam_x: float, calm: bool, t: float) -> void:
	Draw.v_gradient(ci, rect, [b["sky_top"], b["sky_bottom"]])
	# far decorations, slower than the course
	var far: Color = b["far"]
	var px := cam_x * 0.35
	var x := -fmod(px, 180.0) - 180.0 + rect.position.x
	while x < rect.end.x + 180.0:
		var k := int(floor((x + px) / 180.0))
		var hgt := 60.0 + float(posmod(k * 37, 50))
		Draw.ellipse(ci, Vector2(x + 90.0, rect.end.y - 40.0), Vector2(110.0, hgt), far)
		x += 180.0


static func tiles(ci: CanvasItem, tr: Track, b: Dictionary, x0: int, x1: int, tick: int, t: float, calm: bool, reached_cp: int) -> void:
	var T := Track.TILE
	for y in tr.nrows:
		for x in range(maxi(0, x0), mini(tr.cols, x1 + 1)):
			var c := tr.at(x, y)
			var r := Rect2(x * T, y * T, T, T)
			match c:
				"#":
					if y < tr.nrows / 2 and _roof(tr, x, y):
						# cave roof: darker rock with drips underneath
						var rock: Color = (b["far"] as Color).darkened(0.25)
						ci.draw_rect(r, rock)
						if not tr.solid(x, y + 1):
							ci.draw_rect(Rect2(r.position.x, r.end.y - 5, T, 5), (b["block"] as Color).darkened(0.1))
							if (x * 5) % 3 == 0:
								Draw.ellipse(ci, Vector2(r.get_center().x, r.end.y + 1), Vector2(4, 6), (b["block"] as Color).darkened(0.1))
						continue
					ci.draw_rect(r, b["block"])
					if not tr.solid(x, y - 1):
						# frosting on top, with a drip
						ci.draw_rect(Rect2(r.position, Vector2(T, 7)), b["top"])
						if (x * 7 + y) % 3 == 0:
							ci.draw_circle(r.position + Vector2(T * 0.5, 7), 4.0, b["top"])
					if not tr.solid(x - 1, y):
						ci.draw_line(r.position, Vector2(r.position.x, r.end.y), b["block_edge"], 2.0)
					if not tr.solid(x + 1, y):
						ci.draw_line(Vector2(r.end.x, r.position.y), r.end, b["block_edge"], 2.0)
					if (x * 13 + y * 7) % 5 == 0 and tr.solid(x, y - 1):
						ci.draw_circle(r.get_center(), 2.5, Draw.alpha(b["block_edge"], 0.6))
				"T":
					ci.draw_rect(r, Pal.NAVY_SOFT)
					var pad := Rect2(r.position + Vector2(1, 0), Vector2(T - 2, 9))
					ci.draw_rect(pad, Pal.PEACH)
					for k in 3:
						ci.draw_line(pad.position + Vector2(4 + k * 8, 1), pad.position + Vector2(8 + k * 8, 8), Pal.PEACH_DEEP, 3.0)
					ci.draw_line(r.position + Vector2(5, 12), r.position + Vector2(T - 5, 18), Pal.INK, 2.0)
					ci.draw_line(r.position + Vector2(T - 5, 12), r.position + Vector2(5, 18), Pal.INK, 2.0)
				">":
					ci.draw_rect(r, Pal.LAVENDER_DEEP)
					ci.draw_rect(Rect2(r.position, Vector2(T, 8)), Pal.LAVENDER)
					var shift := 0.0 if calm else fmod(t * 30.0, 12.0)
					for k in 2:
						var cx := r.position.x + 4.0 + k * 12.0 + shift
						if cx < r.end.x - 6.0:
							ci.draw_polyline(PackedVector2Array([Vector2(cx, r.position.y + 12), Vector2(cx + 5, r.position.y + 16), Vector2(cx, r.position.y + 20)]), Pal.INK, 2.5)
				"^":
					for k in 3:
						var bx := r.position.x + 2.0 + k * 6.7
						ci.draw_colored_polygon(PackedVector2Array([Vector2(bx, r.end.y), Vector2(bx + 3.35, r.position.y + T * 0.42), Vector2(bx + 6.7, r.end.y)]), Pal.CORAL)
						ci.draw_polyline(PackedVector2Array([Vector2(bx, r.end.y), Vector2(bx + 3.35, r.position.y + T * 0.42), Vector2(bx + 6.7, r.end.y)]), Pal.INK, 1.5)
				"v":
					for k in 3:
						var bx := r.position.x + 2.0 + k * 6.7
						ci.draw_colored_polygon(PackedVector2Array([Vector2(bx, r.position.y), Vector2(bx + 3.35, r.position.y + T * 0.58), Vector2(bx + 6.7, r.position.y)]), Pal.CORAL)
						ci.draw_polyline(PackedVector2Array([Vector2(bx, r.position.y), Vector2(bx + 3.35, r.position.y + T * 0.58), Vector2(bx + 6.7, r.position.y)]), Pal.INK, 1.5)
				"Z":
					zapper(ci, r, tr.zap_live(tick), tr.at(x, y - 1) != "Z", tr.at(x, y + 1) != "Z", t, calm)
				"C":
					var idx := tr.checkpoints.find(Vector2((x + 0.5) * T, (y + 1) * T))
					flag(ci, Vector2((x + 0.5) * T, (y + 1) * T), idx <= reached_cp and idx >= 0)
				"F":
					pass
	finish(ci, tr)


## A solid tile hanging from the top of the course (every tile above it is solid too).
static func _roof(tr: Track, x: int, y: int) -> bool:
	for yy in range(0, y):
		if not tr.solid(x, yy):
			return false
	return true


static func zapper(ci: CanvasItem, r: Rect2, live: bool, top: bool, bottom: bool, t: float, calm: bool) -> void:
	var cx := r.get_center().x
	if top:
		ci.draw_rect(Rect2(cx - 8, r.position.y, 16, 6), Pal.INK_DARK)
	if bottom:
		ci.draw_rect(Rect2(cx - 8, r.end.y - 6, 16, 6), Pal.INK_DARK)
	if live:
		ci.draw_rect(Rect2(cx - 7, r.position.y, 14, r.size.y), Draw.alpha(Pal.BERRY, 0.3))
		var pts := PackedVector2Array()
		var wob := 0.0 if calm else t * 20.0
		for k in 7:
			var yy := r.position.y + k * r.size.y / 6.0
			pts.append(Vector2(cx + (4.0 if (k + int(wob)) % 2 == 0 else -4.0), yy))
		ci.draw_polyline(pts, Pal.BERRY, 3.0)
		ci.draw_polyline(pts, Pal.INK, 1.2)
	else:
		Draw.dashed_line(ci, Vector2(cx, r.position.y), Vector2(cx, r.end.y), Draw.alpha(Pal.INK_DARK, 0.45), 2.0, 4.0, 4.0)


static func flag(ci: CanvasItem, foot: Vector2, reached: bool) -> void:
	ci.draw_line(foot, foot + Vector2(0, -40), Pal.INK_DARK, 3.0)
	var top := foot + Vector2(1, -40 if reached else -20)
	var col := Pal.SLIME if reached else Pal.LAVENDER
	ci.draw_colored_polygon(PackedVector2Array([top, top + Vector2(18, 6), top + Vector2(0, 12)]), col)
	ci.draw_polyline(PackedVector2Array([top, top + Vector2(18, 6), top + Vector2(0, 12)]), Pal.INK_DARK, 1.5)


static func finish(ci: CanvasItem, tr: Track) -> void:
	var x := tr.finish_x - 6.0
	var y := 0.0
	var k := 0
	while y < tr.height():
		ci.draw_rect(Rect2(x, y, 6, 12), Pal.INK_DARK if k % 2 == 0 else Pal.INK)
		ci.draw_rect(Rect2(x + 6, y, 6, 12), Pal.INK if k % 2 == 0 else Pal.INK_DARK)
		y += 12.0
		k += 1


## The slime at `feet`: look = {"color", "extra"}; squash from 0 (none) to 1; alpha for the ghost.
static func slime(ci: CanvasItem, feet: Vector2, look: Dictionary, sx: float, sy: float, face: float, alpha: float = 1.0, t: float = 0.0) -> void:
	var col := Color(str(look.get("color", "6EEDB1")))
	col.a = alpha
	var edge := col.darkened(0.35)
	edge.a = alpha
	var w := SlimeSim.HW * 1.1 * sx
	var h := SlimeSim.HH * 1.05 * sy
	var pts := PackedVector2Array()
	for i in 21:
		var a := PI + PI * i / 20.0          # the dome, left to right over the top
		pts.append(feet + Vector2(cos(a) * w, -h * 0.35 + sin(a) * h * 0.65))
	pts.append(feet + Vector2(w, -h * 0.12))
	pts.append(feet + Vector2(w * 0.8, 0))
	pts.append(feet + Vector2(-w * 0.8, 0))
	pts.append(feet + Vector2(-w, -h * 0.12))
	ci.draw_colored_polygon(pts, col)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, edge, 2.0, true)
	# a shine
	Draw.ellipse(ci, feet + Vector2(-w * 0.45, -h * 0.72), Vector2(w * 0.18, h * 0.12), Color(1, 1, 1, 0.55 * alpha))
	# eyes look where it's going
	var ink := Color(Pal.INK_DARK, alpha)
	var white := Color(1, 1, 1, alpha)
	for side in [-1.0, 1.0]:
		var e := feet + Vector2(side * w * 0.36 + face * 2.5, -h * 0.55)
		Draw.ellipse(ci, e, Vector2(3.6, 4.4), white)
		ci.draw_circle(e + Vector2(face * 1.3, 0.6), 2.0, ink)
	ci.draw_arc(feet + Vector2(face * 2.0, -h * 0.36), 3.2, 0.3, PI - 0.3, 8, ink, 1.6)
	match str(look.get("extra", "none")):
		"leaf":
			var top := feet + Vector2(2, -h)
			ci.draw_line(top, top + Vector2(0, -5), Color(Color("3F9E63"), alpha), 2.0)
			Draw.ellipse(ci, top + Vector2(5, -7), Vector2(5, 2.6), Color(Color("7BD88F"), alpha))
		"bow":
			var top := feet + Vector2(-w * 0.45, -h * 0.9)
			ci.draw_colored_polygon(PackedVector2Array([top, top + Vector2(-6, -5), top + Vector2(-6, 5)]), Color(Pal.BERRY, alpha))
			ci.draw_colored_polygon(PackedVector2Array([top, top + Vector2(6, -5), top + Vector2(6, 5)]), Color(Pal.BERRY, alpha))
			ci.draw_circle(top, 2.2, Color(Pal.BERRY.darkened(0.2), alpha))
		"crown":
			var b0 := feet + Vector2(-6, -h + 1)
			ci.draw_colored_polygon(PackedVector2Array([b0, b0 + Vector2(12, 0), b0 + Vector2(12, -7), b0 + Vector2(9, -3), b0 + Vector2(6, -8), b0 + Vector2(3, -3), b0 + Vector2(0, -7)]), Color(Pal.GOLD, alpha))
			ci.draw_polyline(PackedVector2Array([b0, b0 + Vector2(12, 0), b0 + Vector2(12, -7), b0 + Vector2(9, -3), b0 + Vector2(6, -8), b0 + Vector2(3, -3), b0 + Vector2(0, -7), b0]), Color(Pal.PEACH_DEEP, alpha), 1.2)
		"stars":
			for p in [Vector2(-0.5, -0.3), Vector2(0.55, -0.25), Vector2(0.1, -0.85)]:
				Draw.star(ci, feet + Vector2(p.x * w, p.y * h), 2.8, Color(Pal.PEACH, alpha))
		"sprinkles":
			var cols := [Pal.BERRY, Pal.LAVENDER, Pal.SLIME, Pal.PEACH_DEEP]
			for i in 6:
				var p := feet + Vector2((-0.6 + i * 0.24) * w, -h * (0.22 + 0.5 * float((i * 7) % 3) / 2.0))
				ci.draw_line(p, p + Vector2(3, -2).rotated(i * 1.1), Color(cols[i % 4], alpha), 2.0)


## Squash and stretch for a slime state: [sx, sy].
static func squash(s: SlimeSim, calm: bool) -> Vector2:
	if calm:
		return Vector2.ONE
	var sx := 1.0
	var sy := 1.0
	if s.held and s.grounded:
		var c := s.charge()
		sx += 0.28 * c
		sy -= 0.3 * c
	elif not s.grounded:
		var k := clampf(-s.vel.y / 900.0, -0.5, 0.6)
		sy += 0.25 * k
		sx -= 0.15 * k
	var since := s.tick - s.land_tick
	if since >= 0 and since < 10:
		var a := (1.0 - since / 10.0) * clampf(s.land_speed / 600.0, 0.0, 1.0)
		sx += 0.35 * a
		sy -= 0.35 * a
	return Vector2(sx, sy)


## A dotted arc: where a hop would go if let go now (stops where it lands).
static func aim_arc(ci: CanvasItem, pts: PackedVector2Array, color: Color) -> void:
	for i in range(0, pts.size(), 3):
		ci.draw_circle(pts[i], 2.6 if i < pts.size() - 3 else 4.0, color)


static func trail(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float = 3.0) -> void:
	if pts.size() >= 2:
		ci.draw_polyline(pts, color, width, true)


## A medal: 1 bronze circle, 2 silver diamond, 3 gold star; 0 an empty ring.
static func medal(ci: CanvasItem, c: Vector2, r: float, m: int) -> void:
	match m:
		1:
			ci.draw_circle(c, r, Pal.BRONZE)
			Draw.ring(ci, c, r * 0.62, Pal.BRONZE.darkened(0.25), 2.0)
		2:
			var d := PackedVector2Array([c + Vector2(0, -r * 1.15), c + Vector2(r * 1.0, 0), c + Vector2(0, r * 1.15), c + Vector2(-r * 1.0, 0)])
			ci.draw_colored_polygon(d, Pal.SILVER)
			d.append(d[0])
			ci.draw_polyline(d, Pal.SILVER.darkened(0.35), 2.0)
		3:
			Draw.star(ci, c, r * 1.25, Pal.PEACH_DEEP)
			Draw.star(ci, c, r * 1.0, Pal.GOLD)
		_:
			Draw.ring(ci, c, r * 0.9, Color(1, 1, 1, 0.3), 2.0)
