# Computer design pass: coverage (1.11.5)

Every non-casino computer screen, rendered by `tests/screenshot.gd` with
`--desktop` (139 screens per size and money state), looked at by a vision
review, fixed, rendered again and looked at again. The casino, the phone and
tablet layouts were other passes.

Money states come from `--money=<n>` after `--` (cash, savings and earned all
set to it just before each picture): £0, £736 billion (`736e9`) and £999
quadrillion (`999e15`).

## Sizes and states

| Size | Kind | £0 | £736B | £999Qa | After the fixes |
|---|---|---|---|---|---|
| 800 x 600 | browser window (lays out at 960 x 720 units) | | verified | verified | verified (£736B) |
| 1280 x 720 | small window | verified (after only) | verified | verified | verified (£0) |
| 1366 x 768 | laptop, full screen | verified | verified | fixed | verified (£999Qa) |
| 1920 x 1080 | full screen | verified | fixed | verified | verified (£736B) |

Windowed and full screen lay out the same from the window's size (Kit reads
the window, never the device), so a window of a size is checked by the same
picture. A browser window being resized re-lays out live; 800 x 600 and
1280 x 720 stand for its small end.

## Screens (verified = no real issue found; fixed = issue found and fixed)

| Group | Screens | Result |
|---|---|---|
| Frame | status bar, sidebar (every shot) | fixed: cash panel inset, one label line, Casino lock |
| Frame | page beside the inspector | fixed: the page keeps 560 (`Kit.DESK_MAIN_MIN`), else the inspector covers it |
| Earn | 01 to 01f, 22, 29, 30, 43 to 45, 47, 48d, 49, 84, 86, 94, 95, 97 | fixed: narrow hero (Keys hint, tiles stack), waiting line wraps, compact Buy |
| Business | 02 to 05c, 18, 19, 28, 41 | fixed: Next buy price only, inspector edge, Sell company aligned |
| Property and Items | 07 to 07c, 10, 11, 12, 40, 42, 46 | verified |
| Shares, coins, news | 06 to 09i, 24, 80, 81 | fixed: 1D column whole, coin Risk column kept, When header whole |
| Bank | 48, 48b, 48c | fixed: chart labels, fixed terms columns |
| My PC | 70 to 79d, 82, 87, 90 to 98 (apps, video takes, Studio) | fixed: icon cell 88, windows cover the icon column cleanly, Speed Test dial |
| Goals | 15, 15b, 15c, 16 | fixed: City event card padding, no repeated title |
| Profile, Stats, Saves | 13, 13b, 23c, 23j | fixed: chart note matches lines, huge rise as times over |
| Rivals, Records, Achievements | 14, 14c, 17, 17b, 17c | verified |
| Rebirth | 33 to 34 | fixed: header fits with Mastery open, key labels whole |
| Settings and sheets | 23 to 23i, 25, 26, 32, 03b, 04b, 01d | verified |

## Before and after

`docs/screenshots/desktop-pass/` holds the main ones (`*_before.png`,
`*_after.png`): Earn with a coin open at 1366 and £999Qa, Bank at 1920,
My PC icons at 1366, Rebirth with Mastery at 1366, Business in an 800 x 600
browser window, Stocks at 1920. The before pictures used the fallback font
(Inter), the after ones the real fonts.

## Seen and left (taste or bigger than a pass)

- Wide 1920 tables (Achievements, Records) spread their columns; fine to read, a max width would be a redesign.
- The Stocks window's Buy and Sell sit below the fold at 1920 until you scroll the window.
- Video Studio windows at 1366 need a scroll for their charts.
- Disabled buy buttons lose their outline at £0 (the `PriceChip` look on every platform).
