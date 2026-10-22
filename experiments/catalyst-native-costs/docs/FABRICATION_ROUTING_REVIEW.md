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
