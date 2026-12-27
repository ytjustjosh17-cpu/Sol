# Layout: one game for every screen

Sol runs on small and large phones, foldables, 7 to 13 inch tablets, upright or
sideways, in split screen and in windows that change size while you play. This
page is the system that makes that work. Read it before you build or change a
page.

## The one idea

The layout is decided in ONE place (`Kit`, in `ui_kit.gd`) from the live window,
measured in game units. Pages read the result. A page never asks what device
it is on.

- **One unit is about one dp** (`Kit.UNIT_DP` = 1.055 dp, so a Galaxy S23, 411 dp
  wide, is 390 units, the size the game was drawn at). Android tells us the
  density; on a computer one window pixel is one unit.
- **Text size** (Settings > Text size: Small 0.9, Normal 1.0, Large 1.15,
  Extra 1.3, kept in `Game.ui["text_size"]`) multiplies the same scale, so
  everything grows together.
- **Floor**: the window's shorter side is always at least 360 units
  (`Kit.MIN_SIDE`), unless a unit would then be smaller than 0.9 dp. On an
  upright phone (height at least 1.5 times the width) Large and Extra give up
  some of that room so their text really grows: the floor is 330 units at
  Large and 320 (`Kit.NARROWEST`) at Extra (`Kit.min_side()`). A 360 dp phone
  is 360, 330 and 320 units wide at Normal, Large and Extra (text +9% and
  +12.5%); a 412 dp phone 391, 340 and 320 (+15% and +22%). Split and
  sideways windows keep 360. Tablets and bigger windows get the full size.
  The 280 dp fold cover is already at 320 units, so it cannot grow.
  `devices_test --text=1.3` runs the whole audit at a text size.
  In a browser (1.13) the text grows in a short window too, as its bars make a
  phone's window short: upright the same floors, sideways 350 units at Large and
  340 at Extra (`WebHost.text_side`; the app keeps 360).
- **Narrowest**: below that, the shorter side is never under 320 units
  (`Kit.NARROWEST`), even if a unit goes under 0.9 dp. A 280 dp fold cover
  is 320 units (a unit is 0.875 dp, so 13 unit text is about 11 dp): small
  but readable, and every page has one fixed narrowest width to fit. On a
  computer (`devices_test` without `--dp-scale`) the same cover is 328 units.
- Nothing is ever rebuilt for a new size. When the window changes (turn, fold,
  split screen, resize, text size) `Kit.layout_changed` fires and things move.

## The classes

Worked out in `Kit._update_classes()` with 16 units of hysteresis, so a window
sitting on an edge does not flip back and forth.

| Window (units) | size_class | short | Navigation | cols | detail_pane |
|---|---|---|---|---|---|
| under 600 wide | `COMPACT` | | bottom bar | 1 | no |
| sideways phone (under 480 high, 600+ wide) | any | yes | rail | 2 if the page area is 704+, else 1 | no |
| 600 to 840 wide, 480+ high | `MEDIUM` | | bottom bar (centred, at most 480) | 2 if the page area is 704+, else 1 | no |
| 840 to 1200 wide | `EXPANDED` | | rail | 2 | yes |
| 1200+ wide | `LARGE` | | rail | 3 | yes |

`cols` is worked out from the **page area** (the window less the rail and the
safe areas): two columns from 704 (`Kit.TWO_COLS_AT`, so each column keeps
320 units of content, the narrowest a phone gets), three from 1080. So a 7 inch
tablet (600), a 640 split screen and a 673 fold stay one centred column. While the detail pane is open both sides are phone width, so
`cols` drops to 1 and pages fall back to their one-column layout.

## The API (all on `Kit`)

| Name | What it is |
|---|---|
| `size_class` | `Kit.COMPACT`, `MEDIUM`, `EXPANDED` or `LARGE` |
| `short` | the window is under 480 units high (a phone held sideways) |
| `rail` | navigation rail on the left (else the bottom bar). Decides bottom room: 104 with the bar, 24 with the rail |
| `cols`, `wide` | columns the page area fits (1 to 3); `wide` is `cols >= 2` |
| `detail_pane` | pushed pages open in a pane beside the tab page |
| `layout_changed` | signal: any of the above changed, or the page area changed size within the same classes (a free window, the pane, insets; at most once a frame). Re-lay out on it |
| `margin()` | side margin: 16 on phones and while the detail pane is open (both sides are phone width), 24 on bigger screens |
| `gap()` | space between cards in a group: 12 on phones (and with the pane open), 16 bigger |
| `page_width()` | the width one page gets (its slot); with the detail pane open, the narrower side, so content sized from it fits either side |
| `column_max()` | widest page content for the columns there are (600, 1040, 1400; 600 sideways on a phone) |
| `column_width()` | content width: `page_width()` less margins, at most `column_max()` |
| `art_max()` | widest a picture that fills its width should get (560; 420 sideways), so art doesn't grow very tall on wide upright screens. Centre it in the spare room |
| `narrow()` | the content is under 310 units (only a fold's cover): rows use their short words |
| `two_cols_for(min_content)` | `wide`, and the content across both columns is at least `min_content` |
| `cols_for(width, most)` | columns a box of that width fits (about 300 each), at most `cols` |
| `sheet_width(wide)` | pop-up card width: phone upright full width less 14 each side; sideways 420 (720 wide); bigger screens a centred 520 (720 wide) |
| `top_inset` ... `right_inset` | safe areas in units (set by `main.gd`) |
| `landscape` | **deprecated**: true when rail and 2+ columns. Old code only; never in new code |

## Components

- **`Page`** (`page.gd`): the scrolling column. Margins from `Kit.margin()`,
  centred at `Kit.column_max()`. `wide = true` uses up to 1040 (two columns) or 1400 (three), and the full width on a phone held sideways.
  `pin_left(node)` makes a fixed left column when `Kit.wide`.
  `compact_title_land` gives a 28 title when `Kit.short`.
- The title shares the cash pill's row on a phone (1.13, `Page._title_band()`):
  40, or 28 when 40 is too wide, and the 48 gap above it goes. It keeps the gap
  when neither fits with 26 to spare, when the title stands in a side column,
  and beside a rail while the guide's line has that row. Decided as a page
  opens or changes size; as cash grows (`cash_wider()`) it only steps back.
- The guide's slim line has room of its own (1.13, `main.guide_room()`): a
  computer's section page ends above it (My PC's taskbar too); over a bottom
  tab bar the page is solid behind the line (`GuideFoot`) and gets `foot_room`
  more at its end; with a rail it has the top row.
