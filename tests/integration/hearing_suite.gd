extends RefCounted


func run(h) -> Dictionary:
	h.begin("hearing")
	for target in ["Pass", "Fail", "Partial"]:
		var game = load("res://main.tscn").instantiate()
		game.events.rng.seed = 308 # Quiet economic baseline through the first hearing.
		Engine.get_main_loop().root.add_child(game)
		for week in range(1, 9):
			if target == "Pass":
				game.paperwork.pressed.emit()
			for i in range(15 if target == "Pass" else 16):
				game.phase_button.pressed.emit()
			if target == "Fail":
				game.order.value = 0
			else:
				game.order.value = (312 - game.inventory.stock) * game.order.step
				game.marketing.value = 90
				game.maintenance.value = 60
				game.extra.value = 25
			if target == "Partial" and week == 8:
				for supplier in game.suppliers.roster.values():
					supplier.reliability = 35
			game.phase_button.pressed.emit()
			h.assert_close("before prepayment", game.ledger.cash_history[-1], game.chapter.history[-1].cash)
		h.assert_true("hearing open", game.hearing.visible)
		h.assert_eq("verdict", target, game.chapter.state.outcome.verdict)
		h.assert_close("ordinary bill", 250, game.last_payment.required)
		h.assert_close("confidence", game.chapter.state.outcome.confidence, game.court.confidence)
		var principal: float = game.debt.principal
		game.phase_button.pressed.emit()
		game.apply_consequences()
		h.assert_close("single settlement", principal, game.debt.principal)
		h.assert_eq("frozen", 8, game.cycle.current_week)
		if target != "Fail":
			game.decision.pressed.emit()
			game.decision.pressed.emit()
			h.assert_eq("resume once", 9, game.cycle.current_week)
			for i in range(17):
				game.phase_button.pressed.emit()
			h.assert_close("next payment", 312.5 if target == "Partial" else 250, game.last_payment.required)
			h.assert_true("next chapter counts", game.chapter.chapter_id == "ch2" and game.chapter.elapsed == 1)
			h.assert_eq("probation carried", target == "Partial", game.chapter.flags.probation)
		game.free()
	return h.end()
