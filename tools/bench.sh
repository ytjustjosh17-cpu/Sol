#!/usr/bin/env bash
# Speed bench (docs/PERFORMANCE.md): how fast each main part of Sol runs.
#   tools/bench.sh [--cold] [--quick] [--web]
# Prints one table in ms (medians, fixed seed): cold start, save and load,
# away catch-up, the game tick, every main page, scrolling, casino rounds,
# Landfall, the pacing robot's week and (with --web, after tools/build_web.sh)
# the web pack's size. --cold: no page warm-up (the "before" numbers).
# Run on a quiet machine; each part prints as it goes.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="${G:-}"
for c in "$G" "$HOME/.cache/sol-godot/Godot_v4.4.1-stable_linux.x86_64"; do
	[ -n "$c" ] && [ -x "$c" ] && G="$c" && break
done
[ -x "$G" ] || { echo "Run tools/check_all.sh once first (it fetches Godot)."; exit 2; }
ARGS=()
WEB=0
for a in "$@"; do
	case "$a" in
		--cold) ARGS+=(--cold) ;;
		--quick) ARGS+=(--quick) ;;
		--web) WEB=1 ;;
	esac
done
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$ROOT/game" && "$G" --headless --path . --import >/dev/null 2>&1

echo "== cold start (engine start to first frames, 5 runs)"
"$ROOT/tools/startup_time.sh" 5 | tail -1

echo "== pacing robot (the seeded week, check mode)"
t0=$(date +%s%N)
XDG_DATA_HOME="$TMP/pace" timeout 900 "$G" --headless --path . -s res://tests/pacing_sim.gd -- check > "$TMP/pace.log" 2>&1
echo "pacing week: $(( ($(date +%s%N) - t0) / 1000000 )) ms ($(grep -E '^Failures' "$TMP/pace.log" | tail -1))"

echo "== game bench (xvfb, phone size)"
XDG_DATA_HOME="$TMP/bench" timeout 900 xvfb-run -a "$G" --path . --resolution 390x844 -s res://tests/bench_test.gd -- "${ARGS[@]}" 2>&1 | grep -E '^(BENCH|NOTE)'

if [ "$WEB" = 1 ]; then
	echo "== web pack (game/build/web)"
	for f in index.wasm index.pck index.js; do
		p="$ROOT/game/build/web/$f"
		[ -f "$p" ] || { echo "$f missing: run tools/build_web.sh first"; continue; }
		printf '%-11s %6.1f MB, gzip %5.1f MB\n' "$f" "$(echo "$(stat -c %s "$p") / 1048576" | bc -l)" "$(echo "$(gzip -9c "$p" | wc -c) / 1048576" | bc -l)"
	done
fi