- **`AdaptiveCols.new(max)`**: a grid whose columns follow `Kit.cols` (up to
  `max`). Put cards or rows in it; it reflows by itself.
- **`TwoCol`**: `left` and `right` side by side when `Kit.wide`, stacked when not.
  Set `min_content` to need more room (side by side only from that width).
- **`TwoColMove`**: moves existing body nodes into two columns when `Kit.wide`
  (call `apply(Kit.wide)` once after building) and back when not. It also
  takes `min_content`.
- **Sheets** (`Kit.sheet`): always use `Kit.sheet_width()`; a card that needs
  room sets meta `wide_sheet` on its extra content.
- **Daily wheel** (`wheel_sheet.gd`): upright, the wheel is 252 to 320 across
  (screen height less 390) with the result, key and Spin under it. Under 620
  high with room for both, and always on a computer, two columns: the wheel,
  then the words and buttons. A phone on its side puts the title and Close in
  that column too, so the whole wheel shows without a scroll; a small phone
  upright drops the title once the result is up. On a computer the
  wheel is 360 (440 from a 1920 x 900 window, 300 under 700 high).

## How main.gd uses it

- `Kit.rail` picks the rail or the bottom bar. Back sits under the rail, or
  beside the bar on the right.
- `Kit.detail_pane`: a page pushed from a tab opens in a pane on the right; the
  tab page stays on the left (list and detail). A new pick on the tab replaces
  the pane; pages pushed from the pane stack inside it. Back closes the pane;
  switching tabs clears it. Without the pane, pushes cover the screen as before.
- The second tap of a double tap never buys on the page the first one opened:
  for `Kit.PAGE_GUARD_MS` (450 ms) a new page ignores a press within
  `Kit.SAME_SPOT` (60) of the tap that opened it, and on a computer the same
  key again. Any other press works at once, and drags still scroll.
