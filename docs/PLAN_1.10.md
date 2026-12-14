# Sol 1.10 plan: the long game

The big idea: give players a reason to keep going after the whole tree, cut the chores of late runs, and make cloud save safe on two devices at once.
Fewer taps for the same result, never more money for less time.

Nothing paid. No ads. No real brands. The game still takes weeks. Every money change gets the pacing robot before and after.

**Already under way in other sessions (not planned again here):** the town map is being removed, PC parts get about 40 to 50% cheaper, video making gets simpler from start to finish, and the tap upgrade numbers are fixed so "now + gain = after". This plan builds on those.

---

## Status (14 Dec 2026)

Released as **1.10.0**. Done: Part A, B1 to B4 (B5 dropped), Part C, Part D (D4: Inter stays on the web), E4 (docs tidy) and a play test round (cheat finder and a returning player with old saves; fixes in). Skipped for 1.10.0 (owner, to go sooner): E1 (split game_state.gd further), E2 (text size) and E3 (number style). Left for 1.10.x: the two-device casino fork and the jackpot salt in the PC save (BALANCE.md, open questions).

## What the review found (13 Dec 2026, v1.9.2)

- **Pace is on target early.** Normal robot, seed 1: first company day 0.3, £10B day 13.5, 90% day 22.3, every company day 20.3.
- **Rebirths are on target.** Rate robot, seed 1: first rebirth day 9.8, second run 8.8 days, whole tree day 65.8 (target 60 to 90).
- **After the tree there is nothing to do.** The robot's wait between real steps is 100 hours and still open on day 73. Spare points pile up with nothing to buy.
- **Late runs are chores.** Runs 10 to 15 last about 2 days each: rebirth, rebuy the tree, pick a twist, rebuy companies, again and again.
- **Cloud save can lose progress.** Two linked devices both save by themselves, and the last save wins, even if it is older play.
- **Busy screens.** The Rebirth header shows "20 points" beside "Rebirth +2.8K" (two different numbers), then three lines of figures. The away card can run to eight lines.
- **Claiming is tapping.** 19 achievements to claim one by one; the Waiting card too.
- Known from 1.9: Landlord beats Calm by about 3.7% late; a clock set forward finishes a megaproject stage early.

---

## Part A: quick fixes

