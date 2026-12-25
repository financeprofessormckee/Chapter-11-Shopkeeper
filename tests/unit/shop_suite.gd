extends RefCounted


func run(h) -> Dictionary:
	h.begin("shop maintenance")
	var shop := preload("res://scripts/ShopModel.gd").new()
	var first := shop.update_week(0)
	h.assert_close("decay", 53.5, first.condition)
	h.assert_close("service", 1.021, first.efficiency_mult)
	h.assert_close("upkeep", 780, first.upkeep_cost)
	h.assert_close("maintenance offsets decay", 53.5, shop.update_week(60).condition)
	h.assert_close("repair capped", 56, shop.update_week(500).condition)
	shop.condition = 1
	var ruined := shop.update_week(0)
	h.assert_close("floor", 0, ruined.condition)
	h.assert_close("risk", 0.16, ruined.breakdown_risk)
	shop = preload("res://scripts/ShopModel.gd").new()
	var names := []
	while shop.next_upgrade():
		names.append(shop.next_upgrade().name)
		shop.upgrade()
		if names.size() == 1:
			h.assert_close("renovation repairs", 70, shop.condition)
			var renovated := shop.update_week(0)
			h.assert_close("renovated decay", 68, renovated.condition)
			h.assert_close("renovated service", 0.8 + 0.006 * 68, renovated.efficiency_mult)
			h.assert_true("renovated burden", renovated.upkeep_cost == 1030.0 and renovated.expansion_bonus == 0.0)
		elif names.size() == 2:
			h.assert_close("new equipment", 100, shop.durability)
			var equipped := shop.update_week(100)
			h.assert_close("condition gets 70%", 68 + 1.75 - 2.5, equipped.condition)
			h.assert_close("equipment gets 30%", 99.75, shop.durability)
			h.assert_close("equipped service", 1.1 * (0.8 + 0.006 * equipped.condition), equipped.efficiency_mult)
			h.assert_eq("equipped burden", 1230.0, equipped.upkeep_cost)
	h.assert_eq("ladder order", ["Renovation", "Equipment", "Expansion"], names)
	shop.upgrade()
	var full := shop.update_week(0)
	h.assert_true("ladder ends", shop.capex_tier == 3 and full.upkeep_cost == 1630.0 and full.expansion_bonus == 100.0)
	h.assert_close("full decay", 67.25 - 3, full.condition)
	var game = load("res://main.tscn").instantiate()
	game.events.rng.seed = 308 # Quiet economic baseline through the first hearing.
	Engine.get_main_loop().root.add_child(game)
	game.premises.condition = 0
	for i in range(16):
		game.phase_button.pressed.emit()
	h.assert_eq("restricted sales", 168, game.pending.units_sold)
	h.assert_eq("service shortfall", 72, game.pending.unserved)
	h.assert_false("stock available", game.pending.stockout_week)
	game.free()
	return h.end()
