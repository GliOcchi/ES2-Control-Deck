# Native catalyst crafting preflight — dedicated details r4

Latest user preference: open a separate details screen instead of adding costs
inside the crowded item editor. R4 supersedes uninstalled r3's inline proposal.
COSTS now opens a dedicated CATALYST DETAILS page within the existing Control
Deck shell, with Back to equipment and Refresh costs. Only that catalyst's
ownership/material sections are shown. The equipment editor remains selected
behind the navigation state; Back returns to its controls. No second native
window, copied game widgets, or separate input-focus stack is constructed.
This is a separate screen, not a simultaneous popup over a second overlay.

Pending callbacks are consumed/cancelled when Back, item selection or lifecycle
reset invalidates the detail. A cost refresh followed by Back cannot reopen it.
Actual composed ItemMgr.Tick fixtures verify page routing and Back/Refresh,
absence of equipment/catalog controls on the detail screen, cancellation while
refreshing and preservation of the native query guards. Visual runtime pending.

R2 live result: the full preserved log has eight completed queries without a
reported crash: seven catalyst_damage_uncommon queries with no material rows,
and one catalyst_damage_rare query with four fabrication material rows (Aetheum6,
Culver4, Mallemite4, Clygon6). Owned count0; native affordability returned true.
Thus nonempty FName map readback/typed-key consumption has live evidence. Empty
maps and a missing-material expansion still do not establish full recipe costs.
The result was appended after the entire catalyst catalog, outside the viewport;
the user saw only a transient scroll jump. No mutation was enabled.

Uninstalled r3 proposed details immediately after the selected catalyst and suppresses the
interim ItemMgr.Tick rebuild while that cost callback is pending. This reduces
rebuilds without changing the approved shared UI. R4 retains this single completed
query rebuild, and switches to the dedicated screen at its top. Actual scroll appearance still
requires visual confirmation. Empty quotes now say unverified and do not call
HasCraftingResources or claim a free/affordable action.

Matching native GetCombinedCraftingResourcesForItem (RVA0x609d310) starts with
GetMissingCraftingResources at0x609d395 and expands missing components. Its
catalyst wrapper dispatches type5 at0x5f7affc. Do not label that helper's result
as the full fabrication recipe. R3 instead uses GetCraftingResources(5, catalyst
rarity from the fresh native catalog, 0, 0, actual catalyst FName). The type5
branch at0x609d871..0x609d8f7 looks up the catalyst ingredient row and copies its
material map. A missing/empty recipe still remains unverified rather than free.

R1 IS WITHDRAWN: clicking COSTS caused a native UE4SS access violation. The
installed editor was restored to exact Unified r2, with36 save-source hashes,
shared UI and native0.5 unchanged. Never install the old QUERY_r1 ZIP.

Crash evidence shows UE4SS RVA0x2cacb1 reading [rax+0x70] with RAX zero. Review
of the pinned SDK identifies a definite argument bug: NameProperty Set directly
calls get_userdata<FName>; it does not convert Lua strings. R1 passed the scalar
catalyst ID to native NameProperty parameters and rebuilt FName-key material
maps as string-key tables. Both paths are invalid for this SDK. The stack is
consistent with that null-userdata failure; no full UE4SS PDB is available to
assign a source line or prove which r1 call reached the fault.

R2 retains the actual FName from a fresh native compatibility entry and verifies
its reported userdata type before any consuming call. Material maps returned
by this pinned SDK contain RemoteUnrealParam keys and values (Operation.GetParam).
R2 immediately calls get() on these wrappers to copy FName keys and numeric
amounts before the next native call. Display strings never go back into native
NameProperty arguments or map keys. Non-FName keys fail closed. Copying only
the table would retain remote entries, and Table.make_local is a no-op here.

