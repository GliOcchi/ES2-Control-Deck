# Auto-Collect readiness candidate

Status: isolated Lua candidate; offline tests passed, gameplay pending. Not
installed. Test it separately after the native XP and loot experiments. The
installed stable script and shared Darker Elegant UI remain unchanged.

## Confirmed problem

The frozen 0.6.3.1 script marks a pickup address seen before scheduling one
800 ms callback. If InteractPull or the player pawn is unavailable then, the
callback returns and leaves the address seen. Later notifications are discarded.
This can miss naturally spawned pickups during initialization or travel.

Upstream v1.4 contains a readiness retry, but clears its duplicate marker at the
start of each callback and pins one-shot closures permanently. The candidate
implements the behavior inline in the existing monolith and retains Control
Deck's self-unpinning callbacks. No upstream module loader is imported.

## Focused behavior

The existing Auto-Collect Loot toggle, defaults, configuration keys, hotkeys and
UI are unchanged. A new pickup receives at most four readiness checks: at 800 ms,
then up to three 600 ms delays. Each resolves the current player and interaction
component again. Duplicate base/derived notifications share one pending record.
Exhausted readiness checks release the record for a later natural notification.

Once InteractPullItem is invoked, the pickup stays marked as attempted even if
the native call throws: an exception does not establish absence of side effects.
The candidate never replays collection or creates loot. It does not periodically
scan all actors or attempt existing pickups when the toggle is enabled.

Changing the toggle, master OFF or either ClientRestart path cancels pending
callbacks. A generation token prevents an old callback from consuming a new
record at the same address after travel or an OFF/ON cycle. The callback checks
validity, address and, when available, original full name before acting. UE4SS
object validity is still a runtime dependency; offline fixtures cannot establish
all engine lifetime semantics.

## Verification

`tools/test_autocollect.py` compiles the full monolith under Lua 5.4, including its
200-local limit, then executes the actual marked inline section against a
deterministic scheduler. Checks cover initialization retries, notification
deduplication, exhaustion and recovery, invalidation on travel/toggles/master,
changed identity, fresh player lookup, native exceptions and scheduler failure.
All one-shot callbacks unpin on execution or scheduling failure.

The patch generator reproduces the candidate from the frozen local baseline.
Outside the marked Auto-Collect section, changes are the diagnostic source
header and one reset call in each of the existing two ClientRestart branches.
Container depletion checks and all shared UI files are preserved byte for byte.

## Later gameplay test and rollback

Use a fresh save backup and test this candidate alone after native reward
validation. With Auto-Collect OFF, pickups must remain natural. Enable it and
spawn ordinary resource, credit and consumable pickups; confirm collection.
Toggle OFF/ON or travel while pickups initialize and confirm old callbacks do
not act in the new context. Existing hotkeys, material scrolling and partial
container interactions should remain functional. Inventory-full behavior is
left to the native collection routine; a returned call is not proof of pickup.

The staged ZIP is an overlay containing only `CheatMenu/Scripts/main.lua` plus
documentation and hashes. Close the game, copy the installed main.lua outside
Mods, and replace that file with the candidate. Restore the saved main.lua to
roll back. Do not copy upstream UE4SS.dll, configuration or shared UI from the
reference archive. No runtime claim is made before reviewing the actual log.

## Attribution

Control Deck is based on EVERSPACE 2 Cheat Menu by Jackzxy123.
Original: https://www.nexusmods.com/everspace2/mods/19
The existing MIT-derived ue4ss-ModMenu notices remain in the unchanged shared UI.