- The same rule for everything (round 13, `Kit._stray`): for `Kit.STRAY_MS`
  (600 ms) after a tap, another on the same spot presses only a button that was
  already there to press. A sheet, card, page or row that has just come under
  the finger takes nothing; the same button, the one beside it and any tap
  elsewhere work at once. New buttons get it by themselves. Something that reads
  `gui_input` itself calls `Kit.watch(c)` once made and asks `Kit.stray(c)` on a
  tap. A button used again for another thing (a list's row) sets meta `tap_id`;
  a new kind of window sets meta `tap_layer`; one that drifts under the finger
  by itself (the golden sun) sets meta `tap_moves` and takes any tap.
- A money slider (`TradeSheet.AmountSlider`) waits for the finger's way: across
  sets the amount, up or down scrolls the sheet, a tap sets it on release.
- If the window crosses an edge with pages open (unfold, split screen), the
  same page objects move between the pane and the full screen, keeping their
  scroll and typed text. Pop-ups stay open and re-centre.
- A `Page` remembers where the player scrolled to. If a window change shrinks
  the page so its position is clamped (even to 0 when it all fits), it goes
  back there once the room returns (`Page.scroll_wish()`).
- On a very narrow compact screen with a page open, the bar's side margins,
  its gap and back (down to 48) shrink so each of the five tabs keeps 48 units.
- Safe areas are read fresh on every change, in units, plus a 6 unit gesture
  margin at the bottom on phones.
- The bottom fade (`main._sync_fade()`) stops short (76 instead of 120) over
  Earn's tray and over a casino game's pinned action buttons, so neither is
  darkened.

### Earn on a phone ("Stage", `earn_page.gd`)

- Portrait: a top row of glyphs (Goals and the rest, 54 apart; one not
  shown yet leaves no hole, C1; Service outlined at the
  right only when needed), the cash centred (Tanker 58, 46 under 700 high),
  the rate line, a quiet Next row (48; 64 when a New line needs two lines,
  C1), the tower, then the tray: three tiles
  92 high (80 short, 72 under 520), 8 apart, each with its own bar. Under 520
  the Next row steps aside. The Next unlock chip sits with the other chips
  on the art, so it takes no height.
- Sideways: cash at the left, the tiles as rows in a `PANEL` tray beside the
  tower; the Next row moves to the tower column when it does not fit. On a
  tall sideways screen (a tablet, 1280 x 800) the tray sits 28 under the
  Next row and the whole column is centred in the height, so there is no
  hole between Next and the tray (`EarnPage.LAND_GAP`).
- Fold and tablet use the portrait plan at their width; checked on every
  size by `devices_test` and `landscape_test`.

## Do

- Read `Kit.wide` / `Kit.cols` for columns, `Kit.rail` for nav placement,
  `Kit.short` for a short window.
- Use `AdaptiveCols`, `TwoCol`, `TwoColMove` or `pin_left` before writing your
  own layout code.
- Size things from `Kit.column_width()`, `Kit.page_width()` or the control's own
  `size`, and listen to `resized` or `Kit.layout_changed`.
- Keep one reading column at most about 600 wide.
- Check every new or changed page with `tools/shots.sh --devices` (phones,
  sideways, foldable, tablets).

## Don't

- Never test the device (model, "is tablet", OS, screen inches).
- Never use `Kit.landscape` in new code (rule R14).
- No fixed widths over about 360 in pages (`custom_minimum_size.x > 400` fails
  R14). Small things like a 48 button or a 120 chart label are fine.
- Never rebuild a page when the layout changes; move or reflow its nodes.
- Never use `Kit.screen().x` as a page's width: with the pane open the page is
  narrower than the window. Use `Kit.page_width()` or your own `size`.

## Add a page that works everywhere

1. Extend `Page`, build in `build()`, put groups in `AdaptiveCols` (or
   `TwoCol` for a summary and a list).
2. Use `Kit.margin()` and `Kit.gap()`; no fixed widths.
3. If you need code for wide screens, branch on `Kit.wide` and connect
   `Kit.layout_changed` to the same function.
4. Render with `tools/shots.sh --devices` and look at the compact phone, the
   sideways phone and a tablet.

## Testing a size on a computer

A computer has no density, so one window pixel is one unit. To pretend to be a
phone, give the density in px per dp: `-- --dp-scale=2.625` on the Godot command
line, `SOL_DP_SCALE=2.625`, or `Kit.set_dp_scale(2.625)` in a test. Then a
1080 x 2340 window is the S23 (390 units wide). A headless run with no window
size lays out as the 390 x 844 phone. Fake safe areas with `-- --fake-insets=t,b,l,r` (units) or `Kit.fake_insets`.

## Split screens and small phones held sideways (round 8)

- A casino table never shrinks away: `CasinoGame.short_board()` names it and
  `board_least()` gives its least height on a page under 520 units high, which then
  scrolls (taller phones, 320 x 568 included, never do). `see_table()` brings it back when a race starts.
- The casino's money panel gives way on short phones, in this order. Upright
  under 700 units high (`compact`), or a page too short for the slot bar
  (`bar_tight`): no bonus row, "Bonus" takes Quick's place beside Spin and
  Quick moves into the Auto sheet; Sun Forge's 2× chance stands beside the
  bet, and its links share a row with the tumble win. Under 620 high: Tower
  drops its hint line, and a race takes the odds' place while it runs. On its
  side (`side_short`): the column's gaps are 4 and the last results go. On a
  square fold roulette's tabs and result line share a row (`_fit_head`). The
  main button is always on screen (`casino12_test`).
- A pop-up too tall for the screen scrolls, but its main button stays in view
  above Close: give the button `set_meta("pin_go", true)`.
- My PC's buy card drops its picture, then scrolls. The Start menu drops its
  header, and always shows half a row when there is more below.
- The top fade shows only once the page is scrolled, never over a title at rest.

Round 9, on the same sizes and at Extra text:

- An app on an upright phone (`PcAppPage.fills()`, the compact class) takes the
  page's full width with no frame (`PcWindow.set_bare`); its name stops short of
  the cash pill (`_fit_title`). Any other class keeps the window and its margins.
- My PC's icon rows close up (to 66 units) when that lets two whole rows show.
- Perfect take's bar gets thinner on a short stage so its rings stay whole.
- The Speed Test dial leaves out its "0" and "1K" (marks and ticks) under a radius of 108.
- Sun Forge's squares grow to 80 units on a tablet on its side (56 elsewhere).
- Records shows This run three across only when every name fits (`_three_fit`). Records still at nothing fold into one row (`_unset`), so the lines between rows follow what shows.
- A button whose words can change ("Next take: ...") wraps, so it never makes
  its PC window's page wider than the window.
- The computer's loan timeline drops "in" from its times when they are tight.

Round 10:

- A button that spends money always shows its price. Short of room it goes to
  two lines ("Service" over "£14.9K"), never to the word alone. `reach_test`
  (`price_cut`) looks for a cut price on every button it visits.
- A header that hides a button to make room still counts that button's width
  next time (`RebirthPage._desk_head_fit`), or it comes back every other refresh.

Round 11:

- A coin's or share's page opens with Buy and Sell in view: in one column its
  chart gives up height, 180 down to 88 (`AssetDetail._chart_fit`). Where even
  88 is not enough (sideways and short split screens) it stays full and scrolls.
- A narrow Buy bonus pill shows "18.8× bet" alone; the spin bet comes back
  before it where it clears the pill's round ends. The price is always whole.
- Inside a sheet, don't hide and show a line on every tick: a finger on it is lost,
  and a swiped sheet stays out of place. Set `visible` once, to its final value.

Round 12:

- A page's top and bottom fades follow its scroll's edges and take their colour
  from `Page.fade_bg()`: `UI.PANEL` in a My PC window, `UI.BG` on a section page.

## Android

`display/window/size/resizable` stays on (the default), so the app is a
resizeable activity: no letterboxing, split screen and free windows work.
Godot's template already lists the config changes (orientation, screen size,
smallest screen size, screen layout, density), so a turn or fold never restarts
the game. The orientation follows the sensor; Settings > Auto-rotate can hold
it upright on phones (tablets on Android 16 may ignore that, which is fine).

## Desktop (the Windows build)

The PC version is the same game and the same save, with its own frame and
denser controls. One switch turns it on: `Kit.desktop` is true when the export
has the custom feature `desktop`, or the user arg `--desktop` is given after
`--` (tests and renders). Never test the platform. With the switch off nothing
here runs, so phones and tablets look exactly as before.

In a browser (1.9, the web build) the switch is decided once at start by
`WebHost.wide()`: a window at least 900 CSS pixels across whose main pointer
is not a finger gets the desktop design; a phone or tablet browser (touch)
gets the phone design.
It never switches while playing.
A mouse window opened smaller and then made wide keeps the phone design; the
page offers "Reload for the computer layout" in a 64 high bar over the top, and
the game is laid out below it (1.13).

### Scale

