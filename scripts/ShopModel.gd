class_name ShopModel
extends RefCounted

const BASE_UPKEEP := 780.0
const START_CONDITION := 55.0
# Bought in order. Each one raises weekly upkeep and decay for good.
const UPGRADES := [
	{"name": "Renovation", "cost": 2500.0, "upkeep": 250.0},
	{"name": "Equipment", "cost": 3500.0, "upkeep": 200.0},
	{"name": "Expansion", "cost": 6000.0, "upkeep": 400.0},
]
const DECAY_PER_TIER := 0.5
const RENOVATION_EFFICIENCY := 0.10
const RENOVATION_CONDITION := 15.0
const EQUIPMENT_SERVICE := 1.1
const EQUIPMENT_SHARE := 0.3 # Of maintenance, once there is equipment to maintain.
const K_EXPANSION_BONUS := 100.0

var condition := START_CONDITION
var capex_tier := 0
var durability := 0.0 # Meaningful from the Equipment tier on.


func next_upgrade() -> Dictionary:
	return UPGRADES[capex_tier] if capex_tier < UPGRADES.size() else {}


# The caller has already paid. The burden starts with the coming week.
func upgrade() -> void:
	if capex_tier >= UPGRADES.size():
		return
	capex_tier += 1
	if capex_tier == 1:
		condition = minf(100, condition + RENOVATION_CONDITION)
	elif capex_tier == 2:
		durability = 100.0


func update_week(prev_maintenance: float) -> Dictionary:
	var equipped := capex_tier >= 2
	var equipment_budget := prev_maintenance * EQUIPMENT_SHARE if equipped else 0.0
	condition = clampf(condition + _repair(prev_maintenance - equipment_budget)
		- 1.5 - DECAY_PER_TIER * capex_tier, 0, 100)
	if equipped:
		durability = clampf(durability + _repair(equipment_budget) - 1.0, 0, 100)
	var efficiency := 0.7 + 0.006 * condition
	if capex_tier >= 1:
		efficiency += RENOVATION_EFFICIENCY
	if equipped:
		efficiency *= EQUIPMENT_SERVICE
	var upkeep := BASE_UPKEEP
	for i in capex_tier:
		upkeep += UPGRADES[i].upkeep
	return {
		"condition": condition, "efficiency_mult": efficiency, "upkeep_cost": upkeep,
		"breakdown_risk": maxf(0, 40 - condition) * 0.004,
		"expansion_bonus": K_EXPANSION_BONUS if capex_tier >= 3 else 0.0,
	}


func _repair(budget: float) -> float:
	return minf(budget / 40.0, 4.0)


func serialize() -> Dictionary:
	return {"condition": condition, "capex_tier": capex_tier, "durability": durability}


func deserialize(data: Dictionary) -> void:
	condition = data.condition
	capex_tier = int(data.capex_tier)
	durability = data.durability
