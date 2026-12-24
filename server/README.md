# Sol cloud save server

A tiny Vercel app with no framework and no packages. The game sends its own backup code (the text that starts with `SOL1:`, which never holds the town map's area) and gets a short restore code back. On another device, typing that code brings the game back through the game's normal restore checks.

- No accounts, names, emails or device ids.
- Restore codes are 10 random letters and numbers (about 50 bits), shown as `ABCDE-12345`.
- A save is kept for 90 days, then deleted by the store itself.
- Saves are at most 900,000 characters (a real one is a few thousand).
- Each address gets 20 saves and 30 loads an hour. The address is only kept as a hash, for one hour.
- Codes travel in the request body, never in the address, so request logs never show them. The code never logs a save or a code.

## Endpoints

| | |
|---|---|
| `POST /api/save` `{"data": "SOL1:...", "code"?: "ABCDE-12345"}` | `{"code": "ABCDE12345", "days": 90, "kept": true}`: with the code of a save still kept, that save is replaced and kept 90 more days (the same code comes back); otherwise a new random code (`"kept": false`). Nobody can pick a code. |
| `POST /api/load` `{"code": "ABCDE-12345"}` | `{"data": "SOL1:..."}` |
| `GET /api/health` | `{"ok": true, "store": true}` (`store` is false until the storage is connected) |

Errors are `{"error": "..."}`: `bad_save`, `bad_code`, `not_found`, `too_many`, `not_set_up`, `store_down`.

## Set up on Vercel

1. Project, Settings, General: set **Root Directory** to `server`. Leave Framework Preset on "Other" and the build settings empty.
2. Project, **Storage**: add **Upstash for Redis** (free plan) and connect it to this project. It adds its own keys as environment variables (`KV_REST_API_URL` and `KV_REST_API_TOKEN`). Nothing to copy by hand; no key ever goes in this repo or the game.
3. Redeploy. (A push to `main` does not redeploy: the server goes live with a release's Deploy web run, `.github/workflows/web.yml`.)
4. Open `https://<your project address>/api/health` in a browser. It should say `{"ok":true,"store":true}`.
5. Put that address (no slash at the end) in `game/scripts/data.gd`, `CLOUD_URL`. The game's Cloud rows (Settings, Saves) only show once it is set.

## Tests

`node server/test/run.mjs` runs every rule against a pretend store in memory (no network). `tools/check_all.sh` and CI's rules job run it.

## No silent overwrites (1.10 D1)

Each save under a code is numbered, kept beside it as `m:CODE` (`{"n", "play", "worth", "rb", "at"}`: numbers only, the same 90 days). A save sends `base`, the number this device last saw. If the cloud's number is higher (another device saved since), or the save predates the numbers, the save is refused with `409 {"error": "newer", "cloud": {...}}` and nothing changes; the game asks the player, and `force: true` then replaces it. A save may also send a random `id` of its own and `sent`, the ids of uploads whose answer never came: when the cloud's save is one of those it is this device's own, so it is replaced without asking (the id is new each time and never sent back). Load returns `meta` so the loading device knows the number it now has.

Only one save at a time is taken under a code (a short lock, `lk:CODE`, 10 seconds at most); a second one at the same moment gets `store_down` and the game tries again later. A load reads the number before the save, so a save landing in between is asked about, never silently replaced.
