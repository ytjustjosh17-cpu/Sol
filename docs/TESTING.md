# Sol testing guide

Every push runs the rules and the tests on GitHub. Releases are only made by hand.
Run them yourself first. A release with a failing test is never pushed.

## Setup

- Godot 4.4.1 editor for Linux: `Godot_v4.4.1-stable_linux.x86_64` from the Godot releases page. In these docs it's `$G`.
- The Godot project is `game/`. Import it once: `cd game && $G --headless --import --path .`
- Optional, for the real fonts in screenshots: `tools/get_fonts.sh` downloads Switzer and Tanker from Fontshare into `game/assets/fonts/ext/` and checks each file against its pinned SHA-256 (CI runs the same script). Never commit them.
- Optional, to build the APK yourself (the home screen widget needs a gradle build): the 4.4.1 export templates, JDK 17 and the Android SDK (platform 34, build-tools 34) set in Godot's editor settings, then `tools/android_overlay.sh` and `$G --headless --export-release "Android" build/Sol.apk` in `game/`. Sign with a throwaway key through `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD`, never the real one. Check with `aapt dump xmltree build/Sol.apk AndroidManifest.xml | grep SolWidget`.

## Fit test

`tests/fit_test.gd` opens every screen and the main pop-ups in a rich late game (huge numbers, long names) at the phone's 390 px width, and fails if any text is cut off ("...") or sits off screen. It checks itself with a planted too-long line. Fix by shortening the text or letting it wrap, never by shrinking the font.

## Every screen size

One list holds every size Sol is checked on: `game/tests/devices.json` (in dp): phones from 360 x 640 to 480 x 1040, foldables (cover 280 x 653, inner 673 x 841, 884 x 1104, 802 x 802), tablets from 600 x 960 to 1600 x 900 both ways up, phones held sideways, and split-screen or free windows. Each entry has a `group`: `phone`, `fold`, `tablet`, `land`, `split` or `desktop` (the Windows build, in window pixels; see Desktop below). Add a size there and both tools below pick it up.

Preview all sizes with one command (needs `xvfb-run` and Pillow):
```
tools/shots.sh --devices /tmp/sol-devices                 # every size: about 5 min each, two at once
tools/shots.sh --devices /tmp/sol-devices --only phone,tablet
tools/shots.sh --devices /tmp/sol-devices --only fold-inner --dp-scale 2.625
```
It writes every screen per device (`<dir>/<device>/*.png`) and one contact sheet of the key screens per device (`<dir>/sheets/<device>.png`). Look over the sheets after any layout change. `--dp-scale k` renders each device at k pixels per dp (sharp, like a real phone); the default 1 renders at the dp size. `--jobs N` sets how many render at once (default 2; on a busy machine more at once catches screens mid-slide). All 22 sizes take about an hour, so use `--only` while working. Plain `tools/shots.sh <dir>` is unchanged (390 x 844).

The device test, `tests/devices_test.gd`, runs in check_all (lane `e`) and CI:
```
$G --headless --path . -s res://tests/devices_test.gd
$G --headless --path . -s res://tests/devices_test.gd -- --only=phone,fold-inner --dp-scale=2.625
$G --headless --path . -s res://tests/devices_test.gd -- --only=phone,fold --text=1.3
```
`--text=` sets Settings > Text size for the whole run (1.15 Large, 1.3 Extra). Lane `a` also runs phones and folds at 1.3 (in check_all a `+` joins two args, as `devices_test:--only=phone,fold+--text=1.3`).
For every size it opens each tab, five pushed pages and a trade sheet in a rich late game and checks: the size class, rail, columns and detail pane fit the window (two panes never under 480 high, columns at least 280 wide, no rail on an upright compact phone); nothing sits off the page area or under the rail; no text is cut off; no button is under 48 units; the page area and tab bar sit inside the safe area; every tab is on screen. Then the size-class edges (599/600, 839/840, 1199/1200 dp, with room for hysteresis) and a resize sequence (upright, sideways, split, unfolded, back) that must keep the open page, its scroll position and an open sheet. It checks itself with a planted small button, an off-screen button and a cut-off line.

A problem on any size fails the suite (`STRICT_ALL = true` at the top of the test, since the all-screens work). The fold cover is checked at 328 units here and at its real 320 with `--dp-scale=2.625`; check both after changing a narrow layout. Safe-area checks only bite when insets are set (they are zero off a phone).

Rule R14 (`tools/check_rules.py`): page code must not read `Kit.landscape` for layout (use `Kit.wide`, `Kit.cols`, `AdaptiveCols` or `Kit.rail`) or set a content width over 400 as a number (use `Kit.column_width()` or `Kit.sheet_width()`; mark a real exception `# width-ok`). It fails (`R14_FAIL = True`). The desktop layout may set wider fixed widths: in `desktop_*.gd` files, inside an `if Kit.desktop:` block (or `elif Kit.desktop ...:`, never with `not` or `or`), or on a line marked `# desktop-ok`. `Kit.landscape` is never excused.

## Desktop (the Windows build)

