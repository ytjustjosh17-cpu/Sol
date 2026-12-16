# Design review coverage (1.11.5, phone and tablet)

Every non-casino screen of the phone build (the shots in `game/tests/screenshot.gd`), looked at by a vision reviewer at five sizes, then fixed and looked at again. Before and after pictures of the main changes are in `docs/screenshots/review-1.11.5/`.

- **verified**: rendered and reviewed, nothing real found (or only minor polish).
- **fixed**: a real problem was found at that size and fixed; the after picture was checked again.
- **by design**: flagged again on recheck, kept on purpose (a list that scrolls under the tab bar fade, a name allowed two lines, the twist banner over a mini-game's hint for a few seconds).
- **fixed (2)**: a tablet or window layout problem found by the second review (768 x 1024, 800 x 600) and fixed in the tablet round (1.11.6).
- **casino**: owned by the casino work, not reviewed here. **PC only**: the shot exists only on a computer (Settings' tabs).

All 22 sizes in `game/tests/devices.json` (phones 280 to 480 wide, folds, tablets, sideways, split screens) were rendered (`tools/shots.sh --devices`) and are checked on every run by `devices_test` (strict: nothing off screen, cut off or under 48 units, safe areas). Money states are checked by `fit_test` (fresh £0, £736B, £999Qa at 320 wide).

| Screen | 320 x 568 | 390 x 844 | 430 x 932 | 768 x 1024 | 800 x 600 |
|---|---|---|---|---|---|
| 01_earn | verified | verified | verified | verified | verified |
| 01b_earn_service | fixed | verified | verified | verified | verified |
| 01c_earn_city | verified | verified | verified | verified | verified |
| 01d_spend_sheet | verified | verified | verified | fixed (2) | fixed (2) |
| 01e_spend_done | verified | verified | verified | verified | verified |
| 01f_earn_next_step | verified | verified | verified | verified | verified |
| 02_business | fixed | verified | verified | verified | verified |
| 02b_business_worn | verified | verified | verified | verified | verified |
| 02c_business_badges | verified | verified | verified | verified | verified |
| 02c_business_casino | casino | casino | casino | casino | casino |
| 03_taxi | fixed | verified | verified | fixed (2) | fixed (2) |
| 03b_manager | fixed | verified | verified | verified | verified |
| 03c_taxi_condition | verified | verified | fixed | verified | verified |
| 03d_shipping_twist | fixed | verified | verified | verified | verified |
| 03d_shop_twist | fixed | verified | verified | fixed (2) | fixed (2) |
| 03e_casino | casino | casino | casino | casino | casino |
| 03e_construction_twist | fixed | verified | verified | verified | verified |
| 03e_factory_twist | verified | verified | verified | verified | verified |
| 03e_shipping_running | fixed | verified | verified | verified | verified |
| 03e_shop_restock | fixed | verified | verified | verified | verified |
| 03f_casino_edge | casino | casino | casino | casino | casino |
| 03f_shop_gold | verified | verified | verified | verified | verified |
| 03g_shop_full | verified | verified | verified | verified | verified |
| 04_new_business | verified | verified | verified | fixed | verified |
| 04b_open_sheet | verified | verified | verified | verified | verified |
| 05_mergers | fixed | verified | verified | fixed (2) | fixed (2) |
| 05b_head_office | fixed | verified | verified | fixed (2) | fixed (2) |
| 05c_head_office_away_full | verified | verified | verified | verified | fixed |
| 06_invest_shares | fixed | fixed | verified | verified | verified |
| 06a_invest_pc_card | verified | verified | verified | fixed (2) | fixed (2) |
| 06b_invest_reinvest | fixed | fixed | verified | verified | verified |
| 07_invest_property | by design | verified | verified | fixed (2) | fixed (2) |
| 07b_property_buy | fixed | verified | verified | verified | verified |
| 07c_property_mine | by design | verified | verified | verified | verified |
| 08_invest_crypto | by design | verified | verified | verified | verified |
| 09_coin | verified | verified | verified | fixed (2) | fixed (2) |
| 09b_coin_staking | verified | verified | verified | verified | verified |
| 09c_share | verified | verified | verified | fixed (2) | fixed (2) |
| 09d_news | fixed | fixed | fixed | fixed | verified |
| 09e_sell | fixed | verified | verified | fixed (2) | fixed (2) |
| 09f_coin_candles | verified | verified | verified | verified | verified |
| 09f_convert | fixed | verified | verified | verified | verified |
| 09g_buy | verified | verified | verified | verified | verified |
| 09h_lock | fixed | verified | verified | verified | verified |
| 09i_share_two_sectors | verified | verified | verified | verified | verified |
| 10_property | verified | fixed | fixed | fixed (2) | fixed (2) |
| 11_items | verified | verified | verified | verified | verified |
| 12_collection | verified | verified | verified | verified | verified |
| 13_profile | verified | verified | verified | verified | verified |
| 13b_profile_end | verified | verified | verified | verified | verified |
| 14_achievements | by design | by design | by design | fixed (2) | fixed (2) |
| 15_goals | verified | verified | verified | verified | verified |
| 15b_goals_month | verified | verified | verified | verified | verified |
| 15c_goals_event | fixed | fixed | fixed | fixed | verified |
| 16_confetti | verified | verified | verified | verified | verified |
| 17_rivals | fixed | fixed | verified | verified | verified |
| 17b_records | verified | verified | verified | fixed (2) | fixed (2) |
| 17c_records_runs | verified | verified | verified | verified | verified |
| 18_deal | by design | fixed | verified | verified | verified |
| 19_manager | fixed | fixed | fixed | verified | verified |
| 22_combo | fixed | verified | verified | verified | verified |
| 23_settings | verified | verified | verified | fixed | fixed |
| 23a_settings_smart | verified | verified | verified | verified | verified |
| 23b_backup | verified | verified | verified | verified | verified |
| 23c_stats | by design | by design | by design | fixed (2) | fixed (2) |
| 23d_settings_graphics | PC only | PC only | PC only | PC only | PC only |
| 23e_settings_sound | PC only | PC only | PC only | PC only | PC only |
| 23f_settings_game | PC only | PC only | PC only | PC only | PC only |
| 23g_settings_keys | PC only | PC only | PC only | PC only | PC only |
| 23h_key_sheet | PC only | PC only | PC only | PC only | PC only |
| 23j_saves | verified | verified | verified | fixed (2) | fixed (2) |
| 24_sorted | fixed | fixed | fixed | verified | verified |
| 25_whats_new | by design | verified | verified | fixed (2) | fixed (2) |
| 26_sound_pick | verified | verified | verified | verified | verified |
| 28_synergies | fixed | fixed | fixed | verified | verified |
| 29_crit_buffs | verified | verified | verified | fixed (2) | fixed (2) |
| 30_mining | fixed | fixed | verified | fixed | verified |
| 30b_one_miner | by design | verified | verified | fixed (2) | fixed (2) |
| 31_crypto_mining | by design | fixed | verified | fixed (2) | fixed (2) |
| 32_mine_pick | fixed | fixed | verified | verified | verified |
| 33_rebirth_tree | fixed | verified | verified | fixed (2) | fixed (2) |
| 33b_rebirth_first | fixed | verified | verified | verified | verified |
| 33c_rebirth_confirm | fixed | verified | verified | verified | verified |
| 33d_tree_complete | by design | verified | verified | verified | verified |
| 33e_tree_far | fixed | verified | verified | verified | verified |
| 33f_rebirth_spend | by design | verified | verified | verified | verified |
| 33g_spend_sheet | fixed | verified | verified | verified | verified |
| 33h_mastery | fixed | verified | verified | fixed (2) | fixed (2) |
| 33i_rebirth_details | by design | fixed | fixed | verified | verified |
| 33j_rebirth_help | verified | verified | verified | verified | verified |
| 34_tree_node | fixed | fixed | fixed | verified | verified |
| 35_casino_locked | casino | casino | casino | casino | casino |
| 36_casino | casino | casino | casino | casino | casino |
| 36b_casino_stats | casino | casino | casino | casino | casino |
| 37_slots | casino | casino | casino | casino | casino |
| 37b_sun_forge | casino | casino | casino | casino | casino |
| 38_roulette | casino | casino | casino | casino | casino |
| 38b_sicbo | casino | casino | casino | casino | casino |
| 39_blackjack | casino | casino | casino | casino | casino |
| 39b_wheel | casino | casino | casino | casino | casino |
| 39c_video_poker | casino | casino | casino | casino | casino |
| 39c_wheel_won | casino | casino | casino | casino | casino |
| 39d_crash | casino | casino | casino | casino | casino |
| 39e_plinko | casino | casino | casino | casino | casino |
| 39f_races | casino | casino | casino | casino | casino |
| 39g_tower | casino | casino | casino | casino | casino |
| 40_relics | fixed | verified | verified | verified | verified |
| 41_frontier | fixed | verified | verified | fixed (2) | fixed (2) |
| 42_isles | by design | verified | verified | fixed (2) | fixed (2) |
| 43_night | casino | casino | casino | casino | casino |
| 44_rain_dusk | verified | verified | verified | verified | verified |
| 45_fog_morning | verified | verified | verified | verified | verified |
| 46_home | fixed | fixed | fixed | verified | verified |
| 47_guide | fixed | fixed | fixed | fixed (2) | fixed (2) |
| 48_bank | fixed | fixed | verified | verified | verified |
| 48b_bank_borrow | fixed | verified | verified | verified | verified |
| 48c_bank_auto | fixed | verified | verified | verified | verified |
| 48d_earn_auto | verified | verified | verified | fixed | verified |
| 49_away_loan | fixed | verified | verified | verified | verified |
| 70_pc_boot | verified | verified | verified | verified | verified |
| 71_pc_desktop | fixed | verified | verified | verified | verified |
| 72_pc_start | fixed | verified | verified | verified | verified |
| 73_pc_installer | fixed | verified | verified | verified | verified |
| 74_pc_computer | fixed | verified | verified | verified | verified |
| 75_pc_speed | fixed | verified | verified | fixed (2) | fixed (2) |
| 76_pc_notes | verified | verified | verified | verified | verified |
| 77_pc_bin | verified | verified | verified | verified | verified |
| 78_pc_upload | verified | verified | verified | verified | verified |
| 79a_pc_personalise | verified | verified | verified | verified | verified |
| 79b_pc_wall_night | verified | verified | verified | verified | verified |
| 79c_pc_icons | fixed | verified | verified | verified | verified |
| 80_pc_stocks | fixed | fixed | verified | fixed (2) | fixed (2) |
| 81_pc_wallet | verified | verified | verified | verified | verified |
| 82_pc_miner | verified | verified | verified | verified | verified |
| 83_pc_stocks_share | by design | verified | verified | verified | verified |
| 84_earn_refund | verified | verified | verified | verified | verified |
| 85_invest_pc_card | verified | verified | verified | fixed (2) | fixed (2) |
| 86_earn_buy_pc | verified | verified | verified | verified | verified |
| 87_pc_buy | verified | verified | verified | verified | verified |
| 90_vid_camera | fixed | by design | verified | verified | verified |
| 91_take_beat | by design | verified | verified | fixed (2) | fixed (2) |
| 91_take_focus | by design | verified | verified | fixed (2) | fixed (2) |
| 91_take_light | verified | verified | verified | verified | verified |
| 91_take_result | fixed | fixed | fixed | verified | verified |
| 91_take_sound | verified | verified | verified | verified | verified |
| 91_take_steady | verified | verified | verified | verified | verified |
| 91_take_take | verified | verified | verified | verified | verified |
| 91_vid_take | verified | verified | verified | fixed (2) | fixed (2) |
| 92_vid_editor | verified | verified | verified | verified | verified |
| 93_vid_editor_more | verified | verified | verified | verified | verified |
| 94_unlock_chip | verified | verified | verified | fixed (2) | fixed (2) |
| 94_vid_tube | fixed | by design | by design | verified | verified |
| 95_unlock_new | verified | verified | verified | verified | verified |
| 95_vid_tube_more | verified | verified | verified | verified | verified |
| 96_property_locked | verified | verified | verified | fixed (2) | fixed (2) |
| 96_vid_mail | verified | verified | verified | verified | verified |
| 97_night_offer | casino | casino | casino | casino | casino |
| 98_night_items | casino | casino | casino | casino | casino |
| 98_studio_overview | fixed | fixed | fixed | verified | verified |
| 98_studio_overview_more | verified | verified | verified | verified | verified |
| 98_studio_promote | fixed | fixed | fixed | verified | verified |
| 98_studio_team | verified | verified | verified | verified | verified |
| 98_studio_videos | verified | verified | verified | fixed (2) | fixed (2) |
| 99_mail_deals | verified | verified | verified | verified | verified |
| 99_night_casino | casino | casino | casino | casino | casino |
