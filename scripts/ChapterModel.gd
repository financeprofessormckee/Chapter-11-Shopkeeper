class_name ChapterModel
extends RefCounted

const REGISTRY := {"ch1": preload("res://scripts/chapters/Ch1Stabilization.gd"),
	"ch2": preload("res://scripts/chapters/Ch2Credibility.gd"),
	"ch3": preload("res://scripts/chapters/Ch3Expansion.gd"),
	"ch4": preload("res://scripts/chapters/Ch4Exit.gd")}
const REVIEW_WEEKS := 6
const INSOLVENCY_WEEKS := 3
const RING_WEEKS := 12
const LENIENCY_CONFIDENCE_FLOOR := 65
const LENIENCY_COST := 10
const TELEMETRY_PATH := "user://chapter_telemetry.ndjson"
const DELTAS := {"Pass": 10, "Pass with warning": 4, "Partial": -5, "Fail": -15}

var telemetry_path := ""
var chapter_id := ""
var history := []
var event_counts := {}
var flags := {}
var elapsed := 0
var deadline := 0
var started := 0 # Weeks settled before this review period.
var insolvent_weeks := 0
var state := {}


func start_chapter(id: String, snapshot: Dictionary, carry_flags := {}) -> void:
	started = started + elapsed if chapter_id != id else 0
	chapter_id = id
	event_counts.clear()
	flags = {"probation": false, "punitive": false, "finale_pending": false}
	flags.merge(carry_flags, true)
	_open_period(rules().DEADLINE, snapshot)


func rules():
	return REGISTRY[chapter_id]


func _open_period(weeks: int, snapshot: Dictionary) -> void:
	history.clear()
	elapsed = 0
	deadline = weeks
	state = _score(snapshot)


# Called when the player leaves a hearing the shop survived.
func resume() -> void:
	var snapshot: Dictionary = history.back().duplicate(true)
	snapshot.confidence = state.outcome.confidence
	if state.status == "extended":
		started += elapsed
		_open_period(REVIEW_WEEKS, snapshot)
	elif state.status == "completed" and rules().NEXT:
		start_chapter(rules().NEXT, snapshot, flags)


func record_event(event_type: String, payload := {}) -> void:
	if state.get("status") == "active":
		event_counts[event_type] = event_counts.get(event_type, 0) + 1
		_append({"event": event_type, "payload": payload, "week": started + elapsed + 1})


func _score(snapshot: Dictionary) -> Dictionary:
	var evaluator = rules()
	var score: Dictionary = evaluator.evaluate(history, snapshot.merged({"review_weeks": deadline}))
	score.title = evaluator.TITLE
	score.remaining = deadline - elapsed
	score.deadline = deadline
	score.status = "active"
	score.hearing_due = score.remaining == 0
	score.outcome = {}
	score.warnings = []
	score.confidence = snapshot.confidence
	for item in score.primary:
		item.at_risk = not item.met and score.remaining <= 3
		if item.at_risk:
			score.warnings.append(item.label)
	return score


func on_week_end(snapshot: Dictionary) -> Dictionary:
	if state.get("status") != "active":
		return {}
	history.append(snapshot.duplicate(true))
	if history.size() > RING_WEEKS:
		history.pop_front()
	elapsed += 1
	state = _score(snapshot)
	# The first hearing already tests cash, so insolvency counts from Chapter 2.
	insolvent_weeks = insolvent_weeks + 1 if snapshot.cash < 0 and rules().RETRY else 0
	if insolvent_weeks >= INSOLVENCY_WEEKS:
		state.outcome = {"verdict": "Insolvent", "base": 0, "cost": 0, "bonus": 0, "confidence": snapshot.confidence}
		state.status = "liquidated"
	elif state.hearing_due:
		var misses := 0
		var praise := 0
		for item in state.primary:
			misses += int(not item.met)
		for item in state.commendations:
			praise += int(item.met)
		state.outcome = verdict(misses, snapshot.confidence, praise)
		var failed: bool = state.outcome.verdict == "Fail"
		# A punitive plan is still in force only if the last review failed too.
		var final: bool = failed and (flags.punitive or not rules().RETRY)
		var short: bool = failed or (rules().EXIT and state.outcome.verdict == "Partial")
		state.status = "liquidated" if final else ("extended" if short else "completed")
		flags.finale_pending = rules().EXIT and state.status == "completed"
		flags.probation = state.outcome.verdict == "Partial"
		flags.punitive = failed and not final
	_append({"week": started + elapsed, "snapshot": snapshot, "events": event_counts,
		"outcome": state.outcome, "flags": flags})
	return get_ui_state()


static func verdict(misses: int, confidence: float, praise: int) -> Dictionary:
	var lenient := confidence >= LENIENCY_CONFIDENCE_FLOOR and misses in [1, 2]
	var result := "Fail"
	if misses == 0:
		result = "Pass"
	elif misses == 1:
		result = "Pass with warning" if lenient else "Partial"
	elif misses == 2 and lenient:
		result = "Partial"
	var cost := LENIENCY_COST if lenient else 0
	var bonus := 2 * praise
	return {"verdict": result, "base": DELTAS[result], "cost": cost, "bonus": bonus,
		"confidence": clampf(confidence + DELTAS[result] - cost + bonus, 0, 100)}


func get_ui_state() -> Dictionary:
	return state.duplicate(true)


func _append(entry: Dictionary) -> void:
	if telemetry_path.is_empty():
		return
	entry.chapter = chapter_id
	var exists := FileAccess.file_exists(telemetry_path)
	var file := FileAccess.open(telemetry_path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if file == null:
		push_warning("Cannot write chapter telemetry")
		return
	file.seek_end()
	file.store_line(JSON.stringify(entry))
	file.close()


func serialize() -> Dictionary:
	return {"chapter_id": chapter_id, "history": history, "event_counts": event_counts,
		"flags": flags, "elapsed": elapsed, "state": state, "deadline": deadline,
		"started": started, "insolvent_weeks": insolvent_weeks}.duplicate(true)


func deserialize(data: Dictionary) -> void:
	chapter_id = data.chapter_id
	history = data.history.duplicate(true)
	event_counts = data.event_counts.duplicate(true)
	flags = data.flags.duplicate(true)
	elapsed = int(data.elapsed)
	deadline = int(data.deadline)
	started = int(data.started)
	insolvent_weeks = int(data.insolvent_weeks)
	state = data.state.duplicate(true)
	for event in event_counts:
		event_counts[event] = int(event_counts[event])
	for snapshot in history:
		for key in ["payment_streak", "supplier_reliability_best", "suppliers_on_credit", "capex_tier"]:
			if snapshot.has(key):
				snapshot[key] = int(snapshot[key])
	if state:
		state.remaining = int(state.remaining)
		state.deadline = int(state.deadline)
		if state.outcome:
			for key in ["base", "cost", "bonus"]:
				state.outcome[key] = int(state.outcome[key])