- One unit is one pixel times the **UI scale** times Text size. The UI scale
  is automatic or set in Settings > Display > Interface size (an Automatic
  switch, or a slider from 75% to 200% in 5% steps; the setting wins). Text
  size on a computer is a slider from 85% to 150% (`Kit.set_text_scale()`),
  kept in `user://window.cfg` (it starts from the save's old value); phones
  keep their four sizes in the save. Both sliders preview on a small sample
  while you drag and apply when you let go; Reset puts Automatic and 100%
  back. Automatic (`DeskWindow.auto_scale()`) is the
  larger of the screen's DPI scale (Windows dpi / 96, to a quarter) and its
  size scale (the screen over 1920 x 1080, to the nearest 5%), 100% to
  250%: a 1920 x 1080 or 1366 x 768 screen is 1, 2560 x 1440 at 100% is
  1.35 (1896 x 1067 units, about the 1920 layout, so type is a readable size
  and pages fill the screen; the old quarter step gave 1.25 and left pages
  30 to 40% empty), 3840 x 2160 is 2. It reads the
  screen, never the window, so a resize never rescales. It is kept on that
  computer in `user://window.cfg`, never in the save.
- The window never lays out smaller than `Kit.DESK_MIN` (960 x 600 units): a
  smaller window shrinks the scale instead.
- `--ui-scale=1.5` after `--` sets the scale for a render (`tools/shots.sh`
  passes each desktop size's `scale` from devices.json this way; the desktop
  build ignores `--dp-scale`). A headless `--desktop` run lays out at
  1440 x 900 (`Kit.DESK_HEADLESS`).

### The window (`DeskWindow`, `desktop_window.gd`)

- First start: 80% of the screen, at most 1600 x 1000 units, centred. Minimum
  1024 x 640 units. Title "Sol". F11 (or Alt+Enter) switches between a window
  and the full screen kind last chosen (borderless unless Graphics says Full
  screen).
- Size, position, maximised and the window mode are remembered in
  `user://window.cfg`. A saved place on a screen that is gone is centred again.
- Settings on a computer has five tabs along the top (`SettingsPage.TABS`):
  Display (Monitor, Resolution, sizes, then Look: Less motion, Scientific
  numbers), Graphics, Sound, Game (Play: News toasts, Keep earning while idle
  once Game has `desk_stay_on`, Replay guide; Saves: Save a backup file
  with the last backup's age under it, amber when never or over 7 days,
  Load a backup file, More (the Saves page), Open save folder; Updates and
  help: Updates, Update automatically, Report a problem, Licences; Smart
  spend; About; Reset) and Keys (`DeskKeys`). While the save on disk came
  from a newer Sol (`Game.save_blocked`), a lasting amber line sits above the
  tabs (phones: above Play). Two columns of 520 to 760 when the page has
  the room (1366 x 768 and up), left-aligned, so a name and its value stay
  close: Display beside Look; Graphics (Window, Frame rate limit, VSync)
  beside Effects and counter (Effects, Show FPS); Sound (the volumes) beside Casino (Casino sound); on Game, Play, Saves, About and Reset on
  the left, Updates and help over Smart spend on the right; Keys across both
  (its list in two columns). A smaller window (1093 x 614 units) gets one
  column of at most 760 in the old order (`SettingsPage._put()`, `_fit_col()`). Short choices (Monitor, Resolution,
  Window, Frame rate limit, Effects) open a drop-down (`ContextMenu`) under
  their row with the chosen one ticked; no pick window. A backup file is
  the backup code in a text file ("Sol backup 2026-12-02.txt"), saved and
  opened with Windows' own file windows (without them: Downloads, and Load
  takes the newest there; `SettingsPage.backup_dir` points tests elsewhere).
  Report a problem copies the log and offers Show log folder.
- Settings > Display starts with **Monitor** (only with two or more screens:
  moves the game there, keeping its window mode) and **Resolution**. Godot
  never changes a screen's own video mode, so in full screen (borderless or
  exclusive) Resolution reads "Desktop · 2560 x 1440" and offers only that;
  in a window it lists the 16:9 and 16:10 sizes that fit the screen and are
  at least the minimum window (`DeskWindow.window_sizes()`). Interface size
  sets how big things look at any of them. Tests pretend screens with
  `DeskWindow.test_screens`.
- Settings > Sound on a computer has three sliders: Master volume
  (`Game.ui.vol`, the phone's one volume), Effects (`vol_fx`: buys, wins,
  the sun) and Interface clicks (`vol_ui`: the tap sound). The two new ones
  default to 100%, so a phone and an old save sound as before. Beside them
  the Casino panel's Casino sound switch is the casino's speaker button
  (`Game.ui.cas_mute`, M in a game). The game has no music. News that touches your holdings only ever shows as a corner
  toast, so the switch is called News toasts on a computer.

### Graphics (Settings > Graphics, computer only)

Kept in `user://window.cfg` with the window, never in the save. Only the real
PC build (`DeskWindow.managed`) applies them to the engine; tests and renders
keep them in memory.

