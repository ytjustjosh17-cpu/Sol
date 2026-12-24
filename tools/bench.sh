#!/usr/bin/env bash
# Speed bench (docs/PERFORMANCE.md): how fast each main part of Sol runs.
#   tools/bench.sh [--cold] [--quick] [--web] [--release]
# Prints one table in ms (medians, fixed seed): cold start, save and load,
# away catch-up, the game tick, every main page, scrolling, casino rounds,
# Landfall, each screen's draw calls, items and nodes, the slowest frames (p99)
# as a page opens and scrolls, memory, and the pacing robot's week.
# --web (after tools/build_web.sh): the web pack's size and its time to the
# first frame. --release: the cold start of an exported game, which is what a
# player has (needs Godot's export templates). --cold: no page warm-up.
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
REL=0
for a in "$@"; do
	case "$a" in
		--cold) ARGS+=(--cold) ;;
		--quick) ARGS+=(--quick) ;;
		--web) WEB=1 ;;
		--release) REL=1 ;;
	esac
done
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$ROOT/game" && "$G" --headless --path . --import >/dev/null 2>&1

echo "== cold start (engine start to first frames, 5 runs)"
"$ROOT/tools/startup_time.sh" 5 | tail -1

if [ "$REL" = 1 ]; then
	echo "== cold start of a release build (5 runs)"
	TPL="$HOME/.local/share/godot/export_templates/4.4.1.stable/linux_release.x86_64"
	if [ -f "$TPL" ]; then
		mkdir -p "$TMP/rel"
		(cd "$ROOT/game" && "$G" --headless --path . --export-pack "Windows Desktop" "$TMP/rel/sol.pck") >/dev/null 2>&1
		cp "$TPL" "$TMP/rel/sol"
		for i in 1 2 3 4 5; do
			(cd "$TMP/rel" && XDG_DATA_HOME="$TMP/rel/d$i" timeout 60 xvfb-run -a ./sol --resolution 390x844 --quit-after 60) >/dev/null 2>&1
			grep -rho 'Ready in [0-9]*' "$TMP/rel/d$i" | tail -1 | grep -o '[0-9]*$'
		done | sort -n | awk '{a[NR]=$1} END {if (NR) print "median: " a[int((NR+1)/2)] " ms (" NR " runs)"; else print "no run finished"}'
	else
		echo "no export templates: skipped"
	fi
fi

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
	node "$ROOT/tools/web_start.js" "$ROOT/game/build/web" 3 10
fi
