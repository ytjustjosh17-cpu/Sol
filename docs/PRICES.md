# Prices that grew with your wealth (1.12.x)

Owner: "Too much stuff's price scales with the value of everything else. The PC apps to install should just be one set price. For other things, find all that stuff and figure out a good price."

Every price here used to be "hours of income" (or of mining), with a floor. Now each is one set price in `data.gd`, or a set price a level. A test (`smoke_test` `_fixed_prices`) checks every one is its Data number, that a far bigger income moves none of them, and that a buy pays exactly the price shown.

Left alone (normal idle design): prices that grow with how many of that thing you own, such as company units, expansions, levels, graphics cards, Head office, homes, property, megaprojects and the rebirth tree.

## How the old prices were worked out

"Income" below is reward income (company income plus rent, no short boosts). The robot's numbers give rough pairs: £1M net worth is about £30K an hour, £1B about £30M, £1T about £25B, £1Qa about £6T. £0 means the floor.

## Before and after

| Thing | Old formula | At £0 | £1M | £1B | £1T | £1Qa | Now |
|---|---|---|---|---|---|---|---|
| The PC | 0.5 h, at least £500 | £500 | £15K | £15M | £12B | £3T | **£500** (after a rebirth £2K, as before) |
| Stocks app | 1 h, at least £15K | £15K | £30K | £30M | £25B | £6T | **£15K** |
| Coin Wallet app | 1 h, at least £15K | £15K | £30K | £30M | £25B | £6T | **£15K** |
| Crypto Miner app | 2 h, at least £40K | £40K | £60K | £60M | £50B | £12T | **£40K** |
| Speed Test app | 0.25 h, at least £2K | £2K | £7.5K | £7.5M | £6.2B | £1.5T | **£2K** |
| Camera app | 1 h, at least £500 | £500 | £30K | £30M | £25B | £6T | **£1K** |
| Video Editor app | 1.5 h, at least £750 | £750 | £45K | £45M | £38B | £9T | **£2.5K** |
| VidTube app | 1.5 h, at least £750 | £750 | £45K | £45M | £38B | £9T | **£5K** |
| VidTube Studio app | 0.5 h, at least £10K | £10K | £15K | £15M | £12B | £3T | **£10K** |
| Landfall app | 0.5 h, at least £5K | £5K | £15K | £15M | £12B | £3T | **£5K** |
| Market Watch app (coming soon) | 2 h, at least £50K | £50K | £60K | £60M | £50B | £12T | **£50K** |
| Broadband | 0.5 h, at least £5K | £5K | £15K | £15M | £12B | £3T | **£5K** |
| Fibre | 2 h, at least £50K | £50K | £60K | £60M | £50B | £12T | **£50K** |
| Full fibre | 6 h, at least £500K | £500K | £500K | £180M | £150B | £36T | **£500K** |
| Gigabit | 12 h, at least £5M | £5M | £5M | £360M | £300B | £72T | **£5M** |
| Processor (Faster chips), 5 levels | 8 h of mining x 1.8^level x 0.55, at least £27.5K | £28K | £28K | £20M | £17B | £4T | **£25K, £50K, £100K, £1B, £1T** |
| Cooling, 3 levels | 3 h of company income x 2^level x 0.55, at least £55K | £55K | £55K | £50M | £41B | £9.9T | **£250M, £5T, £100T** |
| Power supply, 3 levels | 6 h of mining x 2^level x 0.55, at least £44K | £44K | £44K | £15M | £12B | £3T | **£1M, £100M, £10B** |
| Memory, 2 levels | 4 h x 2^level x 0.55, at least £27.5K | £28K | £66K | £66M | £55B | £13T | **£25K, £100K** |
| Storage, 5 levels | 2 h x 1.8^level x 0.55, at least £16.5K | £16K | £33K | £33M | £28B | £6.6T | **£15K, £50K, £250K, £500K, £1B** |
| Webcam and mic, 5 levels | 3 h x 1.9^level x 0.55, at least £22K | £22K | £50K | £50M | £41B | £9.9T | **£25K, £75K, £500K, £1B, £100B** |
| Harbour wallpaper | 0.5 h, at least £25K | £25K | £25K | £15M | £12B | £3T | **£50K** |
| Towers wallpaper | 1 h, at least £75K | £75K | £75K | £30M | £25B | £6T | **£1M** |
| Starry night wallpaper | 2 h, at least £200K | £200K | £200K | £60M | £50B | £12T | **£50M** |
| Sun grid wallpaper | 4 h, at least £600K | £600K | £600K | £120M | £100B | £24T | **£5B** |
| Eclipse wallpaper | 8 h, at least £2M | £2M | £2M | £240M | £200B | £48T | **£500B** |
| Starter bot | 1 h, at least £25K | £25K | £30K | £30M | £25B | £6T | **£1M** |
| Pro bot | 6 h, at least £2M | £2M | £2M | £180M | £150B | £36T | **£1B** |
| Elite bot | 24 h, at least £1B | £1B | £1B | £1B | £600B | £144T | **£1T** |
| Quant bot | 80 h, at least £1T | £1T | £1T | £1T | £2T | £480T | **£100T** |
| Bot Strategy, 2 levels | 2 h x 4^level, at least £50K | £50K | £60K | £60M | £50B | £12T | **£5M, £1B** |
| Bot Safety net, 3 levels | 2 h x 3^level, at least £50K | £50K | £60K | £60M | £50B | £12T | **£5M, £100M, £5B** |
| Bot Research, 3 levels | 4 h x 4^level, at least £100K | £100K | £120K | £120M | £100B | £24T | **£10M, £1B, £100B** |
| Bot Size, 3 levels | 3 h x 4^level, at least £75K | £75K | £90K | £90M | £75B | £18T | **£10M, £1B, £100B** |

Old prices for things with levels are level 1. Processor and power supply were priced from mining (about 15% of company income), so their columns are rough.

## How the new prices were picked

- The robot (normal, keen creator, greedy miner) logged the day of each first buy and what it paid. Early buys keep about what it paid then: mostly the old floor, so the first days play the same.
- Things that matter all game got a few round tiers from early to late: later processor and cooling levels, webcam 4 and 5, storage 5, the better bots and their upgrades, and wallpapers (cosmetic goals from about day 1 to day 14).
- Rough guide to when each is in reach (normal robot): £1M about day 1.5, £1B day 6, £1T day 13, £100T day 17.

## Kept on purpose

| Thing | Why it still follows income |
|---|---|
| Promotions (Studio) | The price is half what the extra views are worth at that video's own pay. A fixed price would be useless late or a money machine early. |
| Service and restock | A share of that one company's own income, which grows with its units: like the "how many you own" prices. |
| Editor wages | A cut of income an hour, like a manager's cut. A fixed wage would trap a new channel early and be free late. |
| Casino bet sizes (reference bet, jackpot minimum bet, bonus buys) | About how big a bet is, not a price. There is no bet limit: any bet up to your chips. |
| Loan, savings and fixed-term limits, the bot's size limit | How much you may borrow, save or have managed, not a price. |
| Rewards (goals, calendar, days played, Landfall pay, the wheel, medals) | Pay, not prices: they must keep up so they stay worth having. |
| The 1.7 refund of old miner upgrades | Paid once to 1.6 saves at the old price; `MINER_UPS` keeps the old numbers for it. |
