extends RefCounted


# Same opening week and target stock (opening customers times maximum demand
# multiplier). Compare liquid cash after funding the next week in both games.
func _play(extract: bool) -> Array:
	var game = load("res://main.tscn").instantiate()
	game.events.rng.seed = 308 # Quiet economic baseline through the first hearing.
	Engine.get_main_loop().root.add_child(game)
	var cash := []
	for week in range(1, 9):
		if extract:
			game.phase_button.pressed.emit()
		else:
			game.paperwork.pressed.emit()
		if extract and week > 1:
			game.sale.pressed.emit()
		else:
			game.phase_button.pressed.emit()
		for i in range(14):
			game.phase_button.pressed.emit()
		game.order.value = (roundi(game.demand.START_CUSTOMERS * 1.3) - game.inventory.stock) * game.order.step
		if not extract:
			# Offset decay with $60 and put the rest of the design's $150 into marketing.
			game.maintenance.value = 60
			game.marketing.value = 90
			game.extra.value = game.debt.REQUIRED_WEEKLY_PAYMENT * 0.1
		game.phase_button.pressed.emit()
		cash.append(game.ledger.cash)
	game.free()
	return cash


func run(h) -> Dictionary:
	h.begin("eight weeks")
	var extract := _play(true)
	var diligent := _play(false)
	print("Extraction cash ", extract, "   Stewardship cash ", diligent)
	for i in range(3):
		h.assert_gt("early lead week %d" % (i + 1), extract[i], diligent[i])
	h.assert_lt("longer cost week 8", extract[7], diligent[7])
	return h.end()
