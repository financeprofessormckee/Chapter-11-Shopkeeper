class_name RandomEventsModel
extends RefCounted

# Adapted from Galt Valley's weighted pool. Calm odds are independent of pool size.
const EVENTS := {
	"delay": ["Supplier delay", "One incoming lot arrives next week.", {"delay": true}],
	"festival": ["Festival", "Visitors lift demand by 20% this week.", {"traffic": 1.2}],
	"breakdown": ["Equipment breakdown", "Service efficiency falls by 0.10 until repaired.", {"damage": true}],
	"inspection": ["Health inspection", "Passed inspection. Reputation +2.", {"reputation": 2}],
	"review": ["Viral review", "A glowing review spreads. Reputation +4.", {"reputation": 4}],
	"sale": ["Competitor sale", "A nearby sale cuts demand by 15% this week.", {"traffic": 0.85}],
	"utility": ["Utility spike", "This week’s bill costs an extra $120.", {"expense": 120}],
	"mayor": ["Mayor’s committee walks the block", "“So much potential in this block — I’d hate to see it wasted.”", {}],
	"theft": ["Shoplifting", "Lost merchandise costs $60.", {"expense": 60}],
	"rain": ["Rainy week", "Rain cuts foot traffic by 10% this week.", {"traffic": 0.9}],
	"paper": ["Local-paper feature", "Ten new regulars join your customer base.", {"customers": 10}],
	"bulk": ["Bulk deal", "Save 25% on this week’s Planning Desk order. Rush stock excluded.", {"order": 0.75}],
}
const ADVERSE := {
	"inspection": ["Failed inspection. $150 fine and reputation −5.", {"expense": 150, "reputation": -5}],
	"review": ["A harsh review spreads. Reputation −4.", {"reputation": -4}],
	"theft": ["Poor shop condition doubles the loss to $120.", {"expense": 120}],
}
const WEIGHTS := {"delay": 1, "festival": 1, "inspection": 1, "review": 1, "sale": 1,
	"utility": 1, "theft": 1, "rain": 1, "paper": 1, "bulk": 1}
const REPAIR := 200
var rng := RandomNumberGenerator.new()
var history := [{"week": 1, "id": "calm", "adverse": false}]
var broken := false
var paid := false
var effects := neutral_effects()


func _init() -> void:
	rng.randomize()


static func neutral_effects() -> Dictionary:
	return {"traffic": 1.0, "expense": 0, "reputation": 0, "customers": 0,
		"order": 1.0, "delay": false, "damage": false}


static func describe(row: Dictionary) -> Array:
	if row.id == "calm":
		return ["Quiet week", "Business as usual.", {}]
	var entry: Array = EVENTS[row.id]
	if row.adverse:
		return [entry[0], ADVERSE[row.id][0], ADVERSE[row.id][1]]
	return entry


func eligible(id: String, context: Dictionary) -> bool:
	match id:
		"delay": return context.due
		"inspection": return context.chapter in ["ch3", "ch4"]
		"paper": return context.reputation >= 65
	return true


func _pick(c: Dictionary) -> String:
	# Conditional odds give each of weeks 3–5 an equal chance.
	if c.chapter == "ch1" and c.week >= 3 and c.week <= 5:
		if not history.any(func(row): return row.id == "mayor") and rng.randi_range(1, 6 - c.week) == 1:
			return "mayor"
	if not broken and c.risk > 0 and rng.randf() < c.risk:
		return "breakdown"
	if rng.randf() >= 0.5:
		return "calm"
	var total := 0
	for id in WEIGHTS:
		if eligible(id, c):
			total += WEIGHTS[id]
	var pick := rng.randi_range(1, total)
	for id in WEIGHTS:
		if eligible(id, c):
			pick -= WEIGHTS[id]
			if pick <= 0:
				return id
	return "calm"


func update_week(context: Dictionary) -> Dictionary:
	var id := _pick(context)
	var adverse: bool = (id == "inspection" and context.condition < 45) or (
		id == "theft" and context.condition < 40) or (id == "review" and rng.randf() < 0.5)
	history.append({"week": context.week, "id": id, "adverse": adverse})
	if history.size() > 7:
		history.pop_front()
	paid = false
	_restore_effects()
	broken = broken or effects.damage
	return effects


func _restore_effects() -> void:
	effects = neutral_effects()
	effects.merge(describe(history.back())[2], true)


func repair(cash: float) -> bool:
	if not broken or cash < REPAIR:
		return false
	broken = false
	paid = true
	return true


func serialize() -> Dictionary:
	return {"rng_state": str(rng.state), "history": history.duplicate(true), "broken": broken, "paid": paid}


func deserialize(data: Dictionary) -> void:
	rng.state = int(data.rng_state)
	history = data.history.duplicate(true)
	for row in history:
		row.week = int(row.week)
	broken = data.broken
	paid = data.paid
	_restore_effects()
