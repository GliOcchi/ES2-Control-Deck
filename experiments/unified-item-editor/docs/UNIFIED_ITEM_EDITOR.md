# Dedicated item editor — r2 attribute diagnostics

R1 runtime evidence: the dedicated Autocannon screen opens and native catalyst
query displays 0 installed / 19 compatible catalysts. UE4SS.log also confirms
native level change to23. The screen reports no editable native ranges; it does
not reveal which per-attribute condition failed. No attribute mutation or its
persistence has been validated. Do not infer fixed ranges from that generic text.

R2 keeps every write restriction and adds read-only per-attribute reasons:
fixed range, active modifiers, out-of-bounds roll, unreadable metadata, ambiguous
attribute or base/roll mismatch. A bounded ATTRIBUTE_AUDIT log records ID,
validity, base/min/max/position and modifier count when a selection is opened or
refreshed. It never calls an attribute setter. Values shown to the user use six
significant digits, native labels when available, and readable fallback labels.
The next user action is only opening the same item again, without editing.
Agent reads those measured fields before changing eligibility or persistence.

The user requested a single item-click screen for level, stats and catalysts,
replacing EDIT LEVEL entry buttons. This first candidate derives from approved
Item Layout r6; its shared UI file is byte-identical. Only main.lua changes.
No installed file is changed by generation, tests or packaging.

Cargo equipment names and equipped overview tiles open the dedicated screen.
Back returns to the inventory; Refresh re-resolves the selected current item
and resets numeric fields from its actual values. Equipped items are read-only.
Consumables/devices/non-equipment cargo have no new mutation controls. Changing
ship, inventory, item membership, seed or template invalidates the selection.
Travel/master/menu lifecycle cleanup clears the editor and pending selections.

The screen groups current base values, native level, editable attribute values
and native catalyst inspection. Numeric attribute fields now take base values
within the displayed native min/max, converted to the native saved range
position by Item:SetAttribute. Existing modifier/affix/chip/catalyst exclusions
are retained for this first write validation: affected gear can still be read,
but unsupported attribute mutations are not offered. Level changes use the
existing CheatSetItemLevel recalculation, not raw level assignment.
Level/attribute requests exclude each other while queued and consume their
selection before native calls. Their effects invalidate old catalyst queries.

Both older component resolvers now accept equipment in Cargo only through the
native InventoryLib category0..7 classifier, checked again at mutation/query.
The dedicated screen does not bypass original equipped/stale-item guards.
No row displays its own level/attribute/catalyst entry buttons anymore.

## Catalyst scope and required next integration

This first runtime candidate queries installed/compatible catalysts per selected
item with GetCompatibleCatalystsForItem. It does not install or remove catalysts.
The user has authorized two distinct future actions: native resource-consuming
fabrication and free application. Neither is simulated with direct array edits,
resource reimbursement or preview=true. No disabled pretend installation buttons
are exposed as if the native adapter already existed.

Local reflection proves ModifyItemWithCatalyst(Item, CatalystID, bIsPreview)
returns an Item, not a success boolean. Its normal route consumes resources
and may involve native inventory/equipment lifecycle. Free application requires
the lower AddCatalystToItem adapter covered by NATIVE_CATALYST_LIFECYCLE.md and
CatalystTransactionCandidate, including ABI, identity, fresh compatibility,
resource and derived-state verification. That adapter remains to implement.
First validate the new selection screen, real native compatibility results and
one simple attribute's engine persistence before enabling catalyst mutations.

## Offline evidence and first gameplay test

Actual composed Lua fixtures compile both monoliths and execute actual ItemMgr
Tick, item click callbacks, dedicated form, absolute-value setter/readback,
level setter and queued catalyst query. Cases cover back/refresh, input reseeding,
equipped read-only, classifier failure, stale identity, master/menu cancellation,
cross-tool admission and query invalidation. Mocks do not prove native query
ABI, Slate visuals or save persistence.

After verified closed-game installation with fresh mod/save backup, select one
spare ordinary unequipped item without affix/chip/catalyst. First check that
clicking its name opens the correct screen and current fields/compatibility.
Then change one eligible attribute slightly within its limits, check the native
tooltip, travel and reload the save to compare the same item. Keep XP/loot OFF.
Do not ask for broad unrelated tests. Agent handles logs and installation.

Attribution remains Jackzxy123's ES2 CheatMenu (Nexus Mods 19) and existing
ES2 Control Deck/ES2TrainerUI notices. Runtime Lua modularization stays suspended;
all new fragments are inlined during generation. Main branch is not changed.
