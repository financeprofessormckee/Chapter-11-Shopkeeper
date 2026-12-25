extends RefCounted

const PATH := "user://shopkeep_dialogue_test.json"


func _game(seed_value := 308):
	var g = load("res://main.tscn").instantiate()
	g.save_path = PATH
	g.events.rng.seed = seed_value
	Engine.get_main_loop().root.add_child(g)
	g.chapter.telemetry_path = ""
	return g


func _week(g) -> void:
	for i in 16:
		g.phase_button.pressed.emit()
	g.order.value = maxf(0, 312 - g.inventory.stock) * g.order.step
	g.marketing.value = 90
	g.maintenance.value = 60
	g.phase_button.pressed.emit()


func run(h) -> Dictionary:
	h.begin("dialogue flow")
	var g = _game()
	var box = g.talk
	var dashboard: Control = g.get_node("VBoxContainer")
	h.assert_true("opening scene", box.visible and box.shade.visible and box.speaker.text == "Ms. Vasquez")
	h.assert_true("dashboard focus locked", dashboard.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED)
	for i in 3:
		box.advance.pressed.emit()
	h.assert_true("choices replace Continue", box.choices.get_child_count() == 3 and not box.advance.visible and box.skip.visible)
	var rest: int = box.queue.size()
	box.choices.get_child(0).pressed.emit()
	h.assert_true("reply runs before the rest", box.queue.size() == rest + 1 and box.choices.get_child_count() == 0)
	for i in 3:
		box.advance.pressed.emit()
	h.assert_true("scene ends", not box.visible and dashboard.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_INHERITED)
	h.assert_true("scenes take no slot", g.cycle.slots_used == 0 and g._can_save())

	g.phase_button.pressed.emit()
	g.phase_button.pressed.emit()
	var ids: Array = g.people.directory().keys()
	g._visit(ids.find("sam"))
	h.assert_true("visit speaks", box.visible and not box.shade.visible and box.speaker.text == "Sam"
		and box.line.text == g.dialogue._load("sam").ch1.distant[0])
	h.assert_true("visit leaves dashboard live", dashboard.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_INHERITED)
	g.phase_button.pressed.emit()
	h.assert_false("next action clears the line", box.visible)
	g.phase_button.pressed.emit()
	g._meet_officer()
	h.assert_eq("tip for the unmet margin", g.dialogue.get_tip("margin", 1).line, box.line.text)

	_topics(h, g)
	_situations(h, g)
	g.free()
	_mayor(h)
	_hearing(h)
	DirAccess.remove_absolute(PATH)
	return h.end()


func _topics(h, g) -> void:
	var kept: Dictionary = g.chapter.state
	var cases := [
		[[true, true, true, true], [false, false, false, false], "steady"],
		[[false, false, false, false], [false, false, false, false], "payments"],
		[[false, false, true, false], [false, false, false, false], "cash"],
		[[true, true, false, false], [false, false, false, true], "supplier"]]
	for case in cases:
		var primary := []
		for i in 4:
			primary.append({"met": case[0][i], "at_risk": case[1][i]})
		g.chapter.state = {"status": "active", "primary": primary}
		h.assert_eq("tip topic " + case[2], case[2], g.Dashboard.tip_topic(g.chapter))
	g.chapter.state.status = "completed"
	h.assert_eq("tip after the hearing", "steady", g.Dashboard.tip_topic(g.chapter))
	g.chapter.state = kept


func _situations(h, g) -> void:
	var cash: float = g.ledger.cash
	h.assert_eq("no situation", "", g.Dashboard.visit_context(g, "sam").situation)
	g.chapter.state.remaining = 1
	h.assert_eq("hearing week", "hearing", g.Dashboard.visit_context(g, "sam").situation)
	g.ledger.cash = 249.0
	h.assert_eq("cannot cover the payment", "crisis", g.Dashboard.visit_context(g, "sam").situation)
	g.ledger.cash = cash


# The cameo week depends on the seed. Its scene must play once and not on load.
func _mayor(h) -> void:
	var g = _game(42)
	var scenes := 0
	for week in range(2, 7):
		_week(g)
		var cameo: bool = g.events.history.back().id == "mayor"
		h.assert_eq("scene only with cameo, week %d" % week, cameo, g.talk.visible)
		if cameo:
			scenes += 1
			h.assert_true("covers the dashboard", g.talk.shade.visible)
			h.assert_true("load replays nothing", g.save_game() and g.load_game() and not g.talk.visible)
	h.assert_eq("one cameo", 1, scenes)
	g.free()


func _hearing(h) -> void:
	var g = _game()
	var twin = _game()
	twin.talk.close()
	for i in 8:
		_week(g)
		_week(twin)
	h.assert_true("judge speaks", g.hearing.visible and g.talk.visible and g.talk.speaker.text == "Judge Hartwell")
	h.assert_true("hearing focus locked", g.hearing.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED)
	var met: int = g.chapter.state.commendations.filter(func(item): return item.met).size()
	h.assert_true("praise included", met > 0 and g.talk.queue.size() == 3 + met)
	g.talk.skip.pressed.emit()
	h.assert_true("report remains", not g.talk.visible and g.hearing.visible)
	h.assert_true("dialogue never moves the simulation", g.save_state() == twin.save_state())
	g.decision.pressed.emit()
	for i in 2:
		g.phase_button.pressed.emit()
	g._visit(g.people.directory().keys().find("okafor"))
	h.assert_eq("lines after the hearing", g.dialogue._load("okafor").ch2.distant[0], g.talk.line.text)
	g.free()
	twin.free()
