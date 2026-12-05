# Normal catalyst fabrication routing, source-only findings

Matching EXE/PDB disassembly is preserved privately in validation/native-private.
Reflection signatures and symbol RVAs are retained as separate offline reports.
No fabrication/application mutation is implemented or enabled in this candidate.

CraftCatalyst(RandomStream&, rarity, category FName, type FName) dispatches
CraftingAction_Internal type5 with preview=false and no target item. It returns
a newly generated Item, not a success bool. Its direct recipe uses catalyst
rarity, not the selected equipment rarity. Counter callbacks inspected earlier
do not insert the returned Item into an inventory.

AddItemToCraftingInventory(Item,bMarkAsNew) at RVA0x609a78c resolves PlayerData,
checks crafting-storage eligibility, inserts through native Inventory::AddItem
into PlayerData.CraftingResources (offset0x2A0, category10), and consolidates
stackable items. It returns true only when the native added amount is positive.
It also maintains ordinary resource-discovery state. Do not manually write its
inventory, discovery flags or maps.

AddItemToRespectiveInventory at RVA0x609aab8 routes eligible items to that native
crafting-inventory path; other branches route to quest/current-ship storage.
Its crafting branch forces the native mark-as-new argument true. For a catalyst
transaction, verify category/storage eligibility before crafting and choose the
specific crafting-storage insertion once, rather than a second fallback route.

Important lifetime consequence: consolidation can merge/destroy the generated
item. After insertion, do not dereference or retain that original item wrapper.
Verify a fresh total-owned catalyst count and native material counts instead.
A false/ambiguous insertion must not trigger automatic recrafting or refunds.
Crafted resources may already have been debited; preserve the outcome and report
it for inspection, with no repeat of the mutation operation.

PlayerData.CraftingSeedsPerRarity is a reflected map of rarity byte to signed
int32 seed at0x13D0. CraftCatalyst takes an 8-byte reflected FRandomStream with
InitialSeed and Seed. Normal crafting seed semantics and the caller's output
marshalling still need verification before enabling this path. Do not select a
new seed to reroll outcomes or manually overwrite the persistent seed map.

The lower AddCatalystToItem at RVA0x60a51d0 directly invokes attribute/template
recalculation, naming and catalyst state updates. Its direct-call listing has
no crafting-resource debit or inventory insertion routine, but that alone is
not a proof that a free integration is complete: compatibility, existing-catalyst
replacement, item ownership, capacity and persistent outcome checks remain
necessary. Do not treat preview mode as free application.

## Reflected CraftCatalyst output and seed ownership (offline follow-up)

Matching PDB identifies UItemLib::execCraftCatalyst at RVA0x5f89a60, length0x3d5.
Private disassembly is validation/native-private/execCraftCatalyst.asm.txt.
The thunk obtains the FRandomStream argument address from FFrame's most recent
property address (fallback is an 8-byte stack temporary), passes it directly to
CraftCatalyst, and at RVA0x5f89e21 writes the returned pointer into the result
buffer. It performs no inventory insertion. Treating its result as a boolean
would lose the generated item, and interpreting a result table as ownership is
not justified. Actual UE4SS reference-table marshalling remains untested.

In CraftingAction_Internal the type5 dispatch at RVA0x60a93ef/0x60a93f8 routes to
RVA0x60a9bc0. That path calls GenerateItemWithStream with the caller-supplied
stream (saved at rbp-0x78), level1, selected rarity/category/type. The type5 branch
then calls OnCatalystCrafted at RVA0x60a9c10 and proceeds to common returned-item
bookkeeping. The seed-map code at RVA0x60a9a35..0x60a9bbb belongs to a different
branch that invokes AddCatalystToItem. Do not infer from that other branch that
CraftCatalyst itself resolves or commits PlayerData.CraftingSeedsPerRarity.
Normal UI caller seed selection still needs evidence before a mutation path.

HasCraftingResources at RVA0x60a939a is checked before removal; the removal call
at RVA0x60a93bd precedes the generation dispatch. Consequently the integration
must not retry CraftCatalyst on a null/ambiguous result: resource removal can
already have happened. Verify fresh resource/owned counts and retain the exact
single-operation result. No automatic refund/retry is supported by this finding.

These are source/disassembly findings, not runtime validation. No code installed,
no fabrication or application executed, no game/save mutation performed.
