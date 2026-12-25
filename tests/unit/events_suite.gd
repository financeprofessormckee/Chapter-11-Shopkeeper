extends RefCounted

const Events := preload("res://scripts/RandomEventsModel.gd")


func run(h) -> Dictionary:
	h.begin("events")
	var events := Events.new()
	var c := {"week": 2, "due": false, "condition": 45, "risk": 0.0, "chapter": "ch1", "reputation": 64}
	h.assert_eq("table size", 12, Events.EVENTS.size())
	for id in Events.EVENTS:
		if id not in ["breakdown", "mayor"]:
			h.assert_true("positive weight " + id, Events.WEIGHTS.get(id, 0) > 0)
		for key in Events.EVENTS[id][2]:
			h.assert_true("neutral " + key, Events.neutral_effects().has(key))
	for id in Events.ADVERSE:
		for key in Events.ADVERSE[id][1]:
			h.assert_true("variant " + key, Events.neutral_effects().has(key))
	for id in ["inspection", "paper", "delay"]:
		h.assert_false("locked " + id, events.eligible(id, c))
	c.merge({"chapter": "ch3", "due": true, "reputation": 65}, true)
	for id in ["inspection", "paper", "delay"]:
		h.assert_true("eligible " + id, events.eligible(id, c))
	var seen := {}
	var calm := 0
	events.rng.seed = 127
	for i in 2000:
		c.condition = 45 if i % 2 else 39
		var fx := events.update_week(c)
		var id: String = events.history.back().id
		seen[id] = fx
		if id == "calm":
			calm += 1
		if id in ["theft", "inspection", "review"]:
			seen[id + str(c.condition if id != "review" else fx.reputation)] = fx
	h.assert_true("roughly half quiet", calm > 900 and calm < 1100)
	for id in Events.WEIGHTS:
		h.assert_true("reachable " + id, seen.has(id))
	h.assert_true("inspection outcomes", seen.inspection45.reputation == 2 and seen.inspection39.expense == 150
		and seen.inspection39.reputation == -5)
	h.assert_true("theft doubles", seen.theft45.expense == 60 and seen.theft39.expense == 120)
	h.assert_true("review signs", seen.has("review4") and seen.has("review-4"))
	h.assert_true("calm resets", seen.calm == Events.neutral_effects())
	c.risk = 1.0
	h.assert_true("breakdown", events.update_week(c).damage and events.broken)
	h.assert_false("cannot stack", events.update_week(c).damage)
	h.assert_false("insufficient cash", events.repair(199))
	h.assert_true("pay once", events.repair(200) and not events.repair(200))
	var inv := preload("res://scripts/InventoryModel.gd").new(0, 10)
	inv.place_order(100)
	inv.place_order(60, 1.2)
	inv.receive_order(true)
	h.assert_true("only newest delayed", inv.stock == 20 and inv.deliveries.size() == 1)
	inv.receive_order()
	h.assert_true("lot preserved", inv.stock == 30 and inv.stock_value == 160)
	return h.end()
