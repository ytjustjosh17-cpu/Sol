# Sol balance guide

The owner wants Sol to take weeks and never feel easy.
This page says how the economy works, what the pace targets are, and how to check a change.

All tuning numbers live in `game/scripts/data.gd`. The rules that use them live in `game/scripts/game_state.gd`.

## Pace targets

This is the one current table (1.5.x full review; targets and numbers from the 1.11.x faster start). Measured with the pacing robot (`game/tests/pacing_sim.gd`): 4 short sessions a day, about 15 minutes of play, tapping 3 times a second, buying sensibly, taking deals and hiring managers, using the bank, shares, property and crypto as a sensible player would (see "1.4 economy"). Seeds 1, 2 and 3, 40 days. Since the 1.6 baseline the robot also plays every daily habit (the thorough robot, see "1.6 baseline" below); the 1.5.x column is the robot before that (`SIM_PLAIN=1`, unchanged to the byte).

| Milestone | Target day (1.11.x faster start) | Before: 1.11.1 robot (seeds 1 / 2 / 3) | After: 1.11.x faster start |
|---|---|---|---|
| First company | under 0.5 | 0.3 | 0.3 |
| £10B net worth | 7.5 to 9 | 12.5 / 12.9 / 12.3 | 8.3 / 8.3 / 8.3 |
| 25% complete | 3 to 5.5 | 6.5 / 6.3 / 6.9 | 4.8 / 4.8 / 3.5 |
| 50% complete | 7 to 9 | 11.9 / 11.3 / 11.5 | 7.5 / 7.3 / 8.3 |
| 75% complete | 11 to 13.5 | 17.5 / 17.9 / 15.9 | 11.8 / 12.3 / 12.3 |
| 90% complete | 14 to 16 | 20.5 / 21.3 / 19.5 | 14.9 / 14.9 / 14.8 |
| All 6 mergers | 13 to 15 | 19.8 / 20.8 / 18.8 | 14.3 / 13.8 / 13.5 |
| All 17 companies | 12 to 14 | 18.3 / 19.3 / 17.3 | 12.9 / 12.9 / 12.9 |
| Whole rebirth tree (rate robot, `SIM_FULL=1`) | 45 to 50 (owner, 1.11.x) | 60.75 / 60.75 / 61.75 | 47.75 / 47.75 / 47.75 (1.11.x square root: 48.75 / 48.75 / 47.75) |
| First rebirth (rate robot) | 3 to 4 (owner, 1.11.x) | 9.34 / 9.34 / 9.75 | 3.75 / 3.53 / 3.75 |
| Second run's length in days (rate robot) | 5 to 6.5 (owner, 1.11.x) | 8.42 / 8.42 / 8.00 | 5.58 / 5.81 / 5.58 |
| Every run from the third (rate robot, 1.12) | at least 2.5 days (`pacing_sim -- rebirths`) | 2.0 from run 6 (1.11.x) | 4.8 or more (seeds 1 / 2, with depth prices) |
| Half the rebirth tree (rate robot, 1.12) | about 2 months (owner's call) | about day 30 | day 61.75 / 63.5 (whole tree: a long goal, 88% on day 160) |

1.11.x faster start (owner: "make the game a bit easier"): every target moved earlier on purpose; see "1.11.x: faster start" below for the change and the robots. The older columns (1.5.x robot, 1.6 baseline) and their targets are in that section's history and in git.

Targets before 1.11.x (1.5.x to 1.11.1): £10B 12 to 14, 25% 6.5 to 8.5, 50% 10.5 to 12, 75% 17 to 19.5, 90% 20.5 to 22.5, all mergers 19.5 to 21.5, all companies 18.5 to 20.5, whole tree 60 to 90, first rebirth 9 to 10, second run 7 to 9 days. They were set for the 1.5.x robot; the thorough robot (1.6) is a fairer player.

Why the 1.5.x numbers (owner, 1.5.x): taps now pay half as much, so every milestone moved about 2 to 3 days later; the targets are set to what the robot shows now, with about a day of room. The old table mixed three eras (targets from 1.2, a "proposed" column and 1.4 numbers), and mergers and companies were far ahead of their 35 to 50 day targets; those old targets are gone. The first rebirth day was given five different ways in this file; it is now only in "Whole game, 100%", for one robot (rate rule).

A change that moves any milestone outside its range needs a reason, written in the commit message. Earlier than the range is not allowed (the game must never get easier by accident; 1.11.x moved the ranges on the owner's call); later is fine with a reason.

History (older pace work, kept for its reasons): 1.2 batch 3 (season, upgrade paths, fixed terms, days played), measured on seeds 1234, 99, 7 and the greedy robot: 90% day 28.3, 27.3, 27.8, greedy 28.3, rate+gamble+loan 27.3 (before: 29.3, 29.3). Each feature was tuned down until no seed landed before day 27:
- Weekly season bar: daily goal +10 points, weekly +25, golden sun +2, the day's first tap +5. Milestones 30 (1 h of income), 70 (Rush), 120 (2 h), 180 (Frenzy), 250 (4 h). Cash is fixed when reached and waits in the claim list. At 2/4/8 h it cost about half a day.
- Company upgrade paths: five named steps per company, +6% of its income each, opening at stages 2/4/6/8/10. Price = the extra income x the slower of 90 h and 1.5 x a unit's payback at that stage, so a step never beats a unit. At +25% / 30 h the robot finished at day 24.3; at +10% / 60 h, 26.3 to 27.8 with the rest. The spend counts in `invested` (net worth and the sell price), like units.
- Fixed terms: 1 / 3 / 7 days at 20% / 66% / 170% (since raised to 30% / 95% / 240%, about a third of a day's income per day at a full 7-day lock; raised so locking beats dividends: the best share pays about 5% a day). You cannot open one while a loan runs, so borrowing to lock never pays. At most a day of base income locked (floor `TERM_CAP_MIN` £1K since 1.3.x; it was £10K, which early on let a 1-day chain pay about half a day of income a day), so a term adds at most about a fifth of a day's income per day. Robot with these rates (rate rebirths, 60 days): 90% day 28.8 and 29.5 (seeds 1234, 99), greedy 28.8 (was 29.3). Terms run on the wall clock: a clock set forward a week matures a 7-day term at once (up to 57.6 h of base income), but away pay then waits for real time to catch up (at most 7 days since 1.5.x, a1 M11); a clock set back never pays early, and no term starts while the clock is behind. Breaking early returns 95%, no interest. The robot locks 7 days when cash is four times the room left. Which term is best depends on the room: renewed for a week with all it paid back, a small lock earns 527% / 280% / 240% (1 / 3 / 7 days), a full one 210% / 190% / 240%, since nothing over the room can compound. The Bank shows that week (`BankPage.week_gain`), worked out from your own cash and room.
- Days played: milestones at 7/14/30/60/100/200 days pay about an hour of income (a streak gift's size). Never resets.

1.2 earnings boost (owner: "it seems slow to make money"): companies earn 6% more (`INCOME_SCALE` 0.85), and taps in a row pay up to x2 (`combo_mult`: from a 10 combo to x2 at 100, then flat; real taps only, never the auto clicker). The targets moved about a fifth earlier on purpose: 90% at about a month instead of five weeks. A flat x2.5 combo with a bigger tap share put 90% at day 19, far too quick.

Miner upgrades (1.2): Faster chips (+15% mining a level, 5 levels, priced from what mining makes) and Better cooling (+5 points on the mining cap a level, 3 levels, priced from company income). Kept in `miners`, so they reset on a rebirth. The greedy miner robot stays no faster than normal play (90% day 31.3).

Earlier: 1.2 balance pass (seeds 1234, 99, 7, the greedy miner robot, and the rate, gamble and loan robot). 25% on seed 7 lands at day 10.5, half a day late: accepted, later is the safe side.

## 1.12.x: Blueprints and run plans (robot before and after)

**Blueprints.** A rebirth keeps the best stage of each company (`rebirth["bp"]`). Units and stages up to it (at most `BLUEPRINT_MAX`, 6) cost x`BLUEPRINT_X` (0.35), and those stages build in x`BLUEPRINT_T` (0.5) of the time. All prices go through `Game.unit_cost_at()` and `expansion_cost()`. Why: run 2 took as long as run 1 to reach the same money.

Rate robot, seed 1, Calm every run (days a run took):

| | Run 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| Before | 3.9 | 6.4 | 18.4 | 9.0 | 8.0 | 7.0 |
| After | 3.9 | 4.8 | 15.0 | 6.8 | 6.2 | 5.0 |

With the best plan each time, seeds 1 and 2: every run from the third takes 6.0 days or more, and 349 of 669 nodes are owned on day 60.

**Run plans** (`Data.RUN_TWISTS` 4 to 8). Each changes a rule, for 5% to 20% more points, and `PLAN_FIRST_PTS` (10%) more the first time it is finished (`rebirth["plans"]`). Race gives 0.9 of your last run's days, never under 3 or over 10.

The sitter (tapping flat out from 90 nodes, every blueprint owned; measured with the soft robot, the true minutes are in "Round 7: the real sitter"), quickest run in minutes: Calm 202, Specialist 256, Open market 186, Builder 152, Race 202, Hands off 216. The committed check plays the worst case: Builder every run, with every blueprint. `SIM_TWIST=calm` or a plan's id plays another.

Farming: rebirthing the moment one opens (`SIM_REBIRTH=asap`, seed 1) gives runs of 3.8 to 5.6 days and 228 nodes on day 60, against 349 at the Good time. A plan is picked once, in the first hour, so it can't be switched for its best moments.

## 1.12.x: tried and dropped, the days after a rebirth (robot, 3 seeds, 60 days)

**Cheaper re-opening: no.** Opening a company you had before at x`BLUEPRINT_X`, like its units, moved Completion 90% from day 20.4 to 19.1 (the limit was 0.3 days) and run 2 only from 5.0 to 4.8 days. Opening a company keeps its full price.

**Run 3 is long (about 15.5 days), and that is right.** All points earned so far, with run 3 stopped on a set day and Good time followed after it. The run still open counts as its next points times the part of it done:

| By day | Day 6 | Day 9 | Day 12 | Good time |
|---|---|---|---|---|
| 38.7 | 8.4K | 8.7K | 11.4K | 10.5K |
| 45 | 12.6K | 12.8K | 16.1K | 15.1K |
| 53 | 19.7K | 19.9K | 24.1K | 22.9K |

Stopping at day 6 or 9 costs 13% or more. Good time is 5 to 8% behind day 12: too little on 3 seeds to change the advice.

## 1.12.x: runs that lasted 40 minutes (robot before and after)

Owner: "I'm on my third rebirth and I just rebirthed in 40 minutes." The rate robot said runs last 5 to 7 days, because it plays four short visits a day at 3 taps a second and only looks at a rebirth when a visit ends. New persona: the sitter (`SIM_SIT=1`), 4 hours a day in two sittings, 2 minutes at a time, a rebirth the moment one opens. `SIM_NODES=N` starts it on the fourth run with N nodes, tap nodes first. At `SIM_TAPS=7`, minutes of play a run:

| Start | Before | After |
|---|---|---|
| New game (first runs) | 56, 158, 90, 86, 82, then about 60 | 170 to 450 (measured before the last tap changes) |
| 90 nodes (the owner's case) | 26, 30, 38, 26, 30 | 386, 254, 293, 260, 169 |
| 200 nodes | not measured (250: about 15, with weaker taps only) | 246, 248, 136, 117, 108 |
| 350 / 500 nodes | not measured | 76 to 144 / 100 to 132 (before Blueprints; see "Mastery's own multiplier" for the whole tree now) |

Cause: 7 taps a second paid roughly 60 to 100 times what the companies did (worked out from the formula, not measured; `TAP_INCOME_SHARE`, the tree's tap nodes and the boosts multiplied), and every later run opened at £1B however strong the tree was.

- `TAP_INCOME_SHARE` 0.0006 to 0.0001; `tap_base` 2.5 x 1.9 a level to 4 x 1.7 (`TAP_GROW`).
- `tap_tree_x()`: the tree's tap bonus in full to +100%, then its square root.
- `INCOME_SCALE` 1.95 to 2.35, so the normal pace holds.
- `rebirth_min()`: £1B x (points earned in all / 100)^2.5, at most £10Qa (steeper since round 7). It opens before the rate robot chooses to rebirth in every run checked (runs 1 to 6, seed 1, 60 days), so slower players don't meet it.

Normal robot, seeds 1 / 2 / 3: first rebirth opens 3.75 / 3.53 / 3.94 before, 3.75 on all after; £10B 8.75 on all before, 9.34 / 8.94 / 9.34 after; 90% 14.9 / 14.8 / 14.9 before, 15.3 / 15.5 / 15.3 after. Rate robot: runs 3 and 4 took 18.0 and 8.0 days before, 18.2 and 9.2 after.

The "After" minutes came from a soft robot (it dropped its combo every 17 seconds and never used an x2): see "Round 7: the real sitter" for the true ones.

Check: `pacing_sim -- sitter` (check_all lane c), limits in "Round 7: the real sitter".

## 1.12.x: fixed prices (robot before and after)

Owner: "Too much stuff's price scales with the value of everything else. The PC apps to install should just be one set price." Every price tied to income or mining is now a fixed number in `data.gd`: the PC, every PC app, internet levels, the PC parts (processor, cooling, power supply, memory, storage, webcam; the graphics card was already by count), wallpapers, the Bot Trader's bots and its upgrades. Things with levels have a set price a level. The full list, the old formula and what each cost at £0, £1M, £1B, £1T and £1Qa, and the new price: docs/PRICES.md. Kept on purpose (also in PRICES.md): promotions (half what the views bought are worth), service and restock (that company's own income), editor wages (a cut of income, like a manager's), casino bet sizes, rewards and limits.

How the numbers were picked: the instrumented robot's day of first buy and the price it paid (normal, keen creator, greedy miner, seed 1). Early buys keep about what the robot paid (mostly the old floor). Late levels that used to run away with income (processor 4 and 5, cooling, webcam 4 and 5, storage 5, better bots) got a few round tiers spread across the game, so there is always a next one to aim for.

No saved field changes (prices were never saved), so no save version.

Completion 90% day, 40 days, seeds 1 to 6, on top of "side systems that matter" (the robot is not repeatable to a visit; the same code gave seed 1 normal 14.5 and 14.8 on two runs), before / after:

| Robot | Before | After | Mean |
|---|---|---|---|
| Normal | 15.5 15.3 14.8 15.3 15.3 14.5 | 15.3 15.5 15.3 14.9 15.3 15.3 | 15.12 / 15.27 |
| Keen creator (`SIM_VIDEOS=1`) | 14.5 14.9 14.8 15.3 14.3 14.5 | 14.5 14.5 14.5 15.3 14.9 14.9 | 14.72 / 14.77 |
| Greedy miner (`SIM_GREEDY=1`) | 15.3 15.8 15.3 15.8 15.8 15.8 | 15.5 15.3 15.8 15.8 14.9 15.3 | 15.63 / 15.43 |

(Measured first on the code before the side systems: normal 14.83 / 14.75, keen 14.48 / 14.67, greedy 15.13 / 15.03.)

Every mean moves 0.2 days or less, and the greedy miner stays later than normal play.

Rebirths (same base). Rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 80 days), seeds 1 / 2: tree nodes 405 / 403 before, 406 / 396 after; 13 / 13 rebirths before, 13 / 12 after; runs 3.8, 5.8, 15.2, 8.0 ... 4.0 before and 3.5, 6.0, 16.0, 8.2 ... 4.0 after (every run from the third at least 4 days). `SIM_REBIRTH=rate` 35 days, seeds 1 to 3: run 3 reaches 90% on day 21.9 / 22.3 / 22.5 before, 22.3 / 21.8 / 21.9 after; tree 174 / 172 / 125 nodes before, 180 / 176 / 170 after. Rebirth at every opening (`asap`, seed 1, 80 days): 69 nodes before, 71 after, far behind the rate robot.

Exploits: nothing bought here can be sold back or counts in net worth (the bot's balance counts, its price never did), so a cheap late price can't loop. After a rebirth with a big head start the PC kit is cheap again, a one-off spend each run. The bot's size limit still follows base income, so a cheap Elite can't manage more than before.

## 1.12.x: week one, days 5 to 7 (robot before and after)

Fun score gap 3: days 5 to 8 repeated the same buys, with only Property and the Bank new in days 4 to 8. Now the 5th, 6th and 7th days played each bring a one-day event on Goals (`Data.WEEK_ONE`): three goals from the city events' metrics, and `WEEK_ONE_REWARD_H` (2) hours of reward income for all three. The goals are ones a normal visit meets (expansions, a deal, boosts, a rival, a goal, a property, taps); the robot wins two or three of the three days (seed 1: Trade fair and Rivals' race; seed 2: Rivals' race). At most 6 hours of income in all, once ever.

Robot, 40 days, Completion 90% day, seeds 1 to 6 (after part 2 / after this): normal 14.9 / 15.0, keen 14.6 / 14.5, greedy 15.7 / 15.6 (this: 15.3 14.8 14.8 15.3 14.9 14.8; 14.5 14.5 14.5 14.5 14.3 14.5; 15.3 15.9 15.5 15.9 15.5 15.5). Fun score, measured half: 38.6 (the probe's beats count goals, but its "first-ever things" don't include events; the rebirth curve's noise is larger than this change).

## Round 7: the real sitter, and rent perks (robot before and after)

The sitter robot was soft: it dropped its combo every 17 seconds and never used an x2, Landfall or a Frenzy as a player would. The real one (`SIM_SIT=1`) holds the combo through each 2-minute stretch, uses its x2 and plays Landfall once they pay, and taps at 7 a second. Quickest run in minutes, seed 1:

| Start | Before | After |
|---|---|---|
| 90 nodes: Builder / any other plan | 58 / not measured | 92 / 118 |
| 200 nodes: Builder / Calm / Landlord | 50 / 52 / 50 | 85 / 88 / 90 |
| 350 nodes: Builder / Calm / Landlord | 46 / 46 / 46 | 127 / 194 / 200 |
| Whole tree and 60 ranks: Builder / any other plan | 52 / not measured | 86 / 134 |

"Before" is one or two days of play, "after" four: the quickest runs come mid-tree, on days 2 to 4, so a two-day robot misses them. The rest at 200 nodes: Open market 92, Race 100, Hands off 118, Crypto boom 121, Specialist 126.

- `REBIRTH_MIN_POW` 2.5 to 3.2 and `REBIRTH_MIN_TOP` 1.0e17 to 5.0e17. Tried and dropped: powers of 3.0 (72 minutes) and 3.1 (70 minutes on day 3), 3.3 (not needed), tops of 1.0e18 (slow players waited to the end of 10 of 25 late runs, 4% longer on average) and 3.0e17 (76 minutes with 60 ranks).
- **The target never moves during a run.** `do_rebirth()` keeps it in `counters.reb_min`; a run begun before the change has none, and ends on the old rule (`REBIRTH_MIN_POW_V57`, `REBIRTH_MIN_TOP_V57`).

Normal play (rate robot) rebirths on the same days, or within a visit:

| Player | Mean run from the 4th, before | After |
|---|---|---|
| Seed 1, 180 days | 6.1 days | 6.1 days |
| Two visits of 15 minutes a day, 250 days | 8.3 days | 8.2 days |
| Once a day, 100 days | same day for all 6 rebirths | same |

**Rent perks.** "Rent +12%" (a megaproject) and Mastery's Rent ranks (+3%) paid 0.0% to 0.3%, as the leases are 98% or more of rent. `prop_lease()` now takes both. 90% completion: 15.5 / 15.5 / 15.3 days before and after (seeds 1 / 2 / 3), and 70 days with Rent picked every time rebirth on the same days.

Check: `pacing_sim -- sitter` (90 nodes, `SIT_MIN_MINUTES` 90), `sitter 200`, `sitter 350` and `sitter all` (`SIT_MIN_LATE` 80), all in check_all lane c.

## Round 8: the rebirth target, 3.2 to 3.25 (robot before and after)

With round 8's other changes in, one flat-out run fell to 79 minutes: 200 nodes, on a seed the check didn't play. `REBIRTH_MIN_POW` went from 3.2 to 3.25; the top stays at 5.0e17, and a run under way keeps its target. Quickest run in minutes, Builder, seeds 1 / 2 / 3 / 1234:

| Start | 3.2 | 3.25 |
|---|---|---|
| 90 nodes | 92 / 146 / 132 / 148 | 126 / 138 / 134 / 142 |
| 200 nodes | 81 / 79 / 85 / 96 | 93 / 99 / 92 / 96 |
| 350 nodes | 138 / 136 / 138 / 136 | 154 / 152 / 152 / 152 |
| Whole tree and 60 ranks | 96 / 100 / 101 / 116 | 96 / 100 / 101 / 116 |

3.3 gave 108 to 114 at 200 nodes: more than needed.

Two visits of 15 minutes a day, 8 seeds, 130 days, mean run in days:

| Runs | 3.2 | 3.25 |
|---|---|---|
| 1 to 8 | 9.79 | 9.79 |
| 9 to 16 | 8.05 | 8.08 |

The normal and once-a-day robots never rebirth, so the target can't move them. `sitter 200` runs on seeds 1 and 2 as well as its usual one (`sitter 200 2`); seed 2 was the 79 minutes.

## Round 8: the head start fades while you are away (robot before and after)

Time away paid the rate you left at for every hour, so early in a run one long absence paid more than the same night watched. `Game._away_pay()` now works in steps: a new rate each time the run has earned 15% more (`Data.AWAY_FADE`). Past £300M earned in a run nothing changes.

90% day, mean of 48 seeds (single seeds wobble by half a day or more), with the change below added in the last column:

| Player | Before | Head start fades | And the x2 never lifts the caps |
|---|---|---|---|
| Normal | 15.30 | 15.42 | 15.41 |
| Once a day (`SIM_SCHED=once`) | 31.11 | 31.24 | 31.26 |

The real sitter's runs are the same to the minute with the fade alone (90, 200, 350 and 669 nodes).

**Tried and dropped: an expansion that finishes away pays its new stage from that moment** (it pays from when you are back). 48 seeds, on top of both round 8 changes: normal 0.13 days sooner, once a day 0.71 sooner. The limit was 0.3.

**Round 9: a manager's build counts the paid time only.** Measured on the 1.12.19 code with two other fair rules: prices that ignore short boosts, and the dropped change above. Change in the day of 90%, minus is sooner, 95% ranges in brackets. The aim was within 0.3 days for all three players, with `INCOME_SCALE` (2.35) no lower than 2.30, so a saved game never loses more than about 2% of its company income.

| Rules, `INCOME_SCALE` | Seeds | Normal (15.71) | Once a day (31.93) | Every second day (63.05) |
|---|---|---|---|---|
| **Managers, 2.35 (kept)** | 24 / 24 / 48 | 0.00 (0.00) | +0.04 (0.22) | -0.21 (0.39) |
| Managers and paid while away, 2.30 | 24 / 24 / 48 | -0.03 (0.19) | -0.04 (0.46) | -0.92 (0.70) |
| Managers and prices, 2.30 | 24 | -0.01 (0.18) | -0.50 (0.44) | -1.17 (1.03) |
| All three, 2.30 | 12 | -0.33 (0.40) | -1.42 (0.78) | -2.17 (1.48) |
| Prices alone, 2.35 | 12 | -0.39 (0.23) | -1.25 (0.64) | -2.00 (1.74) |
| Paid while away alone, 2.35 | 12 | -0.52 (0.41) | -0.67 (0.61) | -1.83 (1.56) |

So only the managers' rule is in. The other two help most the players who visit least, and one income number can't pay all three players back. The every-second-day robot swings a lot from seed to seed: its average is inside 0.3, its range is not (34 of 48 seeds didn't change at all). It was a small local change to `pacing_sim.gd`, not kept.

Two visits of 15 minutes a day, 8 seeds, mean run: 9.76 days against 9.79 (runs 1 to 8), 8.14 against 8.08 (9 to 16). The flat-out sitter's quickest runs are the same to the minute at all four starts on 4 seeds (92 minutes at the lowest).

## Round 8: the x2 never lifts the dividend and mining limits (robot before and after)

Dividends pay at most what your companies make, and mining a share of it. Both limits read company income with the business x2 on, so capped dividends paid double for its 4 hours (£3.89M an hour became £7.78M in a test game). They now read `Game.cap_biz_h()`: company income without the x2. Companies still pay double.

Pace: the table above (0.01 to 0.02 days). The real sitter, who always has the x2 on, quickest run in minutes with both round 8 changes, before / after: 90 nodes 148 / 146, 200 nodes 88 / 96, 350 nodes 134 / 138, the whole tree 84 / 104.

## 1.12.13: Landlord's rent counts the leases (robot before and after)

`prop_lease()` sat outside the plan's ×2 and fell with its -15% on companies. Four cheap homes and 8 companies earned ×0.87 of the usual rent; every home, ×1.78. The lease now takes the plan's rent multiplier and none of its cut to companies, so "Rent ×2" is all of the rent. A test compares the quote with the plan's own number.

The plan on every run, 60 days, three seeds, points earned:

| Plan | Before | After |
|---|---|---|
| Landlord | 23.0K | 25.7K |
| Builder (the quickest) | 27.6K | 27.6K |

Calm play is unchanged. Crypto boom's and Hands off's leases no longer lose 15% and 10%.

`Game.rb_real()` counts the leases too (the tree lifts the rent, never the lease), and marks dividends and mining at their limit.

## 1.12.13: finishing megaprojects, and event days (robot before and after)

**Good time waits for a last stage.** The Space Port takes 84 hours of building, about as long as a whole late run after every company is owned again, so Good time kept coming while its last stage (30 h) was building, and the rebirth wiped it. Now `rebirth_good_time()` is false while `mega_finishing()`. A rebirth itself is never blocked. Nine seeds, 60 days (`tools/fun_score.py`):

| | Before | After |
|---|---|---|
| Port's last stage started | 56 | 49 |
| Reached the second project | 11 | 49 |
| Points earned by day 60 (mean) | 29.5K | 28.3K |
| Rebirths by day 60 | 8 or 9 | 8 |

**Event days** (`Data.EVENT_DAYS`): the 3rd, 5th and 7th day of every seven played from day 8, `EVENT_DAY_REWARD_H` (1) hour of reward income each, so at most 3 hours a week. The robot wins about 10 events in 40 days (week one's included). Completion 90%, first time, same nine seeds: day 19.8 before, 19.8 after (18.9 to 20.3 before, 19.3 to 20.3 after).

## Round 17: event days count what finished while Sol was shut (robot before and after)

An expansion that finished on an event day with Sol shut now counts for that day (its reward is paid once, at the next open), and ones done since midnight count for today's event. No price or reward changed. Thorough robot with rebirths and videos (`SIM_REBIRTH=rate SIM_VIDEOS=1`), 48 days, seeds 1 to 48, mean day (the change's standard error in brackets):

| | Before | After | Change |
|---|---|---|---|
| Completion 50% | 14.35 | 14.40 | +0.04 (0.04) |
| Completion 90% | 20.12 | 20.27 | +0.15 (0.14) |
| Fourth run starts | 23.75 | 23.52 | -0.23 (0.12) |
| Sixth run starts | 38.07 | 37.83 | -0.24 (0.16) |

All within two standard errors, and Completion 90% within the 0.3 days allowed. (24 seeds over 40 days first gave -0.03 and, for the sixth run, -0.35 with 0.21, so it was run again for longer.)

Round 18: a one-day or city event that was already over when Sol was last open (`_seen_was`) can't be won by setting the clock back for one more build. Undoing a rebirth no longer opens goals again that were paid before the copy was made (`_keep_live`): it paid today's and this week's a second time.

## R2: loans cost more the more you borrow; Better managers pay (robot before and after)

Review finding: taking the biggest loan every day was the best move all game (up to 12 h of base income at 10% for a day, against company buys that pay back in 1.4 h on day 1 and 6 to 10 h on days 3 to 5), and Better managers (£2T, taking the cut from 10% to 6%) paid back in about 454 days because by the time £2T is cheap almost every company is fully built and managers take no cut from a full one.

- **Recent loans cost more** (`LOAN_HEAT_X` 1.0, `LOAN_HEAT_DAYS` 3, `LOAN_HEAT_MAX` 6). Each loan adds 1 "heat" (`counters.loan_heat`, `loan_heat_at`, saved, loads as none); heat falls by 1 every 3 days (`Game.loan_heat()`). A new loan's interest is x(1 + heat) of the term's price (`loan_fee_now()`, `loan_quote()`'s `fee` and `heat`; a running loan keeps the price it was taken at, `loan_fee_of()`). One loan after a quiet 3 days costs exactly what it did; a second the next day costs double (a day's term 20% not 10%); one a day climbs by 1 a day up to x7. `loan_worth_it()` and the robot read the quote, so they already count it. The Borrow sheet says the rule, the multiplier now, and the 2% least interest (`BankPage.loan_rule_text()`), and the term labels show the price now.
- **Better managers**: managers now work for free (`UP_MGR_CUT` 0, was 6% against 10%) and the upgrade costs £200M (`UP_MGR_PRICE`, was £2T), a price you reach in the first week. It frees the whole 10% cut on every company with a manager that is not yet fully built (+11% pay on those), so it pays back inside days for an active player and keeps paying for one who is away a lot (managers expand while you are away). Smoke checks the +11.1% and the price.
- **Records**: "Rebirths" shows the date of the last one (newest past run's `at`) and "Golden suns caught" the date of the last sun (`counters.suns_at`); save v57.

Robot, 40 days, Completion 90% day, before / after (seeds 1 to 6 for the normal robot, 1 and 2 for the others):

| Robot | Before | After | Mean |
|---|---|---|---|
| Normal | 14.5 14.8 15.3 15.3 14.5 14.8 | 14.5 14.9 14.9 15.9 15.3 14.5 | 14.87 / 15.0 |
| Spend smart (`SIM_SMART=1`) | 21.3 22.5 | 20.3 21.8 | 21.9 / 21.05 (3.9% faster) |
| One 15-minute visit a day (`SIM_SCHED=once`) | 26.8 26.8 | 28.8 27.8 | 26.8 / 28.3 (5.6% slower) |
| Always the biggest loan (`SIM_LOAN=1`) | 14.9 15.3 | 14.9 15.8 | 15.1 / 15.35 |

The normal robot still borrows 9 to 11 times in 40 days (before 12 to 17) and moves 0.13 days. Always borrowing was already no faster than the robot's own choosy borrowing; it now loses a further 0.25 days. Smart spend is the one that gets quicker (Better managers is a buy it can now afford early, and it was never at its best when the price was £2T); under 4%, so inside the "few percent" limit, but a later change should not add to it. The once-a-day player is slower (reason not dug into: likely the dearer repeat loans and fewer cheap ones at one visit a day; it does not get faster). Tap value, rebirth tree prices and run speed are untouched.

## 1.12.x: side systems that matter (robot before and after)

Fun score gap 2: companies and dividends made 98% of income; Landfall under 1%, rent 0% late, videos about 3%, and the casino shut for the whole first run. Target: each side system 5 to 15% of income for a player who uses it, at the same pace.

- **Landfall** x8 on Easy and Normal, x6 on Hard (`LF_PAY_MIN`, `LF_BONUS_MIN`): Hard 1st is 180 minutes of reward income. Still 3 full-pay matches a day, then a tenth, then practice, and a day's match pay and bonuses stop at `LF_DAY_CAP_H` (6) hours of reward income (`lf.ph`, `lf.ph_day`; the quotes show the capped number). The exploit check: three Hard wins a day paid about 15 h at x8 with no cap; now at most 6 h. Normal robot (about 2.4 matches a day, wins Hard a quarter of the time): 0.84% of all earned before, 4.9% after.
- **Videos**: `VID_RPM_H` 0.34 to 0.9, `VID_PAY_CAP_H` 1.4 to 2.5 (the soft limits stay; 3.5 put the stress test's perfect creator at 42% of reward income, over its 40%). Keen creator, seed 1: video pay an hour is about 13 to 14% of income from day 20 on (was 10 to 12%), £9.6Qa paid by day 40 (was £8.1Qa).
- **Company leases** (`PROP_LEASE`, `Game.prop_lease()`): each property also pays 0.8% of plain company income an hour (no boosts, twists or demand), in `rent_quote` and `prop_rent`, so the shown rent is the paid rent. Improvements and the days owned grow only the rent part. Every property: +16% of plain company income as rent.
- **Casino nights** (`NIGHT_NEEDS`, `NIGHT_KEEP_X`): three in a first run, at £1M, £100M and £10B net worth (was one at £100M); leaving keeps up to x2 the pile (was x1). A rebirth ends them. Save v55: `casino.night_n` (a v54 save's one night counts as the first).
- **Same pace**: `INCOME_SCALE` 2.2 to 1.95 (companies about 11% less).

Robot, 40 days, Completion 90% day, seeds 1 to 6, before (1.12.2) / after:

| Robot | Before | After | Mean |
|---|---|---|---|
| Normal | 14.3 15.3 15.3 14.9 14.9 15.3 | 14.9 15.5 14.5 15.3 14.9 14.5 | 15.0 / 14.9 |
| Keen creator (`SIM_VIDEOS=1`) | 14.5 14.3 14.9 14.8 14.5 14.9 | 14.8 14.3 14.5 15.3 14.3 14.5 | 14.65 / 14.6 |
| Greedy miner (`SIM_GREEDY=1`) | 14.9 14.8 15.5 15.8 14.9 15.3 | 15.5 15.8 15.3 16.3 15.8 15.5 | 15.2 / 15.7 |

Tuning path (means, normal / keen / greedy): the side changes alone (x5 Landfall, x1.8 videos, 0.4% leases) 14.5 / 14.05 / 14.5; with `INCOME_SCALE` 2.05, 15.1 / 14.7 / 15.25 but the side systems only 2.5 to 4%; the final side numbers with 1.9 gave 15.6 / 14.65 / 15.9, so 1.95 (Hard x8 and no cap then; the cap and Hard x6 moved the means by 0.25 days or less). The greedy miner stays later than normal play. Rate robot (seed 1, 80 days): 399 of 669 nodes (406 before), first rebirth opens day 3.75 (3.53). Fun score, measured half (two runs; the probe plays with rebirths and videos): income from Landfall 0.6% to 4.7%, rent 0% to 5.1%, videos 3.4% to 4.7%; variety 3.8 to 4.5 points; total 38.4 and 40.2 with Hard x8 and no cap, 38.9 with the cap (39.5 after part 1; the rebirth curve moves 1.2 to 2.5 points between runs, noise).

## Round 8: what a build, a sale and a goal hold to

- **Builds:** the length is fixed when the build starts (`exp_len`). A clock set back never makes it longer than that; time with the game open counts even while the clock is behind. While it runs, the trading spot and night shift are locked, and a supplier's discount can't be kept for the next stage.
- **Synergies** pay only while you own the company they come from. The Sell sheet names each one that stops.
- **Compare** refuses a buy that now costs more than the card shows, and shows the new price.
- **Goals** never ask for more expansions than can finish in the time left (`expansions_within()`). An event goal that can't be done is swapped once, when the event starts (`EVENT_SWAPS_*`). A month's list made late asks for less (`MONTH_A_DAY`).
- **Robot, 40 days, seeds 1 and 2, before / after:** the same completion days on both seeds; worth within 1% on every day compared (seed 2 within 0.2%).

## 1.12.x: demand and Compare (real choices, robot before and after)

Fun score gap 1 (docs/FUN_SCORE.md): "the best buy is usually obvious", only 21 to 27% of visits had two buys within 20% of the best payback. Paybacks were far apart (seed 1 mid-game: the best unit at 1.0, the next at 1.3 to 5 times it).

- **Demand** (`Data.DEMAND_*`, `Game.demand()`): with 4 or more companies, every 6 hours (`DEMAND_H`, UTC windows so a time zone change can't pick another set), the company that pays back quickest goes quiet (income x0.8, `DEMAND_SLOW`) and two others, picked by the clock and the save's seed, are in demand (x1.3, `DEMAND_HOT`). Picked once a window from the real state and kept with each company for that window (`biz` `dm`, `dm_w`, v58: a restart or a sale used to pick again), so it can't be held or moved; it sits with the twist and the well-kept bonus (not in base income, caps, loans or rewards). Time away is paid at no demand (x1), so coming back at a good moment doesn't price every hour away. The exploit persona found no serious exploit; with 8 companies in play, demand averages about +8% on company income while you play (the quiet company is often a small one), and it washes out by 17 companies. Quieting the best buy is what brings the others close; the clock's picks move the best buy through the day. Tried first: two in demand and two quiet by the clock alone: choice depth 29% (no better), and seed 2 0.8 days sooner.
- **Compare** (`Game.compare_options()`, `compare_page.gd`): the six quickest paybacks from Smart spend's own lists (units, expansions, steps, the next company, synergies, Better managers, property once open) with price and hours; `compare_buy()` makes Smart spend's buy. Smoke `_choices` checks the price shown is the price paid and the income added is the gain shown.

Robot, 40 days, Completion 90% day, seeds 1 to 6 (one run each; the robot is not repeatable to a visit, see FUN_SCORE.md), before / after:

| Robot | Before | After | Mean |
|---|---|---|---|
| Normal | 14.3 15.3 15.3 14.9 14.9 15.3 | 14.9 14.8 14.8 15.3 14.9 14.8 | 15.0 / 14.9 |
| Keen creator (`SIM_VIDEOS=1`) | 14.5 14.3 14.9 14.8 14.5 14.9 | 14.8 14.5 14.3 14.8 14.5 15.3 | 14.65 / 14.7 |
| Greedy miner (`SIM_GREEDY=1`) | 14.9 14.8 15.5 15.8 14.9 15.3 | 15.3 15.5 14.8 15.8 14.9 15.5 | 15.2 / 15.3 |

Every mean moves 0.2 days or less, and the greedy miner stays later than normal play. Rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, seed 1, 80 days): 406 of 669 nodes before and after (the tree is not finished in 80 days since 1.12's prices). Fun score, measured half: 38.3 before, 39.5 after (choice depth 27% to 35%, 1.43 to 1.53 buys near the best).

## 1.12: later runs stay a real game (robot before and after)

Owner: "the game seems pretty easy after the second rebirth". Measured with the rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 80 days) and its smart, greedy and keen (`SIM_VIDEOS=1`) versions. From the fourth run on, every run started past £10B: the Head start branch gave x2.5 cash a step (£184B at the start of run 6) and up to 21 levels (a level-22 start, with the tree's x6 taps). Runs 6 on took the robot's 2-day minimum and reached £10B within hours; the tree's income and tap sums (x8 at run 6) mattered far less (capping them moved the tree 2 days; taking the head start away moved it 13).

Change (nothing owned is taken away; no saved field, so no save version):

- **Start cash** (`RebirthTree.start_cash`): as before up to £1M (`START_SOFT`), then it grows by the 0.25 power (`START_SOFT_POW`): the full branch starts a run with about £30M, not £184B.
- **Start level** (`Game.start_level`): the tree's first 4 levels as before (`START_LEVEL_SOFT`), then the square root of the rest: the full branch starts at level 9, not 22.

Robot, run lengths in days (run 1 / 2 / 3 / 4 / 5 / 6 / 7 / 8), before then after:

| Robot, seed | Before | After | Whole tree, day |
|---|---|---|---|
| Rate, 1 | 3.5 / 5.2 / 12.0 / 8.0 / 4.0 / 2.0 / 2.0 / 2.0 | 3.5 / 5.2 / 12.0 / 8.0 / 5.0 / 3.0 / 3.0 / 3.0 | 44.75 to 56.75 |
| Rate, 2 | 3.8 / 5.8 / 15.2 / 6.0 / 2.8 / 2.2 / 2.0 / 2.0 | 3.8 / 5.8 / 16.0 / 6.0 / 5.0 / 3.2 / 3.0 / 3.0 | 47.75 to 58.75 |
| Smart, 1 | 3.8 / 5.6 / 17.2 / 6.2 / 2.8 / 2.2 / 2.0 / 2.0 | 3.8 / 6.0 / 22.8 / 6.2 / 4.0 / 3.0 / 3.0 / 3.0 | 49.75 to 65.75 |
| Greedy, 1 | 4.3 / 6.6 / 15.6 / 6.2 / 2.8 / 2.2 | 4.3 / 6.6 / 15.6 / 7.0 / 5.0 / 3.2 / 3.0 / 3.8 | 59.53 after |
| Keen, 1 | 3.9 / 6.0 / 15.6 / 8.2 / 3.0 | 3.9 / 6.0 / 17.8 / 6.8 / 6.0 / 5.2 / 3.8 / 5.2 | 65.75 after |

Time to £10B inside a run (rate, seed 1), before then after: run 4 3.0 / 3.0 days, run 5 1.7 / 2.0, run 6 on 0.1 to 0.3 / 1.1 to 1.5. Each run is still a little faster than the one before, never a few hours. First rebirth and the second run do not move (the head start only buys from the third run). Robots without rebirths are unchanged (no rebirth in 40 days; `pacing_sim:check` passes).

The whole tree now lands on day 57 to 66, past the 45 to 50 target the owner set in 1.11.x: later on purpose (owner's call to keep or move the target). Tried: the start cash soft cap alone (£1M to the 0.25 power, or £10M to the 0.3) left runs 6 on at 2 days and the tree on day 49.75 (the level-22 start did it); a hard £125K start with the same level rule gave the same runs as the soft cap within a day.

Check: `pacing_sim -- rebirths` (check_all lane c, so CI) plays the rate robot 40 days and fails if any run from the third lasts under 2.5 days (`REB_MIN_RUN`; before 1.12 runs 6 on took 2.0). smoke_test checks the full branch's start cash stays under what a rebirth needs and that early steps are as before.

## 1.12: tree prices grow with depth (robot before and after)

Owner: "the price of items in the rebirth tree need to increase further away from the start middle. Or you rebirth a 2nd time and you can claim 60% of the tree." Their game after about 14 days: a rebirth worth 1,184 points would buy 92 nodes.

Change: every node costs its base price x `RBP_TREE_X` x `RBP_DEPTH_G` (1.12) for each step past the first ring (`RebirthTree.depth_price`; depth 1 as before). The whole tree is about 413,000 points (was 28,874). Points per rebirth are unchanged (about 100 at £10B). Save v54: every node owned stays owned and spare points stay exactly spare ("earned" rises by what the owned nodes now cost more; `cost_v53` keeps the old price for this and for the v50 step). Tried 1.08, 1.12 and 1.16 on the rate robot, 160 days.

Share of the tree's 669 nodes owned after each rebirth (rate robot, seed 1, with the softer head start above), before (1.11.x prices) then after:

| After rebirth | 1 | 2 | 3 | 5 | Half the tree | Whole tree |
|---|---|---|---|---|---|---|
| Before | 1% | 2% | 20% | 52% (day 32.75) | about day 30 | day 44.75 |
| x1.08 a step | 1% | 2% | 19% | 36% | day 52.5 | day 154.75 |
| **x1.12 a step (chosen)** | 1% | 2% | 18% | 32% (day 39.75) | day 61.75 | 88% on day 160 |
| x1.16 a step | 1% | 2% | 16% | 29% | day 78.75 | 70% on day 160 |

x1.12 on other robots (80 days): rate seed 2 13% after rebirth 3, half on day 63.5; smart 16%, half on day 67.75; greedy 18%, half on day 65.5. Run lengths, rate seed 1: 3.5 / 5.8 / 16.2 / 7.2 / 7.0 / 4.8 / 6.2 / 5.8 days (seed 2: 3.5 / 5.8 / 12.2 / 10.2 / 7.8 / 5.2 / 6.8 / 6.2): the tree grows slower, so later runs are longer and richer, never a few hours.

The owner's case, modelled on the nodes in depth order (about 70 cheap centre nodes owned, then 1,184 points): before 92 nodes, after 46. The centre nodes stay cheap (5 to 12 points), so a big rebirth still buys a run of them; making that "a handful" would need dearer centre nodes too, which makes the first rebirths (42 and 36 points) buy almost nothing (owner's call).

Fun score (`tools/fun_score.py`, seeds 1 to 3, 60 days), before (ce53021) then after: 35.9 to 38.7 of 50; rebirth 1.8 to 2.9 of 7 (late runs alike 0.75 to 0.4; run lengths 3.9 / 6.0 / 15.6 / 8.3 / 3.0 / 2.0 x6 to 3.9 / 6.0 / 15.6 / 7.0 / 8.3 / 5.7 / 7.3 / 6.0), dead visits after day 40 22.5% to 0%, choice 2.2 to 3.5. Run 2 is still no faster than run 1 in money terms (ratio 1.0: the head start only buys from run 3); left for a later change. The owner-like save check (stress_test): 90 cheap nodes owned, then 1,184 points buy 38 nodes, 86 at the old prices. `Game.loan_spend_gain` now keys its one-second cache on the game's clock, not the wall clock, so robot runs with rebirths repeat.

The 1.11.x target for the whole tree (45 to 50 days) no longer applies: half the tree in about two months of play is the new mark, the whole tree a long goal (owner's call to set a number). rebirth_test checks the total (300,000 to 600,000) and stress_test the v54 step and every node's price.

## 1.11.x: tired taps removed (robot before and after)

Owner: "Please remove the Tired feature when you spam click a lot. Just remove it." Taps no longer tire: no heat, no x0.1 pay, no "tired" chip or bar. Every paid tap pays in full with the combo and every boost. The only limit left is the old silent one: at most `TAP_CAP_S` (7) paid taps a second (`tap()`'s token bucket); faster taps light the tower and pay nothing, with no message. The thumb's saved heat (`counters.tap_heat`, `tap_heat_at`) is dropped by `_migrate` (v51). The auto clicker upgrade keeps its own heat (a1 M7: past `AUTO_HEAT_MAX` it slows to 2 a second at full pay); it is not shown as "tired" and never touched the thumb. A tapping wait (`afford_plan`) is shown as tapping time up to `TAP_PLAN_S` (800 s, what the old heat allowed at 2 a second). The robot now pays every tap in full and, like the game, counts at most `TAP_CAP_S` taps a second (`SIM_TAPS=50` taps 7). Smoke checks 12 taps a second: 7 paid, each in full, and an hour of it with no drop.

Seed 1 unless named, 40 days, before / after:

| Robot | £10B day | 90% day |
|---|---|---|
| Normal, seeds 1 / 2 | 7.94 / 8.34, 8.34 / 8.34 | 14.5 / 15.3, 15.3 / 15.3 |
| Keen creator (`SIM_VIDEOS=1`), seeds 1 / 2 | 8.75 / 8.34, 8.53 / 8.53 | 14.5 / 13.9, 14.3 / 14.3 |
| Greedy miner (`SIM_GREEDY=1`), seeds 1 / 2 | 8.75 / 8.75, 8.94 / 8.94 | 14.5 / 15.3, 14.9 / 14.8 |
| Tapping app, 7 a second all visit (`SIM_TAPS=7`), seeds 1 / 2 | 6.53 / 6.53, 6.94 / 6.34 | 12.3 / 12.3, 12.8 / 11.8 |
| Heavy human, 3 a second, six 30-minute visits (`SIM_SCHED=heavy`) | 3.69 / 2.69 | 7.4 / 6.3 |
| Auto clicker at 12, 20 or 50 a second, six 30-minute visits (all paid as 7) | 3.44 / 1.81 | 6.9 / 5.3 |
| Auto clicker at 50 a second, four 2-hour PC sittings (`SIM_DESK=active`) | 1.84 / 0.73 | 5.4 / 4.4 |
| PC sitter, 1 a second, four 2-hour sittings | 2.42 / 1.75 | 6.4 / 5.4 |
| Whole tree (`SIM_FULL=1 SIM_REBIRTH=rate`, 80 days) | tree 49.8 / 47.8 | |

The normal, keen and greedy players move by noise only (their 3 to 5 minute visits rarely tired), all inside the 14 to 16 target. Long sittings gain about a day: tiring was what slowed them. An outside auto clicker gains most (1.6 days on six half-hour visits) but is never faster than a person tapping 7 a second for the same hours, because the 7 a second cap was already there (stricter than a 15 a second cap). Tired was not brought back (owner's call).

## 1.11.x: rebirth points on a square root, a hundredth the size (robot before and after)

Owner: "as you get higher net worth it should creep up", then "about 100 points, not 10,000". Points were 10 x the cube root of what the run added over £10B (x10, a tenth more), and 9th root past base 490; the second rebirth's flat +10,000 bonus was most of it, so waiting from £10B to £80B added about 2%. Now (`Game.rbp_curve`, `rbp_for`):

- **Points = `RBP_A` (100) x the square root of what the run added / £10B**: £10B 100, £40B 200, £90B 300, £1T 1,000, x the tree's points bonus (up to +50%). Past `RBP_SOFT_CAP` (1,000, about £1T) they grow by the 0.2 power of that (x2 net worth, about x1.07), so months without a rebirth still can't buy the tree (£1.33Qi gives about a third). No `RBP_PAY` or x10 any more; whole points.
- **The second rebirth's flat +10,000 is gone** (folded into the curve; its Good time at the opening stays). The first rebirth's bonus is x4.2, at most +138 (it was x8, at most +600 on the old scale), so it still buys what it did.
- **Tree prices** are each node's base price x `RBP_TREE_X` (2.35; 1.8.2 charged x10), whole points, at least 1: about 29,000 for the whole tree (was 123,010). Mastery ranks start at 118 (was 500), the same ratio. Points per run are now about ten times what a hundredth would give, so prices are a little over a fifth, not a hundredth, to keep the seven weeks.
- **Old saves (v50, `_migrate_v50`)**: every node and Mastery rank owned stays owned; spare points become spare points at the new prices (x `RBP_TREE_X` / `RBP_SCALE`), rounded up, so nobody loses.
- **The Rebirth page** says "Now: 100 pts · Wait to £20B: 141 pts (+41%)": the next step is the first 1, 2, 3 or 5 x a power of ten at least twice net worth now (`Game.worth_step`), the number from `rbp_for` (the number paid).

Rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 80 days), seeds 1 / 2 / 3, before / after:

| Measure | Before | After |
|---|---|---|
| Whole tree, day | 46.75 / 47.75 / 47.75 | 48.75 / 48.75 / 47.75 |
| First rebirth, day | 3.53 / 3.53 / 3.53 | 3.53 / 3.53 / 3.53 |
| Second run, days | 5.2 / 5.8 / 5.8 | 5.8 / 5.8 / 5.8 |
| Third run, days | 7.8 / about 7 / about 7 | about 16 (it waits: points grow with net worth) |
| Rebirths to the tree | 13 | 11 to 12 |

Exploit and other players, seed 1: greedy miner 49.75 to 46.75; rebirth at every opening (`asap`) 77.75 before, after only 156 of 669 nodes by day 80 (far slower than the rate robot); `patient` 559 to 629 of 669 nodes by day 80 (both short of the tree); the old rule (`old`) 53.94 after. Normal, keen, greedy and tapping robots without rebirths are unchanged (no rebirth in 40 days). Tried and dropped (asked of the owner first): points in proportion to net worth, or x8 net worth giving x5 points, let a third run wait 26 days for the whole tree, or made rebirth-at-every-opening finish on day 39.

## 1.11.x: boosts add up (robot before and after)

Owner: "All the boosts should stack ... not cancel each other out", then "boosts ADD, not multiply". Every boost on a tap or on income now adds its multiplier to the others: the tap boost x3, a sun's x5 (Frenzy), Landfall's x2 and the combo (up to x3) pay x3 + x5 + x2 + x3 = x13 a tap (`Game.tap_stack()`, listed by `tap_boosts()`; `tap_boost_x()` is what `tap()` multiplies `tap_value()` by). Before, the boost and Frenzy took the bigger one, Landfall's x2 gave way to both, and the combo multiplied on top of whichever won. On income the business x2, Landfall's x2 and a sun's Rush x2 add on companies (x2 + x2 + x2 = x6; rent x2 + x2 = x4; dividends never), in `_lf_extra_h()`, `rush_per_hour()` and `apply_offline`; before, Landfall gave nothing on top of the business x2. Crits still multiply (a lucky tap, not a boost), and tired hands still pay a tenth of everything. Tired taps now keep their combo (it was held at x2, the owner's "x3 combo set back to x2"): the tenth is the guard against a tapping app, and the auto clicker never gets a combo. Adding is often less than the old product (boost x3 with the x3 combo pays x6, was x9), more when Frenzy or Landfall meets the boost.

The robot pays a sun's Frenzy as x5 added whole (its bursts nearly always hold a combo) and Rush with `rush_per_hour()`, as the game does. Seed 1, before / after:

| Robot | £10B day | 90% day |
|---|---|---|
| Normal | 8.53 / 8.34 | 14.8 / 14.5 |
| Keen creator (`SIM_VIDEOS=1`) | 8.53 / 8.53 | 14.3 / 14.3 |
| Greedy miner (`SIM_GREEDY=1`) | 9.53 / 8.75 | 15.9 / 15.3 |
| Tapping app, 7 a second all visit (`SIM_TAPS=7`, the exploit check) | 6.75 / 6.53 | 12.8 / 12.5 |
| Whole tree (`SIM_FULL=1 SIM_REBIRTH=rate`, 80 days) | tree 48.75 / 46.75 | |

Every 90% day moves 0.6 days or less and stays inside its target; the tapping app gains 0.3 days, no more than normal play does.

## Speed pass: honest loan advice (robot before and after)

The Bank's "Worth it" line used the best single company buy's payback for the whole loan. Spent in full, a loan buys dearer and dearer units, so in a seeded check (smoke `_loan_advice_check`: twelve runs, the same run played through the term with and without the loan, 10-minute ticks) two of the "worth it" loans left the player worse off by the last payment (-£821K and -£12.5M). Now `loan_spend_gain()` plans the loan's spend (units, steps, built expansions, the next company; best payback first, as Smart spend ranks them) and the pace curve is read halfway through the term. All twelve verdicts then matched the result. Smart spend's "no fixed term while a loan would pay" and the robot's borrower use the same rule, so the robot ran before and after (40 days, no money changed):

| Seed | 90% before | 90% after | £10B before | £10B after | Loans before | Loans after |
|---|---|---|---|---|---|---|
| 1 | day 15.3 | day 14.8 | 8.75 | 8.53 | 19 | 12 |
| 2 | day 14.8 | day 15.3 | 8.34 | 8.34 | 21 | 11 |

Within the robot's day-to-day noise; it borrows about half as often.

## 1.11.4: videos pay for views (robot before and after)

Owner's brief: pay for views only (equal views pay the same at any subscriber count), subscriber reach as the baseline for views, then quality, upload choices and seeded luck; rare viral hits stay; every tuning value in one place in `data.gd` ("video views and pay (1.11.4)").

- **Views:** reach (`VID_BASE_VIEWS` + `VID_VIEWS_PER_SUB` a subscriber) x quality x length x choices (title fit, thumbnail fit and style, the pair, a trend) x the day's soft limit x the video's seeded luck (`VID_LUCK_SD` 0.25, log-normal, clamped to `VID_LUCK_CLAMP`; one roll a video, fixed by the game and its id) x the viral roll. The upload screen shows each choice's likely range (10th to 90th percentile of luck, `VID_RANGE_Z`).
- **Thumbnail styles trade** views for subscribers (`VID_THUMB_STYLE`: Shocked face x1.08 views, x0.8 subscribers; Big text even; Clean x0.94 views, x1.25 subscribers).
- **Pay** is `Game.views_pay(views, length)`: `VID_RPM_H` (0.34) hours of reward income a 1,000 views x the length's `rpm` (0.7, 1, 1.35), bending towards `VID_PAY_CAP_H` (1.4 h) x that rpm for one video (raw / sqrt(1 + (raw / cap)^2)), then a slow tail (x (1 + `VID_PAY_TAIL` 0.15 x ln(1 + raw / cap)): 10 times the cap's views pay about 1.35 times the cap), so a better, longer or viral video still pays more on a big channel. Paid from the first view (the 1,000-subscriber gate is gone for views). A viral hit's views pay like any others (the old `VID_VIRAL_PAY` cut is gone). Both soft limits are unchanged and each counts once (`Game.upload_pay`): the day's upload limit cuts the views, and past the bend the pay as much, so many uploads a day never pay many big videos; the share limit (video money over 18% of income) cuts pay.
- **Exceptions to "equal views, equal pay"**, both conditions, not subscribers: the length (a Long video carries more adverts) and the two soft limits (the nth upload of the day, the share). Brand deals and a promotion's ad pay still open at 1,000 subscribers: neither is pay for views (ad pay is the promotion's price coming back).
- **Starter boost:** it lifts the first 20 uploads' views, and views pay now, so it lifts their pay too (the keen creator robot plays it; `video_sim` leaves it out).
- **Edits** take half the time (1, 2 and 3 minutes before parts).

Seeded sim (`tests/video_sim.gd`, 400 videos, quality 50 to 90, all lengths, the Best reach pick, no starter boost, no soft limit; pay in hours of reward income):

| Subscribers | Views p50 | Views p90 | Pay p50 (h) | Pay p90 (h) |
|---|---|---|---|---|
| 0 | 1,634 | 3,074 | 0.55 | 1.04 |
| 100 | 1,667 | 3,136 | 0.57 | 1.06 |
| 1,000 | 1,961 | 3,689 | 0.65 | 1.18 |
| 5,000 | 3,268 | 6,149 | 0.97 | 1.58 |
| 50,000 | 17,960 | 33,522 | 1.70 | 2.41 |

At 50,000 subscribers, one video (same luck): Short quality 50 pays 1.04 h, Short 90 1.18 h, Long 50 2.19 h, Long 90 2.40 h.

Viral hits: 6% of these videos.

Before (1.11.3), a Normal quality-70 video paid about 0.45 h at 1,000 subscribers and 0.6 h at 50,000, nothing under 1,000. The same video always gets more views at 5,000 subscribers than at 1,000; random pairs 83% of the time. Checks: `video_sim.gd` (equal views pay the same at every size, the cap) and `smoke_test.gd` (`vid:`, `p1114:`).

Robot, 40 days, 90% complete (keen creator `SIM_VIDEOS=1` seeds 1 / 2 / 3; full tree `SIM_FULL=1 SIM_REBIRTH=rate`, 80 days):

| Robot | Before | After |
|---|---|---|
| Normal | 14.5 | 14.5 |
| Keen creator | 14.5 / 14.8 / 14.9 (14.73) | 14.5 / 15.3 / 15.3 (15.03) |
| Keen creator: video money, share of all earned | 8.1% / 8.0% / 8.0% | 8.3% / 8.3% / 8.2% |
| Greedy miner (`SIM_GREEDY=1`) | 16.3 | 16.3 |
| Whole tree (rate robot) | 49.8 | 49.8 |

Tuning path: the first try (`VID_RPM_H` 0.28, a flat cap of 1.2 h) left video money at 6.7% of all earned; 0.34 and 1.4 h put it at 6.8%. The independent review then found the day's upload limit counted twice on pay and a flat cap that made a quality-50 Short pay like a quality-90 Long on a big channel; with those fixed (the cap x the length's rpm, the slow tail, the limit once) video money is 8.3%, as before, and the keen creator is 0.3 days slower on the mean, inside the 14 to 16 target. The greedy miner and the whole tree did not move (measured before the review fixes; neither makes videos, and the normal robot gives the same 14.5 after them). The keen creator now picks like a player on the screen: the title marked Best reach, then the thumbnail, twice over.

Video money stays under a tenth of everything earned, so videos help without carrying the game.

## 1.11.x: loan terms, early payback and a slower x3 combo (robot before and after)

**Loans** (owner: "pay off early for less interest, pick how soon to pay back for lower rates, pay off however much you want"). A term of 1, 2 or 4 days (`LOAN_TERMS`): held to the end 10%, 20% or 38% (2 days is the old loan exactly). Interest runs by the hour on what is still owed, so paying early costs less; any amount can be paid back any time (`pay_loan()`, interest so far first). Each 8-hourly payment is the interest so far plus owed / payments left, so payments shrink. Anti-exploit: at least 2% interest in all (`LOAN_MIN_FEE`, so borrow-and-repay at once is never free); interest is kept every tick, so a clock moved back takes nothing off; a take or an early payment marks the restore guard; borrow or save, never both, as before. Per hour on what you owe a longer term never costs less (0.63%, 0.71%, 0.73%), so a long term paid early on a shorter one's schedule is never cheaper (the exploit hunt found 4 days at 35%, 0.67% an hour, beat 2 days that way: 18.85% against 20%). A clock set back stops nothing: the loan's clock is the latest time the game has seen (`clock_seen`), and no loan starts while the clock is behind (as terms). Old saves' running loans keep their payments (moved over with no interest of their own, v46). `loan_worth_it()` is now true when any term pays (`loan_best_term()`: the shortest term the best company buy pays back within: about 22 h, 40 h or 70 h). Spend smart (Bank on) can pay a loan early, ranked at 1 / its hourly rate (about 140 h). The robot takes the shortest term that pays and, at the end of a visit, pays spare cash into the loan when no company buy pays back sooner than its interest.

**Combo:** x3 at 300 taps in a row (was x2 at 100), x2 now at 155. Tired taps kept at most x2 (`COMBO_TIRED_MAX`; gone since "boosts add up", tired taps keep their combo); `Game.combo_now()` is what `tap()` pays and what the counters show. The robot's 40 s bursts (120 taps) now reach x1.76, not x2.

Robot, 40 days. Combo alone, on the commit before the faster start (f35fde6), seed 1, 90% day before then after: normal 20.5 / 20.5, keen creator 20.5 / 20.5, greedy miner 20.5 / 21.5, always the biggest loan (`SIM_LOAN=1`) 20.3 / 20.9. Both changes, on the faster start (dc67bbb):

| Persona | 50% | £10B | 90% |
|---|---|---|---|
| Normal, seeds 1 / 2 / 3, before | 8.3 / 7.3 / 7.9 | 8.34 / 8.34 / 7.94 | 14.8 / 14.3 / 14.3 (14.47) |
| Normal, seeds 1 / 2 / 3, after | 7.5 / 7.5 / 7.5 | 8.53 / 8.53 / 8.34 | 14.9 / 15.3 / 14.3 (14.83) |
| Keen creator (`SIM_VIDEOS=1`), before / after | 7.5 / 7.8 | 8.34 / 8.75 | 14.5 / 14.5 |
| Greedy miner (`SIM_GREEDY=1`), before / after | 7.3 / 8.3 | 9.34 / 8.94 | 15.3 / 14.9 |
| Always the biggest loan (`SIM_LOAN=1`), before / after | 8.8 / 7.3 | 8.53 / 8.53 | 14.5 / 15.3 |
| Borrow to hold (`SIM_LOANHOLD=1`), before / after | 7.9 / 7.5 | 8.53 / 9.53 | 15.5 / 16.8 |

About the same, a little later on average: the cheaper 1-day loan is taken twice as often (normal seed 1: 23 loans, 21 of them 1 day, against 12), the weaker combo bursts take a little back. Borrowing to hold shares is slower than before, so a loan still only pays when spent on companies. (Robot runs were with the 4-day term at 35%; the robot took it once or twice in 40 days, so 38% moves nothing.)

## 1.11.x: faster start (robot before and after)

Owner: "the game is too slow, make it a bit easier". The brief: the first rebirth opens and feels worth it at about day 3 to 4 for the rate robot, made by a faster early game as well as a lower bar; the second run, normal 90% and the whole tree about 25 to 30% faster (tree about 45 to 50 days); no exploit faster than normal play. Numbers in `data.gd`, no saved field changes (no save version).

- **Faster early game, every run:** the head start (`EARLY_X`, `EARLY_TO`, `Game.early_mult()`) is x4 falling to x1 at £300M of the run's earnings (was x2 falling to a 15% dip at £3M, back to x1 at £100B). `MID_DIP` is 0: the first run's slow middle is gone. Net worth after a week of the normal robot: £1.96B (was £213M).
- **All company income x1.22:** `INCOME_SCALE` 2.2 (was 1.8), for the second half of the game.
- **First rebirth at £100M** (`REBIRTH_MIN`, was £1B); later ones still at £1B (`REBIRTH_MIN_NEXT`, `Game.rebirth_min()`), so the second run is a real run, not another quick one (with £100M for all of them the second run took 3.2 to 3.6 days). Every page reads `rebirth_min()` (the Rebirth page's "Opens at" line, Profile's row, the forecast). The same money still gives the same points (£100M 23, £1B 51, £10B 110).
- **First rebirth bonus x8** (`REBIRTH_BONUS[0]`, was x4, cap +600 as before): at £100M that is 184 to 192 points, about what the first rebirth gave before (216 at £1B with x4), so the first tree buys stay the same.
- **Soft cap 490** (`RBP_SOFT_CAP`, was 400; base points, so past £1.2Qa added instead of £640T): later runs pay about 15% more. With 400 the tree took 49.75 / 51.75 days (seeds 2 / 1), with 490 47.75 on all three seeds. Up to £1.2Qa the same money gives the same points as before (smoke `_c2`).
- **Casino night at £100M** (`NIGHT_NEED`, was £1B): it was offered when the first rebirth opened; a player who rebirths at £100M would never reach £1B in a first run.
- Unlock steps (Bank £50K, Property £5M) are unchanged in money; they come sooner because the money does (Bank day 0.8, was 1.3; Property day 1.9, was 3.8).

Robot, 40 days (normal, `SIM_VIDEOS=1` keen creator, `SIM_GREEDY=1` greedy miner), 90% complete:

| Robot (seeds) | Before | After | Faster |
|---|---|---|---|
| Normal (1 / 2 / 3) | 20.5 / 21.3 / 19.5 (mean 20.43) | 14.9 / 14.9 / 14.8 (mean 14.87) | 27% |
| Keen creator (1 / 2) | 20.5 / 20.3 | 14.5 / 14.9 | 28% |
| Greedy miner (1 / 2) | 20.5 / 20.9 | 14.9 / 15.5 | 27% |

Rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 80 days), seeds 1 / 2 / 3:

| | Before | After |
|---|---|---|
| First rebirth | 9.34 (+216) / 9.34 (+216) / 9.75 (+216) | 3.75 (+184) / 3.53 (+184) / 3.75 (+192) |
| Second run (days) | 8.42 / 8.42 / 8.00 | 5.58 / 5.81 / 5.58 (31% faster) |
| Third run (days, seed 1) | 8.8 | 8.2 |
| Whole tree | 60.75 / 60.75 / 61.75 (15 rebirths) | 47.75 / 47.75 / 47.75 (13 rebirths, 22% faster) |

- **Never easier than normal play:** the greedy miner stays later than normal (15.2 against 14.87 mean). Rebirth at every open (`SIM_REBIRTH=asap`, seed 1) takes 162 rebirths and 75.75 days to the tree (35 of them bought nothing), far slower than the rate robot's 47.75: the head start coming back every run does not pay for the points lost.
- **Exploit hunt (seed 1234, its own normal 90% on day 14.3):** gambler and loan 14.5, news trader 14.5, dip trader 14.9 (both trade at a loss). Short rebirth loops that take the x4 head start again and again: 3-day runs finish the tree on day 51.75, 1.5-day runs about day 48 (661 of 669 nodes on day 46.3), so no loop beats the rate robot's 47.75: from run 3 a rebirth needs £1B, the head start is gone by £300M, and short runs lose on the cube-root points. Waiting for a bigger first rebirth is slower (at day 6: 512 points, tree 53.75; day 10: 798, 56.34; at once: 51.75 in the same schedule). A loan can't pump the first rebirth (the debt and its fee count in net worth). Casino night stays 10 minutes of income at most. The head start only follows what the run earned, which never goes down (selling pays cash, not earnings).
- **Saves mid-first-run:** a player who updates between £3M and £300M earned gets the new curve at once (at £10M earned x0.87 becomes x1.81; at £100M x0.90 becomes x1.26), a one-off catch-up, the same as a new player at that point.
- The tree came 22% sooner, a little under the brief's 25 to 30%, but inside its 45 to 50 days; the first rebirth's own speed-up is the largest (about 60%), as asked.

## 1.6 baseline: the thorough robot

Before any 1.6 money change (plan16 M7: the robot never used several daily buttons). The default robot now plays like a thorough daily player, through the buttons' own `Game` calls:

- **Wheel:** `spin_wheel()` once a day when `wheel_ready()` (needs the Sol Casino node, so a first run never spins); chip prizes go back to cash with `cash_out()`.
- **Gadgets:** the shop is set to Gadgets (unless `SIM_TWIST=1`, which picks Snacks) and `restock("shop")` runs whenever half the day's stock has gone, as the Restock button allows.
- **Reinvest dividends:** the Invest switch (`div_reinvest`) is on from the start; a setting, so it stays through rebirths.
- **Convert coins:** before locking, free coins go into the coin with the best lock rate (`convert_coin`), only while locks are under their cap (so the swap can pay) and only for coins with a lock rate under 80% of the best. Only for a player who locks coins: not `SIM_OLDECO=1` and not the greedy miner (who sells what it digs).
- **Claims (no change):** the robot already claimed every daily, weekly and monthly goal, calendar gift and season reward: `claim_all()` (the Earn page's call) runs twice a visit and the calendar fills through `_check_streak()`. The check now proves it: no reward is left waiting after a visit's claim.

`SIM_PLAIN=1` plays as before (its output matches the old robot byte for byte on seeds 1, 2 and 3); `SIM_SKIP=wheel,restock,reinvest,convert` turns single habits off. The `check` week also checks that each habit calls the same `Game` method as its button (wheel_sheet, trade_sheet, business_detail, invest_page, earn_page) and that the week claimed everything, filled a calendar box a day, restocked on Gadgets, reinvested dividends and had every coin swap counted by the game (`conversions`). It runs in about 4 s, as before.

Before (`SIM_PLAIN=1`) and after, 40 days, £10B day / 90% day:

| Player | Before | After |
|---|---|---|
| Normal, seed 1 | 13.34 / 21.3 | 12.34 / 19.5 |
| Normal, seed 2 | 13.52 / 21.9 | 12.52 / 20.8 |
| Normal, seed 3 | 12.52 / 20.8 | 12.52 / 20.5 |
| Normal, seed 4 | 12.34 / 20.3 | 12.34 / 20.5 |
| Greedy miner (`SIM_GREEDY=1`), seed 1 | 13.94 / 21.5 | 13.34 / 20.9 |
| Greedy miner, seed 2 | 14.34 / 21.8 | 13.94 / 20.9 |
| Smart spend (`SIM_SMART=1`), seed 1 | 13.94 / 25.3 | 12.94 / 21.5 |
| Twists and jobs (`SIM_TWIST=1`), seed 1 | 12.52 / 20.8 | 12.34 / 20.3 |
| Check week (seed 1234): net worth after 7 days | £120M | £148M |

Leave one out (seeds 1 / 2: one habit off, the other three on):

| Habit off | £10B | 90% |
|---|---|---|
| None (thorough) | 12.34 / 12.52 | 19.5 / 20.8 |
| Convert | 12.94 / 13.34 | 20.8 / 21.3 |
| Restock | 12.52 / 12.94 | 20.3 / 20.5 |
| Reinvest | 12.75 / 12.52 | 20.5 / 20.5 |

- The wheel, measured with the casino open from day 0 (`SIM_CASINO=1`, wheel only against `SIM_PLAIN=1`): seed 1 12.94 / 21.5 to 12.34 / 20.8, seed 2 13.52 / 22.3 to 13.34 / 21.3. The spin uses the game's shared random numbers, so part of that is the market moving differently.
- Converting is the one habit clearly above seed noise: it moves £10B by 0.6 and 0.8 days and 90% by 1.3 and 0.5. Two ways: more lock income (the best-rate coin; locked coins earn £2.66M in the check week against £944K), and three more medals: the robot used to hold every mined coin, so it never won the crypto profit medals (£1K, £1M, £1B). A swap sells mined coins (bought for nothing) at their full price, so it counts as crypto profit. Worth a look in 1.6: a swap is not really a profit.
- Restock and reinvest are within a seed's noise: with restock off, seed 2 reaches 90% sooner (20.5 against 20.8), and seed 4 is 0.2 days later with every habit on.
- Whole tree (`SIM_FULL=1`, `rate`, seed 1): 82.8 against 79.8. The rate rule now rebirths on day 20.8 for 80 RBP (was day 43.8 for 1,176), the robot artefact noted under "Casino company (house edge)"; later runs then catch up. The old robot on unchanged code gives 79.8 on seed 1 where the table said 78.8; not explained (the table may predate a later 1.5.x change).
- About a day sooner on two of four seeds and the same on the other two: the thorough player reaches 75%, 90%, all mergers and all companies up to 1.4 days before the old robot, and seed 1 lands under four target ranges. Nothing in the game changed; the old robot was leaving money on the table.

## 1.6 final tree (robot after every 1.6 change)

Thorough robot, seeds 1 / 2 / 3, 40 days, on the tree released as 1.6.0:

| Milestone | 1.6 baseline | 1.6.0 |
|---|---|---|
| 25% complete | 6.8 / 6.9 / 6.9 | 7.9 / 6.5 / 6.8 |
| 50% complete | 11.8 / 10.5 / 10.9 | 11.9 / 11.3 / 10.5 |
| 75% complete | 16.3 / 17.3 / 17.3 | 16.8 / 17.3 / 17.8 |
| All companies | 17.9 / 19.3 / 18.8 | 18.8 / 19.5 / 19.3 |
| 90% complete | 19.5 / 20.8 / 20.5 | 19.9 / 20.8 / 21.3 |

No milestone is reached sooner on average: 90% is the same or later on every seed. The game did not get easier.

## 1.7 step 1: the PC (robot before and after)

What changed for money: shares need the Stocks app and coins Coin Wallet, both on a PC (`Data.PC_*`: the PC 0.5 h of income, at least £5K; each app 1 to 2 h, at least £15K to £40K; downloads on paid time, minutes on Dial-up). Mining runs through Crypto Miner (it needs Coin Wallet); its parts are the old miners (graphics cards = miners, processor = Faster chips, cooling = Better cooling), so the cap, the tree's mining nodes and Head office are unchanged. New: power takes 20% of mining before the cap (power supply levels: 15%, 10%, 5%), and heat refuses a card past what the cooling can hold (21 cards with no cooling, 36 with one level, all 40 with two). Old saves get their miners and upgrades back in cash once, never more than was paid (the cash recorded for the miners, and each upgrade level at its price floor; at today's price formula the refund would be 3 to 4 times what the robot paid, measured at days 5 to 35).

The robot buys the PC at once, then Speed Test, Coin Wallet, Stocks and Crypto Miner when each costs under half its cash, and Broadband under a fifth (`_pc_buys`, the buttons' `buy_pc`, `buy_app`, `buy_net`). Cards, processor and cooling go through `buy_part` with the old miner rules; when the next card would be too hot it pays up to a quarter of cash for cooling; a power supply level when it pays back within 3 days. The check week now looks for the buttons' calls in every game script (pages are moving into PC apps) and checks the PC and its three money apps were bought.

Thorough robot, 40 days, 90% day (seeds 1 to 3 are the brief's; 4 to 6 are paired runs for the mean):

| Seed | 1 | 2 | 3 | 4 | 5 | 6 | Mean |
|---|---|---|---|---|---|---|---|
| 1.6.0 (unchanged code) | 19.9 | 20.8 | 21.3 | 20.8 | 21.3 | 21.3 | 20.90 |
| 1.7 step 1 | 20.8 | 20.5 | 20.5 | 20.5 | 20.8 | 20.9 | 20.67 |

Other milestones, seeds 1 / 2 / 3, 1.6.0 then 1.7: 25% 7.9 / 6.5 / 6.8 to 6.9 / 6.5 / 6.9; 50% 11.9 / 11.3 / 10.5 to 11.8 / 11.9 / 11.3; 75% 16.8 / 17.3 / 17.8 to 16.9 / 17.8 / 17.3; all companies 18.8 / 19.5 / 19.3 to 18.5 / 18.8 / 18.8.

- **Null check:** the same code with the PC, all four apps and Gigabit given at the start, no power cost and no heat limit plays byte for byte as 1.6.0 (19.9 / 20.8 / 21.3, every day line the same). So the core is unchanged and the differences come from the PC's costs, power and heat, and how the robot's spending moves the market.
- **Seed noise is about half a day:** asking for Invest goals before the PC or not moved seed 3 by +0.4 and seed 5 by -0.4; putting the Invest goal back in its old place in the pool moved seed 1 by +0.3 and seed 2 by -0.8; heat room, power share (0.2 or 0.25) and the cooling rule each left seed 3 between 20.5 and 20.9.
- **Not yet within the brief:** 90% comes sooner on seeds 2 and 3 (and 4 to 6), about a quarter of a day on the mean, still inside the 20.5 to 22.5 target. Why is not isolated (a guess: less mining after power means fewer late cards, and that money goes into companies). A deliberate slowdown of half a day is the owner's call; not made here.
- **Whole tree (`SIM_FULL=1`, `rate`, seed 1):** day 91.5 (first rebirth day 14.5 for 13 RBP). The same run on unchanged 1.6.0 code gives day 147.8 (first rebirth day 20.8, 69 RBP), far from the 82.8 in "1.6 baseline". The rate rule rebirths on the first visit whose RBP per day of the run falls 8% under its best, so one visit's dip decides the whole run. The cause of the day 14.5 dip is not found (no cooling or processor buy came just before it). Sooner, so the owner's call; the 147.8 on unchanged code is far from the 82.8 above too, so this measure needs a look of its own.

## 1.7 step 2: videos (robot before and after)

Making videos is effort: a recording is one to three mini-game rounds (about 23 s each since 1.8, 18 s of play, tuned so a simulated human averages about 85, the keen creator's score) that are not spent tapping, then an edit and an upload on the game's paid clock. The owner wants that effort to pay, and to keep paying all game, without videos ever replacing companies. All numbers are `Data.VID_*`; the rules are the "videos" section of `game_state.gd`.

- **Apps:** Camera (1 h of base income, at least £20K), Video Editor (1.5 h, £30K, needs Camera), VidTube (1.5 h, £30K, needs the Editor), Mail (free, after the first upload). At 2 to 3 h each the apps and parts made a one-video-a-visit player slower to 90% than no videos at all. Parts: webcam and mic (each level closes 5% of the gap to 100 on every recording), storage (2 recordings, +2 a level), memory (2 or 3 edits at once; its top level is now 2).
- **Quality:** the mini-game score (0 to 100), raised by the webcam; an edit closes up to half the rest of the gap with editing skill (levels 1 to 50, 10 points a round edited, level L at 15 x (L - 1)^2 points) and adds Subtitles (+2, level 5), Music (+3, level 15) and Colour grade (+4, level 30). Quick record (after 20 mini-game recordings): the average score less a tenth, rounded down.
- **Times:** an edit is 8, 15 or 25 minutes of paid time for Short, Normal or Long, faster by 20% a processor level and 2.5% a graphics card (up to 20); a hot PC edits a quarter slower. An upload is 40, 100 or 200 MB at the internet speed, one at a time.
- **Views:** (2,000 + 0.4 x subscribers, shrinking towards 50M) x (0.3 + 0.7 x quality^2) x length x trend (x1.3) x title (0.95 to 1.15, x1.1 for the catchiest on a trending day) x thumbnail (0.85 to 1.15 by topic), arriving as 1 - e^(-age / 1 day) of paid time. New subscribers are 1% + 3% x quality^2 of the views. A viral hit (4% x quality, seeded per video, so a backup can't re-roll it) gives 5 to 15 times the views; the extra views pay a fifth of the usual rate.
- **Pay:** fixed at upload, so the pay shown is the pay paid: 0.5 hours of reward income x length (1, 1.8, 2.7) x quality^2 x the same trend, title and thumbnail fits x (1 + 0.2 x log10(subscribers / 1,000)), shown as pay per 1,000 views. Paid only from 1,000 subscribers.
- **Soft limits** (changed by the 1.7 play-test fixes below: all video money counts, 18%, days of paid time): the first 4 uploads a day get full views and pay, upload n (4 / n)^2 of them (300 in a day add up to under twice 4 full ones: stress test); and while the videos already out (and uploading) pay more than 20% of reward income an hour, a new one pays (20% / that share)^2 of its pay. The keen robot below settles at 13 to 18% of its income (dividends included); the worst case, perfect Long videos on a trending topic with a million subscribers and flat income, eight at once a day, settles at about a third of reward income (stress test `_videos_batch`, at most 40%).
- **Sponsors (Mail):** from 1,000 subscribers an offer every 12 hours of paid time (at most 2 open): 1 hour of reward income x the subscriber factor for a video of its topic within 36 hours. **Merch:** from 100K subscribers, 2% of reward income an hour (3% at 1M, 4% at 10M). **Awards:** Silver, Gold and Diamond creator medals at 100K, 1M and 10M (extras: completion % leaves video and app medals out, so a player who never makes videos can still reach 100%).
- **Rebirth (owner):** the channel keeps 20% of its subscribers and half its editing skill level. Recordings and work in progress go with the PC; uploaded videos stay on the channel (totals, best video) but get no more views or pay. Offers go.

**Without videos the robot is unchanged:** seeds 1, 2 and 3 play byte for byte as before (90% on days 20.8, 20.5 and 20.5); video goals join the pools only once their app is installed, and nothing in the video code uses the shared random numbers.

**The keen creator (`SIM_VIDEOS=1`):** Camera, Video Editor, VidTube and Mail as soon as each costs under a third of cash, and webcam, storage and memory levels under a quarter of cash; at the start of every visit it uploads what is edited, takes every sponsor, records a Long video with a strong mini-game score (85, 90 s of the visit not tapped) on the sponsor's topic or today's trend, plus a Quick record once it opens and storage has room to spare; at the end it edits every recording. Best title and thumbnail every time. About 6 or 7 videos a day; 1,000 subscribers on day 5.3 to 5.8, about 36K by day 24. **One video a visit (`SIM_VIDEOS=1 SIM_VID_QUICK=0`):** the same without Quick record, parts under a tenth of cash; about 4 a day, 20K subscribers by day 24.

| Robot, 90% day (seed) | 1 | 2 | 3 | 4 | 5 | 6 | Mean |
|---|---|---|---|---|---|---|---|
| No videos (1.7 step 1, unchanged) | 20.8 | 20.5 | 20.5 | 20.5 | 20.8 | 20.9 | 20.67 |
| One video a visit | 20.3 | 20.3 | 19.9 | 20.5 | 20.3 | 20.5 | 20.30 |
| Keen creator | 20.8 | 20.5 | 20.3 | 19.5 | 20.8 | 20.5 | 20.40 |

Other milestones, seeds 1 / 2 / 3, no videos, one a visit, keen: 25% 6.9 / 6.5 / 6.9, 7.3 / 7.3 / 7.8, 7.5 / 6.9 / 8.8 (the apps, parts and the time not tapped cost early on); 50% 11.8 / 11.9 / 11.3, 11.3 / 12.3 / 11.9, 11.9 / 11.8 / 12.3; 75% 16.9 / 17.8 / 17.3, 16.8 / 17.3 / 16.5, 17.9 / 16.8 / 17.3; all companies 18.5 / 18.8 / 18.8, 18.5 / 18.3 / 18.3, 18.8 / 18.3 / 18.8; £10B 12.94 / 12.94 / 12.52, 12.75 / 13.34 / 12.75, 13.34 / 12.94 / 12.75.

- A third of a day sooner to 90% on average for either creator (0.37 and 0.27), well inside the brief's "at most 1 to 1.5" and about the size of seed noise: slower at first, quicker once the channel pays. Videos paid 11 to 13% of everything earned in 24 days (views about three quarters, sponsors the rest).
- The keen creator makes more videos but earns about the same as one a visit: Quick records score lower, and the day's and the rate's soft limits take the rest. Its share of income rises late in a run (10 to 21% from day 20), when company income stops growing and the rate limit holds it.
- Tried on the way: 0.1 hours a video paid nothing worth the effort (90% the same or later); 0.5 with no rate limit made 90% 0.4 days sooner but late in the run videos reached 30 to 80% of income (a viral hit at full pay); hence the damped viral pay and the rate limit. With the apps at 2 to 3 hours of income, one video a visit reached 90% a quarter of a day later than no videos.
- Not measured: rebirth runs with videos (later runs start with a fifth of the subscribers and half the skill, so they get paid sooner).

## 1.7 step 3: better crypto prices (robot before and after)

What changed in the market (`Data.MOODS`, `COIN_BETA`, `MEME_*`, `HALVING_*`, `ALERT_*`, `NEWS_SIZE`; the "better crypto prices" section of `game_state.gd`):

- **Moods** (one for all coins): Calm (x0.65 swing, about 36 h), Bull run (x0.8, about 24 h), Crash (x1.0, about 12 h), Frenzy (x1.4, about 8 h); time shares measured over 360 days: Calm 54%, Bull run 28%, Crash 12%, Frenzy 6%. Bull run tilts prices up and Crash down (`lift` 0.3 and -0.35 in log for a middling coin over an average mood, scaled by each coin's risk and how much it follows Bitcoin), and a mood ends at random with the tilt given back at once, so the tilt and the end cancel on average from any moment. The banner is no tip.
- **Hidden trends gone:** each coin's own boom-and-bust trend (1.1) made a 10% move likely to go on (an alert bot gained 3 to 5% in 6 hours on the old market, `market_test`). Moods are the booms and busts now, in the open. Without trends and with moods the typical day's move is the same as before (measured over 360 days, every coin: 1.00 x `coin_day_swing`, the old market 1.03), so `COIN_SWING_X` and the risk words stay.
- **Bitcoin leads** in the same minute only: a coin's move is part Bitcoin's (`COIN_BETA` 0.7 to 0.9 for most, 0.3 to 0.45 for meme coins). Hourly moves now go with Bitcoin's at 0.4 to 0.55 (meme coins about 0.2), was about 0. Meme coins also jump on their own (about once in 3.5 days, 12 to 35% either way).
- **Halving:** every 14 days of paid time Bitcoin mining pays half (x0.7), climbing back to x1.4 by the next. Mining only; the price never moves. On average about what other coins pay; a player who switches coins around it gains a little, like mining news (and mining stays capped).
- **Alerts, all-time highs, size tags, a month chart:** no money.

**Null check:** with `SIM_MKT_PLAIN=1` the new code plays seeds 1, 2 and 3 byte for byte as before (every line of the robot's log the same).

**Fair (`market_test`, 20 days of minutes and 400 days of 15-minute steps on three seeds each):** holding coins only in one mood against holding always, gross: Calm -0.2%, Bull run -0.6%, Crash +2.5% (116 days, luck about 3% a day), Frenzy +0.4% a day; with the real Buy and Sell the Bull run follower made +3.2% a day held against +3.2% for holding always. Following alerts (buy on "over", sell on "under"): +1.1%, +1.4%, +2.7% after 6, 24, 72 h (old market with trends: about +3% at 6 h). Other coins after a 1% Bitcoin move in 15 minutes: +0.09% and -0.03% its way 15 and 60 minutes on. With the end move switched off (tilt never given back) the Bull run bot makes +20% a day and the test fails, so it can see a real edge.

| Robot, 90% day (seed) | 1 | 2 | 3 | 4 | 5 | 6 | Mean |
|---|---|---|---|---|---|---|---|
| Before (1.7 step 2, no videos) | 20.8 | 20.5 | 20.5 | 20.5 | 20.8 | 20.9 | 20.67 |
| After | 21.3 | 21.5 | 20.8 | 20.5 | 20.5 | 20.9 | 20.92 |

Other milestones, seeds 1 / 2 / 3, before then after: 25% 6.9 / 6.5 / 6.9 to 6.9 / 6.5 / 7.5; 50% 11.8 / 11.9 / 11.3, the same; 75% 16.9 / 17.8 / 17.3 to 17.5 / 18.5 / 17.5; all companies 18.5 / 18.8 / 18.8 to 19.3 / 19.9 / 19.3; £10B 12.94 / 12.94 / 12.52 to 13.34 / 12.94 / 12.94. Greedy miner (`SIM_GREEDY=1`), seeds 1 / 2: 20.9 / 21.9 before, 21.3 / 22.5 after.

- A quarter of a day later on the mean, within seed noise (about half a day) for 90%; never sooner on any milestone's mean. Nothing got easier. 75% and all companies come later on all three seeds (0.2 to 1.1 days): slower, cause not isolated (the robot's coins ride the moods), the owner's call.
- **Video trends:** Crypto trends for videos when the old fear and greed number (`market_mood()`, the coins' average day move) is far from 50. Coins now move together, so the old line (20) was crossed 45% of the time instead of about 8%; `VID_TREND_MOOD` is now 40 (8% of the time, measured over 160 days on four seeds). Video robots after (seeds 1 / 2 / 3, 90% day): keen creator 20.3 / 20.5 / 20.5 (before 20.8 / 20.5 / 20.3), one video a visit 20.3 / 20.3 / 20.8 (before 20.3 / 20.3 / 19.9).
- **Null check on the final tree** (after the trends came out and on top of the PC and video apps): `SIM_MKT_PLAIN=1` still plays seeds 1, 2 and 3 byte for byte as 1.7 step 2 (20.8 / 20.5 / 20.5).

## 1.7 play-test fixes (robot before and after)

What the exploit play-tester found, and what changed (`Data.VID_*`, `PART_CAP_SHARE`; game_state.gd):

- **All video money counts towards the share limit (E1).** The second soft limit now reads views pay, sponsor pay (each deal spread over its video's view curve) and merch, against `VID_SOFT_SHARE`, now 18% of reward income (was 20%, views only). A new upload's views pay and its sponsor pay, and merch now, all shrink by it. Sponsor pay follows the video: the offer is what a good Long video earns (quality 80 or more); a Long gets all of it, a Normal 0.8, a Short 0.5, times 0.2 + 0.8 x min(1, (quality / 80)^2), times both soft limits, fixed at upload (`upload_preview()["sponsor"]`, the Tube preview shows it; Mail says "get up to"). A score-0 Short far into the day earned the whole offer (1.6 h of reward income); now 0.04 h.
- **The day's upload limit counts days of paid time (E2),** `floor(channel.t / 24 h)`, not the calendar: a clock set forward or back changes nothing. A rolling 24 h window was tried first: it held every visit's uploads against the next morning's, so the keen robot's videos got about a ninth of the views (34K subscribers at day 40 instead of 295K); fixed days of paid time keep the calendar's rhythm.
- **Processor and power supply (E6)** are priced from mining now, but never from less than a quarter of the mining cap (the most mining can pay). Bought first with one card, five processor levels and three power supply levels cost £1.7M against £21T for the cards: about 18 h of reward income saved a run; now 2.8 h. Priced from the full cap the saving goes negative (-44 h), but the robot then buys its first processor on day 14.5 instead of 2.8 and reaches 90% 0.9 days sooner (19.9 / 20.5 / 20.5), so a quarter it is. At the cap, the processor and power supply are not sold ("Adds nothing at the cap"; the processor stays on sale with the Video Editor, where it speeds edits).
- **Old upgrades' refund (V4):** each level comes back at 30% of today's price, at least its floor, with no cap (the owner's call: refund generously so no old save feels broken). A cap at 10 times the floor would have stopped a 1.6 min-maxer's chips (bought at the floor with one miner) coming back far above their price, but an honest 1.6 player paid far more than the floor (the robot on 1.6 rules: chips level 2 at 34 to 1,400 times it, level 3 at 7 x 10^8 times it; cooling at 7 x 10^4 to 6 x 10^7 times), and the save keeps no record of when, so the cap would short honest veterans by an estimated 4 to 9 h of reward income. The refund is paid once, only from a 1.6 save, so it can't be farmed.
- **Smart spend buys graphics cards and cooling (V8)** under its Crypto switch, by payback like every other option, within 3 days, and only with Auto-sell on (mined coins sit in the wallet otherwise; without that rule the Smart spend robot spent the merger money on cards and reached 90% 4 days later). Cooling that the next card needs is ranked with that card.
- Also: record then delete un-counts the Record medals and goal (E4); a take under way is kept when the game quits (E3); video goals whose app is gone after a rebirth are replaced (V5); income an hour on Earn and Stats includes video pay (V2, display only: rewards and caps still read company income).

**Exploit sims** (perfect Long videos, best title and thumbnail, every sponsor, flat income; late share of reward income, views + sponsors + merch):

| Case | Before | After |
|---|---|---|
| Honest, 4 a day, 1M subscribers | 44.6% | 30.9% |
| Honest, 8 a day, 1M | 48.9% | 32.1% |
| Honest, 4 a day, 10M | 50.1% | 31.6% |
| Honest, 8 a day, 10M | not run | 33.4% |
| Honest, 4 a day at real income (£427B/h) | 47.2% | 31.3% |
| Clock +1 day every 6 h, 4 each (16 a paid day) | 64.1% | 32.5% |
| Clock every 6 h, 10M | 70.7% | 34.5% |
| Clock +1 day every 6 h through the away pay | 58.4% | 34.3% |

The clock cases are now simply 16 uploads a paid day. Stress `_videos_batch` (eight a day, every sponsor, Mail, all video money): 0.32 to 0.39 a day, at most 40%. Medal farm: 480 quick records and deletes win no medal (were 3, worth 3 h of reward income and +0.6% income for good).

Robot, 90% day (seeds 1 / 2 / 3, 40 days):

| Robot | Before | After |
|---|---|---|
| No videos | 21.3 / 21.5 / 20.8 (21.20) | 20.9 / 20.9 / 20.8 (20.87) |
| Keen creator (`SIM_VIDEOS=1`) | 20.3 / 20.5 / 20.5 (20.43) | 19.9 / 20.3 / 20.5 (20.23; 20.8 on seed 3 before the screen fixes landed under it) |
| Greedy miner (`SIM_GREEDY=1`), seeds 1 / 2 | 21.3 / 22.5 | 21.3 / 22.5 |
| Smart spend (`SIM_SMART=1`), seeds 1 / 2 | 22.5 / 23.5 | 22.5 / 22.9 |
| Smart spend with Auto-sell on, seeds 1 / 2 | 22.5 / 23.5 | 22.5 / 22.9 |

- The video fixes alone leave the no-videos robot byte for byte as before; the keen creator after them: 19.9 / 20.3 / 20.5. Videos paid 7.3 to 7.5% of all it earned in 40 days (was 10.5%).
- No videos is a third of a day sooner on the mean, within seed noise (about half a day) and back at the 20.9 of "1.7 step 3"'s robot mean over six seeds. It comes from the processor's price (old price with the new "adds nothing" rule: 21.3 / 21.5 / 20.8, every day line of 25 days the same as before).
- Other milestones, no videos, seeds 1 / 2 / 3 (25%, 50%, £10B, 75%, all companies), before: 6.9 11.8 13.3 17.5 19.3 / 6.5 11.9 12.9 18.5 19.9 / 7.5 11.3 12.9 17.5 19.3; after: 6.9 11.8 13.3 18.5 19.9 / 6.5 11.8 12.9 17.3 19.8 / 7.5 11.3 12.9 17.5 19.3.

## 1.7 round 2 exploit fixes (robot before and after)

The second exploit round found that a spread of coins grew about 3.6% a day (old since 1.1) and three smaller holes. Fixed in `game_state.gd` and `data.gd`; no new saved field.

**H1, a spread of coins grew 3.6% a day.** Every coin move had no drift in log terms (the walk, news, meme jumps, the moods' tilt and end). Such a walk grows in money by half its variance, and equal money in every coin, rebalanced daily, harvested that: +3.6% a day, compounding with no cap (48 h of reward income held was worth 7.4% of reward income an hour). Now every move is fair in money: the walk gives back half its variance each step, a mood's tilt is set per coin so the tilt and the end move cancel in money (`Game.mood_tilt()`: a Bull run climbs a little less, a Crash falls a little more), and news moves and meme jumps are scaled by 1 / cosh(log f) (`Game.fair_move()`: a 30% news move reads about +26% or -25%). A coin's expected price stays flat from any moment, so holding, rebalancing, following moods, locking, converting or keeping mined coins has no edge beyond luck. The other side of a fair coin: its typical path drifts down by half its day's variance, as real coins do. Coin news was most of that variance (a middling coin's day variance 0.096, news 0.046 of it), so news now moves half its old log size (`Data.COIN_NEWS_X` 0.5). The floor under a coin is gone (only the x20 top stays): with a steady drift down a floor in reach is a one-way bet (on the old market, coins under half their base gained 5.7% more than normal in 72 h, measured over 1,200 days). The only floor left is x1e-87 of the base (`Data.COIN_FLOOR_LOG` 200), years of play away, so the numbers stay finite.

Measured (15-minute steps, 12 seeds x 60 days; daily log sd, then the median of the 12 seeds' 60 days held alone):

| Coin | Before | Fair, news as before | After (news x0.5) |
|---|---|---|---|
| Bitcoin | 0.147, x1.22 | 0.147, x0.70 | 0.118, x0.83 |
| Solana | 0.200, x1.61 | 0.200, x0.59 | 0.158, x0.70 |
| Cardano (middling) | 0.300, x0.77 | 0.310, x0.03 | 0.249, x0.11 |
| Pepe | 0.412, x3.47 | 0.429, x0.006 | 0.319, x0.08 |
| Spread, rebalanced daily | +3.1% a day | -1.4% a day | -1.3% a day |

- `market_test` (400 days of 15-minute steps on three seeds): the daily-rebalanced spread -1.11% a day against cash (limit +0.3%; the old market fails it at +3.20%); a coin held alone keeps x0.06 over 60 days at worst (Shiba Inu, limit x0.04, a regression guard set just under the measure; with news at its old size it fails: Shiba Inu x0.01, Bitcoin x0.47) and Bitcoin x0.64 (limit x0.5). Coin events (crash and pump news, alerts) are now measured against each coin's own typical drift from that long run; a dip is now 40% under the coin's own high of the last week (a coin under half its base is most coins most of the time now), measured in the long run: 7,494 cases, +0.1%, +0.3%, +1.2% after 6, 24, 72 h. A temporary pull back to the base (half-life about 1.5 days) fails it (+10.1% at 72 h) and the spread check (+1.26% a day). The mood bot's "holding always" went from +3.20% to -1.07% a day.
- **Clock forward a week (H2)**, the round 2 script, 48 h of reward income in all 13 coins, 4 jumps through the real `apply_offline`, 20 seeds: mean x0.88, median x0.74 (was x3.07 and x2.50 on unchanged code): -5.9 h of reward income for 4 clock moves, was +99 h.
- **Locks and converts during moods, Auto-sell against keeping mined coins** (16 seeds x 60 days): a lock or convert started in any mood holds coins worth -0.5% (Calm), +1.1% (Bull run), -1.5% (Crash), -1.0% (Frenzy) 24 h later, all within luck (the cases overlap and the coins move together, so about 1% a day). Keeping £1 of mined Ethereum an hour for 60 days against Auto-sell: mean x1.22, median x0.76 (fat-tailed luck, no edge); Bitcoin for 30 days x1.06 and x0.97. Lock pay is capped in £ as before, so it is the whole edge of locking now.
- The typical day's move is smaller: each coin's day sd (12 to 16 seeds x 60 days) against `coin_day_swing` averages 0.83 (Bitcoin 0.93, Shiba Inu and Pepe 0.65 to 0.67), was 1.08. So `COIN_SWING_X` is now 13.7 (16.5 x 0.83) and the risk words in `InvestPage.risk_name` are scaled the same way (Low up to 17.5%, Medium up to 29%), so the "About N% a day" shown is the move seen and every coin keeps its word.
- **Exploit pass 3 (after fair coins):** two edges fixed. (1) A coin's price followed its fair price half way each minute, so half of every move came a minute later: buying after a rising minute (0.8% to 2%, no news) and selling 5 minutes later paid about +0.33% a trade, about 4% a day with all cash. Coins now meet their fair price each minute (the old market for `SIM_MKT_PLAIN` keeps its follow); the same bot then loses 0.5% a trade. (2) A backup restore took the code's `market_ticks`, which seed mood ends and meme jumps, so watching up to 9 minutes, restoring and buying replayed the same jump (x3.6 to x13.9 in 90 minutes). A restore keeps the live market clock now. Also: a coin saved under about 1e-17 loads back from its fair price, never £0, and nothing sells at £0. Robot after, seeds 1 / 2 / 3: 90% on day 20.9 / 20.9 / 20.8 (unchanged); £10B 13.34 / 12.94 / 12.94. No edge found in mood timing, Bitcoin's lead, news tags, all-time highs, locks by mood, mining vs Auto-sell or clock tricks.
- A save writes numbers to about 17 decimal places, so a coin price under about £0.0000000000001 loses figures in a save (it is set again from its fair price, kept as a log, on the next step). Pepe and Shiba Inu reach that after about a year on their typical path.
- **Null check:** `SIM_MKT_PLAIN=1` keeps the old market's clamp, news size and draws: on the final tree the robot's seeds 1 and 2 logs are the same byte for byte as before (21.5 / 20.5 / 20.5).
- **How fast a coin held alone falls** (its typical path; 16 seeds x 60 days, so each coin's rate is rough). The mood lifts are now most of what is left of the variance (a middling coin's day sd 0.25, 0.21 with lifts x0.7, 0.17 with none; the walk alone about 0.13). Owner's call: accept it, cut more variance (the lifts), or later a money-neutral redenomination (price x1,000, holdings /1,000, charts, highs and alerts scaled), the only edge-free way to keep shown prices in a band.

| Coin, lifts | 30 days | 60 | 90 | 180 | 365 |
|---|---|---|---|---|---|
| Bitcoin, as built | x0.91 | x0.84 | x0.76 | x0.58 | x0.33 |
| Ethereum, as built | x0.70 | x0.49 | x0.34 | x0.12 | x0.013 |
| Cardano (middling), as built | x0.39 | x0.15 | x0.06 | x0.004 | x0.00001 |
| Pepe, as built | x0.38 | x0.14 | x0.05 | x0.003 | x0.000007 |
| Cardano, lifts x0.7 | x0.52 | x0.27 | x0.14 | x0.02 | x0.0003 |
| Cardano, no lifts | x0.70 | x0.48 | x0.34 | x0.11 | x0.012 |

- **Video trends:** fair coins fall harder in a Crash, so Crypto trended for videos 14.9% of hours (160 days, four seeds) against 9.9% before; `VID_TREND_MOOD` is now 45 (10.1%).

**M1, backup and restore mid-take.** On a phone, Settings pushed over the PC page by code keeps the Camera taking; a backup made then carried the take, and each restore turned it into a recording while the live Camera put it straight back (8 cycles: 9 recordings at score 92, Quick record score 54 to 62). Now a backup code never carries a take under way, and a restore drops one (an older Sol's code). Same script after: 1 recording, Quick record 54 to 55. A take is saved within a second of each change (`_save_soon`; the Camera sets it only when the score changes), so a hard kill with no pause first keeps it as it was.

**M2, processor and power supply priced from the coin you mine.** A switch to a coin slowed by mining news (x0.5) priced 5 processor levels at 29.8 h of reward income instead of 59.5 h, Bitcoin just after a halving 30% off, and lifted "Adds nothing at the cap" for a moment. Now both are priced from mining now but never from less than at the coin's normal speed (no news, no halving), and "Adds nothing at the cap" holds when either the real or the normal-speed reading adds nothing. Priced from the normal speed alone at first, a sped-up coin (news up to x2, Bitcoin up to x1.4, which the robot always mines) made them cheaper than before: old-market robot (`SIM_MKT_PLAIN=1`) 21.5 / 20.5 / 20.5 to 20.8 / 20.9 / 19.9, so the real speed still counts when it is higher (nobody pays less than before). The round 2 script after: at 36 cards on Ethereum the processor is £2.26T (5.3 h) and still £2.26T on a coin at x0.5 (was £1.13T), "Adds nothing at the cap" both ways (4 useless levels bought for 41.6 h before, none now); at 35 cards five levels cost the same either way (9.5 h). L1 (switching to the fastest coin) is left as it was: +0.44% of reward income at 70% of the cap in the same script after, +1.15% on unchanged code (round 2 said +0.57%; the market rolls differently).

Robot, 90% day, 40 days:

| Robot | Before | After H1 alone | After all |
|---|---|---|---|
| No videos, seeds 1 / 2 / 3 | 20.9 / 20.9 / 20.8 (20.87) | 20.9 / 20.9 / 20.8 | 20.9 / 20.9 / 20.8 (20.87) |
| Keen creator (`SIM_VIDEOS=1`), seeds 1 / 2 / 3 | 19.9 / 20.3 / 20.5 (20.23) | 19.9 / 20.3 / 21.3 | 20.8 / 20.3 / 20.5 (20.53) |
| Greedy miner (`SIM_GREEDY=1`), seeds 1 / 2 / 3 | 21.3 / 22.5 / 21.3 (21.70) | 20.9 / 21.3 (seeds 1, 2) | 20.9 / 21.3 / 21.3 (21.17) |
| Old market (`SIM_MKT_PLAIN=1`), seeds 1 / 2 / 3 | 21.5 / 20.5 / 20.5 | 21.5 (seed 1, byte for byte) | 21.5 / 20.5 / 20.5 (byte for byte) |

- £10B day, no videos, seeds 1 / 2 / 3: 13.34 / 12.94 / 12.94 before and after. Crypto was not propping up the pace: the no-videos robot hits every milestone on the same day; only net worth on day 40 moves (by the market's luck).
- The greedy miner is half a day sooner on its mean (seeds 4 and 5 with H1 and the first M2: 21.3 / 21.3 against 21.5 / 22.3), already with H1 alone. It sells what it mines (it keeps £60M of it), so the drift change can't pay it; the cause is not isolated (the market rolls differently from day 3). It stays later than the normal robot on the mean (21.17 against 20.87), but on seed 1 it ties (20.9). The keen creator is 0.3 days later on its mean. Nothing got easier on the means.

## 1.8: a floor for net worth and rival medals (robot before and after)

The owner's report: "Net worth £10B" and "Beat 13 rivals" paid £500 each while other medals paid £79M. A medal's reward is fixed when it is earned (an hour of reward income, at least £500), and those were earned when net worth had run far ahead of company income (a coin jump early in a run). In normal play the robot earns them at about 3% of the worth they ask for (worth_6 at £41K, worth_8 at £3.3M, rivals_10 at £4.8M), so the fix is a floor that only a windfall reaches: a net worth medal pays at least `Data.MEDAL_FLOOR_SHARE` (1%) of its goal, a rival medal 1% of that rival's net worth (`Game.medal_floor`). It is at most 1% of money the player already has, so it can't be farmed.

Thorough robot, seeds 1 / 2 / 3, 40 days: every milestone the same to the tenth of a day before and after (90% on days 20.9 / 20.9 / 20.8, £10B on 13.3 / 12.9 / 12.9). Income lines differ by under 1% from day 28 on (a late worth medal now meets the floor).

## 1.8: the town map (no money)

The town map has since been removed (save v44). It never paid or cost anything, so the pace is unchanged; the notes below are its history.

The map adds no money. Pins read the numbers Choose a company and the company page already use (`Game.map_pin`: the Data cost to open, `BusinessPage.next_buy` for the next step, `biz_income` or `open_income_preview` for pay), and a pin's Buy calls `open_business`, `buy_unit` or `start_expansion` itself. The saved `map` (seed, mode, town) only places pins and draws the made-up town; its seed comes from its own `RandomNumberGenerator` (a new game or reset) or from `house_seed` hashed with "map" (old saves), never from the shared random numbers. Changing area, choice or made-up town changes nothing else in the save (smoke_test `_map18`).

**Null check:** the thorough robot, seeds 1, 2 and 3 for 40 days, and the check week play byte for byte as before the map's game code (every line the same): 90% on days 20.9, 20.9 and 20.8; 25% 6.9 / 6.5 / 7.5; 50% 11.8 / 11.8 / 11.3; 75% 18.5 / 17.3 / 17.5.

## 1.8: your channel (robot before and after)

The channel's 1.8 changes (PLAN_1.8.md Part 2 and 2b, and the owner's asks on brand deals, titles and thumbnails and a slow start). Numbers are `Data.VID_*`; the rules are the channel sections of `game_state.gd`.

- **A slow start, measured first (owner: six uploads, about 120 views and 5 subscribers).** A first video (quality 65, Normal, no subscribers) expects about 1,300 views, arriving as 1 - e^(-age / 1 day) of paid time: 1 view after a minute, 9 after ten, 52 after an hour, 806 after a full day of paid time, with 2.3% of views becoming subscribers. A player who checks back after 10 to 30 minutes of play sees a few dozen views a video. Worse, on Dial-up (the starting internet) a Normal video took 238 minutes of paid time to upload, one at a time. Traced through the real code (a fresh channel, quality 65, Normal): six uploads in a 20-minute visit on Dial-up had 0 live and 0 views at its end, 1 live and 48 views after 3 h away and a 15-minute visit, 2 live and 223 views and 5 subscribers after another (on Broadband: 276, 1,105 and 1,828 views). That is the owner's 120 views. **Now** uploads never go slower than 1 Mbps (`VID_UP_MIN_MBPS`: 13 minutes for a Normal video on Dial-up, under 2 on Broadband), a fifth of a video's views come on a one-hour curve (`VID_TAU_FAST`, `VID_FAST_SHARE` 0.2) and the rest as before, and the first three uploads get the starter boost (x3, x2, x1.5 views, likes and new subscribers, pay unchanged; once per save; a v32 save with 3 or more uploads gets none). The same first video now shows 16 views a minute after going live, 156 after ten minutes, 688 after an hour and 3,052 after a day (boosted x3; 69 subscribers); the owner's six uploads on Dial-up: 1,901 views and 43 subscribers by the end of the visit, 4,094 and 93 after the next, 5,197 and 118 after the one after. The smoke test's fresh channel (six sensible takes, a few short sessions) must show views within the first minute and reach 3,000 views and 60 subscribers within a day of play. Pay still starts at 1,000 subscribers: the keen robot gets there on day 5 instead of 6; Silver (100K) on day 29 to 30 instead of 30 to 32; day 40 has 460K to 640K subscribers (was 250K to 350K). The share limit still reads the one-day curve, so a fresh upload's first hours don't hold back the next one. A video live at the update keeps the share of views it had (its age is moved onto the new curve).
- **Titles and thumbnails (owner: "the 3rd title and 1st thumbnail always do best").** Each video's three titles get the fits 0.95, 1.03 and 1.1 and its thumbnail styles the same, each in an order seeded by the video, its topic and length; the options are shown in a seeded order; one seeded title and thumbnail pair suits each other (x1.17). On a day the topic trends, the video's catchiest title (Data's mark) pulls x1.1 more. Over 300 videos each slot is best 31 to 35% of the time. A careful pick averages x1.28 (1.7's best pick about x1.28), a careless one x1.08 (1.7 about x1.07; smoke test, 300 videos). The robot picks through the upload screen's own preview, trying all nine pairs.
- **Viral chance (Part 2b):** 1% plus a share for each thing done well: quality (up to 3% from 40 to 90), the topic trending (1.5%), the best title (1%), the best thumbnail (1%), the topic's length (1%: `VID_TOPIC_LEN`), the posting streak (up to 1.5% at 3 days of paid time in a row), a promotion running on the channel (1%) and a small channel (0.75% under 10K subscribers, half under 100K); at most 15%. Careless about 1 to 2%, well made 5 to 8%, everything right about 12%. The roll is the same seeded draw as 1.7, against the chance shown. The keen robot does most things right: 8.7 to 9.0% on average (1.7's 4% x quality was 3.55%), 18 to 22 hits in 285 uploads (1.7: 5 to 7; the robot's seeds share `started_at`, so all its seeds roll the same draws and 1.7's ran low). So a hit is smaller, x3 to x7 views (was x5 to x15): what a video can expect from going viral stays about the same (8.8% x 4 extra = 0.35 of a video's views, 1.7 3.55% x 9 = 0.32). Viral views still pay a fifth.
- **Grace day (1.9, C6):** one missed posting day holds the streak, once every 7 paid days (`Data.VID_GRACE_EVERY`), so a streak is worth at most 1.5% of viral chance a day as before, only kept through a gap. The keen creator (`SIM_VIDEOS=1`, 40 days, seeds 1 and 2) uploads every play day, so it never uses it: £10B on day 13.34 and 90% on days 20.5 and 20.8, byte for byte as before.
- **Promote (Studio):** (changed by the 1.8 play-test fixes below: all of the price back on average, outside the share limit, floors by size) Small, Medium, Big for 0.5, 1.5 or 4 hours of reward income (at least £5K), extra views 0.4, 1 or 2.2 x what the video reaches on its own, times luck (0.3 + 2.1 r^2: mean 1, from 0.3 to 2.4, seeded), over 24 h of paid time. Ad pay from them is half the price x luck (x the share limit; none before 1,000 subscribers): on average half comes back as pay, the rest only through the subscribers. One promotion a video, three a day of paid time, only videos still getting views. The stress test's worst case adds three Big a day: all video money settles at 31 to 36% of a day's reward income (limit 40%; measured with a third of views on the fast curve, before 0.2; the stress test passes again on the final numbers).
- **Editor (Team):** (1.8 play-test fixes: an editor who leaves stops their edit; the goal counts a finished edit) Junior, Skilled or Pro (levels 8, 18, 30, never closer than 3 to yours, Subtitles only, always at least a point under what you would make; 60%, 85%, 100% of the PC's speed), for 0.4%, 1% or 2% of reward income an hour from cash (from savings when Auto deposit keeps cash at £0; they leave if neither can pay). One at a time, a recording that has waited 30 minutes of paid time, so it works while you are away and never takes a take you are about to edit. No skill for you.
- **Brand deals (Mail):** the offer and its pay are 1.7's sponsor offers (pay up to 1 h of reward income x the subscriber factor, the share a video earns by length and quality), now from made-up companies by topic, some asking for Normal or Long or quality 60. The money waits in Mail until Claim (never paid by itself), so the keen robot claims at its next visit. A rebirth drops unclaimed deals with the cash.
- **Goals:** each of the seven pays one golden sun (catch_sun's prize, caught for you), never a lasting multiplier: about seven suns a save.

**The keen creator (`SIM_VIDEOS=1`) now** also buys Studio, claims every deal and goal, promotes the newest video still getting views with a Medium when it costs at most 10% of cash, and hires the best editor whose wage is at most 10% of what videos pay an hour. `SIM_VID_PROMO=0` and `SIM_VID_ED=0` turn those off. Its market back history is now built on the robot's clock (it reads the crypto mood for trends; built from the real clock two runs of one seed differed), so before and after below are both on that robot.

| Robot, 90% day (seed) | 1 | 2 | 3 | 4 | 5 | 6 | Mean |
|---|---|---|---|---|---|---|---|
| No videos, before and after (byte for byte) | 20.9 | 20.9 | 20.8 | | | | 20.87 |
| Keen creator, before | 20.8 | 20.3 | 20.5 | 19.9 | 19.8 | 20.3 | 20.27 |
| Keen creator, after (with promotions and an editor) | 19.9 | 20.8 | 19.9 | 20.9 | 20.8 | 20.3 | 20.43 |
| Keen creator, after, no editor (`SIM_VID_ED=0`) | 20.3 | 20.3 | 20.5 | 20.3 | 20.5 | 20.3 | 20.37 |

- Net worth on day 15, median of the six: keen before £42B, after £39B, no editor £40B. The keen robot always uploads on Broadband, so the Dial-up upload floor below changes none of these (seeds 1 to 6 replay byte for byte).
- The editor is a convenience, not a shortcut: with and without one 0.07 days apart (under two hours). Tried on the way: wages 1%, 2.5%, 5% with the robot hiring at 40% of video pay, and an editor taking every free slot at once: the robot with one reached 90% 0.45 to 0.66 days later than without (the wage), and in the game it took every recording before you could edit it.
- Tried on the way: a third of views on the fast curve (`VID_FAST_SHARE` 0.3) with the robot hiring at 40% left the creator without an editor 0.35 days sooner (19.92 against 20.27); 0.2 with the robot hiring at 10% puts it 0.10 later. With no fast curve at all (seeds 1 to 3) it moved 0.23; these moves are within the robot's seed noise (one visit is 0.3 to 0.4 days), so 0.2 is the careful choice that still shows views within a minute.
- Video pay in 40 days: £2.16Qa to £2.57Qa (before £2.12Qa to £2.39Qa), 7 to 8% of everything earned.
## 1.8 play-test fixes: the channel (robot before and after)

What the 1.8 play-testers found in the channel and what changed (`Data.VID_*`; the channel sections of `game_state.gd`; Camera and Studio pages).

- **Calm cost nothing (pt2 1).** 1.7.0 had the same Calm (games at 60% speed, windows 40% wider) with no cost, so a careful player gained about 10 points a round and a careless one 15 to 25, and Calm takes fed the Quick record average (about 88 after 20 Calm takes). Calm stays (an accessibility choice), but a round played on Calm now counts `VID_CALM_SHARE` 0.85 of its score (`Game.calm_score`), for the take, the webcam, the Quick record average and a take kept on quit alike; the Camera's switch says "A Calm round counts 85% of its score". Measured with the mini-game test's simulated players (`minigames_test`, which now checks it for every game): a careful human averages 86 to 90 without Calm and 93 to 99 on Calm, which counts as 79 to 84, so never more than without. A careless player still gains a little (about 54 without, about 68 counted on Calm): Calm still helps the players it is for.
- **Promotions never paid (pt2 2, pt3 F).** Ad pay was half the price x luck, then cut by the share limit (1 to 5% of the price late on), and it counted in the share limit, so a promotion also cut the next upload's pay. The owner: "fine if the boost pays for itself over time". Now ad pay is `VID_PROMO_PAY` 1.0 of the price x luck: over its day it brings back 30% to 240% of the price, about all of it on average (57% of promotions bring back less, the lucky ones over twice), and the subscribers it brings are the gain. Since it is the player's own price coming back, it is outside the share limit both ways (never cut by it, never cutting the next upload). Subscribers carry almost no cash of their own (a video's pay is fixed by income, not views; subscribers only move the small log factor, deals and merch), so the payback has to be the ad pay. The price floor grows with the size (£5K, £15K, £40K), so Small < Medium < Big on a small income. Not a money printer: at most three a day of paid time, once a video; the stress test's three Big a day pay back 103% of their price (checked at most 130%). **The stress test had never promoted** (`_videos_batch` didn't install Studio); it now does, and measures the 40% limit on every video money but the promotions' own ad pay: 31 to 35%, as before.
- **Viral hints (pt2 3).** The title and thumbnail parts of the viral chance (and the upload screen's fit hints) now credit a choice when no other title (thumbnail) gets more views with the thumbnail (title) picked, the suited pair counted (`Game.title_best`, `thumb_best`). The best pick always earns both, and "could fit better" means another choice alone gets more views. The keen robot picks the best pair, so its viral chance rises (seed 1: 8.86% to 9.41% on average, 20 to 21 hits in 287).
- **The editor (pt3 E).** Letting an editor go mid-edit let the edit finish unpaid (at full PC speed), and hire then let go at once won the goal for nothing. An editor who leaves (let go, swapped, or no cash for the wage) now stops their edit and the recording goes back to Video Editor as it was (a swap hands it to the new editor at their quality), and the goal is "An editor finishes an edit" (`hired` counts editors' finished edits; no new saved field).
- No money: the Camera saves nothing when a take is left before its first round ends (pt6 2; the next take plays the same game); play days in the wording (pt2 4); notes and "to go" (pt1 8, pt6 4).

**Robot (40 days).** The plain robot (no videos) plays byte for byte as before on seeds 1, 2 and 3 (90% on days 21.3, 20.9 and 20.3). Keen creator (`SIM_VIDEOS=1`), 90% day:

| Keen creator, seed | 1 | 2 | 3 | 4 | 5 | 6 | Mean |
|---|---|---|---|---|---|---|---|
| Before | 20.3 | 19.8 | 19.9 | 20.3 | 20.5 | 20.5 | 20.22 |
| After | 19.8 | 20.8 | 19.9 | 21.5 | 20.8 | 20.8 | 20.60 |

Other milestones, keen, seeds 1 / 2 / 3, before then after: 25% 7.8 / 9.3 / 8.5 to 8.3 / 7.5 / 6.9; 50% 11.5 / 11.5 / 10.9 to 11.8 / 11.8 / 10.9; 75% 17.5 / 16.5 / 16.9 to 17.3 / 17.5 / 17.3; £10B 12.94 / 12.34 / 12.34 to 12.75 / 13.52 / 12.52. Later by 0.38 days on the mean of six; seed 1 is 0.5 sooner, within the robot's seed noise (one visit is 0.3 to 0.4 days). Video pay in 40 days, seed 1: £2.53Qa to £3.25Qa, the difference mostly promotions' ad pay returning their price (spent £623T to £649T).

## 1.8: calmer crypto moods (owner's call)

Fair coins stay (no free money), but the moods swing less, so a coin held alone drifts down about half as fast. `Data.MOODS`: the lifts are halved (Bull run 0.3 to 0.15, Crash -0.35 to -0.175) and every mood swings about 15% less (Calm 0.65 to 0.55, Bull run 0.8 to 0.7, Crash 1.0 to 0.85, Frenzy 1.4 to 1.2). `hours` and `weight` are unchanged, so the mood shares and the random draws are as before (24 seeds x 180 days: Calm 54%, Bull run 31%, Crash 9%, Frenzy 7%, before and after).

How fast a coin held alone falls, before and after (the mean daily log move over 24 seeds x 180 days of 15-minute steps, as a typical path; one script, the same seeds both times):

| Coin | Per day | 60 days | 90 days | 180 days |
|---|---|---|---|---|
| Bitcoin, 1.7 | -0.62% | x0.69 | x0.57 | x0.33 |
| Bitcoin, 1.8 | -0.38% | x0.79 | x0.71 | x0.50 |
| Cardano (middling), 1.7 | -2.7% | x0.20 | x0.09 | x0.008 |
| Cardano (middling), 1.8 | -1.5% | x0.41 | x0.26 | x0.07 |

(This script's 1.7 figures differ from the 16-seed table above, which used another 60-day measure; both rows here come from the same script.)

- **"About N% a day":** the root mean square of each coin's 24-hour moves against `coin_day_swing` averaged 0.86 on 1.7 and 0.67 after the change (13 coins, 24 seeds x 180 days). `COIN_SWING_X` is now 9.2 (13.7 x 0.67), so the label is the move seen (mean ratio 1.00). The risk words scale with it (`InvestPage.RISK_LOW_X`, `RISK_MID_X`: 17.5% and 29% at 13.7), so every coin keeps its word.
- **Video trends:** calmer coins rarely move the old fear and greed number 45 from 50 (1.3% of hours, was 8.1% on the same script), so `VID_TREND_MOOD` is now 30: 10% of hours.
- `market_test` after: the daily-rebalanced spread -0.32% a day against cash (limit +0.3%); a coin held alone keeps x0.09 over 60 days at worst (Shiba Inu, was x0.06) and Bitcoin x0.77 (was x0.64), so the guards are now x0.07 and x0.65; every mood bot within luck (Bull run follower -0.37% a day held against -0.27% holding always). With the end move switched off (the tilt never given back) the test still fails 4 checks (the Bull run follower +8.95% a day held, limit +5%), so it still sees a real edge.
- Robot, seeds 1 / 2 / 3, 40 days, before and after: 90% on day 20.9 / 20.9 / 20.8 both; 75% 18.5 / 17.3 / 17.5 both; £10B 13.3 / 12.9 / 12.9 both (other lines move by a hair: the robot holds a few coins).
## 1.8: cheaper mining power (robot before and after)

The owner: "remove the power cost or make it really low". Power now takes 5% of what you mine at the base power supply (was 20%), then 3.5%, 2% and 1% with its levels (`Data.POWER_SHARE`, was 15%, 10%, 5%). It still comes off before the cap, so at the cap it changes nothing. So that the power supply stays worth buying, each level also lifts the mining cap 2 points (`Data.PSU_CAP_STEP`, through `mine_cap()`, so `part_gain("psu")` and My Computer's line "+£X/h mining · cap +2 points · power 3%" are the real change) and it is priced from 6 hours of mining (was 10; at 10 hours a level paid back in about 650 hours). Crypto Miner's power line is `mine_power_cost_h()`, the same 5%.

Cheaper power made mining pay about 18% more over a 40-day run (the robot's mined total £1.33Qa to £1.58Qa on seed 1), mostly late, from the power supply's cap. As the plan asks, the cap balances it, not the power cost: `MINE_CAP` 25% to 23% of company income (mined total then about 11% over the old one).

Thorough robot, 40 days, means of the milestone days (seeds 1 to 6 plain, 1 to 3 the keen creator, `SIM_VIDEOS=1`):

| Robot | 25% | 50% | £10B | 75% | All companies | 90% |
|---|---|---|---|---|---|---|
| Plain, before | 7.42 | 11.58 | 12.75 | 17.55 | 19.35 | 20.70 |
| Plain, power 5%, cap 25% | 7.12 | 11.18 | 12.67 | 17.28 | 19.00 | 20.67 |
| Plain, power 5%, cap 23% (kept) | 6.88 | 11.07 | 12.83 | 17.40 | 19.20 | 20.83 |
| Keen creator, before | 7.37 | 11.47 | 13.17 | 17.27 | 18.63 | 20.53 |
| Keen creator, kept | 7.63 | 11.60 | 12.87 | 17.03 | 18.70 | 20.33 |

90% by seed, before then after: plain 20.9 / 20.9 / 20.8 / 20.3 / 20.5 / 20.8 to 21.3 / 20.9 / 20.3 / 20.3 / 20.9 / 21.3; keen creator 20.8 / 20.3 / 20.5 to 20.8 / 20.3 / 19.9. Over all nine runs the 90% day is 20.64 before and 20.66 after: the same. Single seeds move up to half a day either way (seed noise, as in "1.7 step 1"); keen seed 3 is 0.6 days sooner, plain seeds 1 and 6 half a day later. Greedy miner (`SIM_GREEDY=1`), 90% before then after: seed 1 20.9 to 20.5, seed 2 22.3 to 22.3. On seed 1 it now reaches 90% 0.8 days before the normal robot (21.3), which the guard rail says it must not; before the change it was level (20.9 and 20.9). Cheaper power pays a miner-first player most; the cap cut to 23% softens it. Owner's call whether to cut the cap further. 25% and 50% are a little sooner on the plain mean (the 50% mark is lumpy: it moves in steps of a few tenths), still inside their target ranges.

## 1.8: the Bot Trader (in Stocks)

The owner: a bot you deposit money into that trades shares for you, with upgrades that make it better, "balanced so it doesn't just lose all their money or make them TONS of money", better bots dearer. Rules: `game_state.gd` "the Bot Trader"; numbers: `Data.BOT*`; test: `tests/bot_test.gd` (lane `a`; `-- long` for the table below).

**How it earns.** Its own book of real shares (never your `shares`: no dividends, hold days or sector bonus), bought at the price and sold at the price less the usual 0.5% spread; its balance is what selling everything pays now (so a withdrawal pays the balance shown, and net worth and a rebirth's points are the same in or out). Its average comes from two things only: the share market's own drift on the part in shares (measured: about 1.3% a day for the calm sectors, 1.7% for all; `BOT_STRATS` `mkt`), and one engineered term, its **edge** (`BOTS` `edge` plus Research), a share a day of what it holds, paid on paid time only (play, and time away up to the away cap) and only inside its size limit. With the edge taken off, a bot earns the market and no more (the "no edge" line). Ups and downs are the real prices, every market step. It picks names with its own seeded random numbers (never news, never the shared numbers, so the robot's market is untouched and a restart can't re-roll a pick).

| Bot | Price (fixed since 1.12.x; was hours of base income, at least a floor) | Edge a day | Names | Trades every |
|---|---|---|---|---|
| Starter | £1M (was 1 h, £25K) | 0.2% | 5 | 6 h |
| Pro | £1B (was 6 h, £2M) | 0.5% | 6 | 8 h |
| Elite | £1T (was 24 h, £1B) | 0.8% | 8 | 12 h |
| Quant | £100T (was 80 h, £1T) | 1.1% | 10 | 12 h |

Upgrades cost a fixed price a level too (docs/PRICES.md). The size limit still grows with base income: it is how much the bot may manage, not a price.

Strategy (bought in order, then switched freely; from the next trade): Careful 40% in shares, 2 more names, Food, Finance, Industry and Retail only; Balanced 60%; Bold 85%, 1 more name (with fewer names a Starter on Bold fired its net so often it averaged less than Balanced). Upgrades (price x growth per level): Strategy 2 h (£50K) x4, Safety net 2 h (£50K) x3: a day may lose 10%, 8%, 6%, 4%; Research 4 h (£100K) x4: +0.25% edge a level; Size 3 h (£75K) x4: it manages 12, 24, 48 or 96 hours of base income (at least £50K). Deposits stop at the limit; over it (by gains) the rest waits as cash, earning nothing. No deposits while you owe (borrow or save, never both).

**Safety net.** A trading day is 24 hours of paid time. After every market step (live, and each step while the market catches up after time away) a bot whose balance is more than the net under the day's start (deposits and withdrawals counted) sells everything at that step's prices and pauses until the next trading day. A real sale, never a clipped loss, so it can't be a free option: it lowers the average a little ("net 3" below).

**Measured** (`bot_test -- long`: 12 seeds x 90 days, 5-minute market steps, all time paid, the size limit far away), a day as a share of the balance:

| Bot | Shown | Mean | Median | Worst day | Worst week | Losing days | Losing weeks | Nets fired |
|---|---|---|---|---|---|---|---|---|
| Starter Careful | 0.49% | 0.61% | 0.55% | -6.2% | -12.0% | 40% | 24% | 0 |
| Starter Balanced | 0.90% | 0.88% | 0.90% | -10.6% | -24.2% | 41% | 30% | 7 |
| Starter Bold | 1.33% | 1.22% | 0.88% | -11.7% | -25.4% | 43% | 26% | 28 |
| Pro Balanced | 1.17% | 1.14% | 0.89% | -10.6% | -19.1% | 41% | 26% | 2 |
| Pro Bold | 1.69% | 1.80% | 1.57% | -11.4% | -20.8% | 39% | 22% | 20 |
| Elite Balanced | 1.42% | 1.45% | 1.47% | -10.4% | -7.8% | 32% | 11% | 1 |
| Elite Bold | 2.03% | 2.04% | 1.92% | -11.1% | -22.5% | 34% | 13% | 4 |
| Quant Careful | 0.93% | 1.03% | 1.01% | -5.0% | -6.0% | 28% | 7% | 0 |
| Quant Balanced | 1.62% | 1.56% | 1.60% | -8.7% | -12.5% | 31% | 10% | 0 |
| Quant Bold | 2.30% | 2.20% | 2.14% | -10.8% | -10.7% | 31% | 11% | 2 |
| Quant Bold, Research 3 | 2.94% | 2.94% | 2.91% | -10.5% | -5.6% | 25% | 6% | 2 |
| Quant Bold R3, no edge | 1.37% | 1.34% | 1.31% | -10.5% | -22.6% | 38% | 21% | 1 |
| Quant Bold R3, net level 3 | 2.94% | 2.61% | 2.80% | -6.4% | -15.2% | 27% | 10% | 156 |

Every bot and strategy (24 in all, Research 0 and 3) is within 0.25 points or a fifth of the average it shows (the long run's limit; the CI run, 4 seeds x 30 days, within 1.2 points), and for every bot Careful < Balanced < Bold. The shown average is a day of paid time: a player whose bot sits past the away cap gets less. The worst day is at most the net plus a news jump inside one step. No bot fell under 40% of what went in. Shares here swing a lot (one name 12% to 20% a day), so a bot with few names on Bold is the wild one: the Starter on Bold loses a quarter of its weeks, and its worst week was -25%.

**Against the bank and companies.** Per pound the bank pays more (0.8% an hour, 19% a day) but only up to its full-rate line (12.5 h of base income); past it, savings earn nothing, and that is the money the bot is for: every bot gains on average. At the cap the best bot (Quant, Bold, Research 3, Size 3) aims for 2.9% a day on 96 h of base income, 11.7% of base income an hour, a little over full savings (10%). Companies pay far more: the robot's best company buy pays back in 5 to 90 hours (27% to 480% a day), against a bot's 0.5% to 3%. The test checks every bot stays under a third of 25% a day.

**Cheat-finder** (all in `bot_test`): twenty deposit and withdraw loops lose the spread (£2K on £50K), never gain; a strategy switched back and forth trades nothing until its next trade; a backup made before a deposit or withdrawal can't be restored (`_guard_trade`, also when the net fires); three days away pay 8 hours of edge (the away cap), a clock set back pays and trades nothing; a restart replays the same picks (seeded by its record and step count); a rebirth pays the balance back first with the same net worth and points, then the bot resets; buying Research or Size before a long absence only counts for the capped hours. Found and fixed: the market's own drift (1.3% to 1.7% a day, the "no edge" line) ran for the whole time away, so a week away or a clock set a week forward added about 10% to a Bold bot. Now, when time away passes the away cap, the bot sells everything at that moment's prices and waits in cash (`_bot_park_at`, set by `apply_offline`; "Waited in cash past your away time" in its trades), earns its edge for the paid hours on what it held, and buys again at its first paid moment. A once-a-day player pays the spread on that once a day.

**Robot.** The thorough robot uses the bot as a sensible player would (`_bot_start` and `_bot_end`, `SIM_SKIP=bot` turns it off, `SIM_BOT_LOG=1` prints why each visit): money goes in only when no company buy pays back as fast as the bot would and only what the bank's full rate can't take, then the bot and its upgrades once each costs under 2% of cash; money comes out at the start of a visit as soon as a company buy beats it. In 40 days that never happens (companies always pay faster, the robot holds a loan most visits, and late on its cash is under the bank's line), so seeds 1, 2 and 3, plain and keen creator, play byte for byte as the power change alone (90%: 21.3 / 20.9 / 20.3 and 20.8 / 20.3 / 19.9; against the 1.7 tree seed 3 is 0.5 days sooner plain and 0.6 keen, seeds 1 and 6 later, see "1.8: cheaper mining power").
Over 60 days (seed 1) it does: once nothing is left to buy (after day 25) it buys the Starter and deposits five times; the bot holds £387T at the end, £9.9T up, no net fired. 90% is unchanged (21.3).


## 1.9 C1: one thing at a time (robot before and after)

Day 1 was too much: every system was open from the first tap. Now they open in order (`Data.UNLOCKS`, see ARCHITECTURE.md "Unlocks"): the PC with the first company (as before: the robot's own copy of that rule is gone, `Game.can_buy_pc()` has it), Goals, the calendar and the season with the third company, the Bank at £50K net worth, Property at £5M; shares, Pip, crypto and mining with their PC apps (as before). Before Goals open, goals, season points and the calendar's box don't count (they count from then on; the day's box fills the moment Goals open, as it does after the guide). Before the Bank opens there are no deposits, loans, fixed terms or Auto deposit; before Property, no property. Spend smart and the next step skip what is shut. The rescue rule (no buy for 30 minutes of play: the next one opens) never fires for the robot, which buys every visit. Once open, always open (a rebirth keeps them); saves from before v39 open everything.

The robot obeys the same gates through the Game calls (and waits for Property in its own property loops, `g.unlock_open("property")`, checked in smoke `_c1`). It opens them on seed 1 at: PC 0.3, Goals 0.8, Bank 0.9, Property 3.8 (first property 4.5, as before). Seeds 1 / 2 / 3, 40 days (before, then after):

| | Before | After |
|---|---|---|
| Three companies (seed 1) | 0.5 | 0.8 |
| Net worth £100K (seed 1) | 1.3 | 1.5 |
| £10B | 12.9 / 13.5 / 13.5 | 13.5 / 13.3 / 13.5 |
| 90% | 20.8 / 21.5 / 21.5 | 21.9 / 21.3 / 21.8 |
| Keen creator (`SIM_VIDEOS=1`): £10B | 13.3 / 13.3 / 13.3 | 12.9 / 13.3 / 13.3 |
| Keen creator: 90% | 20.5 / 20.8 / 20.9 | 20.5 / 20.9 / 21.3 |
| Greedy miner (`SIM_GREEDY=1`): £10B | 14.9 / 14.9 / 14.3 | 14.3 / 14.8 / 14.3 |
| Greedy miner: 90% | 22.3 / 22.5 / 21.9 | 21.5 / 22.5 / 21.9 |
| Rate rebirth robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 150 days): whole tree | 86.8 / 76.8 / 103.5 | 126.5 / 137.5 / 86.5 |
| Rate rebirth robot: first rebirth | 20.8 (+480) / 44.3 (+13,219) / 14.5 (+121) | 21.3 (+593) / 21.8 (+740) / 20.8 (+892) |

Seeds 4 to 7 (paired runs for the means, 40 days, £10B day then 90% day, before then after): normal 13.34 / 13.34 / 13.34 / 12.94 then 20.9 / 20.8 / 20.8 / 21.3, after 12.94 / 13.52 / 13.52 / 13.52 then 21.3 / 20.9 / 21.3 / 21.3; keen creator 13.52 / 13.52 / 13.94 / 13.52 then 20.8 / 20.5 / 21.5 / 20.9, after 13.34 / 12.52 / 13.34 / 12.94 then 21.3 / **19.9** / **19.9** / 20.5; greedy miner 13.94 / 14.52 / 14.75 / 14.34 then 21.5 / 22.5 / 21.9 / 21.9, after 14.34 / 14.34 / 14.52 / 14.34 then 22.3 / 22.5 / 22.5 / 22.3.

Means over the 7 seeds, before then after: normal £10B 13.27 then 13.40, 90% 21.09 then 21.40 (later); greedy miner £10B 14.52 then 14.42, 90% 22.07 then 22.21 (about the same); **keen creator £10B 13.49 then 13.09, 90% 20.84 then 20.61 (earlier; seeds 5 and 6 reach 90% at 19.9, before the 20.5 floor)**. Day 1 is slower everywhere (the third company comes 0.3 days later: goals pay nothing before it), and the marks up to £1B match within a visit. The keen creator's gain comes later and comes from the Bank gate: the runs repeat to the day, a copy that opens Bank, Property and Goals at the start gives the before numbers exactly, and opening only the Bank gives them back too (seeds 4 to 7: £10B 13.52 / 13.52 / 13.34 / 13.75), while opening only Property or only Goals leaves the gain. With the Bank shut for its first 1.3 days the robot's loan cycle starts later and on a bigger limit (seed 5: the same 15 loans, worth £1.19Qa after against £698T before). Not settled in C1: the unlock table fixes the Bank at £50K.

The rate rebirth robot falls into its known trap more often (seeds 1 and 2 after, seed 3 before): its rule rebirths as soon as points per day of the run drop 8% below their best, and a big buy (a merger) late in run 1 dips net worth by that much. A short first run gives a few hundred points, the next runs are slow and short too, and the tree waits until one run happens to go long (after: 126.5 and 137.5 days). Measured with the robot's rate log, seed 2 after: at day 21.75 net worth fell from £4.24T to £2.53T and the rate from 38.4 to 34.0 (89%); before, the same kind of dip on day 20.75 stopped at 92.4%, just above the line. It is the robot's rule, not the unlocks (everything is open from run 2 on), and slower; C2 retunes the first rebirth (day 9 to 10) and should look at this rule. The check week (`pacing_sim -- check`, seed 1234) now buys its first shares (from spare cash) about 15 minutes before the week ends, before any dividend hour (measured: no shares at any visit start, £0 dividends paid), so its reinvest check asks for reinvested dividends only when some were paid.

## 1.9 C2: a first rebirth that feels worth it (robot before and after)

Owner's targets: the first rebirth opens and feels right at about day 9 to 10, the second run takes about 7 to 9 days, the whole tree 60 to 90 days, and waiting longer still gives more points.

- **Opens at £1B added** (`REBIRTH_MIN`, was £10B, about day 13). The curve is anchored at `RBP_REF` (£10B) as before, so the same money gives the same points (smoke `_c2` checks eight amounts from £10B to £6.7Sx against the old formula): £1B gives 51, £10B 110, £10T 1,100. Saves keep their points and tree (no save change). The robot's rebirth opens on day 9.75 / 9.94 / 9.75 (seeds 1 / 2 / 3).
- **Forecast** on the Rebirth page (`Game.rebirth_forecast()`, the numbers paid): "Now: 110 points. At £1T: 510 points (+364%)." The later net worth is the power of ten nearest a hundred times what the run added.
- **Good time** (`Game.rebirth_good_time()`): for the first two rebirths (they pay a bonus, see below; before it, while under 100 points had been earned in all), as soon as a rebirth opens (each early rebirth opens three companies and buys the start cash); after that, at the prestige optimum: once the run's marginal points per day (gained over the last paid day) fall to or below its average points per day so far (`rebirth_rate_trend()`, marginal over average, at most 1), on the run's best net worth so far (from the net worth history). That is the same point as "points per day of the run no higher than a day ago" (T(P - P_ago) <= P), and the robot's runs came out identical to the day. Days are paid days: a gap between visits counts up to the away cap, so a day off can't make waiting look worthless. A dip from a big buy can't set it off (the best net worth counts), and a run under two paid days never shows it.
- **Gift:** every rebirth starts the run with Shop, Food trucks and Taxi open (one unit each, nothing paid, last run's names; `REBIRTH_GIFT`). Their value goes into `run_start_cash`, so they give no points. The start cash node (`start_g`, 20 points) fits a first rebirth's 51 with room to spare; the robot buys start nodes first among equal prices.
- **The rate trap fixed:** the robot's `rate` rule is now the game's Good time (no copy). The old rule (points per day 8% under the best visit) is `SIM_REBIRTH=old`; `SIM_REBIRTH=sched SIM_SCHED=open,open,peak` sets each run's stop for sweeps. The robot prints `FIRST_REBIRTH`, `SECOND_RUN`, `TREE` and `EMPTY_REBIRTH` (none in any run below).

Rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 150 days), seeds 1 / 2 / 3:

| | Before (C1) | After (C2) |
|---|---|---|
| First rebirth | 21.3 (+593) / 21.8 (+740) / 20.8 (+892) | 9.75 (+51) / 9.94 (+54) / 9.75 (+54) |
| Second run (days) | 12.4 / 8.6 / 8.6 | 9.0 / 8.8 / 8.8 |
| Third run (days) | 8.6 / 10.4 / 25.4 | 31.8 / 32.0 / 32.2 (about +11,600 each) |
| Whole tree | 126.5 / 137.5 / 86.5 | 82.5 / 83.3 / 82.5 |
| Rebirths to the whole tree | 15 / 18 / 9 | 9 / 9 / 9 |

Seed 3 is not repeatable on this machine, before or after C2: its run 1 takes one of two paths from day 3 (£2.49M or £2.59M net worth), so its numbers move by about a day between identical runs (whole tree 82.5 or 83.5). Seeds 4 to 7 after: first rebirth 9.75 / 9.94 / 9.94 / 9.75, second run 9.0 / 8.8 / 9.0 / 9.0 days, whole tree 81.5 / 83.5 / 83.5 / 82.5 (9 rebirths each). Next step's "Rebirth now" also waits for Good time.

Normal, keen creator and greedy miner robots never rebirth, so their runs are the same to the byte (seed 1 diffed for all three; only the new "OPENED" line is added): the 7-seed means stay normal 90% 21.40, greedy 22.21, keen creator 20.61 (its seeds 5 and 6 at 19.9, under the 20.5 floor, as after C1: not changed here).

What the sweep found (`SIM_SCHED`, seeds 1 / 2 / 3, whole tree day):

| Each run's stop | First rebirth | Second run | Whole tree |
|---|---|---|---|
| Points per day of the run no higher than a day ago (best net worth), every run | 33.8 to 35.8 (+11,300) | 10.6 to 10.8 | 69.3 / 66.5 / 67.3 |
| At open, then that rule | 9.75 to 9.94 | 32.8 to 33.8 | 77.3 / 76.3 / 73.5 |
| At open twice, then that rule (what Good time does) | 9.75 to 9.94 | 8.8 to 9.0 | 83.8 / 84.5 / 81.5 |
| "Waiting a day adds under a fifth to points per day", every run | 9.75 to 9.94 | 8.8 to 9.0 | 135.8, then over 150 twice |
| "Points grew under a fifth over the last day" (best net worth), every run | 11.3 to 11.5 | 10.2 to 10.8 | 85.3 / 131.3 / 120.3 |
| At open twice, then every run 10 days (seeds 1 / 2 / 4) | 9.75 to 9.94 | 8.8 to 9.0 | not by day 150 (614 / 613 / 597 of 669 nodes); seed 1's runs 3 to 15 give +84, +93, +110, +153, +226, +348, +585, +838, +3,071, +10,215, +17,673, +24,220, +24,368 |

Why not "a fifth more per day": net worth grows about x1.9 a day for most of a run (run 1 days 8 to 19, and later runs alike), which is about 24% more points a day under the cube root. Any rule that compares a day's growth with a fifth either fires as soon as a rebirth opens in every run (runs of about 8 days for about 55 points each, the old `asap` trap) or swings with each visit's buys. Points come from long runs (one 33-day run gives about 11,500, eight 8-day runs about 450), so the early rebirths cost the tree about 15 days against the best rule alone, which is the price of the owner's day 9 to 10. The third run (about 32 days, to the soft cap) is the long one: with about 105 points the tree barely speeds it, and capping runs at 10 days leaves the tree unfinished by day 150, so a shorter third run with a 60 to 90 day tree needs the early rebirths to be worth more (an economy change). What a first rebirth gives is small: run 2 is about 1 day quicker than run 1 to £1B. A bigger first-rebirth reward would be an economy change (the owner's call).

### C2 follow-up: bigger early rebirths (owner's choice)

With C2 the third run took about 32 days: the first two rebirths gave about 51 points each, and 20 nodes barely speed a run. The tree's first 200 nodes cost about 8,800 points, and a run with about 220 nodes reaches the soft cap in about 10 days, so the third run needs that much tree first.

- **Bonus** (`Data.REBIRTH_BONUS`, by the rebirth count, no saved field): the first rebirth pays x4 (the extra at most 600, so months of waiting can't turn it into the tree), the second +10,000 points. `Game.rebirth_pending()` includes it, so every number shown is the number paid; the Rebirth page adds "First rebirths bonus: +N points." Good time shows as soon as each of them opens.
- **Soft cap 1,000 to 400** (base points, `RBP_SOFT_CAP`; past £640T added instead of £10Qa): with the bonus alone the tree took about 47 days. The same money gives the same points up to £640T (smoke `_c2`); spent points come from today's prices, so lowering points, not raising prices, keeps every save's free points. No save change.
- Tried on the way (seeds 1 / 2): x4 on both (run 3 28.8 / 29.4 days, tree 75.8); +5,000 on both (run 2 3.6 / 3.4 days, tree 47.8 / 45.5); x4 then +10,000 with cap 600 (tree 58.8 / 59.8).

Rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 150 days), seeds 1 / 2:

| | C2 | C2 bonus |
|---|---|---|
| First rebirth | 9.75 (+51) / 9.94 (+54) | 9.75 (+204) / 9.94 (+216) |
| Second run (days) | 9.0 / 8.8 | 8.0 / 8.0 (+10,052 / +10,054) |
| Third run (days) | 31.8 / 32.0 | 10.0 / 9.8 (+8,064 / +7,931) |
| Later runs (days) | 4 to 11 | 2.0 to 5.0 (about +8,000, the last ones +11,600) |
| Whole tree | 82.5 / 83.3 (9 rebirths) | 64.8 / 65.8 (15 / 16 rebirths, none bought no node) |

Normal, keen creator and greedy miner robots never rebirth, so they are unchanged.

## Landfall (1.11): match pay, daily bonuses and the x2 (robot before and after)

**The match itself (engine, `scripts/pc/landfall/`).** Measured with `tests/landfall_bots.gd` (300 seeded matches a row, seeds 1000 and 5000; win %): casual Easy 80 to 83, Normal 51 to 52, Hard 27 to 31; skilled (sends only over half full) Easy 95 to 97, Normal 79 to 83, Hard 49 to 51; eager (taps whenever it can) Easy 63 to 64 and never knocked out; cautious top 2 on Easy 100%. No match is decided in the first minute, no stalemates, about 0.1 s a match. Troops grow fastest about half full. The levers (`LfSim.DIFF`): `hold` (Normal and Hard rivals wait until their store is 55% or 70% full), `floor` (the bottom of the player's growth curve: Easy 0.15, Normal 0.3, Hard 0.5, so a casual player is not crushed on Hard while rivals hold), `mercy` (Easy rivals leave a player under 15% full alone, so a new player who taps a lot still wins), think time, slips and the Hard gang-up on the leader. Rivals go a little easy on the player on every difficulty; without it a casual player won about 1% on Normal.

**1.11.x, more like a territory .io game (PLAN_LANDFALL.md).** Fronts take the most surrounded cells first; retreat loses a quarter; gold from land buys Camps (+40 room) and Forts (land within 2 steps costs 2.5x and is taken at half speed), each kind doubling in price (Camp 150, Fort 200 at first); truces 90 s, offers 15 s, a breaker marked 30 s and distrusted 120 s; the Archipelago (52 x 44, islets by boat only, 5 to 7 rivals, 10 minutes; Hard rivals grow at full speed there, `DIFF_LARGE`). The small island's map and starts are byte for byte as before. Pay is unchanged, and the robot's own win odds (Easy 80%, Normal 50%, Hard 25%) still match the casual player, so the robot was not re-run. `landfall_bots.gd -- --n=300 --size=small,large` (seeds from 1000), win % / end:

| Map | Easy casual | Easy skilled | Normal casual | Normal skilled | Hard casual | Hard skilled |
|---|---|---|---|---|---|---|
| Island | 78 / 276 s | 94 / 243 s | 59 / 302 s | 74 / 302 s | 26 / 323 s | 55 / 330 s |
| Archipelago | 69 / 466 s | 93 / 392 s | 59 / 503 s | 83 / 477 s | 18 / 474 s | 52 / 533 s |

**The plain tapper (round 8).** A simulated player who leaves the troop bar at 30%, taps open land first, then the weakest neighbour. 200 matches a row (seeds from 9000), win %:

| A tap every | Island Easy | Island Normal | Island Hard | Archipelago Easy | Archipelago Normal | Archipelago Hard |
|---|---|---|---|---|---|---|
| 1 s | 52 | 1 | 0 | 18 | 0 | 0 |
| 2 s | 94 | 2 | 0 | 77 | 0 | 0 |
| 3 s | 100 | 5 | 0 | 100 | 1 | 0 |
| 5 s | 84 | 24 | 7 | 98 | 8 | 1 |
| 8 s | 84 | 60 | 30 | 56 | 48 | 14 |
| 12 s | 86 | 51 | 24 | 72 | 31 | 10 |

The same tapper, a tap every 3 s, but only when the store is at least this full:

| Waits for | Island Easy | Island Normal | Island Hard | Archipelago Easy | Archipelago Normal | Archipelago Hard |
|---|---|---|---|---|---|---|
| never waits | 100 | 5 | 0 | 100 | 1 | 0 |
| 25% full | 65 | 38 | 13 | 40 | 26 | 7 |
| 40% full | 88 | 64 | 28 | 76 | 55 | 18 |
| 50% full | 92 | 63 | 37 | 84 | 54 | 26 |

Easy forgives constant tapping (probably `mercy`; not measured with it off), Normal does not. No difficulty was changed: the game now says to wait. A tap from under 40% full, or one that leaves under 25%, says "Wait until half full: troops grow fastest" (the first such tap of a match, then one in five), and a player's first Normal match opens with the half full tip (`counters.lf_half`), and the bar under your troop count has a mark at half.

No match ends in the first minute and none stalls; eager (sends whenever it can) wins Easy about 50% on the island and 30% on the Archipelago, never knocked out. About 0.1 s a small match and 0.25 s a large one, headless.

Landfall is a land-grab strategy app on the PC (PLAN_1.11.md). Its money, all in `Data.LF_*`, rules in `game_state.gd` ("Landfall (1.11)"):

- **Match pay** is minutes of reward income (`Game.lf_income()`: `reward_income()`, plain company income plus rent with no short boosts, at least `LF_MIN_INCOME_H` £1,000 an hour, as the wheel). `LF_PAY_MIN` by place (1st, 2nd, 3rd, lower): Easy 8 / 4 / 2 / 1, Normal 16 / 8 / 4 / 2, Hard 30 / 15 / 7.5 / 3; knocked out pays nothing. The first `LF_FULL_PER_DAY` (3) matches started each day pay in full, then `LF_LATE_SHARE` (10%) up to `LF_PAID_PER_DAY` (8), then nothing (practice). The play test found a skilled player wins most Hard matches, so endless later matches at 20% gave about 0.8 minutes of income for each minute played; now at most 3 x 30 + 5 x 3 = 105 minutes a day on Hard (plus the bonus). The robot plays 3 or fewer a day, so its numbers are unchanged. A start counts, so quitting and starting again uses a full-pay match. A finish sooner than `LF_MIN_S` (45 s) after the start is refused.
- **Daily bonus:** the first win of the day on each difficulty pays `LF_BONUS_MIN` once: Easy 5, Normal 10, Hard 20 minutes (halved from the brief's 10 / 20 / 40 after the robot, below).
- **x2 for 10 minutes:** the first win of the day on any difficulty earns it (`LF_BOOST_MULT` 2, `LF_BOOST_S` 600), kept until used or the day ends, started with a button, never twice at once. It doubles companies and rent in income per hour (so the Earn figure shows it; dividends still come on the hour, unchanged), taps and auto clicker taps. Time away pays it only for the seconds it ran (`apply_offline`). Since "boosts add up" it adds to the business x2 (companies x4) and to the tap boost, Frenzy and the combo (x2 + x3 = x5 a tap). At first it was not on top of them: multiplying (x4 companies, x6 taps) put 90% 1.6 days sooner on the mean of three seeds (19.77 against 21.33 for the same robot without Landfall).
- Rewards, caps, loans, deals, golden suns and earn goals never see the x2 (`base_income`, `reward_income`, `_ip_plain`), so it can't size its own pay.
- A backup code can't bring a claim back: a finish and the x2's start mark the restore guard (as the wheel), and a rebirth keeps `lf`, so the day's bonuses and x2 stay used.

**The robot** (`pacing_sim.gd`, on by default; `SIM_LF=0` or `SIM_SKIP=landfall` turns it off) buys Landfall once it costs under half the cash, then in its second visit plays each difficulty it has reached once a day: Easy, Normal after 5 Easy wins, Hard after 8 Normal wins (so 1 to 3 matches, always full pay). Wins are drawn from its own seeded numbers (Easy 80%, Normal 50%, Hard 25%; a lost match a place, or out 5 / 15 / 25%), and pay is the real `lf_start` and `lf_finish` with its clock moved by each match (3 to 6 minutes). The visit grows by the matches, but by default that time earns nothing else (deals, suns, the auto clicker and taps keep the visit's usual seconds), so only Landfall's own money is measured; `SIM_LF_EXT=1` counts it as play too. It starts the x2 at the start of its third (longest) visit. The `check` week checks every match was paid as quoted, counted by the game, and that the x2 was earned and used; the robot calls the same Game methods as the app (`_check_habits`). Smoke (`_lf111`) checks one long `advance()` pays what the game's short ticks pay across the x2's end.

Robot, 40 days, without Landfall (`SIM_LF=0`; it plays byte for byte as the robot before, apart from the robot's own small run-to-run wobble) and with it (final numbers):

| 90% complete, seed | 1 | 2 | 3 | 4 | 5 | 6 | Mean |
|---|---|---|---|---|---|---|---|
| Without Landfall | 21.8 | 20.9 | 21.3 | 20.8 | 20.5 | 21.9 | 21.20 |
| With Landfall | 20.5 | 21.3 | 19.5 | 20.3 | 20.5 | 20.3 | 20.40 |
| Longer visits count as play (`SIM_LF_EXT=1`) | 19.8 | 19.5 | 19.9 | | | | |

Other milestones, mean of seeds 1 to 6, without then with: 25% 7.47 to 6.88, 50% 11.63 to 11.47, £10B 13.27 to 12.64, 75% 17.92 to 17.07, all companies 19.42 to 18.42. The check week (seed 1234, 7 days): net worth £164M to £217M to £222M (two runs).

- 90% is 0.80 days sooner on the mean (3.8%), inside the brief's "about 5%". Nearly all of it is the x2 doubling one visit's taps: with the x2 never used (`SIM_LF_X2=0`, seed 1, the brief's bonus) 90% was 21.5; with the match time taken out of tapping and no x2, 22.5. Halving the daily bonus left seeds 1 to 3 the same within noise (mean 20.47 to 20.43); match pay and bonuses are about 1% of all money earned.
- **Earlier than before, owner's call:** the first week is the most changed (25% about 0.6 days sooner, check week net worth +33%): early on taps are most of the money, and the x2 doubles a whole visit of them. To slow it further, the lever is the x2's reach on taps (match pay barely moves the pace).
- A keen player who plays all three difficulties every day (about 11 minutes a day more) gets the extra play's deals, suns and auto clicker too: 90% about 1.5 days sooner on seeds 1 to 3. That is the price of any extra play, not of Landfall's rewards.


## Landfall levels (1.12): XP, ranks, perks and the income bonus

Landfall has a level (1 to 100), a rank, daily and weekly challenges and looks. All numbers are `Data.LF_*`, rules in `game_state.gd` ("Landfall 1.12"). Nothing here is paid in money except one small thing: the income bonus below, which is why the pacing robot ran before and after.

**The curve.** Total XP to reach level L is `300 x (L - 1) ^ 1.27` (`Game.lf_xp_for`, `lf_level_for` is its inverse). Level 10 needs 4,887 XP, level 50 42,041, level 100 102,702. A level costs 300 XP at the start and about 1,700 at the end.

**XP for a match** (`lf_xp_quote`, and `lf_finish` adds exactly that number; a smoke check compares them):

- Place: 60 / 35 / 20 / 10 for 1st, 2nd, 3rd, lower; 5 knocked out.
- Land taken: 1 for each 10 cells, at most 50. Knockouts: 15 each, at most 60. Buildings: 3 each, at most 30. A win: 40.
- Times the difficulty (Easy 0.6, Normal 1, Hard 1.6), the map (island 1, archipelago 1.2, continent 1.4, river 1.3, daily 1.2), rivals (+3% for each over 4, 0.9 to 1.3) and team games (1.1).
- A match gives at most 400 XP. The first win of the day adds a flat 100. A practice match (the 9th a day on, no money) gives a quarter of the total. A match `lf_finish` refuses gives nothing.
- A typical Normal win on the island (2 knockouts, 400 land, 6 buildings) is 188 XP, plus 100 the first time that day; a second place about 90.

**The pace this aims at** (a keen player, 3 to 5 matches a day, a mix of wins and losses, about 100 XP a match, plus the day's first win and about half the challenges: about 650 XP a day):

| Level | XP | Days at 650 a day |
|---|---|---|
| 10 | 4,887 | 7.5 (about a week) |
| 50 | 42,041 | 65 (about two months) |
| 100 | 102,702 | 158 (about 5 months; 6 at 550 a day) |

Challenges add 40 to 120 XP each daily (3 a day) and 200 to 300 weekly (3 a week), paid once, in `lf_finish`, when the match finishes them. All six done is about 180 + 110 XP a day on average.

**Unlocks and perks.** Ports 2, Continent 3, Factories 4, Daily map 5, River 6, Team games 8, Bombards 10 (`Data.LF_UNLOCKS`). Perks at match start: troops +1% per 5 levels (10% at level 50), gold +1% per 10 levels (5% at level 50), both halved on Hard, so Hard stays the test.

**Rank.** Bronze 0, Silver 200, Gold 500, Platinum 1,000, Diamond 1,800, Champion 3,000 points. A win: Easy 8, Normal 20, Hard 32; second place 3 / 8 / 14; last place (3 or more players) or knocked out: 0 / -6 / -10; all times the map (island and daily 1, archipelago and river 1.25, continent 1.5). Points never go under 0 and a rank can drop. Practice matches change nothing.

**The income bonus (the one main-game number).** +1% on companies and rent per full 10 levels, 10% at level 100 (`Game.lf_income_bonus()`). It is folded into income per hour in `recalc()` as a separate part (`_lf_b`) next to the Landfall x2 (`_lf_e`), on plain company income and rent only (never dividends, never doubled by the x2: with both on, companies pay x2 plus 10% of plain). `base_income()`, `reward_income()`, `_ip_plain()`, taps, rewards, caps and loans never see it (they read the parts, as with the x2; smoke checks all of them at level 100). Time away pays it for the whole time (`apply_offline`).

Pacing robot, 40 days, seeds 1 to 3 (it plays 1 to 3 matches a day, never uses the new places or challenges; its matches pass `info` from how they went: a win 400 land, 2 knockouts, 8 buildings). Before is the 1.11.x robot; "no bonus" is this code with the bonus set to 0 (shows the robot's own wobble); after is the shipped +1% per 10 levels:

| Completion 90%, day | Seed 1 | Seed 2 | Seed 3 | Mean |
|---|---|---|---|---|
| Before | 14.9 | 14.9 | 15.5 | 15.10 |
| No bonus (same code) | 14.3 | 15.5 | 14.8 | 14.87 |
| After (+1% per 10 levels) | 14.5 | 14.8 | 14.8 | 14.70 |

The mean moves 0.40 days against before and 0.17 against no bonus, inside the 0.5 day limit; the seed differences in both directions are the robot's wobble (a buy a few minutes earlier or later), not the bonus. At 90% the robot is about level 14 (+1%) for the last few days only. Other milestones (after): 25% day 3.9 / 4.8 / 4.9, 50% 8.8 / 7.5 / 7.5, 10B day 8.34 / 8.34 / 7.94. By day 40 the robot reaches level 28 to 31 (+2% to +3%, rank Gold or Platinum), about 21,000 XP with the challenges it happens to finish. Landfall's own pay is unchanged: 0.80% to 0.83% of all money earned, no quote mismatches (money or XP).

The bonus at its cap (+10%) is deliberately small next to one rebirth or a merger; it takes about 5 months of keen play. If a later pacing run moves 90% by more than half a day, lower `LF_INCOME_PER` (for example +1% per 20 levels).

## 1.10.5: cheaper promotions that pay a little (robot before and after)

Owner: "On the higher income levels, promoting videos is too expensive, lower it. Since it's 3 a day, it's fine if they profit from it." Numbers are `Data.VID_PROMO*`; the rules are `Game.promo_price()` and `promo_preview()`.

- **What it cost (measured, keen robot seed 1).** The price was what the extra views are worth at the video's own pay per 1,000 views. The h hours cap (0.5, 1.5, 4) never bit: a Medium cost about 2 to 3% of a day's reward income all game (about half an hour of income), a Big about 1.2 hours. Ad pay was the price x luck, so on average it only came back (the robot got 89% back).
- **Now.** The price is `VID_PROMO_SHARE` 0.5 of that worth, at most h hours of income with h a quarter of before (0.125, 0.375, 1; the floors stay £500, £1.5K, £4K). Ad pay is `VID_PROMO_PAY` 1.4 x the price x luck, but never more than the extra views are worth and never under the price, so a floor price breaks even on average, as before (a stress test found 1.4 x a floor price paid far more than the views on a tiny income). Luck is unchanged: 44% of promotions still bring back less than they cost.
- **Prices, Medium, keen robot seed 1 (old to new):** day 5 (about £12M a day) £150K to £76K; day 13 (about £3B a day) £76M to £38M; day 33 (about £1Qa a day) £25T to £12T. About 1.1 to 1.5% of a day's reward income now. A Big is about 0.6 hours (was 1.2).
- **How much it pays:** on average 140% of the price comes back (was 100%). Three Big a day gain about 0.66 hours of reward income on average, under 3% of a day; the cap holds the most to 3 x 1 h x 0.4 = 1.2 hours (5%), checked in the smoke test. The robot (a Medium a visit) gained £74T to £96T in 40 days (was a loss of £70T to £90T), about 1.4% of a late day's income a day.
- **No money machine.** Still one promotion a video, three a day of paid time (rebirths, deleting or re-uploading don't reset it), outside the share limit, a backup can't re-roll luck, a clock set forward brings nothing. The stress test's three Big a day at the floor gain 0.0% on average (checked at most 6%).

| Robot, 90% day (seed) | 1 | 2 | 3 | 4 | 5 | 6 | Mean |
|---|---|---|---|---|---|---|---|
| Keen creator (`SIM_VIDEOS=1`), before | 20.5 | 21.3 | 21.5 | 20.8 | 21.8 | 21.9 | 21.30 |
| Keen creator, after | 21.3 | 20.9 | 19.9 | 20.5 | 20.5 | 20.9 | 20.67 |
| Keen creator, no promotions (`SIM_VID_PROMO=0`) | 21.3 | 20.3 | 20.9 | 20.8 | 21.8 | 20.5 | 20.93 |

- 0.63 days sooner (3.0%), but most of it is the old loss going: against no promotions at all, before was 1.8% later and after is 1.3% sooner. £10B: 13.18 to 13.11 (mean of six). The plain robot (21.8 / 20.9 / 21.3) and the greedy miner (22.5 / 22.5) are unchanged (no promotions).

## 1.10 B3 and B4: Past runs and City events (no money)

Neither pays anything: Past runs is a list, and a City event's prize is a badge. Their goals count what you already do (taps, boosts, expansions, golden suns, deals, goals), so they add no income and need no robot run. Smoke checks that a badge pays no money.

## 1.10 B1: Mastery and B2: Spend points

- **Spend points** buys the cheapest open nodes in order, the same rule the robot already plays (`_spend_rbp`), so no robot change.
- **Mastery** opens only once the whole tree is owned (day 64.8 for the rate robot). Spare points buy ranks in five tracks (`Data.MASTERY`): companies +2%, taps +5%, rent +3%, dividends +3%, all income +1% a rank, added to `rb()` like nodes. Rank r costs 500 x 1.5^r points, so 6 ranks in a track cost about 10,000 (one late rebirth). It avoids the stats with guard rails (mining cap, away cap, speed, deals, start cash).
- Pace: every milestone in the table is before the tree is complete, and the robot never rebirths after it (`SIM_TREE=all` plays one last run), so Mastery can't move any of them. It only rewards a player who keeps rebirthing after the tree, which restarts the run, so the final £100Qi run for 100% comes later, never earlier.

### The second rebirth (24 December 2026)

`REBIRTH_BONUS` second entry x1.0 to x2.2 (at most 60 extra). The second rebirth pays 85 / 88 points instead of 39 / 40 (rate robot, seeds 1 / 2); the first pays 46 / 42. Day 60 tree 369 / 371 nodes, from 369 / 349. Runs 4 on are as long as before.

### Plan steps (24 December 2026)

`Data.PLAN_STEPS`: three steps a plan, each `PLAN_STEP_H` (1 h) of reward income. The robot's empty days were 5, 6 and 10 to 13, both straight after a rebirth. Steps now land on days 5.9 to 7.8 (Specialist) and 9.5 to 11.9 (Open market), seeds 1 to 3. Fun score, measured half: 42.0 to 42.9; part of that is the steps counting as new things in `fun_probe`. Day 60 tree: 349 / 349 / 349 to 369 / 349 / 348 nodes (seeds 1 / 2 / 3). Sitter (at least 120 minutes): Builder 146 to 176, Open market 184 to 222.

### Mastery's own multiplier, and the last cap (24 December 2026)

Ranks were added into the tree's total, so beside the whole tree a "+2%" rank paid about +0.2%. `Game.mastery_x()` now multiplies after the tree.

With the whole tree a flat-out sitter had runs of 50 to 74 minutes before any rank: the target stopped growing at `REBIRTH_MIN_TOP` (£10Qa). It is now £100Qa (1.0e17). It only matters past about 63,000 points earned. Whole-tree Builder sitter with 60 ranks (`pacing_sim -- sitter all`, in check_all; the limit was 60 minutes, 80 since round 7), seeds 1 and 1234; and the rate robot from a new game to the whole tree (58 runs past 63,000 points a seed, seeds 1 / 2):

| `REBIRTH_MIN_TOP` | Sitter, minutes a run | Longest run, days | Opened in the same visit as its Good time |
|---|---|---|---|
| 3.0e16 | 47 to 64 | not run | not run |
| 4.0e16 | 47 to 70 | not run | not run |
| 5.0e16 | 54 to 74 | 6.0 (older build) | 1 of 58 / 0 of 34, stopped at day 262 (older build) |
| **1.0e17** | **62 to 96** | **6.2 / 6.0** | **7 of 58 / 5 of 59** |

"Older build": before the second rebirth paid more; the cap was chosen on that build, where 1.0e17 gave 14 / 8 of 58 and 6.0 days at the longest. The bold row is the build that shipped. Same visit is no wall: runs are 4.9 days on average. 60 ranks cost 152,000 points, about 25 runs of 6,000. 100 ranks (3.9 million points) were 28 to 38 minutes at the old cap and are not measured at the new one.

This corrects the table under "runs that lasted 40 minutes": its "76 to 144" for 350 nodes was measured before Blueprints, and the whole tree was never tested.

**The way to the whole tree** (rate robot, cap 1.0e17, seeds 1 / 2). The day each share of the 669 nodes is owned:

| Nodes | 25% | 50% | 75% | 90% | 100% |
|---|---|---|---|---|---|
| Day | 30.5 / 29.5 | 55.5 / 53.5 | 114.8 / 113.5 | 193.5 / 187.5 | 368.5 / 369.8 |

The last 10% takes about half of all the time (47% / 49%), and 5 / 6 late rebirths bought no node. **No node over 1,500 points (`RBP_NODE_MAX`).** Rate robot, the same code with the ceiling off and on, seeds 1 / 2:

| | Off | On |
|---|---|---|
| Whole tree costs, points | 413,389 | 274,013 |
| 90% of nodes, day | 193.5 / 187.5 | 188.8 / 187.5 |
| Whole tree, day | 368.5 / 369.8 | 259.8 / 258.8 |
| Last 10%'s share of the time | 47% / 49% | 27% / 28% |
| Late rebirths that bought no node | 5 / 6 | 0 / 0 |
| Longest run past 63,000 points, days | 6.2 / 6.0 | 6.2 / 6.0 |

The first rebirth that differs is on day 178 to 179. The sitter holds: 145 to 176 minutes from 90 nodes, 62 to 96 with the whole tree and 60 ranks. A dearer node bought before gives the difference back (`rbp_free` counts today's prices); points earned, and so the rebirth target, stay put.

## 1.10: Landlord and the megaproject clock (robot before and after)

- **Landlord** rent x2.5 to x2.0 (`Data.RUN_TWISTS`). With every property owned (rent about 11% of income) it now pays about 2% less than Calm (0.85 x 0.89 + 2.0 x 0.11 = 0.98), was about 3% more. Its +10% points stay, so it is a real trade.
- **Megaproject clock**: time away past the away cap no longer builds a stage (`mega_hold()`, called by `apply_offline` before the timers run), so a clock set forward 3 days moves a 12-hour stage on by the away cap only (smoke `_c3`). Real visits under the cap build exactly as before. No saved field changes.

Fresh baseline (13 Dec, v1.9.2 code) and after, seeds 1 / 2:

| | Before | After |
|---|---|---|
| Normal: £10B / 90% / all companies | 13.5 / 22.3 / 20.3; 13.3 / 21.5 / 19.8 | 13.5 / 22.3 / 20.3 (seed 1, every megaproject stage on the same day) |
| Keen creator, seed 1: 90% | 20.8 | (no change to its code paths) |
| Greedy miner, seed 1: 90% | 22.3 | (no change to its code paths) |
| Rate robot: first rebirth | 9.75 / 9.94 | 9.75 / 9.94 |
| Rate robot: second run | 8.8 / 9.0 | 8.8 / 8.8 |
| Rate robot: whole tree | 65.8 / 66.8 | 64.8 / 64.8 |

The tree came a day or two earlier (still inside 60 to 90): the robot takes the twist with the most points whatever it pays, so a weaker Landlord ends its runs a little sooner by the rate rule and it rebirths a little more often. Watched; B2 and Mastery are measured on top of this.

## 1.9 C3: megaprojects, the late wall (robot before and after)

Five builds (`Data.MEGAPROJECTS`) open once every company is owned, one at a time. Stage j of the whole list (4 x project + stage) costs `MEGA_BASE` (£300B) x `MEGA_GROW` (1.6)^j, so £300B to about £2.3Qa, and builds for 12, 18, 24 and 30 hours (`MEGA_BUILD_H`). Buying a stage you pick one of the project's two perks (`MEGA_PERKS`: companies +3%, rent +12%, mining +10%, taps +25%), paid once built (`Game.mega_x`, in `biz_income`, `prop_rent` and `rent_quote`, `mining_value_per_hour`, `tap_value`). What was paid counts in net worth (`mega_value`), so building never lowers it or a rebirth's points. Reset by a rebirth; a finished project is a medal (`mega_1` to `mega_5`, they count in completion as medals do).

The robot buys the next stage when it costs under 60% of cash, with the companies perk where offered, and now prints `DESERT`: the longest wall clock wait between real steps (an expansion, merger, property, item, synergy, head office upgrade or megaproject stage; not a unit or a level) after day 21, and the wait still open at the end.

Normal robot, 40 days, seeds 1 / 2:

| | Before | After |
|---|---|---|
| Longest wait after day 21 | 57.5 h / 43.5 h | 34.0 h / 24.0 h |
| Wait still open on day 40 | 134.6 h / 178.1 h | 14.6 h / 28.6 h |
| 90% complete | 21.9 / 21.3 | 22.3 / 21.5 (five more medals to count) |
| All companies (megaprojects open) | 20.3 / 19.8 | 20.3 / 19.8 |
| Last stage started | | day 39.3 (Moon Mine stage 3) / 39.3 |
| Income per hour, day 34 | £39.2T / £70.9T | £99.2T / £98.5T (perks, late) |

Rate rebirth robot (best twist), seeds 1 / 2: whole tree 65.8 / 66.8 (63.8 / 65.8 before); a run reaches every company only late, so few stages are built in a run.

## 1.9 C4: run twists (robot before and after)

After each rebirth the player picks the run's twist from three: Calm (always) and two others in turn (`Data.RUN_TWISTS`, `RUN_TWIST_OFFERS`, by the rebirth count, so no re-roll). The twist is `counters.run_twist` (no new saved field; old saves and run 1 are Calm). The choice is open for the run's first hour and before a company past the gift opens, and taken once (`Game.pick_twist`). Each twist changes one number in the one place it is paid (`run_twist_x`: `biz_income`, `prop_rent` and `rent_quote`, `mining_value_per_hour` after the mining cap), and its extra points (`with_twist`) are on the run's own points, before a first rebirths' bonus, in every number shown and paid.

| Twist | What it does | Extra points |
|---|---|---|
| Calm run | nothing | 0 |
| Crypto boom | mining x2, companies x0.85 | +5% |
| Landlord | rent x2.0 (x2.5 until 1.10), companies x0.85 | +10% |
| Sprint | rebirth within 2 days of the run's start (wall clock) | +20% |

Rate robot (`SIM_FULL=1 SIM_REBIRTH=rate`, 150 days), seeds 1 / 2. `SIM_TWIST=best` (the default) takes the twist with the most extra points each time, the fastest a player can go; `SIM_TWIST=calm` takes no twist. Before is the C2 follow-up's run (before C4):

| | Before C4 | After (best twist) |
|---|---|---|
| First rebirth | 9.75 / 9.94 | 9.75 / 9.94 |
| Second run (days) | 8.0 / 8.0 | 8.8 / 9.0 (Crypto boom's x0.85) |
| Third run (days) | 10.0 / 9.8 | 9.2 / 9.6 |
| Whole tree | 64.8 / 65.8 | 63.8 / 65.8 (15 rebirths, none bought no node) |

Tried and changed on the way: **Small empire** (8 companies at most, each x1.6, +15%) runs gave about 1,200 to 1,800 points against about 8,000 (the later companies are most of a run's money), so it is left out. Sprint at 3 days and Crypto boom at +10% put the tree at 62.8 / 61.8: late runs are 2 to 4 days, so 3 days was nearly free. Normal, keen creator and greedy miner robots never rebirth, so they are unchanged.

## 1.9.3: quicker edits and uploads (robot before and after)

Owner: "shorten the time to edit videos, we don't need it to be a chore". Editing with no parts is 2, 4 and 6 minutes (Short, Normal, Long; was 8, 15 and 25), the processor and graphics cards still speed it up, and uploads never crawl under 4 Mbps (was 1): a Normal video in about 3 minutes on Dial-up, a Long one in 7. Recording is the mini-game's own play. Pay per video is unchanged.

90% day, seeds 7 / 99, before and after: normal 21.9 / 21.9 and 21.9 / 21.9; keen creator (`SIM_VIDEOS=1`) 21.3 / 21.8 and 21.3 / 21.8, 335 recorded and 331 uploaded either way (it edits at the end of a visit and uploads at the start of the next, hours later, and storage holds it back, not the edit); greedy miner 22.3 / 22.5 both. A player who stays to watch an edit gets a video out in minutes, not a quarter of an hour; the number of videos a day is still set by storage, memory and visits, so no pay trim was needed.

## 1.9.2: PC parts cheaper (robot before and after)

Owner: "make the PC parts cheaper". Every part but the graphics card (processor, cooling, power supply, memory, storage, webcam and mic) now costs `Data.PART_PRICE` (0.55) of its old price, through `part_price` and `miner_up_cost`. Tried first on every part, cards too (a card still mining its full value): the greedy miner then reached 90% on day 21.5 on both seeds, ahead of the normal robot (21.8, 21.9), which the rules forbid, so cards keep their price.

90% day, seeds 7 / 99 (45-day robot):

| Robot | Before | All parts 0.55 | Cards full price (shipped) |
|---|---|---|---|
| Normal | 21.8 / 20.9 | 21.8 / 21.9 | 22.5 / 22.3 |
| Keen creator (`SIM_VIDEOS=1`) | 20.5 / 21.3 | 20.5 / 21.3 | 21.8 / 21.8 |
| Greedy miner (`SIM_GREEDY=1`) | 22.3 / 21.3 | 21.5 / 21.5 | 22.8 / 22.3 |

Nothing got faster: the robot buys cooling and the processor sooner (each under a tenth of cash), so it mines more (mining share about 15 to 21% from day 8, was 8 to 13%) and spends a little less on companies. The greedy miner stays behind the normal robot. The video flow changes in 1.9.2 (Edit now, Upload, Edit oldest) are buttons for what was already allowed: no pay or time changed.

## 1.8.1: the pace curve, videos from day 1, promotions (robot before and after)

Owner: "earn a bit more early, then stable out: easy at first, harder later" (drawn as a quick rise, a flat middle, then a steady climb).

- **Pace curve** (`Game.early_mult`, `Data.EARLY_X`, `MID_DIP`): company income and taps are x2 at the start of a run, falling by the log of what the run has earned (`counters.run_earned`, only goes up) to x0.85 at £3M earned (about day 2 to 3), then back to x1 at £100B earned (about day 13). It is in `biz_income`, so every number shown is the number paid. A rebirth sets `run_earned` to 0. Saves from before (v36 migrate) are past it for their current run. A head start alone (x2 to x1 at £3M, no dip) put 90% at 20.8 / 20.5 / 19.5: too easy, so the dip pays it back.
- **Videos from day 1:** PC from £500 (`PC_MIN`, was £5K), Camera, Video Editor and VidTube from £500, £750, £750 (were £20K, £30K, £30K; the hours of income stay) at 1, 1.5 and 0.8 MB. The PC card still shows once a company is bought, so the robot now buys the PC only then (it used to buy it before its first company, which the real game never offers).
- **Starter boost:** the first 20 uploads of a run (x5 fading to x1.5, `VID_START_BOOST`), on the base views only (not the subscribers' share), so a big channel gets next to none and a rebirth, which gives it again, can't farm it.
- **Promotions:** price = extra views x the video's own rpm / 1,000, between the floor (£500 / £1,500 / £4,000) and the old h hours of income. Ad pay is still price x luck, so on average it comes back, as before: no new money, only a smaller price on small channels.

Robot, seeds 1 / 2 / 3 (before, then after):

| | Before | After |
|---|---|---|
| Net worth, day 1 | £35K / £36.4K / £33.7K | £62.1K / £58.8K / £59.8K |
| Net worth, day 3 | £1.31M / £1.37M / £1.35M | £2.24M / £2.02M / £2.54M |
| Net worth, day 6 | £46.9M (seed 1) | £50.5M / £46.4M / £56.3M |
| 25% | 6.9 / 6.5 / 6.9 | 6.9 / 6.9 / 7.5 |
| 50% | 10.9 / 10.5 / 11.8 | 11.8 / 12.3 / 11.9 |
| £10B | 12.75 / 12.94 / 12.75 | 12.94 / 13.52 / 13.52 |
| 90% | 21.3 / 20.9 / 20.3 | 20.8 / 21.5 / 21.5 |
| Keen creator (`SIM_VIDEOS=1`, seed 1): £10B, 90% | 12.75, 19.8 | 13.34, 20.5 |
| Greedy miner (seed 1): 90% | 21.5 | 22.3 (still after the normal robot) |

50% on seed 2 is 0.3 days past its range: the flat middle is the owner's ask, and later is the safe side.

**Review fix (after 1.8.1):** the rate rebirth robot (`SIM_FULL=1 SIM_REBIRTH=rate`, seed 1, 150 days) fell from 580 tree nodes and 7,177 RBP (before 1.8.1) to 123 nodes and 472 RBP: every rebirth run passed through the x0.85 dip again, and short runs spend most of their time in it. The dip is now the first run's only (`early_mult`, `rebirths() == 0`). After: seed 1 405 nodes, 3,671 RBP by day 148.8 (its big rebirths start on day 142 against day 130 before; the run-1 rebirth at day 14.5 for 11 RBP is the known robot trap, see 1.7 step 2); seed 2 the whole tree on day 81.5 (target 60 to 90). First-run numbers above are unchanged (no rebirth in them).

**Rebirth points x10 (1.8.2, owner):** every point and tree price x10 (`Data.RBP_SCALE`), and a rebirth pays a tenth more on top (`RBP_PAY` 1.1): £10B gives 110 (was 10), the tree costs 123,010. Old saves' points x10 (v37). Rate robot, whole tree: seed 1 day 86.8, seed 2 day 76.8 (was 81.5 on seed 2 before the tenth more): inside the 60 to 90 day target.

## 1.5.x full review: economy fixes (robot before and after)

Every change below, measured together (40 days; £10B day / 90% day). "Before" is 1.5.0 as released.

| Player | Before | After |
|---|---|---|
| Normal, seed 1 | 11.52 / 18.5 | 13.34 / 21.3 |
| Normal, seed 2 | 11.75 / 18.5 | 13.52 / 21.9 |
| Normal, seed 3 | 11.52 / 17.9 | 12.52 / 20.8 |
| Smart spend, every kind, All (`SIM_SMART=1`), seed 1 | 11.94 / 32.5 | 13.75 / 24.9 |
| Smart spend, seed 2 | 11.75 / 34.5 | 12.75 / 23.8 |
| Greedy miner, seed 1 | 12.94 / 19.3 | 13.94 / 21.5 |
| Greedy miner, seed 2 | 11.94 / 18.3 | 14.34 / 21.8 |
| Heavy (six 30 min) | 4.69 / 8.4 | 5.44 / 9.4 |
| Six 10-minute visits | 6.55 / 10.5 | 7.80 / 12.8 |
| Once a day | 24.80 / not in 40 days | 27.80 / not in 40 days |
| Boost-chaser, every 11 min | 3.86 / 8.3 | 5.70 / 11.4 |
| Twists and jobs always on (`SIM_TWIST=1`), seed 1 / 2 (30 days) | 11.34 / 18.3, 11.34 / 17.5 | 12.52 / 20.8, 12.75 / 20.3 |

Nothing got faster. The greedy miner on seed 2 reaches 90% 0.1 days before the normal robot, as it already did before (18.3 against 18.5).

- **Taps half as strong (owner; a1 H1, a6 #3).** `TAP_INCOME_SHARE` 0.0012 to 0.0006. A tap pays, in hours of income shown: no tree 0.0012 to 0.0006 (x1.5 with Stronger taps), Hands branch only 0.0138 to 0.0069, whole tree 0.0144 to 0.0072. So "half" holds with the tree too. The tree's tap bonus still multiplies a share of income that the tree's income nodes already raised (the double dip); removing it as well would have made whole-tree taps a twenty-second of today's, far more than "a little weaker", so it stays, halved like the rest. This alone moved every milestone 2 to 3 days later. The away cap stays 8 h.
- **Tired taps (a1 H2).** Heat cools 0.5 a second (was 1) and is saved in `counters` (`tap_heat`, `tap_heat_at`; no new save field, no `SAVE_VERSION` bump), cooled by the clock since, never by a clock set back. A bot at 1 tap a second tires in 40 minutes (was about 3 hours); the robot's 3 to 5 minute visits never tire.
- **Auto clicker (a1 M7).** Its own heat (see "How money flows"); before, levels 5 and 6 earned less than level 4 in sittings over about 40 minutes and tired the thumb. Smoke checks an hour at each level pays more than the level below.
- **Managers while away (a1 M6).** No change for any robot persona (identical logs with and without): the robot expands at the start of each visit anyway. It helps a player who leaves managers on overnight.
- **Casino company (a1 M8, a6 #12).** A table earns 1% of its price an hour at the sweet spot (12,000, was 6,000), still below the hotel and TV station (1.6%, smoke checks it). Visitors swing up to 10% an hour (was 3%, so the average pay is 5% under the settled best) and read rounded to two figures, so two readings no longer give the sweet spot away (exact income still moves with the edge, so careful players can still climb towards it, as meant). `house_compare()` says whether the last edge earned more, less or about the same (after 2 h), for the page. Robot (`SIM_CASINO=1`, worst case: it sets the true sweet spot at once), seeds 1 to 4, against the same robot without the company (`SIM_NOGAMING=1`): £10B 12.94 / 13.52 / 12.34 / 12.94 against 13.34 / 12.94 / 13.34 / 13.34 (average 12.94 against 13.24); 90% 21.5 / 22.3 / 20.3 / 21.8 against 21.3 / 20.3 / 20.8 / 21.5 (average 21.5 against 21.0). It helps early and costs a little late: no longer a trap, not a must-have. A first run never has it.
- **Always-on twists (a6 #6).** Snacks, Market, Parts, Electronics and the night shift make the company's expansions take 1.5 times as long (`TWIST_SLOW_EXP`); Normal and the timed choices don't. More pay now or faster growth while a company still expands, free once it is fully expanded. Measured with `SIM_TWIST=1` (every twist always on, jobs too; 30 days): with the cost 12.52 / 20.8 and 12.75 / 20.3 (seeds 1 / 2), without it (`TWIST_SLOW_EXP` 1.0) 12.34 / 19.9 and 12.75 / 20.5. So the cost is real but small, and an always-on player still ends up ahead of the normal robot (13.34 / 21.3, 13.52 / 21.9), partly from jobs; raising it is the owner's call.
- **Long sittings (auto clicker change).** At the PC 8 hours a day (`SIM_DESK=active`): £10B 4.41 / 4.40 against 4.38 / 3.91 before, 90% 8.4 both; Sol open 4 x 30 minutes at 0.5 taps a second: 10.35 / 16.5 against 8.73 / 13.4. Nothing faster.
- **Smart spend (a1 M9, a2 M4).** It keeps back the next big step's price (a merger whose other needs are met, the next company, the cheapest waiting expansion: `smart_reserve()`) from shares, crypto, the bank and property; company buys may still use it. Every kind, All: 90% on day 24.9 and 23.8 (seeds 1 and 2) against 32.5 and 34.5 before, now within about 2 to 4 days of the careful player. A press prices each option once and then only what a buy moved (that company, that property, that group), with a full re-rank every 200 company buys and once more before it stops. Worst press in the robot's 30 days, timed as the quickest of three on the same state (`SIM_SMART_BENCH=1`, on a machine running about 8 jobs a core): 121 ms, against 450 to 560 ms before. A made-up worst case (all 17 companies at stage 8 and empty, every kind on, All: about 1,400 buys in one press): 456 to 618 ms, against 21 s before, same machine. Smoke checks it buys the same units as re-ranking after every buy.
- **Clock (a1 M11, a2 M9).** A forward clock still matures fixed terms (a 7-day term on the full cap pays 57.6 h of base income, not "a few hours" as this file said); the cost is that away pay then waits until real time catches up. That wait is now at most 7 days, at most once per 30 days played (`CLOCK_TRUST_S`, `CLOCK_PULL_DAYS`; 1.6, p2 H1: it was once per save, so a second jump stayed stuck for good; never every time, because that let a clock set back and forward again pay the away cap each time). A pull-back also brings the day marks (daily, weekly and monthly goals, the calendar, the streak, the season week, the wheel and the suns) back to today, so they no longer freeze until the future date. The clock guard stays on the device: a backup code never carries it, the away card says so once, and no term can start while the clock is behind (so setting it back can't make a term end early).
- **Net worth (a1 M12).** An ended term waiting in the claim list counts (`terms_waiting()`), so a rebirth's RBP don't drop when it ends; claiming it doesn't move net worth.
- **Rewards (a1 L16).** Sized by company income plus rent, without dividends (`reward_income()`).
- **Small ones.** A second Rush or Frenzy adds on (a1 L14); a clock set back pulls the x2 income boost back too (a2 M10); the time zone is read again each minute (a2 L12); rewards go through `safe_money` (a2 L13); a capped miner isn't sold (a3 M7); the first calendar gift of a new game waits for the guide (a3 M6).

## 1.4 economy (owner: "the bank seems pointless", "Crypto, Shares and Property don't feel worth it")

### Why they felt pointless (measured before the change)

`SIM_ECO=1` prints one line a day: the best company buy's payback in hours next to every other use of money. Robot, seed 1, before 1.4:

| | Day 3 | Day 10 | Day 20 | Day 30 |
|---|---|---|---|---|
| Best company buy pays back in | 27 h | 42 h | 28 h | 61 h |
| Savings (0.2% an hour) | 500 h, on at most 25 h of income | same | same | same |
| 7-day term (170%) | 99 h, money locked a week | same | same | same |
| Loan (6 h of income, 125% over 20 h) | pays for itself only if the buy pays back in 16 h | | | |
| Best share | 4.8% a day (500 h) | 5.4% (440 h) | 6.4% (375 h) | 15.9% |
| Next property | 44 h | 42 h | 35 h | all owned |
| Next miner | 25 h | 19 h | 62 h | capped |
| Staking | at most 5% of income | | | |
| Cash left after a visit | 0.1 h of income | 0.1 h | 0.2 h | 2.9 h |

- Savings and terms only ever see spare cash, and a good player has almost none (0.1 h of income after a visit). At 500 h the interest was invisible.
- A loan cost 25% for 20 hours: it paid for itself only on a buy that pays back within 16 hours, which happens on day 1 and almost never again.
- Shares paid 375 to 500 hours: worse than idle cash in the bank of any real game, and only the late runaway made them matter.
- Property paid back like a company (35 to 45 h) but never grew, so each one shrank to nothing as income rose.
- Mining was already worth it (16 to 25 h, a fifth of income). Staking was capped at 5% of income, so a lock earned pennies.

### What changed (one line each)

- **Savings:** 0.8% an hour on up to 12.5 hours of income (was 0.2% on 25 h). Nothing while you owe.
- **Fixed terms:** 1, 3 and 7 days at 30%, 95% and 240% (was 20%, 66%, 170%): 1.25% to 1.43% an hour, above savings, capped at a day of income as before.
- **Loans:** up to 12 hours of income, 120% back in 6 payments over 2 days (was 6 h, 125% over 20 h). Spent on a company buy that pays back within 40 hours, it pays for itself (`loan_worth_it()`).
- **Borrow or save, never both:** savings earn nothing while you owe; no loan while a fixed term runs; no term while you owe. So a cheap loan can never be parked for interest.
- **Shares:** +15% dividends for each day you keep a holding (up to +150% at 10 days), +8% on all dividends for each sector you hold after the first (all 7: +48%). The bonuses pay at most 40% of company income, and all dividends at most company income (see "Dividend cap").
- **Property:** rent grows 4% for each day you own it (up to double at 25 days), value 1% a day (up to +25%).
- **Crypto:** locks pay 1.5 times as much (2% to 22% a day; riskier coins pay more and swing more, `coin_day_swing()`), all locks together up to 15% of base income (was 5% of income). Mining unchanged.
- **Days kept** (shares and property) count paid time only: play, and time away up to the away cap.
- **Pace dial:** `INCOME_SCALE` 1.35 to 1.8. Most of the speed-up is this dial: with every new rule but the old dial the robot reaches £10B on day 13.9 / 14.3 / 13.3 (seeds 1 / 2 / 3), against 13.9 / 14.5 / 14.3 for the same robot on the old rules. Before £10B spare cash is about 0.1 h of income and dividends about 0.1% of income, so the new rules mostly pay once companies run out of things to buy.
- **Caps read company income:** the savings cap and the lock cap use `cap_income()` (plain company income plus rent, no dividends, no x2 boost), so they can't ride the late dividend snowball.
- **A running loan keeps its terms:** the loan record holds its payment count and spacing (`loan_payments()`, `loan_every_h()`); a loan taken before 1.4 keeps 5 payments, 4 hours apart.

### Robot, before and after (£10B day; 90% day)

The robot now plays the six systems as a sensible player: savings come out at the start of a visit and spare cash goes back in at the end; it borrows the full loan when `loan_worth_it()` says so; it buys a property when its payback is within 10% of the best company buy's; it spreads spare cash over the best share of each sector; it locks the coins it holds. `SIM_OLDECO=1` is the old robot ("ignores the new systems"). Seed 1 unless named, 40 days.

| Player | Before | Smarter robot, old rules | After |
|---|---|---|---|
| Normal, seed 1 | 14.52 (24.3) | 13.94 (23.5) | 11.34 (18.3) |
| Normal, seed 2 | 14.75 (24.8) | 14.52 (23.3) | 11.75 (18.5) |
| Normal, seed 3 | 14.34 (23.3) | 14.34 (22.9) | 11.52 (18.3) |
| Ignores the new systems (`SIM_OLDECO=1`) | 14.52 (24.3) | 14.52 (24.3) | 12.34 (19.9) |
| Ignorer (never services) | 15.94 (26.3) | 15.34 (24.3) | 12.52 (20.3) |
| Greedy miner | 16.34 (25.3) | 16.34 (24.5) | 12.34 (18.5) |
| Always the biggest loan (`SIM_LOAN=1`) | 14.34 (23.3) | 14.52 (23.8) | 11.75 (18.5) |
| Six 10-minute visits | 7.55 (12.9) | 7.92 (13.4) | 6.30 (10.4) |
| Heavy (six 30 min) | 5.81 (10.3) | 5.81 (9.8) | 4.81 (8.7) |
| Every 4 hours (`alarm`) | 8.59 (14.6) | 7.92 (13.3) | 6.59 (10.9) |
| Boost-chaser, every 11 min | 4.90 (10.3) | 4.80 (9.8) | 3.77 (8.3) |
| Once a day | 30.80 | 32.80 | 24.80 |

Steps on the way (normal, seeds 1 / 2 / 3): smarter robot 13.94 / 14.52 / 14.34; plus the bank 13.94 / 13.75 / 13.75; plus shares, property and crypto 13.94 / 13.52 / 13.34; loans of 24 h instead of 12 changed nothing (the brake mid-game is expansion time, not cash), so they stayed at 12 h. `INCOME_SCALE` 1.55 gave 12.9 on all three; 1.8 gives 11.3 to 11.8.

Where the money comes from (normal, seed 1, after): day 11 companies £174M an hour, rent £8.7M (5%), mining 17%, locks about 8%; day 20 companies £1.06T, dividends £85B, rent £10B. Over 40 days it took 14 loans, made 48 deposits and 236 locks.

### Exploits checked (smoke_test `_eco14`, stress_test)

| Loop | Result |
|---|---|
| Borrow, then save | savings earn nothing while you owe (smoke) |
| Lock, then borrow | no loan while a term runs (smoke); no term while you owe (as before) |
| Free money from a loan | repaying is always 120% (smoke) |
| Buy-sell cycling of shares | a new buy blends the days down (9 times more bought: 10 days become 1); selling all starts at 0 (smoke) |
| A few old shares lending days to a big buy | the same blend (smoke) |
| News, dip and crash traders (old robot otherwise, `SIM_OLDECO=1`) | news +£61T, dip +£1.3Qa, hold +£634T over 40 days (before: +£110T, +£20T, +£320T): about 1% of net worth, and none reaches £10B sooner than the normal robot (11.5, 11.5, 12.9). `market_test` (the real guard) passes |
| Borrow to hold (`SIM_LOANHOLD=1`: every loan into the best share) | £10B day 11.9, 90% day 19.5: slower than the normal robot (11.3, 18.3), so a loan only pays when spent on companies |
| Property flipping | at full growth a flip frees 10% of the price but loses several times the price in rent while it grows back (smoke) |
| Clock forward or a long time away | a week away ages a holding by the away cap only; a month away the same for property (smoke); a year away stays within the limits (stress) |
| Staking timing | the lock cap reads base income, so the x2 boost can't double it (smoke); a lock stays a day |
| Edited backup | a non-number "held" is refused; a huge one is read at the limit (smoke) |
| Auto deposit (smoke `_autodep`; Auto-sell in `_pc17`) | every pound earned goes to savings when earned, mining's Auto-sell sales too (1.11.11: they went to cash) (the rest to cash past the full-rate line); the same income pays exactly the same total (cash + savings, less interest) with it on or off, and its interest equals a hand deposit at the same moments; a step's (or time away's) earnings are banked after that step's interest, so they never earn for time before they came in; borrowed cash, earnings while you owe and during a casino round go to cash; a withdraw and re-deposit loop gains nothing; rebirth keeps the switch and empties the bank; a backup code carries it |

Auto deposit and the pacing robot (1.4.x, every pound earned to savings): the normal robot never turns it on, so before and after are the same: seed 1 £10B day 11.52, 90% day 18.5; seed 2 11.75 and 18.5. `SIM_AUTODEP=1` (the switch on from the start; the robot still takes savings out to spend at the start of each visit) gives 11.52 and 18.5 on seed 1: no faster. It only puts earnings where a hand deposit could, stops at the full-rate line and never while you owe, so it can't add income beyond 1.4's savings rules. 1.11.11 sends mining's Auto-sell sales the same way (`_mine_pay` through `_bank_in`); the robot never turns Auto-sell on, so its pace can't move (no robot run needed beyond the check week).

### Smart spend (1.4.x)

Spend smart can buy every kind the player switches on: company buys (as before), shares, crypto locks, savings, fixed terms and property. Each option is ranked by hours to earn back its price from the income it really adds now (`spend_smart()` makes the change for a moment and puts it back): a unit or step by its company's extra income, a share by the dividends the holding then pays (held days blend down, sector bonus, both caps), a lock by its rate up to the lock cap, savings at 0.8% an hour up to the full-rate line, a term by days x 24 / its rate (7 days: 70 h), a property by day-one rent. Price gains never count. 1.5.x (a2 M4): it prices every option once, then after each buy only what that buy moved (that company, that property, or that group: shares, crypto, bank), with a full re-rank every 200 company buys and once more before it stops; it stops at the chosen share of cash (a quarter, half or all). 1.5.x (a1 M9): shares, crypto, the bank and property leave the next big step's price in cash (`smart_reserve()`: a merger whose other needs are met, the next company, the cheapest waiting expansion); company buys may use it. It never borrows, sells or touches a loan, never banks or opens a term while you owe, opens no term while a loan would pay for itself (a term blocks loans), and skips what pays nothing (over `SMART_NOTHING_H`, about 11 years). There was no payback threshold before beyond "adds income", and none was added. 1.6 (p1 M6, p6 F3): it can also open the next company (ranked by the payback of opening it and filling its first stage, at the price of the opening) and buy ready synergies (by the income they add to their company); still cash only. When a press buys nothing, `smart_why` says why ("Waiting for 2 expansions", "Saving for Laundry, £1.2K").

The table below is from 1.4.x (before the reserve); current numbers are in "1.5.x full review" above (90% day 24.9 / 23.8 on seeds 1 / 2, was 32.5 / 34.5).

Robot (`SIM_SMART=1`: presses the real button's call, `Game.spend_smart_now()`, with every kind on and All, in place of its own company, property, share, term and lock picks; it still levels, merges, opens companies, mines and hires as before). 40 days:

| Player | £10B day | 90% day |
|---|---|---|
| Normal, seed 1 (before = after) | 11.5 | 18.5 |
| Normal, seed 2 (before = after) | 11.8 | 18.5 |
| Smart spend, every kind, All, seed 1 | 11.9 | 32.5 |
| Smart spend, every kind, All, seed 2 | 11.8 | 34.5 |
| Smart spend, every kind, Half, seed 1 | 13.3 | not in 40 days |
| Smart spend, Companies + Bank + Property, All, seed 1 | 11.5 | 25.3 |

Never faster than a careful player. With shares and All on, spare cash goes into shares each visit, so it saves up for mergers and collections more slowly (90% comes later). Smoke `_smartspend` checks the ranking (each kind wins when it pays back fastest), the share of cash, every cap, the loan rule, nothing worth buying, and that the robot calls the button's own function.

Exploits checked: buying and selling at once loses the 0.5% spread (smoke); topping up a 10-day holding just before the hourly payout and selling the top-up after pays at best 0.31% for that hour (every sector held, full bonus), under the 0.5% spread (smoke); savings interest is paid every second, so there is no tick to time; a term's rate is fixed and its cap holds; cash under £1 or in the minus buys nothing; the settings survive a rebirth but nothing else does. Known cost, not an exploit: adding to a coin's lock restarts that coin's 24 hours (the lock rule since 1.4).

### Smart spend shows its income (1.11.x)

Owner: "sometimes it feels like you spend like £1 billion and your income doesn't change at all." Measured with `SIM_SMART=1 SIM_SMART_LOG=1` (one line a press: spent, shown income before and after, money by kind; `SIM_SMART_LOG_ITEMS=1` lists the buys), seed 1, 40 days, and the rate robot through rebirths. Why it happened:

- **Parking ranked above income.** Savings (125 h) and a 7-day term (70 h) beat company and share buys that paid back in 100 to 300 h, and coin locks and graphics cards rode along. None of them moves the income an hour Earn shows. Before: of £52Qa pressed in 40 days, £45Qa went to savings, terms and shares, and 54 of 159 presses added nothing an hour (day 17.9: £6.89T into a term, +£0/h; day 19.5: £24.7T for +£25B/h, 985 h).
- **Head office upgrades at "payback 0".** Up to a tenth of every press went first on upgrades that add no income (day 7.75: Better vault, £100M).
- **Expansions pay after their timer**, so a press that started one looked wasted.
- **Steps and late units are slow by design** (90 h and more): £1.2B on a £1.3B/h income added £15M/h (day 9.75), real but too small to notice without a number.
- **Milestones**: units on the way to 5, 25 or 50 were priced one at a time, so the run that reaches the milestone looked worse than it is.

The fix (`game_state.gd`, Smart spend):

- `_smart_pick()`: the bank, coin locks and PC parts (`SMART_PARK`) only take cash once no affordable buy that raises income pays back within `SMART_PARK_H` (168 h), or when one parks faster than every income buy. Otherwise the quickest payback, as before.
- `_smart_office()`: only Better managers, priced by the income it adds.
- `_smart_unit_opt()`: the next unit's payback is the better of the unit alone and the run of units to the next milestone (their prices over what they add with it). Since 1.12.20 that sum is `Game.unit_payback()`, and Business's table, its best next step, the company page and Compare all read it, so one buy has one payback. A new company's is `Game.open_payback()`: the opening and its first 5 units, on New company, in Compare and in Smart spend.
- `smart_gain_h` (the shown income after less before, `income_shown_h()`) and `smart_later_h` (what started expansions add once built, `expand_gain()`) after every press; the toast reads them (`smart_summary()`, `smart_gain_text()`): "Spent £1.2B: +£12.4M/h" on a phone, "... 3 companies, shares. +£12.4M/h, +£3M/h when built" wider, "Banked £5T. Income the same" when it only parked.
- `smart_preview()`: the press itself in a dry mode (buys change only the records, parking only takes cash off its cap), then every record is put back. The sheet's "Next press: £1.2B for +£12.4M/h" reads it. Smoke `_smart_income` compares it with the real press (within 0.1%; equal on every case tried), checks the preview changes nothing, the expansion's "when built" number, the pick rule, the milestone run, and the text at £0, £736B and £999Qa (a phone's toast at most 304 px).

After (seed 1; the run plays differently, so it is not the same presses): 45 of 155 presses added nothing an hour, and 41 of those had no buy that raises income at all (every company full or building, shares at their cap), so they only banked and said so. Day 17.9: £2.45T for +£74.8B/h (33 h); day 9.75: £970M for +£114M/h.

Robot, 40 days (the rate robot 80), seed 1, 90% day before / after:

| Player | Before | After |
|---|---|---|
| Normal | 14.8 | 14.9 |
| Keen creator (`SIM_VIDEOS=1`) | 14.3 | 14.5 |
| Greedy miner (`SIM_GREEDY=1`) | 15.9 | 15.5 |
| Whole tree (`SIM_FULL=1 SIM_REBIRTH=rate`) | 48.75 | 48.75 |
| Smart spend, every kind, All (`SIM_SMART=1`), seeds 1 / 2 | 19.8 / 20.5 | 20.3 / 21.8 |

On main with "boosts add up" (seed 1, 90% day): normal 14.5 (boosts alone: 14.5), greedy miner 14.8 (boosts alone: 15.3), Smart spend 21.5. All inside the 14 to 16 target and within 0.5 days of the boosts table above.

The game did not get faster: the normal robots moved by at most 0.4 days (the greedy miner, which reads the company ranking through `best_buy`), inside the targets, so nothing was retuned. Smart spend is a little later: it no longer buys Fast builders and Express permits (quicker expansions) by itself.

### Open questions for the owner

- (Answered in 1.5.x, a1 M13) The tree's mining nodes (+1,058% in all) now also lift the mining cap a point per +100%.
- Dividends compounded late (open since 1.3.x). Fixed in 1.4: all dividends together pay at most company income (`DIV_CAP` 1.0, floor £2K an hour; see "Dividend cap" below).
- The 50%, 75% and 90% targets: proposed new ranges in the table at the top.
- Quick players speed up with everyone: the 11-minute boost-chaser reaches £10B on day 3.8 (was 4.9) and six 30-minute visits on 4.8 (was 5.8). The last fix wave slowed the chaser on purpose.
- (History, 1.4) Rebirth pace (rate robot, seed 1234, 120 days): first rebirth day 18.5 (+77 RBP). Current numbers: "Whole game, 100%".
- The gambler persona never reaches the casino in 40 days (it opens after a rebirth), so the casino was not re-measured.

## Review fixes (1.4, after the first renders)

- **Property was not dominant in real play.** The 88% rent share was the screenshot save (a few companies, many properties). Robot, normal seed 1: rent is 0.6% of income on day 5, 5% on day 11, 10% on day 17 and 1% on day 20; a property paid back in 31 to 44 h against the best company buy's 15 to 79 h. Now rent differs by kind (`RENT_KIND`, averaging the old 2.2% an hour): offices, flats and arenas let best (1.15 to 1.2), villas, resorts and islands are for show (0.8 to 0.85), so paybacks run from about 1d 14h to 2d 9h. After: rent 0.5% on day 5, 0.4% on day 11, 8% on day 14, 14% on day 17, 1% on day 20.
- **Shares a little stronger:** +15% a day held (up to +150%), +8% a sector after the first (all 7: +48%), bonuses up to 40% of company income, all under the dividend cap.
- **Loan hint:** `loan_worth_it()` looks at company buys only, on purpose: a loan is for growing companies; property pays back too slowly to cover a two-day loan.
- **Coin risk was not real.** Every coin moved about 35% a day: news (15% to 50%) and trends were the same size for every coin and swamped volatility. Now both scale with the coin's volatility over a middling 0.02 (`COIN_RISK_MID`). Measured typical 24-hour move over 60 days: BTC 12%, SOL and ETH 22%, PEPE 49%, SHIB 52% (before 37%, 39%, 33%, 38%, 40%). `coin_day_swing()` now reports volatility x 16.5 (BTC 13%, SOL 20%, PEPE 58%); `stress_test` checks a month of live ticks against it. The 1D figure is the chart's own first and last points.
- Robot after these (seeds 1 / 2 / 3): £10B 11.52 / 11.75 / 11.52, 50% 11.3 / 10.8 / 10.3, 75% 15.5 / 15.5, 90% 18.5 / 18.5 / 17.9. Old robot 12.52, greedy 12.94, ignorer 13.34, loan 10.94, six 6.55, heavy 4.69, chaser 3.86, once 24.8.

## Dividend cap (1.4 fix)

With the 1.4 economy and the whole 669-node tree owned, a run that never ends (the robot doesn't rebirth once the tree is complete) overflowed: the best share paid about 140% a day, reinvested dividends doubled every day or so, and net worth became NaN on day 91 (robot, `SIM_TREE=all`). Now:

- All dividends together pay at most `DIV_CAP` (1.0) times company income, never less than £2K an hour. The cut is the same share on every dividend, and `dividend_rate()` includes it, so the rate shown is still the rate paid (`dividend_cap_scale()`, `dividends_capped()`).
- Every money figure is held below `MONEY_MAX` (1e300): `_earn`, cash, income and its parts, holdings value and net worth go through `safe_money()` (NaN becomes 0). A save never holds NaN or inf (NaN becomes 0, inf `MONEY_MAX`), and a save read with a number too big for a float is repaired the same way.
- Whole tree, no rebirth (`SIM_TREE=all`, seed 1, 400 days): before, NaN from day 91; after, dividends sit at company income (£34.9Qa an hour each) and net worth grows in a straight line (£769Qi on day 30, £3.12Sx on day 90, £91.5Sx on day 400). `stress_test` runs 400 days of the same and checks the save round-trips.
- Normal play reaches the cap only after 90% complete: every robot milestone above is unchanged to the session (normal seeds 1 / 2 / 3: £10B 11.34 / 11.75 / 11.52, 50% 10.8 / 10.3 / 10.3, 75% 15.5 / 15.8, 90% 18.3 / 18.5 / 18.3). Normal seed 1, day 40: dividends £32.8T an hour against companies £32.8T (capped), net worth £55.7Qa (was £104Qa).

## Expansion prices (1.2)

Before 1.2 an expansion's price grew ×3.3 a stage while the company's income grew far less. Measured in hours of that company's own income (full units, before bonuses):

| | Stage 1 | Stage 4 | Stage 9 |
|---|---|---|---|
| Shop to IT, before | 33 to 57 | 97 to 167 | 2,300 to 4,000 |
| Shop to IT, now | 45 to 80 | 66 to 116 | 470 to 830 |
| Hotel to Space, before | 66 to 114 | 134 to 254 | 800 to 5,100 |
| Hotel to Space, now | 81 to 160 | 117 to 231 | 800 to 1,650 |

- Expansion prices grow ×2.6 a stage (Space ×2.5, as before). The Shop's 4→5 expansion went from about £287K to about £211K.
- To keep the pace, company openings, unit prices and first expansions cost 45% more (Oil, Airline and Space expansions kept their old base). So stage 1 and 2 expansions cost a little more than before; every later one costs less.
- The company page shows what an expansion is worth: "+£X /h now · +£Y /h when full".
- Why not cheaper still: expansions are the game's main brake. A flat 30 hours of the company's income put 90% at day 19 to 23, even with dearer units.

## How money flows

| Source | Rule | Lever |
|---|---|---|
| Tapping | `tap_base(level) + 0.01% of an hour's income` per tap (1.12.x; was 0.06%; base 4 x 1.7 per level, level cost 1,000 x 3.1 per level); ×3 boost for 60 s, ready again after an hour or after 10 minutes of play, whichever comes first (1.3.x: was 10 minutes of clock; see the boost-chaser below). At most `TAP_CAP_S` (7) paid taps a second, extra taps silently pay nothing; taps never tire (1.11.x, owner: "Tired" removed) | `tap_value()`, `boost_cooldown_left()` |
| Companies | units × unit income × stage multiplier × merger × global bonus | `BUSINESSES`, `stage_mult` |
| Expansions | real-time timers, doubling each stage, max 48 h | `expansion_minutes()` |
| Property | 2.2% of price per hour on average (1.4: 0.8 to 1.2 times that by kind, `RENT_KIND`), improvements add more; 1.4: rent grows 4% for each day you own it (up to double at 25 days) and value 1% a day (up to +25%); days count paid time only | `RENT_PER_H`, `IMPROVEMENTS`, `PROP_*`, `property_rent_growth()` |
| Shares | dividends paid once an hour on the hour at a set rate per share (1% to 5% a day, by the company's yield; `Data.div_yield_day()`, plus bonuses) of the base price, or of the live price when that is lower (1.3.x: a share bought in a dip used to pay up to double); `dividend_rate_day()` is the % a day shown; time away pays missed hours up to the away cap; prices drift slowly back to a fair value; news moves them at once. 1.4: +15% for each day you keep a holding (up to +150% at 10 days; buying more blends the days down), +8% on all for each sector held after the first; those bonuses pay at most 40% of company income, and all dividends at most company income (`DIV_CAP`) | `dividend_rate()`, `share_bonus()`, `SHARE_*`, `DIV_BONUS_CAP` |
| Crypto | random walk with boom and bust phases (no pull home), staking (24 h lock; 1.4: rates x1.5, 2% to 22% a day, riskier coins pay more; all locks together at most 15% of base income, was 5% of income) | `COINS`, `STAKE_CAP`, `STAKE_RATE_X` |
| Converting coins | sell at the usual 0.5% spread, then buy the other coin; nothing gained, so no loop | `convert_coin()` |
| Mining | one pool of miners mining one coin you choose (switch free, any time); a miner earns 4% of its price an hour in £ for any coin (pays back in about a day), capped at 23% of company income after every bonus, the tree's too (never under £2K/h, 1.2; a quarter until 1.8 made power cheap: 5% of mining, see "1.8: cheaper mining power") because a buy-by-payback player let mining outrun companies; each miner costs ×1.7 more, 40 max, which keeps mining to roughly 10 to 25% of income. 1.5.x: a miner that would add nothing (at the cap) can't be bought (a3 M7), unless more miners open the next cooling level; the tree's mining lifts the cap a point for each +100% (a1 M13, whole tree about +10.6 points) | `RIG_*`, `MINE_*`, `miner_block_reason()` |
| Head office | eight one-off upgrades: taps ×1.5, deals 25% sooner, expansions 15% quicker (twice), +1 golden sun a day, locked coins +25%, miners +25%, managers work for free (cost £200M); plus Away time, six steps of +1 h on the away cap (£100K, £500K, £50M, £5B, £500B, £50T) | `UPGRADES`, `AWAY_STEP_PRICES` |
| Auto clicker | 6 levels (1.3.x, owner: "isn't really worth it"): £5K, £60K, £800K, £15M, £500M, £15B for 2, 3, 4, 5, 6, 8 taps a second (1.9.2; was 1 to 6), each worth half a tap (no big taps or Frenzy); only while playing, pauses 2 min after the last touch. 1.5.x (a1 M7): it has its own heat (`AUTO_HEAT` 0.25 a tap, cooling `AUTO_COOL` 0.5 a second, saved); past 1,200 it slows to `AUTO_TIRED_RATE` (2 a second) at full pay, so level 1 never tires, level 6 after about 13 minutes, a higher level never pays less, and it never tires the thumb; reset by rebirth | `AUTO_LEVELS`, `AUTO_HEAT`, `auto_tick()` |
| Selling a company | half its value (value = 60% of what was spent), so always a loss; not while expanding | `sell_business()` |
| Managers | can be switched off (no expanding, no cut) and on again. 1.5.x (a1 M6): while you are away they start an expansion at the moment the away pay would have covered it (pay comes in evenly), not only when you come back; one that would be done within the paid time is done. Time past the away cap never counts (r9), as for a build you start yourself. They take their cut on the away pay too, so switching one on only for the time away pays the cut | `set_manager_on()`, `_managers_away()` |
| Bank savings | 1.4: 0.8% an hour (was 0.2%), capped at 10% of base income (floor £100/h), so the first 12.5 hours of base income saved earn the full rate; nothing while you owe the bank; reset by rebirth | `BANK_*`, `savings_per_hour()`, `savings_rate_now()` |
| Auto deposit | 1.4.x, a switch on the Bank page (off at first, saved, kept by a rebirth). Every `AUTO_DEP_EVERY_S` (60 s) of game time, and once when time away is paid (after the Away card is counted and managers have started their expansions), cash above the reserve goes into savings, up to the full-rate line and no further. Reserve = `AUTO_DEP_RESERVE_X` (1) x the price of the best company buy (`best_buy()`, the same buy the loan hint reads), at least a manager's waiting expansion; with no company or nothing to buy, the next company's price. Never while you owe, never during a casino round (`casino_round_live()`: a Tower climb or Crash round saved with its stake, or an open slot machine or Sun Forge spinning or on autospin; other tables play from chips and are not checked), never a withdrawal, nothing under `AUTO_DEP_MIN` (£1). Moving money is free and pays nothing by itself, so it gives no more than depositing by hand. Total moved: `counters.auto_deposited` | `AUTO_DEP_*`, `auto_deposit_now()`, `auto_deposit_status()` |
| Loans | 1.11.x: up to 12 h of base income (min £5K) on a term of 1, 2 or 4 days (`LOAN_TERMS`: 10%, 20%, 38% held to the end, 3, 6 or 12 payments every 8 h; 10%, 20%, 38%). Interest runs by the hour on what is still owed (each term's `rate_h` is set so held to the end it costs its rate); each payment is the interest so far plus owed / payments left. Pay back any amount any time (`pay_loan()`): interest so far first, then what is owed. At least `LOAN_MIN_FEE` (2%) interest in all. R2: x(1 + heat) interest, where each loan adds 1 heat and it falls 1 every 3 days (`LOAN_HEAT_*`, `loan_heat()`). A clock moved back takes nothing off (interest is kept each tick); a take or an early payment marks the restore guard. Pays for itself when what the whole loan buys earns back all you repay within the term (`loan_payback_days()`: `loan_spend_gain()` plans the loan spent on units, steps and built expansions and the next company, best payback first, at the pace curve halfway through the term; `loan_best_term()`, `loan_worth_it()`; until the speed pass it was the best single buy's payback, which called loans worth it that left you worse off); 1.4 was 120% in 6 payments every 8 h; not while a fixed term runs; cash can go below zero (nothing can be bought then); owing counts against net worth; reset by rebirth | `LOAN_*`, `take_loan()`, `loan_payback_days()` |
| Daily wheel | once a day with the casino open: 5 to 180 minutes of income in cash or chips, about 26 on average (2,610 weighted minutes / 100); a rebirth keeps the day's spin used | `WHEEL`, `spin_wheel()` |
| Golden sun | cash, Frenzy (taps ×5 for 20 s, not on top of ×3) or Rush (×2 income for 10 min, only while open). 1.5.x (a1 L14): a second Rush or Frenzy adds its time on, never cuts a running one short (r10: a reload keeps up to 24 in a row, 4 h of Rush; it kept three) | `SUN_*`, `FRENZY_*`, `RUSH_S` |
| Crits | 4% + 0.2% per level, ×5 | `CRIT_*` |
| Time away | full income, capped at 8 hours (up to 14 with Away time, plus up to 14.75 from the tree). On the PC, Sol left open with nobody there counts as time away too (see "Desktop" below). A clock set back pays nothing until it catches up with the latest time seen; the away card says so once (a1 M11), and that time is trusted at most 7 days ahead (`CLOCK_TRUST_S`, a2 M9, the longest term, so a bigger jump never costs less than a week's), so a phone once set years ahead stalls for a week, never for ever | `OFFLINE_CAP_H`, `offline_cap_h()`, `DESK_*`, `clock_behind_s()` |
| Goals | daily: 1.25 h of income each (12 kinds, only ones you can do now); weekly: 3 h each; monthly: 6 h each (three a month, one always "Play on 12 days"); waits to be claimed, amount fixed when earned. 1.5.x (a1 L16): every reward (goals, medals, calendar, season, days played, the wheel) is sized by company income plus rent, without dividends (`reward_income()`), so late dividends no longer double them | `daily_reward()`, `weekly_reward()`, `monthly_reward()`, `claim()`, `reward_income()` |
| Achievements | 1 h of income each (1.3.x: worth medals now go to £100Qi, 86 in all; 1.7 adds 18 video and app medals, which completion % leaves out) | `_check_achievements()` |
| Rewards calendar | seven boxes, one filled by the first open of each new day: 15, 20, 30 min of income, a Rush, 45, 60, 120 min (about 42 min a day). A missed day just waits. Took the streak gift's place (0.15 h × days in a row, max 7, reset by a missed day); the streak is now a record only. 1.5.x (a3 M6): on a brand-new game the first box waits until the first-time guide ends (same day) | `CAL_REWARDS`, `_fill_calendar()`, `_guide_holds_gifts()` |
| Deals | small, every 12 to 25 minutes of play (time away doesn't count); never pop up, they wait on the Business tab; no buyer deal at a milestone count | `roll_deal()`, `DEAL_EVERY_MIN` |
| Collections, homes, mergers | permanent multipliers | `bonus`, `HOME_BONUS`, `mult` |
| Unit milestones | 5, 25, 50 units of one company: ×1.1, ×1.15, ×1.25 | `MILESTONES` |
| Synergies | one-off buys: a company at stage N lifts another by 20 to 30% | `SYNERGIES` |
| Achievements | +0.2% income each, capped at +15% (reached at 75 of 86) | `ACH_BONUS`, `ACH_BONUS_CAP` |
| Overall dial | all company income × 1.8 (1.4; history 0.8, 0.85, 1.05, 1.35) | `INCOME_SCALE` |

## Guard rails (keep these true)

1. Trading must not beat owning companies. `tests/market_test.gd` measures it: the average return 6, 24 and 72 hours after crash news, pump news and big dips must stay close to the normal return (limits 3%, 5%, 8%). A pull back to a home price made dips bounce by 12%, so coins no longer have one. Random moves go into the fair price itself (a random walk) and the price follows it, so dips are not promises of a bounce. Coin news shifts the coin's long-run anchor too. Re-run the exploit persona after any market change. 1.7 step 3 adds the mood bot and the price-alert check (see "1.7 step 3"), and took out the hidden per-coin trends: after a 10% move they made the next hours likely to go the same way (an alert bot gained 3 to 5% in 6 hours on the old market). 1.7 round 2 (H1): every coin move is fair in money (expected price flat), so a spread of coins rebalanced every day must not beat cash (at most +0.3% a day) and a coin held alone must keep x0.04 over 60 days (Bitcoin x0.5); coins have no floor (a floor is a one-way bet).
2. After any casino bet, no backup saved before that bet can be restored into the same game, with no time allowance (`_guard_strict()`). The same after any trade (shares, coins or property bought or sold, `_guard_trade()`), so a code can't undo a trade that went badly; the automatic dividend buy doesn't count. A backup code never holds a casino round in play or the jackpot salt.
2. Restoring a backup never passes time (so it can't re-roll the market), and a backup can't rewind the game it came from (`user://restore_guard.json`, kept through a reset). Otherwise backup-gamble-restore was a free undo worth +40 to 80% a day.
3. Time away is worked out without the ×2 boost, then only the boosted hours are added back.
4. Selling a unit to a buyer pays a little under what rebuying costs.
5. Staking pays at most 15% of base income across all coins together (1.4; was 5% of income, which the x2 boost doubled).
17. Borrow or save, never both (1.4): savings earn nothing while you owe, a loan can't start while a fixed term runs, a term can't start while you owe.
19. All dividends pay at most company income (1.4); every money figure stays finite and below 1e300.
18. Days kept on shares and property (1.4) count only paid time (`_accrue`: play, and time away up to the away cap), so a clock set forward or a week away ages them by the away cap only. Buying more shares blends the days down; selling all, or selling a property, starts again at 0.
10. Taps: at most 7 paid a second. Tap heat (tired taps paying a tenth after a few minutes of non-stop tapping) was removed in 1.11.x by the owner's choice (save v51 dropped it), so nothing slows a tapping app now; the bug hunt (1.12.x) measured 7 taps a second at about 15 to 35 times idle income, and the owner is deciding whether that stays. Invest goals need a real amount (10 minutes of income or $100).
11. The clock going backwards never re-rolls goals or the streak. Restoring a backup keeps the live market and deal.
12. Golden suns: at most 4 a day, only while playing, worth 10 to 60 minutes of income or a short buff. Buffs end when the app closes and never pay while away.
13. Mining pays at most 23% of company income (1.8, was 25%; floor £2K/h; Better cooling lifts it 5 points a level and the power supply 2 points a level, to 44% with both at the top, and the tree's mining a point per +100%, about +10.6 with the whole tree), after every bonus, the tree's included; a miner that would add nothing isn't sold (unless more miners open the next cooling level); its other limit is price (×1.7 per miner, 40 max). It, counts at most 8 hours while away, and a restore mines nothing.
14. A reset keeps the live market, so reset then restore can't re-roll prices.
15. Setting the clock back pulls short buffs (Frenzy, Rush, x3 tap boost, x2 income boost, Landfall's x2) back with it, in play, while Sol is shut and while a PC's game is away (`_pull_buffs()`; round 16: shut, each start gave the full length again, about x1.95 income for as long as you kept doing it), starts no fixed term while the clock is behind, and pays no time away until it catches up (the latest time seen is pulled back to a week ahead at most once per 30 days played, so a phone once set years ahead isn't stuck for ever, and moving the clock back and forth can't farm it; r10: each new date spent waiting counts as one of the 30, because days played can't rise then). A pull-back also cuts orders, coin locks and terms taken while the clock was ahead to their own length from now (r10).
16. Desktop: open is not playing. No input for 5 minutes (20 with the mouse only moving, 5 in the background or minimised, or a PC that slept) is time away, paid on return under the away cap like a closed phone; the minutes open since the last input count towards that cap. Deals, golden suns, the boost's play wait and the auto clicker count only active time (in front, input in the last minute). A key that taps goes through `key_tap()`: key repeat pays nothing, and keys share the 7 a second and the boost with the mouse.
6. Goals only ask for things that are still possible (no "buy units" when every company is full).
7. Deals and the welcome-back card only appear while the app is open.
8. Rivals stay beaten once passed.
9. Managers stop taking their 10% once a company is fully expanded.
21. The Bot Trader (1.8): its average comes only from the market and its edge, paid on paid time inside a size limit tied to base income; its safety net is a real sale; a rebirth pays it back first; deposits and withdrawals guard backups like trades (`bot_test`).
20. Videos (1.7): edits, uploads, views and sponsor deadlines move by paid time only (the channel's own clock); a recording marks the backup guard, so a code older than it can't come back and re-take a score; the viral roll, titles, trends and sponsors are seeded, never the shared random numbers; pay is fixed at upload (what is shown is paid) under two soft limits (uploads a day, and the share of income videos already pay).

The smoke and stress tests check most of these. Add a test when you add a guard rail.

## How to check a change

1. Run the robot before your change on two seeds and note the milestones:
   ```
   cd game
   SIM_SEED=7  $G --headless --path . -s res://tests/pacing_sim.gd -- 45
   SIM_SEED=99 $G --headless --path . -s res://tests/pacing_sim.gd -- 45
   ```
2. Make the change and run both again.
3. One seed can be a day off by chance (markets are random). Two seeds moving the same way is real. The robot starts from a fresh market (`reset_game(true)`), so the same seed gives the same result every time.
4. The robot plays every daily habit (see "1.6 baseline"). `SIM_PLAIN=1` is the robot before that; `SIM_SKIP=wheel,restock,reinvest,convert` turns single habits off.
5. `SIM_ECO=1` prints, each day, what every use of money pays back next to the best company buy. `SIM_OLDECO=1` is the player who ignores the bank and markets.
6. To isolate a feature, the robot takes a second argument: `nohome` (skip homes), `nodeals` (skip deals and managers) or `nomine` (no mining rigs). `news`, `dip` and `hold` run trading bots that try to profit from news.
7. After any money change also run the greedy player, `SIM_GREEDY=1` (buys miners whenever it can and sells what they dig). Its 90% day must not be earlier than the normal robot's; in 1.2 it was 36.3 for both.

## Casino

- Opens with tree unlock nodes: Sol Casino (6 RBP, linked to the Empire and Hands gates, so a rebirth at £10B reaches it; since 1.9 C2 a first rebirth at £1B gives 51 of the 80 points it takes, with its bonus 204; since 1.11.x one at £100M gives 23, with its x8 bonus 184) for slots, High tables (20 RBP) for roulette and blackjack. Tree nodes last forever; chips do not (they are money). So the casino never touches the first run.
- Chips: bought with cash at the cage, cashed out any time, counted in net worth.
- Limits follow base income (without the x2 boost). 1.11.x (the owner's call): no bet limit, any bet up to your chips (`casino_max_bet()` is your chips). A round's **winnings** are at most 24 hours (`CASINO_MAX_WIN_H`, at least £100K; x2 with the "High roller" keystone): the stake comes back on top (`casino_max_back()`), so a tie gives the whole bet back and a win never pays under the bet, whatever its size (until 1.12.19 the limit cut the stake too). A payout is never more than the game's own pays give, so no return rises above its stated odds; `winlimit_test` plays every game at a tiny and a huge bet. A free spin counts its own bet as its stake, a bought bonus what it has not won back yet. The old max bet, 6 minutes of income (`CASINO_MAX_BET_H`, at least £500, x2 with High roller), lives on as the reference bet (`casino_ref_bet()`): the jackpot counts bets against it (a bigger bet feeds the pot and wins it no more than the reference bet does), chip sizes and the robot's gambler use it. Under the bet a gold note says "Wins capped at £X" when the game's usual big win (`full_pay_x()`: 2x by default, 50x on the slots, 60x on the Forge) would pass the cap, and Max picks the biggest bet that is paid in full; all in is in the typed bet, named so.
- Sun Forge (`tests/forge_test.gd`, 400k spins a mode): base 96.2%, ante 96.1% (free spins 1 in 188 vs 1 in 395), bought feature 98.7% at 97x on the test seed (was 95.7% at 100x; 600,000 features on other seeds average 95.0x, so 97.9%; 1.9.x). Hit rate 30%. Max 5,000x, plus the round cap.
- 1.2 games (`tests/casino12_test.gd`): video poker 9/6 97.7% with the hint strategy (about 99.5% perfect), crash about 97% (max 1000x, crash point fixed at the start); r8: Auto stop pays when the climb passes the target, never at the start (paid early, the button said whether it would win, and cashing out by hand when it wouldn't paid back 139% at 2x and 178% at 10x), plinko 97.9 to 98.3%, races at most 95% a runner.
- Payback, measured by `tests/casino_test.gd` on every build: slots 95.5 to 95.8% (Neon Reef's tumbles and Iron Vault's sticky wild features measured, the rest exact from the reel strips) (bonus buys about 98% since 1.9.x, was about 93%), roulette 97.3% (every bet type, all 37 numbers), blackjack 99.3% with perfect basic strategy over 300k hands. The shoe is a fresh six decks every hand, so counting cards can't win.
- Sic Bo (`tests/casino_test.gd`, every bet exact over all 216 rolls): each bet returns 97.22% (210/216) or 96.30% (208/216) before the 2% jackpot trim. Up to `SicBoMath.MAX_SPOTS` bets a roll.
- Return figures are never shown to players (the owner's call: under 100% puts people off). `Data.CASINO_RETURN` holds them for the tests only.
- Every bet and every payout is saved the moment it happens, before any animation, so closing the app can't undo a loss. A backup can't rewind the game either (restore guard).
- Gambler robot (`SIM_GAMBLE=1`): 40 max-bet spins on Iron Vault (the wildest machine) every session, free spins played out. 90% complete on day 37.5, 38.8, 38.3 and 39.3 (seeds 7, 99, 2024, 5) against 38.5 without gambling. The luckiest seed won £3.8T in all and still finished on day 38.8, so a lucky streak can't skip weeks.
- Jackpot (every game but blackjack and video poker, which pay back about 99% already): the pot is kept in hours of base income (`casino.pot_h`), so it keeps pace with the empire. It starts at `JP_SEED_H` (24 h, never under £100K), each bet adds bet / max bet x 6 min x `JP_SHARE` (0.5%), so a max bet adds 0.0005 h and small bets at the £500 floor can't pump it, and it stops at `JP_CAP_H` (72 h). Chance `JP_CHANCE` 1 in 8,000 bets (1.11.x, was 1 in 12,000: the owner's "slightly better odds"). A bet wins pot x (bet / max bet), so a max bet empties it back to the seed. Wins in jackpot games pay `JP_TRIM` (3% since 1.11.x, was 2%) less (bought features too since 1.11.x: a buy plays for the jackpot like a spin of its price, see Bonus buys below); the Crash and Tower cash-out buttons show the real figure (`casino_net`) and every info sheet says so. Return = base x 0.97 + jackpot share, measured in `smoke_test` with the real pot (1.11.x, before in brackets): a 95.5% game returns 95.71% over 2,320 max bets (the robot's 90 days) and 96.01% over 24,000; a 96.7% game 96.87% to 97.18% (96.8% to 97.3%); a 98.3% game 98.42% to 98.73% (98.4% to 98.8%); a 99% game (Tower's best mode) 99.10% to 99.41% (99.1% to 99.5%). Better odds alone (2% cut) would have put a 99% game at about 100.5% over a long run, so the cut went up a point: every game still pays back under 100% with the jackpot. Normal play stays near the seed: the robot's pot was 25.2 h after 90 days, so a max-bet jackpot is about a day of income and 3 days is a ceiling. Average pot over 24,000 max bets: 27.0 h of income (was 30 h: it is won more often). The roll is seeded by the game start, a bet counter (`counters.jp_n`) and a secret salt (`casino.jp_salt`: set on the first bet, never 0, never in a backup code, re-rolled on every restore, kept through a rebirth), so nobody can work out which bet wins. Only bets of at least 1% of the max bet (`JP_MIN_FRAC`) roll or move the counter, so penny bets can't walk it to a winning roll. The roll is decided when the bet is taken and saved with it, so closing the app can't re-roll it. A won jackpot (`casino.jp_due`) is paid past the 24 h cap when the round ends, or when the lobby opens. The pot goes back to the seed on a rebirth.
- Jackpot near its 72 h cap (checked in 1.12.19, left as it is): a full pot does lift a game over 100% (Plinko from about 35.6 h, 104.6% at 72 h), but it is a rare lucky window, not a steady edge. The pot grows by bets only and a win resets it, so over time the jackpot pays back at most what bets feed it (0.5%) plus the seed (at most 3%): about 99% in all at any bet size or stop rule. Only about 5% of Plinko pots ever reach 35.6 h. A pot at 72 h played until it hits is worth about 36 hours of income, once.
- Jackpot robot (seed 1234, rate rebirths, gambler and loan, 90 days): 90% on day 28.3 and 80.5 (run 2) before and after. The gambler made 2,320 bets, so no jackpot. Luckiest persona (`SIM_JP=1`, a jackpot every 10th session: 6 jackpots worth £2.5Qa, about 30 times normal luck): still 28.3 and 80.5. The casino can't skip weeks.

### Tumbles, sticky wilds and better jackpot odds (1.11.x)

Owner's reference video: tumbles with a growing multiplier meter, sticky multiplier wilds in free spins, and "make the odds for the jackpot slightly better". Each machine's return stays where it was (within 0.3 points); the house still wins on average; the 24 h payout cap and blocked re-rolls are unchanged (every spin, tumble and sticky wild is worked out and saved before the reels move; free spins keep their meter or sticky wilds on disk, `Game.ui.slots_free.fs`, and a backup code still leaves free spins out).

- **Neon Reef: tumbles and a meter** (`SlotMath` `tumble`, `METER_STEP` 0.5, `METER_MAX` 20). Winning groups vanish, cells fall, new ones drop in (never a scatter, so scatters count only where the reels land and the free spin chance stays exact: 1 in 47.4). Each tumble win raises the meter by x0.5 for the next win in that spin (x1, x1.5, x2 ...); a paid spin starts at x1, free spins keep the meter for the whole feature (no flat x2 any more), up to x20. Tumbles and the meter made the cluster pays worth 0.7345 bets a spin (was 0.5367) and a feature 28.6 bets, so every cluster pay was scaled by 0.6439 and the bonus buy repriced:

| Neon Reef | Before | After |
|---|---|---|
| Cluster pays a spin (bets) | 0.5367 | 0.4733 (3.2M spins, 8 seeds) |
| Free spins feature (bets) | 15.77 (10 spins at x2) | 18.79 (meter kept, 640,000 features) |
| Return | 95.52% | 95.55% |
| Bonus buy | 16.1 bets, 97.97% | 19.2 bets, 97.86% (played 97.35% on the test seed) |
| Hit rate | 47% | 47% (casino_test) |

- **Iron Vault: sticky multiplier wilds** (`SlotMath` `sticky`, `STICKY_X` 2, 3, 5). In free spins the reels change to free spin strips with 2 wilds on reel 3 (the paid strips have 3 on reels 2 to 4, and they made a feature worth 394 bets with sticky wilds); each wild that lands carries x2, x3 or x5 (weights 81, 12, 7) and stays for the rest of the feature, retriggers included. A line pays times the sum of the multipliers on the wilds it uses; no flat x2. Tuned so a feature is worth what it was: 15.848 bets measured over 240,000 features on 4 seeds (give or take 0.04) against 15.854 before. The paid game is untouched (worked out exactly from the strips as before).

| Iron Vault | Before | After |
|---|---|---|
| Return | 95.73% | 95.72% |
| Bonus buy (16.2 bets) | 97.86% | 97.83% (played 97.30% on the test seed) |

- **Jackpot odds** 1 in 8,000 (was 12,000), cut 3% (was 2%); see Jackpot above for the measured returns. All the anti-exploit rules stay (salt, `JP_MIN_FRAC`, decided when the bet is taken, the restore guard).
- **Robot, before and after (seed 1, 30 days, 90% day; £10B day; measured on the 1.11.1 economy, before "Faster start"):** normal 20.5 and 20.5 (12.53, 12.53); keen creator (`SIM_VIDEOS=1`) 20.5 and 20.5 (12.75, 12.75); greedy 20.5 and 20.5 (13.75, 13.75): none of them gamble, so nothing moves. Gambler (`SIM_CASINO=1 SIM_GAMBLE=1`, Iron Vault at the reference bet), seeds 1 / 2 / 3: 90% day 20.3 / 20.5 / 21.9 before, 19.9 / 21.8 / 20.8 after (mean 20.9 both); its chips back 84.1 / 92.5 / 79.9% before, 69.2 / 111.0 / 98.7% after (40-spin sessions swing a lot; no shift either way). Luckiest persona (`SIM_JP=1`, a jackpot every 10th session): 9 jackpots both, 90% day 19.8 before, 18.8 after.

### Rakeback (1.11.x)

Owner: "like some real casinos add rake back, figure out the maths, make it once a week that you can claim it, or the user can take 10% less of the rakeback to get it instantly. They should be able to see their rakeback amount go up as they gamble, clearly and simply."

- **Maths.** Rakeback is a share of the house's EDGE on each bet, never of the bet: every `casino_stake()` adds stake x edge x `Data.RAKE_SHARE` (20%). `Data.RAKE_EDGE` is each game's edge at its BEST long-run return (its best mode or bet, the jackpot's share counted: base x 0.97 + about 3.4% in jackpot games), rounded down, so a game played at a worse mode or with capped wins only earns less than 20% of what it really loses. A bonus buy (a stake past one bet that isn't a blackjack double or split: `limit_mult > 1` and not `extra`) uses `RAKE_BUY_EDGE` 1.2% (buys pay about 98%). A bet outside a known game uses the smallest edge (0.4%). For a game whose best return is R, the return with rakeback is R + (100 - R) x 0.2, which is always under 100%.
- **Return per game with rakeback** (best long-run return incl. the jackpot, then with rakeback at full pay): Sun Forge 96.7 to 97.3%, Red Sun Classic 96.3 to 97.0%, Neon Reef 96.1 to 96.8%, Iron Vault 96.2 to 96.9%, Crash 97.5 to 98.0%, Plinko 98.7 to 99.0%, Roulette 97.8 to 98.2%, Sic Bo 97.7 to 98.1%, Blackjack 99.3 to 99.4% (perfect play 99.5 to 99.6%), Video poker 99.5 to 99.6% (perfect play), Races 95.5 to 96.4%, Tower 97.5 to 98.0% (corrected in round 8, below), bonus buys about 98.2 to 98.6% (98.0 to 98.4% with the jackpot at its seed to its average, plus 0.24%; near the 72 h cap about 104%, see Bonus buys below). The highest is 99.6%: the house still wins every game. Claimed early (90%) each figure is a little lower. `rakeback_test` checks every game has an edge no bigger than its listed one and that the best game stays under 100%.
- **Tower's edge (round 8).** It was typed as 0.5%, from a Tower that once paid back 99%. Every cash-out now returns at most 97.00% before the jackpot (worked out exactly from `TowerMath`, the same as Crash), so 97.47% with it and an edge of 2.53%: `RAKE_EDGE` is 2.5. Rakeback on £1,000 staked goes from £1.00 to £5.00 (Crash £4.80), and Tower's return with rakeback from 97.57% to 97.97%. `rakeback_test` now works the edge out from `TowerMath`.
- **Huge bets.** No reference-bet rule is needed: the rakeback follows the edge on the whole stake, and the 24 h payout cap only ever makes a huge bet's edge bigger (an all-in on red whose winnings pass the cap loses more than 2.7%), so its rakeback is an even smaller share of what it loses. The 24 h cap is unchanged; a claim is not a round's payout.
- **Claim, once a week.** The week is the weekly goals' calendar (Monday, local midnight). Saved in the casino record (save v48): `casino.rk` (this week's, still waiting), `casino.rk_wk` (its week) and `casino.rk_ready` (from earlier weeks). On the first look in a new week the waiting part moves to ready. **Claim** pays the ready part in full; **Claim all now** also pays this week's part at `RAKE_NOW` (90%; the 10% is gone, counted in `counters.rake_cut`). Both go into chips. `counters.rake_paid` is the total paid.
- **Guards.** The week only moves forward: setting the clock back keeps the later week, so this week's part waits until that later week has passed (no early free claim). Setting the clock forward a week can release one week's part in full a few days early, worth 10% of that part (the same exposure as the daily wheel; the weekly goals have it too). A claim marks the restore guard like a bet (`_guard_strict()`), so no backup from before a claim can come back to claim again; bets already mark it. A Casino night's chips earn none (they are the house's). A rebirth pays everything waiting into cash first, in full, like the Bot Trader's balance, so it is never lost silently (the Rebirth page's "You lose" line names it with the cash).
- **Shown.** A game's bar has a line under the jackpot, "Rakeback £1,234 ›", updated with the chips after every bet (no per-frame work); a tap opens the card (ready, this week, when it is paid in full, Claim and Claim all now). The lobby has a row under the wallet ("Paid in full in 3 d 4 h" or "£X ready to claim"), the PC floor a Rakeback line under the chips ("£205 · Claim ›", a click opens the card). Every figure comes from `Game.rake_*`, and each button pays its figure (`rakeback_test`).
- **Robot (seed 1, 30 days; 90% day; £10B day).** Normal 14.9 and 14.9 (8.34, 8.34); keen creator (`SIM_VIDEOS=1`) 14.5 and 14.5 (8.53, 8.53); greedy 14.9 and 14.9 (9.34, 9.34): none of them gamble, so nothing moves. Gambler (`SIM_CASINO=1 SIM_GAMBLE=1`, Iron Vault at the reference bet; it claims what is ready every session), seeds 1 to 5: 90% day 14.8 / 15.3 / 15.9 / 15.8 / 15.8 before (mean 15.5), 14.5 / 14.9 / 15.3 / 15.5 / 16.5 after (mean 15.3); its chips back 73 / 87 / 89 / 63 / 78% before, 75 / 116 / 93 / 61 / 76% after (rakeback included), rakeback claimed 0.03 to 0.45% of stakes (most is earned in the last week, when bets are biggest, and still waits at day 30). Luckiest persona (`SIM_JP=1`): 90% day 14.3 before, 14.5 after. Claiming everything early (`SIM_RAKE=now`, seed 1): 15.3, rakeback 0.61% of stakes (the vault's 3.7% edge x 20% x 90% = 0.67%). The gambler's path splits from the first claim (the chips change what it buys next), so seeds move by luck, not by the rakeback: it is at most 0.74% of what is staked. The casino still can't skip weeks.
- **Exploit persona.** Farming by huge bets: no gain (above). By bonus buys: a buy earns at 1.2%, less than any spin. By restores: refused after a bet or a claim. By the clock: back gives nothing, forward at most 10% of a week's part once. By a Casino night: none. By a rebirth: paid into cash that the rebirth then takes, never into the next run. By hedging (red and black on one spin): it loses 2.7% for 0.42% back. Nothing beats the edge.

### No bet limit, typed bets, a bonus picker (1.11.x)

Owner: "Remove limits from betting ... Allow users to just type the amount they want to bet. When buying a bonus on slots, let them choose from a range of amounts."

- Built as option A (agreed with the coordinator): no bet limit, the 24 h payout cap kept. Bets: tap the amount to type one ("5000", "2.5M", "1t", "max" = the biggest bet paid in full, "half", "all"), a clear line under the box, never a pop-up. The Bonus buy offers up to 6 spin bets you can afford (plus Other bet); the price is the bet x the machine's multiple; the old "held to its price in max bets" rule is gone (you can't spend more than your chips).
- Exploit check (real `casino_stake` / `casino_pay`, 10 days of income in chips): all in on red 5 times keeps 0.2% on average (a win pays at most 24 h); martingale on red, 1 h base, 60 rounds: 52%, never doubles; Iron Vault at 10 h a spin, 200 spins: 12% (1.5% of runs doubled); bonus buys nearly all in, 5 times: 12%; red at 12 h (the biggest bet paid in full) until +48 h or -96 h: 90.5% on average, but half the sessions end 2 days of income up. The old 6 minute cap never got there in 5,000 bets. So nothing beats the edge, backups still can't undo a bet (restore guard), and gamblers now swing by days of income per session both ways.
- Robot: its gambler bets the reference bet (unchanged), so the pace check is unchanged.

### Neon Reef: 8 x 6 with cluster pays (1.11.x)

History: the tumbles and meter (above) later replaced the flat x2 free spins and repriced the buy (now `SlotMath` `bonus_buy` 23.8 bets); the table below is the grid change on its own.

Owner: "Change Neon Reef in the casino from 5 wide by 3 high to bigger, maybe 8 by 6."

- 8 reels of 6 rows; no lines. Each of the 48 cells is drawn on its own from `SlotMath.THEMES["neon"]["weights"]` (sun 4, crown 5, bar 6, seven 7, bell 9, cherry 10, lemon 9.6, wild 1, scatter 0.64). 5 or more of one symbol touching side by side pay `cluster[symbol]` x the total bet x `CLUSTER_GROW` (5 cells x1 up to 15+ x50); a wild joins any group. Scatters, 10 free spins at x2, retriggers, the 500x cap and the bonus buy (16.1 bets) are unchanged.
- Tuned in a numpy model (3 million spins) and checked in the game's own code (`casino_test`, 300,000 spins, seed 1234):

| Neon Reef | 5 x 3, 20 lines (before) | 8 x 6, clusters (after) |
|---|---|---|
| Return | 95.52% (exact) | 95.52% (cluster pays measured, scatters and free spin chance exact) |
| Played (casino_test) | 95.53% | 94.26% (free spin luck; Classic reads 96.46% on the same run) |
| Hit rate | 48.7% | 47.0% |
| Free spins | 1 in 48 | 1 in 48 (exactly 1 in 47.4) |
| Bonus buy return | 98.29% | 97.97% |
| Biggest in the run | 206x | 208x |

- Saves: nothing new is saved. Its bet is still stored as a line bet (a twentieth of the total), so a saved bet and free spins in play load as before.
- The robot plays Iron Vault only, so the pace is unchanged.

### Autospin stops only for big things (1.10.x)

Owner: autospin should only stop on free spins or a win "quite a lot more than the bet", with an "Auto till free spins" option.

- `Data.AUTO_STOP_BIG_X` (20): a count of spins (10 to 100) stops on free spins or a win of 20x the total bet (was 50x on the slots and 15x on the Forge; free spins stopped only "Until free spins" on the slots). `Data.AUTO_STOP_HUGE_X` (50): "Until free spins" (now on the Forge too) stops only on free spins or a 50x win. Both stop on a jackpot (1.11.x review: it used to spin on behind the jackpot show), no chips or Stop. `CasinoGame.auto_stop_reason()`, checked in `slots_ui_test` and `forge_ui_test`.
- No odds, prices or payouts change: autospin plays the same paid spins a tap does, so the casino maths tests and the robot (which never autospins) are unchanged. No new saved field: the mode is picked from the Autospin sheet each time, as before.

### Bonus buys: more spins sometimes, and the jackpot (1.11.x)

Owner: show the real price, let buys win and feed the jackpot like a base bet, spin the reels to land the scatters, and sometimes give more spins.

- **Spins decided at the buy.** `Game.bonus_buy_pick()`: the usual count 80%, the next 15%, the top 5% (`Data.BUY_SPIN_ODDS`). Slots `SlotMath.BUY_SPINS` 10 / 15 / 20 (3, 4 or 5 scatters land; a buy pays no scatter pay, as before); Sun Forge `ForgeMath.BUY_SPINS` 15 / 20 / 25 (4, 5 or 6 sigils land and pay 3x / 5x / 100x, as in play). Seeded by the game start, a buy counter (`counters.buy_n`) and the jackpot's secret salt, rolled after the price is taken and saved with the spins (`Game.ui.slots_free.left` and `.n`), so closing the app, a backup code or a restore can't roll it again (a code still leaves free spins out; the restore guard still covers the bet).
- **Prices re-tuned so each buy pays back what it did before the jackpot** (about 98%): what a feature of each length pays, in total bets, x2 spins exact and in proportion to their count, tumbles and sticky wilds measured (40,000 Neon Reef and 80,000 Iron Vault and Sun Forge features of each length on 4 seeds):

| Machine | 10 / 15 / 20 spins (Forge 15 / 20 / 25, with sigil pay) | Average buy | Price, before the jackpot |
|---|---|---|---|
| Red Sun Classic | 16.36 / 24.54 / 32.72 | 18.40 | 18.8 bets (was 16.7), 97.9% (was 98.0%) |
| Neon Reef | 18.79 / 35.57 / 57.10 | 23.22 | 23.8 bets (was 19.2), 97.6% (was 97.9%) |
| Iron Vault | 15.85 / 28.18 / 41.96 | 19.00 | 19.4 bets (was 16.2), 97.9% (was 97.9%) |
| Sun Forge | 95.0 / 156.0 / 323.0 | 115.6 | 118 bets (was 97), 97.9% (was 97.9%) |

- **The jackpot, like a base bet.** The price is staked as one bet of its size (`casino_stake(cost, mult)`, jackpot on): it rolls (if at least `JP_MIN_FRAC` of the reference bet), feeds the pot by the reference-bet rule (no more than a reference bet does), and wins pot x min(price / reference bet, 1). Its free spins' wins pay `JP_TRIM` (3%) less, like every spin. A roll is worth pot hours / 800 of each pound staked up to one reference bet (1 in 8,000, per 0.1 h of income). So a buy pays (worked out, printed by `casino_test`): 97.9% x 0.97 + 3.0% = **about 98.0% at the 24 h seed**, 98.4% at the 27 h average pot, 100% at about 40 h, and **about 104% at the 72 h cap** (Neon Reef 97.6 / 103.6%). The owner accepted a buy going a little over 100% near the cap; every jackpot game does the same (a 99% game is about 105% there) and normal play keeps the pot near the seed (25 h after the robot's 90 days). `casino_test` fails a buy over 99% at the seed or 105% at the cap. A bigger buy than the reference bet wins no more of the pot, so its share drops.
- Shown = paid: the Bonus button and card show the price (spin bet x the multiple from `SlotMath`/`ForgeMath`), and `slots_ui_test` checks the price taken is that figure.
- Robot: it never buys a bonus or autospins, so the pace can't move (seeded week in `check_all.sh` unchanged).

### Bonus buys pay a little more (1.9.x)

History: since 1.11.x a buy plays for the jackpot (see the section above), and the prices moved with the tumbles, sticky wilds and 10 / 15 / 20 spins; the outside-the-jackpot rule below no longer holds.

Owner: the Bonus buy-ins "don't seem to pay really good, ... make them pay a little more".

- Slots (exact, `SlotMath.theoretical()["bonus_rtp"]`, 10 free spins at x2 with retriggers, worth 16.36 / 15.82 / 15.85 total bets): the price is now 16.7 / 16.1 / 16.2 bets (was 17.5 / 17 / 17), so Red Sun Classic 97.99% (was 93.51%), Neon Reef 98.29% (93.08%), Iron Vault 97.86% (93.26%). The base game's return is unchanged (95.75 / 95.52 / 95.73%).
- Sun Forge: `BUY_X` 97 (was 100). A bought feature plus its 4-sigil pay averages about 95.0x the bet (600,000 features on three seeds: 95.30, 95.01, 94.65x, each give or take 0.23), so 97.9% (was about 95.0%). The test seed (20,000 features) reads 98.66%. Base and ante unchanged (96.22 and 96.13%).
- Bought spins are outside the jackpot: the buy neither rolls nor feeds the pot (`casino_stake(cost, ..., false)`), and its wins pay in full (`casino_pay(x, false)`; free spins won in play keep the 2% share, as part of the base game). So the figures above are what a buy really pays, whatever the pot holds. Why: a roll is worth pot hours / 1,200 of each pound staked up to one max bet (1 in 12,000 for the pot, per 0.1 h of income), 2% at the 24 h seed and 6% at the 72 h cap. Kept in the jackpot, a 98% buy would have paid 96.0% + 2% = 98.0% at the seed but 100% or more once the pot passed about 47 h, and 102% at the cap.
- Cheat check (an exploiter's list): bet size can't change during free spins (the bet bar is locked, the spins use the saved line bet) and a buy is refused while spins are left; autospin doesn't touch a feature; the Forge settles the whole feature at the tap and the slots save each spin's count and pay before the reels move, so closing the app can't re-roll; a rebirth drops spins from an earlier run. **Found and fixed:** a backup code (or an older copy, or the PC's kept-up-to-date backup file) carried the free spins in play, and spins don't count as a bet for the restore guard, so buy, make a code, play the spins, restore and play them again until a good run. A code now leaves them out and a restore keeps the live count, like a Tower or Crash round (smoke `_fixwave`). No tree node or the Casino company changes what a game pays (High roller only doubles the limits; the company's edge is its own income), so nothing stacks on the buy. The round cap (24 h of income a payout) only ever lowers what a big Forge feature pays at a high bet.
- Robot: it never buys a bonus (its gambler spins the vault slot at max bet), so the pace can't move: seed 1, 30 days, before and after: `SIM_CASINO=1` £10B day 13.52 and 13.52, 90% day 21.9 and 21.9; normal £10B 13.34 and 13.34, 90% 21.8 and 21.8.

### Casino night (C5, 1.9)

- At the first £100M of net worth (`Data.NIGHT_NEED`; £1B before 1.11.x, where the first rebirth opened) in a first run with the casino not owned, one free visit is offered: a dot on Items, a Next line on Earn and the Items row all open it. Taking it gives a pile of chips worth 10 minutes of income (`Data.NIGHT_MIN`, `night_pile()` = the wheel's hour x 10 / 60, whole pounds, fixed at the tap in `casino.night_given`).
- Since round 8 a night's rounds stay out of your casino stats (bets, wins, biggest win, each game, the day chart). Figures saved before that are left as they were.
- The chips are the house's. While it is on, `casino_open()` is true (the games play) but `casino_full()` is false: no Buy chips, no hand Cash out, no daily wheel, no Casino company, no High tables. Leaving (the back button, another section, or the casino screen gone for three ticks) or running out of chips ends it (`night_end()`): what is left comes back as cash, **never more than the pile**, and any Tower or Crash round in play is dropped. So the night is worth at most 10 minutes of income, once, and gambling can only lose some of it (the exploit check is smoke `_c5`: 50 times the pile still pays back the pile).
- Once only: `casino.night` is 0 not yet, 1 offered, 2 in play, 3 done. It lives in the casino record (save v42), is kept by a rebirth (with `night_given`), and the offer needs `rebirths() == 0`, so a second run never has it. A rebirth during a night ends it first.
- Old saves (v40 and older) load with no night; one still in its first run and past `NIGHT_NEED` is offered it once on the next tick, the same small gift. A save in a later run never is.
- Robot (seeds 1 and 2, 40 days): the robot does not visit the night, so £10B and 90% days are the same before and after (13.52 / 21.9 and 13.34 / 21.3). The most a player gains is 10 minutes of income once, about 0.01 of a day at £1B.

## Casino company (house edge)

Owner: "Add a casino business maybe? The user can set stuff like house % ... fewer people go to that casino ... Maybe there is a sweet spot, but don't tell the player where." Later: it opens with the Sol Casino node (`u_casino`), not by price.

- Tree content like Frontier: listed after the hotel (`Data.GAMING`, id `gaming`), never in completion %, nor the company, manager, full-house or expansion medals. A first run never has it.
- Price: opens at £3.6M, tables £1.2M (x1.13 each), expansion £12M x2.6, 20 min first. At the sweet spot, settled, a table earns 12,000 a unit (1% of its price an hour before bonuses; 1.5.x a1 M8, was 6,000 and 0.5%, the lowest of any company, a trap), still below the hotel's and TV station's 1.6%.
- Income = visitors x stake x edge: `Data.edge_pay(edge, sweet, level)` = edge x min(level, draw(edge)) / (sweet x draw(sweet)), draw(e) = exp(-(e / sweet)^2 / 2). Exactly 1 at the sweet spot once settled, below 1 everywhere else (half the sweet spot about 0.73, double it about 0.45, 1% or 40% about 0.1 to 0.2).
- Sweet spot: a whole per cent from 8% to 22%, from `house_seed` (save v25). New games roll it from their start; an old save or backup gets `_house_seed_for(started_at)`, so the same code always gives the same spot. Kept by a rebirth and in backup codes, never written to the log or shown.
- Visitors leave at once when the edge goes up and come back slowly when it comes down (`VIS_TAU_S` 2 h, most of the way in 6 h), by paid time only (play, and time away up to the cap). An hourly swing of up to 10% (1.5.x, was 3%; seed and hour only, the same at every edge, never above 1, so the average pay is 5% under the settled best). Visitors read rounded to two figures (`house_visitors()`), and `house_compare()` says whether the edge before earned more, less or about the same as this one once it has been settled for 2 h. The edge changes once every 2 h (`EDGE_LOCK_S`, clock set back doesn't open it); the page steps a draft with - and +, then Set.
- Upgrade steps are priced as if the casino were at its best, so starving it never makes them cheap.

Robot (the worst case: it sets the save's true sweet spot the moment it opens the company; `SIM_CASINO=1` owns the node from day 0 so the first run has the company; `SIM_NOGAMING=1` is the same without the company). £10B day / 90% day, 30 days:

| Seed | Node, no company | Company, 1.5% (18,000) | 0.83% (10,000) | 0.5% (6,000, shipped) |
|---|---|---|---|---|
| 1 | 12.34 / 18.8 | 11.52 / 18.8 | 11.75 / 18.8 | 11.75 / 18.8 |
| 2 | 11.75 / 18.5 | 11.34 / 17.8 | 11.52 / 18.5 | 11.75 / 18.8 |
| 3 | 11.34 / 17.8 | | | 11.75 / 18.8 |
| 4 | 11.34 / 18.5 | | | 11.94 / 18.8 |

- Careful player (`SIM_CAREFUL=1`: casino units by payback only, never its expansions or a manager for it), seeds 1 to 4: £10B 11.75 / 11.94 / 11.75 / 11.75, 90% 18.5 / 18.8 / 18.8 / 18.8 (average 11.80 and 18.73 against the control's 11.69 and 18.4). Seed 1 is ahead of its control (11.75 against 12.34, 18.5 against 18.8), the others behind: one seed moves up to a day either way by chance.
- Open: 25% complete comes 0.4 to 0.7 days sooner on three seeds of four (average 6.85 against 7.05, both robots); every later milestone is later on average.
- Even below its peers per £ the company sped the robot up at 1.5% and 0.83%: one more ladder of units at x1.13 each makes the marginal unit cheaper. At 0.5% the average over four seeds is later on every milestone but 25% (25% 6.85 against 7.05, 50% 11.6 against 10.6, 75% 15.7 against 15.5, 90% 18.8 against 18.4, £10B 11.8 against 11.7).
- Normal robot (no node), before and after: identical (seed 1: 11.52 / 18.5; seed 2: 11.75 / 18.5).
- Rate-rebirth robot (60 days, seeds 1 / 2): first rebirth unchanged (day 37.8 / 37.3). Run 2 reaches £10B on day 43.3 / 42.8 (before 42.9 / 42.8); on seed 1 it reaches 50% and 75% a little sooner (42.5 and 44.5, before 42.8 and 45.3: as on first-run seed 1, where it bought property, items and homes sooner, not more income). A robot artefact follows: the rate rule rebirths early for few RBP (+117 / +20, before +1,514 / +1,523 on day 58.8 / 58.5), so later tree measurements with this robot are not comparable with older ones.
- Exploit checks (smoke `_house`): every two-edge pattern (1% and 40%, around the sweet spot, every 2 to 12 h, 72 h each) earns at most 0.93 of sitting at the sweet spot; a 1% crowd can't be kept by jumping to a dear edge; time away pays the visitors' real path over the capped time; locks, clock back, damaged values, save and load, backup and restore (no re-roll), an old save, rebirth and a reopened casino are all checked.

## Rebirth and the RBP tree

- Rebirth once a run has added £1B to its net worth (`REBIRTH_MIN_NEXT`; it was £10B until 1.9 C2); the first run only £100M (`REBIRTH_MIN`, 1.11.x faster start). RBP = 10 × cube root of (net worth gained ÷ £10B, `RBP_REF`), +RBP nodes up to +50% (shown x10 and a tenth more since 1.8.2, so £1B gives 51, £10B 110). So £10B gives 10, £10T 100, £10Qa 1,000 (before the x10). Past 1,000 RBP it grows with the 9th root instead (`RBP_SOFT_CAP`, 1.2; 400 since the C2 bonus, so past £640T; 490 since 1.11.x, past £1.2Qa): a player who waited months used to get 87,000 RBP, the whole tree at once; now about 4,400 (before the x10). The first two rebirths pay a bonus (`REBIRTH_BONUS`, see 1.9 C2 below).
- Only what the run adds counts (1.4.x fix): the tree's start cash (up to £728B with every "start" node) is taken off net worth before RBP are worked out (`run_gain()`, `run_start_worth()`; the start cash is kept in `counters["run_start_cash"]` at each rebirth, and an older save works it out from the tree). Before, a run that started above £10B could be reborn again at once for 39 to 62 RBP a tap. Honest play is unchanged: £10T earned still gives 100, and late runs end near £100Qi, so £728B is lost in the rounding. Smoke `_rbfix` checks no rebirth on the start cash alone, nor after spending all of it at once.
- Rebirth clears money and assets (`REBIRTH_RESET`), including rewards not yet claimed, the waiting deal and the daily gift, so nothing is carried into a new run. It keeps the market, achievements, stats, settings, goal and streak timers and the tree (`REBIRTH_KEEP`). An unfinished "Earn £X" goal is set again from the new income (`_redo_earn_goals()`), and the day's wheel spin stays used.
- Once the whole tree is owned (`tree_complete()`), rebirth still opens (1.5.x, a6 #2: with the cheaper tree an old save could own it all and hit a dead end). It resets the run as before; its points are kept as spare points for any nodes added later. Next step never suggests it then, and the robot doesn't take it (`SIM_TREE=all` stays one run that never ends). RBP is clamped before it becomes a whole number, so an edited huge net worth can't wrap below zero.
- The tree: 669 nodes since 1.4. 1.5.x (owner: the whole tree in 2 to 3 months, not about 400 days): every node costs `PRICE_BASE` 2 x `PRICE_GROWTH` 1.10^(depth - 1), notables x2, keystones x4, one gentle curve from the centre out, and never more than its old price; 12,301 RBP in all (was 256,189, of which the outer tree was 237,000; every Rim node sits at one depth, so none is cheaper than the node it hangs from). Old saves get what they paid over the new price back as free RBP (`rbp_spent()` reads today's prices; smoke `_w2fix` checks no node got dearer). See "Whole game, 100%" below. Before 1.5.x: 256,189 RBP in all. 1.2 to 1.3: 229 nodes (a 9-node deep path on every branch, ~19,000 RBP in all); before that 157 nodes plus Sol (8 branches, a ring of gates, 8 bridges, 24 notables, 16 keystones, 5 unlocks), 7,509 RBP in all.
- Unlock nodes (gold stars, 3 slots still free for future unlocks): Sol Casino 6, High tables 20, Island estates 45 (3 properties £50B to £160B), Relic hunters 50 (a 7th collection, £2B to £2T, +8% when complete), Frontier 60 (Fusion plant £1.5T and Orbital yards £20T, about 2% of price an hour per unit like Space launch). Their content is never counted in completion % or achievements (`businesses()`, `property_count()`, `collections()` are the lists in play; completion uses the base lists). Cost (1.5.x) = 2 × 1.10^(depth - 1), notables ×2, keystones ×4, never more than the old 3 × 1.32^(depth - 1) (inner tree) or the 1.4 path prices (outer tree). Effects of one stat add up (never multiply each other). The tree is not part of completion %, so the pace targets above are for the first run.
- Guard rails it moves: away cap up to +14.75 h, two more golden suns a day (so 7 at most with Head office), big taps ×10 with Thunder taps, managers' cut 0 with Loyal staff.
- 1.5.x (a1 M13): no node is dead any more. RBP bonus adds to exactly its +50% cap (Reborn +11%, was +20%), expansion speed to its 50% (Fast crews 14%, was 15%), start level to level 25 (Born ready +8, was +10), and the tree's mining lifts the mining cap (see "How money flows").
- Robot (`SIM_REBIRTH=never|asap|patient|rate`, 240 days, seed 1234):

| Policy | Result |
|---|---|
| never | identical to before (first run 90% day 37.9) |
| asap (rebirth at £10B) | 10 RBP a run, runs of about 20 days, 21 nodes by day 180. A trap, on purpose |
| rate (rebirth when RBP per day stops rising; since 1.9 C2 the Good time marker) | 1.2 (229 nodes, RBP soft cap): 1st rebirth day 207.9, +5,981 RBP, 185 of 229 nodes. Before 1.2: day 118, +87,446 (the whole tree). Older: day 70, +921 |

- The rebirth card shows what ten times the net worth gained this run would give, so waiting is visible. 1.9 C2: a forecast instead, "Now: 110 points. At £1T: 510 points (+364%).", and a Good time marker (see "1.9 C2").
- With the unlock nodes (Frontier raises late net worth a lot): never-rebirth run unchanged; rate robot rebirths on days 70, 115, 136, 159, whole tree day 158.5 (was 163). Gambler + rate: whole tree day 169.8, so the casino slows the tree, never speeds it.

## Whole game, 100% (1.5.x: 2 to 3 months)

1.5.x (owner: "make the outer rings cheaper so the whole tree takes about 2 to 3 months"). `SIM_FULL=1`, `SIM_REBIRTH=rate`, with every 1.5.x change in (half taps too). The first run is long for this robot now (its rate rule waits for RBP per day to stop rising, and half taps make that later), so most of the tree comes in the last month:

| Tree prices | Total RBP | Seed | 1st rebirth | Whole tree | 100% | Rebirths |
|---|---|---|---|---|---|---|
| Before (1.4), old taps | 256,189 | 1 | 16.5 (+40) | 403.3 | 412.3 | 131 |
| Inner x0.5, outer x0.125 | 39,261 | 1 | 43.8 (+1,176) | not by day 105 (13,274 RBP; stopped) | | |
| Inner x0.33, outer x0.08 | 25,357 | 1 | 43.8 | not by day 101 (14,516 RBP; stopped) | | |
| Inner x0.25, outer x0.05 | 16,733 | 1 | 43.8 | 94.3 | 106.9 | 11 |
| Curve 2 x 1.12^d | 18,189 | 1 | 43.8 | 87.8 | 99.9 | 11 |
| **Curve 2 x 1.10^d (shipped)** | **12,253** (12,301 with the Rim at one depth, +0.4%) | 1 | 43.8 (+1,176) | **78.8** | 95.9 | 8 |
| **Curve 2 x 1.10^d (shipped)** | **12,253** (12,301 with the Rim at one depth, +0.4%) | 2 | 41.8 (+1,164) | **77.5** | 98.9 | 9 |

- The scaled versions made outer nodes cheaper than the inner ones next to them; the curve keeps prices rising outwards. With the curve the inner tree (old 18,847 RBP) costs about 1,700, so the first rebirth buys most of it and later runs start strong.
- 100% still needs "Net worth £100Qi" in the final run, about 2 to 3 weeks after the tree.

### Before 1.5.x (1.4.165, measured; fixed in 1.4.x)

Owner: "how long would a normal player take to buy the whole tree and unlock everything?" `SIM_FULL=1` is the completionist: it plays as the normal robot, and once a run has its 6 mergers it sells a quarter of the mined coin until crypto profit passes £1B and buys any synergy that is ready and under a fifth of cash (real `sell_asset` and `buy_synergy` calls, no shortcut). It stops when the whole tree is owned and `completion()` is at its ceiling, and prints `GAPS` (what is still missing). Rebirths by the `rate` rule (rebirth once RBP per day of the run stops rising), 730 days at most.

| Player | £10B | 1st rebirth | 335 of 669 nodes | Whole tree | Rebirths | Completion ceiling |
|---|---|---|---|---|---|---|
| Normal, seed 1 | 11.5 | 16.5 | 145 | 399.5 | 129 | 408.9 |
| Normal, seed 2 | 11.9 | 18.8 | 146 | 399.5 | 130 | 408.9 |
| Normal, seed 3 | 11.3 | 21.3 | 155 | 409.3 | 131 | 418.9 |
| Normal, seed 4 | 11.5 | 18.8 | 149 | 402.5 | 135 | 411.9 |
| Normal, seed 1, runs from 1 day (`SIM_RATE_MIN=1`; 0.5 the same) | 11.5 | 16.5 | 145 | 369.9 | 142 | 379.9 |
| Heavy (six 30 min), seed 1 | 4.7 | 20.3 | 72 | 255.8 | 101 | 262.9 |
| Once a day, seed 1 | 25.8 | 83.8 | 301 | not by day 730 (627 nodes, 159,511 of 256,189 RBP) | 85 | not reached |
| Normal, `patient` rule, seed 1 | 11.5 | 11.5 | not by 730 | not by day 730 (253 nodes) | 14 | 222.9 (run 14) |
| Normal, never rebirths, seed 1 | 11.5 | never | never | never | 0 | not by day 150 (99.77%) |

- **Fixed: 100% couldn't be reached.** The "10 head office upgrades" medal counted `upgrades`, but Head office has 8 (Away time steps are counted apart). It now asks for `Data.UPGRADES.size()` (8) and keeps the id `office_10`, so saves keep it. Smoke `_rbfix` checks every count medal against Data (companies, properties, collections, mergers, homes, managers, level, synergies, full companies, Head office, rivals, expansions).
- **Fixed: rebirth could be repeated on the spot.** From about a third of the tree a new run started with more than £10B cash (£184B, later £728B), so each tap of Rebirth gave 39 to 62 RBP with no play. RBP are now paid on the net worth the run added (see "Rebirth and the RBP tree").
- **After the three fixes** (`SIM_FULL=1`, `rate`, 730 days):

| Player | 1st rebirth | Whole tree | 100% | Rebirths | Ceiling |
|---|---|---|---|---|---|
| Normal, seed 1, before | 16.5 | 399.5 | never (99.88%) | 129 | 99.88% |
| Normal, seed 1, after | 16.5 | 403.3 | 412.3 | 131 | 100% |
| Normal, seed 2, before | 18.8 | 399.5 | never (99.88%) | 130 | 99.88% |
| Normal, seed 2, after | 18.8 | 406.3 | 415.5 | 132 | 100% |

  The tree is 4 to 7 days later because the tree's mining bonus now stays inside the cap: the runs part at rebirth 3 (day 71), long before any run starts above £10B (the rebirth fix takes at most £728B off runs that end near £100Qi, so honest RBP barely move; first rebirths are identical). The table above is from before the fixes.
- **The tree is the bottleneck.** Late runs give about 2,100 RBP each (the soft cap). The `rate` rule waits at least 2 days a run (`SIM_RATE_MIN`, default 2), so late runs take about 2.2 days and the normal player earns about 700 RBP a day and rebirths over 100 times; with 1-day runs it is about 1.5 days a run and the tree a month sooner. The last 19 nodes (the dearest outer ones) took the last 75 days. The final run then needs about 9 days to win "Net worth £100Qi", always the last medal.
- Once a day earns about 360 RBP a day late on, so the tree would take about 2.7 years.
- The `patient` rule (rebirth when the run gives as much RBP as all earlier runs) stalls: past the soft cap doubling RBP needs 512 times the net worth, so it waited 97 days for rebirth 14 and never rebirthed again (pending 6,643 against 14,091 earned).
- A run that never rebirths stops at 99.77%: "Net worth £100Qi" needs about £1Qi more a day for years (£486Qa on day 100, £1.33Qi on day 150), so roughly 12 years.
- Fixed: mining passed its 25% share. The tree's miner bonus multiplied after the cap, so mining ran at 38% to 62% of company income on days 60 to 64 of seed 1 (and up to 3 times all income just after a rebirth, before companies grew back). The bonus now counts before the cap (`_mine_boosted()`), so mining stays at most 25% of company income (40% with Better cooling); after the fix the robot's mining never passed 34% of all income.
- No overflow: net worth peaks around £100Qi in the final run and £10Sx on the stalled patient run, all finite.

## Open questions for the owner

- 1.3.x: dividends compound. The robot reinvests and, from about day 35, its dividends pass its company income (day 45: £67T an hour against £27T), growing about 15% a day. Paying on the lower of base and live price cut that from £407T (yield up to 32% a day) but the curve is still a curve. Ended in 1.4 by the dividend cap (below).
- Tap levels: from about level 11 a level costs 60,000 times or more what it adds a tap (min-maxer). The owner chose to keep tapping as it is; no hint yet.
- The auto clicker shares the tired-hands heat (`AUTO_HEAT` 0.25 a tap) since 1.3.x, so long sessions tire it too.

- 1.2: the rate robot waits until day 208 for its first rebirth and then buys 80% of the tree at once. A steeper cap or dearer deep nodes would spread the tree over more rebirths; not changed yet.

- After the whole tree RBP had nothing to buy. Done in 1.10: Mastery ranks (see "1.10 B1").
- 1.10 play test, left for 1.10.x (owner): (1) two devices on one cloud code can each gamble and keep the luckier game (the conflict guard asks which to keep); stopping it needs dice fixed per saved state, which clashes with re-salting on restore. Round 16: a bet left in play no longer stays beside another device's unspent chips (a code says which waiting rounds its game paid for, `ui.paid`, at most 10 short stamps). One gap is left: a device still on an older Sol sends no stamps, so its total bet is compared instead, and betting as much there in all gets round it; refusing those codes would cost honest players their climb. (2) PC only: `casino.jp_salt` sits as plain text in save.json, so a script could tell when the next jackpot bet wins; the fix is to keep the salt out of the save.
- 1.10 play test, fixed: a bonus buy (slots, Sun Forge) is held to exactly its price in max bets (it allowed one bet more, about 6% over).
- The once-a-day player loses a lot to the 8-hour cap. Options: raise it, or pay a smaller rate beyond it.
- 1.9 play test: Landlord (rent x2.5, companies x0.85, +10% points) beat Calm by about 3% income once every property is owned (rent 11% of income). Done in 1.10: rent x2.0 (owner), see "1.10: Landlord and the megaproject clock".
- 1.9 play test: setting the phone's clock forward finished a megaproject stage early. Done in 1.10 (owner): a build moves on by the away cap only, see below.

## Time to £10B by how you play (1.3.x)

Seed 1, every 1.3.x change in (fix wave, below):

| How you play | Day net worth reaches £10B |
|---|---|
| a 1-minute visit every 11 minutes, 7am to 10pm (`SIM_CHASE=11`) | 5.4 |
| six 30-minute visits (`heavy`) | 5.6 |
| six 10-minute visits (`six`) | 7.4 |
| every 4 hours round the clock (`alarm`) | 7.6 |
| a 1-minute visit every 30 minutes (`SIM_CHASE=30`) | 8.8 |
| four short visits (normal robot) | 15.3 to 15.5 |
| one 15-minute visit a day (`once`) | 29.8 |

## Time to £10B (1.2, corrected robot)

The robot now tires like a thumb (heat) and gets the tap boost for only its 60 s of taps (before, every tap of a visit was boosted, which made tapping look three times stronger). With that fix the normal robot (4 short visits) reaches 90% on day 38.3 and 37.9 (seeds 1234, 99), the top of the target range; greedy miner 38.9.

| How you play (`SIM_SCHED`) | Day net worth reaches £10B |
|---|---|
| six 30-minute visits (`heavy`) | 8.9 |
| six 10-minute visits (`six`) | 10.8 (seed 99: 11.4) |
| every 4 hours round the clock (`alarm`) | 11.6 |
| four short visits (normal robot) | 22.5 to 22.8 |
| one 15-minute visit a day (`once`) | 42.8 |

In the `six` diary (`SIM_DIARY=1`), taps paid about 60% of everything earned before £10B, rewards about 6%, and companies the rest. One hour of tapping at 3 a second pays about 19 hours of income (0.12% of an hour a tap x 10,800 taps x about 1.46 for combos); past about 10 minutes non-stop at 3 a second taps tire to a tenth.

Then (owner: "speed it up a little"): `INCOME_SCALE` 0.85 to 1.05 (companies earn about 24% more). Robot 90% day 32.3 and 33.3 (seeds 1234, 99), greedy 33.3; £10B on day 19.5 to 19.8 for the normal robot and 9.4 for six 10-minute visits. Tried: 0.92 (35.8), 0.97 (34.8), taps +25% (35.3), 1.12 (30.3, a little quick).

## 1.3: models, well kept, twists, jobs (first pass, superseded)

The numbers in this section are the first pass. The live values are in "effort pays more" below: well kept up to +20% and only after a Service tap, `SERVICE_H` 0.25 h, managers never service, the default twist option is called Normal (saved as "auto"), and twist and job upsides are doubled (Snacks, Market, Parts +20%; Gadgets, Electronics +50%; Seasonal, Offices +60%; Festival +80%; night shift +40%).

Rule (owner: "it's a clicker game"): ignoring every new thing must cost nothing compared with 1.2.

- Models `MODELS` [price x, income x, wear a day]: Budget [0.5, 0.6, 12%], Standard [1, 1, 8%], Premium [2.4, 1.35, 5%]. Budget pays back best per £, Premium earns most per slot but pays back slower.
- Condition is a bonus, never a penalty: `cond_factor` = 1 + `WELL_KEPT` (0.05) x condition, so 100% earns +5% and 0% earns exactly 1.2's pay. A new unit does not lift the average (`NEW_UNIT_LIFT` false: on, the ignorer ran about 2 days fast). Service: `SERVICE_H` (1 h) x how worn of the company's plain income (15 min from 75%); it pays for itself within a day or two. Managers service under 75%. Away wear uses the 8 h cap.
- Twists (first six) start on Auto = 1.0. Choices: Snacks / Market / Parts +10%; Gadgets +25% for a day after a Restock; Seasonal +30% weekends, -5% weekdays; Offices +30% weekday 11:00-15:00, -5% otherwise; Festival +40% Fri-Sun, -10% otherwise; Electronics +25% with wear x1.6; taxi night shift +20% 8pm-6am with wear x1.5. A change locks for 12 h (`TWIST_LOCK_S`). Time away is priced by when it happened (`twist_avg`), not by the rate on return.
- Jobs `JOBS` (pay in hours of plain company income, fixed when taken): shipping 2 h / 0.4, 6 h / 1.1, 12 h / 2.0; construction 4 h / 0.7, 12 h / 2.0, 48 h / 7.5 (about +15% to +20% of the company when always running). Start uses `clock_seen`; shipping offers are seeded by 6 h window.
- None of it is in `base_income()` (loan limit, term cap, max bet, jackpot, rewards use plain income).

Robot (60 days, seeds 1234 / 99), 1.2 baseline 90% day 32.3 / 33.3, £10B 19.5 / 19.8:

| Persona | 90% | £10B |
|---|---|---|
| Ignorer (`SIM_IGNORE=1`, never services, Auto) | 32.9 / 31.8 | 19.5 / 19.5 |
| Normal (services under 80%) | 31.3 / 30.5 | 18.8 / 17.8 |
| All Premium (`SIM_MODEL=2`) | 31.9 | 18.9 |
| All Budget (`SIM_MODEL=0`) | 39.9 | 24.3 |
| Always-on twists and jobs (`SIM_TWIST=1`) | 31.3 | 18.8 |
| Greedy miner | 30.9 | 19.8 |

(First-pass numbers: `WELL_KEPT` 0.05, no new-unit lift, Premium [2.4, 1.35], `SERVICE_H` 1.0.) The ignorer matches 1.2; looking after companies is worth one to two days.

Tried: a +10% bonus with new units lifting the average (ignorer 30.3, about 2 days fast); `INCOME_SCALE` 0.98 to compensate (pace right, but a worn company would earn below 1.2, so rejected); Premium [2.0, 1.7] (24.9, far too strong) and [2.5, 1.5] (30.8).

## 1.3: effort pays more (owner)

Well kept is now earned only by a Service tap: `cond_factor` = 1 + `WELL_KEPT` (0.20) x how far condition sits above 75%, new companies start at 75%, managers never service. So a player who never services earns exactly 1.2's pay. Twist upsides x`TWIST_BOOST` (2.0), job pay x`JOB_PAY_SCALE` (2.0), a Gadgets restock costs 10 minutes of the shop's plain income. Robot, 45 days, all 1.3 features in (seeds 1234 / 99):

| Persona | £10B (day) | 90% (day) |
|---|---|---|
| Ignorer (never services, Normal) | 19.75 / 19.94 | 31.9 / 32.3 |
| Normal (services under 80%) | 18.34 / 18.34 | 30.3 / 30.3 |
| Twists and jobs always on | 17.34 / 18.34 | 29.3 / 29.5 |
| All Premium | 18.34 | 30.5 |
| Greedy miner | 19.34 | 30.3 |

1.2 for comparison: £10B 19.5 / 19.8, 90% 32.3 / 33.3. Effort saves about 2 days to £10B and about 2.7 days to 90%; ignoring costs nothing. Tried on the way: well kept +10% with new companies at 100% sped the ignorer up 1.5 days (rejected), +15% gave the effort player about 2 days.

## £10B in 14-16 days (owner, after 1.3.0)

`INCOME_SCALE` 1.05 to 1.35. Robot, 45 days: normal (services) £10B day 14.9 / 15.9 (seeds 1234, 99), 90% about day 24.5 / 25.3; ignorer 16.5 / 15.8, 90% 27.3 / 26.8; every feature on 14.5, 90% 24.3; greedy miner 16.3, 90% 24.3; gambler with loans 14.9, 90% 24.3; six 10-minute visits a day 7.3; once a day 29.8. Tried 1.6 (about 13 days) and 1.9 (about 12). The 90% target is now about 25 days (was 27-38).

## Come back (1.3.x): calendar, monthly goals, wider daily goals, Away time

Rewards only: nothing is lost by missing a day. Daily goals pay 1.25 h (was 1.5 h) and come from twelve kinds, offered only when you can do them. Three monthly goals pay 6 h each. The rewards calendar (about 42 min of income a day, plus a Rush a week) replaced the streak gift (9 to 63 min a day). Away time replaced Overnight crew and Weekend staff with six +1 h steps (£100K to £50T); the robot buys a step when it costs under a fifth of cash, like Head office upgrades. The robot's Rush now pays income without dividends, as the game does.

Robot, before and after (seeds 1 and 2; £10B day):

| Player | Before | After |
|---|---|---|
| Normal (4 visits) | 14.94 / 15.34 | 15.34 / 14.94 |
| Once a day | 30.8 / 31.8 (£9.23B on day 30) | 30.8 / 30.8 (£9.96B on day 30) |
| Six 10-minute visits | 7.30 | 7.42 |
| Alarm (every 4 h) | 7.59 | 7.59 |

The normal player is unchanged. Once-a-day players gain most (about 8% more by day 30; they are away longest, so Away time helps them most), still about a month to £10B.

## 1.3.x fix wave (play-tester findings)

What changed for money, all checked with the robot before and after:
- Tap boost: ready again an hour after the last one (`BOOST_COOLDOWN_S` 3,600, was 600), or after 10 minutes of play (`BOOST_PLAY_S`, counted only with the app open), whichever comes first; still x3 for 60 s. A 1-minute visit every 11 minutes reached £10B on day 2.8. So a long visit still boosts every 11 minutes as before, and only many tiny visits wait longer. Tried a plain 30 minutes (11-minute chaser 4.7, 30-minute chaser 7.7), a plain hour (heavy 6.3, was 5.6: long visits lost two boosts in three) and 45 minutes with a 90 s boost (normal robot on day 13.8: too quick). The robot now boosts again inside a long visit when the wait is over (before and after runs below both do).
- Dividends: paid on the base price, or the live price when lower, so a dip no longer pays up to double.
- Fixed terms: floor £1K (was £10K).
- Miner preview: `miner_gain()` priced the miner after the one you buy (1.7 times too high). The robot buys miners from this preview, so it now buys a few fewer.
- Late ladders: four more worth medals (£10Qa to £100Qi), six more rivals and the rank Dynasty (£100Qi). The achievement bonus cap (+15%) is unchanged; each medal still pays 1 h of income when won, and the extra medals make each one count a little less in completion %.

Robot, £10B day (seed 1 unless named):

| Player | Before | After |
|---|---|---|
| Normal, seed 1 | 15.34 | 15.52 |
| Normal, seed 2 | 14.94 | 15.34 |
| Once a day | 29.80 | 29.80 |
| Six 10-minute visits | 7.42 | 7.42 |
| Six 30-minute visits (`heavy`) | 5.56 | 5.56 |
| Every 4 hours (`alarm`) | 7.59 | 7.59 |
| Greedy miner | 15.94 | 15.75 |
| Ignorer (`SIM_IGNORE=1`) | 16.75 | 16.52 |
| Gambler with loans, rebirth at £10B | 15.34 (rebirths day 15.3, 29.9) | 15.34 (same) |
| Boost-chaser, 1 min every 11 min | 2.78 | 5.44 |
| Boost-chaser, 1 min every 30 min | 5.79 | 8.81 |

Greedy and ignorer are a quarter day quicker: the robot buys miners from the corrected preview, so it buys fewer that don't pay. Normal, 50 days: 25% complete day 9.5 / 7.9 before (seeds 1 / 2), 6.9 / 8.8 after; 90% day 24.8 / 24.3 before, 25.8 / 24.8 after. Rate-rebirth robot (120 days): first rebirth day 79.3 (+2,500 RBP) before, day 58.3 (+1,356) after, because late net worth grows more slowly.

Dividends an hour, normal seed 1 (`SIM_PARTS=1`; best share yield a day in brackets):

| Day | Before | After |
|---|---|---|
| 25 | £1.79B (20%) | £287M (7%) |
| 30 | £686B (21%) | £230B (15%) |
| 35 | £8.25T (32%) | £3.4T (15%) |
| 40 | £92.9T (26%) | £22.6T (15%) |
| 45 | £407T (22%) | £66.6T (15%) |

Company income is about the same (£26T to £27T an hour at day 45), so after day 35 dividends still grow past it (see the open questions).

New robot switches: `SIM_FULL=1` (the completionist, see "Whole game, 100%"), `SIM_CHASE=N` (a 1-minute visit every N minutes, 7am to 10pm), `SIM_SESS="hour:seconds,..."` (your own visits), `SIM_PARTS=1` (income parts and best dividend yield each day).

## Faster auto clicker again (owner, 1.9.2)

Owner: "make the auto clicker click more, it isn't really worth its cost". `AUTO_LEVELS` taps a second went from 1, 2, 3, 4, 5, 6 to 2, 3, 4, 5, 6, 8 at the same prices. Its heat (`AUTO_HEAT` 0.25) and tired rate (2 a second) are unchanged, so long sittings end up where they were. A first try that also cut the heat to 0.15 and kept 3 a second when tired made 8-hour PC days 18% quicker to £10B; it was dropped. Robot, seed 1, 30 days, £10B day / 90% day, before against after:

| Player | Before | After |
|---|---|---|
| Normal | 13.52 / 22.3 | 13.34 / 22.3 |
| Heavy (six 30 min) | 5.69 / 9.6 | 5.56 / 9.6 (heat 0.2 try; 0.25 is slower) |
| At the PC 8 h a day (`SIM_DESK=active`) | 4.55 / 8.4 | 3.85 / 7.6 |
| Open 4 x 30 min, 0.5 taps a second | 10.90 / 16.7 | 10.40 / 16.7 |

The PC sitter, already the quickest persona, gains most (the cheap first level now taps twice as often); 90% moves less than a day for everyone.

**Secrets (1.9.2).** Five hidden finds (`Data.SECRETS`) climb a Secrets medal. They pay no cash and add no income bonus (`ach_bonus()` skips `secret_` ids), so the robot is unchanged by them. One, ten taps on the Sol logo, offers a one-time gift of 5% of net worth (`EGG_LOGO_SHARE`), once per save: a rebirth keeps the mark, and a backup from before the claim also rolls back the money, so it can't be taken twice.

**Secret gifts (1.11.2).** Each secret but the logo now pays a one-time gift when first found: `SECRET_GIFT_MIN` (30) minutes of `reward_income()`, never under `SECRET_GIFT_FLOOR` (£500), saved as `counters.egg_paid_<id>`. Once per save ever: the find mark is in `counters` (a rebirth keeps it), a clock change can't clear it, and `_guard_strict()` stops an older backup coming back to find it again. Old saves that found secrets before 1.11.2 get no back pay (their rows say "Found"). The logo's 5% now comes once per rebirth run (a rebirth clears `counters.egg_logo`; the secret stays found and counts once). No gift moves rebirth points: each adds its amount to the run's start worth (`counters.run_start_cash`), like the rebirth gift's companies. "In the zone" now asks for a 400 tap combo (`EGG_COMBO`, was 300), so it stays past a full combo. The pacing robot taps no hidden spot and its combos reset every 120 taps, so it finds at most one secret by chance (Night owl, playing at 3 am): pacing robot, 40 days, Completion 90% before / after: seed 1 day 14.3 / 14.3, seed 2 day 14.3 / 14.8 (one small gift moves later buys a little; on the 1.11.1 base seed 1 went 20.5 / 19.9 and seed 2 20.5 / 20.5). Noise both ways, no speed-up.

## Faster auto clicker (owner, 1.3.x)

Owner: "paying like 600k for it to tap 1 a second isn't really worth it".
Levels are now taps a second: 1, 2, 3, 4, 5, 6 for £5K, £60K, £800K, £15M,
£500M, £15B (was a tap every 2, 1.5, 1, 0.75, 0.5 s for £5K to £300M). Each
auto tap is still half a tap. To stop long sessions running away, each auto
tap adds `AUTO_HEAT` 0.25 to the tired-hands heat and pays the tired tenth
while taps are tired (the robot keeps one heat value a second for taps and
auto taps, and passes it to `auto_tick(dt, sim_tired)`; a smoke check
compares the two). When the robot buys a level it pays back in 4 to 8
minutes of play (it buys at a tenth of cash, so later than a keen player).

| Player (£10B day) | Before | After |
|---|---|---|
| Normal, seed 1 / 2 | 15.52 / 15.34 | 14.52 / 14.75 |
| Once a day | 29.80 | 30.80 |
| Six 10-minute visits | 7.42 | 7.55 |
| Heavy (six 30 min) | 5.56 | 5.81 |
| Alarm (every 4 h) | 7.59 | 8.59 |
| Long open, light taps (4 x 30 min, 0.5 taps a second) | 12.54 | 10.96 |
| Long open, full taps (4 x 30 min, 3 a second) | 8.54 | 8.77 |

With no auto clicker at all the normal robot reaches £10B on day 15.9 / 15.8.
Without the shared heat, heavy went to 4.7 and long-open to 7.5 (too quick).
Frequent tappers (alarm, heavy) are a little slower now, because the auto
clicker's heat tires their thumb sooner in 10 to 30 minute visits; light
tappers who leave it running gain the most, which is what it is for.

## Desktop: a PC left open (Windows build)

A phone closes Sol when you put it down; a PC is often left open all day. Before this, an open PC earned live with no away cap, and every open second counted as play (deals, golden suns, the boost's 10-minute play wait, the auto clicker). Now, on the desktop build only (`Game.desktop`, the same rule as `Kit.desktop`), the game goes away like a closed phone:

- After `DESK_IDLE_S` (5 min) with no input, `DESK_MOVE_ONLY_S` (20 min) with the mouse only moving (no click, key or wheel: a mouse jiggler), `DESK_BLUR_S` (5 min) in the background or minimised, or a frame more than `DESK_GAP_S` (30 s) late (the PC slept).
- While away nothing is paid live (saves and screen updates still run, for a casino autospin). A click, key or wheel comes back; the window coming to the front by itself does not (a window closing elsewhere can hand focus back with nobody there). `apply_offline` pays the time under the away cap and Away time steps, and the away card shows. The open minutes since the last input (or since going to the background) were already paid live, so they use up that much of the cap (`apply_offline(seconds, since_input)`): a PC left open earns what a phone closed at the last touch earns. Known edge: closing the window while away and reopening later pays from the moment it went away with a full cap, so up to 5 minutes more (20 with only the mouse moving).
- Play time (deals, suns, the boost's play wait, the auto clicker) counts only while active: window in front, input in the last `DESK_ACTIVE_S` (1 min). `auto_running()` says the same.
- Key repeat, releases and the mouse only moving never bring you back. A tower key goes through `Game.key_tap()`: only a fresh press taps, through `tap()` itself (7 a second shared with the mouse, boost, Frenzy; taps never tire since 1.11.x).
- Saves: no new field. While away, `saved_at` is the moment you left, so closing the window then loses nothing and pays nothing twice. A backup code moves between phone and PC both ways (smoke checks it).
- The phone is unchanged: every phone persona's log is identical before and after, line for line (normal seeds 1 and 2, once, heavy, the 11-minute boost-chaser).

Robot (`SIM_DESK=open`: Sol left open between the visits all day and night; `SIM_DESK=active`: four 2-hour sittings a day with Sol in front, catching every sun and deal, tapping 1 a second, open between; `SIM_DESK_OLD=1`: the same by the rules before this change). £10B day (90% day), 50 days:

| Player | Before (open = live, no cap) | After (away switch) | Phone, same visits |
|---|---|---|---|
| Left open, 4 visits, seed 1 | 15.34 (25.5) | 14.52 (23.8) | 14.52 (24.3) |
| Left open, 4 visits, seed 2 | 14.75 (24.5) | 14.75 (24.3) | 14.75 (24.8) |
| Left open, one 15-minute visit a day, seed 1 / 2 | 24.80 / 25.80 | 30.80 / 30.80 | 30.80 |
| Left open, a 1-minute look every 11 minutes (`SIM_CHASE=11`) | 2.64 (6.5) | 5.30 (10.3) | 4.90 (10.3) |
| At the PC 8 hours a day (`active`), seed 1 / 2 | 5.39 / 5.41 (10.4) | 5.38 / 5.39 (10.4) | heavy phone 5.81 (10.3) |

- The leak was real for anyone who checks in rarely or often: left open with one visit a day reached £10B six days early (the 8-hour cap never applied), and a quick look every 11 minutes reached it in 2.6 days (the boost was ready every visit because open idle time counted as play). Both now match the phone.
- Left open with the normal 4 visits was not faster before (suns came while nobody was there and were missed); now it matches the phone. Over six seeds the 90% day averages 24.2 left open against 24.0 on the phone (each seed differs by up to a day either way: the markets roll differently), and £10B 14.6 against 14.5.
- The `active` robot plays a sitting as back-to-back 11-minute stretches (a boost each, deals and suns as they come, the thumb's heat carried over) and checks milestones after each stretch. Someone at the PC 8 hours a day is as quick as the heavy phone player (six 30-minute visits). That is play, not a leak, and the same on a phone held for 8 hours; the 14 to 16 day target is for the normal 4 short visits.
- A robot shortcut, checked against the real code in `smoke_test`: the robot pays the open minutes after a visit live, counts `desk_play_in()` of them as play and then calls the game's own switch (`_desk_tick`, `note_input`); smoke steps the real frames for 400 s and gets the same play time, the same 5-minute switch, and a day away paying the cap less those minutes.
- **Keep running when idle (1.5.x, a4 #10, a PC setting, off at first; in window.cfg, not the save).** Sol left on screen keeps paying live with nobody there, up to the away cap (`offline_cap_h()`, for all three limits: no input, mouse only moving, in the background; `desk_idle_limits()`), then goes away. Those live hours use up the cap (`_desk_grace` up to the cap), so the time away after pays nothing more, and a save made meanwhile notes them (`counters.live_idle_s`), so closing Sol then can't start a fresh cap on top. Deals, suns, the boost's wait and the auto clicker still count only active time. Robot `SIM_STAY=1` (with `SIM_DESK`), £10B day (90% day), off against on: left open, 4 visits, seeds 1 to 6: 13.21 (21.1) against 13.13 (21.4) on average (single seeds move up to 0.8 day either way); one 15-minute visit a day, seeds 1 / 2: 26.51 / 27.51 (42.5 / 42.5) against 26.51 / 27.51 (42.5 / after day 45); a look every 11 minutes: 5.69 (12.4) against 5.65 (12.3); at the PC 8 hours a day, seeds 1 / 2: 4.41 / 4.40 (8.4) against 4.38 / 4.38 (8.4). No faster than closing it (the last two are about an hour apart, the live minutes paying as they come).
- **Leave it open overnight (1.10.x, owner: "if that's how players want to play, let them").** Keep running when idle is now on by default and an open window never goes away (`desk_idle_limits()` is infinite with it on; the PC sleeping, a frame more than `DESK_GAP_S` late, is still away, and a long open night has already used the away cap, so the sleep pays no more). Open time alone is no faster: always open, no idle clicking (`SIM_DESK=open SIM_STAY=1 SIM_AUTOIDLE=0`), seed 1: £10B day 13.52 (90% day 22.8) against the normal phone robot's 13.34 (21.8). The auto clicker is the lever: each auto tap pays half a tap and a tap pays 0.0006 h of income, so at its tired 2 taps a second it adds about 2.2 h of income every hour. **Keep clicking while idle** (a switch, on by default, phone and PC, `ui.auto_idle`): with nobody tapping for `AUTO_IDLE_S` (a PC: not active) it keeps going at `AUTO_IDLE_RATE` taps a second (`auto_idle()`), and the robot clicks through open time by the same `auto_running`/`auto_tick`. Always open with the auto clicker, seed 1, £10B day (90% day) by idle pace: 2 a second (its tired pace) 3.94 (8.3), far too quick; 0.5 7.94 (13.9); 0.25 10.34 (16.8); **0.1 (chosen) 11.52 (18.9)**, about 13% sooner than the phone robot, as quick as players who already look in often. The default PC robot with the 1.10.1 rules (left open, away after 5 minutes) was 13.75 (21.3).

### 1.8 merge: the mining cap and the power supply (lead)

Merged with every 1.8 part, power at 5% (`POWER_SHARE`) and the power supply's cap lift (`PSU_CAP_STEP` 0.02) let the greedy miner reach 90% before the normal robot (seed 2: 20.5 against 20.9), which the guard rail forbids. The cap lift is gone (`PSU_CAP_STEP` 0, the owner asked for cheaper power, not a higher cap) and `MINE_CAP` is 23%. Seeds 1 / 2 / 3, 40 days, 90% day: normal 21.3 / 20.9 / 20.3, greedy miner (seeds 1 / 2) 21.5 / 21.3; £10B 12.75 / 12.94 / 12.75. With the cap at 25% and no lift: greedy 20.8 / 20.5 against normal 20.8 / 20.9 (too soon).

## High roller and the jackpot (round 8)

The jackpot measures a bet against a full bet (6 minutes of income). High roller doubled that full bet too, so the same bet won half as much of the pot while its wins still paid the 3% cut: a bought perk made every normal bet worse. The jackpot now always uses `jackpot_full_bet()`, the normal one, for the share won, what a bet feeds in and the smallest bet that counts. High roller keeps its doubled win limit and chip sizes.

What the jackpot gives back, a model of these rules with 4 million bets a cell, and Crash's whole return at that bet:

| Bet (of the normal full bet) | No perk | High roller, before | High roller, after | Crash, before and after |
|---|---|---|---|---|
| a quarter | 3.13% | 1.53% | 3.12% | 95.6%, 97.2% |
| half | 3.28% | 1.56% | 3.25% | 95.7%, 97.3% |
| full | 3.54% | 1.63% | 3.44% | 95.7%, 97.5% |
| double | 1.74% | 1.77% | 1.73% | 95.9%, 95.8% |

With and without the perk now follow the same rule; what is left between those columns is luck in the model. The highest is Plinko's best mode at 98.75% (98.85% without the perk), so the house still wins. `smoke_test` compares four bet sizes with and without the perk.

## Landfall: quitting costs what losing does (round 8)

Leaving a paid Normal or Hard match took the Island's rank points on every map, so quitting a lost Continent match was cheaper than losing it. Both now use `lf_quit_cost()`: `LF_RP_LOSS` x `LF_RP_MAP`.

| Map | Normal, before | Normal, after | Hard, before | Hard, after |
|---|---|---|---|---|
| Island, Daily | 6 | 6 | 10 | 10 |
| Archipelago, River | 6 | 8 | 10 | 13 |
| Continent | 6 | 9 | 10 | 15 |

## Landfall: an ally on Hard splits 1st prize (round 8)

Asking the first truce partner to ally made Hard Island close to a sure thing. A Hard win shared with an ally now pays each of you half of 1st prize (`LF_ALLY_SHARE` 0.5: 90 minutes, the same as 2nd prize). It still counts as a win for medals, challenges, the first-win bonus and the x2. The first tap on "Ask to ally" says so on Hard, the second asks. Easy, Normal and team games are unchanged.

300 seeded matches a row, Hard Island, seeds 5000 to 5299; pay is the average match prize in minutes of reward income, before the day's limits and the first-win bonus:

| Player | Wins | Before | After |
|---|---|---|---|
| Casual, alone | 28% | 75.6 | 75.6 |
| Casual, always asks for an ally | 67% | 126.8 | 67.7 |
| Skilled, alone | 50% | 116.5 | 115.0 |
| Skilled, always asks for an ally | 80% | 149.6 | 78.8 |

(The skilled robot allies now and then on its own, so its "alone" row moves a little.) The pacing robot plays Landfall by its results only and never allies, so its days don't change.

## Landfall rivals (1.12)

Rivals skip allies, focus their team's target, gang up on a leading side (Hard strongly, Normal mildly, Easy never on you), fortify the border facing their top attacker, keep a reserve when pressed, use every building by personality, shell the best area in reach and sink boats. Balance knobs per map, mode and difficulty are in `LfAi.KNOBS` (`human`: keenness on you; `ally`: how full your allies' store must be before they send). Team games are always even (every side your side's size: `rivals = (allies + 1) x teams - 1`), on Home and on the Daily map.

Win rates, `tests/landfall_bots.gd`, n = 200 a cell, casual / skilled (cautious on Normal in brackets). Targets for casual: Easy 75 to 85%, Normal 45 to 65%, Hard 20 to 35%.

| Map | Mode | Easy | Normal | Hard |
|---|---|---|---|---|
| Island | ffa | 83 / 94 | 56 / 72 (68) | 26 / 47 |
| Island | team | 80 / 92 | 56 / 62 (72) | 32 / 42 |
| Archipelago | ffa | 76 / 94 | 58 / 74 (66) | 24 / 44 |
| Archipelago | team | 72 / 85 | 52 / 66 (64) | 23 / 37 |
| Continent | ffa | 77 / 97 | 54 / 71 (76) | 29 / 41 |
| Continent | team | 76 / 89 | 52 / 56 (60) | 22 / 22 |
| River | ffa | 82 / 92 | 56 / 74 (74) | 22 / 29 |
| River | team | 79 / 92 | 52 / 64 (62) | 34 / 38 |
| Daily (n = 100) | mixed | 76 / 92 | 53 / 73 | 26 / 43 |

No match ended in the first minute and none stalled. Average end on Normal (casual): Island 301 s (team 247), Archipelago 440 (358), Continent 536 (439), River 416 (333). A Continent match runs headless in about 0.5 to 0.9 s.

1.12 review: practice matches give a quarter of the XP for `LF_PRACTICE_XP_N` (6) a day, then none, and a practice win never takes the first-win bonus. Leaving a paid Normal or Hard match after `LF_MIN_S` takes off the last place's rank points (`LF_RP_LOSS`). Challenge XP shows as its own part on the end card.

## R4: net worth takes off only what is owed today (robot before and after)

Bug hunt d12: net worth subtracted `loan_left_total()` (every remaining payment, future interest included), so borrowing £15.4M cut net worth from £117M to £108M while "Pay off now" was £15.7M, and paying a loan off early raised net worth (and rebirth points) by the interest it saved.

- `net_worth()` now subtracts `loan_owed()`, what paying the loan off now costs (what you owe, the interest so far, the 2% least). Borrowing moves worth by the fee owed today only (the 2% least, so never a gain); paying early never raises it above what it was before the loan. Interest running up while a loan is held does lower worth, as it costs money. Every reader (rebirth points `run_gain`, rank, records, rivals, goals, history) goes through `net_worth()`, so they agree. A rebirth wipes the loan, so a loan taken just before one adds no points. Old saves' loans (flat fee, no rate) load as before and count what is owed. No new saved field.
- The Bank page puts the loan card (next payment, owed, Pay back) at the top while a loan runs (phone and desktop).

Robot, 40 days, Completion 90% day, seeds 1 and 2, before / after: normal 15.3 15.5 / 15.3 15.3; always the biggest loan (`SIM_LOAN=1`) 15.5 14.9 / 15.3 14.9. No change beyond a step (0.2 days); a loan is not a faster way to the end. Smoke `_r4_loan` checks the borrow, part-repay and pay-off figures and an old save.

### Late dividends are not what flattens the choices (24 December 2026)

A tester saw the best share pay 98.9% a day on day 59. It is real, and it is not the problem. Four seeds, 60 days, nothing changed.

What makes the best share's daily pay (rate robot, mean of four seeds):

| Day | Pays a day | Base rate | Tree | General bonus | Hold and sector |
|---|---|---|---|---|---|
| 1 | 4.7% | 4.9% | x1.0 | x1.0 | x1.0 |
| 30 | 30% | 4.6% | x2.6 | x1.9 | x1.4 |
| 60 | 121% | 4.5% | x6.1 | x3.0 | x1.5 |

The tree's part never resets; the rest starts again each run. A falling price cannot raise it (pay is worked on the lower of the base and live price). Without rebirths the cap (`DIV_CAP`) holds dividends level with companies from about day 30.

But companies pay back far quicker (median hours to earn the price back, rate robot):

| Days | Best share | Best company buy | Visits where the share is quicker |
|---|---|---|---|
| 0 to 7 | 429 | 2.7 | 4% |
| 7 to 21 | 216 | 7.2 | 1% |
| 21 to 35 | 86 | 1.5 | 11% |
| 35 to 48 | 47 | 0.7 | 5% |
| 48 to 61 | 40 | 0.5 | 1% |

So a slower dividend would not add a choice. What does flatten them: on 181 of 240 visits (seed 1) the biggest company buy within a day's income was already affordable as the visit began. Money is not scarce, so "which first?" has no weight.
