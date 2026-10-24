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

The lower AddCatalystToItem flag is now traced from the reflected wrapper's
bIsPreview argument (details below). It is not a free-crafting toggle, a no-write
mode or a generic inventory-check bypass. Remaining transitive/special-branch
semantics still need review before exposing native mutation as an editor option.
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


## Preview flag provenance — 2026-10-21

Matching reflection names ModifyItemWithCatalyst's arguments Item, CatalystID
and bIsPreview; its return is Item. This resolves the flag's provenance without
inventing a meaning from its anonymous C++ bool signature.

Windows x64 forwarding in the exact binary:

1. ModifyItemWithCatalyst saves incoming R8B at entry-RSP-0x28, RVA 0x60b8d83.
   With its 0x68-byte frame, this is caller-RSP+0x40 before the CraftingAction
   call: the ninth argument. CraftingAction's RBP=entry-RSP-0x2d8, so the callee's
   entry-RSP+0x48 is RBP+0x320.
2. CraftingAction_Internal reads byte [RBP+0x320] into R8B at 0x60a9b44 and calls
   AddCatalystToItem at 0x60a9b55. That is its sole explicit operand reference to
   this incoming slot in the inspected routine.
3. AddCatalystToItem stores R8B in [RSP+0x30] at 0x60a5200. The slot's only later
   explicit reads are the conditional check at 0x60a664a and forwarding into R8B
   at 0x60a6760 before CreateCatalystBaseValuesForItem (0x60a676a). Its second bool
   is independently set false by XOR EDX,EDX at 0x60a6765.

The Add flag check is inside a specific catalyst-ID branch (compared to the
FName global at preferred VA 0x149a61070). It compares against SIL, initialized
zero at 0x60a52f1 and not set to one until the final success tail 0x60a67b5.
When preview is nonzero, it skips that branch's current-ship storage-capacity
check/ID clearing/event broadcast. This does not skip the ordinary catalyst
append, attribute rebuild or template/name update tail.

CreateCatalystBaseValuesForItem saves incoming preview R8B at [RSP+0x31],
0x60aa03f. Its explicit later comparison at 0x60aae42 gates another storage-related
current-ship/event section; a nonzero preview branches around it. The separate
second bool is stored at [RSP+0x30] and used by different attribute logic; do not
swap the two. Static explicit-reference inventory is saved locally in
validation/catalyst_preview_flag_evidence.json, with alias/control-flow limits.
No source/PDB local-variable names are claimed for unreflected lower helpers.

### Why preview is not an editor shortcut

CraftingAction_Internal calls HasCraftingResources at 0x60a939a and
RemoveCraftingResources at 0x60a93bd before dispatching crafting type 7 (the type
set by ModifyItemWithCatalyst). The inspected routine has no direct preview-slot
branch around these calls; the flag is forwarded only later into Add. The extra
resource pair at 0x60a9485/0x60a94b5 belongs to a different dispatch case and must
not be counted as a second catalyst debit.

The Add operation uses the supplied item pointer and writes catalyst/attribute
state for either flag value; no preview-only clone is made by this wrapper.
Therefore never call ModifyItemWithCatalyst(...,true) on the real player item as
an allegedly side-effect-free preview or as free installation. Do not call the
native method just to see which catalyst works. A future preview must first use
a separately justified isolated object/lifecycle, not a flag name.

An absent catalyst ID can fail early inside Add, but the surrounding crafting
wrapper may already have removed resources before reaching it. Do not implement
removal by trying None/empty/random catalyst IDs or retrying alternate IDs after
an ambiguous result. The native lower function is not reflected in this snapshot;
using it from Lua requires a separate guarded native bridge/ABI design, not a
hard-coded address call in the stable monolith.

This progress narrows the mutation candidate: normal resource-consuming crafting
must say so; a free editor path must independently justify the lower lifecycle.
The read-only inspector remains the current available catalyst candidate. No
catalyst install/remove mutation is enabled, and runtime validation is unchanged.


## Removal/restoration search and state reconstruction — 2026-10-21

A wider matching-symbol search covered UItemLib Remove/Reset/Revert/Restore,
UItem state/original/removal and both word orders of Remove/Catalyst. It found
no generic catalyst removal function in those symbols. The found
RemoveItemAttributeModifier and RemoveDamagedItemCondition routines are not
catalyst lifecycle substitutes. This narrows discovery; it is not proof that no
appropriate Blueprint/UI or unnamed/inlined path exists. Local results are
validation/catalyst_removal_wide_symbols.tsv.

Reflection identifies the preserved maps precisely: Item.AttributeOriginalPositionInRange
at +0x78 and AttributeOriginalValue at +0xc8, ChangedCatalystSeed at +0x118,
Catalysts at +0x180 and AffixID at +0x190. GetItemState copies the first map into
state+0x80 at 0x60e76d3 and the second into state+0xd0 at 0x60e76e6. It writes
ChangedCatalystSeed to state+0x120 at 0x60e76fb. The current catalyst ID array is
also copied into state+0x50 at 0x60e757a. They are distinct saved state, not just
visual or transient bookkeeping.

CreateItemFromState copies both original-value maps back before calling
CreateAffixBaseValuesForItem (0x60e452f), then CreateCatalystBaseValuesForItem
(0x60e453c), then name generation and description. This restoration call uses
second bool=true and third bool=false, whereas Add supplies second=false and
passes preview in the third bool. Do not interchange these invocation contexts.

Consequently, removing a catalyst ID from a saved-state copy and recreating an
item is not yet a complete generic removal implementation. It must justify
restoring the selected catalyst's original attributes, retained/overlapping
catalysts and affix, maps/seed consistency, amount/ammo/condition/cooldown/custom
state, replacement membership and native equipment/inventory/delegate lifecycle.
No item replacement or save mutation was attempted. Keep removal unavailable
until a bounded native sequence is proved; do not trial unrelated reset APIs.


## Confirmed dual-mode scope and transaction candidate

The user selected both free application and normal resource-consuming crafting.
The actions must remain explicit and independent; no fallback after failure.
CatalystTransactionCandidate now contains a standalone engine-independent request/
dispatch core with compiled behavioral fixtures. It freezes mode/ID/selection,
rechecks state after preflight, consumes before effects and verifies the chosen
mode's native/resource outcome without retry. It is not a native adapter or a
catalyst-install feature. The existing Lua editor remains inspection-only until
actual native object/ABI/resource/derived-state validation is implemented.
