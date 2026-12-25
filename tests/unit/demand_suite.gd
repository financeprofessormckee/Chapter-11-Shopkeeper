extends RefCounted

const Demand := preload("res://scripts/DemandModel.gd")


func run(h) -> Dictionary:
	h.begin("demand")
	var model := Demand.new()
	var first := model.update_week(10, 0, 50, 50)
	h.assert_eq("opening traffic", 240, first.demand_units)
	model.customer_base = 120
	h.assert_close("logistic growth", 3.0, model.update_week(10, 0, 50, 50).growth)
	model.customer_base = 240
	h.assert_close("at capacity", 0, model.update_week(10, 0, 50, 50).growth)
	model.customer_base = 400
	h.assert_lt("above capacity", model.update_week(10, 0).growth, 0)
	model.customer_base = 120
	h.assert_close("marketing capped", 7.2, model.update_week(10, 1000, 50, 50).growth)
	var income := func(price): return Demand.units_each(price) * (price - 5.0)
	for price in [8.0, 12.0, 20.0]:
		h.assert_lt("$%d earns less than the reference price" % price, income.call(price), income.call(10.0))
	h.assert_close("deep discount sells half again as much", 1.5, Demand.units_each(8.0))
	for price in [7, 13]:
		model = Demand.new()
		model.update_week(price, 0, 50, 50)
		h.assert_close("erosion at %d" % price, 230.4, model.customer_base)
	model.customer_base = 31
	h.assert_true("collapse", model.update_week(20, 0).new_collapse)
	h.assert_false("one warning", model.update_week(20, 0).new_collapse)
	model.customer_base = 59
	h.assert_false("recovery", model.update_week(10, 0).collapsed)
	var wide := preload("res://scripts/DemandModel.gd").new()
	var room := wide.update_week(10, 0, 55, 50, 1.0, 0, 100.0)
	h.assert_close("expansion raises capacity", 340 * (0.7 + 0.003 * 105), room.capacity)
	h.assert_eq("specialty share", 24, room.specialty_units)
	return h.end()
