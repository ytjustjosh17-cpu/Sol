# Sol 1.6 plan

A full review of the game, then one big release (1.6.0).
Six research passes fed this plan:
- how the systems connect
- code, stress, security and speed
- the Earn screen
- design on phone and PC
- a new logo
- a play test through the real buttons

The owner's decisions:
- version 1.6.0
- redo Earn on phone and PC
- pick the logo after persona reviews
- numbers may change, but the game never gets easier
- release when done; the release still waits for the owner's Approve

## 1. Earn, redone

### PC: "One Earn"
- Cash is the hero, big and centred above the tower. It is no longer hidden in the top corner.
- Under the cash: "+£X/h". With auto deposit on, the line becomes a bank icon and "£X in bank".
- The status bar hides its cash box on Earn only.
- A row of three whole-tile buttons sits under the tower: Level, Boost and Auto clicker. Only the best action is filled.
- The right column holds:
  - Next step
  - Daily gift
  - To claim
  - Goals (3 rows)
  - Recent, with "This session" in its header
- "Collect" on Next points to the gift, never to Goals.

### Phone: "Stage"
- Cash is centred and large, with "+£X/h" and net worth under it.
- Next step becomes one quiet row.
- A tray of three tiles, each with a word, a value and its own bar.
- The Level pill above the cash is gone; Level lives in its tile.
- It fits small, short, landscape, fold and tablet sizes.

One rate style everywhere: "£X/h". One word: "Claim".

## 2. Systems that did not connect
- The daily goal "Spin the daily wheel" never finished. Fixed.
- The monthly goal "Catch 12 golden suns" never counted. Fixed, and old saves are moved over.
- The expansion gain shown now matches what is paid.
- Order deal payouts:
  - show the time left
  - count in net worth
  - are paid before a rebirth
- The widget shows the same away rate as the game.
- Stats shows every income flow: companies, rent, dividends, mining, staking and interest, with totals.
- Smart spend:
  - can open the next company
  - can buy synergies
  - says why when it buys nothing
  - still uses cash only
- Day goals made before your first company are remade once you open one.
- Reset keeps your settings and starts the guide again.
- A rebirth claims what is waiting, or says it will be lost.
- Sun Forge no longer says "capped" on ordinary wins.
- The wheel pays through the normal pay path.
- "Rush" wording matches what it boosts.
- Guide pointers work on PC (steps 3, 4 and 8) and on phone (steps 3 and 4).
- Small fixes:
  - "1 round", not "1 rounds"
  - a unit buy plays the buy sound
  - What's new hides PC-only lines on phone

## 3. Stability, from the owner's PC log and stress tests
- The repeated `get_meta` error spam is stopped, with a new rule so it cannot come back.
- Update checks back off when GitHub says "too many requests" and log it once.
- The update tag is checked before it is used in a file name.
- The log records start-up time and a regular "still running" line. Paths to user folders are removed from problem reports.
- Leaks fixed: nodes left over after opening Rebirth and Casino. A test opens every page three times and checks nothing is left over.
- The clock:
  - jumping forward and back no longer freezes daily, weekly, calendar and streak
  - the stuck clock no longer travels in a backup code
- A celebration closing early no longer errors.
- Errors after closing a dialog with Esc, or sorting a table, are fixed. Tests now fail on those errors.
- Huge numbers:
  - money past the last suffix shows as 1.2e40
  - rebirth points are capped
  - a backup file over 5 MB is refused

## 4. Speed
- PC Shares ran at about 5 fps on a late save. The dividend number is now cached.
- Hidden PC pages stop refreshing.
- The save file is smaller: price history is rounded.

## 5. Design system
- **PriceChip:** one look for every "buy" or "claim" button. A fill means "best next buy" and nothing else.
- **Tokens in code:**
  - text sizes from Kit (new rule)
  - motion QUICK 0.14, STANDARD 0.28, SLOW 0.45
  - no bounce on things you do again and again (units, Boost, tab icons)
- **Colour roles:** amber means warning, gold means casino. The tree and the bank icon use plain text colour.
- **Share logos:** flat marks in their sector colour, with no glossy tile and no purple.
- **Casino buttons** (Spin, Deal, Draw) sit above the bottom fade.
- **PC pages fill the screen:** Settings, Goals, Stats and Rivals get two columns. On PC, each section header gets a thin skyline band with the sun rising as you finish the game.
- **The phone layout stays as it is** apart from Earn, the chips and the fixes above.
- Small fixes:
  - Stats uses "Hour, Day, Week"
  - the PC key reads "▼ Fading", not a colour name

## 6. New logo: "Split sun"
- The sun disc is cut once along its horizon: the top half slides left, the bottom right. It reads as an S, a setting sun and money moving.
- One red, no stripes, no glow. It stays clear at 16 px.
- It goes on:
  - the app icon, Android and Windows, with every size checked
  - the PC sidebar
  - a boot splash
  - casino signs
  - the widget
  - the rebirth centre
  - the README and the social preview
- Before it ships, independent reviewers compare it blind against the runner-up at small sizes.

## 7. Clean up
- Remove dead code: unused constants, functions and icons.
- Remove about 30 checks for functions that always exist (new rule: no `has_method` on Game).
- Keep one copy of shared pieces: the casino chip table, the bet ladder and the "per hour" text.
- Refresh ARCHITECTURE.md where it is out of date.

## Checks before release
- The pacing robot first learns to do everything a player does: wheel, claims, restock and convert. Its new numbers are the baseline.
  - It runs again after the money changes. Day 90 must not come sooner. If it does, numbers are retuned before release.
- Every rule passes, and the full suite says ALL PASS.
- New tests for the stress cases above.
- Old saves (version 26) load and are checked.
- Every screen is rendered on all device sizes, phone and PC.
- The release scan for private details passes. Nothing secret is published.

## Not in 1.6 (needs the owner's decision)
- Splitting game_state.gd into smaller files: big and risky. Later, on its own.
- Smaller APK and EXE through custom engine builds: 29 MB could become about 14 MB, but builds take longer.
- Giving the signing key to the publish step only.
- Thumbnails without their own suns: kept for now.

## Not fully covered by the play test
These are still checked by the existing tests:
- jobs, restock, the casino edge, monthly claim and combo
- the splash, waking from away, and haptics
- the PC pickers and sliders
- screen readers: Godot 4.4 cannot speak to them yet
