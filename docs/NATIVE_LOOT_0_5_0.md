# Native loot experiment 0.5.0

Status: candidate, gameplay validation pending. Keep the installed XP 0.4.0
experiment until its separate runtime test is complete. The stable Control Deck
and its five V1 bridge functions are unchanged. Private experiment APIs do not
advertise a completed feature to the stable UI.

## Behavior

Two independent options start OFF: remove the low-level NPC loot penalty and
multiply ordinary loot quantity. XP has separate settings and controls. Neither
option changes NPC level, health, the global harmless threshold, item level or
rarity. The multiplier accepts finite values from 0 through 10, default 1.

The existing observer owns InitLootDrop. A single callback owner captures a
coherent settings snapshot for each natural invocation. Thread-local scopes
hold scalar addresses only and unwind on normal return or C++ exceptions.
Sixteen nested scopes are supported; deeper scopes pass through unchanged.
Canonical native ESPawn and IsPlayerPawn queries exclude other actors, player
pawns and remotely controlled player vessels. An unreadable actor or a changed
component owner cancels attribution. No game object is retained across calls.

The shared harmless predicate is intercepted at its function boundary, but its
original result changes only at the verified InitLootDrop return address, inside
an eligible active NPC scope with penalty removal enabled. Every other caller
receives its original result. The original predicate executes exactly once.
This replaces the earlier proposal for a new inline gate adapter; the scoped
boundary provides the same local behavior without another assembly patch.

The generator boundary forwards its original hidden return buffer, stream,
type, level and rarity exactly once. Only the quantity argument on the two
verified ordinary InitLootDrop calls can change. Fixed and unique paths and
DropLoot remain native. Existing generated lists are never regenerated.

Quantity multiplies the native number of generation attempts, which is truncated
to an integer. Native zero draws remain zero and weighted outcomes may produce
no item. A 2x setting does not guarantee two pickups or identical copies. Invalid
native quantities, overflow or an effective factor above 32 fall back to the
original quantity; the native baseline is never clamped down by this guard.

## Controls and runtime test

The package marker is `loot_experiment.enabled` containing
`LOOT_POLICY_EXPERIMENT_V1`. The dedicated ES2RewardsLootTest Lua state exposes
private Get/Configure APIs and rejects invalid startup settings.

- Ctrl+Alt+F6: both loot options ON with multiplier 2.
- Ctrl+Alt+F7: both loot options OFF.
- Restart: both options OFF again.

After XP 0.4.0 validation, close the game, back up saves, install this candidate
and confirm READY plus bridge 6/6 in UE4SS.log. Leave XP OFF to isolate loot.
Enable loot before entering a fresh area so actors generate new lists. Compare
ordinary near-level and at-least-four-levels-lower enemies, then disable and
enter another fresh area. Record INIT, LEVEL_GATE and ROLL samples alongside
natural init/drop observations. Do not use the earlier Numpad5 threshold test.
Do not infer exact loot ratios from a few random drops or from fixed rewards.

## Compatibility and ownership

The exact executable fingerprint, helper bodies, call sites and entry bytes
must match. Offline verification checks relative call targets and confirms that
loader relocations do not overlap guarded regions. Configure rechecks owned
entry patches and caller/helper fingerprints; conflicts revoke capability and
turn both options OFF. Initialization rollback and shutdown touch only owned
hooks. Trampolines and callback storage stay pinned for active invocations;
the module never uninitializes the shared MinHook instance.

Each diagnostic boundary preserves LastError and MXCSR. Diagnostics are capped;
the caps do not limit feature operation. Other generator/predicate callers use
their original arguments/results without scope reads.

## Validation and limits

Local CMake/Ninja contracts pass for observer, XP and loot. Loot contracts use
the production C++ modules and MinHook with an actual native hidden-buffer
return fixture. Cases include independent flags, NPC/player exclusion, exact
callers, changed owners, recursion overflow, thread isolation, settings snapshots,
exceptions, malformed numbers, native quantity fallback, diagnostic caps, code
conflicts and stopping during an active invocation. Lua controls and the
backup/verification/rollback installer fixture also pass. Exact supported-EXE
guards pass offline. Production DLL compilation and gameplay remain separate
checks; fixtures do not establish in-game reward behavior.
