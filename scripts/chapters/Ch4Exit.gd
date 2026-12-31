extends RefCounted

const TITLE := "Exit"
const NUMBER := 4
const NEXT := "" # FinalePlayer takes over from here.
const DEADLINE := 12
const RETRY := true
const EXIT := true # Meeting the list ends the case, so anything short of that is reviewed again.
const CREDIT := true
const EXPANSION := true
const CONFERENCES := true
const SUPPLIERS := ["castellan", "pennywhistle"]
const RULES := "Meet the list and the case goes to its final session. One miss raises payments by a quarter. Two or more are a failure and raise them by half. Either brings another review in 6 weeks, and failing twice in a row means liquidation. So do 3 straight weeks of negative cash. At 65+ confidence, the court spends 10 points to forgive one of up to two misses."
const WINDOW := 8
const GOOD_WEEKS := 6
const PRINCIPAL := 12000.0 # Half of what the shop owed at the start.
const CONFIDENCE := 70
const RESERVE := 2500.0
const RELIABILITY := 60
const REPUTATION := 60
const CONDITION := 70
const COMMENDATIONS := 2
const OPENING := "ch4_opening"
const PRAISE := "ch4_praise"
const HEARINGS := {"Pass": "ch4_hearing_pass", "Pass with warning": "ch4_hearing_pass_with_warning",
	"Partial": "ch4_hearing_partial", "Fail": "ch4_hearing_fail",
	"Liquidation": "ch4_hearing_liquidation", "Insolvent": "ch4_insolvent"}
const BEATS := {2: "ch4_notice", 5: "ch4_sam", 7: "mayor_ch4", 10: "ch4_abernathy"}
const TOPICS := {"principal": 1, "savings": 3, "earnings": 0, "trust": 2, "neighbors": 4}

static func evaluate(history: Array, current: Dictionary) -> Dictionary:
	# A second review is shorter than the window, so it counts only its own weeks.
	var window := mini(WINDOW, current.get("review_weeks", DEADLINE))
	var good := 0
	var stockouts := 0
	var recent := history.slice(-WINDOW)
	for week in recent:
		good += int(week.operating_margin > 0)
		stockouts += int(week.stockout_week)
	return {
		"primary": [
			{"label": "Margin above zero   %d weeks   (need %d of the last %d)" % [good, GOOD_WEEKS, window],
				"met": good >= GOOD_WEEKS},
			{"label": "Principal still owed   $%.2f   (at most $12,000)" % current.principal,
				"met": current.principal <= PRINCIPAL},
			{"label": "Court confidence   %.1f / 70" % current.confidence, "met": current.confidence >= CONFIDENCE},
			{"label": "Cash reserve after the plan   $%.2f / $2,500" % current.reserve,
				"met": current.reserve >= RESERVE},
			{"label": "Average supplier reliability   %.1f / 60   and reputation   %.1f / 60" % [
				current.supplier_reliability_avg, current.reputation],
				"met": current.supplier_reliability_avg >= RELIABILITY and current.reputation >= REPUTATION}],
		"commendations": [
			{"label": "Weeks that ran out of stock   %d   (%s)" % [stockouts, "none in the last %d" % WINDOW if window == WINDOW
				else "needs %d weeks, so this review cannot earn it" % WINDOW],
				"met": recent.size() == WINDOW and stockouts == 0},
			{"label": "Shop condition   %.1f / 70" % current.condition, "met": current.condition >= CONDITION}]
	}
