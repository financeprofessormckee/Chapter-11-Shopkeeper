class_name LedgerModel
extends RefCounted

const RING_WEEKS := 12
var cash: float
var revenue_history: Array[float] = []
var margin_history: Array[float] = []
var cash_history: Array[float] = []
var _revenue := 0.0
var _cogs := 0.0
var _prepaid := 0.0


func _init(start_cash: float) -> void:
	cash = start_cash


func prepay(amount: float) -> void:
	cash -= amount
	_prepaid += amount


func record_sales(revenue: float, cogs: float) -> void:
	_revenue += revenue
	_cogs += cogs


func update_week(revenue: float, cogs: float, upkeep: float, other: float, debt_service: float,
		prepaid_expenses := 0.0) -> Dictionary:
	record_sales(revenue, cogs)
	return close_week(upkeep, other, debt_service, prepaid_expenses)


func close_week(upkeep: float, other: float, debt_service: float, prepaid_expenses := 0.0) -> Dictionary:
	var opening_cash := cash + _prepaid
	var opex := upkeep + other
	var net := _revenue - _cogs - opex
	var margin := net / _revenue if _revenue > 0.0 else 0.0
	# COGS and waste on purchased stock reduce profit but cash left at purchase.
	var adjustment := prepaid_expenses - _prepaid
	var change := net + adjustment - debt_service
	cash = opening_cash + change
	_prepaid = 0.0
	revenue_history.append(_revenue)
	margin_history.append(margin)
	cash_history.append(cash)
	if revenue_history.size() > RING_WEEKS:
		revenue_history.pop_front()
		margin_history.pop_front()
		cash_history.pop_front()
	var result := {
		"opening_cash": opening_cash, "revenue": _revenue, "cogs": _cogs,
		"upkeep": upkeep, "other": other, "opex": opex, "net": net,
		"operating_margin": margin, "debt_service": debt_service,
		"adjustment": adjustment, "cash_change": change, "cash": cash, "revenue_trend": revenue_trend(),
	}
	_revenue = 0.0
	_cogs = 0.0
	return result


# Compare equal halves in dollars, excluding the middle week of an odd window.
func revenue_trend() -> float:
	var count := revenue_history.size()
	var half := floori(count * 0.5)
	var delta := 0.0
	for i in range(half):
		delta += revenue_history[count - half + i] - revenue_history[i]
	return delta / half if half else 0.0


# Settle the current statement before prepaying next week's plan.
func settle_debt(report: Dictionary, payment: float) -> void:
	cash -= payment
	cash_history[-1] = cash
	report.debt_service = payment
	report.cash_change -= payment
	report.cash = cash


func serialize() -> Dictionary:
	return {"cash": cash, "revenue_history": revenue_history, "margin_history": margin_history,
		"cash_history": cash_history, "_revenue": _revenue, "_cogs": _cogs, "_prepaid": _prepaid}.duplicate(true)


func deserialize(data: Dictionary) -> void:
	cash = data.cash
	revenue_history.assign(data.revenue_history.duplicate(true))
	margin_history.assign(data.margin_history.duplicate(true))
	cash_history.assign(data.cash_history.duplicate(true))
	_revenue = data._revenue
	_cogs = data._cogs
	_prepaid = data._prepaid
