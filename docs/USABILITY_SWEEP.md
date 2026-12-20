# Usability sweep (1.11.12)

The owner's example: on a phone "you can't claim the 2x because it doesn't let you scroll down", and "some of the PC apps on mobile are unusable because you can't scroll down". This sweep looked for every place a player can't reach, scroll to or tap something, on phones (320 x 568, 360 x 640, 390 x 844, 430 x 932, sideways 844 x 390, tablet 768 x 1024) and on a computer (1024 x 640, 1366 x 768, 1920 x 1080).

How: real input, not pictures. `tests/reach_test.gd` (see TESTING.md, Reachability) scrolls to every visible button, hit-tests a finger at its centre, drags every list with a finger and taps every safe button, auditing what opens. Four helpers swept by area (Earn and Business; Invest and every PC app; Bank, Goals, Profile, Settings and the Casino; the computer's shell with mouse, wheel and keys) in £0, £736B and £999Qa states and at Extra text.

## Found and fixed

Shipped in v1.12.0 (1 to 11) and v1.12.1 (12 and 13).

| # | Bug | Where / size | Fix |
|---|---|---|---|
| 1 | A drag that started on a card, a Segmented, a header or a spacer did not scroll the list: Landfall's home (so "Start x2" could not be reached), Coin Wallet, Stocks, Miner, Camera, Studio, Pip, My Computer, Speed Test, and pages (Goals, Bank, Settings, Saves, Casino, Achievements, Rivals, Records, Stats, a company, a coin, Items, Megaprojects) | every phone size | Godot's plain Control and PanelContainer take every touch (mouse_filter STOP). Kit now switches them to PASS inside any ScrollContainer (`Kit._let_drags_through`, meta `keep_stop` opts out); they still get their own input first |
| 2 | PC desktop icons that did not fit ran off the right edge (Market Watch, half of a column) | 320 x 568, 360 x 640 | The icon area scrolls; columns grow down when the desktop is full (`PcShell.icon_grid`) |
| 3 | Start menu: Market Watch and Turn off cut off | 320 x 568; sideways at Extra text; computer 1024 x 640 and 1366 x 768 | The apps scroll in their own list, Turn off pinned at the foot (`PcStartMenu.build`); on a computer the wheel scrolls it and no longer closes it |
| 4 | My Computer's tap areas overlapped: CPU, RAM and the camera took other parts' taps | sideways 844 x 390 | The case picture never shrinks under 0.8 on a phone, so the 48 unit tap areas no longer overlap |
| 5 | Autoplay's pop-up: Close off the screen | sideways 844 x 390 | When the buttons are too many to pin under a scrolling pop-up they scroll with it (`Kit._scroll_tall`) |
| 6 | A maximised PC window's Close did nothing (the corner secret spot sat on top) | computer, every size | The corner spot sits under the windows |
| 7 | Sun Forge: Auto, Spin and Quick under the tab bar with no way to scroll | 320 x 568 at Large and Extra text (and 360 x 640 at Extra) | A casino table that is taller than its page scrolls (`CasinoGame._fit_scroll`); one that fits still never scrolls while you play |
| 8 | Video poker: the page wider than the screen, Max cut off | 320 x 568 and 360 x 640 at Extra text | The cards size to the column on a phone (`_fit_phone_cards`, 44 to 64) and the bet bar tightens its gaps (`BetBar._fit_narrow`) |
| 9 | Rename a game and Restore from cloud: the button under the phone keyboard, and Enter did nothing | phones | Enter (`text_submitted`) is Save or Continue |
| 10 | Rivals: the pinned "You" row covered the last one or two rivals | sideways, small phones | Room under the list for the pin |
| 11 | The jackpot show: Android Back left the game behind it | phones | The show is on Kit's pop-up stack: Back and Esc skip it |
| 12 | Head office hard to find (only inside More) | phones | A Head office row on Business, always in view, with the next price as a chip when affordable |
| 13 | Greyed buttons only shook when tapped: company +1 at full, Expand, the next upgrade, a coin's Sell when all locked | phones, low cash | `Page.button` says why in a toast (`Page.say_why`, meta `why`); the pages give their reasons |

## Checked and fine

- Earn: the away card's Claim at every size (fresh and £999Qa, Extra text), the tray tiles (Level, Boost, Auto), tower taps sideways, the golden sun, the Goals claim list and Claim all; no celebration, toast or confetti ever took a tap.
- Business: ×2 income Start, the More sheet, + New, Megaprojects, a company's Expand, Sell, Manager, units and Service.
- Bank, Goals, Profile's views, the Rebirth map (pan, zoom, nodes, the Rebirth confirm), Settings (Text size applies at once), Saves and Items at every size; the Casino lobby and all 12 games played round after round with wobbly taps, every bet, info, bonus and jackpot sheet closing by tap outside and by Back; the Bank's slider and typed amounts.
- Every PC app at every phone size with sheets inside sheets, fresh and rich, at Extra text; Studio's tabs; trade and confirm sheets open, scroll and close; Landfall's Start x2 by finger drags and a tap.
- The computer: every section at four sizes in three money states; every sheet; the Casino lobby and all 12 games (Esc back each time); Bank sheets take typing; keys 1 to 9, F1, Esc; Settings' sliders; PC windows drag, maximise, minimise and come back; the wheel scrolls every list.

## Left as they are

- A tap straight after a pop-up closes lands on its fading shadow (about 0.2 s) and does nothing. Kept on purpose: it is the double-tap guard (a second tap on an alert's Keep must not hit Reset game under it; `scroll_test`).
- A computer with 14 or more PC windows open: the taskbar buttons at their least width no longer fit at 1024 x 640 (Esc and Start still reach every window). Rare; noted for later.
- The phone trade sheet's amount box: the keyboard's Enter doesn't buy or sell (a trade stays one deliberate tap on its button; the sheet already lifts above the keyboard).
- A PC window dragged low can hang under the taskbar until dragged back (as on a real desktop; a resize or a new desktop size brings it back).
