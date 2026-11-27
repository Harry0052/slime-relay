extends SceneTree
## Content report: every course played 20 times by a sloppy, human-paced
## autopilot (HopPlanner.autopilot: it reacts 0.2-0.4 s after landing, holds up
## to 3 ticks - 1/20 s - off what it meant, and picks each hop from wherever
## the slime really is). Checks that every run finishes inside the 15 s limit,
## and that the stored reference plan replays to exactly the same time from
## its recorded inputs (a ghost).
##   godot --headless --path . --script res://tools/track_report.gd
## Writes docs/track_report.txt.

const RUNS := 20


func _initialize() -> void:
	var db: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tracks.json"))
	var lines: PackedStringArray = ["Slime Relay content report: %d courses, %d sloppy runs each." % [db["levels"].size(), RUNS], ""]
	var ok := true
	for lv in db["levels"]:
		var tr := Track.new(lv)
		var probs := tr.problems()
		var ref := HopPlanner.play(tr, db["tuning"], lv["plan"])
		var rs: SlimeSim = ref["sim"]
		var ghost := SlimeSim.new(tr, db["tuning"], false, rs.tape)
		ghost.run_out()
		var replay_ok: bool = ref["result"] == "finished" and ghost.finish_tick == rs.finish_tick
		var rng := RandomNumberGenerator.new()
		rng.seed = 2024
		var fin := 0
		var times: Array = []
		for k in RUNS:
			var r := HopPlanner.autopilot(tr, db["tuning"], rng)
			if r["result"] == "finished" and (r["sim"] as SlimeSim).finish_tick < tr.limit_ticks:
				fin += 1
				times.append((r["sim"] as SlimeSim).seconds())
		times.sort()
		var good: bool = probs.is_empty() and replay_ok and fin == RUNS
		ok = ok and good
		lines.append("  %-15s reference %5.2f s (ghost replay %s)  sloppy runs finished %2d/%d  times %5.2f-%5.2f s (median %5.2f)  gold %4.1f  silver %4.1f  %s" % [
			str(lv["name"]), rs.seconds(), "exact" if replay_ok else "MISMATCH", fin, RUNS,
			float(times[0]) if times.size() > 0 else 0.0, float(times[-1]) if times.size() > 0 else 0.0, float(times[times.size() / 2]) if times.size() > 0 else 0.0,
			float(lv["gold"]), float(lv["silver"]), "OK" if good else "FAIL " + ", ".join(probs)])
		print(lines[-1])
	lines.append("")
	lines.append("RESULT: every course is finished by every sloppy human-paced run inside 15 s, and every reference run replays exactly from its inputs" if ok else "RESULT: FAIL - see above")
	print(lines[-1])
	var f := FileAccess.open("res://docs/track_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	quit(0 if ok else 1)
