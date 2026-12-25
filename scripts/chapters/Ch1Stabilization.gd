extends RefCounted

const TITLE := "Stabilization"
const NUMBER := 1
const NEXT := "ch2"
const DEADLINE := 8
const RETRY := false
const EXIT := false
const CREDIT := false
const EXPANSION := false
const CONFERENCES := false
const SUPPLIERS := []
const BEATS := {}
const RULES := "One miss means probation. Two or more mean liquidation. At 65+ confidence, the court spends 10 points to forgive one of up to two misses."
const WINDOW := 4
const GOOD_WEEKS := 3
const CH1_LIQUIDITY_FLOOR := 1500.0
const RELIABILITY := 40
const CUSTOMERS := 240
const CONDITION := 40
const COMMENDATIONS := 3
const OPENING := "ch1_opening"
const PRAISE := "ch1_praise"
const HEARINGS := {"Pass": "ch1_hearing_pass", "Pass with warning": "ch1_hearing_pass_with_warning",
	"Partial": "ch1_hearing_partial", "Fail": "ch1_hearing_fail"}
# Loan officer topics, most urgent first, with each one's position in the primary list.
const TOPICS := {"payments": 2, "cash": 1, "margin": 0, "supplier": 3}

static func evaluate(history: Array, current: Dictionary) -> Dictionary:
	var good := 0
	var missed := 0
	var trend := 0.0
	for week in history.slice(-WINDOW):
		good += int(week.operating_margin >= 0)
		missed += int(week.missed_this_week)
	var complete := history.size() >= DEADLINE
	if complete:
		for i in range(WINDOW):
			trend += (history[i + WINDOW].revenue - history[i].revenue) / WINDOW
	return {
		"primary": [
			{"label": "Nonnegative margin   %d weeks   (need %d of the last %d)" % [good, GOOD_WEEKS, WINDOW],
				"met": good >= GOOD_WEEKS},
			{"label": "Closing cash   $%.2f / $1,500" % current.cash,
				"met": current.cash >= CH1_LIQUIDITY_FLOOR},
			{"label": "Missed payments   %d / 0 allowed in the last 4 weeks" % missed,
				"met": missed == 0},
			{"label": "Best supplier reliability   %d / 40" % current.supplier_reliability_best,
				"met": current.supplier_reliability_best >= RELIABILITY}],
		"commendations": [
			{"label": "Average revenue growth   %s   (weeks 5–8 vs 1–4, above $0)" % (
				"$%.3f" % trend if complete else "pending"), "met": complete and trend > 0},
			{"label": "Customer base   %.2f / 240" % current.customer_base,
				"met": current.customer_base >= CUSTOMERS},
			{"label": "Shop condition   %.2f / 40" % current.condition,
				"met": current.condition >= CONDITION}]
	}