| Setting | Choices | Default |
|---|---|---|
| Frame rate limit | Screen (the monitor's refresh rate), 30, 60, 120, 144, 240, Unlimited | Screen. Sets `Engine.max_fps` at start (project.godot's 60 is only the phone's) |
| VSync | On, Off | On |
| Window | Windowed, Borderless full screen, Full screen (exclusive) | Windowed |
| Show FPS | A small counter in the status bar, right of the figures | Off |
| Effects | Low, Normal, High | High |

Away mode still drops the frame rate to 10 (`Game.desk_go_away`) and puts the
chosen limit back on return. There is no anti-aliasing choice: Godot 4.4's
Compatibility renderer has no 2D MSAA, so shapes are drawn smooth one by
one instead (`draw_circle(..., true, -1.0, true)`, `StyleBoxFlat.anti_aliasing`,
`Switch`, `DeskSlider`).

Scene code reads these through Kit:

- `Kit.fx_level()`: 0 Low, 1 Normal, 2 High. Phones are always 0, and level 0
  must look exactly like today's phone scenes; 1 and 2 add movement, light
  and detail on a computer. `Kit.graphics_changed` fires when it changes.
- `Kit.frame_rate()`: the frame rate aimed for (the limit, or the screen's
  rate; 60 on phones and in tests).
- `Kit.redraw_step(phone_s)`: how often a throttled scene redraws: `phone_s`
  on phones (and at Low), 0 (every frame) on a computer. Animate from
  `delta` in `_process`, never in fixed steps:
  `_acc += delta; if _acc >= Kit.redraw_step(0.1): _acc = 0.0; queue_redraw()`.
- Something redrawn every frame on a computer draws its shapes with `FxMesh`
  (1.10.5), not `draw_colored_polygon`, `draw_circle` or a wide `draw_line`:
  each of those makes new GPU buffers every time it is drawn (Earn's moving
  scene made about 4,800 a second in the browser, a phone about 180).
  `FxMesh.poly(key, pts)`, `circle(r)` and `line(key, pts, width)` build a white
  shape once; `FxMesh.at(ci, mesh, pos, colour)` moves and tints it. Shapes
  that only sway slowly go on a layer that redraws less often (`SceneFx`'s
  light shafts and glow: 10 a second). `desktop_test` checks Earn's scene makes
  no new shapes while it plays; `web_memory_test.js` caps WebGL objects at the
  PC size (under 1,500 a second; about 400 now).
- Only the real PC build (feature `desktop`) or `--manage-window` touches the
  window or the file; `--desktop` renders and tests never do.

### The frame (`main.gd`)

| Part | Size | What it holds |
|---|---|---|
| Sidebar (`DeskSidebar`) | 224 wide (`Kit.SIDEBAR_W`), icons only (64) under 1100 units | The sun mark, then three quiet headings: Play (Earn, Business, Goals), Money (My PC, Property, Bank, Items) and You (Achievements, Stats, Rebirth, Casino, Profile); Settings and Quit at the foot. Every section shows its key at the right (1 to 9, then R, C, P). Casino shows before it opens too: dim, a lock where its key goes, "Opens in the Rebirth tree" in its tooltip, and a click shows its locked page in the inspector. Rows are 40 high from about 745 units up; on a shorter window all of them share the room (33 at 640, 31 at 614), never under 30 (`DeskSidebar.row_h_for`); shorter still, the list scrolls and Settings and Quit stay put. In the icon strip the headings become short lines. Dots as on the tab bar, just after the name, their reason in the tooltip; Goals carries the "reward to claim" dot, Achievements the "medal to claim" dot |
| Status bar (`DeskTopBar`) | 64 high (`Kit.TOPBAR_H`) | On Earn the cash and Next are hidden (Earn shows its own, `set_on_earn`); elsewhere cash first and biggest (Tanker 28, the same in a browser), with no box round it and at least 10 clear under the digits, income per hour beside it, then net worth, level with its bar and how far cash is toward the next (89%); the FPS counter (Settings > Graphics) and the next step on the right (click to go there). Each figure has a fixed slot and a tooltip (income split by source) |
| Section page | the rest | The page for the chosen section, with a fixed header (`Page.header`) |
| Inspector | 400 to 560 wide (40% of the page area) | Pushed pages, on `DESK_INSPECTOR`, when the page area is at least 960, so the page beside it keeps 560 (`Kit.DESK_MAIN_MIN`, `Kit.detail_pane`; 1.11.5: at 760 an 800 x 600 browser window squeezed Business and Earn under it). Else they cover the section page |

- Sections are numbered in main.gd: 0 to 4 the phone's tabs (2, Invest, is
  never made on a computer: asking for it opens Property, or My PC where
  Shares and Crypto live since 1.7), 5 Goals, 6 Casino, 7 Settings, 8 My PC
  (`SEC_PC`), 9 Property (`SEC_PROPERTY`), 10 unused (the old Crypto: a
  link to it opens My PC), 11 Bank, 12 Achievements, 13 Stats, 14 Rebirth
  (`main.SEC_*`).
  Sections from 5 up are made the first time they open. The sidebar's order
  is `DeskSidebar.GROUPS`, apart from the numbers.
- A page that pushes `GoalsPage`, `CasinoPage` (open), `SettingsPage`,
  `BankPage`, `AchievementsPage`, `StatsPage` or `RebirthPage` opens that
  section instead (`main._desk_section_of`), so every link (the claim list,
  the next step, the casino's unlock, Profile's Stats button) lands there.
  A page with the meta `hosted` is left alone.
- Property comes from `InvestPage.desk_section("property")`; My PC is
  `PcDesktopPage` (the Helios OS desktop, or its buy screen before the PC
  is bought). Shares and Crypto are the Stocks and Coin Wallet apps' windows
  on it: each hosts `DeskMarket` (`InvestPage.app_page(kind)`), which lays
  out from its own window (a 16 gutter each side, `DeskMarket._content_w`),
  two columns from 1000 of content; the window asks for 1120 x 720. A
  name's details open in the inspector beside My PC.
- Windows on My PC resize (1.8): each app lays out from its own window at
  any size down to its least (`PcApps.MIN_SIZE`, at least 220 x 160 and
  never more than the desktop; Stocks and Coin Wallet 760 x 480). A size
  the player gave is remembered per app (`Game.ui` `pc_win`) and is the
  window's wanted size from then on; a maximised window fills the desktop
  above the taskbar. Desktop icons sit on a grid of `PcLook.icon_cell()`
  cells (phone and computer each remember their own).
  name's details open in the inspector beside My PC. Shares has a Bot
  Trader panel under Your shares (1.8, `BotPage.Summary`); its Open shows
  `BotPage` in the inspector too. On a phone the same Summary is a card
  under the news line, with Open on its top line so Deposit and Withdraw
  keep the row to themselves at 320 wide.
- Every way into the PC goes through `main.open_pc(app)` (`PcRoute.open`):
  no PC, My PC's buy screen; the app installed, its window; not installed,
  App Installer's window at its row (`PcInstaller.at`, lit for a moment).
- Profile keeps the overview, Rivals and Records as tabs in its header (no second list down the side), with What's new beside them.
- A page with the meta `desk_full` (set before the push:
  `p.set_meta("desk_full", true)`) opens over the whole section area, with
  Back in its header, instead of in the inspector; pages it pushes stay there
  too. Any pushed page that needs a whole page (Mergers, Head office) can do
  this. Casino games are hosted by the lobby instead (`CasinoPage._on_game`).
