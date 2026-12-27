#!/usr/bin/env bash
# One command for every check before a commit or release.
#   tools/check_all.sh          rules + all 58 test suites, 109 runs (5 lanes in parallel)
#   tools/check_all.sh --quick  rules + smoke + touch test (while iterating)
#   tools/check_all.sh --lane b one lane only (CI runs the five lanes at once)
#   tools/check_all.sh --lane b 1/2   every other suite of lane b (1/2 or 2/2): CI's ten jobs
#   SOL_NEW_COUNTS=1 tools/check_all.sh --lane b   the same for a check split over
#                               several machines, before new suites have a recorded
#                               count (docs/TESTING.md, "Split over machines")
# Prints one line per suite and the failing checks. Exit code 0 = all pass.
# Each lane runs in its own copy of the game with its own user folder, so
# suites never share a save file.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
command -v python3 >/dev/null || { echo "check_all.sh needs python3 (rules and check counts). Install it, then run again."; exit 2; }
QUICK=0
ONLY=""
[ "${1:-}" = "--quick" ] && QUICK=1
[ "${1:-}" = "--lane" ] && ONLY="${2:-}"
PART=""
[ -n "$ONLY" ] && PART="${3:-}"
case "$PART" in ""|1/2|2/2) ;; *) echo "A lane's part is 1/2 or 2/2, not '$PART'"; exit 2 ;; esac

# ---- Godot 4.4.1: $G, a cached copy, or download it once ----
# A copy found on disk or downloaded must be the official build: the zip's
# SHA-512 is godotengine/godot-builds' SHA512-SUMS.txt for 4.4.1-stable, and
# the program inside it has GODOT_SHA256. $G (set by CI or by hand) is
# trusted as given.
GODOT_ZIP_SHA512=ef4e76880a514257175544952c61191106fdef3095b909bafed9fcbeb230c3e5533920a0f3012882dd4bbde83028a67549825794e2d2c3cf76eba7918b71370e
GODOT_SHA256=54215149d52efb1d653a3dec39d0993587bdf5daa2c56e787b5ee88417fb1339
find_godot() {
	if [ -n "${G:-}" ] && [ -x "$G" ]; then echo "$G"; return; fi
	for c in "$HOME/.cache/sol-godot/Godot_v4.4.1-stable_linux.x86_64" /godot/Godot_v4.4.1-stable_linux.x86_64 \
		/tmp/claude-*/*/*/scratchpad/godot/Godot_v4.4.1-stable_linux.x86_64; do
		if [ -x "$c" ] && [ "$(sha256sum "$c" | cut -d' ' -f1)" = "$GODOT_SHA256" ]; then echo "$c"; return; fi
	done
	mkdir -p "$HOME/.cache/sol-godot"
	local z="$HOME/.cache/sol-godot/godot.zip" b="$HOME/.cache/sol-godot/Godot_v4.4.1-stable_linux.x86_64"
	curl -fsSL -o "$z" "https://github.com/godotengine/godot-builds/releases/download/4.4.1-stable/Godot_v4.4.1-stable_linux.x86_64.zip" || return
	[ "$(sha512sum "$z" | cut -d' ' -f1)" = "$GODOT_ZIP_SHA512" ] || { echo "The Godot download is not the official 4.4.1 zip" >&2; rm -f "$z"; return; }
	(cd "$HOME/.cache/sol-godot" && python3 -I -c "import zipfile,sys;zipfile.ZipFile(sys.argv[1]).extractall('.')" "$z") || return
	rm -f "$z"
	chmod +x "$b" && [ "$(sha256sum "$b" | cut -d' ' -f1)" = "$GODOT_SHA256" ] && echo "$b"
}
G="$(find_godot)"
[ -x "$G" ] || { echo "No Godot 4.4.1 found or downloaded"; exit 2; }

START=$(date +%s)
FAIL=0
echo "== rules"
if [ -n "$ONLY" ]; then
	echo "(rules run in their own CI job)"
