# Fun score: paused, how to pick it up

Working notes on this branch only, not for main. Paused on 25 December 2026.

**There is no new score yet.** The last one is 76.9 / 100 for 1.12.11 (docs/FUN_SCORE.md). The robot runs on 1.12.19 (ca4f915) were stopped about halfway through, so they count for nothing.

What is left:

1. Robot half on 1.12.19 (ca4f915): `python3 tools/fun_score.py`, then again with `--seeds 4 5 6 7 8 9`. This is the midpoint, so round 10 is not credited with what 1.12.12 to 1.12.19 did.
2. The same two runs on `claude/r10-merged`, once it is pushed.
3. Pictures of that build (`tools/shots.sh`, phone 360 wide and desktop 1440), then six new Sonnet testers with the brief below. They must not see old scores.
4. Report the score, what moved, and three changes that add fun without making the game easier. Measure and propose only.

Compare with (1.12.11): seeds 1 to 3 gave 42.7 of 50, seeds 4 to 9 gave 44.2, the panel 34.2. A change under 1.5 points is noise.

## The six personas

- casual: 3 to 5 minutes on the bus, a few times a day, never reads help, dislikes clutter. Phone screens only.
- veteran: has finished many idle games; prestige loops, how runs differ, the tree as a real choice, the end. `SIM_FULL=1 SIM_REBIRTH=rate`, 60 days.
- strategy: here for Landfall; does the tycoon around it have decisions that matter?
- gambler: likes casino games (pretend money only); when it opens, how wins feel. `SIM_GAMBLE=1`.
- optimiser: works out paybacks, plays on a PC; are strategies close, are the numbers shown? Desktop screens, `SIM_PARTS=1`.
- bored: a friend getting bored on day 5; judge days 4 to 14 hardest. `SIM_FULL=1 SIM_REBIRTH=rate SIM_VIDEOS=1`, 16 days.

## The testers' brief

You are one play-tester of Sol, a small idle tycoon game (phone and PC; free, no ads, no shop). You judge how much fun it is, as your persona, honestly. Low scores are as welcome as high ones. Another panel used the same questions before; do not look for its results: don't open docs/FUN_SCORE.md, docs/PLAN_BETTER.md, CHANGELOG.md or release notes.

What you have (read only, change nothing outside your own run folder, no web, no git, no other agents):
- The game's code: <snapshot>/game (scripts/data.gd has the numbers, scripts/game_state.gd the rules). Search it, don't read whole files: they are huge.
- Every screen: <panel>/screens/phone/*.png (360 wide) and .../desktop/*.png. Look at 12 to 20 that matter to you.
- The real game, played by a robot: `<panel>/play.sh <your-name> <days> [ENV=VAL ...]` prints a log path; read the log with grep and head. Useful settings: SIM_SEED=1, SIM_VIDEOS=1, SIM_REBIRTH=rate (rebirths when the game says it is a good time; needs SIM_FULL=1), SIM_GAMBLE=1 (casino), SIM_SESS="hour:seconds,..." (your own visits), SIM_TAPS=n (taps a second), SIM_PARTS=1 (where income comes from). tests/pacing_sim.gd's comments list more. 20 days takes about half a minute; at most four runs, 60 days at most. The machine is shared: one run at a time.

Score 1 to 10 (5 = an average idle game on a phone store, 8 = you'd recommend it, 10 = the best you know), each with ONE line of evidence naming a screen, a number from your run, or a rule in the code:
1. Hook: the first 10 minutes make you want more
2. Clarity: you know what to do and why
3. Progress: it feels like getting somewhere
4. Choices: decisions that matter
5. Variety: different things to do
6. Juice: looks, feedback, polish
7. Long-term: reasons to play for weeks
8. Tomorrow: you'd open it again tomorrow

Then: the three weakest things for you, each with one concrete fix (prefer simplifying to adding), and any plain bug you saw (file:line or screen). Reply with only: the 8 scores and lines, the three weak things, bugs. Under 350 words.

## play.sh

```bash
#!/bin/bash
# play.sh <your-name> <days> [ENV=VAL ...] [-- extra robot args]: plays the real game headless in your own copy; prints the log path
S=<scratch folder>; n=$1; days=$2; shift 2; d=$S/<panel>/run_$n
[ -d $d/game ] || { mkdir -p $d; tar -C $S/<snapshot> -cf - game | tar -C $d -xf -; }
cd $d/game; log=$d/log_$(date +%s%N).txt
env XDG_DATA_HOME=$d/xdg "$@" nice -n 15 timeout 500 $HOME/.cache/sol-godot/Godot_v4.4.1-stable_linux.x86_64 --headless --path . -s res://tests/pacing_sim.gd -- $days > $log 2>&1
echo $log
```
