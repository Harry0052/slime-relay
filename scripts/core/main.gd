extends Node
## Boot: load content and the save file, configure the UI kit, start the flow.

const HOW_TO_PLAY := "Get your slime to the finish line in 15 seconds.\n\nPress and hold anywhere on the course to charge a hop, then let go: the longer you hold, the higher and further it goes. While holding, slide your finger right to lean forward (a longer, lower hop) or left to lean back (a shorter, higher one). The dotted arc shows where you'll land.\n\nTrampolines bounce you high (hop just as you land on one to go higher still), slides carry you along, and spikes and zappers end the run - zappers switch on and off on a steady beat. Let go just before you land and the slime hops the moment it touches down.\n\nYour best run races beside you as a see-through ghost, so you can see where it was faster. Finish a course to open the next one; quick times earn silver and gold medals, and medals open new slime looks.\n\nBeginner checkpoints (in the settings) put you back at the last flag when you fall, while the clock keeps running."


func _ready() -> void:
	GameData.load_all()
	Save.setup(Progress.DEFAULTS, Progress.SAVE_VERSION, Callable(), Progress.sanitize)
	var body: FontFile = load("res://assets/fonts/Fredoka-Variable.ttf")
	var display: FontFile = load("res://assets/fonts/LilitaOne-Regular.ttf")
	UI.configure(Pal.ui(), UI.weight(body, 500), UI.weight(body, 600), display, 18.0)
	UI.text_scale = 1.15 if bool(Save.setting("large_text", false)) else 1.0
	App.start(self, {
		"screens": {
			"home": load("res://scenes/home.tscn"),
			"courses": load("res://scenes/courses.tscn"),
			"race": load("res://scenes/race.tscn"),
			"replay": load("res://scenes/replay.tscn"),
			"closet": load("res://scenes/closet.tscn"),
		},
		"first": "home",
		"bg": Pal.NAVY,
		"pause_modal": _pause_modal,
		"how_to_play": _how_to_play,
		"extra_toggles": [{"label": "Beginner checkpoints", "key": "checkpoints", "icon": "flag"}],
		"version": "Slime Relay %s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0")),
		"credits": "Slime Relay\nGame design, courses, code, art and sound are original to this project.\n\nFonts: Fredoka and Lilita One, used under the SIL Open Font License 1.1.",
	})


func _how_to_play() -> void:
	App.push_modal(Panels.text_modal("How to play", HOW_TO_PLAY))


static func _pause_modal() -> KitModal:
	var m := KitModal.new("Paused", true, 340.0)
	m.add_button("Resume", "primary", "resume", Callable(), "play")
	m.add_action("Restart", "secondary", func() -> void:
		var cur: Variant = App.current
		var started: bool = cur != null and cur.has_method("run_started") and bool(cur.call("run_started"))
		if started and not await App.confirm("Restart?", "This run's time will be lost.", "Restart", "Keep going"):
			return
		m.close("restart")
		App.resume()
		if cur != null and cur.has_method("retry"):
			cur.call("retry"), "retry", "PauseRestart")
	m.add_action("Settings", "secondary", func() -> void: Panels.open_settings(), "gear")
	m.add_action("Courses", "ghost", func() -> void:
		m.close("courses")
		App.resume()
		App.go("courses", {}), "grid", "PauseCourses")
	return m
