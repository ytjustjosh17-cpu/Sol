# Bug hunt (1.12.2)

The owner asked: "there are a lot of issues with the game; find them and fix them all so there are none", then "I don't just mean bugs, but how the gameplay works and other stuff".

Zero bugs can't be proven. This page lists what play-testers found, how bad it is, how to see it, and what happened to it. The IDs (A1, B2 ...) match the fix groups: A rules and saves (`game_state.gd`, `game_save.gd`), B casino, C Earn, away card and guide, D pages (Business, Profile, Bank, Rebirth), E Landfall, PC shell and keys, F Kit, toasts and web.

Status: **open** (found, not fixed yet), **fixed** (with a test), **left** (with the reason), **proposal** (a design change for the owner).

## Wave 1: 25 testers

How they played: real headless runs of the game with scripted taps (touch with a few pixels of wobble), Game calls, time skips, saves and reloads, screenshots they looked at, and the web build in Chromium. Sizes: 320 x 568, 390 x 844, 844 x 390, 768 x 1024, the PC design at 1024 x 640, 1366 x 768 and 1920 x 1080. Money from £0 to £1e44.

- Bug areas (8): Earn, Business, Invest, Casino, PC, Landfall, Rebirth and saves, Web.
- Players (17): brand new, day 3, day 10 after 2 rebirths, after 5 rebirths, day 25, 2-minute check-ins, back after a week, binge, never reads, old slow phone, optimiser, exploit hunter, three gamblers (high roller, grinder, chaser on tilt), Landfall fan, PC only, big text and Reduce motion, bored friend on day 5.

Counts after removing repeats: 6 high, 55 medium, about 70 low, plus feel notes and proposals.

## High

| ID | Area | Bug | How to see it | Status |
|---|---|---|---|---|
| E1 | Landfall | Held sideways the map is a 586 x 44 strip: you can't see the island or aim | 844 x 390, open Landfall, Play | fixed |
| A1 | Invest | Clock back then forward pays 8 h of dividends again, over and over | Own shares; set the clock back 8 h, then forward | fixed |
| A2 | Business | Moving the clock forward finishes company expansions (up to 48 h) at once | Start an expansion, clock +7 days | fixed (expansions; coin locks and the boost wait still follow the clock, accepted) |
| B1 | Casino | All in, Half and Max fill a rounded amount; half the time it is above your chips and Bet refuses | Chips £141,795,312,101: All in shows 142B, Bet says "You have £142B in chips" | fixed |
| B8 | Casino | At Extra text on 320 wide, Roulette and Sic Bo run off the right (Buy, Rebet cut off); the daily wheel's result text runs off its sheet | Settings, Text size Extra, 320 x 568 | fixed (Classic slots Spin needs a scroll at Extra on 568 high) |

## Medium

