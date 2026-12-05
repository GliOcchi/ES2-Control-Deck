# ES2 Control Deck v0.6.3.1 BETA — Install and test

1. Close EVERSPACE 2. Back up your saves and the previous `ue4ss/Mods/CheatMenu` folder if desired.
2. Extract the ZIP directly into `ue4ss/Mods/`, replacing the Control Deck files. Do not overwrite your UE4SS engine installation with the original CheatMenu release.
3. Open the deck (`INSERT`) and go to **ITEMS > MATERIAL WAREHOUSE**.
4. Scroll halfway down, choose a small STEP, and press `+` and `-` on a material. Its quantity should update **without moving the scroll position**.
5. Optionally test `FILL ALL 9999` only with a backed-up save; this is a real game-data write guarded by confirmation.
6. If adding/removing material actually changes the warehouse's list of entries, the next background refresh may legitimately rebuild the list.

No changes to Vendor Refresh, LOOT, other cheats, or the UI library. This is a focused scroll regression fix.