1. **Rebirth header:** one big number, the points you get now. The forecast becomes two labelled lines ("Now", "At £10Qa"). The tree legend gets clearer shapes, not four near-same circles. *Done: two labelled lines and "To spend" in the header; the legend stays (its swatches are the node looks themselves).*
2. **Away card:** at most 3 lines (time away, money, the one best buy). The rest goes under "Details". *Done: on a phone the notes and the away-limit line open from "Away 1d 2h ›".*
3. **Claim all** on Achievements and the Waiting card: one tap, same rewards, one small celebration. *Already there (ClaimList shows Claim all with two or more; the away card's Claim takes all).*
4. **Earn hero money:** no pence once you pass £1M (the number jumps less). *Done: whole pounds from £100K.*
5. **Cloud row** in Saves moves up when linked, so it isn't below the fold. *Done: a linked game's Cloud section comes first.*

## Part B: new features

### B1. Mastery (after the whole tree)
- Once every node is owned, spare points buy **Mastery ranks**, one track per branch (8 tracks).
- Each rank is small (for example +1% income on that branch's thing) and costs 1.5 times the last, so it never ends and never runs away.
- Shown as a thin ring around the tree. A medal at ranks 10, 25 and 50.
- Answers the open question in BALANCE.md ("after the whole tree RBP has nothing to buy").
- *Done: five tracks (Companies, Taps, Rent, Dividends, Everything), so the stats with guard rails are left alone. Medals left out for now: they would count in completion.*

### B2. Fewer late chores
- Tree nodes already stay forever, so the real chore is buying about 50 nodes one tap at a time after each late rebirth.
- **Spend points:** one button on the Rebirth page ("Spend 2,816 points · 82 nodes") buys the cheapest open nodes in order, after one sheet. Same rule as the "With N points" line, so no pace change (the robot already buys this way). *Done.*
- Dropped: "Quick start" (shorter runs would pull the tree under its 60 days) and "Same again" (twist offers change each rebirth).
- Nothing happens by itself while you're away: these are buttons, not autopilot.

### B3. Past runs (was "the Ledger")
- Records, achievements and Profile's net-worth titles already keep what never resets, so a Ledger would mostly repeat them.
- Instead, Records ends with **Past runs**: each rebirth's run (what it made, its days, its twist and the points it gave), newest first, kept for good. *Done.*

### B4. City events (no fear of missing out)
- One small event a month for about a week (for example a Harbour Festival or a Night Market), with 3 to 5 event goals.
- Rewards are looks only, and a missed event comes back next year.
- Shown as a card on Goals, never a pop-up. Progress counts while you're away.
- *Done: 12 made-up events, three goals each from lifetime counts (taps, boosts, expansions, golden suns, deals, goals), a badge per event and year, shown on Goals. A clock moved to another month could win a badge early; badges are looks only, so it is left alone.*

### B5. Phone reminders: dropped (owner, 13 Dec).

## Part C: balance

1. **Landlord:** rent x2.0 (was x2.5, owner: yes), so it no longer beats Calm late. Robot before and after. *Done (BALANCE.md, 1.10).*
2. **Megaprojects and the clock:** a clock set forward moves a build on only as far as the away cap, like income (owner: yes). *Done.*
3. **Late runs:** check that B2's quick start keeps every run at 2 days or more, and the tree at 60 to 90 days.
4. **Mastery:** tuned so 100% (and the final £100Qi run) does not come earlier than today.

## Part D: web and cloud follow-ups

1. **No silent overwrites.** Each cloud save carries a save counter and play time. If the cloud copy is newer than the one this device last saw, Sol asks which to keep (plain facts: play time, net worth, rebirths), and keeps the other as an older copy in Saves. *Done: the server numbers each save (`n`), a save sends the number it last saw and gets `newer` with the cloud's facts instead of replacing it; Saves shows "Choose which game to keep".*
2. **Keep the browser save safe:** ask the browser for lasting storage (`navigator.storage.persist`), and add "Save to a file" and "Load a file" in a browser. *Done: `WebHost.keep_storage()` at start; Saves > File (web only).*
3. **Install and play offline (PWA):** a small app manifest and an offline cache, so a phone can add Sol to its home screen. Update stays the calm "Update ready" row. *Done: Godot's PWA (manifest, icons, service worker). Its cache is served first, so the page carries its own version and checks version.json before the game loads: on a newer one it drops the offline copy and reloads once (a sessionStorage guard stops loops); Refresh does the same (`Updater.REFRESH_JS`). `tools/web_update_test.js` proves offline start, a new release on the next visit, no loop, and Refresh (CI on every push and before each deploy).*
4. **Fonts on the web:** not confirmed, so the web keeps Inter for now (owner).
5. **First load:** measure on a mid-range phone; try to shrink the download (strip unused engine parts; the map's removal should help). *Done: measured as sent (brotli): engine 8.7 MB, game data 3.75 MB. The web preset now exports scripts as text (`script_export_mode=0`): the data compresses to about 2.1 MB and boots about 2 s sooner in a test browser. Stripping the engine needs a custom Godot web build: not worth it now.*

## Part E: under the hood

1. **Split game_state.gd** further (11,956 lines): rebirth and tree, videos, and megaprojects into their own files. No behaviour change.
2. **Text size:** a Settings choice (normal or large) built on `Kit.fs_*()`, checked by the device test on all 22 sizes.
3. **Number style:** short (£12.3M) or scientific (1.23e7), one rounding rule.
4. **Tidy:** archive PLAN_1.9.md and PLAN_WEB.md once done; refresh ARCHITECTURE.md for cloud and web. *Done: both in docs/archive; ARCHITECTURE, TESTING and README refreshed for cloud and web.*

---

## Order of work

1. Part A (quick fixes) and D1 (cloud conflict guard: it protects saves, so it comes first).
2. Part C1 and C2 (Landlord, megaproject clock), robot before and after.
3. B2 (fewer late chores), then B1 (Mastery), robot after each.
4. B3 (Ledger), then B4 (City events).
5. D2 to D5, then Part E.
6. A play test round: a beginner, a cheat finder (clock, cloud and two devices), and a late-game player with an old save.
7. Release 1.10.0. Small batches before that stay 1.9.x patches.

## Robot checks

- First, a fresh baseline after the cheaper PC parts and simpler videos land (they move money), so 1.10's before and after start from the right place.

- Normal, keen creator and greedy miner robots, seeds 1 and 2: every milestone stays in its range (BALANCE.md table). Nothing earlier.
- Rate rebirth robot, seeds 1 and 2: first rebirth 9 to 10, second run 7 to 9, whole tree 60 to 90 days, no run under 2 days.
- New: the longest wait between real steps **after the tree** (target under 36 hours, like after day 21).
- New: Landlord against Calm, income with every property owned: within 2%.
- New: a clock set forward 3 days during a megaproject build moves it on by the away cap only (smoke and stress tests).
- Cloud: two devices saving in turn never lose the newer game (server test plus a smoke test).

## Save safety

- New saved fields: Mastery ranks, the tree plan, the Ledger, event progress. Each gets a load default, a `_migrate()` step and a `SAVE_VERSION` bump (R7).
- The cloud save counter lives in `cloud.cfg`, not the save. An old cloud copy without a counter counts as "unknown" and Sol asks before replacing it.
- Old saves: everything they have stays; a save that already owns the whole tree opens Mastery at once.
- Package name, Windows save folder and the web storage name never change (R6, R15).

---

## Owner's answers (13 Dec 2026)

1. Mastery ranks after the tree: **yes**.
2. City events, looks-only, coming back each year: **yes**.
3. Phone reminders: **no** (B5 dropped).
4. Megaproject and a clock set forward: **fix it** (away cap).
5. Landlord: **rent x2.0**.
6. Fonts in the browser: not confirmed, so **Inter stays on the web** for now.

**Working together:** other sessions own cheaper PC parts and simpler videos (and releases for now), and the tap maths fix, map removal and cloud/web. Pull with rebase before every push, take the next free `SAVE_VERSION`, and only one session releases at a time.

---

## Research notes (December 2026)

- A second layer should open only once the first one flattens, and add a new choice, not just a multiplier. (Pecorella, "The Math of Idle Games, Part III"; teemo.dev layered prestige)
- Automate the layer below before adding the next, so late runs are choices, not repeat work. (incrementalgames.org prestige examples: Antimatter Dimensions)
- Collections that never reset, with visible milestones, answer "what now?" quietly. (Crystal Idle collections)
- Events without fear of missing out: rewards that come back, progress while away. (solodevstack.com "an idle game that respects your time")
- Offline time as a short briefing, honest caps. (gamedesign.gg "The Design of Waiting")
- Cloud saves: compare with the last synced copy, show both with plain facts, never let the newest clock silently win, keep the loser. (andrewaltimit.github.io save systems; persistly.app save conflicts)
- Web games: ask for lasting storage, offer a file export, a calm update prompt. (abratabia.com PWA storage)
- Accessibility: follow the system's reduce motion, offer text size and number styles, never colour alone. (teemo.dev UX and accessibility; Fantasy Idle wiki)

Sources:
- https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii
- https://teemo.dev/game-design/concepts/prestige-rebirth/systems/layered-meta-prestige/
- https://incrementalgames.org/guides/prestige-system-examples
- https://open-loop-games.github.io/incremental-math/design-playbook/prestige/
- https://crystalidle.com/wiki/collections/
- https://solodevstack.com/blog/idle-game-that-respects-your-time
- https://gamedesign.gg/articles/idle-and-incremental-game-design/
- https://andrewaltimit.github.io/Documentation/docs/gamedev/save-systems.html
- https://www.abratabia.com/pwa-games/pwa-storage.php
- https://teemo.dev/game-design/concepts/prestige-rebirth/systems/ux-ui-and-accessibility/
