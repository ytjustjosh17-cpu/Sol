---
name: sol-feature
description: The fast path from the owner asking for a Sol feature or fix to it being built, tested, committed, pushed when finished and tested, and released on its own after a couple of updates (or on "release"). Use for every Sol change request.
---

# Sol: request to release

Replies: short, simple, British English, small chunks.

1. **Understand** (1 minute). Restate the ask in one line. Only ask a
   question if it truly blocks you; otherwise pick a sensible default and say so.
2. **Find** the code: `docs/ARCHITECTURE.md` says where things live.
   `game_state.gd` (rules), `data.gd` (numbers), the page script for the screen.
3. **Build** the smallest complete version. Follow CLAUDE.md rules
   (tokens only, 48 px buttons, Motion.d(), no print, no em dashes).
   New saved field: default on load + `_migrate()` step (both in `game_save.gd`) + bump `SAVE_VERSION`
   + add it to `REBIRTH_RESET` or `REBIRTH_KEEP`.
4. **Test while iterating:** `tools/check_all.sh --quick` (about 1 minute).
   Add a check to `tests/smoke_test.gd` (engine) or `tests/scroll_test.gd`
   (touch) for the new behaviour.
5. **Money, multipliers or automation changed?** Run the pacing robot
   (BALANCE.md) before and after, and compare "Completion 90%" with the last
   number in BALANCE.md. (`check_all.sh` also runs a short seeded week,
   `pacing_sim -- check`, that fails when the pace is several times off.)
6. **Screen changed?** `tools/shots.sh`, then look at the changed PNGs.
7. **Docs in the same commit:** a line at the top of `CHANGELOG.md`, the area
   doc, `WHATS_NEW` in `data.gd` for big things, a fresh README picture if
   that screen is one of the ten in `docs/screenshots/readme/`.
8. **Full check:** `tools/check_all.sh` (30 suites, 40 runs in 5 lanes, about 10 minutes). Must say ALL PASS.
9. **Commit.** Tell the owner in a few lines what changed.
10. **Push finished, tested work** with `tools/release.sh` (checks unless
    these exact files already passed, pushes, waits for the checks). A push
    does NOT make a release.
11. **Release after a couple of updates** (two or more CHANGELOG `## `
    sections above the newest "Released as" line), or on "release": start the `android.yml` workflow by hand
    (`gh api -X POST .../actions/workflows/android.yml/dispatches -f ref=main`). If the
    push of this commit already passed, it only publishes (about a minute), from
    `main` only, with no Approve tap (owner's call, 1.7). When it
    passes, run `tidy-releases.yml` the same way so only the newest release
    stays. Check the tag and certificate, add "Released as v1.5.N" (then bump `VERSION`) under the
    top CHANGELOG section, push, and tell the owner the version and "tap Update".
12. **After every release:** tidy and optimise the project folder, update any
    `.md` that needs it, re-run the checks (R12 secrets, R13 private details,
    R16 history and R17 release scan must pass) and push.

Release after a couple of updates. Going to a new minor version (1.5 to
1.6) needs a large planned batch of new and improved things (CLAUDE.md). For a big batch, split work by file between
helper agents in worktrees (CLAUDE.md), then cherry-pick and run step 8.
