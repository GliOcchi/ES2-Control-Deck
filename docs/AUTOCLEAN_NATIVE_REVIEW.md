# Auto-Sell / Auto-Dismantle — native transaction review

Status: source investigation; destructive automation is not implemented or
installed. The user has a pending preference question about station-only sale
versus sale in flight. Read-only classification and mutation preconditions can
be prepared independently of that answer.

## Confirmed upstream behavior

Upstream v1.4 ext/cl.lua scans current-ship Cargo. Equipment is sent to native
InventoryLib:DismantleItem; consumables and commodities share one sale flag.
Sales remove the item and then separately add credits. If a price cannot be
obtained, a hard-coded rarity price is used. The credit write is protected by
pcall but its result is ignored. Consequently an item can be removed even if
credit addition fails. Do not port this fallback transaction as-is.

The upstream equipped/mission guards initialize false and leave that value
unchanged if a native read fails. A Control Deck classifier should require a
confirmed false value for IsEquipped and IsItemMissionRelevant and a readable
false IsFavorite field. Unknown protection state means ineligible.

## Reflected functions on the actual build

- InventoryLib:DismantleItem(Item, Inventory) returns an array of Item objects.
- Inventory:RemoveItem(Item) returns boolean.
- ItemLib:IsItemMissionRelevant(Item) returns boolean.
- LIB_F_ItemManagement:GetSellingPrice(Item, Amount, ForceRealPrice,
  __WorldContext) has Total and PerItem output parameters.
- GameplayLib:GetItemPriceAtStationOrLocation(Item, ItemId, StationID, LocationID,
  PriceInfoOut) returns boolean plus native station/location price information.

No generic reflected SellItem function was found in this snapshot. Absence from
the snapshot does not prove that no appropriate native transaction exists.
Continue reviewing the actual inventory sale UI/native call path before choosing
between a genuine native transaction and an explicitly documented cheat sale.
Never substitute a guessed price silently.

## Dismantle native sequence

Matching DIA symbols identify UInventoryLib::DismantleItem at RVA 0x609c708,
length 0x7e2. It initializes its return array before early returns. A missing
player controller, suitable HUD or PlayerData can therefore return an empty,
nonnull array without dismantling. The upstream ret~=nil completion condition
does not establish mutation.

The normal path updates progress/unlocks and adds crafting materials before
calling Inventory::RemoveItem at 0x609cea3, then PlayerData::OnItemDismantled at
0x609ceae. The remove result is not checked at that call site. The wrapper must
therefore re-resolve current-ship inventory and confirm exact item membership
immediately before invoking it, mark the request consumed before the native
call, and never retry merely because the returned array is empty or an exception
occurred. It should confirm source-item removal afterward and stop its batch on
ambiguous mutation. Lua cannot roll back every native progression side effect.

## Proposed independent controls and policy

Separate OFF-by-default switches for consumable sale, commodity sale and equipment
dismantling. Rarity selections remain independent per operation; unknown/zero
rarity is not silently converted to common. Favorites, mission items and equipped
items are always excluded in the first candidate. An explicit equipment-category
allowlist prevents destructive fallback on unknown or overlapping categories.

Snapshot scalar inventory/item identity, template, seed, quantity, rarity and
protection state. Re-resolve and compare inside one game-thread transaction.
Never retain an array index as sole identity across an asynchronous boundary or
continue iterating a previously captured cargo array after removal shifts it.
Bound work per tick and re-scan or re-resolve after each accepted mutation.
Clear pending work on master OFF, travel, save/ship switch and option changes.

Initial fixtures should cover unknown native booleans, changed item/ship, array
compaction, nonfinite prices/quantities, full/partial native outcomes and exceptions
after side effects. A native mutation experiment should follow only after the
sale semantics decision and a focused runtime plan with backed-up saves.

Local-only evidence lives in Roadmap/validation: cleanup_native_symbols.tsv,
DismantleItem.asm.txt and the matching reflection extraction. Do not publish the
game binary, PDB or raw disassembly with release packages.


## User decision — 2026-10-21

Consumable and commodity sales must execute only at a station/merchant, using
separate OFF-by-default controls. In-flight automatic sale is out of scope.
Verify the actual merchant/transaction context again immediately before mutation;
a station-looking location string alone is not native transaction evidence.
Equipment level/attribute/catalyst editing has priority after loot and XP.
