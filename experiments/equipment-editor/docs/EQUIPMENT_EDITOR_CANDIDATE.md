# Integrated equipment editor candidate

Status: isolated overlay; not installed. Full Lua 5.4 monolith plus all component
behavior suites and actual composed UI callback tests PASS offline.

## One cargo row, three tools

Each existing equipment row has EDIT LEVEL, ATTRIBUTES and CATALYSTS buttons.
A shared row-control reference ensures later buttons remain attached to the
original cargo row even after a tool appends its form rows. Exactly one tool's
selection/result is displayed at a time. Selecting another clears previous
forms and invalidates pending requests before their native callback runs.
Repeated catalyst clicks preserve the one-pending-query admission gate.

Level: native CheatSetItemLevel, unequipped current-ship gear, whole levels 1–100,
scalar snapshot, game-thread one-shot mutation and native readback. Recalculates
attributes, so set the desired level before editing attribute ranges.

Attributes: native SetAttribute, finite nondegenerate 0–100% range positions,
only unequipped gear without affix/chip/catalyst/active attribute modifiers.
No direct bounds/base/display spoofing. Snapshot and readback of item plus
attribute identity/range/position. Native false-after-mutation never auto retries.
Lower positions may be better for some attributes; this is not a maximize button.

Catalysts: read-only installed IDs and exact native compatibility query, once
per explicit click on the game thread. Native localized result names if readable;
no synthesized affix IDs or first-item global cache. Compatibility does not prove
ownership or unlocks; false,false queries independently of those crafting gates.
No installation/removal button, resources change or direct Catalysts array write.

All three require current-ship/item rendered identity, reject changed selection
and respect travel/master/view/menu lifecycle. Forms and query results retain
scalar data; no selected UObject is retained in asynchronous request state.
Existing shared UI, material scrolling and hotkeys are unchanged source dependencies.
Build-time composition keeps Lua modularization suspended: one runtime main.lua,
no new extension loader or runtime module files.

## Composition and verification

Build tools/build_equipment_editor.py reads the reviewed sibling level r3,
attribute r2 and catalyst inspector sources and frozen baseline. Components stay
separate for focused diagnosis; this integration does not silently update their
historical ZIPs. tools/test_equipment_editor.py reuses all three actual component
behavior suites against the composed main.lua, excluding two whitespace-specific
component assertions. It also runs actual composition/render/callback code with
all buttons/forms present: correct row placement, unique IDs, cross-tool pending
level/attribute/query cancellation, rapid query clicks, successful native calls,
stale inventory refusal and pin release. This is not a game or persistence test.

Overlay ZIP contains only main.lua, this README, baseline hash and complete
SHA256 manifest. Do not stack it on another Lua candidate. The agent backs up
and installs only after XP/loot review, with a closed game and fresh save backup.
Independent component overlays remain available for the first focused checks;
use this combined package for the later integration/regression pass.

## Later focused runtime check

On spare unequipped gear: native level first, then a permitted native range
adjustment, then catalyst inspection on two different items. Compare tooltip,
equip/unequip and actual travel/save reload. Switch tools before queued work
executes where feasible; old forms must not edit a new selection. Compare
installed catalyst IDs/native compatibility and confirm no player-cargo/resource
changes merely from inspection. Observe material scrolling/hotkeys as regressions.
No catalyst mutation is claimed until a justified guarded native path exists.
Restore stable main.lua to roll back the UI; undo persisted edits via save backup.

Based on EVERSPACE 2 Cheat Menu by Jackzxy123:
https://www.nexusmods.com/everspace2/mods/19 . Existing MIT UI notices retained.
