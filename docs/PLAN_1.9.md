# Sol 1.9 plan: smoother road, Pip the trading bot, and polish

The big idea: fix what the full review found. Fewer things at once on day 1, a first rebirth that feels worth it, something to do after day 21, runs that feel different, and the Bot Trader turned into **Pip**, a cute robot with its own PC app.

Nothing paid. No ads. The game still takes weeks. Every money change gets the pacing robot before and after.

Ship it in four parts (1.9.0 is all four). Each part is tested and pushed on its own.

---

## Part A: quick design fixes (from the screen review)

Done in 1.8.2 apart from item 12 (PC text size and the PC company page), which moved to Part D and is done in 1.9 (captions 13 px on a computer; a company page shows Grow, Improve and Extras one under another).

1. **Keys sheet on phone** is broken (text wraps every 2 letters). Phones hide it; the PC keeps it.
2. **What's new**: one bullet each, a bold first word, at most 7 lines, then "More".
3. **Tree complete**: the header stays on screen; shorter "spare points" button.
4. **Share chart**: the "avg" label gets a solid back so the line can't cover it.
5. **Miner**: the "+BTC" pop-up rises inside the rig, never over the title.
6. **Right tab lit**: a company page lights Business; a PC app lights the tab you came from.
7. **Company page**: one main button per card; "Afford in 51 min" goes inside the price ("£548K · 51 min").
8. **Bank**: "Paused: loan" once, as one banner.
9. **Settings**: no "On"/"Off" words beside switches.
10. **PC windows**: a plain X icon and a thin frame, so they match the rest of Sol.
11. **Red coin logos** get a thin outline in lists, so the sun stays the only big red.
12. **PC version**: small text one size up; the company page fills its empty half with upgrades.

---

## Part B: Pip, the trading bot (its own PC app)

The Bot Trader moves out of the Stocks app into its own app: **Pip**.

**Who Pip is**
- A small round robot drawn in Sol's style: teal body, one red light for an eye, little antenna.
- Pip has moods you can see: happy (a good day), thinking (trading now), sleepy (no cash in), worried (a big loss), proud (a new best).
- Short speech bubbles, 3 to 6 words: "Bought 12 shares!", "Quiet market today.", "I missed you!"

**Pip's job (clear, one line):** *Pip trades shares for you while you're away.*
- The app's home: Pip in the middle, the balance, and today's profit as one big number (green or grey, never red panic).
- A small chart of Pip's balance over 7 days.
- **Daily report**: when you come back, Pip says what happened in one line ("+£2.1M while you slept").
- The same strategies and upgrades as today, shown as cards with icons, not paragraphs.
- **Pip is useful first, cute second** (research): its job comes before its jokes. It speaks only when something happened (a trade, a new best, you came back), stays quiet otherwise, and has a few lines for each moment so it never repeats itself. On a loss it is humble ("Oops, I'll be careful"), never sad at you.
- Moods are a small set of states (idle, thinking, happy, oops, sleepy), each with a word beside it, so the face is never the only clue. Reduce motion shows a still Pip. A setting turns its bubbles off.
- Pip levels up with the existing bot upgrades; each level gives a small new look (a hat, a scarf, a jetpack). Looks only, no money.
- Put cash in and take it out exactly as today (same rules, same safety net). The Stocks app gets a small "Open Pip" link.

**Money:** no change to how the bot pays. Robot before and after to prove it.

---

## Part C: the gameplay fixes

### C1. One thing at a time (day 1 was too much)
- A **Next unlock** chip on Earn: "Next: Bank at £50K" with a small bar.
- Systems open in this order, each with a short "New!" moment (never a pop-up):

| Opens at | What |
|---|---|
| Start | Earn, Business |
| 1st company | Managers, the PC (videos) |
| £50K net worth | Bank |
| Stocks app bought | Shares, Pip |
| Coin Wallet bought | Crypto, then mining |
| £5M | Property |
| 3 companies | Goals and the calendar |
| Any time | Map (it has no money) |

- **Preview early** (research): the next unlock shows once you have about a third of the way, so you know what's coming. Never more than 2 or 3 goals in view, and never a wall of locks.
- Each unlock arrives with one line in the form problem, then answer: "Cash sitting idle? The Bank pays interest." Then the button.
- **Rescue rule**: if a player is stuck (no buy for 30 minutes of play), the next unlock opens anyway.
- Once opened, always open, even after a rebirth.
- Old saves: everything they already have stays open.

### C2. A first rebirth that feels worth it
- **Timing targets (owner):** the first rebirth opens and feels right at about **day 9 to 10**, the second run at about **day 7 to 9**. Waiting longer still gives more points, so a patient player can choose to. Today a rebirth opens at £10B added (about day 13), so the threshold comes down (about £1B to £2B added) with the points curve re-tuned so the same money gives the same points; the rebirth robot checks both targets and the whole tree's 60 to 90 days.
- **Rebirth forecast** on the Rebirth page: "Now: 110 points. At £1T: 506 points (+360%)." A small marker says **Good time** once waiting would add less than a fifth more per day.
- **First rebirth gift**: run 2 starts with your first three companies already open, so it is clearly faster than run 1 (the research: each run must feel quicker).
- **Every rebirth must speed up the start at once** (research): the first minutes of a new run are visibly quicker than last time, and every rebirth buys at least one node.
- A cheap first tree node that pays at once (the start cash node, priced so the first rebirth always buys it).

