# Sol design guide

One world: a dark teal city at dusk with a single red sun.
Brutalist bones (big blunt type, hard shapes, lit windows), Apple manners (calm motion, glass, generous space, little text).
Reference mood: "red sun" dystopian brutalism. Concrete blocks in teal haze, one huge flat red sun, sagging cables, a few red windows. No sunset stripes, no neon colours.
If a new screen doesn't look like it belongs in that world, it isn't done.

Check any design change against this page and against `tools/check_rules.py` (R1 to R4).

## Colour

All colours are tokens in `game/scripts/ui.gd`. Never write a hex colour anywhere else (rule R1).

| Token | Hex | Use |
|---|---|---|
| `BG` | `#001414` | Page background (teal-black, never blue-grey) |
| `PANEL` | `#092225` | Cards, rows, sheets |
| `RAISED` | `#1C3A3B` | Dividers, pressed wash, selected segment, greyed-out fill |
| `SKY` | `#012B2A` | Art backgrounds |
| `TEXT` | `#D8E6E3` | Main text, primary button fill |
| `SUB` | `#8FAAA6` | Secondary text |
| `DIM` | `#4F6E6C` | Chevrons, unimportant marks |
| `TRACK` | `#2A4A4B` | Empty part of bars |
| `FAR` / `HAZE` | `#03201F` / `#08403D` | Distant skyline layers in art |
| `RED` | `#FF1A0F` | The sun, lit windows, the active tab, one alert per screen |
| `INK` | `#001414` | Text on light fills |
| `UP` / `DOWN` | `#7FCFA6` / `#EE7A6B` | Price and money changes only |
| `SECTOR_COL`, `COIN_COL` | muted | One tonal colour per sector and coin |

Rules:
- Red is rare. The sun, lit windows, the active tab and at most one call to action per screen. "Owned" and "done" marks are `TEXT`, not red.
- Up and down always come with ▲ or ▼ and a + or −, never colour alone.
- Accents are tonal and muted. No bright saturated pops, no gradients between hues, no purple.
- Colour roles (1.6): `WARN` (amber) means a warning and nothing else; `GOLD` is the casino's (and gold as a material in item art). A "can buy" mark, a done bar or the bank glyph is `TEXT`, never amber or gold. Sector tones (`SECTOR_COL`) colour share marks only.

## Logo: the Split sun

One flat red disc, cut once on its horizon: the top half slides left, the bottom half right, with a thin pale bar in the cut. It reads as an S, a setting sun and money moving. Sources and exact geometry (in units of the disc radius r) are in `tools/logo/split_sun/` (`geometry.txt`).

