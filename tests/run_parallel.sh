#!/usr/bin/env bash
# Runs every suite in run_all.gd, split into groups side by side. Prints failures
# and one total per group. Exits 0 only if every group passes.
# Each suite uses its own save slot, so groups cannot disturb each other.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/c/Tools/Godot_v4.6.2-stable_win64.exe}"
GROUPS_LIST=("unit/" "week_loop week_suite hearing" "dialogue_flow relationships extraction" "chapter_two" "chapter_three" "chapter_four" "finale_flow")
mkdir -p tests/results
pids=()
for i in "${!GROUPS_LIST[@]}"; do
	# shellcheck disable=SC2086
	timeout 110 "$GODOT" --headless --script res://tests/run_all.gd -- ${GROUPS_LIST[$i]} >"tests/results/part_$i.log" 2>&1 &
	pids+=($!)
done
status=0
for i in "${!pids[@]}"; do
	wait "${pids[$i]}" || status=1
	echo "== ${GROUPS_LIST[$i]}"
	grep -E "FAIL|SCRIPT ERROR|Parse Error|at: .*\.gd|run balance|TOTAL" "tests/results/part_$i.log" | head -30
	grep -q "=== TOTAL" "tests/results/part_$i.log" || { echo "no total: crashed or timed out"; status=1; }
done
total=$(grep -c "res://tests/.*_suite.gd" tests/run_all.gd)
ran=$(cat tests/results/part_*.log | grep -cE "^\[.*\] [0-9]+ passed")
echo "suites run: $ran of $total"
[ "$ran" -eq "$total" ] || status=1
exit $status