The Windows build is the same project with one switch, `Kit.desktop` (the export's custom feature `desktop`, or the user arg `--desktop` after `--`). Tests and renders pass `--desktop`; never test the platform (test runs on Linux are PCs too). With the switch off, every phone check and picture must stay exactly as it was.

Sizes: the `desktop` group in `game/tests/devices.json`, in window pixels (not dp): 1024 x 640 (the smallest window), 1280 x 800, 1366 x 768, 1440 x 900, 1920 x 1080, 2560 x 1440 at `scale` 1.35, and 3840 x 2160 at `scale` 2. A size's `scale` is the UI scale the game picks for that screen at 100% Windows scaling (`DeskWindow.scale_for_screen`: the screen over 1920 x 1080, to the nearest 5%), so 2560 x 1440 lays out as 1896 x 1067 units and 3840 x 2160 as 1920 x 1080; desktop_test checks every entry against it. The test sets `Kit.ui_scale` to the scale; renders pass `--ui-scale=<scale>` (the desktop build reads only that, never `--dp-scale`). `devices_test` leaves this group out.

The desktop test, `tests/desktop_test.gd`, runs in check_all and CI (lane `e`, after the device test, about 2 min):
```
$G --headless --path . -s res://tests/desktop_test.gd -- --desktop
$G --headless --path . -s res://tests/desktop_test.gd -- --desktop --only=desk-1024,desk-4k
```
Without `--desktop` it fails at once. At every desktop size, in a rich late game, it opens every section from the sidebar (clicking it like a mouse) and five pushed pages, a trade sheet and an alert, and checks:
- the sidebar and the status bar (along the top or bottom edge) are there; the phone tab bar, rail and the floating back pill are not;
- every sidebar item opens a section, the five tabs among them;
- nothing sits off the page area or the window, no text is cut off, nothing clickable is under 28 units (the phone minimum stays 48);
- pop-ups are centred cards, never attached to the bottom;
- each of Profile's views (Overview, Achievements, Rivals, Records, Stats, Rebirth) passes the same audit.

Then once: every button and row (up to 30 per screen, in every tab, the sidebar and a company page, at 1440 x 900) has a hover state; Esc goes back from a pushed page and closes a pop-up (only the pop-up); number keys 1 to 5 switch sections (1 is Earn) and do nothing under a pop-up; the mouse wheel scrolls a list down and back up; a resize from 1920 x 1080 to 1024 x 640 and back keeps the open page and its scroll; the window can't shrink below 1024 x 640 (only with a display: headless runs skip it); and "not a mobile port": at 1920 x 1080 the bulk of each tab (its text, buttons and drawn art, without the outermost 10% of left and right edges, so one wide line can't stretch it) spans at least 60% of the window width (`PORT_SPAN`, `PORT_TRIM`). One phone column in the middle never does; two real columns do, even when one is much longer.

