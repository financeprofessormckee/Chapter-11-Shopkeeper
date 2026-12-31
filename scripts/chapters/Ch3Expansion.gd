extends RefCounted

const TITLE := "Expansion Under Constraint"
const NUMBER := 3
const NEXT := "ch4"
const DEADLINE := 12
const RETRY := true
const EXIT := false
const CREDIT := true
const EXPANSION := true
const CONFERENCES := true
const SUPPLIERS := ["castellan", "pennywhistle"]
const RULES := preload("res://scripts/chapters/Ch2Credibility.gd").RULES
const WINDOW := 8
const GOOD_WEEKS := 5
const COVERAGE := 1.2
const CASH := 1500.0
const REPUTATION := 70
const DURABILITY := 60
const COMMENDATIONS := 3
const OPENING := "ch3_opening"
const PRAISE := "ch3_praise"
const HEARINGS := {"Pass": "ch3_hearing_pass", "Pass with warning": "ch3_hearing_pass_with_warning",
	"Partial": "ch3_hearing_partial", "Fail": "ch3_hearing_fail",
	"Liquidation": "ch3_hearing_liquidation", "Insolvent": "ch3_insolvent"}
const BEATS := {2: "ch3_castellan", 5: "ch3_okafor", 7: "mayor_ch3", 10: "ch3_abernathy"}
const TOPICS := {"funds": 3, "coverage": 2, "surplus": 1, "upgrade": 0}

static func evaluate(history: Array, current: Dictionary) -> Dictionary:
	# A second review is shorter than the window, so it counts only its own weeks.
	var window := mini(WINDOW, current.get("review_weeks", DEADLINE))
	var good := 0
	var total := 0.0
	var billed := 0
	for week in history.slice(-WINDOW):
		good += int(week.operating_margin >= 0)
		# Weeks with nothing left to pay have no ratio.
		if week.dscr != null:
			total += week.dscr
			billed += 1
	var coverage := total / maxi(1, billed)
	var debt_free := billed == 0 and not history.is_empty()
	var equipped: bool = current.equipment_durability != null
	return {
		"primary": [
			{"label": "Upgrades completed   %d / 1   (bought before the final week's plan)" % current.capex_tier,
				"met": current.capex_tier >= 1},
			{"label": "Nonnegative margin   %d weeks   (need %d of the last %d)" % [good, GOOD_WEEKS, window],
				"met": good >= GOOD_WEEKS},
			{"label": "Debt coverage   %s   (operating income ÷ required payment, last %d weeks)" % [
				"no payments due" if debt_free else "%.2f / 1.20" % coverage, window],
				"met": debt_free or coverage >= COVERAGE},
			{"label": "Closing cash   $%.2f / $1,500" % current.cash, "met": current.cash >= CASH}],
		"commendations": [
			{"label": "Specialty line   %s" % ("on sale" if current.specialty_launched else "not launched"),
				"met": current.specialty_launched},
			{"label": "Reputation   %.1f / 70" % current.reputation, "met": current.reputation >= REPUTATION},
			{"label": "Equipment durability   %s" % ("%.1f / 60" % current.equipment_durability if equipped
				else "needs the Equipment upgrade"),
				"met": equipped and current.equipment_durability >= DURABILITY}]
	}
