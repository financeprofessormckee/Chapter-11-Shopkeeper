#!/usr/bin/env bash
# Plays the careful player through whole campaigns with different answers to the offers,
# then checks that no answer is always right. About 30 seconds.
#   bash tests/balance/run_offers.sh
# Exits 0 only if every gate passes.
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT:-/c/Tools/Godot_v4.6.2-stable_win64.exe}"
mkdir -p tests/results
rm -f tests/results/offers_*.json
for part in 0 1 2 3 4 5 6 7 8 9; do
	timeout 110 "$GODOT" --headless --script res://tests/balance/run_offers.gd -- play $part >"tests/results/offers_$part.log" 2>&1 &
done
wait
grep -hE "SCRIPT ERROR|Parse Error|at: .*\.gd" tests/results/offers_*.log | head -20
timeout 60 "$GODOT" --headless --script res://tests/balance/run_offers.gd -- judge | tail -n +3
exit "${PIPESTATUS[0]}"
