class_name SupplierModel
extends RefCounted

const TERMS := ["COD", "net-15", "net-30"]
const DUE_WEEKS := [0, 3, 6]
const GATES := [[55, 50], [70, 65]] # Reliability and confidence for the next tier.
const CREDIT_LIMIT := 1500.0 # Largest order a supplier ships before payment.
const IMPORTER := "castellan" # The only source of specialty goods.

var roster := {}
var invoices: Array[Dictionary] = []
var deals := {} # Supplier id to a price multiplier, from an offer now in force.


func _init() -> void:
	for id in ["hartmann", "greenfield"]:
		unlock(id)


func unlock(id: String) -> void:
	if not roster.has(id):
		roster[id] = {"reliability": 50, "tier": 0, "met": false}


# A supplier waiting on a late invoice ships only against cash.
func overdue(id: String) -> bool:
	return invoices.any(func(invoice): return invoice.id == id and invoice.late)


func _terms(id: String) -> int:
	return 0 if overdue(id) else roster[id].tier


func quote(id: String) -> Dictionary:
	var supplier: Dictionary = roster[id]
	var score: int = supplier.reliability
	return {"reliability": score, "unit_cost_mult": (550 - score) / 500.0 * deals.get(id, 1.0),
		"credit_terms": TERMS[_terms(id)], "on_credit": _terms(id) > 0, "delivery_ok": score >= 30}


func _adjust(id: String, amount: int) -> void:
	roster[id].reliability = clampi(roster[id].reliability + amount, 0, 100)


func meet(id: String) -> bool:
	if not roster.has(id) or roster[id].met:
		return false
	roster[id].met = true
	_adjust(id, 2)
	return true


func rush(id: String) -> void:
	_adjust(id, -3)


func eligible(id: String, confidence: float) -> bool:
	var supplier: Dictionary = roster[id]
	if supplier.tier >= GATES.size():
		return false
	var gate: Array = GATES[supplier.tier]
	return supplier.reliability >= gate[0] and confidence >= gate[1]


func negotiate(id: String, confidence: float) -> bool:
	if not eligible(id, confidence):
		return false
	roster[id].tier += 1
	return true


# What update_week will draw for invoices, so the desk can set it aside.
func payable(week: int, available: float) -> Dictionary:
	var paid := 0.0
	var due := 0.0
	for invoice in invoices:
		if invoice.due <= week:
			due += invoice.amount
			if available - paid + 0.000001 >= invoice.amount:
				paid += invoice.amount
	return {"paid": paid, "due": due}


# Called once at rollover after reserving required debt service. The order
# is already priced. Existing invoices come due before the new purchase. A
# specialty order goes to the importer alongside it.
func update_week(week: int, id: String, amount: float, available: float, specialty := 0.0) -> Dictionary:
	var paid := 0.0
	var late := 0
	var unpaid := {}
	# Terms are as quoted at the desk, before invoices settle.
	var orders := [[id, amount, _terms(id)]]
	if specialty > 0:
		orders.append([IMPORTER, specialty, _terms(IMPORTER)])
	var remaining: Array[Dictionary] = []
	for invoice in invoices:
		if invoice.due <= week:
			if available - paid + 0.000001 >= invoice.amount:
				paid += invoice.amount
				continue
			_adjust(invoice.id, -2)
			late += 1
			unpaid[invoice.id] = true
			invoice.due = week + 1
			invoice.late = true
		remaining.append(invoice)
	invoices = remaining
	var upfront := 0.0
	var rewarded := {}
	for order in orders:
		if order[1] <= 0:
			continue
		var delay: int = DUE_WEEKS[order[2]]
		if delay == 0:
			upfront += order[1]
		else:
			invoices.append({"id": order[0], "amount": order[1], "due": week + delay, "late": false})
		if not unpaid.has(order[0]) and not rewarded.has(order[0]):
			_adjust(order[0], 1)
			rewarded[order[0]] = true
	for supplier in roster.values():
		supplier.met = false
	return {"upfront": upfront, "paid": paid, "confidence_delta": -late}


func serialize() -> Dictionary:
	return {"roster": roster, "invoices": invoices}.duplicate(true)


func deserialize(data: Dictionary) -> void:
	roster = data.roster.duplicate(true)
	invoices.assign(data.invoices.duplicate(true))
	for id in roster:
		roster[id].reliability = int(roster[id].reliability)
		roster[id].tier = int(roster[id].tier)
	for invoice in invoices:
		invoice.due = int(invoice.due)