- Quit (the sidebar's foot) does what closing the window does
  (`main.desk_quit()`: every node hears the close, Game ends the visit and
  saves, DeskWindow keeps the window's place) and quits. It asks first
  ("Quit now?") only while a casino round is in play or a window is open
  (`DeskSidebar.round_in_play()`, `Kit.has_open()`); otherwise no question.
  `main.quit_fn` is the last step, so a test can stub it.
- No bottom bar, no cash pill, no floating back button, no fades. Back is the
  arrow in the page header (an X for the first page in the inspector), Esc,
  or the mouse's back button.
- Dialogs (`Kit.sheet`, `Kit.alert`, `Kit.pick`) are centred windows over a
  dimmed page (`Kit.dim_alpha()`, 0.74): 440 wide (640 for `wide_sheet`) up
  to a 1440 unit window, growing to 520 (760) at 1920 (`Kit.sheet_width()`;
  alerts 380 to 440), a 1 px edge and a short shadow from above, no
  drag. Buttons sit in one row at the right in the order given (they stack
  if they don't fit). Esc or a click outside closes one that can be closed;
  Enter presses the focused button (Tab moves focus), else the first primary.
  A dialog whose main button lives in its own content (a trade, Lock) names
  it with `Kit.set_default(root, button)` (`root` is what `sheet()` or
  `alert()` returned); `Kit.default_button(root)` reads it back.
- Right click: `ContextMenu.open(at, items, min_w)` (`context_menu.gd`)
  opens a small menu at the mouse. Items are `{text, call, disabled, tip}`,
  or `{sep: true}` for a divider; a greyed line still shows its tip (why
  not). It is on Kit's pop-up stack (`Kit.add_overlay`), so Esc, the mouse's
  back button and a click outside close it, `Kit.has_open()` is true and
  number keys leave the page alone; it stays inside the window. It is the
  one menu: pages never build their own or touch `Kit._stack`.
- Toasts are small notes in the bottom-right corner.
- No haptics, and no drag-to-scroll: Kit's drag-versus-tap handling is off,
  so a click that moves a few pixels is still a click. The mouse wheel and a
  slim scroll bar scroll pages.

### Keys

One list, `DeskKeys.GROUPS` (`desktop_keys.gd`): the key sheet (F1 or ?),
Settings > Keys and the sidebar's hints all read it, and `desktop_test` checks they agree with what the keys do.

| Key | Does |
|---|---|
| 1 to 9 | The sidebar's first nine: Earn, Business, Goals, My PC, Property, Bank, Items, Achievements, Stats (`DeskSidebar.key_section`, counted over `DeskSidebar.numbered()`: the order shown less the sections with a key of their own) |
| R, C, P | Rebirth, Casino, Profile (`DeskKeys.SECTION_KEYS`; 0 opened Stats until 1.7 and the town map in 1.8 and 1.9; it opens nothing now). Not while a casino game is open: its letters are its own. A shut Casino shows its locked page |
| Ctrl+, | Settings |
| F1, ? | Every key in one window (`DeskKeys.open_sheet()`; "?" is matched by its character, so any keyboard works) |
| Esc, mouse back | Close the dialog, else go back a page |
| Enter | The button in focus, else the dialog's main button |
| Tab, Shift+Tab | Move focus (see Keyboard focus below) |
| Arrows | Move focus to the nearest button, row or switch; Left and Right move a slider in Settings |
| Menu key, Shift+F10 | A table row's right-click menu |
| Space | Taps the tower on Earn: `EarnPage.key_tap(event)` counts the combo when `Game.key_tap_ok(event)` and calls `Game.key_tap(event, Game.combo_mult(combo))`; without it main.gd calls `Game.key_tap(event)`. A held key pays nothing |
| F11, Alt+Enter | Full screen |
| In a casino game | Space or Enter plays (the main button), Up or + raises the bet, Down or - lowers it, I the rules, A auto, Q quick, M mute; Esc back to the lobby. Games add their own (blackjack H and S; roulette Left and Right for the chip, Backspace undo, C clear, R rebet) and list them in the main button's tooltip and the Rules sheet. `CasinoGame.desk_key(code)`; a held key plays nothing |
| Casino in the sidebar, in a game | Back to the lobby |

Keys are ignored while an amount box has focus, and 1 to 9 while a dialog is open.

### Keyboard focus (`DeskFocus`, `desktop_focus.gd`)

The sidebar adds one. A mouse player sees nothing new: buttons keep
`FOCUS_NONE`, so a click never leaves focus behind (Space still taps the
tower, an amount box keeps its caret). Tab with nothing in focus
(`main.gd` calls `DeskFocus.start()`) turns the keyboard on: every button
that takes the mouse also takes focus (put in the group `desk_key_focus`),
starting at the top window, else the inspector's page or the section page
(Shift+Tab: the sidebar's open section). Enter on a sidebar section moves focus into the page it shows. Tab, Shift+Tab and the arrows move
it, Enter presses it, and the nearest scroll view follows. A solid 2 px ring
(`UI.focus_ring()` drawn on its own layer over everything) shows where it is,
unless the button draws its own ring (`UI.paint` buttons). The first mouse
press turns it off and puts every button back. Space is taken out of
`ui_accept` on a computer, so it never presses a button. A drop-down or
right-click menu (`ContextMenu`) takes Up, Down, Tab and Enter from here.
In a casino game Tab is the game's (roulette and sic bo use it), so the
keyboard focus doesn't start there. A button can opt out with the meta
`no_key_focus`.

On a computer, roulette shows one whole mat with the wheel above it. With the inspector open beside it, it uses the tabs.

Any `_input()` that calls `set_input_as_handled()` must first call
`Game.note_input(event)`, or the click never counts as the player being there.

### Away on a computer

A PC left open goes away (Game, see BALANCE.md): no input for a while, or the
window in the background. The screen stands still and main.gd shows a quiet
veil, "Click to continue" (`Game.desk_away()`, `Game.desk_away_changed`). That
click is the return, which pays the time away, and it does nothing else:
the veil's node (`main.gd` `AwayCue`, after every page in the tree, so its `_input` runs before any page's) tells Game and swallows the press and its release, so it
never buys, claims or opens what is under the mouse (the wheel still
scrolls). On return main.gd refreshes the status bar and Earn, so the away
card (`Game.away_unseen`) shows at once.

### Size tokens (Kit)

Read these instead of typing sizes, so one page reads right on both.

| Function | Phone | Desktop |
|---|---|---|
| `row_h()`, `row_h(true)` | 56, 60 | 44, 52 |
| `ctrl_h()` | 48 | 36 |
| `primary_h()` | 52 | 40 |
| `fs_body()` | 17 | 16 |
| `fs_secondary()` | 15 | 14 |
| `fs_caption()` | 13 | 14 (`UI.DESK_TEXT_MIN`) |
| `fs_section()` | 17 | 17 |
| `fs_title()` | 40 | 28 (40 on a page with the horizon band) |
| `fs_figure()` | 28 | 28 |
| `radius()` | 16 | 10 |

`UI.primary_btn()`, `secondary_btn()`, `text_btn()`, `Page.button()`,
`Page.section()`, `Page.card()`, `Row`, `Kit.list_row()` and `Kit.drop_pill()`
already follow these on a computer. The browser version uses the same sizes in
Inter, which is wider than Switzer: size a column for Inter too (run
`desktop_test --desktop` on a copy of `game/` without `assets/fonts/ext`).

Words and colours that differ on a computer: `UI.dur(seconds)` is the one
duration style ("2d 5h", "3h 59m", "45m", "30s"; countdowns too; phones keep
their wording), `UI.per_h(v)` the one rate ("£9K/h"), `UI.track()` the empty
part of a progress bar (`TRACK_DESK`, 3.2:1 on PANEL, where TRACK is 1.7:1),
`Data.whats_new_text(true)` What's new without phone-only lines (the widget)
and with a gap between notes, `Game.tap_words()` "Click the tower or press
Space".

### Layout values on a computer

| Name | Desktop meaning |
|---|---|
| `Kit.rail` | always true (no bottom bar: pages keep little bottom room) |
| `Kit.nav_space()` | the sidebar's width (224 or 64); the rail and its gap (84) or 0 on phones. Use it instead of `Kit.RAIL_W` |
| `Kit.sidebar_full` | the sidebar shows labels |
| `Kit.main_width()` | the section page's width (left of the inspector when it is open) |
| `Kit.inspector_width()` | the inspector's width (0 when it can't open) |
| `Kit.page_width()`, `cols`, `wide` | as on phones: with the inspector open, the narrower side. A section page that wants its real width reads `Kit.main_width()` or its own `size` |
| `Kit.pane_widths()` | `x` the section page, `y` the inspector |
| `Kit.DESK_GUTTER`, `Kit.DESK_CONTENT_MAX` | 24 and 1600: the content rule below |
| `Kit.desk_sides(room, in_inspector)` | the left and right margins for content in `room` |
| `Kit.desk_content_width(room, in_inspector)`, `Page.desk_content_width()` | how wide the content is |
| `Kit.column_max()`, `Kit.content_max()` | `DESK_CONTENT_MAX` (`content_max()` is the name to read, `desk_content_max()` the same; phones get `column_max()`) |
| `Page.in_inspector()` | the page sits in the inspector now |

### One content rule

Every page's first panel sits 4 under its header (Page drops the phone's
top gap on a computer), so Earn, Goals and the rest line up at the top too.
Every section page starts at the same left edge, the sidebar plus
`Kit.DESK_GUTTER` (24), with its title, and fills the room to its right up
to `Kit.DESK_CONTENT_MAX` (1600), left-aligned. Nothing is centred and no
page keeps a narrow column; `wide` changes nothing on a computer. Page
(`_fit_desk()`) sets the margins and the header from the page's own width,
so a page never sets them itself: lay panels out from
`desk_content_width()`. Pages in the inspector use 16 on both sides. Use the
height: end panels at their content and put something useful below
(a summary, a chart, history) rather than stretching an empty box, and
nothing at all while it would be empty: Business's spare chart waits for the
first company (1.13). The chart panel in Stocks and Coin Wallet has Buy and
Sell right under the price, above the chart, so a short window never cuts
them off; its figures keep to one line (`_fit_sum()`).
`desktop_test` checks the edge and the width on every section at 1920 and
2560 (`ONE_EDGE_STRICT`).

### Building a desktop page

Branch on `Kit.desktop` in `build()` and build the desktop layout from these
(new files `desktop_*.gd`; R14's width limit still applies, `# width-ok` for
a real exception):

- **`Page.header`**: the fixed header. `header_right` (an HBox) takes the
  page's actions (a primary button, drop-downs). `set_crumb(from, back)` is
  called by main.gd; `set_title(t)` changes the title on both layouts.
- **`HorizonBand.attach(page)`** (`horizon_band.gd`, drawn by
  `Art.horizon()`): the horizon band behind a section page's header, called
  at the end of the desktop `build()`. The title grows to 40 (Tanker), and at
  its foot a low, unbroken skyline (PANEL
  roofs, a mast or roof box now and then, one lit red window here and
  there) runs the content's width over a hairline horizon, with the one red
  sun behind the roofs. The sun rises with `Game.completion()`: at 0% only
  its top shows over the roofs, at 100% it is clear of them. It sits about
  two thirds along, left of the header's own actions. No motion; it redraws
  only when the completion moves. The band is 72 high
  (`HorizonBand.H`; 120 until 1.13): the page's scroll starts under it. Only
  Profile passes `attach(page, true)`: it says "9% of the game done" under
  the title, once in the whole game, in a band 88 high (`H_LINE`). None on phones, on
  a hosted page (Profile's views share Profile's band) or without a header.
  Goals, Stats, Settings and Profile (with Rivals and Records) have it.
- **`DeskPanel.new(title, flush)`**: a titled panel (PANEL fill, 1 px
  `DESK_EDGE` edge, corners 10). `header_right` for a figure or an action,
  `body` for content; `flush` lets a table run edge to edge.
- **`DeskPanel.Stat.new(caption, tip, big)`**: a caption over a value, for
  dashboards; `set_value(text, colour)`.
- **`DeskTable.new(columns, sort_key, ascending)`**: a sortable table. Columns
  `{key, title, width (0 = share the rest), align, sortable, tip, semibold}`;
  `set_rows([{id, cells, sort, tip, lead, dim, colors}])` reuses rows, so call
  it on every refresh. Ids may be text or numbers. Signals `row_clicked`,
  `row_double_clicked`, `row_context` (right click, pair it with
  `ContextMenu.open`), `sort_changed`. `select(id)`, `row_button(id)`,
  `set_column_visible(key, on)` (hide a column for a narrow slot, no
  rebuild), `set_header_visible(on)` (no column names, for a short table
  under a panel title). Header names and rows, the selected one too, have a hover wash.
  When rows carry a `lead` picture, the header leaves the same room, so
  each title sits over its column.
- **`DeskUI`**: `button(text, style, tip)`, `icon_button(icon, tip)`,
  `caption()`, `value()`, `hairline()`, `tip(control, text)`.
- **`Segmented`** on a computer: each choice has a hover wash and a pressed
  look (the chosen filled one lightens a step); "tabs" and "bare" words get
  14 either side, so the target is more than the word. Phones keep theirs.
- **Text**: secondary text `UI.sub()`, the faintest `UI.faint()`; money per
  hour `UI.per_h(v, plus)` ("£9K/h"), `UI.per_h_unit()`. No text under 14
  (1.13; `UI.label()` raises it; `desktop_test` checks).
- **`DeskSidebar.set_badge(i, on, why)`**: `why` joins the tooltip.
- **`Segmented.set_label(i, text)`** changes one choice's words without a
  rebuild ("Mergers 2/6"); `button(i)` returns its button.
- **`UI.WARN`**: a warning that is not a loss (low condition).
- **Bottom fade**: every Page on a computer fades its last 28 units into the
  background while it can scroll further (`PageFade`, never takes the mouse).
- **`Row`** on a computer is 44 high (52 with a second line) and not flat,
  so its hover and pressed boxes draw. A page that gives a Row its own
  `normal` box will see it there (phones keep Row flat).
- **Earn's dashboard parts** (`earn_desk.gd`, Earn only): `EarnDesk.Tile`
  (one action under the tower, the whole tile a button with `FOCUS_NONE`: a
  glyph, title and value on one line, a line of state and a thin bar;
  `set_state(title, value, sub, progress, look, tip)`, the tooltip carries the
  working; on a narrow window the glyph steps aside before the title would
  be cut), `EarnDesk.NextCard` (Next at the top of the right column),
  `EarnDesk.GoalsPanel` (three goals with bars: all three from 760 units
  high, one from 690, none below), `EarnDesk.GiftPanel` (the daily gift in brief: seven boxes and
  Claim) and `EarnDesk.EventLog` ("Recent": this session's events, newest
  first, repeats merged; `add(kind, fmt, amount, merge_ms)`).
- **Inspector**: push the detail page (`push_page.emit(p)`) as on phones; on a
  computer it opens in the inspector beside the section page, and a new pick
  replaces it.
- Use `TwoCol`, `AdaptiveCols` and `GridContainer` for dashboards; a single
  paragraph of reading still stops at about 600 inside its panel.
- **Use the height.** At 1920 x 1080 a page should end near the window's
  foot with real content, never an empty lower half: Goals adds "Close to
  a medal" (the four achievements nearest done, one of each kind; a click
  opens Achievements) under this month; Stats sizes its two charts from the
  height the totals leave (220 to `StatsPage.CHART_MAX`, 360), and its one
  Totals table hides what is still zero; Rivals' "Near you" grows with the
  window (9 rows, up to `RivalsPage.NEAR_MAX`, about two above you for each
  below) and "Next up" (the next three rivals, how far your net worth has
  come towards each) sits under the podium.
