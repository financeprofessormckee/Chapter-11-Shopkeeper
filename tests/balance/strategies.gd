extends RefCounted

# Player archetypes for the balance harness (DESIGN.md §5). Each one plays the real
# game through its buttons and sliders. `act` runs once per action slot and says
# whether it used the slot. `plan` sets the Planning Desk before the week opens.
const NAMES := ["Diligent", "Extractive", "Negligent", "Borderline"]
const COMFORT := 1500.0 # Cash the careful player keeps after buying an upgrade.
const SPECIALTY_TARGET := 24
const SLACK := 25.0 # Borderline aims this far above the cash floor, or 5%.


func act(name: String, g) -> bool:
	match name:
		"Diligent": return _diligent_slot(g)
		"Extractive": return _extractive_slot(g)
		"Borderline": return _borderline_slot(g)
	return false


func plan(name: String, g) -> void:
	match name:
		"Diligent": _diligent_desk(g)
		"Extractive": _set_desk(g, _staples(g, 8.0, 1.0), 0, 0, 0)
		"Negligent": _set_desk(g, 0, 0, 0, 0)
		"Borderline": _borderline_desk(g)


func _press(button) -> bool:
	button.pressed.emit()
	return true


# Units needed to serve next week's expected demand with some cover.
func _staples(g, price: float, cover: float) -> int:
	return maxi(0, ceili(g.demand.customer_base * g.demand.units_each(price) * cover) - g.inventory.stock - _incoming(g))


func _incoming(g) -> int:
	var units := 0
	for lot in g.inventory.deliveries:
		if not lot.specialty:
			units += lot.units
	return units


func _set_desk(g, units: int, marketing: float, maintenance: float, extra: float) -> void:
	g.order.value = units * g.order.step
	g.marketing.value = marketing
	g.maintenance.value = maintenance
	g.extra.value = extra


func _diligent_slot(g) -> bool:
	match g.cycle.current_slot_type():
		"Morning":
			if not g.filed:
				return _press(g.paperwork)
			# A late delivery leaves the shelves thin. Rush stock still sells at a profit.
			if g.inventory.stock < g.demand.customer_base * 0.75 and not g.buy.disabled:
				return _press(g.buy)
			for i in g.suppliers.roster.size():
				if not g.suppliers.roster.values()[i].met:
					g._meet_supplier(i)
					return true
		"Afternoon":
			if g.chapter.rules().CREDIT:
				for i in g.suppliers.roster.size():
					if g.suppliers.eligible(g.suppliers.roster.keys()[i], g.court.confidence):
						g._negotiate(i)
						return true
			return _press(g.serve)
		"Evening":
			if not g.met_officer:
				g._meet_officer()
				return true
	return false


func _diligent_desk(g) -> void:
	# Once supplier credit eases the till, keep a deeper shelf and pay the loan down faster.
	var settled: bool = g.chapter.chapter_id != "ch1"
	_set_desk(g, _staples(g, 10.0, 1.3 if settled else 1.1), 120, 100, 125 if settled else 25)
	if g.chapter.rules().EXIT:
		g.extra.value = _exit_payment(g)
	if g.chapter.rules().EXPANSION:
		if g.premises.capex_tier == 0:
			g.upgrade.button_pressed = g._discretionary() > g.premises.next_upgrade().cost + COMFORT + g.order.value
		if g.specialty.editable:
			g.specialty.value = maxi(0, SPECIALTY_TARGET - g.inventory.specialty_stock) * g.specialty.step


# Spreads what the exit list asks for evenly over the weeks left, with a little to spare.
func _exit_payment(g) -> float:
	var bill: Dictionary = g.debt.quote(g.court.confidence)
	var weeks := maxi(1, g.chapter.state.remaining)
	var excess: float = g.debt.principal - g.chapter.rules().PRINCIPAL
	return maxf(125, ceilf(excess / weeks + bill.interest - bill.required + SLACK))


# Cut-price sales every week, rush stock when the shelves look thin, nothing put back.
func _extractive_slot(g) -> bool:
	match g.cycle.current_slot_type():
		"Morning":
			if g.inventory.stock < g.demand.customer_base * g.demand.units_each(g.inventory.price) and not g.buy.disabled:
				g.rush_vendor.select(1)
				return _press(g.buy)
		"Afternoon":
			if not g.discounted and g.cycle.current_week > 1:
				g._discount()
				return g.discounted
			return _press(g.serve)
	return false


# Files and trades normally, then spends down to just above the first cash floor.
func _borderline_slot(g) -> bool:
	return g.cycle.current_slot_type() == "Morning" and not g.filed and _press(g.paperwork)


func _borderline_desk(g) -> void:
	var units := _staples(g, 10.0, 1.05)
	_set_desk(g, units, 90, 60, 0)
	if g.chapter.chapter_id != "ch1" or g.chapter.elapsed != g.chapter.rules().DEADLINE - 2:
		return
	# The last desk before the first hearing. A quiet week 8 would close just over the floor.
	var bill: float = g.debt.quote(g.court.confidence).required
	var sales: float = minf(g.demand.customer_base, g.inventory.stock + _incoming(g) + units) * 10.0
	var close: float = g.ledger.cash - bill - g.order.value - 150 + sales - g.premises.BASE_UPKEEP - bill
	var spare: float = close - g.chapter.rules().CH1_LIQUIDITY_FLOOR - SLACK
	g.extra.value = maxf(0, spare)