| ID | Area | Bug | How to see it | Status |
|---|---|---|---|---|
| A3 | Earn | A claimed Rush or Frenzy is lost on close (not saved) | Claim a Rush, close and reopen | fixed |
| A4 | Earn | Claiming a medal counts as earned: it finishes "Earn £X" goals and fades the head start | Claim a medal reward with an earn goal open | fixed |
| A5 | Rebirth | A running shipping or building job is lost at rebirth, unpaid | Start a job, rebirth | fixed |
| A6 | All | A slow phone or a hitch pays less than real time (5 fps pays 0.67x; a 4 s hitch pays 8%); the game drops to 5 fps when the shade is pulled down | Engine at 5 fps, compare cash with income | fixed (up to 5 s a frame; the shade drops to 10 fps, was 5) |
| A7 | Web | On a phone browser nothing pays after the tab comes back until the first tap | Hide the tab, come back | fixed (no browser test here) |
| B2 | Casino | With many chips the smallest bet is above the most a win can pay, so every bet loses | Plinko with chips 1e15 against income | fixed |
| B3 | Casino | "Max" is only paid in full for even-money wins on table games; capped rounds say nothing | Blackjack natural at Max | fixed |
| B4 | Casino | Buy chips opens with a negative amount when cash is in the minus | Loan payments take cash below £0, Buy chips | fixed |
| B5 | Casino | Autospin with Reduce motion runs 14 spins a second | Reduce motion on, Auto 10 | fixed |
| B6 | Casino | Autospin out of chips opens the Buy chips sheet by itself | Autospin with almost no chips | fixed |
| B7 | Casino | Leaving video poker mid-hand redraws all 5 cards, losing a made hand | Deal a pair, press Back | fixed (settles as dealt) |
| C1 | Earn | Away card says "+£40.6M in your cash" while £7.9M went to the loan; the loan line is hidden | Return after a long gap with a loan | fixed |
| C2 | Earn | The 8 h away limit is hidden behind the small arrow | Away 11 h | fixed |
| C3 | Earn | The away Buy row's "8 h" wait goes stale | Pause and resume with the page open | fixed |
| C4 | Earn | "New: Bank" and "New: Goals" never show while a reward waits | Unlock Bank without claiming | fixed |
| C5 | Earn | "Level 13 £254M" reads as your level; it is the next level's price | Earn tray | fixed |
| C6 | Earn | Boost tile "8:00" doesn't say ready, running or cooling down | Earn tray | fixed |
| C7 | Earn | PC: a double click on the away Claim opens another page | PC design, double click Claim | fixed |
| C8 | Guide | Step 9 has no ring off Earn; step 10's ring is off screen; PC steps 5 to 7 name phone sections | New game, follow the guide | fixed |
| D1 | Business | "Fill all" quotes the wrong price and count with Budget or Premium units | Premium shop, More | fixed |
| D2 | Business | PC: a second click within 0.45 s is dropped, even on another row | PC design, click two rows fast | fixed |
| D3 | Business | Company page 36 px too wide at 390 when Service shows | Company at 78% condition | fixed |
| D4 | Business | Head office sells "Better managers" for £2T when the tree already made it 0%; "Stronger taps" cut at 320 | Late game, Head office | fixed |
| D6 | Profile | Money breakdown leaves out Bank savings, so it doesn't add up | Savings in the bank, Profile | fixed (chips and deals still have no row) |
| D7 | Invest | Miner Auto-sell says a 1% fee; it is 0.5% | My PC, Crypto Miner | fixed |
| D8 | Bank | PC "How it works" line about Auto deposit is wrong; with a loan, terms look live but are paused; Break uses a list position | Bank page | fixed |
| D9 | Rebirth | "Waiting won't give more points" shows when waiting gives +49%; Sprint (2 days) can't be met in a 5-day run; a double tap picks a twist | Rebirth 1 or 2, double tap Rebirth | fixed |
| D10 | Rivals | Your row shows twice | Rivals page | fixed |
| E2 | Landfall | Sideways end card: Play again and Home off screen; small screens hide unlocks and challenges | Finish a match at 844 x 390 | fixed |
| E3 | Landfall | A match left open when the app was closed counts as a loss next time, silently | Close mid-match, reopen Landfall | fixed |
| E4 | PC | The window's X ends a Landfall match without asking; Esc while typing closes the window | PC design | fixed |
| E5 | PC | Landfall on PC says "Tap" everywhere | PC design, Landfall | fixed |
| E6 | PC | Number keys don't match the icons you can see | Fresh PC game, press 3 | fixed |
| E7 | PC | 1024 x 640: Stocks and Coin Wallet market list below the fold | PC design, Stocks | fixed (a "Market below" cue) |
| F1 | All | Long toasts wider than the phone, cut on both sides | Enter a bad code | fixed |
| F2 | All | Toasts sit over the cash figure and page titles | Level up, pass a rival | fixed |
| F3 | Web | The browser Back button leaves the game | Open a sheet, press browser Back | fixed (home tab: a second Back stays in the game) |

## Low (fix if cheap)

