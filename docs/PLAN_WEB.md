# Plan: Sol in the browser (web version)

Owner's ask: play Sol in a browser, hosted on Vercel, next to `Sol.apk` and `Sol.exe`. Nothing paid, no ads, no tracking. The phone version must not change because of it.

## Choices (the owner picks where marked)

1. **Build.** Godot 4.4.1's web export, single-threaded (no SharedArrayBuffer, so no special COOP/COEP headers and it runs on every phone browser). The web template comes from the same official templates file CI already downloads and checks (SHA-512). A new `build_web` job in `android.yml`, beside Android and Windows.
2. **Where the files go (owner: pick one).**
   - **A (recommended): a second Vercel project, `sol-play`, fed by CI.** On each release, CI scans the web files (R17) and uploads them with Vercel's command line (`vercel deploy --prebuilt --prod`). It needs three repo Secrets: `VERCEL_TOKEN`, `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID`. No build files ever go in git (R8). `sol-play` forwards `/api/*` to the cloud save project, so the game and the API share one address and need no cross-site rules. The existing `sol` project stays the API, deployed from `server/` on every push.
   - B: one project serving both. A CI upload and Vercel's own deploy on push would overwrite each other, so Vercel's git deploys would have to be switched off and CI would deploy everything. More fragile.
   - C: Vercel builds the game itself (downloads Godot, about 1 GB of templates, and the fonts each time). No token needed, but slow and close to Vercel's build limits.
   - Not used: committing the built files to a branch (R8 forbids `.pck` and the history would grow by tens of MB each release).
3. **Layout.** Picked once at start from the window: narrow (a phone browser, or a narrow window) uses the phone layout; wide uses the desktop design (`Kit.desktop`). No switch while playing. Phone builds are untouched (the web check is `OS.has_feature("web")`).
4. **Saves.** In the browser's own storage (Godot's `user://` is kept in IndexedDB). Cloud save is how a game moves between the browser and a phone. Clearing site data deletes the game, so Settings says so once.
5. **What changes on the web.**
   - Update in Profile and Settings is hidden: the web is always the newest.
   - The home screen widget and the PC's backup file and folder rows are hidden.
   - The town map's online tiles (OpenFreeMap, VersaTiles) and place search need the browser's cross-site permission; if a source doesn't give it, the map uses the made-up town and says so calmly. To be tested.
   - Vibration and haptics do nothing quietly.
6. **Fonts.** Switzer and Tanker (Fontshare) are only used if their licence allows them inside a web app; to be checked before building. If not, the web build uses the OFL Inter fonts already in git.
7. **Privacy.** The R17 scan (private words, emails, phone numbers, keys) runs on every published web file before upload, as for the APK and EXE. No analytics, no cookies, no third-party scripts: Vercel serves the files and nothing else.
8. **Size and speed.** To measure on the first build and report: the download (Godot's engine is about 9 MB compressed plus the game's data) and the first load time on a mid-range phone over 4G. Vercel compresses the files itself.

## Steps

1. Owner picks 2: one project (done, see below).
2. Font licence check; web feature checks (`OS.has_feature("web")`) for the hidden rows; a `Web` export preset.
3. `build_web` in CI; local web export and a headless browser smoke test (Playwright: loads, taps, saves, reloads).
4. R17 scan of the web files; upload step (A) or set-up (B, C).
5. Report size and load time; tell the owner what to click in Vercel.

## What was decided and built (12 Dec, while the owner slept)

- **Hosting:** one Vercel project (the owner's choice): the game at the main address, cloud save at `/api`. Godot is too heavy for Vercel's own build, and build files can't go in git (R8), so GitHub Actions deploys: `web.yml` runs after every release (and by hand), builds the newest release for the web, checks it in a headless browser, scans it (R17) and uploads `server/` with the game in `server/public` using Vercel's command line. `server/vercel.json` turns Vercel's own git deploys off, so a push never replaces the game with the server alone. `server/public/index.html` in git is only a placeholder page.
- **Fonts:** the Fontshare licence page could not be read from here, so the web build ships only the OFL Inter fonts (`build_web.sh` fails if Switzer or Tanker get in). If the owner confirms the ITF Free Font License allows fonts inside a web game, they can be added back.
- **Map:** OpenFreeMap and VersaTiles (tiles and place search) allow browser requests; Photon's search does not, so in a browser the search uses VersaTiles.
- **Size:** `index.wasm` 43.7 MB, `index.pck` 4.2 MB, `index.js` 0.3 MB before compression; compressed (Vercel does it), about 13 MB to download the first time (engine 9.4 MB, game 3.9 MB with gzip). In headless Chromium with software WebGL it starts in about 6 s; a real phone on 4G will take longer the first time (the files are cached after).

## Pictures and polish (12 Dec)

`docs/screenshots/web/`: the loading screen (Sol's splash, a thin red bar on dark teal, from the export preset's head include), the phone design at 390 x 844 and the PC design in a 1440 x 900 browser window. A tablet (820 x 1180, touch) gets the phone design. Fixed on the way: the wide check never switched the PC design on (the browser bridge's answer compared as true/false failed; it now asks for 1 or 0, and asks "not touch" instead of "a mouse", which a browser without one never reports), and Quit is hidden in a browser.

Known, not from the web: the PC design logs "String formatting error: not all arguments converted" about four times a second on a fresh game (also in the Windows build's `--desktop` mode on code from before the web work); the screen looks right. Handed to the 1.9 session.

## The owner's clicks (once)

1. Vercel, the Sol project, Settings, General: Root Directory `server` (already done, if not: set it).
2. Vercel, Storage: add **Upstash for Redis** (free) and connect it to the project.
3. Vercel, Account Settings, **Tokens**: create a token (scope: the team that owns Sol).
4. GitHub, the repo, Settings, Secrets and variables, Actions, **New repository secret**, three times: `VERCEL_TOKEN` (the token), `VERCEL_ORG_ID` and `VERCEL_PROJECT_ID` (both in Vercel, the project's Settings, General).
5. GitHub, Actions, **Deploy web**, Run workflow. In about 10 minutes the game is at the project's main address and cloud save at `/api/health`.
6. Send the main address so the phone and PC apps' cloud save can be switched on (`Data.CLOUD_URL`).
