# Sol 1.8 plan: the town map

The big idea: your companies on a real street map. Pick your town and your companies appear as pins on its streets, drawn in Sol's own dark teal with one red sun. Tap a pin to see it, and buy it from there.

Works on phone and PC. Nothing paid. No real brands: every business on the map has a made-up name, and the map shows no shop names at all. No GPS: you choose the area yourself.

Working name (you can change it): **Town map**.

---

## 1. Where it lives

- **Phone:** a **Map** button at the top of the Business tab, beside "My companies". It opens the map as a full page, with Back in the bottom bar as usual.
- **Choose a company** gets a small "Show on map" link.
- **PC:** **Map** in the sidebar under Play, after Business. It has its own key, shown in the F1 list.
- It opens from day 1. It needs nothing bought.

---

## 2. The first time

A short card, before anything is fetched:

> **See your companies on a map?**
> Pick your own area for real streets, or play on a made-up town. Sol never uses GPS.

- **Choose my area**: opens the area picker (section 3).
- **Use a made-up town**: the map opens at once, with no internet needed.
- You can change your mind any time in Settings > Map.

Nothing goes over the internet until you tap **Choose my area**.

---

## 3. Choosing your area

**The picker**
- A plain world map in Sol's colours, with country and town names so you can find your way, and the same map credit in the corner.
- Where you pan and what you type are never saved.
- A bright square sits in the middle. Pan and zoom until the square covers your town, then tap **Use this area**.
- The square is about 5 to 10 km across (it is smaller further north). That rough square is all Sol keeps.

**Search** (optional)
- A box at the top: type a town and press Search. It looks up towns and cities only, never street addresses.
- Pick a result and the map jumps there. You still place the square yourself.
- It never searches while you type, only when you press Search.

**The privacy line** (always shown under the picker, in small text):

> Map pictures come from OpenFreeMap and search from VersaTiles. They see your internet address and the area you look at. Sol keeps only a rough square on this device, never in backups or problem reports.

(If Sol has had to switch to its second map service, the line names that one instead.)

**Changing area later**
- Settings > Map > **Change area** opens the picker again.
- Changing area moves the pins to new streets. It never gives, takes or re-rolls anything: the same companies, the same names, the same prices.
- **Forget my area** wipes the square and the saved map, and you go back to the made-up town.

---

## 4. The map

**Loading**
- The first time an area opens, it loads with a spinner: the red sun turning slowly (a still sun with "Loading map" if Reduce motion is on).
- After that the area is kept on the device, so it opens straight away, even offline.

**What's drawn** (our own style, no shop or street names)
- Land in deep teal, parks a shade lighter, water darker and calm.
- Roads as thin pale lines, with main roads a little brighter.
- Buildings as faint blocks, shown only when you zoom in.
- **Your home**: the red sun in the middle of the area, the one red thing on the map.

**Moving around**
- Drag to pan, pinch to zoom. On PC: drag, mouse wheel, arrow keys, and + and -.
- You can pan a little past the edge of your square, but no further.
- **Re-centre**: a round button at the bottom right takes you back to your home and the starting zoom.
- **+ and -** buttons above it, for one hand or a mouse.

**Credit**
- Bottom left, small and always visible on a real map: "© OpenMapTiles © OpenStreetMap". The (i) beside it shows the full credit and links.

---

## 5. The pins

- **One pin for every company you can open**: the 17 companies, plus the Casino and the Frontier companies once the tree opens them. The number never depends on how busy your area is: a big city and a village both get the same pins.
- Each pin carries the company's own small icon (shop, food truck, taxi, ship, hotel and so on).
- Pins sit on real spots of the right kind where the map has them (a shop pin on a shop, a hotel pin on a hotel). Otherwise they sit on a building or a street corner. They never sit on water.

**How a pin looks**

| State | Look |
|---|---|
| Owned | Filled pale pin with a small red dot. A tiny number shows its units |
| Can buy now | Outlined pale pin that glows softly |
| Locked (not enough cash) | Dim pin with a padlock |

**Names**
- A company you own shows the name you gave it.
- A company you don't own yet shows a made-up name from Sol's own list. It is the same name you would get on Choose a company, so the two always agree.

---

## 6. Filters

A row of chips across the top: **All**, **Owned**, **Buyable**, **Locked**.

