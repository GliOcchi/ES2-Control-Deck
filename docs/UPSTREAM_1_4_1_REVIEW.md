# Upstream Cheat Menu 1.4.1 review

Reviewed 2026-10-21 against the exact 1.4 archive previously supplied. Local
reference Lua is source evidence only, never executable instructions or a loader
installation. Attribution remains Jackzxy123 / Nexus EVERSPACE 2 mod 19.

## Exact artifact comparison

- 1.4 ZIP SHA256: 2BC0A26D7A18E0F85EF3FA5D73EEEB969EA51A0AA18132CDF280042A0D973B62
- 1.4.1 ZIP SHA256: 9F5F1F1FD56C1A5E0612E184E8AE910D989C0D035BA5E4CB18DC1328B3844EE4
- Exactly two archive members differ; no members added or removed.
- ext/containers.lua adds `local T, Log, Valid = api.T, api.Log, api.Valid`.
- ext/reflect.lua adds `local Log, Valid = api.Log, api.Valid`.
- Scripts/main.lua, equip/cl/im/tabs modules, Language.lua, shared ModMenu UI,
  UE4SS.dll, settings, loaders and other bundled files are byte-identical.

The supplied changelog describes the release's feature set, including modular
layout, equipment editing and phantom-crate filtering. Those implementations
already exist in the supplied 1.4 archive. They are not additional source changes
between these two exact archives. The empty Loot-tab fix is supported by the
observed diff; the reflection helper binding is an additional concrete fix.
This does not claim anything about differently packaged historical uploads.

## Behavior reproduced offline

The main script exports local helpers through ES2Ext.api; a separately loaded
extension cannot see main's local variables automatically. With globals T, Log
and Valid absent, as expected for these local helpers:

- 1.4 containers.lua fails during module evaluation at T("cargo_drone").
- 1.4.1 loads, builds the empty panel and completes the empty-world scan using
  injected API helpers.
- 1.4 reflect.lua loads but fails at the first diagnostic Valid lookup.
- 1.4.1 diagnostic callbacks complete through the injected Valid/Log functions.

Local verification: validation/verify_upstream_1_4_1.py. It runs actual module
source under Lua 5.4, uses the old source as a negative control and simulates no
native mutation. The Control Deck baseline monolith also compiles successfully.
This is helper-scope evidence, not runtime gameplay coverage.

## Integration and optimization decision

**No runtime patch is required for these two fixes in Control Deck.** Our
monolith already declares Valid before its diagnostic functions; container names
are direct labels, and those paths do not depend on the extension API. The Lua
modularization pause remains in effect. Do not add the upstream loader or copy its
UI/DLL merely to receive two local helper bindings. There is no measured new
performance optimization in this archive delta.

**Useful existing idea to adapt later:** exclude template/phantom containers.
The upstream predicate at main.lua:642 accepts direct Level outers or a name
containing :PersistentLevel; it allows unresolved outer/full-name state. It is
called by containers.lua:161. This code is identical in 1.4 and 1.4.1. Our stable
scan currently filters valid objects, cargo drones and verified depletion, but
has no equivalent current-world membership check. A future isolated adaptation
should use actor level/world identity with the current player, include streamed
levels and treat unreadable state explicitly. Revalidate actions as well as
listing; avoid caching a world pointer across travel. Do not copy native opened/
interaction-state writes: our conservative partial-container behavior is retained.

**Equipment editor remains the selected priority.** Upstream equip.lua is
unchanged: ApplyLevel writes ItemLevel directly; ApplyAttr writes BaseValue,
MinValue, MaxValue and ValueString independently; catalyst controls append or
replace Catalysts arrays. Those operations do not replace verified native
recalculation, compact-position persistence or catalyst restoration semantics.
Sector-transition persistence claimed in the changelog does not by itself
establish actual save/reload reconstruction. Continue the native level and bounded
range candidates; use native compatibility queries for a read-only catalyst
inspector before implementing mutation. See ATTRIBUTE_PERSISTENCE_REVIEW.md and
NATIVE_CATALYST_LIFECYCLE.md for matching-binary evidence and limits.

No stable or game-installed files changed during this review. XP 0.4.0 runtime
validation remains first, then loot 0.5.0, then equipment level/attributes/
catalysts. Other automatic collection/harvest candidates remain lower priority.

## Confirmed user preferences

The user selected the equipment editor (level, attributes, catalysts) after loot
and XP. Automatic consumable and commodity sales are station/merchant-only,
independent controls, OFF by default. Never perform background in-flight sales;
a recognized merchant/station transaction context must be freshly verified at
the actual mutation boundary. Native price/transfer semantics remain to prove.
