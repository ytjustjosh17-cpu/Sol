# Sol 1.13: clearer screens on phone, website and PC

The owner's words: text is "shoved in a small box" and the daily wheel "just isn't clean".
Nine helpers studied good design and checked the screens, three each for phone, website and PC (about 130 findings).
**No prices, prizes, odds or income change.** The look stays: dark teal, one red sun.

## Rules for every screen

1. One box, one fact. Never three lines in a small box.
2. Show the money, not a sum to work out.
3. Say a thing once per screen.
4. The rest goes behind "Details". Lists show 3, then "Show more".
5. One filled button per screen.
6. Small print is for labels only. Anything you decide on is bigger.

## Step 1: the owner's three complaints (v1.12.27)

| What | Change |
|---|---|
| Daily wheel | Every slice shows the money it pays now. The result is "+£17.2M" and "Chips" or "Cash". Chip slices get a chip edge, the key matches the slices, the explanations go. PC gets a wide two-column pop-up. |
| Casino panel | Chips and Win each get a clear place. Jackpot and Rakeback get their own full-size buttons (on a phone slot, on the machine's sign). "Buy bonus £1.88M" is one line. "£5K a line", "18.8x bet" and the second "20 lines" move to the info sheets. |
| Casino panel, PC | Side panel from about 55 words to about 23. Its stats stay in Casino stats. |
| Video upload | Built: last three videos, "Show more", "Details". Needs its notes and the full test. |

Checks: the winning slice's label equals the money paid; every slice label fits at 252, 260, 320 and 360; the taller slot panel at 320 wide, on short phones and with Extra text.

## Step 2: the overhaul (v1.13.0)

| Part | Where | Main changes |
|---|---|---|
| A. PC size | PC, wide browser | First, because every other PC change sits on it. Body text 14 to 16, smallest 13 to 14, taller rows, a roomier cash bar, shorter skyline band. |
| B. Earn, guide, tiles | All | Away card: time, money, one button, the rest in Details. PC drops the key list and repeated claims. The guide line never covers a row. |
| C. Business | All | Upgrade rows from four lines to two. "Earning more / less" instead of "In demand / Quiet". Compare and Mergers lose their paragraphs. New players see no empty chart. |
| D. Invest, Items, Bank | All | Coin Wallet card half the height, so coins come sooner. Items bonus is one row. The coin page puts "You own" first. Bank says "paused" once, not five times. |
| E. Rebirth, Goals, Rivals | All | "What a rebirth takes" becomes short lists. PC column from five cards to two. Bigger daily gift boxes, ticked only once claimed. |
| F. My PC | All | On a phone, apps fill the screen (text gets 13% more width). Buy and Sell never cut off in Stocks. Studio, Mail, Miner and Camera cut down the VidTube way. |
| G. Page top, Profile, saves | All | On a phone the title shares the cash row, so pages start higher. One name, "Saves", for saving and moving. |
| H. Website | Website | "Loading Sol", a percentage and "Try again". Text size works in short windows. Code and amount boxes stay above the keyboard. A quiet reminder that the game is only in this browser. "Reload for the computer layout" after widening a small window. |

One helper per file, never two: `earn_page`, `rebirth_page`, `bank_page`, `guide`, `trade_sheet`, `business_detail`, `pc_studio`, `ui_kit`, `casino_game`, `wheel_sheet`.

Settled where helpers disagreed:
- Wheel: money on the slices, no minutes.
- PC text: goes up (A).
- Trade pop-ups: phone layout stays, less small print; on PC the big figure is what you get.
- Guide link: "Cloud code?", since it takes only cloud codes.

## Step 3: the checks the owner asked for (v1.13.1 if they find things)

| Skill | Used on |
|---|---|
| apple-design | Pop-ups, sheets, motion, touch |
| ai-tells | Every changed screen and all new wording |
| award-3d-website | The website's loading page only. The game stays light and quick. |
| improve-and-stress-test | Stress test, security and speed. The search for outside projects is left out. |
| code-review | All the changed code |

## The owner's choice (the default is used until they say)

| Question | Default |
|---|---|
| Words under all five tab icons, not only the open one? (Three helpers asked for it.) | Stay as now |
| Mail: a bin icon instead of the "Delete" button? | Stay as now |

Other changes to a written design rule are listed in the change log and DESIGN.md in the same commit.

## Checks for every step

- Pictures before and after, on phone, tablet and PC sizes, small and large, with Extra text.
- PC-only changes: phone pictures must be identical.
- The website is built and opened here before a release. New pictures first: the first set missed most tablet and small laptop pages.
- Not testable here: a real iPhone keyboard, notch and Safari toolbar.
- Old wording checks are replaced, not removed. The full test and GitHub's check must pass. Release one step at a time.

## Time

| Step | Time |
|---|---|
| 1. Wheel, casino panel, videos | 2 to 3 hours |
| 2. Overhaul | 3 to 4 hours |
| 3. Skills and fixes | 2 to 3 hours |
| **All** | **7 to 10 hours** |

About half is waiting: each release needs about 25 minutes of tests here, 45 at GitHub and 15 to publish.
It starts once the casino drawing fix is in, as the last check on `main` failed on it.
