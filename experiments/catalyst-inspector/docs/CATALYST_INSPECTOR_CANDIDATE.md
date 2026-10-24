# Read-only catalyst inspector candidate

Status: isolated overlay, not installed; deterministic offline callbacks PASS.
The stable monolith, shared UI and installed XP 0.4.0 remain unchanged.

## Scope and native evidence

Adds a CATALYSTS button to existing equipment rows. Only current-ship unequipped
equipment is eligible. Shows installed catalyst IDs and the exact native
compatible results, with native localized names where available. It does not
synthesize catalyst_affix IDs, append/remove catalysts, call crafting, change
resources or expose a mutation button. Counts distinguish installed IDs from
compatible IDs; compatibility is not proof of ownership or blueprint unlock.

Matching EXE/PDB: UItemLib::GetCompatibleCatalystsForItem RVA 0x60aeb24, length
0x61f. Reflection parameters: ItemToModify, Rarity, bNeedsToBeUnlocked,
bNeedsToBeInInventory; return is UInventory. The inspector calls false,false to
inspect compatibility independently of crafting ownership/unlocks.

The query allocates a new transient Inventory at 0x60aefa4, InitSize at
0x60aefcc, GenerateItem at 0x60af0a6 and AddItem at 0x60af0d1. These calls build
the returned catalog inventory, not a request to insert items into player cargo.
The direct call inventory also reads weapon DPS, templates, legendary attributes,
categories, owned quantities and blueprint status. Static evidence is not proof
of every transitive side effect. Do not call it every frame or as a setter.

## Selection, lifecycle and work limits

The rendered button captures scalar inventory/item/template/seed identity.
Re-resolve on click and in the game-thread callback. The request additionally
records GI/PlayerData, level, rarity, grade and every installed catalyst ID.
Unknown rarity, missing arrays, case-insensitive duplicates, unreadable identities
and oversized arrays are refused. Recheck state after copying native results.
Result arrays are capped at 256 entries; this bounds Lua processing, not native
query allocation cost. Query exceptions consume the request without auto retry.

Only one pending request is admitted. Actual user clicks query once; repeated
renders reuse scalar display data and perform no query. New clicks query afresh,
so there is no first-item compatibility cache. Travel/save/ship switching, master
OFF, view changes, menu reopening and request cancellation invalidate work.
A closed menu or changed tab stops a queued query. Native result objects are not
retained in display state: only strings/numeric identity and lists are saved.
Changes in captured state invalidate displayed results on the next item refresh.
Changes outside this snapshot require an explicit fresh click; this is a display
inspector, never an authorization cache for future catalyst installation.

## Verification and later gameplay

Run tools/apply_catalyst_patch.py then tools/test_catalyst_inspector.py with the
provisioned Lua 5.4/Lupa runtime. Tests drive actual generated button callbacks,
compile the full monolith, reject stale rendered rows/inventory/template/seed,
reject changes while queued, exercise query exceptions/cancellation/scheduler
failure and duplicate/oversized results, enforce game-thread querying, forbid
writes to source-item proxies and show that repeated rendering performs no query.

After reward tests, the agent can back up and install this overlay alone. Inspect
two different spare unequipped items, compare installed IDs/native compatibility,
repeat a click, close/reopen and travel. Confirm no new player-cargo items or
resources changes and inspect actual localized names. No runtime claim yet.
Do not stack this overlay with other candidates; restore stable script afterward.
Build-time fragment inlining does not resume runtime Lua modularization.

Control Deck is based on EVERSPACE 2 Cheat Menu by Jackzxy123:
https://www.nexusmods.com/everspace2/mods/19 . Existing MIT UI notices are retained.
