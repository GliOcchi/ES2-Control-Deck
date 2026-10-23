# Owned catalyst installation test, preserving proven free mode

User confirms previous free uncommon kinetic application and its damage benefit
persist after sector transition and save reload. Upstream1.4.1 has install/remove
UI but appends/replaces the Catalysts array in that path. Our tested path invokes
native ModifyItemWithCatalyst, including recalculation and native saved state.

INSTALL OWNED now selects an explicit second mode on the same guarded native
zero-cost path. Fresh owned catalyst amount must be >=1. After native item/ID/
attribute readback passes and ownership/material observations remain unchanged,
call reflected InventoryLib.RemoveOwnedItemAmount(typed FName,1) exactly once.
Matching PDB exec thunk RVA0x5f7fa84/length0x272 verifies FName,int -> bool and
dispatches native0x60a1aac. That native routine searches normal crafting/current
ship/storage sources. No direct inventory array/map edits or synthetic refunds.

Require fresh count equals before-1, recipe ingredient observations unchanged,
and same post-application item state/attributes after accounting. Native false
does not cause retry: confirmed count change can establish the observed outcome.
No-op, exception, wrong amount, material/context change or unreadable result is
ambiguous, consumes the session attempt and logs a warning without fallback.

The item application and catalyst removal are two native calls, not an atomic
engine transaction. If accounting fails after application, the effect may remain
without confirmed consumption; it must be inspected, never automatically retried.
This is a known limitation of the first test, not a completed generic transaction.
Normal fabrication is still unfinished and has no enabled control.

APPLY FREE remains a separate mode, skips owned removal entirely, and preserves
the already-tested zero-owned behavior. Same first-install restriction: only
kinetic uncommon/rare on unequipped Cargo equipment without affix/chips/catalysts.
Native read-only0.4 DLL and shared UI stay byte-identical. Only main Lua changes.

Actual composed callback fixtures pass both modes, typed FName/false preview,
current ownership loss, exactly one debit, no cross-mode fallback/reentrancy,
false-return actual-count verification, no-op/partial/throw/material/context
ambiguities, cancellation and stale item guards. Live owned debit and persistence
still need user testing. Guarded backup/install before that test.

Test with a different plain spare unequipped Autocannon and one owned Kinetic
Damage [Uncommon]. If none is owned, craft ONE in the game's normal crafting UI
without installing it. Open Control Deck catalyst COSTS, verify owned count,
INSTALL OWNED once. Inspect the catalyst/effect and remaining owned count;
agent reviews logs before requesting persistence. Preserve original attribution.