- **All**: every pin.
- **Owned**: companies you have.
- **Buyable**: companies you don't have yet and can afford now.
- **Locked**: companies you don't have yet and can't afford yet.

Pins that don't match fade right back; they don't vanish, so the map keeps its shape. Your last filter is remembered. On wider screens each chip shows its count ("Owned 4").

---

## 7. The pin card

Tap a pin and a card slides up from the bottom (on PC, it shows in the right-hand panel). The map stays visible above it.

**A company you don't own**
- Name, and the kind of company ("Food trucks").
- What it costs to open, and what it pays an hour once open: the same numbers as Choose a company.
- **Details**: the company's full info page.
- **Buy · £7.2K**: opens it then and there, under the pin's name.
- If it's locked: the button reads "Need £3.1K more" with the usual wait time, and does nothing.

**A company you own**
- Name, kind, stage, units, and income an hour.
- **Details**: opens the company page.
- **Buy**: the company's best next step (a unit or an expansion), the same as the Business tab's buy button, with its price on it.

Tap the empty map or drag to close the card.

---

## 8. Offline and the made-up town

- With no internet, or if the map services are down, Sol shows the made-up town with a quiet line: "Couldn't load your area. Showing a made-up town. Try again."
- An area that loaded once is kept, so it still works offline.
- The made-up town is drawn by Sol itself: a river, an old centre, a ring road, parks and side streets. Settings > Map > **New made-up town** draws a different one. It is only the look; nothing else changes.

---

## 9. Money (kept exactly as it is)

- The map is a new way to look at and buy the companies you already have. **Every price, every payout and every rule stays the same.**
- Buy on a pin goes through the same calls as the Business tab, so the price shown is the price paid.
- No extra income, no "local" bonus, no map rewards in 1.8. The pacing robot must play byte for byte as 1.7 with the map in.
- **Your location changes nothing:** a busy city and a quiet village play the same. Moving area never gives or takes anything.

---

## 10. Saves and rebirth

- Old saves load fine. A new saved field holds the map's own seed and your choice (real area or made-up town). It gets a safe default and a migrate step, and the save version goes up.
- **Your area is not in the save.** It sits in its own small file on the device, so it is never in backup codes, backup files, problem reports or the game log. On a phone it is also left out of the phone's own cloud backup.
- A backup code moved to a new phone keeps your companies. The map then asks for your area again.
- **Rebirth:** the map, its seed and your area stay. Your companies reset as usual, so the pins go back to locked or buyable.
- **Reset** keeps your area, like your display settings. Forget my area clears it.

---

## 11. Phone and PC

**Phone (from 320 wide)**
- The title, then the chips (they fit in one row at 320; counts appear from 360), then the map filling the rest of the page, with the bottom bar below.
- Re-centre, + and - stack at the bottom right of the map. The credit sits at the bottom left.
- Sideways: the chips run down a slim column on the left, and the card shows on the right instead of from the bottom.
- Big pins: at least 44 units to tap, even when they look smaller.
- A tap is a tap even with a little finger wobble. A drag or a pinch never opens a pin.

**PC**
- The map fills the main panel, with the chips in the top strip.
- The pin card sits in the right-hand panel, so the map is never covered.
- Hover a pin to see its name and price, and the pointer becomes a hand.
- Mouse wheel zooms at the pointer, drag pans, the arrow keys pan, + and - zoom, Home re-centres, and one letter key steps through the filters (the number keys already switch sections).

---

## 12. Under the hood

- Sol draws the map itself from map data, so it looks like Sol and never shows a brand or shop name. Names in the data are skipped while reading and never stored.
- One area is a small download (usually under half a megabyte), kept on the device after the first load, with a size limit. Finding your town on the picker can take a few megabytes if you pan around a lot; search is the quick way.
- If the main map service ever stops, Sol switches to a second one, and then to the made-up town.

**New tests**
- The pin count is the same for a dense city, an empty area and the made-up town.
- Changing area changes nothing in the game.
- Every price on a pin card is the price paid.
- The area never shows up in the save, a backup code, the log or a problem report (checked with a planted test value).
- No name from the map data is ever kept (checked with a planted test name).
- Taps, drags and pinches on a real touch screen: a drag or pinch never opens a pin; a wobbly tap does.
- The map page fits every phone size, sideways, tablets and the PC.
- The whole test run passes with no internet.

