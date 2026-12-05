# ES2 Control Deck v0.6.3.1 BETA — Material Warehouse Scroll Fix

Based on v0.6.3.0 BETA Item Manager.

## Fixed

- Clicking `+` or `-` in **ITEMS > MATERIAL WAREHOUSE** updates the existing on-screen quantity labels in place. It no longer forces `ModMenu.Register()` or recreates the right-hand ScrollBox, so your current scroll position is preserved.
- `FILL ALL 9999` now uses the same in-place quantity refresh after the existing confirmation and writes.
- Normal ~1 second inventory polling continues to detect changes to item membership/order and rebuilds the view only if the actual list structure has changed; changing quantities alone does not trigger it.

## Preserved

- Ship Cargo read-only view and active-tab-only polling.
- Vendor Refresh and 4-second manual guard, HugRail/Darker Elegant, right-side-only scrolling, DIAGNOSTICS telemetry, LOOT behavior, CFGs and hotkeys.
- The shared ES2TrainerUI library, shared ModMenu bridge and enabled state are **byte-identical** to v0.6.3.0.

## Validation

- All three Lua source files pass syntax validation under Lua 5.4.
- Extracted live-update logic tested in an isolated Lua 5.4 harness: increment, decrement, bulk fill, label cache, and status changes all work with rebuild/tick explicitly prohibited.
- ZIP archive integrity tested; only the trainer's main.lua and release documents changed.
- **In-game behavior still requires user confirmation.**
