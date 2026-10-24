# Fixed native attributes and persistent override storage

## Measured runtime result

Unified r2 read-only audit captured two snapshots containing 14 and 12 attributes.
All 26 are valid UObjects, have zero buffable modifiers, and have MinValue equal
to MaxValue. The second item also triggered the affix/chip/catalyst admission
guard; its exact identity is not recorded by the audit. Do not infer its name,
level, or item class from the attribute list alone.

For the first snapshot, weapon_hull_damage has base 53.373168945312 with both
bounds 53; item_price has base 6930.0004882812 with both bounds 105. The bounds
are therefore not an arbitrary-value editing range. They cannot be widened or
treated as the complete current-value formula without changing semantics.

validation/LIVE_ATTRIBUTE_RANGES.json contains numeric evidence only. Raw logs
remain local. tools/test_live_attribute_ranges.py exercises the actual composed
editor against all 26 measured rows, and changes a valid range into a fixed range
after a write has been queued. All cases reject before the native setter and
preserve base/bounds/roll. Existing full editor fixtures also pass. These are
guard regressions, not engine persistence tests.

## Why the current roll writer cannot implement this request

Matching native SetAttribute changes BaseValue before it tests range width.
A fixed range can therefore produce a live mutation followed by false, without
a meaningful updated saved position. GetItemState saves ID and roll position;
CreateItemFromState reconstructs from templates. Direct live writes, fabricated
bounds, and repeated setter calls would not establish persistent custom values.

The requested arbitrary stat editor needs its own persisted override record and
a verified reconstruction/recalculation lifecycle. Keep native bounded rolls as
a separate representation. Do not relax current guards merely to expose fields.

## Potential native storage path, with a Lua boundary limitation

The exact game reflection contains:

- ESVariant: 24 bytes, alignment 8, native copy/serialization, no reflected fields.
- VariantLib.Conv_FloatToESVariant and ToFloat.
- Item.SetCustomData and FindCustomData using ESVariant values.

tools/inspect_override_storage.py verifies these layouts and produces
validation/OVERRIDE_STORAGE_CONTRACT.json without object addresses. This checks
static reflection only. GetItemState copies Item.CustomData at +0x120 into saved
state +0x128 (call at RVA 0x60e75a1). CreateItemFromState copies the saved map back
at RVA 0x60e42a9..0x60e42c1. That establishes a native map-copy path, not a proven
saved custom-stat implementation or a successful live ESVariant round trip.

Pinned UE4SS e3ba1016562d6c0868c410d0a71e88bfcdbf691b LuaUObject.cpp:

- UFunction returns and out structs use Operation::GetNonTrivialLocal.
- push_structproperty routes that operation to convert_struct_to_lua_table.
- The converter enumerates registered custom properties and reflected fields.
- ESVariant has no reflected fields, and installed Lua registers no custom
  ESVariant properties. Its opaque payload is consequently not represented in
  the ordinary returned Lua table. A native float conversion returning a table
  is not evidence that passing that table back preserves the variant payload.
- Typed struct userdata inputs instead use CopyCompleteValue with an exact
  script-struct match. This does not fix opaque return/out-table conversion.

Do not call Conv_FloatToESVariant -> SetCustomData from Lua as if it were a
verified numeric-storage round trip. Do not register guessed field offsets for
the variant, clone native state, or place overrides in catalyst-original maps.
Retain the opaque value and its construction/copy/destruction on the native side.

Primary SDK source:
https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/UE4SS/src/LuaType/LuaUObject.cpp

## Next implementation boundary

Use a separate native adapter for namespaced, versioned custom records; verify
native variant lifetime, readback and membership before enabling a write. Resolve
current items afresh and never accept numeric pointers from Lua. A future restore
adapter must apply the record after native template/affix/catalyst reconstruction
and before equipment-dependent recalculation, once per change. Restoring in an
open-menu tick alone would leave load/equip paths uncovered. Level and catalyst
mutations must explicitly invalidate or rebase overrides; never silently reapply
an old absolute value over a new native configuration. No adapter is implemented
or enabled by this evidence update.

The current necessary gameplay action is level persistence across one sector
transition, on the same user-identified edited spare item. Do not request an
attribute write on either of these fixed-range snapshots. The paid/free catalyst
mutation adapters remain outstanding; the successful 19-entry compatibility
query does not establish affordability or mutation capability.

Attribution: EVERSPACE 2 Cheat Menu by Jackzxy123,
https://www.nexusmods.com/everspace2/mods/19 . Existing notices preserved.
