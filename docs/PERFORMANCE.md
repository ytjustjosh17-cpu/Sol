# Sol speed bench

How fast each main part of the game runs. Run it with `tools/bench.sh` (`--release` adds the cold start of an exported game, `--web` the web build after `tools/build_web.sh`, `--cold` switches the page warm-up off). Round 2 is below; round 1 (1.11.12) follows it.

## Speed round 2

The aim was 5x in every section. Four rows got there (in bold). The rest are given as measured, with the reason they stop where they do.

Medians in ms unless said, phone size, late game. Both versions were run twice, in turn, on the same quiet 4-core machine.

| Part | Before | After | Gain |
|---|---:|---:|---:|
| **Away catch-up, 7 days** | 222 | 40 | **5.5x** |
| Away catch-up, 8 hours | 41 | 12 | 3.4x |
| **Draw calls: Casino lobby** | 563 | 68 | **8.3x** |
| **Draw calls: Items** | 411 | 71 | **5.8x** |
| **Draw calls: Rebirth map** | 602 | 115 | **5.2x** |
| Draw calls: Earn | 184 | 50 | 3.7x |
| Draw calls: Roulette | 484 | 143 | 3.4x |
| Draw calls: Slots, reels turning | 340 | 173 | 2.0x |
| Draw calls: Business / Invest / Profile | 77 / 76 / 64 | same | 1x |
| Draw calls: PC desktop / Stocks | 146 / 102 | 136 / 102 | 1.1x / 1x |
| Cold start, release build, phone | 1961 | 1336 | 1.5x |
| Cold start, release build, computer | 2726 | 1540 | 1.8x |
| Rebuild: Invest | 79 | 28 | 2.8x |
| Rebuild: Business / Casino lobby / Rebirth / Profile | 35 / 32 / 12 / 33 | 19 / 19 / 7 / 20 | 1.6x to 1.9x |
| Rebuild: PC Stocks | 50 | 35 | 1.4x |
| Rebuild: Earn, Items, casino games, other PC apps | 6 to 11 (Roulette 24, Landfall 17) | same | 1x to 1.2x |
| Slowest frame (p99) as a page opens: Business / Invest | 27 / 19 | 22 / 13 | 1.2x / 1.4x |
| Slowest frame (p99) scrolling: Business / Invest / Items / Profile | 9.9 / 11.1 / 4.7 / 6.3 | 5.9 / 7.3 / 3.2 / 3.2 | 1.5x to 2.0x |
| Nodes: Invest / Casino lobby / all pages | 1019 / 464 / 1932 | 431 / 260 / 1295 | 2.4x / 1.8x / 1.5x |
| Game tick | 0.19 | 0.12 | 1.7x |
| Market minute | 1.6 | 1.3 | 1.3x |
| Plinko, 300 balls (a frame) | 4.7 | 2.6 | 1.8x |
| Load a save | 27 | 20 | 1.4x |
| Save | 5.1 | 5.0 | same |
| Casino round, Landfall step | 0.05 or less | same | same |
| Pacing robot, the seeded week | 6169 | 5150 | 1.2x |
| Memory | 222 MB | 215 MB | same |
| Web, first frame, no network limit | 5085 | 3967 | 1.3x |
| Background warm-up (nobody waits for it) | 5323 | 6901 | slower: it now holds Business and the PC frame, which left the start |

### What changed

- **Away** (`market_run.gd`): the market's walk runs on plain number arrays instead of dictionaries, with the same random numbers in the same order. Prices match bit for bit.
- **Sums**: income, rents and wear share the parts that are the same for every company.
- **Start**: one load brings in all the start's scripts (each separate load made Godot read `game_state.gd` again). Business and the PC frame compile after the first frame.
- **Pages**: rows below the fold are made in the frames after (`Page.later`).
- **Drawing** (`pen.gd`): see "Pictures in one job" in ARCHITECTURE. Plinko's crowd is one MultiMesh; slot symbols are meshes put in place.

