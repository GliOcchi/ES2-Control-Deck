# Control Deck: stable rollback + RewardsNative bridge communication test

This package contains **unchanged bytes** from these two archives:
- `ES2_Control_Deck_v0_6_3_1_BETA_MaterialScrollFix.zip` (stable, non-modular Control Deck)
- `ES2RewardsNative-bridge-DEV-Win64.zip` (v0.2.0-dev bridge DLL and isolated Lua smoke test)

No gameplay hooks, loot modifiers, XP modifiers, UI edits, modular Lua components, or compiled binaries were changed for this repackaging.

## Restore (game closed)

1. Back up your save games, `ue4ss/Mods/CheatMenu/` and any `.cfg` files, and ideally the current `ue4ss/Mods/` folder.
2. Remove **only** `ue4ss/Mods/shared/ES2ControlDeck/` (the nine experimental modular Lua files). Do **not** delete `ue4ss/Mods/shared/ES2TrainerUI/` or your other mods.
3. Extract the folders in this ZIP directly into `ES2/Binaries/Win64/ue4ss/Mods/`, **overwriting the Control Deck and test files**. Leave all unrelated files alone.
4. Confirm `CheatMenu/enabled.txt`, `ES2RewardsNative/enabled.txt`, and `ES2RewardsBridgeTest/enabled.txt` each contain `1`.
5. If your `mods.txt` explicitly lists any of these mods with `: 0`, change them to `: 1`, or remove the conflicting entries. Keep ES2RewardsNative ahead of CheatMenu and ES2RewardsBridgeTest if those mods have entries. Do not duplicate entries unnecessarily.

## Live test

- Start the game; load a **backed-up** save; press INSERT to verify the stable Control Deck opens.
- Close the game normally and look in `ue4ss/UE4SS.log` for:
  - `[ES2RewardsNative] bridge loaded; hooks OFF`
  - `[ES2RewardsNative] bridge registered for ES2RewardsBridgeTest`
  - `[ES2RewardsBridgeTest] SUMMARY 6/6 passed; failures=0`
  - `[ES2 Control Deck] v0.6.3.1 beta loaded; initializing UI` (or equivalent stable startup line)
- Provide the whole *new* log for review even if the test succeeds.
- If the bridge test does not run, check the test mod folder and enabled status, not just the native DLL.
- Once validated, disable `ES2RewardsBridgeTest` by removing its `enabled.txt` or setting its mods.txt entry to `0`; the separate test mod is not needed for gameplay.

## Safety and next phase

`ES2RewardsNative` only exposes 5 Lua API functions and intentionally rejects any attempt to enable loot/XP: NO native gameplay hooks exist yet. No mods in this ZIP change loot, enemy levels, colors, or XP.

For eventual gameplay-hook profiling, disable other reward/loot modification or probe mods in a separate *backed-up testing session* to avoid hook interference. Do not disable unrelated mods for this bridge-only smoke test.

Do not merge anything into the GitHub `main` branch or release this experimental bridge as a working gameplay feature.

Control Deck attribution: Based on EVERSPACE 2 Cheat Menu by Jackzxy123 (https://www.nexusmods.com/everspace2/mods/19). The bundled ES2TrainerUI third-party MIT license notice is included unchanged.
