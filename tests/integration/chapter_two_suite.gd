extends RefCounted

const PATH := "user://shopkeep_chapter_two_test.json"
const Chapter := preload("res://scripts/ChapterModel.gd")
const C2 := preload("res://scripts/chapters/Ch2Credibility.gd")


func _game():
	var g = load("res://main.tscn").instantiate()
	g.save_path = PATH
	g.events.rng.seed = 308
	Engine.get_main_loop().root.add_child(g)
	g.chapter.telemetry_path = ""
	return g


# Balanced play. Meets both opening suppliers and asks for credit once it is open.
func _week(g, orders := true) -> void:
	g.paperwork.pressed.emit()
	while not g.cycle.is_week_complete():
		var slot: String = g.cycle.current_slot_type()
		var id: String = g.suppliers.roster.keys()[g.cycle.current_day % 2]
		if slot == "Morning" and not g.suppliers.roster[id].met:
			g._meet_supplier(g.cycle.current_day % 2)
		elif slot == "Afternoon" and g.chapter.rules().CREDIT and g.suppliers.eligible(id, g.court.confidence):
			g._negotiate(g.cycle.current_day % 2)
		elif slot == "Evening" and not g.met_officer:
			g._meet_officer()
		else:
			g.phase_button.pressed.emit()
	g.phase_button.pressed.emit()
	g.order.value = maxf(0, 312 - g.inventory.stock) * g.order.step if orders else 0.0
	g.marketing.value = 90
	g.maintenance.value = 60
	g.extra.value = 25
	g.phase_button.pressed.emit()


func _to_chapter_two():
	var g = _game()
	for i in 8:
		_week(g)
	g.decision.pressed.emit()
	return g


func run(h) -> Dictionary:
	h.begin("chapter two")
	_rules(h)
	_spine(h)
	_credit(h)
	_play(h)
	_verdicts(h)
	_migration(h)
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	return h.end()


func _snap(edge: float) -> Dictionary:
	return {"operating_margin": 0.05 + edge * 0.0001, "missed_this_week": false, "turnover": 0.5 + edge * 0.001,
		"confidence": 50 + edge * 0.01, "suppliers_on_credit": 2 + int(edge), "reputation": 60 + edge * 0.01,
		"reserve": 1000 + edge * 0.01, "cash": 100.0,
		"capex_tier": 0, "specialty_launched": false, "equipment_durability": null}


func _rules(h) -> void:
	for edge in [-1.0, 0.0, 1.0]:
		var data := _snap(edge)
		var history := []
		for i in 10:
			history.append(data)
		var score: Dictionary = C2.evaluate(history, data)
		for i in 4:
			h.assert_eq("%s at %d" % [score.primary[i].label, edge], edge >= 0 or i == 1, score.primary[i].met)
		for item in score.commendations:
			h.assert_eq("%s at %d" % [item.label, edge], edge >= 0, item.met)
	var good := _snap(0)
	var poor := _snap(-1)
	h.assert_true("four good weeks of six", C2.evaluate([poor, poor, poor, good, good, good, good], good).primary[0].met)
	h.assert_false("three are too few", C2.evaluate([good, poor, poor, poor, good, good, good], good).primary[0].met)
	var missed := good.duplicate()
	missed.missed_this_week = true
	h.assert_false("an early miss still counts", C2.evaluate([missed] + range(9).map(func(_i): return good), good).primary[1].met)


# Drives the spine directly from a Chapter 1 result.
func _spine(h) -> void:
	for probation in [false, true]:
		var c := Chapter.new()
		c.start_chapter("ch1", {"cash": 1600.0, "supplier_reliability_best": 0 if probation else 50,
			"customer_base": 0.0, "condition": 0.0, "confidence": 50.0})
		for i in 8:
			c.on_week_end({"cash": 1600.0, "operating_margin": 0.1, "missed_this_week": false, "revenue": 1.0,
				"supplier_reliability_best": 0 if probation else 50, "customer_base": 0.0, "condition": 0.0,
				"confidence": 50.0, "turnover": 1.0, "suppliers_on_credit": 0, "reputation": 0.0, "reserve": 0.0})
		c.resume()
		h.assert_true("handoff", c.chapter_id == "ch2" and c.started == 8 and c.elapsed == 0 and c.deadline == 10
			and c.history.is_empty() and c.state.status == "active")
		h.assert_eq("probation carried", probation, c.flags.probation)
		h.assert_close("confidence carried", 45.0 if probation else 60.0, c.state.confidence)
		var good := _snap(0)
		var bad := _snap(-1)
		for i in 10:
			c.on_week_end(bad)
		h.assert_true("first failure extends", c.state.status == "extended" and c.flags.punitive and not c.flags.probation)
		c.resume()
		h.assert_true("six fresh weeks", c.started == 18 and c.deadline == 6 and c.history.is_empty() and c.state.remaining == 6)
		for i in 6:
			c.on_week_end(good if probation else bad)
		h.assert_eq("second review", "completed" if probation else "liquidated", c.state.status)
		h.assert_false("penalty ends", c.flags.punitive)
		if probation:
			c.resume()
			h.assert_true("on to Chapter 3", c.chapter_id == "ch3" and c.state.status == "active" and c.started == 24)
	var c := Chapter.new()
	c.start_chapter("ch2", _snap(0))
	var broke := _snap(0)
	broke.cash = -0.01
	for week in [broke, broke, _snap(0), broke, broke]:
		c.on_week_end(week)
	h.assert_true("a solvent week resets the count", c.state.status == "active" and c.insolvent_weeks == 2)
	var result := c.on_week_end(broke)
	h.assert_true("third week closes the shop", result.status == "liquidated" and result.outcome.verdict == "Insolvent"
		and not result.hearing_due)


