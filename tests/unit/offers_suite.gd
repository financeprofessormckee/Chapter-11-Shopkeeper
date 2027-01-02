extends RefCounted

const PATH := "res://tests/results/unit_offers.json"
const Model := preload("res://scripts/OffersModel.gd")
const Tab := preload("res://scripts/OffersPanel.gd")
const Chapters := preload("res://scripts/ChapterModel.gd")


func _game():
	var g = load("res://main.tscn").instantiate()
	g.save_path = PATH
	g.events.rng.seed = 308
	Engine.get_main_loop().root.add_child(g)
	g.chapter.telemetry_path = ""
	return g


# A shop in the middle of trading, with one offer on the table.
func _with(id: String, cash := 9000.0):
	var g = _game()
	for supplier in ["castellan", "pennywhistle"]:
		g.suppliers.unlock(supplier)
		g.people.introduce(supplier)
	g.Dashboard.fill_menus(g)
	g.chapter.start_chapter("ch3", g._snapshot())
	g.ledger.cash = cash
	g.cycle.current_week = 20
	g.offers.current = {"id": id, "week": 20, "until": 20 + Model.OFFERS[id].open - 1}
	g._refresh()
	return g


func _close(g) -> Dictionary:
	while not g.cycle.in_planning:
		g.phase_button.pressed.emit()
	return g.pending


func run(h) -> Dictionary:
	h.begin("offers")
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	_calendar(h)
	_words(h)
	_taking(h)
	_weekly(h)
	_schedule(h)
	_supper(h)
	_ignored(h)
	_saves(h)
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	return h.end()


# When each offer is made, if every review is passed on time.
func _calendar(h) -> void:
	var starts := {"ch2": 9, "ch3": 19, "ch4": 31}
	var weeks := {}
	var last := 0
	for id in Model.OFFERS:
		var offer: Dictionary = Model.OFFERS[id]
		var rules = Chapters.REGISTRY[offer.chapter]
		var week: int = starts[offer.chapter] + offer.week
		h.assert_true(id + " starts after the last one closes", week > last)
		h.assert_true(id + " has a week to itself", not rules.BEATS.has(offer.week) and offer.week % 4 != 0)
		h.assert_true(id + " is made before the hearing", offer.week < rules.DEADLINE)
		for open in offer.open:
			weeks[week + open] = id
		last = week + offer.open - 1
	h.assert_true("nothing before week 14", weeks.keys().min() >= 14)
	h.assert_eq("an offer is open in week 35", "supper", weeks.get(35))
	var model := Model.new()
	h.assert_eq("no offer in the wrong week", "", model.open_week(15, "ch2", 6, true))
	h.assert_eq("no offer in a second review", "", model.open_week(16, "ch2", 7, false))
	h.assert_eq("the offer comes", "truck", model.open_week(16, "ch2", 7, true))
	h.assert_eq("it is made once", "", model.open_week(17, "ch2", 8, true))
	h.assert_eq("still open in its last week", "truck", model.current.get("id"))
	model.open_week(18, "ch2", 9, true)
	h.assert_true("then it lapses and the next comes", model.answers.truck == "left" and model.current.id == "noon")


# Every offer has its scenes, its closing lines, and labels that fit their buttons.
func _words(h) -> void:
	var dialogue := preload("res://scripts/DialogueModel.gd").new()
	var decisions: Dictionary = dialogue.get_finale("retrospective").decisions
	for id in Model.OFFERS:
		h.assert_true(id + " scene", dialogue.get_scene("offer_" + id).size() >= 2)
		for choice in ["a", "b"]:
			h.assert_false("%s reply %s" % [id, choice], dialogue.get_scene("offer_%s_%s" % [id, choice]).is_empty())
			h.assert_false("%s ending %s" % [id, choice], decisions[id][choice].is_empty())
			h.assert_true("%s label %s" % [id, choice], Model.terms(id, choice).label.length() <= 24)
	h.assert_eq("no endings for offers that don't exist", Model.OFFERS.keys().size(), decisions.size())
	# The speakers quote sums, which have to match the terms.
	for quote in [["truck", "$1,500"], ["truck", "eighteen percent"], ["noon", "forty-five"], ["schedule", "$450"], ["schedule", "$600"],
			["schedule", "$150"], ["schedule", "$250"], ["shelf", "$2,400"], ["shelf", "$170"], ["backroom", "$3,500"],
			["backroom", "$150"], ["savings", "$4,500"], ["savings", "$5,150"], ["supper", "$400"], ["supper", "$1,400"]]:
		h.assert_true("%s quotes %s" % quote, JSON.stringify(dialogue.get_scene("offer_" + quote[0])).contains(quote[1]))
	h.assert_true("June and the hall give their dates", Model.terms("savings", "b").later.in == 9 and Model.terms("supper", "a").order.in == 3)
	# A shop that needed a second review gets its offers later, so nobody may name a week.
	for id in Model.OFFERS:
		h.assert_false(id + " names no week", RegEx.create_from_string("week \\d").search(JSON.stringify(dialogue.get_scene("offer_" + id))) != null)
	var g = _with("savings")
	var text: String = Tab.offer_text(g)
	for part in ["Pay $4,500.00 now", "$5,150.00 comes off the loan today", "Goods from Greenfield Farms cost 8% less, for good",
			"$4,500.00 comes back to you as week 29 opens"]:
		h.assert_true("terms shown: " + part, text.contains(part))
	g._answer("b")
	h.assert_true("closing screen", preload("res://scripts/FinalePlayer.gd").summary(g).contains(decisions.savings.b))
	g.free()
	g = _with("savings")
	h.assert_false("closing screen without offers", preload("res://scripts/FinalePlayer.gd").summary(g).contains("What you decided"))
	g.free()