Tests now model opaque FName userdata and returned RemoteUnrealParam entries.
Mutation tests reintroduce each r1 string conversion and confirm the strict
fixture rejects it. Original permissive string mocks missed this ABI contract;
their PASS result did not justify the native parameter representation. Stage
breadcrumbs precede each new native call. Live r2 cost-map validation is pending;
the new fixtures do not prove engine execution.

Status: isolated read-only candidate derived from reviewed Unified r2, targeting
installed query r2 for upgrade. The only
new UI action is COSTS beside a compatible catalyst. No catalyst creation,
application, removal, resource debit or custom stat mutation is enabled here.
The requested normal-resource and free modes remain unfinished.

The item-click editor and approved shared UI are retained. Shared UI is byte
identical. Level edits are already user-verified on an Autocannon20 ->25 through
map travel and save reload. This does not establish custom-stat persistence.

## Actual native queries

On an explicit click, queue one game-thread callback and resolve the current
ship/cargo item again. Recheck the current native compatibility catalog, then:

1. Item.GetCraftingActionCount(7).
2. InventoryLib.GetCraftingResources(7, item rarity, 0, action count, catalyst ID).
3. InventoryLib.GetCraftingResources(5, catalyst rarity, 0, 0, catalyst ID).
4. InventoryLib.GetTotalOwnedItemAmount(catalyst ID, true, true).
5. InventoryLib.HasCraftingResources on each cost map separately.

Exact local reflection identifies ECraftingType.ModifyWithCatalyst as7. Native
ModifyItemWithCatalyst dispatches CraftingAction_Internal with7 at RVA0x60b8dae.
The normal crafting path checks and removes materials before its lower catalyst
call. Catalog compatibility alone is consequently not a sufficient preflight.
This candidate never invokes that mutation path.

Nonempty fabrication and application rows are separate native quotes. Application also
requires a catalyst item; having materials is not a guarantee of ownership,
unlock, combined affordability or eventual crafting success. These quotes are
not reservations and do not imply atomicity of a future combined operation.
GetCombinedCraftingResourcesForCatalyst is no longer used as a full recipe.
Runtime resource values must be reviewed before assuming a fabrication plan.

Map replies must be bounded Lua tables with unique case-insensitive FName IDs and
nonnegative int32 counts. Unreadable maps, counts, bool results, stale selection,
equipment changes, close/back, master OFF, scheduler failure, or a changed native
catalog discard the query. Concurrent level/attribute work prevents admission.
Cancel clears the request/result; callbacks cannot repopulate a cancelled panel.

## Verification and packaging

tools/test_crafting_candidate.py runs the actual composed panel, native-query
callback and the full existing unified suite. It checks exact query arguments,
sorted costs, unaffordable replies, duplicate clicks, malformed maps, changed
seed/level/inventory/equipped/master/menu state, cancellation during a native
query and scheduler failure. No mutator API is called by the new fragment.
Fixtures do not prove the live UE4SS map ABI or native cost values.

The pending focused runtime test is: open the same unequipped Autocannon, scroll
to CATALYSTS, click COSTS on Kinetic Damage (or another listed catalyst), and
report that the cost section appeared. Agent reads CATALYST_COST_AUDIT and rows
directly. No materials should be consumed. This test requires installing the
candidate only after actual game-process exit; returning to main menu is not
exit. Do not overwrite the locked installation or the native0.5 DLL.

## Following implementation

After live cost-map review, implement normal native application with a fresh
compatibility/resource/item-state preflight and one selected native operation,
then verify returned Item, inventory membership, derived attributes and actual
resource changes. Keep ambiguous outcomes consumed, without retry or manual
refund. Free mode requires the separate lower native adapter; preview is not
free mode. Arbitrary fixed stats require native persisted override storage and
restore lifecycle, as documented in UnifiedItemEditorCandidate.

Attribution: EVERSPACE 2 Cheat Menu by Jackzxy123,
https://www.nexusmods.com/everspace2/mods/19 . Preserve existing licenses/notices.