| ID | Area | Bug | Status |
|---|---|---|---|
| A8 | Earn | Clock set back in play: the x3 boost's "ready in" grows | fixed |
| A9 | Saves | Name filter lets 5 invisible direction marks through | fixed |
| A10 | Saves | A damaged long backup code gets a vague message and an engine error | fixed (damage deep inside a code still logs an engine line) |
| A11 | Earn | Away notes call a matured term "Interest"; reinvested dividends missing from the away total | fixed |
| A12 | Bank | Breaking a term by list position | fixed |
| A13 | Landfall | Rebirth closes an open match without the quit loss | fixed |
| A14 | Landfall | Restoring an old code can re-roll a match | fixed |
| B9 | Casino | Wording: auto stop says 20x for every choice; rakeback is paid in chips; jackpot restart line; "Over the table limit"; a jackpot on a huge stake shown as a win | fixed |
| C9 | Earn | Rush claim row says "x2 income" (it doubles companies and rent) | fixed |
| C10 | Wording | Phone goals say "Press"; PC strings say "Tap"; a wrong rates comment | fixed |
| C11 | Earn | "Away 11:01" looks like a clock | fixed |
| C12 | Earn | "Cash sitting idle? The Bank pays interest" while a loan pauses savings | fixed |
| D5 | Business | Megaprojects perks line cut at 320 | fixed |
| D11 | Profile | "Game done 7%" after every rebirth; two records without a date; Stats chart caption under the line | fixed ("Done this run"; record dates for Rebirths and suns left) |
| D12 | Business | Service all with short cash; Sell sheet says "half its value" (it's 30% of what you put in) | fixed |
| E8 | PC | Stocks and Coin Wallet row labels cut at 320 and sideways | not reproduced (a defensive refit added) |
| E9 | Landfall | Start banner's icon clipped | fixed |
| F4 | All | Rare engine error from a freed control during long autospin | fixed |
| F5 | PC | Rare error when the top bar updates after closing | fixed |
| F6 | PC | The guide bar sits over content bottom-left | left: the guide shows in the first minutes only, and any spot covers something |
| - | All | Money past £999Dc shows as £1e36 with one figure; £999,999 shows as £1M | left: past normal play; the rounding is the short style |
| - | Casino | At 1e29 chips small wins can't move the total (float) | left: unreachable in play |
| - | Invest | Coins unlock early with the clock moved forward (no money gained) | open |
| - | Invest | Holdings under a penny can't be sold | left: worth under 1p |
| - | Web | AudioContext warning before the first tap | left: browser rule, sound starts on the first tap |

## Gameplay and feel

| Sev | Kind | Note | Status |
|---|---|---|---|
| medium | confusing | Rebirth 2 is slower than rebirth 1 and pays fewer points; runs 2 to 5 feel the same | proposal (owner is deciding tree prices and run speed) |
| medium | unbalanced | Tapping at 7 a second pays 15 to 35 times idle income; BALANCE.md still described the removed tap heat | owner deciding; doc line fixed |
| medium | unfair | Clock forward while paused pays 8 h each time | left: accepted by the coordinator (single player; it only helps a cheater) |
| medium | unbalanced | The biggest loan every day is the best move all game | proposal |
| medium | unbalanced | Graphics cards are the best buy days 3 to 15, but their payback is never shown | open |
| medium | pointless | "Better managers" pays back in 454 days; managers lose money for active players | proposal |
| medium | unbalanced | Savings and 7-day terms beat the best listed buy late on, but Compare never lists them | passed to the Compare helper |
| medium | pointless | Phone Invest > Shares is one "Open in My PC" card | proposal |
| medium | samey | Earn looks the same from £0 to £500M | proposal |
| medium | tedious | Landfall pays 10% from the 4th match a day and nothing from the 9th; challenges reward practice matches fully | proposal |
| medium | confusing | Times written six ways ("3h 27m", "1 h 4 min", "in 12 h") | open (cheap ones) |
| low | clunky | Claim hides the away Buy offer; the card never suggests a new company | proposal |
| low | confusing | Tap value falls just after "£19 a tap" (the head start fading) | proposal |
| low | tedious | Head office and Away steps rebought every run late on | proposal |
| low | pointless | Late game: full tree, spare points buy little; rivals end at £6.9Qi | proposal |
| low | feedback | Achievements show two counters; Settings options lack a line of help | open (cheap) |

## Wave 2: 12 testers (round 2 fixes on main)

Six fresh-eyes testers (new player on a 360 x 640 phone, the computer, tablets and sideways, the web, an exploit hunter, a day 7 player) and six re-testers on the areas with the most bugs (casino, Earn and the away card, Landfall, Bank and the new loan and manager rules, rebirth and saves, the PC apps with set prices).

Counts after removing repeats: 2 high, 16 medium, about 25 low. No working exploit; every price shown matched what was paid.

| ID | Sev | Area | Bug | Status |
|---|---|---|---|---|
| G1 | high | Guide | Closing the app in the first minute ended the guide for good | fixed |
| G2 | high | Casino | At Extra text on a 320-wide view the casino sheets (rakeback, bonus buy, jackpot, paytable, info) are wider than the sheet | fixed |
| G3 | medium | CI | Earn's car headlights made a new shape every frame at dusk (main went red) | fixed |
| G4 | medium | Earn | Income shown after time away was the old rate, so a buy seemed to cut income | fixed |
| G5 | medium | Web | Long toasts showed as an empty pill on a phone browser | fixed |
| G6 | medium | Web | On a computer browser, Back never left the page | fixed |
| G7 | medium | Earn | Computer: a double click on Claim could still open another page (guard too short) | fixed |
| G8 | medium | Landfall | An early knock-out left the match open, then "left open" showed next time | fixed |
| G9 | medium | Landfall | Sideways end card with every line at once pushes the buttons off | fixed |
| G10 | medium | Guide | Step 4 covers the Units card at 360 x 640; the last step stays for hours | fixed |
| G11 | medium | Casino | Locked casino looks live; "16 points" with 2 to spend; three wordings | fixed (computer: the shut Casino still opens beside the section) |
| G12 | medium | Computer | Key 1 does nothing in the Casino lobby | not reproduced (keys made sturdier) |
| G13 | medium | Casino | Roulette and Sic Bo still too wide at Extra text on a 320-wide view | fixed |
| G14 | medium | Casino | Leaving blackjack mid-hand loses the stake | fixed (it stood and paid; now it says so) |
| G15 | medium | Casino | Casino night: game pages show a Buy that does nothing; the jackpot row shows | fixed |
| G16 | medium | Casino | The opening bet can already be capped with many chips | fixed |
| G17 | medium | PC | Camera's How to play card covers the count at 320 x 568 | fixed |
| G18 | low | Bank | Loan heat carried through a rebirth | fixed |
| G19 | low | Saves | Text that isn't a code got the bare "didn't work" | fixed |
| G20 | low | PC | A blocked part showed a wait-for-cash chip | fixed |
| G21 | low | Profile | No loan row in the money list | fixed |
| G22 | low | Rivals | The pinned You row hides the rival above you | fixed |

## Wave 3: 8 testers (round 3, on the 1.12.5 code with round 3's first fixes)

Fresh eyes: a new player who closes and reopens mid-guide, Extra text on 320 and 360 phones, a computer player with mouse and keys, day 3 and day 12 players, sideways phones and a fold cover, saves and time away. Re-test: the casino. Plus an exploit hunter who also mashed 6,500 taps.

Counts after removing repeats: 1 high, 15 medium, about 45 low. No working exploit, no crash, no lost progress.

| ID | Sev | Area | Bug | Status |
|---|---|---|---|---|
| H1 | high | Casino | The − and + bet steps stuck at £1K, then jumped to all your chips (powers of ten off by a hair); also big numbers like £1e66 showed as £9.98e65 | fixed (rule R22) |
| H2 | medium | Bank | A fast double tap on a term row locked the whole cap | fixed |
| H3 | medium | Earn | The away card showed the loan payment cut down to the pay | fixed |
| H4 | medium | Big text | Casino company page, Mergers, Stocks and Miner windows wider than the screen at Extra text | fixed (a new width check in fit_test at Extra text) |
| H5 | medium | Landfall | Sideways: the end card hid lines it had room for; the match was cramped; Home's choices were screens down | fixed (the match fills the screen) |
| H6 | medium | Casino | Tower, Forge and Crash's main button below the tab bar at 320 x 568 (reachable by scrolling) | fixed |
| H7 | medium | Casino | Casino night: jackpot words shown, wins trimmed 3% for a jackpot it can't win, "tap Buy" toasts | fixed |
| H8 | medium | Bank | Net worth counted a loan's future interest, so borrowing cut it and repaying early raised rebirth points | fixed |
| H9 | medium | Bank | With a loan, the Pay back card sat at the foot of the page | fixed |
| H10 | medium | Guide | Opening a company before Level up left the guide pointing at nothing | fixed |
| H11 | medium | Computer | A second Esc in a Landfall match left it and lost it | fixed |
| H12 | medium | Computer | Enter on the rebirth confirm reset the run | fixed |
| H13 | medium | Camera | How to play covered the 3-2-1 on some mini games at 320 x 568 | fixed |
| H14 | low | Wording | Profile's loan "left" didn't match the Bank; "1 days played gift" | fixed |
| H15 | low | Saves | A code whose first letter a phone made small was refused | fixed |
| H16 | low | Start | Items named the casino page, so it loaded at start | fixed |

## Wave 4: 7 testers (round 4, on 1.12.9 with the new Blueprints, run plans, spend by branch, lazy pages and offline web)

Fresh eyes: run plans and the tree, the speed changes (pages built late), a new player, a computer player, the offline web game, big text on small phones, and a day 5 player coming back after 2 and 7 days. Plus an exploit hunter.

Counts after removing repeats: 3 high, about 27 medium, about 40 low. One working exploit (a job started just before a rebirth was paid in full), fixed.

| ID | Sev | Area | Bug | Status |
|---|---|---|---|---|
| J1 | high | Computer, web | A sleep, a hidden tab or a window left in the background paid almost nothing on return (since 1.12.8) | fixed, shipped in 1.12.9 |
| J2 | high | Computer | A row's Buy (and a home card's button) also opened the company beside it | fixed (1.12.11) |
| J3 | high | Web | Update while offline wiped the offline copy | fixed (1.12.11) |
| J4 | high | Rebirth | Spend by branch bought on a double tap | fixed |
| J5 | high | Big text | Rebirth branch names cut to two letters; second lines invisible on Profile, Megaprojects, the away card and Items | fixed (fit_test fails any clipped wrapping label) |
| J6 | medium | Exploit | A job started just before a rebirth was paid in full | fixed (paid for the time run) |
| J7 | medium | Web | No offline copy after an update, or after one visit; taps lost on a quick reload | fixed (1.12.11) |
| J8 | medium | Rebirth | Head start and tap words didn't match what is paid; plan choice closed silently; forecast left out the plan | fixed |
| J9 | medium | Earn | Goals advanced while locked; offers never lapsed; the week-away secret paid silently; away cap said 10h for 10h 15m | fixed |
| J10 | medium | Guide | Step 3 didn't say to open a company; the ring and card floated over pages covering Earn | fixed |
| J11 | medium | Big text | Wheel's Close off the sheet; Stocks sort, coin, property, casino stats too wide or cut; away card buttons under the tab bar | fixed |
| J12 | medium | Invest | Coin swing read as earnings ("11% a day"); "on your PC" though the phone buys | fixed |
| J13 | medium | Casino | Casino night ended on one Back or a tab, with no question | fixed |
| J14 | medium | Lazy pages | Roulette's mat broke after turning; Stocks rows lost lines | fixed |
| J15 | low | Wording | Bank chips and toasts, Goals times and hints, blueprint tip, "+1 golden sun" for two, "pts" | fixed |
| J16 | medium | Computer | Locked Casino opens as a side panel; Stocks market below the fold | left (layout work for a later batch) |
| J17 | low | Many | Earn Next line cut at 360 after a rebirth; deal title cut; rebirth map legend overlaps; Landfall Enter on the leave box; F1 keys; Recent after rebirth | left (low, logged for the next round) |
| J18 | low | Rebirth | Plan effects not shown on Business, Property, Miner or Head office; "+1 h" offered under Hands off | left (needs a design call) |

