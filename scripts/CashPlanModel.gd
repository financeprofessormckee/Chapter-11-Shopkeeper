class_name CashPlanModel
extends RefCounted

var reserve := 0.0


# Fund required service before discretionary spending. Preserve liquid cash on a miss.
# Invoices due come out next, then an upgrade, which is bought whole or not at all.
# An order on credit costs no cash this week. Expansion holds the upgrade price and
# the unit cost and credit line for specialty goods.
func preview(cash: float, bill: Dictionary, requested: Dictionary, unit_cost: float,
		invoices := 0.0, credit := 0.0, expansion := {}) -> Dictionary:
	var available := maxf(0, cash - bill.required - invoices)
	var capex: float = expansion.get("capex", 0.0)
	var plan := {"capex": capex if capex <= available else 0.0}
	available -= plan.capex
	var steps := {"order": unit_cost, "specialty": expansion.get("unit_cost", 1.0)}
	var lines := {"order": credit, "specialty": expansion.get("credit", 0.0)}
	for key in ["order", "specialty", "marketing", "maintenance", "extra"]:
		var limit := available
		var on_credit: bool = lines.get(key, 0.0) > 0
		if on_credit:
			limit = lines[key]
		if key == "extra":
			limit = minf(limit, bill.balance - bill.required)
		var step: float = steps.get(key, 1.0)
		# A decimal supplier price can leave an exact lot one float below an integer.
		var value := floori((clampf(requested.get(key, 0.0), 0, limit) + 0.000001) / step) * step
		plan[key] = value
		if not on_credit:
			available = maxf(0, available - value)
	plan.reserve = available if cash >= bill.required else maxf(0, cash - invoices)
	return plan


func update_week(cash: float, bill: Dictionary, requested: Dictionary, unit_cost: float,
		invoices := 0.0, credit := 0.0, expansion := {}) -> Dictionary:
	var plan := preview(cash, bill, requested, unit_cost, invoices, credit, expansion)
	reserve = plan.reserve
	return plan


func serialize() -> Dictionary:
	return {"reserve": reserve}


func deserialize(data: Dictionary) -> void:
	reserve = data.reserve