Also once: Space taps the tower once per press (a held key and its release pay nothing; after a click on a panel button Space still taps the tower); a tooltip number is the number paid (Level up's price and the per tap it promises, the status bar's level price and income; Game stands still during the click, so the cash moves by exactly the price); Business's Next buy is `Game.bulk_cost(id, 1)` or `Game.expansion_cost(id)` and the row's right-click Buy 1 unit or Expand charges exactly that; the click that wakes the PC from away presses nothing (a sidebar item, Level up, the mouse's back button); the status bar's Achievements and Rebirth open Profile's views; Bank opens over the whole section area and a page opened from it stays there; `ContextMenu` closes on Esc and stays on screen; `Kit.set_default` gives Enter its button; a table takes number ids and hides and shows a column; from 1920 to 1024 every page shrinks with the window.

Review 1's rules, at 1920 and 2560: every section's title and content start at the sidebar plus `Kit.DESK_GUTTER`, its content is at most `Kit.DESK_CONTENT_MAX` wide and nothing reaches past it (`ONE_EDGE_STRICT`: warns until every page drops its own centring, then fails); no text under 12 px on any section, the sidebar or the status bar (`TEXT_FLOOR_STRICT`, on). Both detectors are proved first on planted text (a 10 px label; `UI.label(t, 9)` comes out at 12). With a company in the inspector beside Settings, the section keeps its edge and the inspector page starts 16 in. The status bar holds still: Income starts at the same x for £12.34, £256K and £4.57Qa of cash. The rebirth map's names keep clear of nodes and the map's edge at six sizes, six zooms and three pans (skipped until the map has its label API: `label_rects`, `label_clearance()`, `LABEL_INSET`, `LABEL_CLEAR`).

Review 2, once: the automatic UI scale (`DeskWindow.scale_for_screen`: 2560 x 1440 at 100% is 1.35 (the nearest 5%), 3840 x 2160 is 2, a larger DPI scale wins); `UI.dur` gives 0s, 5s, 59s, 1m, 2m, 1h, 1h, 1h 1m, 3h 59m, 1d, 1d 2h for 0 to 93600 s, and Game's waits, Away time hours and `Game.clock` follow it on a computer (phones keep "2h 05m" and "1:59", checked in smoke_test); Rivals shows the rivals near you with your row and Show all lists every one; an empty progress track (`UI.track()`) is at least 3:1 on PANEL; What's new on a computer has no widget line and a gap between notes, and the guide and the first next step say "Click the tower or press Space". Two warn-mode checks for pages other fixers own: a scan of every visible label and button on each section, Invest tab, Profile view and 14 pushed pages at 1440 for old duration shapes ("N h", "6.5 h", "N d", "N min", "2h 05m", "2.5 d", "~N days", "17:45 left", "in 0:45") and plural slips ("1 miners", "Food trucks units", "1 Car dealer units"), printing each hit with its page (`DUR_STRICT`); and at 1366 x 768 with the inspector open (the first rebirth over Profile with an update offered, casino stats, a company, a coin, a collection) no text, button or card passes the inspector's line (less `EDGE_GAP`) or the window's right edge, measured unclipped so a table cut off by its scroll still counts (`EDGE_1366_STRICT`). Both are proved on planted cases first (these always fail).

`tools/shots.sh --desktop` opens Profile's views (Achievements, Rivals, Records, Stats, Rebirth) hosted full width as a player sees them, seeds a week of net worth history ending at today's figure, and tells Game the player is there before each shot, so the away veil never covers one.

How it finds the shell (the constants at the top of the test): the sidebar is `main.sidebar` (or `_sidebar`, or a node named `Sidebar`), its items are its `buttons`, `_buttons` or `_btns` (an Array in order, or a Dictionary of section index to button; else every button in it); the status bar is `main.topbar` (or `status_bar`, or a node named `TopBar` or `StatusBar`). Keys go in as real key events through `root.push_input`, so main can handle Esc and the number keys in `_unhandled_key_input`. Hover: the test moves the mouse onto the button with a real mouse event (Godot then fires `mouse_entered`) and passes it when anything about its paint changes: its own hover style or hover text colour, or the colour, modulate, scale, visibility or child count of anything inside it. A button that animates by itself, or one that something on top keeps the mouse from, is not judged (counted as such).

`DESK_STRICT = true` at the top of the test: the checks on the game's desktop layout fail the suite (false turns them into warnings, `WARN`, counted at the end, for a page in the middle of a redesign). The self-checks always fail the suite: a planted 20 unit button, an off-screen button, a button with no hover (and two with one), a bottom sheet and an off-centre card, and a single 400 unit column at 1920 (even under one full-width line) must all be caught, and two columns (even a short one beside a long one) must pass.

Pictures of the desktop layout (needs `xvfb-run` and Pillow):
```
tools/shots.sh --desktop /tmp/sol-desktop                 # 1440 x 900 and 1920 x 1080, about 5 min
tools/shots.sh --devices /tmp/sol-desktop --only desktop  # all seven sizes
```
Both render every screen with `--desktop --ui-scale=<scale>` at the exact window size (`<dir>/<size>/*.png`) and one contact sheet per size (`<dir>/sheets/`). The same script plays both builds: on a computer Goals, Casino (once open) and Settings open as sections, pushed pages open in the inspector beside the section, and a goal card from the set-up is let go before each page shot (all but 16_confetti), so each of the 94 file names shows the same screen on both. The phone path is unchanged. A bare `tools/shots.sh --devices` renders the phone sizes only, as before. README pictures of the desktop build: `python3 tools/frame_shots.py --desktop /tmp/sol-desktop/desk-1920` puts each screen in its list (`DESKTOP`) in a plain dark monitor (slim bezel, short stand, no brand) and writes `docs/screenshots/readme/desktop_*.png`; add `--out <dir>` for a trial run.

Rule R15 (`tools/check_rules.py`): the Windows save folder never changes, or every PC install loses its save (the desktop twin of R6). The folder is `%APPDATA%\Sol`: `config/custom_user_dir_name="Sol"` with `config/use_custom_user_dir.desktop=true` in `game/project.godot` (only the desktop build uses it; the phone keeps its own folder). `custom_user_dir_name` and any feature override of it must stay `Sol`; once `export_presets.cfg` has a Windows preset, both lines must be there. Before that, the folder follows `config/name`, which must then stay `Sol`. The expected name is `R15_DIR` in the script. Test runs set their own folder in an untracked `override.cfg`, which the rule never reads. Rule R8 refuses any `.exe` or `.pck` in git: CI builds and publishes `Sol.exe`.

### The updater, both builds

`tests/updater_test.gd` checks the in-game updater offline (no network), in check_all lane `e`, twice:
```
$G --headless --path . -s res://tests/updater_test.gd               # phone
$G --headless --path . -s res://tests/updater_test.gd -- --desktop  # PC
```
The phone asks a release for `Sol.apk` and the PC for `Sol.exe`; a release with only `Sol.apk` is not an update on the PC; the words on each state; and on the PC the download is checked against its sha256 and size, renamed from `.part` only when it matches, deleted when it doesn't, and `update.apk` is never written. The phone's background download waits, checked, says so once (`update_ready`) and never opens the installer by itself. The PC's in-place update can only really run on Windows, so the test drives it through the updater's seams (`_self_ok`, `exe_path_override`, `spawn_fn`, `quit_fn`): the helper script's text (every path a quoted PowerShell literal with quotes doubled, the wait for this process with a 60 s limit, the old `Sol.exe` stepping aside and `Sol.exe.new` moved in, the old exe put back and started if the move fails, an odd-named old exe such as `Sol 1.4.165.exe` deleted, the restart only on Restart, the self-delete, Windows line ends); the SHA-256 checked again inside the helper just before the swap (a missing or odd hash swaps nothing); a checked background download waiting as `Sol.exe.new` with the chip saying "Update ready · Restart"; Update automatically off; closing Sol never swapping anything; a checked `Sol.exe.new` kept at start; Restart with a file that no longer matches its hash deleting it; Restart writing the helper (UTF-8 mark first) in the save folder with the hash, then quitting; a click mid-download; the phone's own Update automatically switch and the mobile data wait; the `--smoke-*` flags working only where `GITHUB_ACTIONS=true`; the Licences page (every text in `licences.gd` matches its file in `game/assets`, the engine's parts are listed, a tap shows a text); a helper that can't start falling back to Downloads or the release page with nothing left beside the game; a failed background download waiting for the next check, and no more than two background tries of one release. `desktop_test` adds the top bar's update chip at 1024 x 640 with the FPS counter on (inside the bar, clear of the next step, the right tooltip, a click restarts through the seams) and Settings > Update automatically. Until the Windows preset exists it skips an updater without the desktop path; after that a missing path fails.

### Fast clicking, both builds

`tests/fastclick_test.gd` plays an auto clicker on the Earn tower, about 1,000 clicks a second for 4 seconds, as real input (touches on the phone; mouse clicks and Space on the PC), in check_all lane `e`, twice:
```
$G --headless --path . -s res://tests/fastclick_test.gd               # phone
$G --headless --path . -s res://tests/fastclick_test.gd -- --desktop  # PC
```
It checks: frames stay inside a loose budget; every click counts towards the combo; the paid taps are what 7 a second allows and add up to the cash gained; the tower card is redrawn at most 12 times a second (it was redrawn on every click); "+£" numbers at most one per 120 ms and 8 at once, sounds one per 70 ms, tweens and sparks bounded; the card's nodes, the orphans and the tree come back afterwards; the cash figure (Earn's on the phone, the status bar's on the PC) never runs backwards or ahead of the cash, holds still on its line (and Income beside it on the PC), and equals the cash once idle.

### The Windows build on CI

The `smoke_windows` CI job (`.github/workflows/android.yml`, on `windows-latest`) runs the exported `Sol.exe` headless with `-- --smoke-exit` and checks that `%APPDATA%\Sol\smoke.txt` says `SMOKE OK`: the real Windows build starts, loads, writes its save folder where R15 says, and quits. A second step (`windows_smoke.ps1 -SelfUpdate`) proves the in-place update on real Windows, in a folder with a space in its name: `Sol.exe` is copied as `Sol 1.0.0.exe` beside a planted `Sol.exe.new`, then run headless with `-- --smoke-selfupdate`, the Restart click (the file's SHA-256 is checked, the helper in `%APPDATA%\Sol` checks it again and swaps, then the new `Sol.exe` starts with `--smoke-relaunched` and writes `%APPDATA%\Sol\relaunched.txt` with its path). A second run starts from a copy already named `Sol.exe` (the everyday case: the old one steps aside as `Sol.exe.old`). The planted file carries a fixed date, and each time `Sol.exe` must be there with that date and SHA-256, and `Sol 1.0.0.exe`, `Sol.exe.new`, `Sol.exe.old` and the helper gone. The `--smoke-*` flags only work where `GITHUB_ACTIONS=true` (GitHub's runners set it), so a player's copy ignores them. It can't run locally on Linux; read the job's log when it fails.

### The Camera's mini-games (1.7)

`tests/minigames_test.gd` (lane `d`, touch on) plays each of the six recording mini-games (`scripts/pc/minigames/`) on its own clock (`MiniGame.advance()`, so a 30 s round takes well under a second) with bots that tap and drag through real input with a few pixels of wobble. For each game: a perfect bot scores 95 or more; doing nothing, holding a finger still, tapping all the time and parking a control half way score 20 or less; a so-so bot (late and a little off, in real seconds) lands in the middle and scores at least 5 more with Calm on; a good bot (about 0.2 s late, a slightly unsteady hand, taps up to 0.1 s off) averages 70 to 95 over four rounds on the test phone and a 320 x 568 phone's window; `finished` fires once with the score; no round runs past 45 s. It also checks the picker never repeats a game, the bonus, Space on a computer, and that every control fits and is at least 48 units on six sizes from 320 x 520 to a computer window. Pictures of each game mid-play (and the 3-2-1 and a result card):

```
xvfb-run -a $G --path game --resolution 390x844 -s res://tests/minigames_test.gd -- --shots=/tmp/mg
xvfb-run -a $G --path game --resolution 1440x900 -s res://tests/minigames_test.gd -- --shots=/tmp/mg --desktop
```

## One command

`SHOT_LAND=1 tools/shots.sh <dir>` renders every screen in landscape (844 x 390). `fit_test -- land` and `landscape_test` check every screen sideways (both run in check_all and CI); `casino12_test`, `scroll_test` and `smoke_test` include landscape and live-rotation checks.

`tools/check_all.sh` runs the rules and every suite (26 suites, 34 runs: `fit_test` runs upright and sideways, `devices_test` also at Extra text size (lane `a`), `updater_test`, `fastclick_test`, `care_test`, `leak_test`, `pc_test` and `pc_videos_test` as the phone and the PC, and the pacing robot's seeded week, `pacing_sim -- check`, in lane `b`) in 5 parallel lanes, each in its own copy of the game and user folder, about 5 minutes. Rule R11 reads the lanes from this script: every suite in them must exist and every `tests/*_test.gd` must be in one. A copy of Godot found on disk or downloaded must match the official 4.4.1 build's hash; `G=...` is used as given. Lane `e` is the device test, the desktop test (`desktop_test:--desktop`), the desktop casino test (`casino_desk_test:--desktop`), the updater test, the fast clicking test and the casino art test (`casino_decor_test`). A suite also fails when its log holds an engine error a script can't see: a lambda whose nodes were freed ("Lambda capture ... was freed"), `get_meta` with no default, a node used outside the tree, a font size of 0. A full pass is remembered by the tested files' tree id, so `tools/release.sh` skips the local run for exactly those files. `--quick` runs rules, smoke and the touch test. `tools/shots.sh` renders the screenshots. `tools/release.sh` checks, pushes and waits for the build.

## The checks

| Check | Command (from `game/` unless noted) | What it covers | Time |
|---|---|---|---|
| Rules | `python3 tools/check_rules.py` (repo root) | R1 to R15 and R18 to R20 in CLAUDE.md (R16: `check_history.py`, R17: `check_release.py`) | 5 s |
| Smoke | `$G --headless --path . -s res://tests/smoke_test.gd` | Every system, every page builds, saves, migrations, exploits, update flow, storage limits; the logo (`_logo_checks`: the Windows icon's six sizes and its 16 px master, the boot splash, `SunMark`); PriceChip (`_price_chips`: one look, a pick you can't pay is a wait, at most one fill per screen, Head office and a company page) | 15 s |
| Stress | `$G --headless --path . -s res://tests/stress_test.gd` | Spam buying, odd input, clock going backwards, a year away, huge numbers | 10 s |
| Touch | see below | Scrolling over buttons, wobbly taps, chart drags, sheets, the trade slider, typing an amount, the Lock sheet; a fast double tap on Back goes back once (the second tap never opens the tab sliding in under it), and a page pushed and popped within a frame or two leaves nothing behind | 20 s |
| Market | `market_test.gd -- 20` | 20 simulated days of prices: drift, news, fair value, dips and price alerts (following "over" and "under" alerts gains nothing), Bitcoin leading in the same minute only; 1.7 step 3: a mood bot (400 days a seed, 15-minute steps) holding coins only in each mood, with the real Buy and Sell, must not beat holding always; the halving and the moods can't be moved with the clock or a restored backup; what the Coin Wallet and Miner show is what is used; v29 saves migrate | 70 s |
| Fit | `fit_test.gd` (and `-- land`) | Every screen and pop-up at 390 px (and 844 x 390): nothing cut off or under 13 px | 40 s |
| Landscape | `landscape_test.gd` | Every screen sideways, live rotation | 20 s |
| Devices | `devices_test.gd` | Every phone, fold, tablet and split size in `tests/devices.json`: tabs, key pages and a sheet; size classes, breakpoints, a resize sequence | 70 s |
| Updater | `updater_test.gd` (and `-- --desktop`) | Which file each build downloads, the update words, the download check (sha256, size, rename, never update.apk), background downloads, the PC's in-place helper script and its hash check, no swap on quit, Restart, the kept download, Update automatically (both builds), the CI-only flags, the fallbacks, and the Licences page | 5 s |
| Desktop | `desktop_test.gd -- --desktop` | The Windows layout at every desktop size: sidebar, status bar, 28 unit clicks, hover, Esc and number keys, wheel, centred pop-ups, resize, not a mobile port; Profile's views; the horizon band (`_horizon_band`: Goals, Stats, Settings and Profile have it, a 40 title and the game done line, no band on a page hosted in Profile, no empty half at 1920 x 1080); Settings' tabs and panels (Sound beside Casino, whose switch is the casino's mute); Space taps, tooltip numbers paid, the waking click, the shell's APIs; one content edge and width, the 12 px text floor; auto scale, `UI.dur`, track contrast, phone words; duration and plural scan and the 1366 right edge (warn) | 3 min |
| Leaks | `leak_test.gd` (and `-- --desktop`) | Opens and closes every tab or section, every company, every pushed page, the casino locked and open, My PC and its apps (desktop, App Installer, My Computer, Stocks, Coin Wallet, Crypto Miner), a sheet, an alert and a picker, three times; the orphan and node counts stay flat over rounds 2 and 3 (each step that changes them prints its name) | 3 min |
| The PC (1.7) | `pc_test.gd` (lane `c` with touch, and `-- --desktop` in lane `e`) | Helios OS: the start-up screen shows once a session, is under 2 s and a tap skips it (in its first 0.35 s it only skips; later the tap also opens the icon under it); the desktop's icons; Start lists the installed apps and closes like a pop-up; App Installer buys, shows the bar, says Installed and the icon lands on the desktop; Coming soon; My Computer picks a part and buys a level; Speed Test reads the speed; buttons 48 (phone) or 28 (PC) and inside the page. Phone: an app opens as its own page, close goes back. PC: windows side by side, drag by the title bar, focus on click, minimise and the taskbar, Esc closes the front window then the desktop, Stocks hosting the Shares page in a window; `_desk_windows2`: a new window right of the icons, eight windows with no two corners within 20 px, taskbar buttons shrinking to fit, a covered window sleeping and waking, a smaller game window keeping every window and close button on the desktop and a bigger one giving the sizes back, Space only for the front window's game and never while typing, a toast above the taskbar, Esc with every window minimised leaving My PC (pushed and as the section). App Installer says what blocks an app and its icon shows a download. Every API name the shell calls must exist. The wiring (`_wiring`, both builds): Earn's Buy a PC card shows the real price and its chip buys the PC and turns it on (a phone has a My PC glyph from the first company: before the PC it opens the buy screen); `main.open_pc` opens App Installer at an app that isn't installed (a computer: a full-size window on the My PC section), and a share's Buy without Stocks goes there too; Stocks and Coin Wallet host Shares and Crypto (a phone: no tabs, no big title, no top gap or tab-bar room, 48 unit buttons; a row opens its page over the app, Buy opens the trade sheet, lock and convert open, Back returns to the app; a computer: the window is wide enough and details open in the inspector); Crypto Miner shows `mine_hashrate`, `mine_power_cost_h` and `mine_net_h` as paid, a block moves its counter, Auto-sell switches and the pay follows, Change lists the coins, Upgrade parts opens My Computer, a capped Miner says why; the Invest tab's Shares card says Open in My PC and opens Stocks, its My PC row the desktop (a computer: Invest opens My PC or Property); the old-miner refund shows once (a phone: in the away card, among its notes with "Videos £X" or alone; a computer: on Earn's card) and Got it marks it seen; a reset PC shows the buy screen and its Buy turns it on. `_double_taps` (both builds): a double tap 80 and 200 ms apart (wobble on a phone) on Speed Test's upgrade, My Computer's Buy and App Installer's Buy acts once, and on a coin's Buy or Sell opens the trade sheet and trades nothing when the second tap lands on its button (a tap after the guard trades); a try whose taps landed past the guard is tried again. `devices_test` lays out the PC's desktop and six app pages (Stocks, Coin Wallet and Crypto Miner too) and Earn with its Buy a PC card, the refund note and the away card on every size (the card steps aside rather than squeeze the tower, and every size still has a way to buy a PC; the refund is in the away card, which always has room, except a split window under 520 tall, where it waits), `fit_test` and `landscape_test` the three money apps, `desktop_test` them as windows at every size, the keys (4 My PC, 9 Stats, every key once) and the charts in the hosted market pages; `scroll_test` drags and taps a share row inside Stocks and taps a capped graphics card in My Computer. `SHOT_ONLY=pc` makes `tests/screenshot.gd` render just the PC's screens (80 to 87: the money apps, a share over Stocks, the refund note, the Invest card, Buy a PC and the buy screen) | 60 s |
| The video apps (1.7) | `pc_videos_test.gd` (lane `d` with touch, and `-- --desktop` in lane `e`) | Camera, Video Editor, VidTube and Mail on the phone and the PC. Every number shown is the game's: storage, Quick record and its score, what a score records at, what an edit gives, the edit's timeline and time left, the upload preview against what the upload fixes (views and pay a 1,000, a viral hit divided out), the upload bar, a video's views and curve, sponsor pay and time left, Stats' two video cells. Real taps (with wobble on a phone) on a topic, Record, Edit, Delete and its confirm, a title, a thumbnail, Upload, Accept, Decline. A take (Calm on, the webcam three levels up, the skill at 10, so shown numbers differ from raw scores) plays a different mini-game each round and records the rounded average; leaving in the first 3-2-1 records nothing and the next take plays that same game, leaving mid-round keeps the take with the missed round at 0; held sideways the take covers the window and Back still leaves. The channel's pay line, awards and merch at 0 and 250K subscribers. Buttons 48 (phone) or 28 (PC) and inside the window, scrolled through. `_double_taps`: Quick record, Edit, Upload and Accept tapped twice 80 and 200 ms apart act once | 40 s |
| Upkeep | `care_test.gd` (and `-- --desktop`) | The log's start-up time, "last seen alive" heartbeat and user folder names taken out of problem reports; a backup file over 5 MB refused; Reset starts the guide; Licences; "1 round"; buying a unit plays the buy sound | 15 s |
| Fast clicking | `fastclick_test.gd` (and `-- --desktop`) | 1,000 clicks a second on the tower: frame budget, capped effects, no leaks, the 7 a second cap paid exactly, the cash figure glides and lands on the cash | 15 s |
| Desktop casino | `casino_desk_test.gd -- --desktop` | The lobby as a games library, every game over the lobby with its rail, keys (Space plays once, Up raises the bet, Esc back to the lobby), the same money as clicks; no return figure on any card, rail or Rules sheet; every game's rail waits while a round plays; one Rebet on roulette | 60 s |
| Casino | `casino_test.gd`, `forge_test.gd` | Game maths: payback over many rounds, jackpot, caps | 30 s |
| Casino UI (touch) | `tables_ui_test.gd`, `slots_ui_test.gd`, `forge_ui_test.gd`, `casino12_test.gd` | Every game's buttons by touch, the shared layout, fast double taps on every one-shot button (one round, one charge) | 60 s |
| Bank UI (touch) | `bank_ui_test.gd` | Savings, loans, fixed terms and the Auto deposit switch by touch; with it on, the cash stays still with the bank icon while savings grow live | 15 s |
| Pacing | see BALANCE.md (`SIM_REBIRTH=rate` for rebirths) | Days to each milestone | 5 min |
| Pacing check | `pacing_sim.gd -- check` (lane `b`) | One seeded week: first company, £1M, £10M and the week's net worth inside wide ranges (`CHECK_RANGES`), so a change that makes the game several times faster or slower fails | 10 s |
| Rebirth | `rebirth_test.gd` (lane `b`) | The rebirth tree: prices, what a rebirth keeps and resets, the tree screen | 10 s |
| Screenshots | see below | How every page looks | 1 min |

Touch test (the phone has a touchscreen, so this must run as one):
```
printf '[input_devices]\n\npointing/emulate_touch_from_mouse=true\n' > override.cfg
$G --headless --path . -s res://tests/scroll_test.gd
rm override.cfg
```

Market fairness (8 seconds; CI runs it):
```
$G --headless --path . -s res://tests/market_test.gd -- 20
```

Screenshots of a mid-game save, every tab, sheets and popups:
```
xvfb-run -a -s "-screen 0 1280x1024x24" $G --path . --rendering-driver opengl3 \
  --resolution 390x844 -s res://tests/screenshot.gd -- /some/output/folder
```
Rebirth: shots 33 (tree) and 34 (a node). Trade pop-ups are shots 09e (sell), 09f (convert), 09g (buy) and 09h (lock); 31 shows the miner rack.
README pictures live in `docs/screenshots/readme/`. Render the screens at twice the size (`SHOT_SCALE=2 tools/shots.sh <dir>`, and with `SHOT_LAND=1` for sideways), then run `python3 tools/frame_shots.py <upright dir> <sideways dir>`: it puts each one in a plain phone frame with a shadow and builds `hero.png`. The list of screens is at the top of that script. Do this when one of those screens changes.

Lines saying `Identifier not found: Game` at the start are harmless (scripts compiling before the autoloads load).

## Writing tests

- Tests are `SceneTree` scripts. Get the game with `root.get_node("Game")`, the UI kit with `root.get_node("Kit")`.
- Load pages with `load("res://scripts/x.gd").new()`, not by class name (avoids early-compile errors).
- Control time with `game.sim_time` (set it back to `-1.0` when done).
- Give every test a watchdog: `create_timer(N).timeout.connect(func(): quit(1))`.
- Taps must be real input events with a few pixels of wobble (`_wobble_tap` in `scroll_test.gd`). Calling a handler directly skips the bugs that matter on a phone.
- The navigation ignores a second page opened within 450 ms (spam guard). Wait 0.6 s between pushes in tests.
- Big cash in a test makes "rival passed" toasts appear. Set `game.counters["rivals"] = 10` first if that gets in the way.
- Casino UI suites set `CasinoGame.test_seed` (and `seed()`) at start, so every game deals the same rounds each run. `-- --seed=N` tries another deal; fix any check that fails on some seed.
- Never assert on the wall clock. Time animations on the game's clock (sum `root.get_process_delta_time()`), poll for a state with a generous deadline instead of a fixed sleep, and scale speed budgets by a CPU loop timed before and after (`_calib_ms()` in `stress_test.gd`).
- If a check calls a handler from code to keep its timing tight, keep one real tap on that button too, so a covered or unwired button still fails.
- Name throwaway scripts `_dbg_something.gd` (or `_agent`, `_bench`, `_touch`, `_stress`, `_ld`, `_mk` first) and delete them. Rule R8 fails if one is committed.
- A wall-clock limit (frame times, a toast's seconds, a suite's watchdog) must leave room for a busy machine: five lanes run at once, often beside other helpers. Loosen a limit that flakes; never loosen what the game does.

## Play-testing with agents

Agent play-testers found real bugs every time. Personas that worked:
- Confused beginner (reads nothing, taps everything, presses back a lot)
- Button spammer (taps 50 times a second, hammers back, switches tabs mid-animation)
- Exploit hunter (tries to make money from markets, deals, backups, the clock)
- Once-a-day player (two short sessions a day, gaps of days)
- Completionist (plays a lot for 80 days, wants 100%)
- Small phone and Reduce motion
- Design reviewers (screenshot every page, judge against DESIGN.md)

Point them at the working branch (agent worktrees start from `main`), tell them to report only, and fix what they confirm.

- `casino12_test` checks the shared casino layout on every game (main button ends above the nav), with and without phone insets, and that no game, rules sheet or the lobby shows a return figure (the owner keeps them off screen; `Data.CASINO_RETURN` stays for the maths tests). The casino UI tests pin the window to 390 x 844.
- `fit_test` also fails any text under 13 px.
- `smoke_test` save files (`_savefiles`): two failed writes keep main and `.bak` (a folder at the `.tmp` path makes every write fail), a damaged main loads `.bak` and is kept as `save.corrupt.json`, both damaged give a new game and the player's code still restores, a newer-version file is never loaded or overwritten, unknown ids and wrong-shape records (fixtures `save_unknown_ids.json`, `save_bad_shapes.json`) load and play on, a reset keeps `save.pre_reset.json`, a rebirth keeps every `REBIRTH_KEEP` field, and a code from before a wheel spin or golden sun is refused.
- `smoke_test` 1.3 checks: a 1.2 (v19) backup code restores with every unit Standard, twists Normal (saved as "auto") and no jobs; income is 1.2's x (1 + `WELL_KEPT`); cash, worth, invested, sell value, stages and managers unchanged; base income ignores the bonus; float model counts; model prices; wear by model mix and the away cap; service cost and restore; only companies serviced before are flagged (managers never service); Normal = 1.0; timed twists and the 12 h lock; Gadgets restock; night shift; contracts never pay early, pay once, at the price fixed when taken.
- Pacing personas: `SIM_IGNORE=1`, `SIM_MODEL=0|2`, `SIM_TWIST=1`, `SIM_AUTODEP=1` (Auto deposit on), `SIM_SMART=1` (presses Spend smart with every kind on and All; `SIM_SMART_FRAC`, `SIM_SMART_ONLY=biz,bank`) (see BALANCE).
- Visit patterns: `SIM_CHASE=N` (1-minute boost-chasing visits every N minutes), `SIM_SESS` (custom visit list), `SIM_PARTS=1` (where the money came from). The smoke test covers the calendar, monthly goals, next step, Away time, visit notes, backup-code trade guard, jackpot minimum bet, dividend price and rebirth fixes, and the 1.7 PC (`_pc17`: prices paid, downloads on paid time, gating reasons, parts, heat, power, Auto-sell, rebirth; `_pc_old_saves`: a 1.6 save with miners, shares, coins and locks, refunded once) and videos (`_videos17`: the app chain, score checks, webcam, storage and memory as their text says, Quick record maths, edits and uploads on paid time only (clock forward, a week away, a restored backup), views on the curve, pay = views x pay per 1,000, sponsors and merch paid as shown, the seeded viral roll after a restore, the day's soft limit with the clock set back, medals as extras, save and load, the v28 migration, rebirth keeps, and the backup guard after a recording). The stress test also runs a channel past the subscriber ceiling with 300 uploads in one day and a year of views (`_videos_huge`: the list never passes `VID_KEEP`). The robot's `SIM_VIDEOS=1` is the keen creator, with `SIM_VID_QUICK=0` one video a visit (BALANCE.md, 1.7 step 2); the check week checks the robot's video calls are Game's own (`record_video`, `quick_record`, `edit_video`, `upload_video`, `accept_sponsor`). Most smoke checks start with `_new_game(game)`, which gives the PC and its money apps.

## History check (R16)

`python3 tools/check_history.py` checks the commits themselves, not only the files: each author and committer email must be a no-reply one, and no commit message or added line may hold a private word (from the untracked `.git/sol-private.txt`), an email address, a phone number or a key, token or password; no key file (`.keystore`, `.jks`, `.p12`, `.pem`, `.key`, `.env`) or build may ever be added, and no branch or tag name may hold a private word, an email or a phone number (the pre-push hook passes the names being pushed; otherwise every local and remote name is checked). The checker files spell out key patterns, so only the key rules skip them. With no argument it checks commits not yet on a remote; `A..B` checks a range; `--all` the whole history. The pre-commit and pre-push hooks run it (install both, see CLAUDE.md), and CI runs `--all` in the rules job with the word list from the repo Secret `SOL_PRIVATE_WORDS` (without the Secret the job fails). R12, R13, R16 and R17 share their patterns (`private_words.py`): the same whole-word rule (letters and digits join a word, anything else ends it), UK and international phone numbers. A pushed commit stays public even after a later one removes it, so fix a problem before pushing, never after.

## The private word list

The words (names, emails, business) never go in the repo. `tools/private_words.py` reads them from the `SOL_PRIVATE_WORDS` environment variable (the repo Secret in CI, the cloud environment in a session) and from `.git/sol-private.txt`. The hooks and the release job set `SOL_REQUIRE_WORDS=1`: with no list they stop instead of passing. `tools/session_setup.sh` runs at the start of every Claude Code session (`.claude/settings.json`): it installs both hooks, makes sure commits use a no-reply email, and warns if the list is missing.

## Release check (R17)

`python3 tools/check_release.py out/Sol.apk out/Sol.exe notes.md` looks inside the finished files for a private word, an email, a phone number or a key. It reads every file in the APK, the APK Signing Block (the signature and its certificate, outside the zip's files), the whole of Sol.exe (it carries the game data) and the notes, each as 8-bit text and as UTF-16 text (Windows keeps the exe's file details in UTF-16). It can't read compressed data: the game scripts are packed as compressed tokens (`script_export_mode=2`), but their source is what R13 and R16 check. The publish job runs it before anything goes out. The Godot engine holds its own credits and licence emails; those are listed in `tools/release_allow.txt` as hashes (so the list names nobody). A new hit stops the release: read it with `--show-new`, and add its hash only if it is engine or licence text.