## Wave 5: 6 testers (round 5, fresh eyes, on 1.12.12's code)

A brand-new phone player, a day 10 player with 3 rebirths, a computer player, small screens (320 Extra, sideways, fold, tablet), an exploit hunter and a side-games player.

Counts after removing repeats: 2 high, 11 medium, about 25 low. No working exploit.

| ID | Sev | Area | Bug | Status |
|---|---|---|---|---|
| K1 | high | Messages | A long toast drew nothing (an empty pill): round 3's test read the settings, not what was drawn | fixed; the test now checks lines shown and the label's real box (proven to fail on the old code) |
| K2 | high | Run plans | Landlord could lower rent early in a run | fixed by the run plan helper (1.12.13) |
| K3 | medium | Rebirth tree | Rent, dividend and mining words overstated near limits | fixed by the run plan helper (1.12.13) |
| K4 | medium | Landfall | A tab tap dropped a match without asking; the hint line was invisible on narrow and sideways phones | fixed |
| K5 | medium | Rebirth | A waiting Rush or Frenzy was started and wiped by the rebirth | fixed |
| K6 | medium | Goals | The daily gift box showed a new price after it was claimed | fixed |
| K7 | medium | Guide | Off Earn: no "Back on Earn", and "Have a code?" covered other tabs | fixed |
| K8 | medium | Profile | Net worth blank at £0 | fixed |
| K9 | medium | Rebirth | The confirm said companies are lost but three come back free | fixed (a Start line) |
| K10 | medium | Computer | Esc on My PC closed the window, not the side panel; Business ran under the side panel at 1024 | fixed |
| K11 | medium | Goals | Claim names cut at 320 | fixed by the run plan helper (1.12.13) |
| K12 | low | Many | Away card name, "-0%", fold-cover medal and Compare lines | fixed |
| K13 | low | Many | Crash and poker leave silently; camera's stale weak-take card; Power supply price; tip card under the leave box; row padding; Convert under the fade; "QA" in capitals | left (low, next round) |

