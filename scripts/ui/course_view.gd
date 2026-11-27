class_name CourseView
extends Control
## Draws a course with one or more slimes on it (the run, its ghost), following
## `follow` with the camera. The course is scaled to show about 11 tiles across
## (less on a short screen, so it always fits top to bottom), bottom-aligned
## under its sky.

var track: Track
var biome: Dictionary = {}
var runners: Array = []         # {"sim": SlimeSim, "look": Dictionary, "alpha": float, "trail": Color, "tag": String}
var follow: SlimeSim
var aim: PackedVector2Array = PackedVector2Array()
var aim_color: Color = Color(1, 1, 1, 0.9)
var cam_x: float = 0.0
var t: float = 0.0
var calm: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 260)


func scale_k() -> float:
	if track == null or size.x < 1.0 or size.y < 16.0:
		return 1.0
	return minf(size.x / (11.0 * Track.TILE), (size.y - 8.0) / track.height())


func view_w() -> float:
	return size.x / scale_k()


func origin() -> Vector2:
	var k := scale_k()
	return Vector2(-cam_x * k, size.y - track.height() * k - 4.0)


## Course point -> this control's local point.
func to_local_pt(p: Vector2) -> Vector2:
	return origin() + p * scale_k()


func cam_target() -> float:
	if follow == null or track == null:
		return 0.0
	return clampf(follow.pos.x - view_w() * 0.32, 0.0, maxf(0.0, track.width() - view_w()))


func snap_camera() -> void:
	cam_x = cam_target()


func update_camera(dt: float) -> void:
	cam_x = lerpf(cam_x, cam_target(), clampf(dt * 8.0, 0.0, 1.0))


func _draw() -> void:
	if track == null:
		return
	var k := scale_k()
	var o := origin()
	draw_set_transform(o, 0.0, Vector2(k, k))
	var vis := Rect2(cam_x, -o.y / k, view_w(), size.y / k)
	RelayArt.sky(self, vis, biome, cam_x, calm, t)
	var tick := follow.tick if follow != null else 0
	var cp := follow.cp if follow != null else -1
	RelayArt.tiles(self, track, biome, int(floor(cam_x / Track.TILE)) - 1, int(ceil((cam_x + view_w()) / Track.TILE)) + 1, tick, t, calm, cp)
	for r in runners:
		var s: SlimeSim = r["sim"]
		RelayArt.trail(self, s.path, r["trail"], 2.5)
	if aim.size() > 1:
		RelayArt.aim_arc(self, aim, aim_color)
	# ghosts first, the run on top
	for i in range(runners.size() - 1, -1, -1):
		var r: Dictionary = runners[i]
		var s: SlimeSim = r["sim"]
		if s.respawn_wait > 0 and int(s.respawn_wait / 4) % 2 == 0:
			continue
		var sq := RelayArt.squash(s, calm)
		var face := clampf(s.vel.x / 200.0, -1.0, 1.0)
		RelayArt.slime(self, s.pos, r["look"], sq.x, sq.y, face, float(r["alpha"]), t)
		if str(r.get("tag", "")) != "" and UI.font_bold != null:
			Draw.text(self, UI.font_bold, s.pos + Vector2(0, -34), str(r["tag"]), 11, Color(Pal.INK_DARK, 0.85))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
