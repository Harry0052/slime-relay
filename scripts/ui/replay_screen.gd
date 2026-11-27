extends Screen
## Replay comparison: the run you just made, rebuilt from nothing but its
## recorded inputs (T01), racing your best run's ghost on the same course,
## with both trails left behind so you can see where one was quicker.

var book: RelayBook
var lid: String = ""
var lv: Dictionary
var track: Track
var you: SlimeSim
var best: SlimeSim
var clock := SimClock.new()
var playing: bool = false
var _t: float = 0.0
var _view: CourseView
var _timer: Label
var _info: Label
var _again: KitButton


func _enter() -> void:
	App.set_state("RESULTS")
	book = Progress.book(Save.data)
	lid = str(screen_args.get("level", ""))
	if book.level(lid).is_empty():
		lid = str(book.levels()[0]["id"])
	lv = book.level(lid)
	track = book.track(lid)
	var safe := UI.safe_area(10.0, 640.0)
	add_child(safe)
	var col := UI.vbox(6)
	safe.add_child(col)
	var top := UI.hbox(8)
	col.add_child(top)
	var back := UI.icon_button("back", 56.0, "secondary")
	back.name = "BackButton"
	back.pressed.connect(func() -> void: App.go("race", {"level": lid}))
	top.add_child(back)
	var mid := UI.vbox(0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(mid)
	mid.add_child(UI.fit(UI.label("Replay: %s" % str(lv["name"]), 18, Pal.INK_SOFT, true)))
	_timer = UI.title("0.00", 34, Pal.INK)
	_timer.name = "Timer"
	mid.add_child(_timer)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(56, 56)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	_info = UI.label("", 16, Pal.INK_SOFT, true)
	_info.name = "InfoLine"
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_info)
	_view = CourseView.new()
	_view.name = "Course"
	_view.track = track
	_view.biome = Pal.biome(str(lv.get("biome", "meadow")))
	col.add_child(_view)
	var row := UI.hbox(8)
	col.add_child(row)
	_again = UI.button("Watch again", "secondary", "eye")
	_again.name = "WatchAgainButton"
	_again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_again.custom_minimum_size.y = 60
	_again.pressed.connect(start)
	row.add_child(_again)
	var race := UI.button("Race", "primary", "retry")
	race.name = "RaceButton"
	race.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	race.custom_minimum_size.y = 60
	race.pressed.connect(func() -> void: App.go("race", {"level": lid}))
	row.add_child(race)
	start()


## (Re)builds both runs from their inputs and plays them from the start.
func start() -> void:
	var tape: Array = screen_args.get("tape", [])
	you = SlimeSim.new(track, book.tuning(), bool(screen_args.get("cp", false)), tape)
	best = book.ghost(lid)
	if best != null and JSON.stringify(book.best_tape(lid)) == JSON.stringify(tape):
		best = null        # this run is the best run: no need to show it twice
	var you_look := book.look()
	_view.runners = [{"sim": you, "look": you_look, "alpha": 1.0, "trail": Color(Pal.INK, 0.8), "tag": "YOU"}]
	if best != null:
		_view.runners.append({"sim": best, "look": you_look, "alpha": 0.45, "trail": Color(Pal.INK_DARK, 0.45), "tag": "BEST"})
	_view.follow = you
	_view.snap_camera()
	clock.reset()
	playing = true
	_again.disabled = true
	_refresh()


func _process(delta: float) -> void:
	_t += delta
	_view.t = _t
	_view.calm = App.reduced_motion()
	if playing:
		for i in clock.advance(delta):
			you.step()
			you.events.clear()
			if best != null:
				best.step()
				best.events.clear()
			if you.done and (best == null or best.done):
				playing = false
				_again.disabled = false
				_refresh()
				break
	if App.reduced_motion():
		_view.snap_camera()
	else:
		_view.update_camera(delta)
	_timer.text = "%.2f" % (you.tick / 60.0)
	_view.queue_redraw()


func _refresh() -> void:
	var parts: PackedStringArray = []
	var mine := "You: " + ("%.2f s" % you.seconds() if you.done and you.result == "finished" else ("racing" if not you.done else you.result.replace("fell", "fell off").replace("time", "out of time").replace("zap", "zapped").replace("spikes", "spiked")))
	parts.append(mine)
	if book.has_best(lid):
		parts.append("Best: %.2f s%s" % [book.best_ticks(lid) / 60.0, " (the faded slime)" if best != null else " (this run)"])
	_info.text = "   ·   ".join(parts)


func on_back() -> bool:
	App.go("race", {"level": lid})
	return true
