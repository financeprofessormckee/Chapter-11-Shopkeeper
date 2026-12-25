class_name DayCycleModel
extends RefCounted

const DAYS_PER_WEEK := 5
const SLOT_LABELS := ["Morning", "Afternoon", "Evening"]

var current_week := 1
var current_day := 1
var slots_used := 0
var in_planning := false


func current_slot_type() -> String:
	return "" if is_day_complete() else SLOT_LABELS[slots_used]


func is_day_complete() -> bool:
	return slots_used == SLOT_LABELS.size()


func is_week_complete() -> bool:
	return current_day == DAYS_PER_WEEK and is_day_complete()


func advance() -> void:
	if not is_day_complete():
		slots_used += 1


func advance_day() -> void:
	if is_day_complete() and not is_week_complete():
		current_day += 1
		slots_used = 0


func enter_planning() -> void:
	if is_week_complete():
		in_planning = true


func update_week() -> Dictionary:
	if in_planning:
		current_week += 1
		current_day = 1
		slots_used = 0
		in_planning = false
	return {"week": current_week, "day": current_day, "slot": current_slot_type()}
