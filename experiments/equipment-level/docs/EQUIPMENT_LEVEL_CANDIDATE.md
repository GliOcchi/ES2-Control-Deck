# Equipment editor — native level phase

Status: staged source only. Offline policy tests pass; gameplay and visual
validation are pending. This is the first equipment-editor phase, separate from
Auto-Collect and native reward candidates. It is not the complete attribute and
catalyst editor. The installed stable mod remains unchanged.

## Native evidence

The matching reflection map exposes ItemLib:CheatSetItemLevel(Item, NewLevel).
The matching PDB identifies execCheatSetItemLevel at RVA 0x5f88e24, length 0x281.
The verified wrapper writes ItemLevel at 0x5f8907d and calls
UpdateItemWithTemplate at 0x5f89088. Its invocation does not require changing the
global cheat flag. This is preferable to upstream equip.lua's bare ItemLevel
assignment, which bypasses that recalculation. Native recalculation may change
existing attribute values; the form explicitly states this before Apply.

The candidate adds an EDIT LEVEL button to existing equipment rows in the
current ship's cargo view. The shared Darker Elegant renderer remains unchanged.
Selecting a row expands a number field and Apply control. Levels are whole
numbers from 1 through 100 in this experiment. Equipment must be unequipped so
the regular equip lifecycle handles its live ship effects afterward. Other cargo
and materials retain their existing behavior and scrolling implementation.

## Identity and lifecycle

Selection stores scalar identifiers for GameInstance, PlayerData, the current
ship inventory, item address, template, seed, slot and observed level. It does
not retain a UObject. Every write resolves InventoryLib:GetInventoryOfCurrentShip
again, validates the allowed equipment array and compares every identifier.
Slot replacement, inventory/ship changes, equipping or an intervening level edit
cancel the request. Failed reads are never treated as a valid identity.
Revision 2 also clears the previous form when a new selection is rejected, so
an earlier target cannot remain active after an unsuccessful selection change.

Apply queues one pinned one-shot game-thread callback. The callback checks the
master switch, menu, active tab/view and exact active selection, then consumes
the request before calling native code. Native errors or readback mismatches
are reported and never cause a retry or direct-property fallback. Scheduler
failure unpins the callback and clears the request. Both ClientRestart paths,
master OFF, changing views and reopening the menu clear selection.

## Validation

`tools/test_level_editor.py` compiles the full Lua 5.4 monolith and executes the
actual inline editor section. Cases cover game-thread enforcement, current-ship
and item identity, changed slots/templates/seeds/levels, equipped and unreadable
items, invalid numeric input, tab/menu/master cancellation, duplicate Apply,
void native success with verified readback, silent rejection, exceptions after
mutation and scheduler cleanup. Registration uses existing row/number/button
primitives, and all copied shared UI files match the stable baseline. In-game
layout and engine/save behavior still need validation.

## Later focused runtime check

After native reward and Auto-Collect tests, close the game and make a save backup.
Back up installed CheatMenu/Scripts/main.lua outside Mods, replace only that file
with this candidate, and leave shared UI and settings untouched. With a spare
unequipped ordinary item, open Items, select EDIT LEVEL, choose one nearby level
and Apply. Confirm the level and recalculated tooltip; then equip/unequip, travel
and reload to check native persistence. A wrong or stale selection must be
refused. Restore the original main.lua to roll back; restore the save backup if
undoing an item edit. No persistence claim precedes that actual test.

## Following phases

The native Item:SetAttribute method removes modifiers, updates the buffable
value, broadcasts its change and adjusts its position in range. It can return
false after mutation when the min/max interval is degenerate. Any attribute
editor must verify state, avoid blindly retrying false, and investigate save
serialization before claiming persistence.

ItemLib:ModifyItemWithCatalyst reaches CraftingAction_Internal, which checks and
removes crafting resources before installing and notifies equipment changes.
It must not be treated as a free array append. Upstream's direct Catalysts array
writes omit that lifecycle. Installation/removal needs a separate justified
path with its semantics made explicit before enabling controls.

Control Deck is based on EVERSPACE 2 Cheat Menu by Jackzxy123:
https://www.nexusmods.com/everspace2/mods/19 . Existing MIT UI notices are retained.


## Rendered-row identity correction (2026-10-21)

The rendered button now captures scalar inventory/item address, template and
seed identity. Clicking re-resolves the live slot and refuses a different item
or inventory before opening the form. This closes a race where inventory
compaction or a ship switch could select a new item under an old row label.
The old form is cleared on refusal; no native mutation is queued. Later apply
and readback identity checks remain in place. No UObject is retained by this
new selection snapshot.

Actual generated callbacks pass inventory/item/template/seed change fixtures.
A negative control runs the same fixtures against the archived prior overlay
and fails specifically at STALE_RENDER_ROW_ACCEPTED for both candidates.
This is offline behavioral evidence; gameplay remains pending.


## Revision 4 — equipment stored in general Cargo

Runtime r3 revealed that the usable unequipped item leaves the equipped-slot
arrays. r3 only attached editing controls to those arrays; Cargo rows had no edit
button, even though the general cargo scanner already enumerated Cargo. Do not
remove the equipped-item exclusion to work around this.

r4 admits Cargo as a selection origin only after the native reflected
InventoryLib:IsItemValidForInventoryCategory(Item,Category) confirms an equipment
slot in exact EInventoryCategory 0..7. Devices/consumables/commodities/unknowns are
excluded. The same classification runs before rendering the button and again
when opening/applying. Source inventory, exact slot and scalar identity checks
remain mandatory. Actual items stay in their native cargo slots; no transfer or
array mutation is used to make them editable. Look under CARGO for the stored
item's EDIT LEVEL button. Equipped items remain refused.

A bounded LEVEL_CARGO diagnostic records slots/valid count on changed cargo
fingerprints, at most eight lines per session. This distinguishes a missing
Cargo enumeration from a missing editor control without per-tick log spam.

Actual ScanCargo + editor callbacks reproduce moving an item out of an equipped
array into Cargo, show its control, apply once and reject non-equipment, changed
classification and native classification errors. The archived r3 fails this new
case at CARGO_EQUIPMENT_EDIT_MISSING; r4 passes full monolith and earlier fixtures.
Live classification/layout/level recalculation/persistence still need validation.
The r3 game session only logged selection refusals, no confirmed level update.
Other staged editor overlays need the same Cargo origin policy before testing;
do not assume their previous isolated offline fixtures covered this layout.
