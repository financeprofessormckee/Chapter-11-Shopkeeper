class_name DemandModel
extends RefCounted

const START_CUSTOMERS := 240.0
const K_BASE := 240.0
const REFERENCE_PRICE := 10.0
# Units bought per customer fall by this much as the price ratio rises by 1. With goods
# near $5, the reference price earns about the most a week can.
const PRICE_SLOPE := 2.5
const SPECIALTY_SHARE := 0.10 # Customers who want a specialty item each week.

var customer_base := START_CUSTOMERS
var collapsed := false
var volatility := 0.0 # Neutral until events supply a deterministic traffic modifier.


static func units_each(price: float) -> float:
	return clampf(1.0 + PRICE_SLOPE * (1.0 - price / REFERENCE_PRICE), 0.1, 1.5)


func update_week(price: float, prev_marketing: float, condition := 55.0, reputation := 50.0,
		price_tolerance_mult := 1.0, service_units := 0, expansion_bonus := 0.0) -> Dictionary:
	var customers := customer_base
	var capacity := (K_BASE + expansion_bonus) * (0.7 + 0.003 * condition + 0.003 * reputation)
	var rate := minf(0.12, 0.05 + 0.00015 * prev_marketing)
	var growth := rate * customers * (1.0 - customers / capacity)
	var ratio := price / REFERENCE_PRICE
	var excess := maxf(0.0, absf(ratio - 1.0) - 0.15 * price_tolerance_mult)
	# This week's customers shop first. Growth and abuse change next week's base.
	var units := customers * units_each(price) * (1.0 + volatility)
	customer_base = maxf(0.0, customers + growth - customers * 0.04 * excess / 0.15)
	var was_collapsed := collapsed
	collapsed = customer_base < 0.25 * START_CUSTOMERS
	return {
		"customers": customers, "demand_units": maxi(0, roundi(units) + service_units),
		"specialty_units": roundi(customers * SPECIALTY_SHARE * (1.0 + volatility)),
		"growth": growth, "capacity": capacity, "collapsed": collapsed,
		"new_collapse": collapsed and not was_collapsed,
	}


func serialize() -> Dictionary:
	return {"customer_base": customer_base, "collapsed": collapsed, "volatility": volatility}


func deserialize(data: Dictionary) -> void:
	customer_base = data.customer_base
	collapsed = data.collapsed
	volatility = data.volatility
