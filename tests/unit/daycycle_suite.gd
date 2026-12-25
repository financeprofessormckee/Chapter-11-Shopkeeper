extends RefCounted


func run(h) -> Dictionary:
	h.begin("daycycle")
	var cycle := preload("res://scripts/DayCycleModel.gd").new()
	cycle.enter_planning()
	h.assert_true("no early planning", not cycle.in_planning)
	for day in range(1, 6):
		cycle.advance_day()
		h.assert_eq("day %d cannot skip" % day, day, cycle.current_day)
		for slot in ["Morning", "Afternoon", "Evening"]:
			h.assert_eq("day %d %s" % [day, slot], slot, cycle.current_slot_type())
			cycle.advance()
		cycle.advance()
		h.assert_true("day %d capped" % day, cycle.is_day_complete())
		h.assert_eq("week completion day %d" % day, day == 5, cycle.is_week_complete())
		cycle.advance_day()
	h.assert_eq("must close before rollover", 1, cycle.update_week().week)
	cycle.enter_planning()
	h.assert_true("planning", cycle.in_planning)
	var next := cycle.update_week()
	h.assert_eq("next week", 2, next.week)
	h.assert_eq("reset day", 1, next.day)
	h.assert_eq("reset slot", "Morning", next.slot)
	h.assert_true("planning ends", not cycle.in_planning)
	return h.end()
