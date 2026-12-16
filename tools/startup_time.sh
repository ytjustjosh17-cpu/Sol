#!/usr/bin/env bash
# Start-up time: engine start to the first frames drawn ("Ready in N ms" in
# the game log), on a fresh user folder each run, under a virtual display.
#   tools/startup_time.sh [runs] [--desktop]     (default 5 runs, phone)
# Prints each run and the median. Run on a quiet machine (nothing else busy).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
N="${1:-5}"
MODE=()
RES=390x844
if [ "${2:-}" = "--desktop" ]; then MODE=(-- --desktop); RES=1440x900; fi
G="${G:-}"
for c in "$G" "$HOME/.cache/sol-godot/Godot_v4.4.1-stable_linux.x86_64"; do
	[ -n "$c" ] && [ -x "$c" ] && G="$c" && break
done
[ -x "$G" ] || { echo "Run tools/check_all.sh once first (it fetches Godot)."; exit 2; }
cd "$ROOT/game" && "$G" --headless --path . --import >/dev/null 2>&1
TMP="$(mktemp -d)"
ALL=()
for i in $(seq 1 "$N"); do
	rm -rf "$TMP/data"
	XDG_DATA_HOME="$TMP/data" timeout 120 xvfb-run -a "$G" --path . --resolution "$RES" --quit-after 120 "${MODE[@]}" >/dev/null 2>&1
	ms="$(grep -ho 'Ready in [0-9]*' "$TMP"/data/godot/app_userdata/Sol/logs/game.log "$TMP"/data/Sol/logs/game.log 2>/dev/null | tail -1 | grep -o '[0-9]*$')"
	echo "run $i: ${ms:-?} ms"
	[ -n "$ms" ] && ALL+=("$ms")
done
rm -rf "$TMP"
printf '%s\n' "${ALL[@]}" | sort -n | awk '{a[NR]=$1} END {if (NR) print "median: " a[int((NR+1)/2)] " ms (" NR " runs)"}'
