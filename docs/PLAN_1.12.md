# Sol 1.12 plan: Landfall grows up

Owner's call: Landfall keeps a friend's attention, so make it deeper and give it
its own long goal. Mechanics only are borrowed from territory .io games; names,
art, words and look stay Sol's (dark teal, one red sun). Single player against
bots. Nothing paid.

## A. The match

1. **Pick your spawn.** A short pick phase before the clock starts: tap land to
   move your start (not next to a rival), or Start to keep the suggested one.
2. **Bigger maps, more rivals.** A Continent map (about 2,000 land cells, 8 to 12
   rivals, 10 minutes). Pinch to zoom and drag to pan on a phone; wheel and drag
   on a computer.
3. **Map types.** Island, Archipelago (islands), Continent, River valley (a river
   splits the land; fords and boats cross it) and a Daily map (one seeded map
   and mode a day, the same for everyone who plays that day).
4. **Team games.** You and 1 or 2 bot allies against 2 or 3 other teams. Allies
   never attack you; a team wins together.
5. **Buildings.** Port (coast: +1 boat, faster boats, trade), City (replaces the
   Camp: more troop room and a little growth), Factory (gold), Fort (as now),
   Bombard (slow long-range strike: a shell flies for a few seconds and clears a
   small area). Each one of a kind costs more than the last.
6. **Trade boats.** Ports send trade boats to other ports now and then; both ends
   get gold. A rival with a port near the route can sink one (and gets a little).
7. **Alliances.** Ask a truce partner for an alliance. Allies share the win.
   Breaking one marks you a traitor (named in the feed, cheap to hit, trusted by
   nobody for a while).
8. **Smarter bots.** They gang up on a runaway leader, fortify weak borders, use
   every building, trade, sink and bombard, and help their team.
9. **Clearer screen.** A live event feed (last few lines), a troop bar with your
   store, cap and growth, numbers on attacks, a short replay at the end.

## B. Your Landfall level (kept through rebirth)

- **XP from Landfall only:** land taken, knockouts, buildings, place, wins; more
  on harder difficulties and bigger maps; a first-win-of-the-day bonus. Practice
  matches (after the day's paid ones) give a quarter.
- **Levels 1 to 100.** Rewards: cosmetics (border colours, border patterns,
  flags, titles), unlocks (maps, buildings, team mode), small capped Landfall
  perks (start troops and gold, halved on Hard; Hard stays hard), and a small
  main-game income boost: +1% per 10 levels, at most +10%.
- **Rank** against bots: Bronze, Silver, Gold, Platinum, Diamond, Champion.
  Points up for good places (more on Hard), a little down for bad ones.
- **Challenges:** 3 daily and 3 weekly, give XP when done (no claim button).
- **Profile page** inside Landfall: level, XP bar, rank, challenges, looks, stats.
- **Save:** new fields in the `lf` record (already in REBIRTH_KEEP) with load
  defaults, a `_migrate` step and `SAVE_VERSION` 53.

## Checks

- Pacing robot before and after the income boost: Completion 90% within 0.5 day;
  if not, cut the boost.
- Headless sims: win rates per difficulty, map and mode stay in today's bands
  (casual Easy about 80%, Normal 50 to 65%, Hard 20 to 35%); match length.
- Frame time on the Continent on a phone and a computer.
- Shots on phone, tablet and PC; devices_test; all rules; check_all ALL PASS.

## Who builds what (helpers in worktrees, split by file)

| Helper | Files |
|---|---|
| Engine | `lf_sim.gd`, `lf_map.gd`, `landfall_test.gd` |
| Level | `data.gd`, `game_state.gd`, `game_save.gd`, `smoke_test.gd`, `pacing_sim.gd` |
| Screens | `pc_landfall.gd`, `lf_view.gd`, `lf_look.gd`, `lf_chart.gd`, new `lf_profile.gd`, `lf_replay.gd`, `ui.gd` (tokens only), `landfall_ui_test.gd` |
| Bots (after Engine) | `lf_ai.gd`, `lf_player_bot.gd`, `landfall_bots.gd` |

## Release in parts

- 1.12.0: the match (A), with bots balanced.
- 1.12.1: levels, ranks, challenges, profile (B), robot checked.
- 1.12.2: fixes from the review and play.

## Result

Released as **1.12.0** (20 Dec 2026), with everything else on main (speed, stress fixes, rebirth tree prices, usability sweep, move codes). Both parts (the match and the levels) went out together: they were ready at the same time. Engine 0.12 ms a tick on a 12-rival Continent; on screen about 0.9 ms a frame (phone) and 0.8 ms (PC) for Landfall's own work. Bot win rates in BALANCE.md "Landfall rivals (1.12)" (casual Easy 72 to 83%, Normal 52 to 58%, Hard 22 to 34%). Pacing robot Completion 90%: 15.10 days before, 14.70 after (inside 0.5). Left for later: the PC match leaves the side rail empty until chips or feed lines appear; skilled players are only a little better than casual in Continent team games.
