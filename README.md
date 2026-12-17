<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo/sol-lockup-on-dark.png">
    <img src="docs/logo/sol-lockup-on-light.png" width="300" alt="Sol">
  </picture>
</h1>

An idle tycoon game I made for myself, for Android, Windows and the browser. Tap the tower, grow companies, trade made-up shares and coins, buy property and build a holding company. It takes weeks, not days.

<p align="center">
  <img src="docs/screenshots/readme/hero.png" width="760" alt="Three screens of Sol: the tower on Earn, a taxi company, and the casino lobby">
</p>

## What's in it

- 19 companies to buy, expand and upgrade
- Shares, property, a bank with loans, and a PC with apps for coins, mining and videos
- Rebirth for points and a tree of 669 upgrades that stay
- A casino with 12 games, played with in-game chips only
- Goals, a daily gift, rivals, achievements and secrets
- Cloud save: one code moves your game between phone, PC and browser

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/readme/01c_earn_city.png" width="240" alt="Earn: the tower, your cash and the next step"><br><sub>Tap the tower</sub></td>
    <td align="center"><img src="docs/screenshots/readme/03_taxi.png" width="240" alt="A taxi company"><br><sub>Grow each company</sub></td>
    <td align="center"><img src="docs/screenshots/readme/15_goals.png" width="240" alt="Goals and the rewards calendar"><br><sub>A gift each day</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/readme/06_invest_shares.png" width="240" alt="Invest: your shares and the market"><br><sub>Shares, property, coins</sub></td>
    <td align="center"><img src="docs/screenshots/readme/36_casino.png" width="240" alt="The casino lobby"><br><sub>In-game casino</sub></td>
    <td align="center"><img src="docs/screenshots/readme/33_rebirth_tree.png" width="240" alt="The rebirth tree"><br><sub>669 upgrades that stay</sub></td>
  </tr>
</table>

## Play it

- **Android:** `Sol.apk` from [Releases](../../releases). Update from Profile in the game.
- **Windows:** `Sol.exe` from [Releases](../../releases). One file, nothing to install. It updates itself.
- **Browser:** **https://sol-server-zeta.vercel.app**

<p align="center">
  <img src="docs/screenshots/readme/desktop_01_earn.png" width="760" alt="Sol on a computer: the Earn page"><br>
  <sub>The PC has its own layout for mouse and keyboard</sub>
</p>

What changed recently is in [CHANGELOG.md](CHANGELOG.md).

## Please read

**I made this game for myself. It isn't meant for anyone else.** It was mostly built with AI help and hasn't been checked for security. It may have bugs or lose progress. Use it at your own risk (see [LICENSE](LICENSE)). There's no support.

There's no real money, no real shares and no real crypto. Companies and places are made up; coin prices are a simulation. No ads, no payments, no accounts.

## Safety

- Every `Sol.apk` and `Sol.exe` is built by GitHub Actions from this repo, with a signed stamp: `gh attestation verify Sol.apk -R ytjustjosh17-cpu/Sol`
- Each release lists the files' SHA-256 and a VirusTotal link. The in-game update checks the SHA-256 too.
- Windows may show "Windows protected your PC" because the file isn't paid-signed. Choose More info, then Run anyway, only for a `Sol.exe` from Releases.
- Android warns about apps not from the Play Store. Only install `Sol.apk` from Releases.

Android permissions:

| Permission | Why |
|---|---|
| Internet | Check this repo's releases for updates |
| Vibrate | Tap feedback (can be turned off) |
| Network state | Wait for Wi-Fi before updating |
| Install apps | Install a new `Sol.apk` from Releases |

## Privacy

Your save stays on your device. Nothing about you is collected or sent. The only network use is checking for updates and, if you turn it on, cloud save.

## Built with

[Godot](https://godotengine.org) 4.4 (MIT); [Switzer](https://www.fontshare.com/fonts/switzer) and [Tanker](https://www.fontshare.com/fonts/tanker) (ITF Free Font License, downloaded at build time); [Inter](https://github.com/rsms/inter) (OFL); [Phosphor](https://github.com/phosphor-icons/core) icons (MIT); [cryptocurrency-icons](https://github.com/spothq/cryptocurrency-icons) (CC0); casino sounds from Kenney and OpenGameArt (CC0). Full texts are in Settings > Licences.

Developers: start with [CLAUDE.md](CLAUDE.md).

## Licence

Copyright (c) 2026 the repository owner. All rights reserved.
You can read the code here, but you may not copy, change, share or sell it, or any part of it, without written permission.
Third-party parts keep their own licences, listed above.