- The content rule works from the page's own width (`Page._scroll_room()`),
  so a page shrinks with the window; it never needs its margins reset by hand.

### The casino on a computer

- **Lobby** (`desktop_casino.gd`): a casino floor that fills the page. Slot
  cabinets, bar-top quick games, then the tables and the arcade, each with its
  name on a strip (no return figures). All twelve are in view from 1366 x 768
  up; a narrow page (the inspector open) folds and wraps. Keys 1 to 9, 0, -
  and = open them in floor order, never while a game is open over the lobby;
  each card shows its key at the right of its name (brighter under the mouse).
- **A game** fills the frame: a dark casino room (vignette, a warm light pool)
  with the table as big as the space allows, and a short rail on the right
  (`_desk_rail_order`), the same on every game: Chips, Win and a small Buy;
  the game's own rows (chips to pick, difficulty); the bet and the main
  button; then, under a hairline (`_desk_rail_foot`), Jackpot and Rakeback
  and one line with the jackpot's share. It is as high as that and no
  higher, and stands at the table's foot. Nothing in it is under 14. Your
  numbers are in Casino stats; the keys are the main button's tooltip and
  "Keys" in the Rules sheet (`keys_block`). Every game sits in one frame
  family: walnut with a brass bezel (the slots keep their own cabinets).
