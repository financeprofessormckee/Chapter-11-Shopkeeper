class_name ConfidenceModel
extends RefCounted

const START_CONFIDENCE := 40.0

var confidence := START_CONFIDENCE
var paperwork_streak := 0


func update_week(payment: Dictionary, filed: bool, margin: float, cash: float,
		event_delta := 0.0, meeting := false) -> Dictionary:
	paperwork_streak = paperwork_streak + 1 if filed else 0
	var extra_paid: bool = payment.required > 0 and payment.extra >= payment.required * 0.1
	var sources := {
		"payment": -6.0 if payment.missed else (1.5 if payment.required > 0 else 0.0),
		"extra": 0.5 if extra_paid else 0.0,
		"paperwork": 1.0 if filed else -2.0,
		"margin": 0.5 if margin >= 0 else -1.0,
		"cash": -3.0 if cash < 0 else 0.0,
		"events": event_delta,
		"meeting": 0.5 if meeting else 0.0,
	}
	var gains := 0.0
	var losses := 0.0
	for delta in sources.values():
		gains += maxf(delta, 0)
		losses += minf(delta, 0)
	var before := confidence
	confidence = clampf(before + minf(gains, 4) + losses, 0, 100)
	return {"confidence": confidence, "credit_multiplier": 0.5 + confidence / 200.0,
		"sources": sources, "delta": confidence - before, "paperwork_streak": paperwork_streak}


func serialize() -> Dictionary:
	return {"confidence": confidence, "paperwork_streak": paperwork_streak}


func deserialize(data: Dictionary) -> void:
	confidence = data.confidence
	paperwork_streak = int(data.paperwork_streak)
