# Equipment attributes — bounded range candidate

Status: source and offline fixtures only; gameplay and save/load validation are
pending. Not installed. This experiment is independent of the level editor,
Auto-Collect, Auto-Harvest and native reward packages. It retains the monolithic
stable application and its unchanged Darker Elegant renderer.

## Behavior

An ATTRIBUTES button on equipment rows in Items opens controls for position
within the native attribute range, from 0 to 100 percent. This means range
position, not guaranteed item quality: a lower value can be preferable for some
attributes. Templates provide localized attribute names where available. The
form avoids displaying cached ValueString as proof of an updated native value.

The first candidate accepts only unequipped equipment with an explicit None
affix, empty readable catalyst/chip arrays and no active modifiers on the edited
attribute. A range must be finite and nondegenerate, fit normal float32 arithmetic,
and have a current base value consistent with its stored position. Unknown state,
duplicate attribute IDs (case-insensitive), out-of-range positions, nonfinite
values and unreadable modifier arrays are ineligible. This deliberately excludes
modified equipment whose affix/catalyst reconstruction needs a later phase.

Apply calls Item:SetAttribute exactly once in the game thread, then checks the
base value, compact position, attribute identity and unchanged bounds. It does
not directly write BaseValue, MinValue, MaxValue or formatted display strings.
A native false result is not treated as proof of no mutation: verified readback
is authoritative, and no return/error path retries a consumed request.

## Native basis and lifecycle

Matching native inspection showed that GetItemState stores attribute ID and
ValuePositionInRange, and MakeAttributeInstanceFromState reconstructs from that
compact state. Negative positions cause a new random roll. The native setter
updates position for nondegenerate ranges, broadcasts notifications and removes
modifiers; those findings justify the bounded and unmodified-only first scope.
This is supporting static evidence, not an actual engine save round trip.

Every request stores only scalar current GameInstance/PlayerData/inventory/item
identity, template, seed, level, rarity and grade. Attribute snapshots also record
ID, address, index, array count, bounds, base and position. All are re-resolved
and compared immediately before the native call. Changes to selection, ship,
inventory, equipment state, modifiers, attribute ordering or values invalidate
the request. Rejected new selections clear the old form instead of retaining an
earlier target. Master OFF, both restart paths, view changes and menu reopening
also clear selection. Queued callbacks consume once and unpin, including scheduler
failure. No UObject is retained in an asynchronous edit request.

## Verification

`tools/test_attribute_editor.py` compiles the complete Lua 5.4 monolith and drives
the actual generated UI callbacks. Reflected attribute and buffable proxies reject
direct Lua writes, forcing the native-setter boundary. Tests cover current-ship
identity, stale item/attribute state, protected or unknown modifiers, duplicate
IDs, numeric/range extremes, 0/100/fractional positions, native silent rejection,
false-after-mutation, errors after mutation, changed bounds, lifecycle cancellation,
duplicate Apply and scheduling failures. These verify policy/call sequencing,
not engine arithmetic, real notifications, visual layout or saved persistence.

The fragment is inlined at build time by apply_attribute_patch.py. It is not a
new runtime module and introduces no loader, extension registry or modularization.
The unchanged shared UI files are verified against the frozen baseline. The
overlay contains only main.lua plus documentation and complete SHA256 metadata.

## Later focused gameplay check

After native reward validation and with fresh save/mod backups, test this script
alone on a spare unequipped ordinary item with no affix, chip or catalyst. Change
one eligible attribute to a nearby range position, inspect the game's tooltip,
then equip/unequip, travel and reload the save to check reconstruction. Test a
changed/rejected selection and confirm the earlier form cannot edit another
target. The agent handles installation and logs; the user only needs to play the
specific scenario. Restore stable main.lua to roll back the script; restoring a
save backup is necessary to undo a persisted item edit.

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