# What happens on the day, and who may answer when.
func _taking(h) -> void:
	var g = _with("savings", 4499.0)
	h.assert_true("too dear", not g.can_answer("a") and not g.can_answer("b") and g.can_answer("left"))
	g._answer("a")
	h.assert_true("nothing taken", g.ledger.cash == 4499.0 and g.offers.current.id == "savings")
	g.ledger.cash = 4500.0
	var slots: int = g.cycle.slots_used
	g._answer("a")
	h.assert_close("paid", 0.0, g.ledger.cash)
	h.assert_close("off the loan", 24000.0 - 5150.0, g.debt.principal)
	h.assert_true("no action slot", g.cycle.slots_used == slots and g.cycle.current_day == 1)
	g._answer("b")
	h.assert_true("one answer only", g.offers.answers.savings == "a" and g.debt.principal == 18850.0)
	g.free()
	g = _with("savings")
	_close(g)
	h.assert_false("not at the Planning Desk", g.can_answer("a"))
	g.free()
	g = _with("savings")
	g._answer("b")
	h.assert_eq("June remembers", 70, g.suppliers.roster.greenfield.reliability)
	h.assert_close("June's price", 480.0 / 500.0 * 0.92, g.suppliers.quote("greenfield").unit_cost_mult)
	h.assert_close("nobody else's", 1.0, g.suppliers.quote("hartmann").unit_cost_mult)
	h.assert_close("not due yet", 0.0, g.offers.collect(28))
	h.assert_close("June pays it back", 4500.0, g.offers.collect(29))
	h.assert_close("once", 0.0, g.offers.collect(29))
	g.free()


# Each weekly term, measured against the same week without it.
func _weekly(h) -> void:
	var plain = _with("noon")
	var before := _close(plain)
	var net: float = before.net
	for row in [["noon", "a", "demand_units", 45], ["noon", "b", "other", 30.0], ["shelf", "b", "other", -170.0],
			["backroom", "a", "other", 40.0], ["book", "b", "other", 130.0]]:
		var g = _with(row[0])
		g._answer(row[1])
		var after := _close(g)
		h.assert_close("%s %s %s" % [row[0], row[1], row[2]], row[3], after[row[2]] - before[row[2]], 0.001)
		g.free()
	var g = _with("book")
	g._answer("a")
	var cash: float = g.ledger.cash
	var after := _close(g)
	h.assert_eq("more demand", roundi(before.demand_units * 1.08), after.demand_units)
	h.assert_close("lent, not spent", after.net + after.adjustment, after.cash - cash, 0.001)
	h.assert_close("the book is not a cost", before.other, after.other, 1.0)
	g.free()
	g = _with("backroom")
	g._answer("a")
	h.assert_close("more room", before.capacity + 80.0 * (before.capacity / 240.0), _close(g).capacity, 0.001)
	g.free()
	g = _with("shelf")
	g._answer("a")
	# 240 customers, a tenth of them, less 3%. The extra 18 wait until the line is on sale.
	h.assert_eq("nobody wants what was never sold", 23, _close(g).specialty_units)
	g.free()
	g = _with("shelf")
	g.inventory.specialty_launched = true
	g._answer("a")
	h.assert_eq("more specialty demand", 41, _close(g).specialty_units)
	g.free()
	var model := Model.new()
	model.current = {"id": "truck", "week": 16, "until": 17}
	model.answer("a", 3)
	var ids := ["hartmann", "greenfield", "castellan", "pennywhistle"]
	h.assert_eq("the others mind", {"greenfield": -5, "castellan": -5, "pennywhistle": -5}, model.settle(ids).reliability)
	for i in 12:
		model.settle(ids)
	h.assert_close("still in force at the last close", 0.82, model.cost("hartmann"))
	model.settle(ids)
	h.assert_true("fourteen closes, then over", model.cost("hartmann") == 1.0 and model.settle(ids).reliability.is_empty())
	model.current = {"id": "truck", "week": 16, "until": 17}
	model.answer("b", 3)
	for i in 40:
		model.settle(ids)
	h.assert_close("for good", 0.93, model.cost("pennywhistle"))
	h.assert_gt("the week without offers made money", net, 0.0)
	plain.free()


