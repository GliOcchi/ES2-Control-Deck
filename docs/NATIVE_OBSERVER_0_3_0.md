# Native implementation observer 0.3.0-observer-dev

This is a temporary diagnostic, not a loot/XP adjustment mod. All five bridge
functions and their fail-closed results remain unchanged. The legacy bridge
status string describes unavailable reward-modification capabilities; the
observer's separate READY/ABORT messages describe diagnostic interception.

## What is observed

Four real C++ implementations, not their reflected exec wrappers:
ULootDropComponent::InitLootDrop, ULootDropComponent::DropLoot,
UXPComponent::OwnerHealthDepleted and UGameplayLib::AddXP.
The last function is logged only within a synchronous, same-thread native XP
death scope. Unrelated mission/exploration XP is not labeled enemy XP.

The observer forwards each original invocation exactly once with the original
arguments and return value. Diagnostic logging also preserves the native call's
Win32 LastError value. It does not change reward parameters, properties, global
level thresholds, enemy level/health/color, or vanilla eligibility checks.
MinHook installs code detours to observe execution; the diagnostic does not make
gameplay-data writes. No artificial pickups or XP grants are generated.

Loot logs contain component/owner addresses for within-session correlation,
entry count, spawned-pickup count and quantity factor. They do not claim an actor
class or NPC level from an unchecked raw actor layout. XP logs contain the
component XP before/after the vanilla handler, grant arguments/result and count.
Reads use ReadProcessMemory inside the current call. An unavailable read is
logged as unavailable, not interpreted as zero or valid gameplay state.
No UObject is retained across calls, save loads or travel.

## Guarded opt-in

The diagnostic is OFF unless ES2RewardsNative/observer.enabled contains exactly
READ_ONLY_OBSERVER_V1 on its first line. The dedicated test package includes
this marker, making installation an explicit diagnostic opt-in. Removing the
marker takes effect on the next game launch.

Before any detour is enabled, the code checks the game EXE SHA256:
a1a9fddc28be71d2564755f64d34eff93c41af0367ef78071a7f0b19546e3815
and compares all four native entry fingerprints in memory to the exact build
examined with its matching PDB. Another build or an existing native entry patch
causes refusal. All four trampolines are prepared before activation and entries
are checked again before the batched enable. This is deliberately limited to
the inspected game build; there is no signature guess/fallback.

Capture limits are 32 loot-init, 16 loot-drop and 16 XP-death invocations, each
with begin/end records. Up to four grants per sampled death are logged; the
end record counts all nested grants. Later calls still execute normally.
There are no scans, ticks, key binds, retries or unbounded event logs.

The observer pins its DLL for the process lifetime. Hot unloading/reloading is
unsupported: close and restart the game to enable/disable it. On uninstall,
observation is disabled and owned detours are removed only if their entry bytes
still match our patch. Trampolines remain allocated until process exit so an
in-flight original call cannot execute freed code. A later third-party patch is
not overwritten during cleanup.

## Validation before game testing

The standalone native/observer-tests target uses the same observer source and
MinHook revision as the DLL, without UE4SS or a running game. It exercises actual
detours on local test functions: exactly-once forwarding, integer/float/bool and
pointer ABI, return preservation, unchanged fixture data beyond original writes,
thread-local XP association, capture limits, missing opt-in and unsupported EXE
refusal. It also prepares but never executes trampolines for copies of the four
game entry fingerprints. This is not a substitute for runtime validation.

The Actions workflow runs these contracts before downloading/building UE4SS.
Only a successful full Actions build establishes the DLL compiled against the
pinned UE4SS; game compatibility remains pending until the dedicated test.

## Installation and one runtime capture

Close the game. Back up ES2RewardsNative, ES2RewardsBridgeTest and any enabled
ES2RewardsTrace marker outside Mods. Install the two folders in this package
under ES2/Binaries/Win64/ue4ss/Mods. Keep CheatMenu, shared UI, settings and
mods.txt intact. Disable the earlier Lua ES2RewardsTrace diagnostic to avoid
duplicate observations during this capture.

Launch once, load a save, enter a fresh combat area and defeat 2-3 ordinary
enemies near the player's level. Do not activate the Numpad 5 global-threshold
experiment. Expected log lines:
- ES2RewardsObserver/v0.3.0 READY native_detours=4/4 read_only=true
- ES2RewardsBridgeTest SUMMARY 6/6 passed; failures=0
- BEGIN/END loot.init and loot.drop records, and XP death/grant records when
  the native game paths execute and eligibility permits.

An ABORT is a refused diagnostic, not evidence of absent rewards. Retain the
log for analysis and do not repeat the same test or bypass the build guard.
The agent can read UE4SS.log directly after the user reports completion.

Rollback: close the game and restore the exact backed-up mod folders and trace
enabled marker. Restoring the DLL while the game is running is not supported.
Keep LICENSE_MINHOOK.txt and THIRD_PARTY_NOTICES.md with redistributed binaries.
