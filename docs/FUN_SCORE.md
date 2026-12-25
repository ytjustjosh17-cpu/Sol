# Sol fun score

A repeatable score out of 100 for how fun Sol is. Half is measured by the pacing robot, half by a panel of six play-testers.

**Score on 24 December 2026 (for 1.12.10): 76.8 / 100**, from 67.4 on 19 December (1.11.12).

| Half | 19 December | 24 December |
|---|---|---|
| A. Measured (robot) | 35.7 / 50 | 43.8 / 50 |
| B. Player panel | 31.7 / 50 | 33.0 / 50 |
| **Total** | **67.4 / 100** | **76.8 / 100** |

Read it with care:
- The rise is nearly all in the measured half. The panel moved 1.3 points, and it is six new testers with one opinion each, so that is within its noise.
- The probe now counts a run plan's step as a first-ever thing, which adds a little to reward cadence.
- The panel played a build just before the last fixes (the second rebirth's pay, how long waiting takes, Landfall's bonus), so it marked those down.

**Again for 1.12.11, six new testers: 76.9 / 100** (42.7 measured, 34.2 panel). Read it as no change. On six other seeds the measured half is 44.2, against 43.8 for the build before, so the dip was the seeds. The panel's 1.2 is within its noise.

| Persona | Hook | Clarity | Progress | Choices | Variety | Juice | Long-term | Tomorrow | Mean |
|---|---|---|---|---|---|---|---|---|---|
| Casual phone player | 7 | 6 | 8 | 6 | 7 | 8 | 7 | 7 | 7.0 |
| Idle-game veteran | 7 | 8 | 8 | 5 | 7 | 8 | 6 | 7 | 7.0 |
| Strategy fan (Landfall) | 6 | 6 | 8 | 6 | 8 | 7 | 7 | 7 | 6.9 |
| Gambler (casino) | 5 | 6 | 8 | 5 | 9 | 8 | 7 | 7 | 6.9 |
| Optimiser | 7 | 7 | 8 | 5 | 8 | 8 | 6 | 7 | 7.0 |
| Bored friend on day 5 | 7 | 6 | 7 | 5 | 7 | 8 | 5 | 5 | 6.3 |
| **Mean** | 6.5 | 6.5 | 7.8 | 5.3 | 7.7 | 7.8 | 6.3 | 6.7 | **6.83** |

What hurt, checked in the code: a rebirth wipes a megaproject whose last stage is still building, days 8 to 14 bring nothing new, one tap in Landfall loses troops, and choices still feel made for you.

**For 1.12.19 and round 10 (bc9a03f), 25 December 2026, six new testers: 78.4 / 100** (43.5 measured, 34.9 panel), against 76.9. A rise of 1.5 is still within the noise. The robot scores 1.12.19 (ca4f915) and round 10 exactly the same on all nine seeds. On seeds 4 to 9 the measured half is 42.8, against 44.2 for 1.12.11, so seeds 1 to 3 went up and the others went down.

| Persona | Hook | Clarity | Progress | Choices | Variety | Juice | Long-term | Tomorrow | Mean |
|---|---|---|---|---|---|---|---|---|---|
| Casual phone player | 7 | 6 | 8 | 6 | 7 | 8 | 7 | 7 | 7.00 |
| Idle-game veteran | 7 | 7 | 8 | 4 | 7 | 8 | 6 | 7 | 6.75 |
| Strategy fan (Landfall) | 6 | 7 | 8 | 6 | 8 | 7 | 7 | 7 | 7.00 |
| Gambler (casino) | 5 | 7 | 8 | 6 | 9 | 8 | 7 | 7 | 7.12 |
| Optimiser | 7 | 8 | 7 | 6 | 8 | 8 | 7 | 7 | 7.25 |
| Bored friend on day 5 | 8 | 7 | 6 | 6 | 8 | 8 | 6 | 5 | 6.75 |
| **Mean** | 6.7 | 7.0 | 7.5 | 5.7 | 7.8 | 7.8 | 6.7 | 6.7 | **6.98** |

What moved on the panel: Clarity +0.5, Choices +0.3, Long-term +0.3, Progress -0.3. Choices is still the lowest.

**The new things come in lumps.** Nine seeds, from the 2nd run on: about 47 first-ever things on the day of a rebirth, then 1.3 and 2.3 on the next two days, 5 to 8 a day until day 7, and 13 to 19 a day in a long run's second week. On those two empty days 7 visits in 10 bring nothing new.

