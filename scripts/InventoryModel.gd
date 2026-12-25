class_name InventoryModel
extends RefCounted

const BASE_UNIT_COST := 5.0
const RUSH_CAP := 40
const RUSH_COST := 1.4 * BASE_UNIT_COST
const SPOILAGE := 0.02
const SPECIALTY_COST := 9.0
const SPECIALTY_PRICE := 18.0
const SPECIALTY_SPOILAGE := 0.08
const SPECIALTY_REPUTATION := 60 # Needed to start the line.

var stock := 0
var stock_value := 0.0
var specialty_stock := 0
var specialty_value := 0.0
var specialty_launched := false # From the first delivery on.
var deliveries: Array[Dictionary] = []
var price: float


func _init(initial_stock: int, initial_price: float) -> void:
	stock = initial_stock
	stock_value = stock * BASE_UNIT_COST
	price = initial_price


func place_order(budget: float, cost_mult := 1.0, delivery_ok := true, specialty := false) -> float:
	var unit_cost := snappedf((SPECIALTY_COST if specialty else BASE_UNIT_COST) * cost_mult, 0.01)
	var units := floori((maxf(budget, 0.0) + 0.000001) / unit_cost)
	var cost := units * unit_cost
	if units > 0:
		deliveries.append({"units": units, "cost": cost, "weeks": 1 if delivery_ok else 2,
			"specialty": specialty})
	return cost


# Called once on entry into the next week, before any morning top-up.
func receive_order(delay := false) -> void:
	# Delay the newest due lot. Older deferred stock can still arrive.
	if delay:
		for i in range(deliveries.size() - 1, -1, -1):
			if deliveries[i].weeks == 1:
				deliveries[i].weeks += 1
				break
	for i in range(deliveries.size() - 1, -1, -1):
		var lot := deliveries[i]
		lot.weeks -= 1
		if lot.weeks == 0:
			if lot.specialty:
				specialty_stock += lot.units
				specialty_value += lot.cost
				specialty_launched = true
			else:
				stock += lot.units
				stock_value += lot.cost
			deliveries.remove_at(i)


func rush_quote(cash: float, cost_mult := 1.0) -> Dictionary:
	var price_each := RUSH_COST * cost_mult
	# Apply the premium before rounding the lot total to payable cents.
	var units := RUSH_CAP
	while units > 0 and snappedf(units * price_each, 0.01) > cash + 0.000001:
		units -= 1
	return {"units": units, "cost": snappedf(units * price_each, 0.01), "each": price_each}


func buy_stock(cash: float, cost_mult := 1.0) -> float:
	var lot := rush_quote(cash, cost_mult)
	stock += lot.units
	stock_value += lot.cost
	return lot.cost


func update_week(demand_units: int, specialty_units := 0) -> Dictionary:
	return sell_week(demand_units, specialty_units)


# Money totals cover both lines. Units, stockouts and turnover describe staples only.
func sell_week(demand_units: int, specialty_units := 0) -> Dictionary:
	var start := stock
	var staple := _sell(stock, stock_value, demand_units, price, SPOILAGE)
	stock = staple.left
	stock_value = staple.value
	var special := _sell(specialty_stock, specialty_value, specialty_units, SPECIALTY_PRICE, SPECIALTY_SPOILAGE)
	specialty_stock = special.left
	specialty_value = special.value
	var average := (start + stock) * 0.5
	return {
		"units_sold": staple.sold, "revenue": staple.revenue + special.revenue, "cogs": staple.cogs + special.cogs,
		"stockouts": demand_units - staple.sold, "stockout_week": demand_units > start * 1.02,
		"carrying": staple.carrying + special.carrying, "spoiled": staple.spoiled, "waste": staple.waste + special.waste,
		"ending_stock": stock, "turnover": staple.sold / average if average else 0.0,
		"specialty_sold": special.sold, "specialty_spoiled": special.spoiled,
	}


static func _sell(start: int, value: float, wanted: int, each: float, spoilage: float) -> Dictionary:
	var unit_cost := value / start if start else 0.0
	var sold := mini(start, wanted)
	var left := start - sold
	var spoiled := floori(left * spoilage)
	return {"sold": sold, "revenue": sold * each, "cogs": sold * unit_cost, "carrying": left * 0.05,
		"spoiled": spoiled, "waste": spoiled * unit_cost, "left": left - spoiled, "value": unit_cost * (left - spoiled)}


func serialize() -> Dictionary:
	return {"stock": stock, "stock_value": stock_value, "price": price,
		"specialty_stock": specialty_stock, "specialty_value": specialty_value,
		"specialty_launched": specialty_launched, "deliveries": deliveries}.duplicate(true)


func deserialize(data: Dictionary) -> void:
	stock = int(data.stock)
	stock_value = data.stock_value
	price = data.price
	specialty_stock = int(data.specialty_stock)
	specialty_value = data.specialty_value
	specialty_launched = data.specialty_launched
	deliveries.assign(data.deliveries.duplicate(true))
	for lot in deliveries:
		lot.units = int(lot.units)
		lot.weeks = int(lot.weeks)
