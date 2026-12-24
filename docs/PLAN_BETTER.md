# Making Sol better: the 15 worst things

Fresh eyes, 24 December 2026. Every screen was rendered (phone, tablet, PC) and three stages were played by script: the first 30 minutes, day 3, and a third run.
Fun score, measured half, before: **37.5 / 50** (`tools/fun_score.py`).

## The short version

- The first 15 minutes are good: something happens every 20 to 30 seconds.
- The look is strong. It needs less on screen, not more.
- **The big hole is after the first rebirth.** Run 1 takes 3.9 days. Runs 2, 3 and 4 take 6.6, 8.0 and 15.3. From day 5 to day 15 almost nothing is new.

## Ranked, worst first

| # | What a player sees or feels | Proof | Fix | State |
|---|---|---|---|---|
| 1 | Rebirth feels like a loss: the next runs are slower than the first | Run 2 needs as long as run 1 to reach the same money (1.00), run 3 longer (1.03). Rebirth curve 0.8 of 7 | Blueprints: what you built before is cheaper and quicker to build again | done |
| 2 | Every run plays the same | Four twists, worth 5 to 20% points. Sprint asks for 2 days; early runs take 6 or more, so it never pays | Run plans with real rules, a bonus the first time you finish each one | done |
| 3 | The tree is a checklist | "Spend 578 points · 52 nodes" buys the cheapest first, with no choice shown | Choose the branch your points go into, and see what each gives | done |
| 4 | The Rebirth page is a wall of numbers | Up to five lines of small text above the map | One line for now, one button; the rest behind ? | done |
| 5 | Business: five controls before your first company | x2, New, More, "All serviced" (a dead button), Head office, Compare | Hide the dead button, one row for buying help | done |
| 6 | Rebirth help says the same thing four times | Page, ?, Details and the confirm sheet | Shorter confirm, one help sheet | done |
| 7 | Days 5 to 15 bring almost nothing new | "First-ever things" 0 on most visits; the longest gap is 7.5 days | A new run plan opens at each early rebirth (with 2), and each plan has three steps for the days after it | done; week two is still the weakest (FUN_SCORE) |
| 8 | Next says "17 min" when a minute of tapping does it | Minute 14 of a new game: £10K needed, tapping pays £37K a minute | Say the tapping time while you are tapping | done |
| 9 | Goals is a long page of bars | Season, gift, event, today, week, month, medals: 13 bars | Finished and far-off goals fold away | done |
| 10 | Red dots on three or four tabs at once | The design guide says red is rare | Dots only for something you can claim now | done |
| 11 | What's new is an essay | Nine paragraphs, six about one mini-game | Five short lines at most | done |
| 12 | The best buy is nearly always plain | 1.5 options near the best, of about 13 | Follows from 2 (plans change what is best) | done |
| 13 | PC: the cash figure sits on its own label | 3 px between "Cash" and the number, every page | A little smaller, more room | done |
| 14 | PC Property is baggy | Seven figures over two rows, half the page empty | Four figures on one row | done |
| 15 | Late runs are alike | 75% of late runs within 10% of each other | Follows from 1 and 2 | partly: rules differ, lengths alike |

## What good idle games do (mechanics only)

- **The reset is a decision.** You pick how the next run plays, on one screen, with a sensible default.
- **Change the rules, not only the numbers.** "Half income" is the same game, slower. "Demand moves every 2 hours" is a different one.
- **Show the way back.** Players who can't get back to where they were quit after a reset. Getting back should be quick; new ground should be slow.
- **Pay for trying things.** A first-time reward gets players off their favourite.
- **A tree is a choice when you can see what each path gives.**

Sources: Pecorella, "The Math of Idle Games" part III; Open Loop Games, "Challenges"; uyllii.com, "The prestige cliff"; gamedesign.gg, "Idle and Incremental Game Design".

## Guard rails

- The game stays weeks long. The pacing robot runs before and after each money change (BALANCE.md).
- Nobody loses anything they own.
- Tap strength, `INCOME_SCALE` and `REBIRTH_MIN` belong to another change and are not touched here.
