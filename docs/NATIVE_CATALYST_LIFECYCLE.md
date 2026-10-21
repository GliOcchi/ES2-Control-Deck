# Catalyst editing — verified native lifecycle

Status: offline investigation; no catalyst installation/removal code is installed.
The attribute-roll candidate intentionally excludes modified equipment. This
review narrows the next implementation instead of copying upstream array writes.

## Matching native functions

| Function | RVA | Length |
| --- | --- | --- |
| UItemLib::ModifyItemWithCatalyst | 0x60b8d58 | 0x7c |
| UItemLib::CraftingAction_Internal | 0x60a9000 | 0xfc3 |
| UItemLib::AddCatalystToItem | 0x60a51d0 | 0x15fc |
| UItemLib::CreateCatalystBaseValuesForItem | 0x60a9fc4 | 0x17b2 |
| UItemLib::UpdateItemWithTemplate | 0x60bdb28 | 0x18fd |

These addresses come from the exact game's adjacent matching PDB, loaded through
DIA. Raw local disassembly is kept outside the repository and release archives.

## A catalyst is more than its stored ID

AddCatalystToItem first resolves the supplied ID in the native catalyst-template
catalog and can return false if it is absent. Its subsequent logic inspects item
template attributes and existing catalysts, handles special IDs and replacement
branches, and restores saved original attribute positions/values in some paths.
The source item maps at +0x78 and +0xc8 correspond to the reflected
AttributeOriginalPositionInRange and AttributeOriginalValue state. They cannot
be treated as interchangeable with the visible Catalysts array.

The normal tail optionally removes a prior catalyst slot, appends the requested
ID at 0x60a6753, calls CreateCatalystBaseValuesForItem at 0x60a676a for applicable
IDs, and invokes UpdateItemWithTemplate at 0x60a678f. It regenerates the item name
afterward. That tail sets its own success flag at 0x60a67b5 instead of branching
on UpdateItemWithTemplate's boolean result. Therefore a true native return alone
does not establish that every derived state was rebuilt as expected.

Some branches reset attribute range positions to -1, which is the native request
for re-randomization during reconstruction. A storage-related branch calls
WouldChangeStorageDistensionSetBoni, queries current-ship cargo occupancy/size,
and may clear catalyst IDs and broadcast a GameInstance event. These are special
branches, not a claim that every catalyst mutates cargo capacity. They demonstrate
why a generic append/remove operation cannot substitute for native lifecycle.

CreateCatalystBaseValuesForItem iterates installed catalyst templates. Among its
branches, 0x60aa1b0..0x60aa1c1 modifies an attribute's base value, broadcasts its
change and calls UpdateText at 0x60aa1ce. Other branches update modifier handles,
and player-compound attribute handling checks IsEquipped before accessing player
state. The function is not a side-effect-free catalog lookup and must not be
replayed to discover which branch succeeds.

UpdateItemWithTemplate itself reads catalyst templates and performs substantial
attribute construction/text/handle-map work. Its call inventory does not show a
second direct CreateCatalystBaseValuesForItem call. Do not assume the two routines
are equivalent, or that calling one twice restores all state.

## Crafting resources versus free editing

The reflected ModifyItemWithCatalyst wrapper reaches CraftingAction_Internal,
whose normal crafting path checks and removes resources before the catalyst
operation. It also updates crafting/progression and equipment lifecycle around
the call. It is appropriate evidence for the game's crafting behavior, not proof
of a free cheat-editor operation.

The lower AddCatalystToItem call has a bool argument whose effects must be traced
through all relevant branches before exposing it as an editor option. A raw
disassembly signature does not establish a user-facing meaning for that flag.
No reflected generic RemoveCatalyst function was found in the inspected snapshot
or narrow matching-symbol query; this does not prove that no suitable removal
path exists elsewhere.

Upstream equip.lua appends FNames directly to Catalysts and replaces that array
on removal. This skips the native special-case restoration, recalculation and
notification paths above. Even a later correct list readback or an item-state
save containing the ID is insufficient proof that the live item and saved
reconstruction agree. A Lua array-only rollback also cannot undo every native
map, progression, equipment or storage side effect.

## Next concrete scope

1. Build read-only per-selection inspection from GetCompatibleCatalystsForItem
   and the selected item's installed IDs. Do not use the upstream cache built
   once from the first selected item. Re-resolve current-ship/item identity and
   rarity before each query; avoid showing an earlier item's compatibility list.
2. Keep the exact native query's compatibility result separate from an inferred
   affix ID. Do not synthesize catalyst_affix IDs solely from text substitutions.
3. For an installation candidate, choose explicit resource-consuming crafting
   semantics versus a separately justified free-edit path. Verify exact item,
   existing catalyst state and membership in a freshly queried compatible list
   immediately before the one-shot call. Start with unequipped ordinary gear.
4. Verify resulting installed IDs, attribute identities/base/positions, original
   state maps and any relevant native notification outcomes. An ambiguous native
   result consumes the request and stops further mutation; no retry/fallback.
5. Investigate removal's original-value restoration and special catalysts before
   implementing it. Native item-state round trip and actual travel/save reload
   remain runtime requirements, not something a formula-only fixture can prove.

The matching reflection enum confirms rarity values Common=1, Uncommon=2,
Rare=3, Superior=4, Ascendant=5 and Legendary=6. Grade is a separate enum:
None=0, Prototype=1, Starforged=2 and Radiant=3. A future cleanup/editor policy
must not conflate rarity with grade or silently remap unknown rarity 0 to common.