### Three ideas (25 December, not built)

None pays more. Each needs the pacing robot before and after: Completion 90% within 0.3 days.

1. **Event days with one rule of their own, on the 2nd and 3rd day after a rebirth.** All nine events are the same six jobs in a new mix (`Data.EVENT_DAYS`). One goal and one rule that lasts the day instead, such as an auction where two quick deals come together and you may take one. Same hour of reward, still at most three a week. (Bored friend, measured.)
2. **A tree of fewer, bigger steps.** Merge each chain of small nodes into one or two: the same total price, the same total effect, and everything already owned counted in full. The robot had earned about 10% of the tree's points by day 60, spread over 358 of 669 nodes. (Veteran, strategy fan.) The reward cadence and runway metrics count nodes, so they will fall: judge this one by the panel.
3. **Runs that feel different.** After the first run, stop announcing what you have opened before ("Bank opens" and the like), and let the run plan lead: its rule and its next step first on Earn. Then make the plans differ more, both ways, at the same average pay. Four late runs in five are alike. (Veteran, bored friend.)

Not suggested: a longer time away, a cheaper casino taster and a head start after a rebirth. Testers asked for all three, and each makes the game quicker. Cheaper re-opening was measured and dropped (BALANCE.md).

Small faults they found, checked: the Business table and Compare give two paybacks for one buy near a milestone (8h 52m and 3h 32m; Compare counts the run of buys); mergers are not in Compare; the rebirth line "111 nodes, like Sol Casino" should say "including". Not checked: in Landfall, a player who always taps wins 37% on Easy and 0% on Normal, so a half mark on the troop bar would help.

## How to run it again

- Measured half: `python3 tools/fun_score.py` (seeds 1, 2 and 3, 60 days each, about 1 to 3 minutes on 4 cores). It prints each metric, its score and `MEASURED n / 50`.
- `--logs DIR` keeps the robot's logs, `--reuse` scores them again without playing, `--json` prints the numbers, `--seeds` and `--days` change the run.
- `--verify` proves the probe plays exactly like `pacing_sim.gd` (same seed, same lines).
- Panel half: run the six personas below again with the same rubric and average.
- Compare against the table here. A change that drops a metric by 2 or more points is worth a look.

## A. Measured half (50 points)

`tools/fun_score.py` runs `game/tests/fun_probe.gd`. The probe is the pacing robot (`pacing_sim.gd`) with rebirths at the Good time (`SIM_REBIRTH=rate`) and videos on (`SIM_VIDEOS=1`). It only reads the game: it listens to Game's signals (goals, rivals, expansions, unlocks, secrets) and looks at the state after each visit. It prints one `FUN` line per visit and a `FUNEND` summary.

A **beat** is anything that marks progress in a visit: a goal, a rival passed, an expansion, an unlock, or a first-ever thing. A **first-ever thing** is something the player has never had before in any run: a company, a stage, a merger, a property, an item, a synergy, an office upgrade, an achievement, a tree node, a megaproject stage, an unlock, a rival or a secret.

Each metric scores 0 to 10 on a band (linear between "bad" and "good"), then is weighted. The weights add up to 50.

| Metric | What it measures | Bad | Good | Weight | Value (seeds 1/2/3) | Score | Points |
|---|---|---|---|---|---|---|---|
| Reward cadence | Share of visits that bring a first-ever thing, averaged over day 1, week 1, weeks 2-3 and runs 3+ | 20% | 80% | 8 | 72% (day 1 100%, week 1 75%, weeks 2-3 68%, run 3+ 44%) | 8.7 | 7.0 |
| Dead visits | Share of visits with no beat and no real step | 40% | 5% | 6 | 9% (24% after day 40) | 9.0 | 5.4 |
| Choice depth | Share of visits where 2 or more different buys sit within 20% of the best payback | 10% | 50% | 7 | 21% (19 / 23 / 23) | 2.8 | 2.0 |
| Variety | Effective number of income sources and of time sinks (inverse Simpson index), averaged | 1.0 | 3.0 | 6 | 2.17 (income 2.07, time 2.28) | 5.9 | 3.5 |
| Rebirth curve | Days for runs 2 and 3 to reach run 1's peak, divided by run 1's days; halved for a loop of identical late runs | over 1.0 or under 0.15 | 0.40 to 0.75 | 7 | 0.91 (seed 1: run 2 1.00, run 3 0.77; 75% of late runs alike) | 2.5 | 1.8 |
| Return hook | Morning pay against the 8 h cap, and daily systems used (out of 5), averaged | 0 | 1 | 6 | 1.00 (cap reached, 6.3 systems) | 10.0 | 6.0 |
| Upkeep load | Claims and chores per visit (habits, suns, goals, deals, matches) | 0 or 12+ | 2 to 6 | 4 | 3.5 | 10.0 | 4.0 |
| Content runway | Last day a week still brings 28 first-ever things (one a visit) | 14 days | 42 days | 6 | 58.8 (nearly the whole 60-day run) | 10.0 | 6.0 |
| **Total** | | | | **50** | | | **35.7** |