func _credit(h) -> void:
	var planner := preload("res://scripts/CashPlanModel.gd").new()
	var bill := {"required": 250.0, "balance": 20000.0}
	var wish := {"order": 800.0, "marketing": 5000.0, "maintenance": 0.0, "extra": 0.0}
	var plan := planner.preview(1000, bill, wish, 5.0, 200.0, 1500.0)
	h.assert_true("credit order leaves cash alone", plan.order == 800.0 and plan.marketing == 550.0 and plan.reserve == 0.0)
	h.assert_eq("cash order shares the budget", 550.0, planner.preview(1000, bill, wish, 5.0, 200.0).order)
	h.assert_eq("credit works with an empty till", 800.0, planner.preview(100, bill, wish, 5.0, 0.0, 1500.0).order)
	wish.order = 9000.0
	h.assert_eq("credit limit", 1500.0, planner.preview(100, bill, wish, 5.0, 0.0, 1500.0).order)
	var s := preload("res://scripts/SupplierModel.gd").new()
	s.roster.hartmann.tier = 1
	s.update_week(1, "hartmann", 300, 0)
	s.update_week(2, "hartmann", 100, 0)
	h.assert_eq("nothing due early", 0.0, s.payable(3, 1000).due)
	h.assert_true("affordable part", s.payable(5, 350) == {"paid": 300.0, "due": 400.0})
	var late := s.update_week(5, "greenfield", 0, 350)
	h.assert_true("desk matches the draw", late.paid == 300.0 and late.confidence_delta == -1)
	h.assert_true("late account ships for cash", s.overdue("hartmann") and not s.quote("hartmann").on_credit
		and s.quote("hartmann").credit_terms == "COD" and s.roster.hartmann.tier == 1)
	h.assert_eq("paying up on a cash week", 50.0, s.update_week(6, "hartmann", 50, 100).upfront)
	h.assert_true("terms return", s.quote("hartmann").on_credit)


func _play(h) -> void:
	var g = _to_chapter_two()
	h.assert_true("chapter opens", g.chapter.chapter_id == "ch2" and g.cycle.current_week == 9
		and g.badge.text.begins_with("Chapter 2") and g.talk.visible)
	h.assert_eq("opening scene", g.dialogue.get_scene("ch2_opening")[0].line, g.talk.current.line)
	h.assert_true("four suppliers in every menu", [g.vendor.item_count, g.rush_vendor.item_count,
		g.meet.get_popup().item_count, g.negotiate.get_popup().item_count] == [4, 4, 4, 4])
	h.assert_eq("ten neighbors", 10, g.visit.get_popup().item_count)
	h.assert_false("mornings have no negotiation", g.negotiate.visible)
	g.phase_button.pressed.emit()
	h.assert_true("afternoons do", g.negotiate.visible)
	g._negotiate(3)
	h.assert_true("refusal costs only the slot", g.cycle.current_slot_type() == "Evening" and g.suppliers.roster.pennywhistle
		== {"reliability": 50, "tier": 0, "met": false} and g.talk.line.text in g.dialogue._load("pennywhistle").credit.refused)
	g.free()

	g = _to_chapter_two()
	var twin = _game()
	var heard := []
	var used_credit := false
	for week in range(9, 19):
		_week(g)
		if week < 18:
			heard.append([g.chapter.elapsed, g.talk.visible])
			used_credit = used_credit or not g.suppliers.invoices.is_empty()
			h.assert_true("save and load week %d" % (week + 1), g.save_game() and twin.load_game() and g.save_state() == twin.save_state())
		h.assert_true("cash stays funded week %d" % week, g.ledger.cash >= -0.001)
	for pair in heard:
		if pair[0] in [1, 2, 4, 5, 6, 8]:
			h.assert_true("beat or conference after week %d" % pair[0], pair[1])
	h.assert_true("bought on credit", used_credit)
	print("Chapter 2 balanced run: ", g.chapter.state.outcome, g.chapter.state.primary.map(func(i): return i.label),
		g.chapter.state.commendations.map(func(i): return i.label))
	h.assert_true("balanced play survives", g.hearing.visible and g.chapter.state.status == "completed")
	h.assert_false("second hearing can be left", g.decision.disabled)
	g.decision.pressed.emit()
	h.assert_true("trading continues", g.cycle.current_week == 19 and g.save_game() and twin.load_game()
		and g.save_state() == twin.save_state())
	g.free()
	twin.free()


