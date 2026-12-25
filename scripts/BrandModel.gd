class_name BrandModel
extends RefCounted

const START_REPUTATION := 50.0
var reputation := START_REPUTATION


func tolerance() -> float:
	return 0.5 + reputation / 100.0


func update_week(prev_marketing: float, served_ratio: float, stockout: bool,
		price_ratio: float, condition: float, new_collapse: bool) -> Dictionary:
	var gain := minf(prev_marketing / 100.0, 2.0)
	if served_ratio >= 0.95:
		gain += 0.5
	var loss := 2.0 if stockout else 0.0
	if price_ratio < 0.85:
		loss += 1.5
	if condition < 40:
		loss += 1.0
	if new_collapse:
		loss += 10
	reputation = clampf(reputation + minf(gain, 3) - loss, 0, 100)
	return {"reputation": reputation, "price_tolerance_mult": tolerance()}


func serialize() -> Dictionary:
	return {"reputation": reputation}


func deserialize(data: Dictionary) -> void:
	reputation = data.reputation
