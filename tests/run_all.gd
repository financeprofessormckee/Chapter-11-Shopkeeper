extends SceneTree

const TestHelpersScript = preload("res://tests/lib/test_helpers.gd")
const SUITES: Array = [
	"res://tests/unit/smoke_suite.gd",
	"res://tests/unit/daycycle_suite.gd",
	"res://tests/unit/ledger_suite.gd",
	"res://tests/unit/demand_suite.gd",
	"res://tests/unit/inventory_suite.gd",
	"res://tests/unit/debt_suite.gd",
	"res://tests/unit/confidence_suite.gd",
	"res://tests/unit/shop_suite.gd",
	"res://tests/unit/brand_suite.gd",
	"res://tests/unit/supplier_suite.gd",
	"res://tests/unit/npc_suite.gd",
	"res://tests/unit/chapter_suite.gd",
	"res://tests/unit/saveload_suite.gd",
	"res://tests/unit/events_suite.gd",
	"res://tests/unit/dialogue_suite.gd",
	"res://tests/unit/finale_suite.gd",
	"res://tests/unit/offers_suite.gd",
	"res://tests/integration/week_loop_suite.gd",
	"res://tests/integration/dialogue_flow_suite.gd",
	"res://tests/integration/hearing_suite.gd",
	"res://tests/integration/chapter_two_suite.gd",
	"res://tests/integration/chapter_three_suite.gd",
	"res://tests/integration/chapter_four_suite.gd",
	"res://tests/integration/finale_flow_suite.gd",
	"res://tests/integration/relationships_suite.gd",
	"res://tests/integration/extraction_suite.gd",
	"res://tests/integration/week_suite.gd",
]
# Arguments after "--" keep only suites whose path contains one of them.
const JUNIT_PATH: String = "res://tests/results/junit%s.xml"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Chapter 11 Shopkeeper test runner ===")
	var results: Array = []
	var total_pass: int = 0
	var total_fail: int = 0
	var filters := OS.get_cmdline_user_args()
	var junit := JUNIT_PATH % ("_" + "_".join(filters).validate_filename() if filters else "")
	var chosen := SUITES.filter(func(path): return filters.is_empty() or Array(filters).any(func(part): return part in path))
	if chosen.is_empty():
		push_error("run_all: no suite matches " + str(filters))
		total_fail += 1
	for path in chosen:
		var script = load(path)
		if script == null:
			push_error("run_all: could not load " + path)
			total_fail += 1
			continue
		var suite = script.new()
		var helpers = TestHelpersScript.new()
		var r: Dictionary = suite.run(helpers)
		if not r.has("passed_count"):
			# A script error inside a suite returns nothing. Report it and move on.
			print("  FAIL  ", path, " stopped on a script error")
			total_fail += 1
			continue
		results.append(r)
		total_pass += int(r["passed_count"])
		total_fail += int(r["failed_count"])
		print("[%s] %d passed, %d failed" % [String(r["suite"]), int(r["passed_count"]), int(r["failed_count"])])
	TestHelpersScript.write_junit(results, junit)
	print("")
	print("=== TOTAL: %d passed, %d failed ===" % [total_pass, total_fail])
	print("JUnit XML: %s" % ProjectSettings.globalize_path(junit))
	quit(0 if total_fail == 0 else 1)
