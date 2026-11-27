extends SceneTree
## Design helper: plays each course with the careful autopilot (HopPlanner) and
## stores what it did as the course's reference "plan" in data/tracks.json,
## with medal times: gold is the careful run's time rounded up to the next half
## second, silver the slowest of 8 sloppy runs (late reactions, holds up to
## 3 ticks off) rounded up, plus half a second. Re-run after changing a course
## or the tuning, then run tools/track_report.gd.
##   godot --headless --path . --script res://tools/plan_tracks.gd -- [only=<id>]

func _initialize() -> void:
	var path := "res://data/tracks.json"
	var db: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var only := ""
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("only="):
			only = str(a).substr(5)
	for lv in db["levels"]:
		if only != "" and str(lv["id"]) != only:
			continue
		var tr := Track.new(lv)
		if not tr.problems().is_empty():
			print("%s: %s" % [lv["id"], ", ".join(tr.problems())])
			continue
		var clean := HopPlanner.autopilot(tr, db["tuning"])
		if clean["result"] != "finished":
			print("%s: the careful run didn't finish (%s)" % [lv["id"], clean["result"]])
			continue
		var worst := 0.0
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var all_ok := true
		for k in 8:
			var r := HopPlanner.autopilot(tr, db["tuning"], rng)
			if r["result"] != "finished":
				all_ok = false
			worst = maxf(worst, (r["sim"] as SlimeSim).seconds())
		var gold := ceilf((clean["sim"] as SlimeSim).seconds() * 2.0) / 2.0
		lv["plan"] = clean["plan"]
		lv["gold"] = gold
		lv["silver"] = minf(maxf(gold + 1.0, ceilf(worst * 2.0) / 2.0 + 0.5), float(lv.get("limit", 15.0)) - 0.5)
		print("%s: careful %.2f s (%d hops), sloppy worst %.2f s%s -> gold %.1f, silver %.1f" % [lv["id"], (clean["sim"] as SlimeSim).seconds(), (clean["plan"] as Array).size(), worst, "" if all_ok else " (SOME SLOPPY RUNS FAILED)", gold, float(lv["silver"])])
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(db, "\t") + "\n")
	f.close()
	quit()
