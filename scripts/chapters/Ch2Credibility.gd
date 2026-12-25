extends RefCounted

const TITLE := "Credibility"
const NUMBER := 2
const NEXT := "ch3"
const DEADLINE := 10
const RETRY := true
const EXIT := false
const CREDIT := true
const EXPANSION := false
const CONFERENCES := true
const SUPPLIERS := ["castellan", "pennywhistle"]
const RULES := "One miss means probation. Two or more raise payments by half and bring a second review in 6 weeks, where failing again means liquidation. So do 3 straight weeks of negative cash. At 65+ confidence, the court spends 10 points to forgive one of up to two misses."
const WINDOW := 6
const GOOD_WEEKS := 4
const MARGIN := 0.05
const TURNOVER := 0.5
const CONFIDENCE := 50
const CREDIT_ACCOUNTS := 2
const REPUTATION := 60
const RESERVE := 1000.0
const COMMENDATIONS := 3
const OPENING := "ch2_opening"
const PRAISE := "ch2_praise"
const HEARINGS := {"Pass": "ch2_hearing_pass", "Pass with warning": "ch2_hearing_pass_with_warning",
	"Partial": "ch2_hearing_partial", "Fail": "ch2_hearing_fail",
	"Liquidation": "ch2_hearing_liquidation", "Insolvent": "ch2_insolvent"}
# Scenes by weeks settled this chapter. Status conferences use every fourth week.
const BEATS := {1: "ch2_abernathy", 2: "ch2_sam", 5: "mayor_ch2", 6: "ch2_okafor"}
const TOPICS := {"streak": 1, "profit": 0, "confidence": 3, "turnover": 2}

static func evaluate(history: Array, current: Dictionary) -> Dictionary:
	var good := 0
	var missed := 0
	var turnover := 0.0
	var recent := history.slice(-WINDOW)
	for week in recent:
		good += int(week.operating_margin >= MARGIN)
		turnover += week.turnover
	turnover /= maxi(1, recent.size())
	# The whole review period counts, so the spine clears history at its start.
	for week in history:
		missed += int(week.missed_this_week)
	return {
		"primary": [
			{"label": "Margin of 5%% or more   %d weeks   (need %d of the last %d)" % [good, GOOD_WEEKS, WINDOW],
				"met": good >= GOOD_WEEKS},
			{"label": "Missed payments   %d / 0 allowed this review period" % missed, "met": missed == 0},
			{"label": "Average inventory turnover   %.2f / 0.50   (last %d weeks)" % [turnover, WINDOW],
				"met": turnover >= TURNOVER},
			{"label": "Court confidence   %.1f / 50" % current.confidence, "met": current.confidence >= CONFIDENCE}],
		"commendations": [
			{"label": "Suppliers on credit terms   %d / 2" % current.suppliers_on_credit,
				"met": current.suppliers_on_credit >= CREDIT_ACCOUNTS},
			{"label": "Reputation   %.1f / 60" % current.reputation, "met": current.reputation >= REPUTATION},
			{"label": "Cash reserve after the plan   $%.2f / $1,000" % current.reserve,
				"met": current.reserve >= RESERVE}]
	}