func _verdicts(h) -> void:
	var g = _to_chapter_two()
	var twin = _game()
	for i in 10:
		_week(g)
		if i == 8:
			g.court.confidence = 0
			g.chapter.history[-1].missed_this_week = true
	h.assert_true("failure keeps the shop open", g.hearing.visible and g.chapter.state.status == "extended" and g.debt.punitive
		and g.review.text.contains("$375.00"))
	h.assert_eq("judge explains", g.dialogue.get_scene("ch2_hearing_fail")[0].line, g.talk.current.line)
	g.decision.pressed.emit()
	h.assert_true("second review clock", g.chapter.elapsed == 0 and g.chapter.deadline == 6 and not g.negotiate.disabled)
	h.assert_true("punitive slot", g.save_game() and twin.load_game() and g.save_state() == twin.save_state())
	_week(g)
	h.assert_close("raised payment", 375, g.last_payment.required)
	h.assert_true("story does not repeat", g.dialogue.get_scene("ch2_abernathy")[0].line != g.talk.current.get("line")
		or not g.talk.visible)
	for i in 5:
		_week(g)
		if i == 3:
			g.court.confidence = 0
			g.chapter.history[-1].missed_this_week = true
	h.assert_true("second failure closes it", g.chapter.state.status == "liquidated" and g.decision.text == "Restart shop"
		and g.talk.current.line == g.dialogue.get_scene("ch2_hearing_liquidation")[0].line)
	g.free()
	twin.free()

	g = _to_chapter_two()
	for i in 3:
		g.ledger.cash = -5000.0
		_week(g, false)
	h.assert_true("insolvency opens court early", g.hearing.visible and g.chapter.state.outcome.verdict == "Insolvent"
		and g.cycle.current_week == 11 and g.review.text.contains("Insolvent"))
	h.assert_true("before any prepayment", g.cycle.in_planning)
	g.free()


# Rebuild what v2 wrote and load it.
func _as_v2(data: Dictionary) -> Dictionary:
	data = data.duplicate(true)
	data.version = 2
	data.chapter.flags.erase("finale_pending")
	data.erase("specialty_units")
	data.premises.erase("durability")
	for key in ["specialty_stock", "specialty_value", "specialty_launched"]:
		data.inventory.erase(key)
	for lot in data.inventory.deliveries:
		lot.erase("specialty")
	for key in ["specialty", "capex"]:
		data.prev_plan.erase(key)
	for key in ["deadline", "started", "insolvent_weeks"]:
		data.chapter.erase(key)
	for id in C2.SUPPLIERS:
		data.people.npcs.erase(id)
		data.suppliers.roster.erase(id)
	for invoice in data.suppliers.invoices:
		invoice.erase("late")
	return data


func _migration(h) -> void:
	var g = _game()
	var loaded = _game()
	for i in 3:
		_week(g)
	var early: Dictionary = g.save_state()
	var old := _as_v2(early)
	old.chapter.flags = {}
	h.assert_true("v2 in Chapter 1", g.SaveFile.write(PATH, old) and loaded.load_game() and loaded.save_state() == early)
	for i in 5:
		_week(g)
	# v2 left a passed scorecard on file and kept trading.
	var finished: Dictionary = g.chapter.serialize()
	g.decision.pressed.emit()
	_week(g)
	old = _as_v2(g.save_state())
	for key in ["deadline", "started", "insolvent_weeks"]:
		finished.erase(key)
	finished.flags.erase("punitive")
	finished.flags.erase("finale_pending")
	old.chapter = finished
	h.assert_true("v2 after the hearing", g.SaveFile.write(PATH, old) and loaded.load_game())
	h.assert_true("Chapter 2 starts from the saved week", loaded.chapter.chapter_id == "ch2" and loaded.chapter.elapsed == 0
		and loaded.chapter.started == 9 and loaded.cycle.current_week == 10 and loaded.vendor.item_count == 4
		and loaded.ledger.serialize() == g.ledger.serialize())
	_week(loaded)
	h.assert_true("and plays on", loaded.chapter.elapsed == 1 and loaded.save_game() and g.load_game()
		and g.save_state() == loaded.save_state())
	var before: Dictionary = loaded.save_state()
	for change in [["chapter", "started", 3], ["chapter", "deadline", 7], ["chapter", "insolvent_weeks", 3],
			["chapter", "chapter_id", "ch9"], ["debt", "punitive", true]]:
		var bad: Dictionary = before.duplicate(true)
		bad[change[0]][change[1]] = change[2]
		h.assert_true("reject bad " + change[1], g.SaveFile.write(PATH, bad) and not loaded.load_game()
			and loaded.save_state() == before)
	old.chapter.state = {}
	for part in ["chapter", "people", "suppliers"]:
		var bad: Dictionary = old.duplicate(true)
		bad[part] = {}
		h.assert_true("reject torn v2 " + part, g.SaveFile.write(PATH, bad) and not loaded.load_game())
	g.free()
	loaded.free()
