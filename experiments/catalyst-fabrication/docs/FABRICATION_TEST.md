# Native one-unit catalyst fabrication test

Owned installation and free kinetic application, including sector/save reload
persistence, are user-confirmed. This candidate preserves both modes and adds
CRAFT ONE for Kinetic Damage [Uncommon]. It creates a catalyst in crafting storage;
it never applies it to the selected equipment. Affixed equipment now shows an
explicit installation restriction with disabled controls instead of hiding them.

## Exact boundary evidence

Matching game reflection: FRandomStream has BOTH reflected int32 fields
InitialSeed offset0 and Seed offset4, size8/alignment4. CraftCatalyst's first
argument is this struct as a nonconst reference/out parameter, followed by byte
rarity and typed FName category/type; returns Item*. MakeRandomStream(int32)
returns the same struct. Local FABRICATION_ABI.json preserves exact signatures.

Pinned UE4SS source e3ba1016562d6c0868c410d0a71e88bfcdbf691b in
UE4SS/src/LuaType/LuaUObject.cpp, dynamic UFunction dispatch, copies a struct
table into reflected fields before ProcessEvent, retains the out table, and
updates its fields afterward. Both random-stream fields therefore survive this
specific boundary; this does not generalize to opaque variant/custom-data fields.
The same source's struct conversion enumerates reflected fields. LuaTMap.cpp
Find returns a typed remote parameter; length reports Num. Read seed via Find,
without editing the native map or iterating arbitrary sparse memory manually.

Primary source references:
https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/UE4SS/src/LuaType/LuaUObject.cpp
https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/UE4SS/src/LuaType/LuaTMap.cpp

## Operation and verification

Freeze catalyst ID/current equipment scalar snapshot; queue in game thread and
revalidate context, compatibility, native ID/category/rarity, unlocked blueprint,
persisted native CraftingSeedsPerRarity seed, native MakeRandomStream result,
complete current recipe and native affordability. Missing/invalid seed refuses;
no new seed is invented or written. Recheck seed, ownership, resources and item
fingerprint immediately before effects. Signed int32 values are preserved.

Consume a per-player/catalyst session attempt before calling CraftCatalyst once.
Verify generated ID, rarity, amount1 and native crafting-storage eligibility.
Call AddItemToCraftingInventory once. Never access the generated item after that
call: consolidation may retire it. Independently read fresh total-owned amount
before+1, exact recipe ingredient debits and unchanged original equipment state
and attributes. Native false is not a retry signal. Any uncertain outcome after
effects is logged and blocked from automatic retry/refund/fallback.

Creation/debit and storage insertion are separate native calls, not an atomic
transaction. Resources may already be spent when creation/insertion/readback
fails; the result requires inspection. No script manually debits ingredients,
grants a substitute catalyst or changes saved seed maps. Native DLL0.4 stays
read-only and byte-identical, providing exact executable admission only.

## Validation and first runtime test

Actual composed Lua callback fixtures pass blueprint/seed/stream/FName guards,
table and typed TMap seed reads, exact material debit/one stored catalyst,
post-insertion retired wrapper refusal, unchanged source equipment, queued and
reentrant duplicate suppression, wrong generated metadata/category, native
exceptions before/after effects, no-op/wrong insertion/debit, false-return count
verification, stale/cancel/master/menu/resource refusals and scheduler failure.
Free/owned/query/editor/feedback regressions pass. Fixtures cannot prove the live
reference-struct boundary; this first gameplay test remains required.

After guarded backup/install: choose Kinetic Damage [Uncommon] in a compatible
item's COSTS. Note owned count/material recipe, press CRAFT ONE exactly once,
then REFRESH COSTS. Confirm owned increases1 and only the shown recipe is spent.
Do not apply the newly created catalyst in this first test. Agent reviews the
craft logs before persistence. Keep original Jackzxy123/Nexus19 attribution.