# The new payment is what the court's coverage test sees, and it ends with the hearing.
func _schedule(h) -> void:
	for row in [["a", 450.0], ["b", 150.0]]:
		var g = _with("schedule")
		g.chapter.elapsed = 10
		g.chapter.deadline = 12
		g.chapter.state.remaining = 2
		g._answer(row[0])
		for i in 2:
			_close(g)
			h.assert_close("payment asked " + row[0], row[1], g.debt.quote(g.court.confidence).required)
			g.phase_button.pressed.emit()
			h.assert_close("payment made " + row[0], row[1], g.last_payment.payment_made)
			h.assert_close("coverage " + row[0], g.chapter.history.back().net / row[1], g.chapter.history.back().dscr)
		h.assert_true("hearing", g.hearing.visible)
		h.assert_close("the old payment returns " + row[0], 250.0, g.debt.weekly)
		g.free()
	var g = _with("schedule")
	g._answer("a")
	g.debt.punitive = true
	h.assert_close("a penalty still applies on top", 675.0, g.debt.quote(50.0).required)
	g.free()


func _supper(h) -> void:
	for ready in [true, false]:
		var g = _with("supper")
		g._answer("a")
		h.assert_true("told in advance", Tab.standing_text(g).contains("300 extra units are wanted in week 23"))
		g.cycle.current_week = 22
		h.assert_eq("not before its week", 0, g.offers.units(22))
		h.assert_true("on the Planning Desk", Tab.plan_text(g).contains("300 units"))
		g.cycle.current_week = 23
		g.inventory.stock = 900 if ready else 300
		g.inventory.stock_value = g.inventory.stock * 5.0
		var reputation: float = g.brand.reputation
		var result := _close(g)
		h.assert_eq("supper served" if ready else "supper short", not ready, result.stockout_week)
		h.assert_close("the cost of running short", 150.0 + result.carrying + result.waste + (0.0 if ready else 400.0), result.other, 0.001)
		h.assert_true("the town notices", g.brand.reputation > reputation if ready else g.brand.reputation < reputation - 9)
		g.free()


# Whoever ignores the offers plays the game as it was.
func _ignored(h) -> void:
	for lapse in [true, false]:
		var g = _with("shelf")
		var plain = _with("shelf")
		plain.offers.current = {}
		plain.offers.answers = {"shelf": "left"}
		if lapse:
			g.offers.current.until = 20
		else:
			g._answer("left")
		for game in [g, plain]:
			for i in 3:
				_close(game)
				game.phase_button.pressed.emit()
		h.assert_true("nothing changes, %s" % ("lapsed" if lapse else "turned down"), _without_log(g) == _without_log(plain))
		g.free()
		plain.free()


func _without_log(g) -> Dictionary:
	var state: Dictionary = g.save_state()
	state.chapter.erase("event_counts")
	return state


func _saves(h) -> void:
	var player := preload("res://tests/balance/offers_player.gd").new()
	var g = _game()
	var other = _game()
	var plan := {"truck": "a", "noon": "b"}
	var kept := {}
	while g.cycle.current_week < 21:
		player.week(g, plan)
		if g.hearing.visible:
			g.decision.pressed.emit()
		if g.cycle.current_week in [16, 17, 20]:
			h.assert_true("save week %d" % g.cycle.current_week, g.save_game() and other.load_game())
			h.assert_true("same state week %d" % g.cycle.current_week, g.save_state() == other.save_state())
			h.assert_true("same terms week %d" % g.cycle.current_week, g.suppliers.deals == other.suppliers.deals
				and g.debt.weekly == other.debt.weekly and Tab.offer_text(g) == Tab.offer_text(other)
				and Tab.standing_text(g) == Tab.standing_text(other))
			kept[g.cycle.current_week] = g.save_state()
			player.week(other, plan)
			h.assert_true("no script error", other.cycle.current_week >= 16)
	h.assert_true("offer on file", kept[16].offers.current.id == "truck" and kept[20].offers.running.size() == 2)
	# A version 5 slot has no offers, and goes on to receive the ones still to come.
	var old: Dictionary = kept[17].duplicate(true)
	old.erase("offers")
	old.version = 5
	h.assert_true("version 5 loads", g.SaveFile.write(PATH, old) and other.load_game())
	h.assert_true("with nothing in force", other.offers.answers.is_empty() and other.suppliers.quote("hartmann").unit_cost_mult
		== (550 - other.suppliers.roster.hartmann.reliability) / 500.0)
	player.week(other, plan)
	h.assert_eq("and the next offer comes", "noon", other.offers.current.get("id"))
	for damage in [
			func(o): o.erase("due"), func(o): o.current = {"id": "nothing", "week": 20, "until": 21},
			func(o): o.current.until = 30, func(o): o.answers.truck = "c", func(o): o.running[0].choice = "b",
			func(o): o.running[0].choice = "left", func(o): o.running[0].left = -1, func(o): o.running[0].left = 1.5,
			func(o): o.due.append({"id": "truck", "choice": "a", "week": 30}), func(o): o.answers.erase("truck")]:
		var broken: Dictionary = kept[20].duplicate(true)
		damage.call(broken.offers)
		g.SaveFile.write(PATH, broken)
		h.assert_false("damaged offers refused", other.load_game())
	g.free()
	other.free()
