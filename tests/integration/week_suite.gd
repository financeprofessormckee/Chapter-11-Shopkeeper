extends RefCounted


func run(h) -> Dictionary:
	h.begin("weekly dashboard")
	var shop = load("res://main.tscn").instantiate()
	shop.events.rng.seed = 308 # Quiet economic baseline through the first hearing.
	Engine.get_main_loop().root.add_child(shop)
	for week in range(1, 4):
		var tag := "week %d " % week
		h.assert_eq(tag + "calendar", 5, shop.calendar.get_child_count())
		for i in range(15):
			var slot: String = ["Morning", "Afternoon", "Evening"][i % 3]
			var date := "Week %d — Day %d, %s" % [week, 1 + floori(i / 3.0), slot]
			h.assert_eq(date, date, shop.date_label.text)
			shop.phase_button.pressed.emit()
		h.assert_eq(tag + "close", "Close the Books", shop.phase_button.text)
		shop.phase_button.pressed.emit()
		h.assert_eq(tag + "planning", "Open Next Week", shop.phase_button.text)
		shop.realize_week()
		h.assert_eq(tag + "single posting", week, shop.ledger.cash_history.size())
		h.assert_eq(tag + "statement", ["$3,020.00", "$3,190.00", "$2,160.00"][week - 1], shop.rows.get_child(-1).text)
		if week == 2:
			shop.order.value = 0
		if week == 3:
			h.assert_true("starved", shop.pending.stockout_week)
			h.assert_eq("revenue lost", 0.0, shop.pending.revenue)
		h.assert_eq(tag + "orders pending only", 0, shop.inventory.stock)
		shop.phase_button.pressed.emit()
		h.assert_eq(tag + "balance", [1820.0, 3190.0, 2160.0][week - 1], shop.ledger.cash)
		shop.apply_consequences()
		h.assert_eq(tag + "once", [3020.0, 3190.0, 2160.0][week - 1], shop.ledger.cash_history[-1])
		h.assert_eq(tag + "rollover", week + 1, shop.cycle.current_week)
	shop.buy.pressed.emit()
	h.assert_eq("immediate", 40, shop.inventory.stock)
	# Week one's paid order earned one point, reducing base cost to $4.99.
	h.assert_close("immediate charge", 2160 - 40 * 4.99 * 1.4, shop.ledger.cash)
	shop.serve.pressed.emit()
	h.assert_eq("service", 1, shop.service_units)
	h.assert_eq("actions use slots", "Evening", shop.cycle.current_slot_type())
	shop.free()
	return h.end()
