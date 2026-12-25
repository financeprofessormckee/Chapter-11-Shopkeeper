#!/usr/bin/env bash
# Plays every archetype side by side, then judges the results. About 15 seconds.
#   bash tests/balance/run_balance.sh                  design gates and golden comparison
#   bash tests/balance/run_balance.sh Diligent 42      also shows that run week by week
#   bash tests/balance/run_balance.sh --write-golden   accept intended changes
# Full report: tests/results/balance.log. Exits 0 only if everything passes.
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT:-/c/Tools/Godot_v4.6.2-stable_win64.exe}"
mkdir -p tests/results
rm -f tests/results/balance_{Diligent,Extractive,Negligent,Borderline}.json
for name in Diligent Extractive Negligent Borderline; do
	timeout 110 "$GODOT" --headless --script res://tests/balance/play_part.gd -- "$name" >"tests/results/balance_$name.log" 2>&1 &
done
wait
grep -hE "SCRIPT ERROR|Parse Error|at: .*\.gd" tests/results/balance_*.log | head -20
timeout 60 "$GODOT" --headless --script res://tests/balance/run_balance.gd -- "$@" >tests/results/balance.log 2>&1
status=$?
sed -n '/, seed .* ===/,/^$/p; /=== Design gates/,$p' tests/results/balance.log
grep -E "SCRIPT ERROR|Parse Error" tests/results/balance.log && status=1
exit $status
