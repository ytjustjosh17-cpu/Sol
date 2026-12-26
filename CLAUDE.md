# Sol: rules for working on this project

Sol is a small idle tycoon game for Android and Windows (one Godot 4.4.1 project, two builds: `Sol.apk` and `Sol.exe`), released by GitHub Actions. The PC version has its own desktop design behind `Kit.desktop` (docs/LAYOUT.md, Desktop); the phone version must never change because of it.
Read this file first, then the doc for the area you touch:

- [docs/DESIGN.md](docs/DESIGN.md): look, colours, type, motion, wording, patterns to avoid
- [docs/BALANCE.md](docs/BALANCE.md): economy, pace targets, the pacing robot
- [docs/TESTING.md](docs/TESTING.md): every test and how to run it
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): where things live and how they connect
- [docs/LAYOUT.md](docs/LAYOUT.md): how screens fit every Android size (read before any screen change)
- [docs/PERFORMANCE.md](docs/PERFORMANCE.md): the speed bench (`tools/bench.sh`), before and after

## Working style

- British English. Replies short and simple, in small chunks.
- Look: premium, clean, Apple-meets-brutalist, dark teal with one red sun.
- Pace: the game takes weeks, not days. It must never become easy by accident.
- **Push finished, tested work freely** (the owner's call): a push only checks and builds; it publishes nothing.
- **Release on your own after a couple of updates** (the owner's call). An update is one finished, tested, player-visible change: one `## ` section in `CHANGELOG.md`. When two or more sections sit above the newest "Released as" line, release, then add "Released as v1.5.N" under the top section, then bump the patch in `VERSION` (1.5.0, 1.5.1, ...). The owner can also just say "release".
- **A new minor version (1.5 to 1.6) needs a lot more**: many new, updated and improved things, planned in a `docs/PLAN_1.x.md` the owner has seen. Small batches stay patch releases of the current version.

## Never

1. Change the package name `com.redsunholdings.game` (saves would be lost). (R6)
2. Commit Fontshare fonts (Switzer, Tanker). CI downloads them. (R5)
3. Break old saves. New saved fields get a load default and a `_migrate()` step; bump `SAVE_VERSION`. (R7)
4. Add money, multipliers or automation without running the pacing robot before and after (BALANCE.md).
5. Show real brands or companies. Crypto coins use real names; their prices are a made-up simulation.
6. Push with a failing test.
7. Put personal details (names, emails, devices, health) or secrets in any file, commit, branch or tag name. The repo is public. R12, R13 and R16 check this on every commit and push, R17 before a release.
8. Add anything paid: no ads, shops, real-money currency, passes, "watch to double" or paid skips. It is the owner's own game.

## Commands

- `tools/check_all.sh --quick`: rules, smoke and touch tests (about 1 min) while working.
- `tools/check_all.sh`: rules and all 57 suites, 107 runs in 5 lanes (about 10 min on 4 cores; each suite shows its time), the pacing robot's seeded week included. Must say ALL PASS before a commit. Finds or downloads Godot 4.4.1 (checked against the official SHA-512). A full pass is remembered by the tested files' tree id, so `release.sh` skips it for those exact files.
- `tools/get_fonts.sh`: fetches Switzer and Tanker (pinned SHA-256) into a fresh worktree; CI uses the same step.
- `tools/shots.sh <dir>`: renders every screen. Look at the ones you changed.
- `tools/shots.sh --devices <dir> --only phone,tablet`: renders every screen on the device list (game/tests/devices.json) with a contact sheet per device. Check big and small sizes for any layout change.
- `tools/release.sh`: checks (unless these exact files already passed), pushes, waits for the build, prints the version. Never releases.
- Hooks: `tools/session_setup.sh` installs them at the start of every session (`.claude/settings.json`); by hand: `cp tools/pre-commit tools/pre-push .git/hooks/ && chmod +x .git/hooks/pre-commit .git/hooks/pre-push` (they also cover worktrees). Without the private word list (`SOL_PRIVATE_WORDS` or `.git/sol-private.txt`) they stop instead of passing. `python3 tools/check_history.py` checks unpushed commits, `--all` the whole history.
- Follow the `sol-feature` skill (`.claude/skills/sol-feature/SKILL.md`) for every change.

## Project rules (tools/check_rules.py)

| Rule | What it means |
|---|---|
| R1 | Colours only from tokens in `ui.gd` |
| R2 | Every `ScrollContainer` sets `scroll_deadzone` (wobbly taps on phones) |
| R3 | Slide and scale tweens use `Motion.d()`, or return early on `Motion.reduced()` (`# reduced-checked`) |
| R4 | No em dashes or hidden Unicode in player text or docs |
| R5 | Only the OFL Inter fonts in git |
| R6 | Package name never changes |
| R7 | Every saved field is loaded back; `SAVE_VERSION` has a migrate step |
| R8 | No throwaway files, signing keys or builds in git (`_agent*`, `_dbg*`, `_bench*`, `_touch*`, `_stress*`, `_ld*`, `_mk*`, `override.cfg`, `*.keystore`, `*.jks`, `*.p12`, `*.pfx`, `*.pem`, `*.key`, `.env`, `*.exe`, `*.pck`) |
| R9 | No `print()` in game code; use `GameLog.info()` |
| R10 | Pushed pages use `super(title, true)`; the back button sits in the bottom bar |
| R11 | Every suite `check_all.sh` (and so CI) runs exists, and every `tests/*_test.gd` is in a lane (the list is read from `check_all.sh`) |
| R12 | No secrets in git: private keys, tokens, passwords, pasted keystores |
| R13 | No private details in git: emails (except no-reply), phone numbers, and any word in the untracked `.git/sol-private.txt` (owner's name, email; one per line, whole words). Also `.svg`, `.tres` and `.import` files, and PNG text chunks |
| R14 | Pages lay out from `Kit.wide`, `Kit.cols`, `AdaptiveCols`, `Kit.rail` and `Kit.short`, never `Kit.landscape`; no content width over 400 and no `Kit.screen().x` as a page width (use `Kit.page_width()`, `column_width()`, `sheet_width()`; `# width-ok` for real exceptions; desktop-only widths are fine in `desktop_*.gd`, `if Kit.desktop:` blocks or `# desktop-ok` lines). See docs/LAYOUT.md. |
| R15 | The Windows save folder is `Sol` (`config/custom_user_dir_name`, with `use_custom_user_dir.desktop`) and never changes, like R6 for the phone |
| R16 | No private details or secrets in git **history** (`tools/check_history.py`; pre-commit, pre-push and CI): every commit's author and committer email is a no-reply one, no message or added line holds a private word, an email, a phone number or a key, no key file is ever added, and no branch or tag name holds a private word. CI stops when the word list Secret is missing. A pushed commit stays public even after a later commit removes it, so this runs before a push, never after. Example names and paths in tests use made-up names (Sam), never the owner's. |
| R17 | Nothing private in what is published (`tools/check_release.py`, in the publish job): Sol.apk (every file in it and its signing block), Sol.exe and the release notes are scanned, as 8-bit and UTF-16 text, for private words, emails, phone numbers and keys before release. Compressed game scripts can't be read there; their source is checked by R13 and R16. Known engine text is in `tools/release_allow.txt` as hashes. The word list comes from the repo Secret `SOL_PRIVATE_WORDS`; without it nothing is published. |
| R18 | No `get_meta(key, null)`: Godot treats a null default as none, so a missing key (and `set_meta(key, null)` removes it) logs an error on every call. Use `has_meta()` or a real default |
| R19 | Text sizes come from the type scale: the size given to `UI.label()` or a `font_size` override is `Kit.fs_*()`, a `UI.FS_*` constant (the phone's 40, 28, 17, 15, 13) or another named constant, never a number. Desktop-only sizes are fine (`desktop_*.gd`, `*_desk.gd`, `if Kit.desktop:` blocks, the desktop side of `a if Kit.desktop else b`, `# desktop-ok`); `# size-ok` for a real exception |
| R20 | No `has_method()` on our autoloads (`Game`, `Kit`, `GameLog`, `Updater`): always the same answer, so it hides dead fallbacks and lets a typo skip a call silently. Call the function directly |
| R21 | A one-shot spend on the PC acts once per tap: any function under `scripts/pc/` (not `pc_api.gd`) that buys an app, part, line, wallpaper or the PC, records, edits, uploads or takes an offer calls `BusinessPage.once()` (`# once-ok` on a call that isn't a tap) |
| R22 | Powers of ten add `+ 1e-9` inside `floor(log(x) / log(10.0))`: without it 1000 gives 2, which broke the bet ladder and big-number names (`# log-ok` for a real exception) |
| R23 | A wait of 0.35 to 0.5 s straight before a tap in a test (tap guards are 0.35 / 0.4 / 0.45 / 0.5 s): poll the real condition (e.g. `held()`, the sheet) or wait 0.7 s or more; `# wait-ok` for a double tap that must land inside the guard |
| R24 | A test function that waits (`await` in it) is called with `await`: without it the suite prints "Failures: 0" and quits before the rest has run (`# no-wait` if it is meant to run alongside) |
| R25 | No `or true` or `and false` in a test's `_ok()` or `_check()`: such a check can never fail (or never pass) |
| R26 | A `resized` or `minimum_size_changed` handler that lays out later calls `Kit.layout_soon(fn)`, never `call_deferred` (nor `CONNECT_DEFERRED` on `minimum_size_changed`): a layout that changes its own size went round for ever in one frame and froze the game (Earn sideways). `# layout-ok` when it can't change a size |
| R27 | Only number formats GDScript has (`%s %c %d %o %x %X %f %v`): with `%e`, `%g`, `%u` or `%i` it logs an error and gives the text back unchanged, so every number reads the same and a check comparing them can't fail (`# format-ok` for text that is never formatted) |

Add a rule when a bug class shows up twice. Keep each rule cheap and certain.

## Lessons

- Taps in scroll lists can pass on desktop and fail on a phone. Test touch with `emulate_touch_from_mouse` and a few pixels of wobble.
- Agent worktrees start from `main` and lack the Fontshare fonts. Check out the branch first; run fit and screenshot checks on the merged tree.
- GitHub sometimes returns 502 when publishing. Re-run the job later.
- Pop-ups never open by themselves during play. Celebrations never block taps.
- Play-tester agents found real exploits every time. Re-run the exploit persona after economy changes.
- Every screen change is checked on the device list (`devices_test`, strict on all 22 sizes) and previewed with `tools/shots.sh --devices`. Classes are in units (1 unit is about 1.055 dp; narrowest side at least 320).
- Big batches: split agents by file, one owner each for `game_state.gd`, `data.gd`, `main.gd`, `ui_kit.gd`, `ui.gd`; cherry-pick their commits.
- The pacing robot must play like the game. Its shortcuts once gave the tap boost to every tap of a visit and never tired, so tapping looked three times stronger than it is. Any robot shortcut needs a matching smoke check against the real code. It also only checked for a rebirth when a visit ended, so it said "5 to 7 days" while the owner did 40 minutes: test the long sitting too (`SIM_SIT`, `SIM_NODES`).
- A number shown to the player must be the number paid. Labels read their values from `Data` (never typed by hand), and a test compares the two.
- A test once used the owner's first name as an example path and it was pushed: R13 silently skipped its word list in worktrees. R13 and R16 now find the list through git's common dir, the hooks stop when the list is missing, and CI and the release check read it from a repo Secret. Never put a real name in an example.
- A plain `Control` or `PanelContainer` takes every touch by default (STOP), so a drag that began on one never scrolled its list: PC apps felt stuck on phones (1.11.12). Kit now lets them through inside any ScrollContainer (`_let_drags_through`; meta `keep_stop` opts out) and `reach_test` drags every list from each kind of thing in it.
- Helpers report a "Changed from the brief" section. Twice a helper changed a rule of the plan without saying so.

## Docs stay current

With every change a player can see, in the same commit:
- A line in `CHANGELOG.md` (top section).
- The doc for that area.
- Fresh framed pictures in `docs/screenshots/readme/` if a README screen changed (`tools/frame_shots.py`, see TESTING.md; no pop-ups in shot).

## Releasing

1. All checks pass.
2. Commit and push to `main` (`tools/release.sh`). Every push runs the tests and builds, but publishes nothing.
3. After a couple of updates (see Working style), or on "release": start the Android APK workflow by hand. If the push build of this exact commit passed, it just publishes that app (about a minute); otherwise it tests (five lanes at once), builds and signs `Sol.apk` (key and password from the repo Secrets `SOL_KEYSTORE_B64` and `SOL_KEYSTORE_PASSWORD`), builds `Sol.exe` and starts it on a Windows runner (`smoke_windows`), and publishes `v<VERSION>` (the `VERSION` file, e.g. 1.5.0; the Android version code stays the run number, so never rename `android.yml`: a new workflow counts from 1 and phones refuse the "older" APK) with both files, their SHA-256 and notes for every version (`.github/release-notes/`). The publish job runs from `main` only and needs no Approve tap (the owner's call in 1.7); R17 still scans everything first. Then run Tidy releases so only the newest release stays, check the tag, the APK's signing certificate and package, that `Sol.exe` is attached, and add "Released as v1.5.N" under the top CHANGELOG section. The publish step refuses a version that is already released, so bump `VERSION` in the after-release commit.
4. The player taps Update in Profile (the phone installs the new APK; a computer downloads the new `Sol.exe` to Downloads).
5. After every release: tidy the project folder (remove dead code, stale files and old worktrees, keep the repo small), refresh any `.md` that is out of date (README, CHANGELOG "Released as", docs/), and run `tools/check_all.sh` again. R12, R13, R16 and R17 must pass; never release a build whose push failed them.
