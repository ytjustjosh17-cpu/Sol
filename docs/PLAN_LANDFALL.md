# Landfall: more like a territory .io game (plan)

Owner: "Improve the Landfall game some more ... get it a bit more like OpenFront."
We borrow mechanics and feel only. Names, look and words stay Landfall's and Sol's
(dark teal, one red sun). Single player against rivals; no network play.

## Gap list (audit, 1.11.10)

Landfall already has a regrowing troop store (best half full), attacks that creep
along a border, flat-cost empty land, hills and towns, 45 s truces, three rival
kinds and three difficulties, 70% land or a 6 minute timer.

Missing or weak, next to OpenFront:

- Only three send buttons (25/50/75%); OpenFront's main choice is a fine slider.
- Land changes in jumps; the front picks random border cells, not a smooth wave.
- No numbers for what is in flight: no outgoing or incoming attacks, no retreat.
- No gold, no buildings: nothing to plan beyond "attack now or later".
- One island, no water play, no boats.
- Truces only on request; rivals never offer one, never truce each other; no cost to breaking one.
- Rivals do not keep a reserve, counter whoever hits them, or pick on the weak.
- The end card is a place and pay only; no story of the match.

## The 8 improvements

1. **Live borders.** The front takes the most surrounded cells first with a little
   jitter (an even wave), pockets of land cut off by one owner fall to it, and new
   land fades in over a quarter second (instant with Reduce motion).
2. **Troop slider.** 5 to 100% in 5% steps (default 30%, remembered: `lf.send`).
   Keys 1 to 0 (10 to 100%), Q and E or the mouse wheel step it.
3. **Clear numbers.** Chips for outgoing and incoming attacks with their troops;
   a pill on the map where each front is; "Send 45, about 14 cells" before you tap.
   Tap your own attack chip to pull back (a quarter is lost).
4. **Gold and two buildings.** Gold comes in every second from land. A **Fort**
   makes land near it dear and slow to take; a **Camp** adds troop room like a town.
   Each costs more than the last. Rivals build too.
5. **Water and boats, and a large map.** A second map, the **Archipelago** (larger,
   islands, 5 to 7 rivals, 10 minutes). Tap a far shore to send a boat with the
   slider's share; at most 2 boats each. Rivals land by boat too.
6. **Truces that matter.** 90 s. Rivals offer you one (a chip, never a pop-up),
   and make truces with each other. Breaking one marks you for 30 s: everyone hits
   you cheaply and nobody trusts you for two minutes.
7. **Smarter rivals with personalities.** Builder, Raider, Schemer and a new
   Seafarer. They keep a reserve, strike back at whoever hits them, pick on the
   weak and the marked, and wait for a good moment on Hard.
8. **End card with a story.** A land chart for every player over the match, and
   your numbers: peak land, cells taken, rivals beaten, buildings, time.

## Not changed

- Pay, daily bonuses and the x2 boost (`Data.LF_*`, `lf_finish`). The large map pays
  as the small one. So the pacing robot does not move; win rates stay in today's bands
  (casual Easy about 80%, Normal 50 to 65%, Hard 20 to 35%).

## Split

| Owner | Files |
|---|---|
| Engine helper | `lf_sim.gd`, `lf_map.gd`, `lf_ai.gd`, `lf_player_bot.gd`, `landfall_test.gd`, `landfall_bots.gd` |
| Screen helper | `pc_landfall.gd`, `lf_view.gd`, `lf_look.gd`, `landfall_ui_test.gd` |
| Lead | prefs (`lf.send`, `lf.size`, save v52), smoke, docs, CHANGELOG, merge, checks |

## Result

Released as **1.11.10**. All 8 built. Bot win rates (casual / skilled, 300 matches): Island Easy 78 / 94, Normal 59 / 74, Hard 26 / 55; Archipelago Easy 69 / 93, Normal 59 / 83, Hard 18 / 52 (BALANCE.md). Large map frame time about 0.5 ms on average. Left for later: pinch zoom on the phone's Archipelago (its cells are small; taps are forgiving).