Where the targets come from:
- **Reward cadence and dead visits:** idle design keeps "something new" close: a new unlock every few minutes at first, with gaps that grow but never stop (Anthony Pecorella, "Quest for Progress: The Math and Design of Idle Games", GDC 2016, and Kongregate's "The Math of Idle Games" series). Sol's own desert check (BALANCE.md, C3) says the same. With Sol's 4 short visits a day, "every visit early, most visits later" is the band.
- **Choice depth:** Sid Meier's "a game is a series of interesting decisions" (GDC 2012). A decision is only interesting when two options are close; 20% is the brief's line.
- **Variety:** the inverse Simpson index is a standard diversity count. 3 or more systems carrying real weight is the bar for a tycoon with this many systems.
- **Rebirth curve:** a prestige should bring you back to your old peak clearly faster (about half the time is the genre norm: Adventure Capitalist, Realm Grinder, Egg Inc), but not so fast that a run means nothing.
- **Return hook:** offline pay up to a cap and daily resets are the genre's return loop (Egg Inc, Adventure Capitalist). Full cap after a night and 5 daily reasons is the target.
- **Upkeep load:** a short phone visit holds a few claims comfortably; more than about 12 becomes a chore list.
- **Content runway:** the owner's pace is "weeks, not days" (CLAUDE.md), and the whole rebirth tree is due on day 45 to 50 (BALANCE.md); 6 weeks of new things is full marks.

Known limits:
- The robot buys instantly, so cadence is per visit, not per minute.
- Taps in the interface can't be counted by the robot; upkeep is its stand-in, and the panel judged taps.
- The runway is capped by the run's length (60 days). After the tree is done (day 50) about 30 first-ever things a week still come (top stages, megaproject stages, high achievements), so it passes, but only just.
- The casino is not in the measured player (the gambler covers it on the panel).
- `pacing_sim.gd` is not always repeatable with rebirths or videos on: `Game.loan_spend_gain()` keeps its answer for one wall-clock second, so a busy machine can tip a loan choice. The total moved by 1 point between two full runs of this tree (36.7, then 35.7), mostly in the rebirth curve; treat a change under 1.5 points as noise. `--verify` uses no rebirths and no videos for that reason.

## B. Player panel (50 points)

Six play-tester agents, each with one persona. Each read the game's data and rules, ran the real game headless (the pacing robot as their persona, with a diary of every visit, the Landfall bot matches, the casino robot) and looked at the rendered screens (`tools/shots.sh`, 161 phone screens). Each scored the same 8 questions from 1 to 10, with one line of evidence. The panel's points are the mean of all 48 scores times 5.

| Persona | Hook | Clarity | Progress | Choices | Variety | Juice | Long-term | Tomorrow | Mean |
|---|---|---|---|---|---|---|---|---|---|
| Casual phone player | 7 | 6 | 8 | 5 | 7 | 7 | 8 | 7 | 6.9 |
| Idle-game veteran | 7 | 6 | 7 | 6 | 7 | 6 | 5 | 6 | 6.3 |
| Strategy fan (Landfall) | 6 | 7 | 6 | 7 | 5 | 6 | 4 | 5 | 5.8 |
| Gambler (casino) | 3 | 7 | 5 | 6 | 8 | 7 | 5 | 6 | 5.9 |
| Optimiser | 6 | 7 | 8 | 7 | 7 | 6 | 7 | 7 | 6.9 |
| Bored friend on day 5 | 8 | 7 | 5 | 6 | 5 | 7 | 7 | 6 | 6.4 |
| **Mean** | 6.2 | 6.7 | 6.5 | 6.2 | 6.5 | 6.5 | 6.0 | 6.2 | **6.33** |

One line of evidence per score:

- **Casual.** Hook 7: the guide's "Tap the tower" and a first company by day 0.3. Clarity 6: the unlock chip stacks three prompts at once (94_unlock_chip). Progress 8: £75K on day 1, £10.7M on day 3. Choices 5: on a short visit it is "buy the cheapest next thing". Variety 7: many systems, but a 3-minute visit meets only tap and buy. Juice 7: confetti, crits and combos, though confetti covers text (16_confetti). Long-term 8: 17 companies, 6 mergers, a 669-node tree. Tomorrow 7: the daily gift ladder and morning away pay, but "tap 300 times" goals push extra tapping.
- **Veteran.** Hook 7: a fast, standard opening. Clarity 6: tree, twists, megaprojects and mastery are separate screens with no single "next" picture. Progress 7: numbers climb well, then runs shrink to 2 days. Choices 6: the robot buys all 669 nodes ("0 bought no node"), so the tree is a checklist. Variety 7: wide, but parallel income streams. Juice 6: judged from screens only. Long-term 5: tree done by about day 50, completion 99.5% by day 60, no layer above rebirth. Tomorrow 6: a long wait with no real step after day 21 (DESERT line).
- **Strategy.** Hook 6: Landfall sits behind the PC and an app buy. Clarity 7: simple numeric rules and a send preview. Progress 6: nothing builds across matches. Choices 7: send share, forts, boats, truces; the skilled bot beats the casual one 78% to 55% on Normal. Variety 5: 2 maps, 3 difficulties, 4 rival kinds. Juice 6: land fades and a story card. Long-term 4: no ladder or mastery; pay is about 0.7% of all money earned. Tomorrow 5: the first-win bonus and x2 feel like a chore.
- **Gambler.** Hook 3: the casino is shut for the whole first run; the robot staked £0 in 15 days. Clarity 7: the lobby is clear (36_casino). Progress 5: gambling is pace-neutral by design. Choices 6: blackjack and video poker reward skill. Variety 8: four slot machines and ten table games. Juice 7: polished looks (37b_sun_forge). Long-term 5: no VIP ladder or casino goals; wins capped at 24 h of income. Tomorrow 6: the free wheel and growing jackpot.
- **Optimiser.** Hook 6: one lever until the Bank opens at £50K. Clarity 7: paybacks are clear in the robot, not all in the game. Progress 8: steady milestones. Choices 7: strategies end far apart (greedy miner £1.27Qa, full robot £861T, Spend smart £96T by day 20). Variety 7: but rent is about 0.1% of income by day 20. Juice 6: number-go-up only. Long-term 7: weeks of play, a late grind. Tomorrow 7: re-tuning loans, locks and shares each day.
- **Bored friend.** Hook 8: a fast, loud start. Clarity 7: the Next strip helps; Goals is crowded. Progress 5: days 5 to 8 repeat "+5 of each company". Choices 6: many options, none clearly better. Variety 5: only Property (day 4.8) and the Bank are new in days 4 to 8. Juice 7: the look is premium. Long-term 7: rebirth, tree, megaprojects, events. Tomorrow 6: morning and evening visits look the same.

### Panel of 24 December 2026

Same personas and questions. The testers did not see the old scores or what had changed.

| Persona | Hook | Clarity | Progress | Choices | Variety | Juice | Long-term | Tomorrow | Mean |
|---|---|---|---|---|---|---|---|---|---|
| Casual phone player | 8 | 6 | 8 | 5 | 7 | 8 | 6 | 7 | 6.9 |
| Idle-game veteran | 7 | 7 | 8 | 5 | 7 | 8 | 6 | 7 | 6.9 |
| Strategy fan (Landfall) | 6 | 7 | 8 | 6 | 8 | 7 | 7 | 7 | 7.0 |
| Gambler (casino) | 5 | 6 | 6 | 5 | 9 | 8 | 5 | 6 | 6.3 |
| Optimiser | 6 | 8 | 7 | 5 | 7 | 7 | 8 | 7 | 6.9 |
| Bored friend on day 5 | 7 | 7 | 5 | 5 | 6 | 8 | 4 | 4 | 5.8 |
| **Mean** | 6.5 | 6.8 | 7.0 | 5.2 | 7.3 | 7.7 | 6.0 | 6.3 | **6.60** |

What they agree on, weakest first:
1. **Choices fell (6.2 to 5.2).** Next, Payback and Spend smart pick the buy for you: four of six said so. Spend smart reaches £1T on day 19.5, careful play on day 19.3.
2. **Week two still repeats** (bored, veteran). Nobody meets the casino then: it needs 21 tree points after a rebirth, and the robot never bought it.
3. **The end is out of sight** (veteran): see "The way to the whole tree" in BALANCE.md.
4. **Clutter on phones** (casual): tools above the companies on Business, and My PC's window bars around Landfall.

Fixed from this panel: the second rebirth paid less than the first, the wait line gave no time, Landfall's bonus promised more than the cap paid, Mastery's last line was cut off.

### Why choices feel flat, and two ideas that did not fix it (24 December 2026)

**Money isn't scarce, so "which first?" carries no weight.** On 181 of 240 visits (seed 1, 60 days) the biggest company buy within a day's income was already affordable as the visit began, and from day 35 the best company buy earns its price back in under an hour. Time and attention are scarce; money is not. (Late dividends were suspected and cleared: BALANCE.md.)

Tried and dropped, so nobody builds them again:

- **"Faster now" and "Bigger later"** (Next with two directions, a goal for Spend smart). The goals did differ (saving up gave +10.1% points, ±4.1, in later Builder runs), but Next would show both on only 3 to 5% of visits, and three fresh testers gave Choices 4.7 where 5.2 was the mark.
- **One lead, three jobs** (quick trade paid over 2 hours, long haul paid after 8, builds twice as quick). Robot only, no screens. The marks were set first: choosing beats the best fixed habit by 10% in what the lead brings, and each job is the best pick on 20% of visits.

| Player | Choosing against the best habit | Best pick: quick / long / build | |
|---|---|---|---|
| Four visits a day (4 seeds, 45 days) | +65% | 52% / 17% / 31% | long misses 20% |
| Once a day (4 seeds, 45 days) | +23% | 0% / 58% / 42% | no quick |
| The sitter (2 seeds, 20 days) | +2.5% | 2% / 43% / 54% | "always build" is as good |

What it did to points at rebirth could not be told from noise (a seed moves by 20% or more either way).

## The 5 biggest fun gaps (19 December)

1. **Few real choices.** Only 21% of visits have two buys within 20% of the best (measured; 1.15 options near the best on average). The robot buys all 669 tree nodes, so the tree is a checklist (veteran). Run twists add only 5 to 20% (veteran). The greedy miner beats the all-rounder by 1.5 times (optimiser).
2. **The rebirth loop flattens.** Run 2 reaches run 1's peak in 0.9 to 1.0 of the time, so the first rebirth barely feels faster (measured). Runs 5 to 11 are the same 2-day loop (75% alike). Run 4 brings a week with almost nothing new (days 26 to 33), then 170 tree nodes land in one visit (probe keys, seed 1). No layer sits above rebirth (veteran).
3. **Two income sources do all the work.** Companies 49% and dividends 49% (dividends sit at their cap, 100% of company income). Videos 1.4%, Landfall 0.2%, mining 0.1%, rent 0% (measured). Property is dead weight late (optimiser).
4. **Side games are cut off.** The casino is shut for the whole first run (gambler hook 3). Landfall pays under 1% and nothing builds across matches (strategy long-term 4).
5. **The middle week and the late game feel the same.** Days 5 to 8 repeat the same buys with only one new thing (bored). New things per visit drop from 75% in week 1 to 44% from run 3 on, and 24% of visits after day 40 are dead (measured). Numbers inflate so fast they stop meaning much (casual).

## The 5 changes most likely to raise the score (19 December)

Each one is a gameplay change: it needs the pacing robot before and after (BALANCE.md), and the score run again.

1. **Make buys trade off.** Give property, shares and crypto situational paybacks that beat a company buy only sometimes, and show an in-game Compare sheet (hours to pay back for each option). Raises choice depth and variety. (Optimiser, measured.)
2. **Make the tree a build.** Exclusive branches or a respec cost, and bigger, riskier run twists, so two players' trees differ. Raises choices and the rebirth curve. (Veteran.)
3. **Reshape the rebirth curve.** A clearer run 2 speed-up (back to run 1's peak in about half the time), tree nodes spread so no run is a dry week, and something new for the late 2-day loop (per-run goals, or a second prestige layer). (Measured, veteran.)
4. **Give side systems real weight.** Lift Landfall, videos and property to a few percent each at the same overall pace (dividends already hit their cap), add a daily seeded Landfall challenge with a rank, and a small casino taster in the first run. (Strategy, gambler.)
5. **One new thing every day of week 1.** A rival, a city event or a small unlock on days 5, 6 and 7, and different jobs for morning and evening visits. (Bored friend, casual.)