- **The slots** (all four, `CasinoGame.slot_bar`): the bet on its own row, Buy
  bonus as a full-width row (`DESK_BONUS_H`, the price in `GOLD` on the
  right; Sun Forge's 2× chance beside it), then Auto, Spin and Quick.
  The cabinet (`SlotsPage.Cab.layout`) keeps its chrome slim (topper 11.5%,
  belly 6%, deck 3.5%), so the reels take about two thirds of the
  stage height, up to 96% of its width. Neighbour cabinets in the room show
  only when they fit whole. The glass in the belly says what the rail
  doesn't: spins left, the multiplier, the tumble win.
- **Header**: the game's title on the left; "Rules" (how it plays, the pays,
  limits and the jackpot, in a sheet) and the speaker on the right. The
  speaker (or M) mutes every casino sound and the room's hum.
- The phone layout never changes for any of this: `Kit.desktop` only.

### Rendering

`godot --path game --resolution 1440x900 -s <script> -- <out> --desktop`
(add `--ui-scale=1.5` to check scaling). Check 1280 x 800, 1440 x 900,
1920 x 1080 and 2560 x 1440 for any desktop change, and that 390 x 844 phone
renders are unchanged. Windows display scaling is in devices.json too: a
1080p laptop at 125% and 150% (`desk-1080-125`, `desk-1080-150`: 1536 x 864
and 1280 x 720 units) and 1366 x 768 at 125% (`desk-1366-125`: 1093 x 614
units, the sidebar's tight rows); their `dpi` is the Windows scale, and
`desktop_test` checks each renders at the scale the game picks for it.

## Laying out again when a size changes (R26)

A `resized` or `minimum_size_changed` handler that lays out later calls `Kit.layout_soon(fn)`. Asked twice, it runs once; after 8 passes in one frame it stops and writes one line in the log. A plain `call_deferred` there can go round for ever inside one frame and freeze the game.