- Halves `RED`, bar `TEXT`, nothing else. One cut, no stripes, no glow, no gradient, no outline, never inside a coin or a ring.
- Gap (bar height) 0.16 r, each half shifted 0.43 r. Mark 2.87 r wide, 2.16 r tall; it fits a circle of 1.44 r.
- On light grounds and in one colour (Android themed icon, black or white) the bar goes and the cut stays open.
- Small: the bar stays at least 2 px. At 16 px there is no bar, just a 1 px gap (`win-tile-16.svg`); 16 and 32 px are hand-drawn masters, never scaled down from the big one.
- The name beside it is custom block lettering `SOL` (`wordmark.svg`, the lockups), not a font.
- In the game it is always `SunMark` (`sun_mark.gd`): `SunMark.paint(canvas, centre, r)` or `SunMark.new(r)` as a Control. Used by the PC sidebar, both casino signs (before SOL CASINO) and the centre of the rebirth tree. Never draw another sun mark by hand. Scene suns in the art (behind buildings) stay whole discs.
- The phone widget's `sol_widget_sun.xml` is the same paths as a vector.
- App icons: Android `game/android/icon_*.png` (192 legacy tile; adaptive foreground, background `SKY`, monochrome; the mark inside the 66 dp safe circle), Windows `game/assets/icon.ico` (16 to 256, `tools/windows_icon.py`), project icon `game/icon.svg`. The boot splash (`game/assets/splash.png`, same script) is the mark at 30% of the image, which fits the short side (30% of a phone's width, about 19% of a 1440 x 900 window), on `BG`; Android 12 and later first show the adaptive icon as their system splash. `smoke_test` checks the icon sizes, the safe circle and the splash.
- README lockups: `docs/logo/`.

## Type

| Role | Font | Size |
|---|---|---|
| Page titles, net worth, big money | Tanker (`UI.DISPLAY`, via `UI.display()`) | 28 to 44 |
| Section titles, row titles | Switzer Semibold (`UI.SEMI`) | 17 |
| Body | Switzer Regular (`UI.REG`) | 15 to 17 |
| Captions, sub-lines | Switzer Regular | 13 |

The scale is 40 (display), 28 (big value), 17 (titles, body), 15 (secondary), 13 (captions): `UI.FS_TITLE`, `FS_FIGURE`, `FS_BODY`, `FS_SECONDARY`, `FS_CAPTION`, or `Kit.fs_*()` where a computer takes its denser scale. Sizes are never typed as numbers (rule R19); the few off the scale were kept as they were and are named where they live (to review) (a pop-up's title 22 `UI.FS_SHEET_TITLE`, a company's income 36, SPIN 20, the filled segment 14, the trade amount 19, the tower's "+£" 22, the wheel's prize 32 on a PC, Sic Bo's total 56). Nothing is smaller than 13 px; the fit test fails if it is.

- Tanker and Switzer come from Fontshare at build time (licence: allowed in the app, not in the repo). Inter is the fallback if the download fails.
- Tanker is all caps, so keep display text short. Money suffixes like "Qi" read as "QI" in Tanker; avoid display type for values above £1e18.
- Money: `Game.money()` for exact amounts, `Game.money_short()` for everything else (£32K, £1.2M, £12.27M). No trailing zeros.

## Layout

- Every screen (1.3): one unit is about one dp, and the layout follows the window's size class, never the device. The rules, numbers and components are in [LAYOUT.md](LAYOUT.md).
- Upright phone, drawn at 390 wide (a Galaxy S23). 16 px side gutter (`Kit.margin()`; 24 on bigger screens).
- Phone held sideways: the tab bar is a 64 px rail on the left with Back under it; pages are a centred column up to 600 px; two-column layouts where the page area is 600+ wide. Pop-ups are at most 420 px wide (720 for trade sheets) and scroll when taller than the screen.
- Tablets and unfolded phones: two or three columns, the rail from 840 wide, and pages pushed from a tab open in a pane beside it (list and detail). Pop-ups are a centred 520 card in one column, trade sheets included (1.11.6); a trade sheet is 720 wide in two columns only on a short screen (a phone held sideways) or a computer. A stretched phone column never stays on a tablet: cap it (`Page.reading_max`, `Kit.column_width()`) or split it into two balanced columns.
- Turning, folding or resizing re-lays out live and never rebuilds. Settings > Auto-rotate turns rotation off on phones; Settings > Text size makes everything bigger or smaller.
- Cards: `PANEL`, radius 16 (10 on a computer), 12 px between cards. Every pill is half its height (24 for a 48 button, the `UI.pill` default; 18 for a chip); small controls on a computer 8. No other radii. Rows 56 px (60 with a sub-line), dividers inset to the text.
- Buttons and controls are at least 48 px each way (Android's 48 dp touch target): primary 52, secondary 48, segmented 48, drop-downs 48; the casino's main button is 56.
- The tab bar floats over content. Pages keep 104 px of bottom space, and a fade sits behind the bar that is solid under the bar itself, so no text reads through the glass.
- Every pushed page gets the back button in the bottom bar, on the right where the thumb rests. It never scrolls away (rule R10, `main.gd`).
- Cash you can spend is always shown: big on Earn, and as a small glass pill at the top right on every other screen (`main.gd`), fixed while you scroll. Once a page scrolls past its title, a solid strip with the page name slides under the pill (`TopStrip`): the pill never covers a control and you always know where you are. It takes taps, so nothing hidden under it can be pressed.
- Rows are 56 px, or 60 px with a sub-line. `Row` sets this itself; pages don't set their own row heights.
- Buttons: `UI.primary_btn()` (52 px, one per screen), `UI.secondary_btn()` (48 px, no fill, a 1 px `DIM` edge: `UI.paint_outline()`; one filled shape per screen), `UI.text_btn()` for quiet actions (Close, Not now, Sell company). Anything that pays or claims is a `PriceChip` (below). On/off settings use `Switch` (`switch.gd`); chevrons are only for rows that open something.
- Every pressable thing is at least 48 x 48 px. The touch test measures what is on screen on each tab and the main detail pages.
- Phone pop-ups (1.11.5) are solid (no see-through) and sit between the cash pill and the tab bar when they fit; when they don't, the foot clears the bar first. A card whose text scrolls shows a short fade at its foot while there is more below. On a tablet the dim behind a pop-up is a step darker.
- A row's chevron sits at the row's right edge, after its price, never straight after the title. A company upgrade is its name and one line under it (1.13): "+£354 /h · in 12 min" while it can't be afforded, "Opens at stage 3" before it opens. Its payback and before and after are in its sheet.
- Small phones: text never ends in "..." where the player needs the whole of it (prices, needs, names on the podium). Shorten the words, let it take two lines, or fall back to a short form ("38 rewards", "£121K to go"), in that order; never a smaller font.

## Components (use these, don't rebuild them)

| Need | Use |
|---|---|
| A page | `Page` (`page.gd`): `card()`, `padded()`, `section()`, `separator()`, `button()` |
| A list row | `Row` (`row.gd`), with `set_texts()`, `set_texts_change()`, `set_lead()` |
| Anything you pay for or claim | `PriceChip` (`price_chip.gd`), one look on every page and both builds. **Ready**: a 1 px `DIM` edge, `TEXT` words (you can pay or claim now). **Pick**: a `TEXT` fill, `INK` words: the one best next buy on the screen, only ever one you can pay (Head office: the cheapest in reach; Property: the most rent for its price; Items: the next piece; a company page: its best payback of +1, Expand and the next upgrade, `Game.smart_biz_opts`; the phone's big +1 and Expand keep their 52 px shape and are filled only when they are that pick). **Wait**: `SUB` words and the time ("£300K · 2 h"; no time past a month), no edge, and a tap shakes and says why. A 36 px shape in a 48 px tap target on a phone; `Kit.ctrl_h()` with corners 8 on a computer. On a Row it is the value label (`PriceChip.row`), and the whole row stays the button. Claim pills (`ClaimList.claim_pill_box()`) are the ready look. A fill means "best next buy" and nothing else |
| Personal item picture | `ItemArt` (`item_art.gd`): every watch, painting, car, jet, yacht and island drawn with its own details; shown in quiet greys of its own picture until owned |
| Company or coin mark | `AssetTile` (`asset_tile.gd`): coins show their real logo (`assets/coins`, CC0); shares their company's own made-up mark (`assets/logos`): a bare flat shape in its sector's tone, no tile, gradient or gloss behind it; anything else a plain letter disc |
| Tabs inside a page | `Segmented.new(labels, "tabs")` (underlined words); chart ranges use `"bare"`; the filled look only for choices inside a game or sheet |
| Pop-up card (centred, floats in the middle, 14 px from the sides), alert, toast | `Kit.sheet()`, `Kit.alert()`, `Kit.toast()`. Toasts queue (never replace each other), stay 2.6 to 4.5 s by length, and drop repeats; at most 6 wait, and a note the next one makes untrue (a level, a rival) passes a `kind`, so only the newest waits. Over a pop-up they sit at the very foot, clear of its buttons wherever there is room (a sheet that fills a small screen has none: taps go through) |
| Buy / sell / convert / lock amounts | `TradeSheet` (`trade_sheet.gd`; 1.8: also the Bot Trader's deposit and withdraw, modes `bot_in` and `bot_out`): what you own, a big live amount, a thick slider with quarter snaps, 25/50/75/Max chips, an £ amount box, an "After:" line for what you will hold, one confirm button. A phone's big figure is the money; a computer's (1.13) is what you get ("10,725 XRP", "£9.95K", "£288", an hour), with the price and fee under it. How loans work is behind its own words on a phone |
| Rebirth tree | `RebirthPage.TreeView`: a star-chart map. Drag to move (14 px of wobble is still a tap), pinch or the 48 px + and - buttons to zoom, house button to re-centre. Small nodes are circles, notables diamonds, keystones hexagons; owned nodes are filled, owned paths red, buyable nodes outlined bright, locked ones dim. Tap a node for a sheet with what it gives and Buy. The top card (1.9 C2): what the points buy, then the forecast ("Now: 110 points. At £1T: 510 points (+364%).", `Game.rebirth_forecast()`), and "Good time" in semibold `TEXT` caption under the node count when `Game.rebirth_good_time()` says so (plain text, no chip, no colour: `UP` is for money moves) |
| Casino | Felt and pocket colours are tokens (`FELT`, `ROUL_*`, `GOLD`, `CHIP_COL`, `SLOT_COL`). Cards are drawn in code. Wins count up and celebrate without blocking taps, and only when a round paid back more than it cost (`CasinoGame.is_real_win`); reels and the wheel finish at once with Less motion. Game titles sit beside the cash pill when they fit; no tables scroll (roulette has Numbers and Outside tabs); the row you tap in Tower is at least 56 px. When the main button changes its job under the thumb (Deal to Draw, Bet to Cash out, Stand to Deal, Rebet to ×2) a second tap within 350 ms is dropped, and one on the very same spot within 500 ms (`CasinoGame.hold_taps()`), so a double tap plays one round and charges once; Plinko's Drop repeats on purpose (1.11.x: no lockout; up to `PlinkoPage.MAX_BALLS` (300) in the air, more land at once; past `CROWD` (12) balls are plain circles, one landing sound per 60 ms and no confetti; held Space repeats via `CasinoGame.key_repeat`). Bonus buy (slots and the Sun Forge, 1.9.x): the dock's Bonus button says "Buy bonus" and its price in `GOLD` on one line, with a thin gold edge (`CasinoGame.bonus_button`; just "Bonus" on a short phone); its card (`bonus_sheet`, 1.11.x) leads with the price in gold on a quiet panel (what is taken: spin bet x the multiple) and "£80K · 18.8× bet" under it, one line on what makes the spins special, then Free spins ("10, sometimes 15 or 20"), more spins and your chips, then one plain line: a buy plays for the jackpot like a spin of its price, its wins pay the share, and over time it pays back a little less than it costs. Buying spins the reels (1.7 s, Spin skips, calm with Less motion) to land 3 to 5 scatters (the Forge: drops 4 to 6 sigils), then the intro. When autospin wins free spins it stops and a card over the machine says "Free spins!", "Spent to get here: £X" and "Bet £A · Won £B" small, with a big gold "Start free spins" button (Spin works too); nothing starts by itself and it is not a pop-up. No timer, no "only now", Not now always there. Daily wheel (1.10.1, redone 1.13): a free spin waiting shows as a dot (Items on a phone, Casino on a PC), "Free spin ready" on the Items row and a gold-edged "Daily wheel, Spin" row in the lobby, never a pop-up. Each slice shows the money it pays now (`money_short`), never minutes; the figures follow your income until you spin, then stay at that spin's (`WheelView.freeze`), so the slice it stops on, the result and the money paid are one number. All eight share one text size, the biggest that fits (17, 15 or 13; 19 down to 14 on a PC), and the wheel is never under 252 across. Colour is the kind: chips `FELT` with a chip's notched edge and a chip mark, cash `IVORY`, the biggest cash prize gold; the key's two swatches are drawn the same way. After the spin the other slices go dim and the sheet shows "+£X" big in `GOLD`, then one word: Chips, Cash or Savings ("Cash, £X into savings" when Auto deposit takes a part, `WheelSheet.where_words`); the key steps aside. The button says Spin, or "Next spin in ...". No sentences. Autospin (slots and the Sun Forge): small and normal wins play on; it stops on free spins, a win of `Data.AUTO_STOP_BIG_X` (20) times the bet, no chips, the count or Stop, and "Until free spins" only on free spins, a `Data.AUTO_STOP_HUGE_X` (50) times win, no chips or Stop (`CasinoGame.auto_stop_reason`), with a short toast saying why. Free spins (1.10.x): the status row's win is the running total captioned "Free spins total" (the Forge: "Win so far", the round's), each spin counting up into it from the total before (`StatusRow.count_total`, a tween, never a redraw each frame); at the end a summary panel sits over the machine (`CasinoGame.BonusSummary`, 1.11.x): the feature's name in small caps, gold "FREE SPINS COMPLETE", "TOTAL WIN", the amount big, "24.3× BET" and its tier from `Data.WIN_TIERS` (Nice, Big, Mega win), coins for a tier (not with Less motion). The amount counts up from 0 in 1.6 s (one tween), then the bets and tier appear. The start of free spins uses the same panel (`bonus_intro`): the machine and its rule in small caps, "BONUS", "10 FREE SPINS", "Get ready", 1.5 s. During free spins (bought or won) a dark plate across the top of the machine reads "Current total" and the amount big in `GOLD`, counting up as each spin pays (`CasinoGame.TotalTag`, one tween that redraws only the plate), with "8 LEFT" small at its right: on a phone over the marquee, on a PC inside the topper. Casino stats: per game rounds, Bet, Won, the result (`UP` with ▲ and +, `DOWN` with ▼ and -) and the biggest win; a day-by-day bar chart of the result (`CasinoStatsPage.DayBars`: a bar a day up in `UP` or down in `DOWN` about a zero line, nothing on a day with no play, `ChartKit` value lines; 14 days on a phone, 30 on a PC), drawn once per change. The win shown on the reels carries its amount on its own cells (a cluster's middle, a line's middle reel; `_draw_win_tag`). It never takes a tap, fades after 3.6 s or at the next spin; the caption reads "Free spins won". On a PC every key is in the main button's tooltip and under Keys in the Rules sheet. Every amount is the sum of what the spins paid. Bets (1.11.x): the amount in the bet bar sits in a quiet field outline; a tap opens "Your bet" (`CasinoGame.bet_entry`): one box (shorthand: 2.5M, max, half, all), Max, Half and All in, and one line under the box (red when wrong, gold when wins would be capped), never a pop-up; slot and Forge bets snap to their steps. The cap note "Wins capped at £X" is the bet's own sub-line in gold. Bonus buy: a row of up to 6 spin bets you can afford plus "Other bet", the picked one gold. The Jackpot link opens the Jackpot card (`show_jackpot`): the live pot in gold, then the chance, the least bet, what a max bet and your bet win, and where the pot comes from, every number from Game and Data. Money panel and slot bar (1.13): see Casino room, The money panel. Spin is title case and says what it does (Spin, Stop, Free · 5, the Forge's Skip). Neon Reef's tumbles: winners melt, cells fall, a slim MULTIPLIER meter (log scale to ×20) above the reels on a phone, two tubes and the belly glass ("Multiplier ×N") on the PC cabinet. Iron Vault's sticky wilds: a locked dark plate in a brass frame with a gold ×N badge, popping in once. Tables (1.11.x): the chip row ends in the total on the table (tap to type); stacks grow a chip a tap to 5 high, then a ×N tag; "No more bets" (gold) is a dark band across the felt with fine gold lines, never taking a tap, faded with `Motion.d()`; nothing covers the felt while bets are open. Jackpot (1.11.x, `JackpotShow`): full screen over every page, the screen dims, the red sun swells and opens into the Split sun with gold rays, JACKPOT in `GOLD` display type, the amount in `TEXT` counting up (one tween), drawn coins; 3.6 s, a tap or key skips it and goes no further; Less motion is a 2.2 s fade. |
| A helper character | Pip (`PipFace`, `PcPip`, 1.9): the trading bot as a small round teal robot with one red light for an eye (the only red), drawn in code. Useful first, cute second: a word beside the face for every mood (Idle, Thinking, Happy, Oops, Sleepy), so the face is never the only clue; it speaks in a 3 to 6 word bubble only when something happened (a trade, a new best, you came back), with a few lines per moment, humble on a loss ("Oops, I'll be careful."), and never with its bubbles off. Today's number is `UP` or grey, never red. Looks (a hat, a scarf, a monocle, a jetpack) come from the bot's upgrades, looks only. Still with Less motion |
| Mining at work | `PcMiner.Room` (`pc/pc_miner.gd`, the Crypto Miner app): graphics cards on shelves with a glowing strip and two fans each (faster when the PC runs hot) and a small gold "+0.002 BTC" rising off a card per block; still with Less motion, no redraws while hidden. No red |
| Celebration | `Kit.celebrate()` (never blocks taps, leaves by itself) |
| Count-up number | `CountLabel` |
| Price chart | `PriceChart` |
| Any line chart | `ChartKit` (`chart_kit.gd`): one look for every chart (prices, the PC market's 7-day sparks, net worth, Stats, the PC Bank's savings). A crisp 2 px line, a fill that fades to nothing, faint value lines with round figures at the right (`ChartKit.span` pads the range so nothing touches an edge and a flat line sits in the middle), a "now" dot with a halo. A price line is `UP` or `DOWN` by its move over the range shown, always with ▲ or ▼ and a sign beside it (sparks end in a small ▲ or ▼); a level (net worth, income, savings) is one `TEXT` line. Read a point: the mouse on a computer (a crosshair and a small card), a sideways drag or a 0.3 s hold on a phone (an up-and-down drag still scrolls). The crosshair and card sit on their own layer (`ChartKit.Overlay`), so reading never redraws the line |

Nothing shares one picture: companies and properties have their own scenes, items their own drawings, coins their logos, shares their own badge, achievements an icon for their type.
No icon or logo inside a coloured tile or circle. Icons are Phosphor, drawn bare and tinted (`Icon`).

## Motion

- Tokens in `motion.gd`: `Motion.QUICK` 0.14 s, `Motion.STANDARD` 0.28 s, `Motion.SLOW` 0.45 s. Use them, not typed durations (the shake's steps and stagger gaps are the only small fixed numbers).
- Quint out to arrive, quad in to leave. No bounce on anything you do again and again: `Motion.pop` (+1 unit, Boost) scales up and settles back with no overshoot, and tab icons settle on quint. `TRANS_BACK` only where momentum earns it: a drag's release and a sheet's snap-back.
- Every slide or scale goes through `Motion.d()`, so Reduce motion can switch it off (rule R3). Fades may stay.
- Pages slide in from the right and leave to the right. Sheets rise from the bottom and leave downwards.
- Press feedback starts on finger-down (`Kit.press_fx`). Buttons never jump on hover.
- A one-shot button acts once per tap: a fast double tap must not buy the next upgrade or press what appears under the finger. Guard it with `BusinessPage.once()` and redraw the page at once after the action. Buttons meant to repeat (+1 units, the tower) stay fast. The trade sheet's button ignores taps for 500 ms after the sheet opens (`TradeSheet.GO_GUARD_MS`), so a double tap on Buy or Sell opens it and trades nothing. On the PC every buy, record, edit, upload and Accept is guarded (rule R21). A slow double tap is 0.45 s apart, so the guards last 500 ms. What has just come under the finger is guarded for every button by Kit (`_stray`, LAYOUT.md).
- "£X a tap" (1.9.2) is one basis everywhere on Earn: `EarnPage.shown_tap()`, the tap with every boost on added up (boost, Frenzy, Landfall: `Game.tap_boost_x()`), never the combo (taps never tire since 1.11.x); with a boost on the chip ends in the total, "· ×8" (that shows on its own: the tower's counter, the PC's combo chip, which adds a second line "all boosts ×13" when other boosts are on). The PC Level tile's "+£Y a tap" and its tooltip use the same basis, so the tap after buying pays the chip plus the gain.
- The tower takes any click rate (an auto clicker at 1,000 a second). A click only counts (the combo, `Game.tap()`); what it shows runs once a frame and is capped in `TowerCard`: sound and tap buzz every 70 ms, a new lit window every 50 ms, one "+£" number per 120 ms adding up the paid taps in it (at most 8 on the card), one spark burst a frame, big taps within 300 ms adding up on one number. Effects sit on their own layers (`TapFlash`, `TapLayer`), so a tap never redraws the tower. Ordinary tapping looks as before. The cash figures glide to `Game.cash` every frame and land on it exactly (`CountLabel.step()`, also the PC status bar).
- Animations never hide content. If an animation fails, the content must still be visible.
- Glass panels can't be scaled cleanly. Move or fade them instead.

## Battery

- Pages refresh at most 4 times a second (`Page.REFRESH_MS`), with a final refresh after the last change. Avoid measuring text or making styleboxes in `refresh()`; cache them.

- The game draws at most 60 frames a second (`run/max_fps`), and 5 while it is out of focus (notification shade, a call). It saves when it loses focus.

## Haptics

`Kit.haptic()` with one of `selection`, `light`, `medium`, `success`, `error`. Use them for real moments only: a purchase, a level up, a "no" shake. Respect the Buzz setting (Kit does this); tower taps use the separate Tap buzz (`Kit.tap_buzz()`, off unless chosen).

## Small helpers players expect

- Deals never pop up; they wait in a card on the Business tab.
- Few dots, all round. A dot only means a reward is waiting to claim (one place, whatever it is for: Goals, so Earn on a phone; before Goals opens, achievements mark Profile), the free daily spin, an update is ready, or a system has just opened (C1: Goals on Earn, Property on Invest, the Bank on Profile, until looked at). Opening the tab clears its dot until something new arrives (`main._update_badges()`, seen counts in `Game.ui["dots_seen"]`). Nothing gets a dot just because you can afford it.
- Page motion: detail pages slide in and back out on the same quint curve (0.38 s in, 0.32 s out), starting after the page is built so the first frames aren't skipped. Tabs cross-fade with a small slide. An open detail page fades away when you switch tab. The Invest tab's Shares, Property and Crypto fade between each other. All of it respects Less motion.
- Tapping the current tab scrolls back to the top.
- Locked buttons say how long until you can afford them (`Game.eta()`: "~12 min").
- Hold +1 to keep buying; it speeds up the longer you hold.
- Set up once, then one tap: a button that acts on its own (Spend smart) asks for its settings in a small sheet the first time (switches, one segmented choice, Save, at most one line of help). After that it acts at once and a one-line toast says what it did. Hold it (a computer: right-click, or a gear beside it) to change the settings; Settings has them too (`SmartSpendForm`).
- The game remembers screen choices (`Game.ui`): Invest tab, sector filter, chart range.
- The Away card on Earn says how long, the money and where it went; its one button claims what waits. A rewards calendar on Goals gives a gift each day you play; a missed day just waits.
- Long names end in "..." rather than running into art.
- Business tab head: the income, with ×2 income as a pill beside it. Service all shows on a phone only when a company needs it. Head office and Compare share one card.
- Business tab: one row, "+ New" and a "More ▾" drop-down (Fill all, Expand N, Mergers, Head office). Under it a Head office row is always in view (owner, 1.12.x: "I can never find it"): how many upgrades are bought, and the next one's price as a filled chip once you can pay it. On a computer Head office is a tab on the Business section.
- A greyed button (`Page.set_enabled`, a WAIT `PriceChip`) is still tappable and its tap always says why in a toast (`Page.say_why`, meta `why`; never a shake alone). `reach_test` taps every greyed button it explores and fails on a silent one.
- Tap a goal to go where you can do it.
- Settings live on their own page (Profile > Settings): Less motion, Pop-ups drop-down (All / Deals only / None), Keep screen on, Backup, Reset.
- Tap combo counter on the tower ("25 COMBO"): keep tapping without a pause and from a 10 combo each tap pays a little more, up to `Data.COMBO_MAX_MULT` (x3) at a 300 combo, x2 at 155 (`Game.combo_mult()`). Taps never tire (1.11.9); the counters show `Game.combo_now()`, which is what `Game.tap()` pays. The auto clicker never gets it.
- A golden sun sometimes drifts across the tower (max 4 a day, only while playing). Tap it for a small prize.
- Filters and sorts are drop-downs (`Kit.drop_pill()` + `Kit.pick()`), never rows of chips. On a phone every drop-down is the filled pill (`InvestPage.filled()`, the same as on a company card), never a loose "▾". `Kit.pick()` and sheets that offer amounts show plain rows (label left, value right, a bare tick on the current one), not stacked pills. Lists don't jump while you look at them.
- The away card on Earn (1.13, phone and computer): the time ("Away 1d 2h", 15 px), the money (17 px Semibold: "+£1.2M in your cash", or what went to a loan or the bank, and any refund on its own line) and one button, "Claim £450K" (filled) or "Got it" (outlined). "Details", 48 high, opens a sheet with the rest: the best buy with its Buy, short notes, "Paid for 8h, the away limit." with Head office as an offer, what waits by name and what stopped.
- The away card's briefing (1.9, C6; in Details since 1.13): "Stopped: Shop full, 2 to service" (nothing when nothing stopped), then "Best buy: Shop, one more (£720M)" with the game's wait when cash does not cover it yet. After Claim the best buy stays on the card, alone, with its 96 x 48 Buy until it is used; a quick second tap buys nothing more. The streak line in Studio adds "1 grace day" (or "grace back in 4 days").
- Earn shows cash to the penny (£1,385.62) as the big number, centred on a phone (it steps over only when it gains a digit). One rate line under it: "+£X/h" and net worth, or with auto deposit the bank glyph, "£X in bank" and the rate (tap it for the Bank). Under that one quiet Next row (`Game.next_step()`): a low `PANEL` bar with a "Next" caption, the words and a chevron, tappable. Rewards are always "Claim", never "Collect". The level pill is gone: Level is the first of three tray tiles (Level, Boost, Auto taps), each its own button with a 3 px bar; only the best one is filled. Service sits outlined at the top right only while a company needs it. The Business tab (1.11.2) always has Service all · £X, an outlined button under New and More (a computer: a secondary button in the header); with nothing due it stays, greyed at half strength, as "All serviced", so it is always findable.
- Every art kind has its own setting in `Art.SCENES`: where the sun sits and how big, the skyline (city, dense, cranes, hills, none) and the ground (street, water with the sun's reflection, runway, field). Only some get a pylon. A new kind needs its own entry, so no two pictures look alike.
- A company page (phone) shows one fact per block: units "Adds +£X /h", the next stage "Adds +£X /h", the upgrade "Adds +£X /h", condition its bar and %. A tap on a block (it carries a chevron) opens a sheet of rows (name left, figure right) with the rest: before and after, "Pays back", the next milestone and badge, Well kept.
- One thing at a time (1.9 C1): systems open as the run grows, never all on day 1. The next one shows as a small chip on Earn's art from about a third of the way ("Next: Bank at £50K net worth", "Next: Goals with 3 companies" over a thin `TEXT` bar on `TRACK`; taps pass through to the tower), one at a time and not beside a New line, the guide or the away card. When it opens, the Next row says it once with the caption "New" and one line, the problem then the answer ("Cash sitting idle? The Bank pays interest."), and a tap opens it. Never a pop-up, a toast or a celebration. Before then a system is hidden, then shows dim with when it opens (Profile's Bank row, the sidebar on a computer, one card on Invest's Property): never a wall of locks.
- The first-time guide is the only prompt while it runs: Earn holds its next-step line and the Goals dot. It stays as a slim line on pushed pages (so "Buy units" shows on the company page, with a ring on +1) and ends with Items and Goals. The line has room of its own and never covers a row (1.13, LAYOUT.md); a casino game on a phone hides it. The first card's link reads "Cloud code?" (15 px, 48 high to a tap).
- Page titles on a phone stand beside the cash pill (1.13), 40 px, or 28 when 40 is too wide; a longer name keeps a row of its own under the pill.
- Saving and moving a game have one name, "Saves" (1.13): one row on Profile and in Settings, one button on a computer's Profile. The code is always "cloud code".
- Profile leaves out what says nothing: no rows of £0 under Money, no "Done this run" under 1%.
- Casino is the first row on Items; Rebirth and Bank are the first rows on Profile, under the update line (the tab bar stays icons only).
- Company rows on the Business tab are compact: picture, name, stage and units, income, a thin bar, and a red dot only when something can be bought. On a tablet (1.13) a card 340 or wider has its picture across the top (208 high in all) and 15 px words, and the income over them is 40.
- Art scenes share one backdrop (`Art.backdrop`): sun with a soft glow, far skyline, low mist, and a pylon with hanging cables on big pictures.
- The Earn tower grows in five wealth tiers (net worth £1M, £100M, £10B, £1T, £100T): a second block, roof lights, searchlights, a sky bridge, a red crown.
- The Earn tower's city (`TowerSky`) is drawn in layers, once: the sky and sun (`Art.backdrop` with no skyline, pylon or birds), a far row a shade off the sky, the megaproject landmarks, a darker middle row with no windows, the pylon, then your companies in front. Further back means closer to the sky's colour. Each company is one building with its kind's shape and roof (`TowerSky.SHAPES`, `_roof`), taller with its stage; its lit windows are one to three whole floors together, never scattered dots. The most grown stand in front, a lighter row behind when the front is full; a wide card keeps them clear of the pylon. The block on the right (`_neighbour`) has ribbon windows, a plant room and a blade sign on brackets. No still birds: a PC's flock crosses for 14 s of every 40.
- Sounds come from `Kit.sound()` (made in code in `sfx.gd`); `Kit.tick()` and `Kit.haptic()` already play the right one.
- Sheets: glass, follow the finger down, rubber-band when dragged up, close on a quick flick.
- Invest lists split into "Yours" (what you own) and "Market" for Shares and Crypto. Property is two tabs instead: Buy (only what is for sale, with its Show filter) and My properties (only what you own; its row shows rent and how many upgrades are done, a tap opens the page to improve it); it opens on My properties once you own one. The PC section has the same two tabs (Buy: next to buy and the for-sale table; My properties: your homes and the upgrades to do). Crypto has its own Mining section with one Buy rig button (pick the coin; best payers first).
- A share or coin page: price, chart, Buy and Sell, one "You own" card, then (coins) the Lock row, and the latest 3 news items. "You own" always comes before Lock (1.13).
- Demand reads "Earning more" and "Earning less" (1.13; the game's tags stay "In demand" and "Quiet"): on Compare one line each, in Compare's rows nothing.
- Bank while a loan runs (1.13): one banner says savings are paused; nothing under it says it again. Greyed buttons say why when tapped. On a computer Savings stays left and Loan right, loan or not, and the bank's rules are behind How the bank works.
- 1.7 crypto: the mood banner says how long a mood has run ("Bull run for 1d 5h", never a countdown look), and a price alert that crossed in the last 6 hours shows as one line under it ("Alert: BTC is over £80K · 12 min ago"; a computer: under the stats), never a pop-up.
- 1.7 crypto: the range words (Hour, Day, Week, Month) share a line with one icon switch between line and candles (candles UP or DOWN by their own move; the ▲ or ▼ in the header still says the range's move). Coins show their all-time high under it, and a "Price alerts" row on the lock card (a pick list of prices; when one is crossed a quiet news line, never a pop-up or toast). The Crypto summary carries the mood banner: a short bar in the mood's token (Bull run `UP`, Crash `DOWN`, Frenzy `WARN`, Calm `SUB`), its name, how long it has run and one line on what it means. News rows end with a size tag: Small, Big or Huge.
- A pop-up's buttons ignore taps for 350 ms after it opens (`Kit.OPEN_GUARD_MS`), so the tap that opened it can't press them; tab taps are debounced (`main.tab_request`); one-shot buttons act once (`BusinessPage.once()`, or a done flag).
- Rewards never pay by themselves. Finished goals, the daily gift and achievements wait in a "To claim" card (`ClaimList`) on Goals, the one place to claim everything (several achievements fold into one row there; Achievements still lists its own), each with its own Claim button and Claim all at the top; the calendar gift waits there too; nothing opens by itself. Red dots show where something is waiting.
- Profile shows the next achievement. The nav bar names only the active tab.

- **The website's own page** (1.13, `tools/web_page.html`; the game's colours,
  the system font, as nothing has loaded yet): the mark, "Loading Sol" (28), a
  percentage (17), an 8 high red bar and one quiet line (15). When it fails: what
  happened, what to do, one filled button "Try again", the engine's own words
  small underneath. The same buttons (48 high) in the "Reload for the computer
  layout" bar, which takes its own room and never covers the game.

## Words and terms

One word per idea, everywhere: "units" (not outlets, cars, lines or lorries; company pages and Business say "units"), "Stage", "Expand", "Level" ("Lv" only on the computer's Auto clicker tile, "Auto clicker · Lv 3"), "Net worth", "/h", "X more", "Done", "Reset", "Upgrades", "Lock" (staking), "points" (rebirth; never "RBP" in player text), "Auto taps" on a phone ("Auto clicker" on a computer, as its button says). Plain words over short codes: "Hour, Day, Week" (not 1H 1D 1W), "Paid each" (not Avg buy); big units from a quadrillion (Qa, Qi) get a key where they show.

## Words

- British English, short, plain. One line beats two. Numbers beat adjectives.
- Say what happens: "Expand · £272K", "Tap the tower to earn", "Ready again in 3:12".
- No jargon without a hint. Staking, dividends and mergers each have a short explanation where they appear.
- No em dashes, no "seamless", "elevate", "unlock your potential" or similar filler (rule R4 checks the dashes).

## Patterns to avoid

- More than one red accent per screen (plus the sun). Red is for the one main action, not for done states, info, borders or progress.
- Coloured marks with no label (red squares, pips, dots that mean nothing).
- Run-on lines with 3 or more facts joined by dots ("A · B · C · D"). Use 2 at most, or labelled columns.
- Text under 13 px. `DIM` as a text colour. Grey text on a grey card. Text over busy art without a panel behind it.
- Two equal primary buttons stacked. A full-width destructive button as loud as Buy.
- Normal data that looks disabled. Disabled buttons with no reason shown. A "no" is `Motion.shake()` (it buzzes once itself, so no extra `Kit.haptic("error")`) plus a toast that says why: with Less motion and Buzz off a shake alone says nothing.
- Tappable rows with no chevron or trailing pill. A lone chip on its own line. A loose "▾" as a control: drop-downs always use the `Kit.drop_pill` look.
- Different controls for the same job on similar screens. Per-page row heights and paddings.
- Empty space over 120 px at the bottom of a screen.
- Pop-ups that open by themselves during play (deals, offers). Celebrations never block taps.

## Before calling a screen done

1. Take screenshots at 390 × 844 and on the other devices (`tools/shots.sh --devices`, TESTING.md, and the review sizes in `game/tests/review_sizes.json`) and look at every one, with small money and huge money (`fit_test -- fresh`, `-- cash=9.99e17 size=320x568`).
2. Check: one clear main thing, 16 px gutters, nothing clipped, nothing under the tab bar, text readable on its background.
3. Check with Reduce motion on.
4. Run `python3 tools/check_rules.py`.

## Not templated (from the AI-look review)

- Tags and streaks are plain text, not chips. A price you can act on is a
  `PriceChip`, filled only for the one best next buy on the screen.
- Summaries sit on the page (big number, quiet label beside it), not in a
  card. Groups are 28 px apart, cards in a group 12.
- Earn's tray tiles are flat `PANEL` boxes with a bare glyph, the title, one value and a 3 px bar; only the one action worth taking is filled (pale). On an upright phone the glyph, title and value are centred and the bar runs the tile's width. The top glyphs (Goals, Spend, My PC) spread across the column, left, middle and right; while Service shows at the top right they close up at the left.
- Wording: say what a bonus really does ("until you rebirth"), never
  "permanent" for something a rebirth resets.

## Rebirth page (1.10)

- The header: the points to spend as the big number ("20 POINTS", "To spend"), Rebirth and ? beside it. Under it, two short lines at most: what waiting adds ("Or wait to £100B for +83%.") and the plan ("Plan: Race · 2d left"). What the points buy is on the confirm; the full forecast is behind ?.
- **Plan this run**: after a rebirth, one card a plan (name, extra points, each part of the rule on its own line), the whole card a button, and Calm as the plain choice.
- **Spend points** (B2): an outlined full-width pill under the lines, "Spend 2,816 points · 82 nodes", from two buyable nodes up. It asks where the points go (a bit of each, or one branch, each with its gain), then one confirm. Beside it on a phone, **Compare** (from two branches you can buy in): a sheet with the cheapest next node of each branch, what it gives and its price; a line opens that node's sheet, it never buys. Where both don't fit on one line, Spend drops its node count. Rebirth stays the one filled button. On a computer it is a secondary button in the header.
- **Goals on a phone**: claims, daily gift, today, event, week, month, season. Only today's rows say how.
- **City events** (B4, Goals): one card under Today. In an event week: the name, "4d 12h left" on the right, three goal lines ("Tap 5,000 times", "3,000 / 5,000") each with a thin `TEXT` bar on `TRACK`, and a caption ("Finish all three to win the badge." or "Badge won."). Otherwise one short card: "City events", the badges count and the next event. Never a pop-up: a badge won is one toast ("Badge won: Harbour Festival"). On a computer a "City event" panel on the right.
- **Past runs** (B3, Records): a section at the foot, one row a run, newest first, 10 at most: "Run 3 · £9.6Qa", under it "9.2 days · Crypto boom", on the right "+7,653 points". Hidden before the first rebirth. A table on a computer.
- **Mastery** (B1): once the tree is complete the same button reads "Mastery · 400 points" and pushes the Mastery page: the points, then one card of five tracks (a plus, the name, "Rank 3 · +6% company income" or "Next: +3% rent", a price pill in points), and one caption under it. A tap on a row buys one rank (a quick second tap buys nothing more).

- **What a rebirth takes** (1.13, Details): short headed lists, one thing a line, two across (three on a computer): You lose, You keep, Paid to you first, Building again, Points, Good time, Your channel. Every line comes from `RESET_LABELS`, `KEEP_LABELS`, `PAID_FIRST` or Data (`RebirthPage.details_lists`). The confirm keeps three rows: Lose, Keep, Start.
- **The PC column** (1.13): two cards. On top the Rebirth card, or the picked node in its place (its X goes back); below, Branches. The states' key is one line under the map; the shapes and the count of rebirths are behind the info button.
- **Daily gift** (1.13, `GoalsPage.CalGrid`): seven boxes, four then three on a phone, each with its day and what it pays. A tick only once claimed; a gift still waiting has a bright edge.
- **Profile's lists** (1.13): records still to set fold into one line ("5 more records to set"), Stats lists only money that pays now and six totals before "Show more", To claim shows three (`ClaimList.SHOWN`). A passed rival is quieter in colour, never faded.

## Casino room

The casino is one dark room with lit tables: classy Monte Carlo felt, walnut
and brass, with neon only on slot cabinets, signs and big wins. The shared art
is `CasinoDecor` (`scripts/casino_decor.gd`, its header lists every helper);
the colours are the `UI` casino tokens.

- **Room**: a vignette to `VIGNETTE` at the edges, each table under a warm
  pool (`LAMP_WARM`, about 8 to 12%), carpet (`CARPET`, `CARPET_MOTIF`,
  `CARPET_LINE`) fading into the dark.
- **Tables**: felt in three steps (`FELT_LAMP` pool, `FELT_MID`, `FELT_EDGE`)
  with fine fibre, a walnut rail (`WALNUT_DARK`, `WALNUT`, `WALNUT_GRAIN`) or
  a leather armrest (`LEATHER`, `STITCH`), a thin brass inlay. Rules printed
  on the felt use `FELT_INK` in Tanker, and only rules that are true in Sol.
- **Brass** (`BRASS_LO`, `BRASS`, `BRASS_HI`, `BRASS_GLINT`) is thin trim lit
  from the top left, never a fill.
- **Neon** (`NEON` glow, `NEON_CORE` core, `NEON_TEAL` rarely) and chase
  bulbs (`BULB_ON`, `BULB_OFF`, 10 to 15 fps, all lit and still with Less
  motion) belong to slot cabinets, signs and big wins only. The red sun stays
  the one strong red; no red button fills.
- **Chips**: one calm colour per value (`CHIP_COL`: ivory, oxblood, slate
  blue, bottle green, black, brass; no purple), six cream edge spots (ink on
  the white chip), a raised inlay a step lighter, the value in Tanker, a brass
  ring on the top two values. Readable at an 18 px radius.
- **Motion**: cards are dealt and flipped, chips slide in and drop the last
  6 px (`CasinoDecor.deal_to`, `flip_card`, `chip_slide`); with Less motion
  they are simply there.
- **Sound**: recorded CC0 casino sounds (`assets/sounds/casino`, names in
  `Sfx.CASINO`) and a soft murmur made in code while a casino page is open.
  They follow the master and effects volume. A speaker button
  (`CasinoDecor.mute_button()`) at the top right of the lobby and every game
  mutes them all (`Game.ui["cas_mute"]`); the game's other sounds stay.
- **Words**: short labels, numbers and icons; the rules live behind Rules.
- **The money panel** (1.13, `CasinoGame.StatusRow`, `BetBar`, `slot_bar`):
  one thing to a line, never three lines in one box.
  - Chips, Buy chips and Win are one row, 52 high: a 13 caption over a Tanker
    22 figure (a PC: 14 over 28). The figures shrink together, never under
    17, before anything is cut; under 320 wide the button says "Buy".
  - Jackpot (`GOLD`) and Rakeback (`UP`) are two real buttons, 48 high, 15
    Semibold (13 only when both would not fit). On the slots they stand on
    the machine's marquee (free spins or a Casino night take their place), on
    Sun Forge above the grid, on the tables in a row under the chips. A game
    outside the jackpot shows Rakeback alone (on the very shortest phones blackjack leaves it to the lobby, so the two rows of cards stay apart); it never says "No jackpot".
  - The bet has the row to itself, "Bet" under the amount (the gold cap note
    when wins are capped). Buy bonus and its price are one line.
  - What explains a number lives one tap away: the line bet in "Your bet",
    the bonus's multiple on its card, lines and the jackpot's share in the
    "i" sheet.
  - No negative gap or line spacing, anywhere in a game: the tests look
    (`casino_desk_test.squashed`, `money_text`).

## The PC (Helios OS, 1.7)

A late-90s desktop made our own, in Sol's tokens only (`PcLook`, `scripts/pc/`). No real system's logo, colours, sounds or shapes.

- **Frames**: grey-teal bevels (face `SUB`, lit edge `TEXT`, shadow `DIM` and `BG`), a `HAZE` title bar on the window in front (`DIM` behind), a chunky square close (and minimise on a computer), the app in a sunken `PANEL` well. Inside a window the app uses Sol's own parts (`PriceChip`, buttons, rows), so it still reads as Sol.
- **Desktop**: Sol's city at dusk as the wallpaper (`Art.backdrop`, the one red sun over water), icons down the left drawn in code (`PcIcons`: small objects with a dark outline, no red but Pip's one small eye light), names with a dark rim so they read on any part of the picture.
- **Taskbar**: a dark teal bar (`HAZE`, a lit top edge), Start with the sun mark (`SunMark`), a button per open window (computer; they shrink evenly when many are open, to the icon alone at the least), and a sunken grey tray with the heat thermometer (`TEXT`, `WARN` when hot) and the game's clock. App Installer's desktop icon shows a small bar while an app downloads. A finished download or upload says so in a quiet toast ("Camera installed", "Video uploaded"; none while App Installer shows it) and puts a red dot on My PC and on the app's icon until the app is opened; the away card names what finished while the game was shut. A slow download (over a minute left) puts a short card at the top of App Installer: the next line's price and Show (Speed Test's row) or Open (Speed Test). Toasts on a computer sit above the taskbar. On a phone over My PC a toast sits inside the app under its title (the app's name and the cash stay seen), or on the desktop just above the taskbar (the icons stay seen). A "Need £X more" or "Not enough cash" toast goes as soon as a buy goes through (`Kit.drop_stale_toasts()`).
- **Start menu**: a dark teal (`WINDOW`) panel with a bevelled rim, a `HAZE` header with the red sun and the OS name read across (never up a side band, which reads as an old real system), one row per installed app, then Turn off.
- **Start-up**: once a session, under 1.5 s. A tap in its first 0.35 s only skips it (the tap that opened My PC, doubled, opens nothing); a later tap skips it and goes on to what it was on, so it never costs a tap: the sun mark, the OS name in Tanker, a chunky block bar and a short rising chime (`Kit.sound("boot")`).
- **Phone**: the desktop is a pushed page; each app is its own pushed page. Upright it fills the screen (1.13): no window frame, no "My PC" title and no close (Back is in the bottom bar), its icon and name in Tanker beside the cash pill (Switzer when the name is too long), text 16 from each edge. Sideways and on a tablet it keeps its window and close. Every target is 48. **Computer**: windows side by side (a new one right of the icons, never within a step of another), dragged by the title bar, Esc closes the front one (with every window minimised, Esc leaves My PC). When the game window changes size every window goes back to its wanted size where it fits and moves wholly into view. A window wholly under others sleeps (its app hidden, no refreshes) until any of it shows.
- **Make it yours (1.8)**: Personalise (built in) sells wallpapers drawn in code (`PcStyle.paint`: City at dusk, Quiet teal and Hills free; Harbour, Towers, Starry night, Sun grid and Eclipse priced from `Data.PC_WALLPAPERS`, made-up scenes, one red sun each, thumbnails with the muted sun) and a taskbar accent from tokens (`Data.PC_ACCENTS`, `PcLook.accent_color`: Teal `HAZE`, Green `FELT`, Slate `RAISED`, Deep `SIDE`, Steel `DIM`; never red). Cards use `PriceChip`: the price (or price and wait), Use, or quiet In use; the picture in use has a light rim. Icons sit on a grid: a computer drags one at once (past 6 px), a phone holds it 450 ms first (a buzz, then it lifts a little and follows the finger), so taps, wobbly taps and swipes do what they did; dropped, it snaps to the cell under it or the nearest free one. Windows (computer) resize from the frame's edges, corners and a small grip at the bottom right, never below the app's least size (`PcApps.MIN_SIZE`) nor past the desktop; a double-click on the title maximises (the taskbar stays) and back.
- **Motion**: fans, falling pages and the speed needle stop with Less motion; the start-up bar fills in four steps.
- **Video apps**: Camera picks a topic on quiet outlined buttons (the chosen one raised, with a bright edge and semibold words), a length (Short, Normal, Long) and Calm, with Record in a bar held at the window's foot (never scrolled away): what stops it (Storage full) on the line above, Record greyed while it can't record, Quick record beside it once open. A very weak take (under 15) offers Try again (delete it and record again), never "edit it"; VidTube picks the best edited video first; a take fills the window (on a phone held sideways it covers the title bar too) with one mini-game a round, never the same twice in a row. Each game shows a one-line How to play over its 3-2-1, and the Camera has a tip before the first take. Green zones have a strong fill and an outline. A computer's words say Click or Space and never show the hand icon; Space is a game's only while its window is in front and no text box has focus. After a take the page scrolls to the result. Video Editor shows a timeline of clips filling while it edits. VidTube's thumbnails are three simple drawings in tokens (a wide-eyed face, big words, a quiet horizon); no red anywhere in it (it must not read as a real video site), and every number on it is the game's. Mail's offers are cards with Accept (outlined) and Decline (quiet). Mail's Delete and Clear old are small outlined buttons, 48 units tall (1.8). The Calm switch's line says what a Calm round counts (Data's share). Channel counts that run on paid time say "play day" (Studio explains it once); trends follow the calendar and say "today". VidTube is kept short (1.12.27): the newest three videos show, Show more opens the rest (the same for edited videos to pick from, the picked one always shown). The upload preview is four lines (Views, Pay, Subscribers, Viral chance); Details holds pay per 1,000 views and what feeds the viral chance. A title or thumbnail only says "Best reach". The channel card is its name, subscribers and pay; its Details holds the totals. A video's row is its title, views and money on every device; the small arrow opens the rest (pay per 1,000 views, likes, subscribers, curve) and scrolls it into view. Studio, Mail, Miner and Camera are kept short the same way (1.13): Studio's Overview shows today, its Details the week, the totals and the best video; videos, videos to promote and channel goals show three (every goal with a sun to claim always shows); Promote's card is Price, Extra views, Ad pay and New subscribers with the averages and the day's count under Details; editors whose edits come out alike say it once, above their cards. Claim and Hire are outlined there, so Promote is the one filled button. Mail says how a deal stands once, beside the sender, with only the time left under it; every email that waits for you shows, finished ones and notes past three sit behind Show more, and only the first Claim is filled. Miner shows You get and Heat; Details holds the hash rate, the power, the blocks found this session and the halving. Camera says a line about Long only on Long, Quick record's countdown shows from three recordings to go, and Details holds the games each length plays and the webcam. Sideways or on a short stage a twist's banner sits over the instruction line, never over the play.
- **Auto clicker taps (1.9.2)**: each auto tap lights a window and leaves a small `FLASH` ring with a pale dot that opens and fades in 0.4 s, at most 6 a second (`TowerCard.AUTO_FX_MAX`). Off with Less motion and in Settings ("Auto clicker taps", `ui.auto_fx_off`).
- **Secrets (1.9.2)**: the phone's Settings ends with a quiet sign-off, the Sol mark (radius 9) over "Sol v1.9.x" in `SUB`, centred. It and the PC sidebar's mark hide `LogoEgg`, which is not a button: no hover, no press look, so the logo never gives the secret away. The Secrets medal's tiers read "Secret #1", "Secret #2" and its line "Hidden. Keep exploring"; a find says "Secret found: <name>" in a toast. 1.11.2: the toast adds the gift paid ("Secret found: Sunburn. +£1.2K"), and Achievements lists every secret under the medals (All and Other): an unfound one is a dim lock, "Secret #N" and "?????" with no hint; a found one is an open lock, its name and what it paid ("Found" for a find from before 1.11.2). On the PC it is a Secrets panel under the medal table.
- **Recording mini-games (1.8)**: each is its own scene in tokens: Steady shot a viewfinder (thirds, frame guides, a ring, lamp posts, an ISO read-out), Focus pull a lens with depth of field (every layer softens by its distance from the focus, city lights bloom, focus peaking in `UP`), Perfect take a slate (SCENE and TAKE chalked in Tanker, a clapper arm), Lighting a studio (paper backdrop, three lamps on stands with beams), Sound check a mixing desk (a VU dial, the bar meter, faders), Cut on the beat an editor's timeline (ruler, V1 clips, A1 wave with beat spikes, a playhead, a monitor that cuts on each hit). The REC dot stays the only red. Feedback is shared (`MiniGame.hit()`, `zone()`, `announce()`): a word pops where you hit (Perfect, Great, Good · late, Miss), a ring on great hits, a `Streak N` chip, a twist's banner outlined `WARN`; with Reduce motion they fade but never rise or grow. A computer shows its keys as small caps at the stage's top left (arrow keys drawn, the fonts have none). After a take of 80 or more, Keep this style opens the next take with the best round's game, once.

## Desktop (the Windows build)

The same world on a bigger, mouse-driven screen. It must not read as a phone
port: no bottom tab bar, no floating back pill, no bottom sheets, no fat
buttons, no lone centred column where a table fits. The frame, the numbers and
the API are in [LAYOUT.md](LAYOUT.md) "Desktop".

- **Frame**: a sidebar on the left (`DESK_SIDE`, a step darker than the page)
  with the one red sun and SOL in Tanker at the top; a status bar along the
  top with cash in Tanker and the other figures in Switzer Semibold; pushed
  pages in an inspector on the right (`DESK_INSPECTOR`, a step lighter). Parts
  are split by 1 px `DESK_LINE` edges, not by shadows or gaps. Panels and
  cards stand off the page by tone (`PANEL` on `BG`) with an edge in their own
  colour (`DESK_EDGE`), felt more than seen; never a bright outline.
- **Red**: the one accent: the sun, the active section's icon, alerts and a
  "ready" dot. It is never a button colour. Primary buttons are the pale
  fill (`TEXT` with `INK` words, `UI.primary_btn()`, `DeskUI.button(t,
  "primary")`), one per view.
- **Type**: one step up in 1.13, as 13 and 14 read small on a PC screen.
  Body 16, secondary, captions and table headers 14, panel titles 17, page
  titles 40 in Tanker under the horizon band (Goals, Stats, Settings,
  Profile: `HorizonBand.TITLE_SIZE`) and 28 on other pages (`fs_title()`),
  dashboard figures 28. Read them from Kit (`fs_body()`
  ...), never type them. Nothing is under 14 px: `UI.label()` and
  `UI.pill()` raise a smaller size to 14 on a computer (`UI.DESK_TEXT_MIN`).
  When text doesn't fit, change the layout (a wider column, one column less,
  a taller row), never the size.
- **A company page** (inspector): the picture, the summary with the one best
  next step, then its units, its upgrades and the extras one under another,
  with no headings (1.13) and no tabs. The upgrades show the next step (its
  name and one fact); Show all steps opens the table. `show_group(i)` scrolls
  a group to the top.
- **Secondary text** is read from further away: captions, table headers,
  helper lines and greyed values use `UI.sub()` (`SUB_DESK`, 8.2:1 on a
  panel), the quietest hints (key hints, "Not played") `UI.faint()`
  (`DIM_DESK`, at least 4.5:1). Phones get `SUB` and `DIM` from the same
  calls, so one line of code serves both.
- **Warnings** that are not a loss (a serviced company's bonus fading, a
  deadline near) use `UI.WARN`, a muted amber; `DOWN` stays for a falling
  price or a loss. A company that was never serviced is never amber: it
  earns its normal pay, and the game never nags.
- **Times**: one style on a computer, `UI.dur(seconds)`: "2d 5h", "8h",
  "3h 59m", "45m", "30s" (two parts at most). Countdowns, waits, lock times
  and away times all use it; phones keep their own wording. `desktop_test`
  scans every page for old shapes (`DUR_STRICT`).
- **Money in tables** (Invest, Items, Bank): `Plain.money`, whole pounds from
  £10 and pence below. Prices under £1 show three significant figures.
  Price buttons read "Buy · £13K".
- **Progress tracks**: the empty part uses `UI.track()` (`TRACK_DESK`, at
  least 3:1 on a panel on a computer).
- **Big screens**: the automatic UI scale takes the larger of the screen's
  DPI scale and its size (`DeskWindow.scale_for_screen`: 2560x1440 gives
  1.35, the nearest 5%, so it looks like 1920x1080; a 4K screen 2.0), so a big monitor fills up instead of leaving an
  empty band. Settings > UI scale still wins.
- **Long pages**: while more lies below, a soft 28 px fade sits over the
  page's bottom edge (`Page`), so a cut-off list reads as "scroll for more".
- **Money per hour**: one format, `UI.per_h(v)`: "£9K/h" on a computer (no
  space), with `plus` for a gain ("+£2.5K/h"); `UI.per_h_unit()` for a text
  built around another number. Phones keep "£9K /h".
- **One content edge**: every section page starts at the same left edge (the
  sidebar plus 24) and fills to the right up to 1600, left-aligned. No page
  centres itself or keeps a narrow column. Use the height too: panels end at
  their content, and room below goes to something useful (a summary, a
  chart, history), never a stretched empty box. A casino game's rail ends
  where its content ends, at the foot of the table; the room above it stays
  empty.
- **Controls**: 36 high (primary 40; 32 to 34 inside a table row), corners 8; rows 44 (52 with a second
  line); panels corners 10 with a 1 px edge. Every button and row has a hover
  look (a 6% `TEXT` wash, `UI.HOVER`; a filled shape lifts toward `TEXT`), a
  pressed look, a pointer cursor and, where it can take focus, a solid 2 px focus
  ring just outside it (`UI.focus_ring()`). Buttons never move or grow on hover. The chosen
  row or tab answers too: its fill deepens by half a hover step. Sortable
  table headers get the same wash, a little wider than the words.
- **Tooltips**: on icons with no words, on every status figure, and on table
  headers and rows where a number needs its working (cost, rate, payback).
  On PC the longer help (how staking works, how dividends grow) lives in
  tooltips, so the screen keeps short labels.
  A solid `PANEL` card, 1 px edge, 14 px text.
- **Tables before cards**: lists of companies, shares, coins, properties and
  items are `DeskTable`s (sortable, hairlines, hover, a selected row), with the
  selection's page in the inspector. Summaries are `DeskPanel`s with
  `DeskPanel.Stat` figures.
- **Dialogs**: centred, 440 wide (640 for trade sheets) up to a 1440 window,
  growing to 520 (760) at 1920 so they never sit tiny in a big dimmed screen;
  the page behind dims to 74%. Solid with a 1 px edge
  and one short shadow from above (no halo); title 18, body 16, buttons in a row at the right. They
  rise 8 px and fade in; Esc, a click outside or the Close button closes them.
- **Right-click menus**: a small `PANEL` card at the mouse, 1 px edge, a short
  shadow, lines 36 high with the hover wash (`ContextMenu.open`). They offer
  what a click already can, faster; nothing lives only there.
- **Earn ("One Earn")**: the cash is the page's hero at the top left (Tanker
  76 at 1080 high, 60 at 768, 46 under 740 units), with "+£X/h income"
  under it (or the bank glyph and "£X in bank" with auto deposit). The
  status bar hides its own cash on Earn only, so the cash is never shown
  twice. Keys, Service, Spend smart and its gear sit at the top right. Under
  the tower a row of three tiles (`EarnDesk.Tile`: Level, Boost, Auto clicker),
  each a whole button that never takes focus (Space keeps tapping); only the
  best one is filled. On the art: the per-tap chip, the combo and any sun
  buffs (a click on them taps the tower). The right column: Next
  (`EarnDesk.NextCard`; "Claim" points at the gift or To claim, never Goals),
  the daily gift (`EarnDesk.GiftPanel`), To claim (one row for everything,
  "39 rewards"; the list is on Goals. It waits while the away card shows, and
  Next steps aside while To claim or the gift says the same), Goals (`EarnDesk.GoalsPanel`,
  three rows; hidden on short windows) and "Recent" (`EarnDesk.EventLog`,
  "This session +£X" in its header, there once something has happened; the
  keys are in Settings and on F1), amounts in Semibold. Claimed money flies
  to Earn's own cash.
- **Status bar**: on Earn it leaves the cash (and Next) to the page; on every
  other section cash comes first. Each figure has a fixed slot, as wide as the widest text it
  can ever show, so nothing slides as cash grows or a purchase takes a digit
  away. Level shows its number,
  a bar and how far your cash is toward the next level ("6, bar, 89%").
  Income's tooltip says it is companies + dividends + rent and splits it.
- **Sidebar**: each section shows the key that opens it ("1" to "7",
  "Ctrl+,") quietly at the right. A red dot sits just after the name, and
  the tooltip says what it is for ("19 achievements to claim").
- **Tabs** (`Segmented` "tabs" and "bare"): 14 px either side of each word,
  so the hover wash frames it and the target is more than the word.
- **Settings**: every row the same height (52), switch or chevron, and no
  two rows share an icon. An About panel (version, where the save lives,
  space used) closes the left column.
- **Coming back**: the "Click to continue" veil. That click only brings the
  player back; it never presses what is under the mouse.
- **Toasts**: bottom-right, slide in 24 px from the right.
- **Motion**: the same curves, shorter moves (8 to 24 px). No hover animation
  beyond the colour change.
- **No phone habits**: no haptics, no "Swipe again to exit", no drag to scroll,
  no 48 px minimum; the scroll bar is slim and shows when there is more.