Proof that nothing else changed: `speed_same_test` (numbers bit for bit, pages part by part, Plinko's balls), `pen_test` (triangles; pixels too with a screen) and `bench_test -- check` (saves). Whole pictures of the lobby, Items, the map, the wheel, scenes, the tower, chips and symbols were compared before and after: no pixel more than 1 in 255 apart, but for one at 3.

### What can't reach 5x, and why

- **Cold start**: an empty Godot game takes 311 ms to its first frame here. 5x would be 392 ms, so 80 ms for all of Sol. Compiling its scripts alone takes several times that, and Godot 4.4 does so on each start.
- **Page rebuilds**: the time is the number of parts. Making and adding a plain Control costs 0.012 ms and laying it out 0.016; a Label 0.087 and 0.038; a Button 0.164 and 0.063. Only fewer parts help, and what is on the screen has to be there.
- **Draw calls, Business, Invest, Profile, PC**: 64 to 136, nearly all rounded cards and text in turn. Each is its own job in this renderer; fewer means a different look. These pages stand still, and a still screen is not redrawn at all.
- **Load**: reading the JSON text takes 2.6 ms and the check for damaged numbers about 3 more. 5x would be 5.4, with nothing left to repair, upgrade or apply the save. It happens once, inside the start.
- **Save**: turning the state into text is 3 of the 5 ms, and the engine does that; the rest is the safe write and its checks.
- **Tick, casino rounds, Landfall**: 0.12 ms or less. A frame has 16.7. A lookup table for blackjack's cards made no difference that could be told from noise and was left out.
- **Pacing robot**: it plays the real game's own code, so it gains only what the game gains.
- **Web**: a first visit must fetch the 7.3 MB engine and 2.2 MB of game data (compressed) before it can draw. At 10 Mbit that is about 8 s of a 14 s start, and the engine is Godot's stock build. Leaving comments out of the scripts would save 0.3 MB (3%); not done.

## Round 1 (1.11.12)

### How it is measured

- `tools/bench.sh` runs three things (more with `--release` and `--web`): the cold start (`tools/startup_time.sh`, 5 runs), the pacing robot's seeded week, and `game/tests/bench_test.gd` under a virtual display at phone size.
- Every number is a median of several runs (7; 3 with `--quick`), in ms, with a fixed seed (1234).
- Game states: early (a new game), mid (6 companies, 3 properties, 3 shares), late (every company at stage 4 and full, every property, the PC and its apps, every share and coin, the whole rebirth tree, the top auto clicker).
- "First open" is the first time a page is made in a run: it includes compiling its script. "Rebuild" is making it again. "Frame" is the process time of a frame (scripts and layout, up to drawing), with the frame cap off. Drawing is left out: under the virtual display it is software GL.
- The machine: a 4-core cloud container, Godot 4.4.1 editor build. Phones are slower; the ratios hold.
- `bench_test -- check` runs in `tools/check_all.sh` (lane b, so CI too): a quick bench, proof that each sped-up path gives exactly what the slow one gives, and very loose limits on what was sped up (a regression of several times fails; a slow machine does not).

### Before and after

Times in ms (casino rounds in microseconds). Runs vary by about 20% on this machine; rows within that are the same.

| Part | Before | After | Gain |
|---|---:|---:|---:|
| Cold start to first frame | 2767 | 2824 | same |
| First open: Invest | 1284 | 32 | 40x |
| First open: PC desktop | 574 | 7 | 80x |
| First open: Roulette | 148 | 14 | 10x |
| First open: Blackjack | 142 | 7 | 20x |
| First open: Plinko | 38 | 6 | 6x |
| First open: Casino lobby | 34 | 36 | same |
| Background warm-up (whole list, on a worker thread) | none | 3189 | worst frame meanwhile 22 |
| Load a save: early | 49 | 10 | 5x |
| Load a save: mid | 45 | 13 | 3.5x |
| Load a save: late | 59 | 21 | 2.8x |
| Save (whole `save_game`): late | 4.2 | 4.2 | same |
| Save size: late | 148 KB | 148 KB | same |
| Away catch-up, 8 hours: late | 31 | 27 | same |
| Away catch-up, 7 days: late | 128 | 160 | same |
| Game tick (0.1 s): early / mid / late | 0.02 / 0.05 / 0.14 | 0.02 / 0.06 / 0.16 | same |
| Market minute: late | 1.2 | 1.5 | same |
| Rebuild: Earn / Business / Invest | 7 / 20 / 26 | 7 / 21 / 26 | same |
| Rebuild: Profile / Rebirth / Casino lobby | 21 / 9 / 23 | 21 / 9 / 23 | same |
| Rebuild: PC Stocks / Miner / Landfall | 36 / 5 / 9 | 36 / 5 / 12 | same |
| Live frame, late game: Earn / Business | 0.24 / 0.25 | 0.38 / 0.32 | same |
| Scrolling the Business list (a frame) | 0.34 | 0.37 | same |
| Plinko, 300 balls in the air (a frame) | 4.3 | 5.2 | same |
| Casino round (us): slots / Sun Forge / Plinko / roulette / blackjack | 16 / 31 / 1.4 / 2.5 / 28 | 20 / 39 / 1.7 / 3.2 / 36 | same |
| Landfall step: small / large map | 0.02 / 0.04 | 0.02 / 0.04 | same |
| Pacing robot, the seeded week | 4132 | 5141 | same |
| Web pack (raw, gzip): engine `index.wasm` | 41.7 MB, 9.0 MB | same | same |
| Web pack (raw, gzip): game `index.pck` | 5.2 MB, 2.2 MB | same | same |

### What changed

- **Pages compile in the background** (`Lazy.warm`, `scripts/lazy.gd`). Godot compiles a script the first time it is used. The later pages (Invest, Profile, Items, the PC, the casino and its games, Settings, Bank, Rebirth, Stats, Saves) were left out of the start in 1.11.2, so the first tap on one compiled it on the spot: Invest stalled for 1.3 s on a fast PC, longer on a phone. Now, half a second after the game starts (1.5 s before speed round 2), they compile one at a time on a worker thread (`ResourceLoader.load_threaded_request`), most likely first. A page opened before its turn waits only for its own load. Start-up is untouched. Not on the web (no threads there) and not in test runs (a `-s` script); the bench and its check call it themselves. The game log says "Pages ready in the background in N ms".
- **Loading skips the walks a sound save doesn't need** (`game_save.gd`). Three walks over every value ran on each load: putting right inf (`_finite`), and `save_problem`'s "not finite" and "far too big" checks. One look at the text now tells if any number could be 1e60 or more (`_big_num`); with none, all three are skipped, since they could not change or find anything. An upgraded (older) save still gets the full walks. `tidy_save` skips lists of plain finite numbers (price histories), which it never changes (`_all_plain_nums`). Proof: `bench_test -- check` loads every saved fixture, an early and a late game, and saves damaged on purpose (inf, 5e70, 70 digits, gaps and words in price lists, numbers where records go), both ways, and the results, repairs and problems match; a whole late game loads to the same state with the fast path on and off.

### What couldn't reach 20x, and why (round 2 went back over this)

- **Cold start** (2.8 s here): about 1.2 s is the engine and compiling the autoloads (`game_state.gd` alone is 13,600 lines; Godot 4.4 keeps no compiled scripts between runs), and about 1.2 s compiling the first screen's scripts. The game's own work before the first frame is about 0.1 s. Moving more scripts out of the start would save at most 10 to 15%, for a wide change across many files; not done.
- **Ticks, frames, scrolling, casino rounds, Landfall**: already tiny (well under 1 ms of a 16.7 ms frame) after the earlier speed passes (the slow tick, drawing only what changed). The screen is capped at 60 frames a second, so making them faster can't be seen.
- **Away catch-up** (0.1 to 0.2 s once, on coming back after days): it is the market's random walk, a step per 15 minutes away for every share and coin, with its random numbers drawn in a fixed order. Changing that order would change prices, so it stays.
- **Page rebuilds** (7 to 36 ms): the cost is the number of controls a page has. Keeping pages alive between visits would be faster but changes how they behave; not done.
- **The pacing robot** (4 to 5 s for a week): the game's own `advance()` and buying logic; it must play like the game, so it gets no shortcuts.
- **The web pack**: the 42 MB engine (`index.wasm`) is Godot's stock web build; shrinking it needs a custom engine build. The game data already exports as text, which compresses best (PLAN_1.10).