else
	# Its own file: other runs at once (other helpers) used to overwrite a shared one.
	RULES_OUT="$(mktemp)"
	if ! python3 "$ROOT/tools/check_rules.py" >"$RULES_OUT" 2>&1; then cat "$RULES_OUT"; FAIL=1; else tail -1 "$RULES_OUT"; fi
	rm -f "$RULES_OUT"
	# The cloud save server (server/, 1.9): its own tests, with a pretend store.
	if command -v node >/dev/null 2>&1; then
		if ! node "$ROOT/server/test/run.mjs" >"$RULES_OUT" 2>&1; then cat "$RULES_OUT"; FAIL=1; else echo "Cloud server: $(tail -1 "$RULES_OUT")"; fi
		rm -f "$RULES_OUT"
	fi
fi

# Import once in the real project, then copy it per lane (fast: a few MB).
( cd "$ROOT/game" && "$G" --headless --path . --import >/dev/null 2>&1 )
# The exact files being tested, as a git tree id (committed or not), so a
# pass can be remembered for that content and nothing else.
tree_now() {
	local idx gd
	gd="$(git -C "$ROOT" rev-parse --git-dir 2>/dev/null)" || return 0
	case "$gd" in /*) ;; *) gd="$ROOT/$gd" ;; esac
	idx="$(mktemp)"
	cp "$gd/index" "$idx" 2>/dev/null
	GIT_INDEX_FILE="$idx" git -C "$ROOT" add -A >/dev/null 2>&1 && GIT_INDEX_FILE="$idx" git -C "$ROOT" write-tree 2>/dev/null
	rm -f "$idx"
}
TREE_START="$(tree_now)"
WORK="$(mktemp -d /tmp/sol-check.XXXX)"
# Every lane starts from an empty user folder, like CI (a kept save made
# local runs differ from CI and one stress check flaky). The folder name
# carries this run's id, so two runs at once never wipe each other's saves.
RUN_ID="$$"
rm -rf "$HOME/.local/share/sol-check-$RUN_ID-"* 2>/dev/null

# lane name | touch emulation (1/0) | suites (with optional args after ':', '+' between two args)
# The full lanes are balanced by measured time (each suite prints its seconds
# and each lane its total; about 8 to 10 min a lane with all five on 4 cores,
# 1.9). Touch suites stay in the touch lanes c and d. Re-balance when one drifts.
if [ $QUICK = 1 ]; then
	LANES=("a|0|smoke_test" "b|1|scroll_test")
else
	LANES=("a|0|devices_test fit_test:fresh smoke_test fastclick_test fit_test:land fastclick_test:--desktop landscape_test casino_leak_test market_test:20 reach_test:--only=phone-s,land+--text=1.3+--explore=none bot_test fit_test:cash=9.99e17+size=320x568 small_draw_test pc_test:--desktop casino12_test:--r8 doubletap_test:--desktop+--quick+--part=1of2 landfall_ai_test" \
		"b|0|screens_test:--desktop devices_test:--only=phone,fold+--text=1.3 casino_test screens_test stress_test fit_test:cash=7.36e11 winlimit_test saves_test forge_test saves_test:--desktop fit_test updater_test:--desktop pacing_sim:check casino_decor_test rebirth_test care_test casino_desk_test:--desktop pen_test:--screen updater_test landfall_test care_test:--desktop speed_same_test pen_test round15_test money_pc_test round13_test round14_test stake_test round12_test round16b_test doubletap_test:--desktop+--quick+--part=2of2 reach_test:--only=phone-360,phone-430+--explore=none bench_test:check round16_test round17_test round18c_test other_game_test round17b_test round18b_test" \
		"c|1|scroll_test leak_test pc_test tables_ui_test turn_test bank_ui_test forge_ui_test pc_videos_test landfall_ui_test pacing_sim:rebirths pacing_sim:sitter pacing_sim:sitter+200 pacing_sim:sitter+200+1 pacing_sim:sitter+200+2 pacing_sim:sitter+350 pacing_sim:sitter+all reach_test:--only=phone-s doubletap_test:--quick+--part=1of3" "d|1|turn_test:--small leak_test:--desktop landfall_ui_test:--desktop casino12_test minigames_test slots_ui_test soak_test:--desktop+--hours=2 reach_test:--only=land,phone-390,tablet+--explore=none doubletap_test:--quick+--part=2of3 doubletap_test:--quick+--part=3of3" \
		"e|0|fit_test:fresh+size=320x568+text=1.3 desktop_test:--desktop fit_test:size=320x568+text=1.3+mid fit_test:fresh+size=320x568 pc_videos_test:--desktop casino_leak_test:--desktop rakeback_test small_draw_test:--desktop play_test:--desktop play_test keys_test:--desktop money_pc_test:--desktop round13_test:--desktop round12_test:--desktop round16_test:--desktop round14_test:--desktop round17b_test:--desktop round15_test:--desktop reach_test:--desktop+--only=desk-1024,desk-1920 round16b_test:--desktop round18c_test:--desktop stake_test:--desktop other_game_test:--desktop round17_test:--desktop round18b_test:--desktop")
fi

if [ -n "$ONLY" ]; then
	keep=()
	for l in "${LANES[@]}"; do [ "${l%%|*}" = "$ONLY" ] && keep+=("$l"); done
	[ ${#keep[@]} -eq 1 ] || { echo "No lane '$ONLY'"; exit 2; }
	LANES=("${keep[@]}")
	if [ -n "$PART" ]; then
		# Every other suite of the lane: our CI stops a job at 40 minutes, so it
		# runs each lane as two halves (ten jobs at once).
		IFS='|' read -r n tch su <<<"${LANES[0]}"
		half=""; i=0
		for s in $su; do
			[ $(( i % 2 + 1 )) = "${PART%/*}" ] && half="$half $s"
			i=$(( i + 1 ))
		done
		LANES=("$n|$tch|${half# }")
		ONLY="$ONLY.$PART"   # its COUNTS line can't pass for the whole lane's
	fi
fi

run_lane() {
	local name="$1" touch="$2" suites="$3"
	local dir="$WORK/$name"
	# Copy the game, but not the Android build folder (up to 1 GB after an APK export).
	mkdir -p "$dir" && tar -C "$ROOT/game" --exclude=./android/build -cf - . | tar -C "$dir" -xf -
	{
		printf '[application]\n\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="sol-check-%s-%s"\n' "$RUN_ID" "$name"
		[ "$touch" = 1 ] && printf '\n[input_devices]\n\npointing/emulate_touch_from_mouse=true\n'
	} > "$dir/override.cfg"
	for s in $suites; do
		local t="${s%%:*}" a=""
		[ "$s" != "$t" ] && a="-- ${s#*:}" && a="${a//+/ }"   # '+' joins two args (no spaces in a lane)
		local key="${s//:/_}"
		key="${key//--/}"
		local log="$WORK/$key.log"
		# The robot starts from no save: one left by the run before changed its days (r7).
		[ "$t" = pacing_sim ] && rm -rf "${HOME:?}/.local/share/sol-check-$RUN_ID-$name"
		local t0=$(date +%s)
		# --screen: drawn for real on a pretend screen, as shots.sh does (pictures compared pixel by pixel).
		local run=("$G" --headless)
		[[ "$a" == *--screen* ]] && run=(xvfb-run -a "$G")
		( cd "$dir" && timeout 900 "${run[@]}" --path . -s "res://tests/$t.gd" $a >"$log" 2>&1 )
		echo $? > "$WORK/$key.code"
		echo $(( $(date +%s) - t0 )) > "$WORK/$key.time"
	done
}

for l in "${LANES[@]}"; do
	IFS='|' read -r n tch su <<<"$l"
	run_lane "$n" "$tch" "$su" &
done
wait

ENGINE_ERRORS="Invalid polygon data|Lambda capture at index|does not have any 'meta' values|\"!is_inside_tree\(\)\" is true|\"p_size <= 0\" is true|String formatting error"
for l in "${LANES[@]}"; do
	IFS='|' read -r n tch su <<<"$l"
	lane_s=0
	for s in $su; do
		t="${s//:/_}"
		t="${t//--/}"
		code=$(cat "$WORK/$t.code" 2>/dev/null || echo 1)
		secs=$(cat "$WORK/$t.time" 2>/dev/null || echo "?")
		res=$(grep -E "^Failures" "$WORK/$t.log" | tail -1)
		# A run-time script error stops that check part-way without counting a
		# failure (the casino celebrations check was silently skipped this way),
		# so it fails the suite. Compile errors while a -s test script loads
		# (autoloads such as Kit can't be named yet) are only noise.
		serr=$(grep -E "SCRIPT ERROR" "$WORK/$t.log" | grep -cv "Compile Error")
		[ "$serr" != 0 ] && res="$res, $serr script errors"
		# Engine errors a script can't see but a player's log fills with: a
		# lambda whose nodes were freed, get_meta with no default, a node
		# used outside the tree, a font size of 0. They fail the suite too.
		eerr=$(grep -cE "$ENGINE_ERRORS" "$WORK/$t.log")
		[ "$eerr" != 0 ] && res="$res, $eerr engine errors"
		# How many checks it made: a suite that quits early, or stops running
		# some, fails even when it says "Failures: 0" (tools/check_counts.py).
		cnt=$(python3 "$ROOT/tools/check_counts.py" judge "$t" "$WORK/$t.log")
		# No number means the judge itself failed (no python3 once made every count
		# silent on GitHub, 1.12.18): that fails the suite, never passes it quietly.
		[[ "${cnt%% *}" =~ ^[0-9]+$ ]] || cnt="0 no check count (tools/check_counts.py gave none: is python3 there?)"
		new=""
		if [ -n "$ONLY" ] && [ "${SOL_NEW_COUNTS:-}" = 1 ] && [[ "$cnt" == *" no recorded count"* ]]; then
			new=", NEW: not recorded yet"
			cnt="${cnt%% *}"
		fi
		[ "$cnt" != "${cnt%% *}" ] && res="$res, ${cnt#* }"
		echo "$t ${cnt%% *}" >> "$WORK/counts"
		if [ "$code" != 0 ] || [ -z "$res" ] || [ "$res" != "Failures: 0" ]; then
			FAIL=1
			echo "FAIL $t ($res, exit $code, ${secs} s)"
			# Each FAIL line with the detail lines printed just above it (indented), so a flake says why.
			grep -E -B6 "^FAIL|SCRIPT ERROR|$ENGINE_ERRORS" "$WORK/$t.log" | grep -E "^FAIL|SCRIPT ERROR|$ENGINE_ERRORS|^  " | grep -v -E "Compile Error|^ +at: " | head -16 | sed 's/^/    /'
		else
			echo "ok   $t (${cnt%% *} checks, ${secs} s$new)"
		fi
		[ "$secs" != "?" ] && lane_s=$(( lane_s + secs ))
	done
	echo "  lane $n: ${lane_s} s"
done
# A whole run's counts are kept for `tools/check_counts.py record`; SOL_KEEP_LOGS=dir keeps the logs.
[ $QUICK = 0 ] && [ -z "$ONLY" ] && cp "$WORK/counts" "$(git -C "$ROOT" rev-parse --absolute-git-dir)/sol-counts" 2>/dev/null
# One lane's counts, in one line to copy to whoever records them.
[ -n "$ONLY" ] && echo "COUNTS lane=$ONLY tree=$TREE_START result=$( [ $FAIL = 0 ] && echo pass || echo fail ) $(tr ' ' '=' < "$WORK/counts" | tr '\n' ' ')"
[ -n "${SOL_KEEP_LOGS:-}" ] && mkdir -p "$SOL_KEEP_LOGS" && cp "$WORK"/*.log "$SOL_KEEP_LOGS"/
rm -rf "$WORK" "$HOME/.local/share/sol-check-$RUN_ID-"* 2>/dev/null
echo "== $( [ $FAIL = 0 ] && echo ALL PASS || echo FAILED ) in $(( $(date +%s) - START )) s"
# Remember a full pass for exactly these files (their tree id), so
# tools/release.sh needn't repeat it once they are committed unchanged. Files
# that changed while the checks ran don't count.
if [ $FAIL = 0 ] && [ $QUICK = 0 ] && [ -z "$ONLY" ] && [ -n "$TREE_START" ] && [ "$(tree_now)" = "$TREE_START" ]; then
	echo "$TREE_START" > "$(git -C "$ROOT" rev-parse --absolute-git-dir)/sol-checked" 2>/dev/null
fi
exit $FAIL
