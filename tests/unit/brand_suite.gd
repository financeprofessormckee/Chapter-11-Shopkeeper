extends RefCounted


func run(h) -> Dictionary:
	h.begin("brand")
	var brand := preload("res://scripts/BrandModel.gd").new()
	var good := brand.update_week(300, 0.95, false, 0.85, 40, false)
	h.assert_close("marketing and service", 52.5, good.reputation)
	h.assert_close("price tolerance", 1.025, good.price_tolerance_mult)
	var bad := brand.update_week(0, 0.94, true, 0.8, 39, true)
	h.assert_close("combined losses", 38, bad.reputation)
	h.assert_close("no repeat collapse penalty", 38, brand.update_week(0, 0, false, 1, 40, false).reputation)
	var demand := preload("res://scripts/DemandModel.gd").new()
	demand.update_week(8.5, 0, 50, 50, bad.price_tolerance_mult)
	h.assert_lt("smaller tolerance erodes customers", demand.customer_base, 240)
	return h.end()