### C3. Something to do after day 21 (the late wall)
**Megaprojects**: five huge builds that open when you own every company.
- Each takes days and big sums, paid in stages: a Space Port, a Sea City, a Sky Rail, a Fusion Plant, a Moon Mine (made-up, no brands).
- At each stage you **choose** one of two perks (for example "companies +5%" or "rent +15%"), so it's a decision, not a wait.
- Finishing one gives a medal and a skyline piece on Earn.
- They reset on rebirth like companies. They count a little to 100%.
- **No deserts** (research): the robot checks the longest wait between buys after day 21 and it must stay short; a project stage is always within reach.

### C4. Runs that feel different
**Run twists**: at each rebirth, pick 1 of 3 twists for the next run.
- Examples: *Crypto boom* (coins x2, companies -10%), *Property market* (rent x2, shares -10%), *Lean start* (prices -20%, taps -50%), *Calm run* (no twist, no bonus).
- Harder twists give **more rebirth points** at the end (up to +20%).
- Always one plain choice, so nobody is forced into a twist.
- **Each twist changes how you play, not just a number against you** (research: a twist that is only "x0.5 income" feels like grinding). Better examples: *No managers* (every expansion by hand), *Small empire* (at most 8 companies, each earns more), *Crypto boom*, *Landlord* (start with a property, companies cost more), *Speed run* (prices -30%, the run must end by day 7 or the bonus goes).
- A twist's extra points are shown before you pick it.

### C5. The casino in your first run
- At the first £1B, a one-off **Casino night**: a free visit with a small pile of chips (about 10 minutes of income). The full unlock stays in the tree.

### C6. Coming back
- The away screen becomes a short briefing: time away, money earned, anything that stopped (a full store, an idle editor), and **one best next buy** with a Buy button.
- **Grace day** for the posting streak: miss one day and it holds.

---

## Part D: under the hood (no change you can see, but smoother)

1. **Phone speed**: work that runs every frame (company wear, earnings bookkeeping, counting labels) runs a few times a second instead. Check on the slowest phone sizes.
2. **Split game_state.gd** (13,400 lines): move the save and slot code into its own file first. No behaviour change; every test must pass.
3. **Faster tests**: show each suite's time, rebalance the lanes, and replace fixed waits with "wait until ready". Fix the two flaky tests. *Done: each suite and lane shows its time, lanes rebalanced (longest 964 s to about 570 s), leak_test waits until ready (255 s to 65 s), the map drag and the casino rail checks no longer flake.*
4. **Tidy**: delete 6 unused functions, archive old plans, update the test-time docs, and add one old save per version as a test file. *Done: 6 functions gone, plans 1.5 to 1.8 in docs/archive, ten real old saves (v24 to v42) in tests/fixtures/saves checked by saves_test.*

---

## Order and checks

1. Part A (quick wins), then Part D1 (speed).
2. Part B (Pip).
3. Part C, one piece at a time: C1, C2, C6, C5, C4, C3. Robot before and after each, all three robots (normal, keen creator, greedy miner) and the rebirth robot (two seeds).
4. Part D2 to D4.
5. A play test round: a beginner, a cheat finder, and a returning player with an old save.
6. Release 1.9.0. *Released 12 December 2026 (v1.9.0), with the web build and cloud save.*

**Save safety:** new saved fields (unlocks seen, twist, megaprojects, Pip's looks) each get a load default, a migrate step and a save version bump. Old saves keep everything they have.

**Robot checks added for 1.9:** the longest gap between buys (no "unlock deserts"), the first rebirth day (target 9 to 10), the second run's length (7 to 9), and the whole tree (60 to 90 days).

**Pace:** the game must never get easier by accident. C2 and C4 add rebirth points; the tree's 60 to 90 day target is checked with the rebirth robot.

## Owner's answers

1. **Pip** is the name.
2. Megaprojects: the five builds are fine.
3. Harder run twists give extra rebirth points: yes.
4. First rebirth about day 9 to 10, second about day 7 to 9 (C2).

## Research notes (Exa, December 2026)

- Rebirth points: Sol uses the cube root, the genre's balanced middle (10x money gives about 2.15x points). What matters as much: a visible speed-up at the start of each run, a named target to aim at, and a bonus every rebirth. (open-loop-games.github.io incremental-math prestige page)
- Timing: a multi-day idle game's first reset comes after days and later runs span days, which matches the day 9 to 10 and 7 to 9 targets. Show a clear "good time" marker rather than make players do the maths.
- Unlocks: preview the next thing at about 30% of its price (Kittens Game), add a fallback for stuck players (Universal Paperclips), explain each unlock as problem then answer (Trimps), and keep things open once unlocked. (incrementalgames.org onboarding guide)
- Late game: "the wall is where players quit"; give a new choice, not a longer wait; check for deserts with the robot. (gamedesign.gg, hayao.dev incremental codex)
- Challenges and twists should force a different strategy, not just a multiplier against you. (incrementalgames.org design principles, missroot.com prestige guide)
- Helper characters: useful first; a small set of named states; quiet when there's nothing to say; varied lines; a mute and a still version for reduced motion; humble about mistakes. (Game Developer "A Good Companion", ExodeUI mascot states, Kuri robot interaction notes)