## Wave 6: 6 testers (round 6, fresh eyes, on 1.12.14's code)

A returning phone player, tablet and sideways turns, a late-game player, a keyboard computer player, a second exploit hunter and a settings and accessibility pass.

Counts after removing repeats: 9 high, about 12 medium, about 20 low. No money exploit; the restore guard blocked real recovery.

| ID | Sev | Area | Bug | Status |
|---|---|---|---|---|
| L1 | high | Saves | "Use the cloud's game" on a second device was always refused | fixed (shipped alone) |
| L2 | high | Saves | Older copies were all refused after 10 minutes | fixed: allowed on their own device, not past a bet, trade, recording or upload (a rebirth can be undone; the question says its points go); each risky item audited and tested |
| L3 | high | Computer | A question with no main button left the keyboard on the page: Enter pressed a hidden Buy, Tab couldn't reach the question | fixed |
| L4 | high | Tablet | Turning moved open pages and counted as leaving: Casino night ended, poker stuck, blackjack stood, crash cashed out | fixed |
| L5 | high | Landfall | After a turn mid-match it shrank to a corner | fixed |
| L6 | medium | Saves | A restore changed this device's settings and kept the old text size layout | fixed |
| L7 | medium | Computer | Tab to the sidebar under a question; spend and restore questions defaulted to the costly choice; tree arrows panned while moving focus; focus not returned | fixed |
| L8 | medium | Earn | The away card's line with a loan was cut | fixed (Got it goes under) |
| L9 | medium | Big numbers | "QA" and "E14" in capitals on Business and company figures | fixed |
| L10 | medium | Casino | Video poker's pay table names cut at Extra text | fixed |
| L11 | low | Many | Coin lock undone by an older code; Records "0.0 days"; Rivals key with scientific numbers; pasted "s2" code | fixed |
| L12 | low | Many | PC Tab order starts at desktop icons; property title cut in the inspector; Buy toast and best-buy row wording; daily gift amounts after a return; late-game Mastery has no buy max; Rivals end at about £7Qi | left (low or design, next round) |

