# Roadmap source review

The user authorized preparing the remaining roadmap while away. Work stays in
isolated candidates, preserving installed 0.4.0 XP and the frozen stable Lua/UI.
The optional priority question is pending; readiness recovery is a focused
corrective first candidate while waiting. Lua modularization remains suspended.

## Reference provenance

The user-provided upstream v1.4 archive was found in Downloads:
`ES2 CheatMenu V1.4 19 1.4 2026-10-16T16-53Z 5HIShAH0G.zip`.
SHA256: `2BC0A26D7A18E0F85EF3FA5D73EEEB969EA51A0AA18132CDF280042A0D973B62`.
Only CheatMenu Lua sources were extracted into reference/upstream-v1.4 for
inspection. No bundled loader, UE4SS binary, shared UI or settings were installed.

## Auto-Collect

The stable callback permanently marks an address before its single readiness
check. Missing interaction/pawn therefore suppresses later notifications.
Upstream retries readiness once but releases its deduplication marker before
the pending operation finishes and permanently pins one-shot callbacks.
AutoCollectCandidate instead keeps pending identity through bounded readiness
checks, cancels on travel/toggles and never replays a native invocation. Offline
regressions pass; gameplay remains pending. Preserve container depletion guards.

## Equipment editor

Upstream ext/equip.lua provides useful field and function evidence. Its fallback
ItemAt searches all saved ships for the first matching array/index rather than
requiring current-ship identity. A Control Deck candidate must re-resolve the
current ship and confirm inventory/item identity at every write. Attribute ID
checks already exist upstream and should be retained alongside item identity.
Avoid cross-item catalyst-name caching: upstream builds the cache once from the
first selected item's compatibility list. Inspect native persistence/recompute
semantics before claiming level or attribute edits survive transitions.

## Harvest and cleanup

Upstream scans up to 60,000 Actors and falls back to a class-name substring for
minables, then repeatedly calls OnAutoHarvesting within 2 km. Prefer verified
MinableBase classification and bounded iteration, with explicit finite distance
and remaining-yield checks. Do not import that broad fallback blindly.

Upstream cl.lua contains native sale/dismantle paths alongside manual credits
fallback code. Review transaction semantics and authoritative inventory removal
before enabling any destructive automation. Separate consumables/commodities,
exclude equipment/favorites/equipped items unless an explicit option permits
them, and keep every option OFF initially. Offline classification fixtures alone
cannot establish atomic native inventory mutations.

## Sequence

1. Validate installed XP 0.4.0 from real user gameplay.
2. Stage and then separately validate loot 0.5.0.
3. Test Auto-Collect readiness candidate independently.
4. Use the user's priority reply for equipment editor versus harvest/cleanup.
5. Integrate reward controls into the existing UI only after native validation.
