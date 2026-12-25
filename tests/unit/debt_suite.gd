extends RefCounted


func run(h) -> Dictionary:
	h.begin("debt and cash plan")
	var debt := preload("res://scripts/DebtModel.gd").new()
	var planner := preload("res://scripts/CashPlanModel.gd").new()
	var request := {"order": 203, "marketing": 60, "maintenance": -1, "extra": 100}
	var plan := planner.update_week(505, debt.quote(40), request, 5)
	h.assert_eq("whole units", 200.0, plan.order)
	h.assert_eq("capped marketing", 55.0, plan.marketing)
	h.assert_eq("cash ceiling", 0.0, plan.extra + plan.maintenance + plan.reserve)
	var first := debt.update_week(500, 25, 40)
	h.assert_close("interest first", 158.4, first.interest)
	h.assert_close("extra principal", 23883.4, first.principal)
	var missed := debt.update_week(249, 0, 40)
	h.assert_true("missed", missed.missed)
	h.assert_eq("no partial", 0.0, missed.payment_made)
	h.assert_eq("reset", 0, missed.streak)
	h.assert_close("arrears", first.principal + missed.interest + 275, missed.principal)
	debt.principal = 10
	h.assert_close("final payment", 10.03, debt.update_week(500, 200, 100).payment_made)
	h.assert_eq("paid off", 0.0, debt.principal)
	var game = load("res://main.tscn").instantiate()
	game.events.rng.seed = 308 # Quiet economic baseline through the first hearing.
	Engine.get_main_loop().root.add_child(game)
	for i in range(16):
		game.phase_button.pressed.emit()
	game.extra.value = 25
	game.marketing.value = 50
	game.maintenance.value = 25
	h.assert_eq("preview leaves cash alone", 3270.0, game.ledger.cash)
	game.phase_button.pressed.emit()
	h.assert_close("one draw plus allocations", 1720, game.ledger.cash)
	h.assert_close("liquid reserve", 1720, game.planner.reserve)
	h.assert_close("history settled once", 2995, game.ledger.cash_history[-1])
	h.assert_close("debt posted", first.principal, game.debt.principal)
	game.free()
	return h.end()
