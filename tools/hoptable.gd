extends SceneTree
## Design helper: how far and how high each hop goes on flat ground.

func _initialize() -> void:
	var db: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tracks.json"))
	var tr := Track.new(db["levels"][0])
	for hold in [1, 6, 12, 18, 24, 30, 36, 45]:
		var line := "hold %2d:" % hold
		for lean in [-1.0, 0.0, 1.0]:
			var s := SlimeSim.new(tr, db["tuning"])
			s.press()
			for i in hold:
				s.step()
			s.release(lean)
			var top := s.pos.y
			var t0 := s.tick
			var x0 := s.pos.x
			s.step()
			while not s.grounded and not s.done:
				s.step()
				top = minf(top, s.pos.y)
			for i in 30:
				s.step()
			line += "   lean %+.0f: %5.1f tiles long, %4.1f high, %2d ticks" % [lean, (s.pos.x - x0) / 24.0, (tr.start.y - top) / 24.0, s.land_tick - t0]
		print(line)
	quit()