## Wave 7: five teams at once (round 7, on 1.12.16's code)

Five sessions hunted side by side, one area each: Earn and Business (A), money, PC, saves and the web (B), casino and Landfall (C), rebirth (D) and every screen (E). About 40 testers in all.

Counts after removing repeats (found / fixed): high 19 / 19, medium about 79 / 71, low about 75 / 47. One balance change (D): later rebirths open a little higher (target power 3.2, top 5.0e17), checked with the pacing robot.

| ID | Sev | Area | Bug | Status |
|---|---|---|---|---|
| M1 | high | Web | A second tab or a failed load could start an empty game over yours | fixed: one tab at a time, never starts empty, keeps your last taps |
| M2 | high | Saves | Older copies were still refused after suns, spins, gifts, Landfall, property and loans | fixed: each kind audited; what you had today stays had; bets, promotions, trades, recordings and uploads still refused |
| M3 | high | Business | Mastery Rent ranks and rent perks didn't raise all rent | fixed (rent shared with leases) |
| M4 | high | Business | A double tap on the last unit also started an expansion; a double tap on a company bought on the page it opened | fixed |
| M5 | high | Rebirth | A run played flat out could end in under an hour | fixed: later rebirths open a little higher; the current run keeps its target |
| M6 | high | Rebirth | A tapped rebirth could not be undone | fixed: the run before your last rebirth is always kept as a copy; goals and megaproject stages come back right |
| M7 | high | Screens | Split screens, folds and small computer windows cut Earn, Camera, Plinko, roulette, the wheel, video poker, Items, Stocks, Wallet, races and Profile | fixed |
| M8 | high | Computer | A second question opened from a first lost the keyboard | fixed |
| M9 | medium | Cloud | Closing Sol on a computer didn't save to the cloud first | fixed |
| M10 | medium | Bank, Settings | A double tap could break a term twice or reset twice | fixed |
| M11 | medium | Casino | Tower climbs in play counted as losses; free spins not saved at once; 21 after a split paid as Blackjack; race odds rounded up | fixed |
| M12 | medium | Landfall | Daily matches didn't count as the Daily map; a clock set back reset the pay cap | fixed |
| M13 | medium | Business | Compare, the tree and the forecast showed gains you wouldn't get | fixed |
| M14 | medium | Earn | Goals used UTC midnight; a late month asked for more than fits; the away card closed before you read it | fixed |
| M15 | medium | Screens | After turning, pages stopped scrolling to the end; long messages lost words | fixed |
| M16 | medium | Rebirth | Race out of time lost the first-go bonus; a changed clock could stick a megaproject | fixed |
| M17 | medium | Rebirth | The "?" said good time when it wasn't; "1 more points" | fixed |
| M18 | low | Many | About 47 small ones: Records, Profile Money total, Plinko This visit, Delete as Enter's choice, PC windows stuck to the mouse, sold company left in the list, capped win wording | fixed |
| M19 | medium | Many | Upgrade steps double during the x2 boost; Rent +% skips leases; property title cut in the PC panel; property improvements 1.25x at once | left (design calls for the owner, or next round) |
| M20 | low | Many | Price chips "in 9 min" wording, Better managers at the top stage, news ages, Good time flicker, repeat mega perk wording, Service pill at 320 Extra, Tap tower at 320 Extra | left (next round) |
