# Sol 1.11 plan: Landfall

The big idea: a new app on the in-game PC, **Landfall**, a short land-grab strategy game against computer rivals. It pays cash, has daily rewards for each difficulty, and once a day gives a "x2 income for 10 minutes" boost.

Original work: no code, art, maps, names, sounds or UI from any other game. Built from scratch in Sol's look (dark teal, one red sun, DESIGN.md). Nothing paid. No ads. The game still takes weeks: the pacing robot runs before and after.

---

## The game

- **Map.** A seeded, generated island of about 300 to 500 hex land cells (pointy-top hexes read well on a phone and give six clear neighbours). Sea, plains, hills (slower to take, easier to hold) and a few towns (raise your troop cap).
- **Players.** You and 3 to 5 computer rivals on spread-out starts. Neutral land fills the rest.
- **Troops.** Grow every second from land owned. Growth is best at a middle size and a middle troop level, so a huge thin empire is not automatically best. Towns raise the cap.
- **One action.** Pick how many troops to send (25, 50 or 75%) and tap a neighbouring area (neutral or rival). The attack spreads cell by cell along the shared border until it runs out. Hills and towns defend better.
- **Choices.** Send too many and you are weak at home and grow slowly. Fight one rival while another hits your back. Grab towns early. Truce with one rival at a time: a short no-attack deal the bot may refuse (and may break on Hard).
- **Rivals.** Builder (expands, defends), Raider (hits the weakest neighbour), Opportunist (hits whoever is busy). Easy: slow, makes mistakes, never gangs up, the player gets a safe start. Normal: fair. Hard: faster, smart timing, rivals gang up on the leader.
- **Win.** Hold 70% of the land, or be largest when 6 minutes end. Out if you lose all land. Pause is allowed. A short first-match tutorial on Easy (3 or 4 tips, no pop-ups during play beyond that).
- **Engine.** A pure GDScript class, fixed tick (10 a second), deterministic from a seed, runs headless, separate from drawing.
- **Drawing.** The map is drawn once into a cached texture; only changed cells are redrawn. Never rebuild hundreds of polygons each frame (1.10.4 and 1.10.5 lesson). Checked with `tools/web_memory_test.js`.

## Fun and difficulty (measured)

Headless player bots (cautious, greedy, casual) play hundreds of seeded matches per difficulty.

| Target | Easy | Normal | Hard |
|---|---|---|---|
| Casual player wins | 75 to 85% | 45 to 55% | 20 to 30% |
| Sensible player top 2 | almost always | | |

Also: rarely decided in the first minute, the lead changes hands sometimes, no long stalemates. Then 2 or 3 play-tester persona agents (new player, competitive player, exploit hunter) on the real game, and fixes.

## Rewards and economy (BALANCE.md)

- **Match pay** is minutes of the player's current income (Data constants, never typed into labels): about Easy 1st 8 min, Normal 16 min, Hard 30 min; less for lower places; nothing when knocked out early. Full pay for the first few matches a day, then much less.
- **Daily rewards.** The first win each day on each difficulty gives a bonus (Easy, Normal and Hard claimed apart).
- **x2 for 10 minutes.** Earned by the first win of the day on any difficulty. Kept until used or the day ends. Started with a button. Doubles income per hour, taps and auto clicker taps. Clear countdown. Never stacks with itself.
- The pacing robot models the app (a match a day or a few, by difficulty) and the x2, with a smoke check against the real code. "Completion 90%" before and after; more than about 5% faster means lower pay.
- A number shown is the number paid: a test compares them.

## Saving

One new record `lf` (daily claims, the boost, wins per difficulty, matches played, tutorial seen) with load defaults, a `_migrate` step, `SAVE_VERSION` 45 and `REBIRTH_KEEP` (a rebirth must not reopen the day's rewards). Old saves load.

## Rules and quality

R21 (`BusinessPage.once()` on claims), R1 colours, R19 type scale, R3 motion, R2 deadzone, R14 layout, R9 no print. Every device size (devices_test, `tools/shots.sh --devices`, phone and PC). Steady frame time on a small phone and in the browser; no memory growth over a long run.

Tests: engine unit tests (determinism, combat maths, win and lose, timer), a fixed-seed bot win-rate check (not flaky), reward and x2 tests, a touch test. New suites go in a `check_all.sh` lane (R11).

## Who builds what

| Part | Files |
|---|---|
| Engine and bots | `scripts/pc/landfall/lf_sim.gd`, `lf_map.gd`, `lf_ai.gd`, `tests/landfall_test.gd`, `tests/landfall_bots.gd` |
| App screen | `scripts/pc/apps/pc_landfall.gd`, `scripts/pc/landfall/lf_view.gd`, `pc_apps.gd`, `pc_icons.gd` |
| Rewards and x2 | `data.gd`, `game_state.gd`, `game_save.gd`, `tests/pacing_sim.gd`, `tests/smoke_test.gd` |
| Docs and release | PLAN, ARCHITECTURE, BALANCE, TESTING, DESIGN, CHANGELOG, What's new, release notes |

## Release

Full check ALL PASS, then release as **1.11.0** after 1.10.5 is out.

## Status

Released as **1.11.0** (14 Dec 2026) with Landfall and the other work on main (Neon Reef, secrets, goals text, Earn city, PC scene). Measured: a casual player wins Easy about 81%, Normal 51%, Hard 29%; a skilled one Hard about 50%; a new player who taps a lot still wins Easy about 63%. Pacing robot Completion 90% 0.8 days sooner (3.8%). Play test fixes in (auto-pause, stale match closed, clearer tips, later matches capped). Left for later: Back during a match ends it without asking; your troop number on red land is hard to read; the browser self-update (held from 1.11.0, its reload test failed on CI).
