# Native XP experiment 0.4.0

This development build adds two independent, OFF-by-default enemy XP options:
remove the level-difference penalty, and multiply the resulting XP by a finite
factor from 0 through 100. Loot modification is not implemented in this build.
The stable Control Deck Lua/UI, settings and main branch are unchanged.

## Calculation and native lifecycle

At the exact supported UXPComponent death-handler scaling block:

- OFF: execute the original machine-code trampoline unchanged.
- Penalty removal only: retain the component XP entering the scaling block.
- Multiplier only: apply the vanilla level factor, then the configured multiplier.
- Both: use entry XP times the multiplier.
- Invalid/negative/nonfinite entry XP or nonfinite output: use the original block.

Example with component XP 100 and player three levels higher: vanilla=25,
penalty removal=100, multiplier-only at 2x=50, both at 2x=200.
A level gap >=4 remains zero with multiplier alone and yields 200 with both.
These are calculation examples, not claims about guaranteed loot or XP eligibility.

The adapter is entered only after the native contribution/faction/instigator,
player-data, player-level cap and ESPawn type checks. It replaces only the inline
level scaling. Native game-mode XP prevention, HUD display and the original
positive-XP grant path run afterward with the computed reward. No extra AddXP
call, replayed death event or manual grant is introduced.

Only the reward component's XP field is written, at the location where vanilla
also computes/stores that reward. NPC/player level, combat attributes and the
global HarmlessLevelDifference are not written. Mission/exploration XP and other
AddXP callers are unaffected. Non-ESPawn components do not enter this block.

## Exact-build controls and machine state

The existing observer must first verify the EXE SHA256 and activate its four
validated detours. The XP module additionally verifies the complete 255-byte
cold fragment and the 71-byte contribution/cap guard region. A mismatch refuses
activation; there is no build-guessing fallback.

The new MinHook target is RVA 0x38b9f89; continuation is 0x38b9fed in that exact
EXE. These addresses are not valid for another game build. The original block's
first twelve bytes are two complete instructions; MinHook prepares a standard
trampoline before activation. Its 32-byte entry is rechecked before enabling.

A small call-free MASM adapter takes one aligned atomic 64-bit snapshot of the
options and float bits. It preserves RAX/RCX/RDX, all other GPRs, XMM0/XMM1 and
RFLAGS and MXCSR control/status, with no C++ calls, logging, allocation, Win32 API or engine-object cache.
Optional arithmetic locally masks FP exceptions so a rejected overflow safely
falls back even if the caller unmasked overflow; the original FP state is restored
before original/continuation execution, including on the OFF path.
The remaining vector registers are untouched. The next native instruction
assigns RCX and calls GetESGameModeBase; replaced-block ECX/XMM0/flags are not
live inputs there. The options affect calculations beginning after the snapshot;
an already-running calculation may finish using its earlier snapshot.

The module remains pinned by the observer. No hot unload/reload is supported.
Stop makes the options OFF, removes only a still-owned entry patch and retains
trampoline storage until process exit.

## Opt-in and experimental Lua API

ES2RewardsNative/xp_experiment.enabled must contain XP_POLICY_EXPERIMENT_V1 on
the first line. Without it the XP adapter is unavailable. Presence makes the
experimental capability available, but does not enable either reward option.

Only the dedicated ES2RewardsXPTest Lua context receives:
- ES2RewardsExperiment_XPGet(): ready, remove_penalty, multiply, multiplier.
- ES2RewardsExperiment_XPConfigure(remove_penalty, multiply, multiplier):
  success, reason. Exactly two booleans and a number-convertible value are required.
  NaN, infinity, negative values and factors above 100 are rejected without change.
  Enabled options are rejected unless the adapter is available.

Both flags are published together with the float in one lock-free atomic word.
There is no saved configuration or automatic activation. Restart returns to OFF.

The five V1 bridge functions keep their exact names/results, including the
historical BRIDGE_ONLY status. That protocol still exposes no reward capability;
only the isolated experiment can configure this build. Do not expose new Control
Deck toggles until the experiment passes runtime validation.

## Tests completed before packaging

Pinned UE4SS applies C++ flags to every ordinary target after adding mods.
The initial full build compiled C++ and passed contracts but failed to link the
MASM object because those flags reached ml64. AddMasmObject.cmake now assembles
the adapter through an explicit custom command, outside target compile flags.
Both DLL and standalone CMake fixtures use that same helper; the fixture adds
the offending C++ flags deliberately to catch regressions before building UE4SS.

- Existing native observer contract suite still passes.
- Production adapter and actual MinHook execute copied, isolated arithmetic from
  the supported block, with all branch targets/constants relocated to test memory.
  No game function, process attachment or game data is involved.
- OFF, penalty-only, multiplier-only and combined cases pass for level gaps -2..12,
  plus fractional/zero factors, invalid settings, overflow and nonfinite fallback.
- Fixtures verify only the component XP slot changes; owner/player memory,
  RAX/RCX/RDX/R8/R10/R11, XMM0-5, arithmetic flags and LastError are preserved.
- Unmasked-overflow and MXCSR fixtures verify safe fallback and restored FP state.
- A 10000-iteration concurrent configuration fixture checks untorn snapshots.
- Stop restores original arithmetic.
- Lua 5.4 tests verify default OFF, bad-input refusal, enable/disable callbacks
  and absent/unavailable API failure paths.
- The installer fixture verifies hashes, backup, stable-file preservation and
  rollback after an injected copy failure.

Successful compilation and fixture tests do not establish game compatibility.
The previous 0.3.0 runtime capture is documented in NATIVE_OBSERVER_0_3_0_RUNTIME.md.

## One runtime capture and rollback

Close the game. Install the three package folders with the manifest-verifying
installer using PackageKind xp and the package's exact BUILD_SOURCE commit.
Back up outside Mods before replacing the native/diagnostic files.
Keep stable CheatMenu/shared, other mods and mods.txt intact.

At startup expect native version 0.4.0-xp-dev, XP READY options OFF, the unchanged
bridge SUMMARY 6/6, and ES2RewardsXPTest READY options OFF.

Load a save below the game level cap. Ctrl+Alt+F8 enables BOTH XP options at 2x.
Defeat one ordinary near-level enemy and, if available, one at least four levels
below the player. Do not use Numpad 5. Ctrl+Alt+F9 returns BOTH options OFF;
defeat one more ordinary enemy to capture restoration. The native observer logs
entry XP, resulting XP and the single original grant.
The grant observation also reads PlayerData level/XP before and after the original
call, resolving current game-instance/player-data pointers each time. It logs
player_delta only when both reads succeed for the same PlayerData address;
unavailable is not interpreted as zero. No object is retained beyond that call.
This can distinguish actual progression from AddXP's non-success-indicating bool.
The expected combined
value for an eligible ordinary enemy is entry XP times 2, with no level reduction.
The user should report completion; read UE4SS.log directly.

These kills change earned XP while the experiment is ON. The normal level cap
still applies. Empty loot lists are unrelated to this XP-only experiment.

Rollback with the game closed: restore all backed-up files, remove only files
listed as newly introduced in INSTALL_RECORD.json, and preserve the old trace
marker state. Do not recursively delete another mod or replace stable Lua/UI.
Keep MinHook notices/license with redistributed binaries.

