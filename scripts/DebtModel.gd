class_name DebtModel
extends RefCounted

const START_PRINCIPAL := 24000.0
const REQUIRED_WEEKLY_PAYMENT := 250.0

var principal := START_PRINCIPAL
var payment_streak := 0
var probation := false
var punitive := false
var weekly := REQUIRED_WEEKLY_PAYMENT # An offer can change it until a hearing.


func rate(confidence: float) -> float:
	return lerpf(0.009, 0.003, confidence / 100.0)


func quote(confidence: float) -> Dictionary:
	var interest := principal * rate(confidence)
	var balance := principal + interest
	var due := weekly * (1.5 if punitive else (1.25 if probation else 1.0))
	return {"interest": interest, "required": minf(balance, due), "balance": balance}


func update_week(cash: float, extra: float, confidence: float) -> Dictionary:
	var bill := quote(confidence)
	var payment := minf(bill.balance, bill.required + maxf(0, extra))
	var missed := payment > 0 and cash < payment
	if missed:
		payment = 0
		principal = bill.balance + bill.required * 1.1
		payment_streak = 0
	elif payment > 0:
		principal = maxf(0, bill.balance - payment)
		payment_streak += 1
	return {
		"payment_made": payment, "principal": principal, "interest": bill.interest,
		"required": bill.required, "extra": maxf(0, payment - bill.required),
		"streak": payment_streak, "missed": missed,
	}


func serialize() -> Dictionary:
	return {"principal": principal, "payment_streak": payment_streak, "probation": probation,
		"punitive": punitive}


func deserialize(data: Dictionary) -> void:
	principal = data.principal
	payment_streak = int(data.payment_streak)
	probation = data.probation
	punitive = data.punitive