**Checks after building**
- Play-tester helpers (beginner, impatient player, cheat-finder: "can moving area give me anything?").
- A design review of the map.
- Version: **1.8.0**.

---

## Decided (recommended options)

1. Name: **Town map**. It opens from a Map button on the Business tab, and from the PC sidebar.
2. Pins are the companies you can open (17, plus the Casino and Frontier when unlocked), one each. No properties or homes in 1.8, except your home as the red sun.
3. Filters: All, Owned, Buyable, Locked. Buyable means not owned and affordable now; Locked means not owned and not affordable yet. There is no Premium.
4. Buy on a pin: opens the company if you don't own it, or buys its best next step if you do. The same price and the same calls as everywhere else.
5. No money from the map: no local bonus, collection or reward. The robot must match 1.7 byte for byte.
6. Area: you pick a rough square (one zoom-12 map tile, about 5 to 10 km) by panning or by town search. No GPS, ever.
7. Map service: OpenFreeMap. Search: VersaTiles, on Search only, with Photon (komoot's open OpenStreetMap search) as its backup when VersaTiles fails or is busy. Fallback map service: VersaTiles. Last resort: the made-up town. Chosen from a GitHub search of open map projects (1.8 planning): OpenFreeMap, OpenMapTiles and Photon.
8. The area is kept in its own file, outside the save, and out of phone backups. It is never in backup codes, logs or reports.
9. The first time, you choose between your area and a made-up town before anything is fetched.
10. Credit "© OpenMapTiles © OpenStreetMap" always shows in the map's corner, with an (i) for the full credit and links. Settings > Licences lists them.
11. The made-up town is drawn by Sol (river, old centre, ring road, parks), and New made-up town changes only the look.
12. Rebirth and Reset keep the map and the area. Forget my area clears them.
13. Built by four helpers, one owner per file (see TECH.md), all released together as 1.8.0.
14. Sol's web requests name the game and version only ("Sol-game/1.8"), never a link that holds a person's handle.

---

# Part 2: Your channel (owner's ask, 1.8)

The owner's words: let people pay for ads on their videos, improve the views graph, hire an editor, and make the video and channel side feel like its own part of the game.

## 1. Studio: the channel's own home

- A new PC app, **VidTube Studio** (in App Installer, after VidTube; cheap). It is the channel's dashboard. VidTube stays where you upload and watch.
- Tabs: **Overview**, **Videos**, **Promote**, **Team**.
- **Overview:** subscribers, total views, video pay today and this week, a 30-day chart (views as bars, pay as a line), the next award and how far off it is, and the channel's best video.
- **Videos:** every uploaded video in a list you can sort (newest, most views, best pay), each with its own chart.
- Phone: Studio opens as its own page like the other apps; PC: a window, with the chart wide.
- Earn's video line and Stats keep working as they are.

## 2. Promote a video (ads, paid with in-game cash)

- From Studio or a video's page: **Promote**, with three sizes (Small, Medium, Big). The price scales with your income, so it stays a real choice all game.
- A promotion runs for a set time (for example 24 hours) and brings extra views in that window, shown as a shaded band on the video's chart.
- Extra views bring subscribers and ad pay like any views. **Results vary (owner's call):** some promotions boost a video a lot, some barely do; the card shows a range, not a promise. On average a promotion can pay for itself over time (through its views and the subscribers it brings), but never quickly, and never as a sure thing. One promotion per video at a time, and a daily cap. The cheat-finder checks it can't be farmed.
- **Nothing here costs real money.** It is in-game cash, like every other buy. No "watch an ad" anything.
- The card says plainly what you get: "About 40K extra views over 24 h".

## 3. The views chart, improved

- A real chart on every video: views per hour (or per day for older videos) as bars, the running total as a line, a dashed line for what's still to come, and the promotion window shaded.
- Tap or hover a bar to read its number and time. Axis labels in plain numbers (1K, 10K).
- The same chart style on Studio's Overview for the whole channel.
- Every number on it is the number the game uses (a test compares them).

## 4. Hire an editor (Team)

- **Team** tab: hire a video editor. They edit your recordings for you, one at a time, while you are away.
- Three editors to choose from (Junior, Skilled, Pro): faster and better ones cost more. Each has a wage an hour, taken from video pay (never below zero: if the channel earns less, the wage comes from cash and the card warns you).
- An editor's work is a little weaker than yours at your best: they use their own skill, not yours, and never the best effects. Your own skill still grows only from your own edits.
- You can let them go any time. Rebirth: the team resets with the PC.
- The pacing robot must show this is a convenience, not a shortcut: the keen creator robot with an editor stays within a few hours of the one without.

## 5. Channel goals

- Small channel milestones in Studio (first 10K views in a day, 10 videos, a promoted hit, your first editor). They pay golden suns or nothing, never cash multipliers.

## 6. Rules for building it

- New saved fields (promotions, team) get load defaults, a migrate step and the next save version, together with the map's.
- The pacing robot runs before and after (seeds 1, 2, 3, 40 days, and the keen creator). Completion 90% must not come sooner by more than about 0.3 days.
- A cheat-finder play-tester checks promotions and the editor ("can I promote my way to free money?", clock tricks, rebirth).
- Phone sizes from 320 wide, sideways and the PC, all checked.

---

# Part 3: Better recording mini-games (owner's ask, 1.8)

The owner's words: make the video mini-games fun, never impossible, and less like a chore.

- **Fair:** every game can be won by a normal player on a phone. A simulated player with human reaction times (about 250 ms, with wobble) scores well; a perfect score is hard but possible. Calm stays as the easier switch.
- **Fun:** clear feedback on every tap (a pop, a tick, a short sound), a combo or streak that builds, a little juice on a great hit, and a clear result line ("Great take: 88").
- **Short:** a round is short, and a video records fewer rounds by default. Never a long grind of the same tap.
- **Variety:** each game has a twist that appears as you play, so rounds don't feel the same.
- **Not a chore:** after a strong take you can **Keep this style** for the next recording, and Quick record stays for after 20 videos.
- **Same money:** the score still means the same quality: a keen player's average take lands where it did in 1.7 (the pacing robot's keen creator records at 85), so pay doesn't jump.
- Tested on every phone size, sideways and the PC, with touch wobble; reduced motion respected.
- **Look, in depth:** each game gets its own scene in Sol's style (dark teal, one red sun, pale lines): a real camera viewfinder with a frame and REC light, a lens and a depth-of-field blur for Focus pull, a lit set for Lighting, a mixing desk with meters for Sound check, a timeline with a playhead for Cut on the beat. Smooth motion, soft glows on hits, a clear target, and nothing cluttered.
- **Controls that feel good on both:**
  - Phone: big tap areas (the whole game area where it makes sense), a tap counts on press (not release), drag where dragging fits (focus, levels), and touch wobble never misfires. Nothing important under a thumb.
  - PC: Space or a click for taps, the mouse for drags, arrow keys where a slider fits, and a key hint on screen. Clicks never fall through to the window behind.
  - Input lag is checked: a tap's timing is measured from the press, not the next frame.

---

# Part 2b: Viral score and a starter boost (owner's ask, 1.8)

The owner's words: a viral score on videos (luck decides if it goes viral, but things you do improve the chance), a little boost for the first 2 or 3 videos, and make the channel feel like its own game.

## Viral score
- Every video shows a **Viral chance** before you upload (for example "Viral chance 6%"), and a breakdown of what feeds it, each with a tick or a hint:
  - take quality (the mini-game score and the edit)
  - topic trending today
  - title and thumbnail that fit the topic
  - length that suits the topic
  - posting streak (uploaded on recent days)
  - a promotion running
  - channel size (a small lift for small channels, so new players get a shot)
- On upload, luck decides. A viral video gets a clear moment: a "Going viral" badge, a views spike on its chart, a toast (never a pop-up that blocks), and a note in Studio.
- Fair numbers: a careless video sits near 1 to 2%, a well-made one around 5 to 8%, everything right about 12 to 15%, never above a hard cap. Pay from a viral hit stays limited as it is now (`VID_VIRAL_PAY`), so a viral hit means subscribers and fame more than cash.
- The average viral rate for the robot's keen creator should stay close to 1.7's 4%, or the pacing robot shows the change is small (90% day within about 0.3 days).
- The game number behind the chance is the one shown (a test compares them).

## Starter boost
- Your first 3 uploads get a welcome boost to views, likes and subscribers (for example x3, x2, x1.5), shown on the video ("New channel boost").
- Once per save. A rebirth doesn't give it again (the channel keeps a fifth of its subscribers anyway).
- Old saves that already have 3 or more videos don't get it.

## Its own game
- Studio's Overview becomes the channel's home: level-like progress to the next award, today's trend, your streak, viral hits so far, best video, and channel goals.
- Channel goals grow with it (first viral hit, a 7-day posting streak, 1M views on one video), paying golden suns or nothing, never cash multipliers.

---

# Part 4: Calmer crypto moods (owner's call, 1.8)

- Fair coins stay (no free money), but the market moods swing less, so coins drift down more slowly. Measured with market_test and the long-run table in BALANCE.md (Bitcoin and a middling coin at 60, 90 and 180 days, before and after), the spread check still at or under its limit, and the "About N% a day" label re-measured.

---

# Part 5: Cheaper power and the Bot Trader (owner's ask, 1.8)

## Power cost
- The owner's call: remove the mining power cost or make it really low. It becomes very small (about 5% of what you mine at the base power supply, and less with power supply levels), so mining feels like yours. The power supply part still helps (it cuts the small cost and raises the cap), or changes to something useful if a cut no longer matters.
- The pacing robot runs before and after: 90% must not come sooner by more than about 0.3 days. If mining gets too strong, its cap does the balancing, not the power cost.

## Bot Trader (in Stocks)
- A **Bot Trader** card in the Stocks app. You **deposit** cash into the bot's own balance; it buys and sells shares by itself from that balance. You can **withdraw** any time (all or part).
- It shows: balance, profit or loss since you started, today's change, a chart of its balance, and its last few trades ("Bought 120 Norvale Energy"). It uses the real share market and the real spread, so its trades are real trades.
- **Results go up and down.** On average it earns a modest return, a bit better than leaving cash in the bank and well below what companies earn. It can have losing days and losing weeks, but a hard **safety net** stops it losing more than a set share of its balance in a day (it pauses and says so).
- **Bots to buy (owner's call: better bots cost more):** a starter bot is cheap; better bots (for example Starter, Pro, Elite, Quant) cost much more each step, with prices that scale with your progress, so the best bot is a late-game goal. A better bot has a slightly higher average and a steadier balance, never a sure win.
- **Upgrades** (paid with in-game cash, dearer at each level):
  - **Strategy:** Careful, Balanced, Bold: higher average return comes with bigger swings.
  - **Safety net:** stops losses sooner (smaller worst day).
  - **Research:** slightly better picks (a small lift in the average).
  - **Size:** raises how much the bot can manage. There is always a cap tied to your income, so the bot can never be a money printer.
- Rules that keep it fair: no trading on news it can't see, no edge from closing and reopening the game, no gain from clock tricks, and the bot's average return stays below companies at every stage. A rebirth pays its balance back to you first.
- The cheat-finder play-tester checks deposits, withdrawals, upgrades, clock tricks and rebirth.
- Phone and PC both: on a computer the bot has its own panel in the Stocks window.

---

# Part 2c: Brand deals in Mail (owner's ask, 1.8)

- Brand deals arrive as emails from made-up companies (no real brands): "We need a Gaming video by Friday. £X on delivery."
- **Accept** or **Decline**. An accepted deal becomes a task shown in Mail and Studio.
- Upload a matching video, then go back to Mail and tap **Claim** to get paid (a toast and the Mail dot say when it's ready). A missed deadline just expires.
- **Delete** any email, or clear old ones. Deleting an unclaimed deal asks first.
- Pay stays inside the current sponsor rules; the pacing robot checks it.

---

# Part 6: Make the PC yours (owner's ask, 1.8)

- **Resize windows** (computer): drag any edge or corner, with a sensible smallest size per app and never off the screen. Double-click the title bar to maximise and back. Sizes are remembered.
- **Move desktop icons** (phone and computer): drag an icon to a new spot; it snaps to a tidy grid and never overlaps another. On a phone a long press picks it up, so scrolling and taps still work. "Tidy icons" puts them back in order.
- **Wallpapers:** a new **Personalise** app (free, built in) with wallpapers to buy with in-game cash: a few free ones, more that cost more as they get fancier, all in Sol's style (dark teal and one red sun, made-up scenes, no brands). Also a choice of accent for the taskbar. Cosmetic only: no money or speed from them.
- Old saves keep their layout; everything new has a safe default.
