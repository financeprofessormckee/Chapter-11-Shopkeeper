extends RefCounted


func run(h) -> Dictionary:
	h.begin("court confidence")
	var court := preload("res://scripts/ConfidenceModel.gd").new()
	var paid := {"required": 250, "extra": 25, "missed": false}
	var result := court.update_week(paid, true, 0, 10)
	h.assert_eq("source sum", 43.5, result.confidence)
	h.assert_eq("streak", 1, result.paperwork_streak)
	h.assert_close("credit", 0.7175, result.credit_multiplier)
	h.assert_close("weekly gains capped", 4, court.update_week(paid, true, 0, 10, 10).delta)
	var miss := {"required": 250, "extra": 0, "missed": true}
	result = court.update_week(miss, false, -1, -1)
	h.assert_eq("losses uncapped", -12.0, result.delta)
	h.assert_eq("filing reset", 0, result.paperwork_streak)
	h.assert_eq("lower bound", 0.0, court.update_week(miss, false, -1, -1, -100).confidence)
	return h.end()
