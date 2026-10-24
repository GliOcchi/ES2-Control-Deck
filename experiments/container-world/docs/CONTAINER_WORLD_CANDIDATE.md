# Container world membership candidate

Status: separate isolated overlay; not installed; offline behavioral fixtures PASS.
Adapted from the phantom-container idea already in upstream 1.4 and unchanged in
1.4.1. The exact update itself only corrected helper bindings.

## Behavior

The list includes a container only if Actor:GetLevel().OwningWorld has a valid
address matching the current player's world. Same-world streaming sublevels are
accepted; the actor need not live directly in PersistentLevel. Template objects,
foreign-world actors, failed level/world reflection and missing player context
are excluded. There is no permissive full-name/outer fallback and no permanent
world cache. Missing current world clears the list without a FindAllOf scan.

The scan resolves the player's world once, checks each candidate and sorts only
surviving actors. It keeps the existing ItemContainer discovery point; no new
periodic global scan is introduced. During menu polling, existing rows are
rechecked against the current world; absent current world leaves polling idle
until context recovers. Open/blast actions check again immediately before their
native calls, including after intervening reflection checks. No automatic pickup,
blast or harvest policy is changed by this list/action overlay.

Native opened/interaction flags remain untouched. Partial contents stay listed;
the existing independent emptiness checks and two-poll debounce remain intact.
The filter is deliberately separate from the upstream MarkBoxOpened writes.

## Evidence and limitations

The actor-level/world access is supported by the matching UE reflection and the
existing isolated Auto-Harvest candidate. tools/test_container_world.py executes
the generated scan, row action and debounce code with read-only native-state
proxies: same world, streamed level, foreign world, template/no level, invalid
object, cargo drone, travel before action, world switch during reflection, no
world/no global scan, and temporary versus sustained emptiness. It also compiles
the full Lua 5.4 monolith. This is not gameplay validation or a performance
benchmark. Actual UE4SS access to GetLevel/OwningWorld still needs runtime review;
unreadable valid actors will be absent rather than admitted by name guessing.

Later test alone after reward/editor priorities: compare a known ordinary crate,
partial collection, fully depleted crate, travel and a streamed area. Confirm no
real crates disappear and actions remain available in the current world. Agent
handles backup/install/log review. Restore stable main.lua to roll back.
The package contains only a main.lua overlay and documentation/hash metadata.

Control Deck is based on EVERSPACE 2 Cheat Menu by Jackzxy123:
https://www.nexusmods.com/everspace2/mods/19 . Existing MIT UI notices are retained.
