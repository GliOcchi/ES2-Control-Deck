# Native reward paths — verified static findings (2026-10-20)

## Method and build identity

Analyzed the on-disk executable only, with its adjacent 1,977,495,552-byte PDB.
A standalone C++ DIA inspector was compiled locally with MSVC. DIA loadDataForExe
successfully loaded the matching PDB for the supplied executable.
No game-process attachment, runtime patch, DLL injection or gameplay write occurred.

EXE: ES2-Win64-Shipping.exe, 168,171,008 bytes.
SHA256: a1a9fddc28be71d2564755f64d34eff93c41af0367ef78071a7f0b19546e3815
Preferred image base: 0x140000000.
RVA values below identify this build only. They are NOT approved patch addresses.
Use the separate JSON signature map for reflection layouts; never assume it
validates a later executable.

Tools and retained evidence:
- tools/pdb_rewards_inspect.cpp and build_pdb_inspector.cmd
- tools/inspect_native_reward_code.py
- validation/phase_b/native_reward_symbols*.tsv
- validation/phase_b/disassembly/*.asm.txt and manifest.json
The disassembly is local reference evidence, not source code to publish.

## Why the reflected Lua hooks missed calls

1. ULootDropComponent::InitializeComponent calls native InitLootDrop directly.
   Call site RVA 0x1a6c1fb -> InitLootDrop RVA 0x149c7d8.
   That invocation does not execute execInitLootDrop.

2. execOwnerHealthDepleted for ULootDropComponent decodes the four reflected
   input arguments, then calls native DropLoot(false) directly.
   Call site RVA 0x1aaf356 -> DropLoot RVA 0x1b31a70.
   It does not invoke execDropLoot. This explains a loot.death pre/post pair
   containing pickup creation without a loot.drop callback in the live trace.

3. Native UXPComponent::OwnerHealthDepleted calls native UGameplayLib::AddXP
   directly in its cold fragment, at call site RVA 0x38ba05c.
   UGameplayLib::AddXP directly invokes UPlayerData::AddXP (RVA 0x6054220).
   A reflected hook on GameplayLib.AddXP therefore cannot observe that direct call.
   UHealthComponent::TakeDamage directly invokes the native XP death handler at
   call site RVA 0x13c7ec0. The surrounding code checks for UXPComponent class
   compatibility and a zero GainCondition (HealthDepleted) before this call.
   This provides a concrete path that bypasses execOwnerHealthDepleted as well.
   It does not establish which branches executed in the user's live session.

Pinned UE4SS LuaMod.cpp RegisterHook installs callbacks via UFunction::RegisterPreHook
and RegisterPostHook. Reflection hooks and native implementation detours are
different interception points. Repeating the same Lua kill test cannot resolve
this coverage gap.

## Loot generation

ULootDropComponent::InitLootDrop (RVA 0x149c7d8, primary length 0x10a8):
- Gets the owner, initializes a local random stream and computes IsHarmlessNPCForPlayer.
- Empties LootToDrop.
- Handles a named unique LootID branch separately.
- At RVA 0x149c971, a true harmless result skips the ordinary random-generation
  path and jumps to RVA 0x149d719, where FixedLootEntries are still processed.
- The ordinary path determines item level, applies rarity inputs and calls
  UItemLib::GetRandomLoot with the component's LootQuantityFactor and rarity values.
- This is a generation-time decision; DropLoot consumes prepared entries.

UGameplayLib::IsHarmlessNPCForPlayer (RVA 0x19d9d4c):
For an ESPawn with available player/game-instance data, compares
player.PlayerLevel - owner.NPCLevel >= gameInstance.HarmlessLevelDifference.
The instance offset 0x6a4 matches the named reflection property.
This is a shared predicate. Changing its global threshold is not an isolated
loot-only implementation and remains outside the intended solution.

DropLoot (RVA 0x1b31a70, primary length 0xd11):
- Checks bEnableLootDrop and an additional internal drop guard.
- Updates the repeat-drop guard from AllowSubsequentDrops.
- Resets LastSpawnedPickups and respects proximity/player-damage constraints.
- Spawns from prepared entries.
Any eventual feature must preserve this native drop lifecycle rather than replaying
DropLoot or regenerating an existing list after a kill.

These are static paths, not a claim that every enemy executes every branch.
Unique/fixed rewards must not be conflated with ordinary random drops.

## Enemy XP

UXPComponent::InitializeComponent copies XP from NPCLevelingData.XP (offset 44)
when available for a non-player owner. The reflected XP property is at component
offset 0xb8; NeededPlayerDamageRatio is at 0xc0.

UXPComponent::OwnerHealthDepleted:
- Locates faction and maximum hull/armor/shield hitpoints.
- Uses the player's recorded damage ratio against NeededPlayerDamageRatio, with
  an instigator/player-controller fallback on another path.
- Requires player data and a player level below the maximum.
- For ESPawn owners, scales the component XP using the level difference d:

| d = player level - NPC level | Factor on entry XP |
| --- | ---: |
| d <= 0 | 1.00 |
| d = 1 | 0.75 |
| d = 2 | 0.50 |
| d = 3 | 0.25 |
| d >= 4 | 0.00 |

The scaling instructions are in cold code RVA 0x38b9f68 onward. The handler
WRITES the scaled value back into its own XP field before the grant.
This is vanilla code behavior; the diagnostic did not perform these writes.

The path also checks ESGameModeBase.bPreventXPComponentGain (offset 0x4a8),
may display positive XP through the HUD, then calls AddXP only for positive XP.
GameplayLib.AddXP delegates to PlayerData.AddXP, which handles normal progression.

The XP factor table is independent of HarmlessLevelDifference in this observed
handler. The static function could be missed by a reflected Lua hook even if
XP was actually earned. No XP amount from the user's session was established.

## Observer correction

GetCurrentThreadId returns a fresh LuaType::ThreadId userdata. Its ToString()
member serializes std::thread::id (pinned UE4SS/src/LuaType/LuaThreadId.cpp).
The development observer is now v0.1.1 and uses that string as the scope key.
The test double now creates a fresh wrapper on every query, reproducing the
identity behavior that v0.1 got wrong.
Five isolated test groups passed; results are in trace_0_1_1_isolated_tests.json.

The installed v0.1 observer was not changed or reloaded. Fixing its thread key
alone would not fix the native-call coverage gap, so no repeat game test is requested.

## Next native diagnostic — concrete scope

Use a read-only native implementation observer, initially for:
- ULootDropComponent::InitLootDrop(this, int ItemLevelOverride, int Seed)
- ULootDropComponent::DropLoot(this, bool AllowSubsequentDrops)
- UXPComponent::OwnerHealthDepleted(this, Actor*, Actor*, Controller*)

Log bounded scalar snapshots at those true C++ boundaries. Correlate any native
AddXP observation only within the synchronous native XP death scope. Do not use
a global XP multiplier or repeat XP grants, and do not modify the component's XP,
NPC level, health, predicate result, parameters or native return value.

Before enabling a detour, verify executable identity, resolve the native target
against matching symbols/validated signatures, verify ABI and hook-library
behavior, and refuse unsupported builds. Forward each original call exactly once.
Check coexistence with existing hooks; do not overwrite someone else's trampoline.
Keep all engine objects within the current invocation; retain scalar diagnostic
data only. Capture must remain bounded and off when the temporary observer is disabled.

This is the design for a subsequent diagnostic, not an implemented native hook.

## Build status and deployment

The working bridge remains 0.2.0-dev; stable Control Deck and game files are intact.
Update: the user replaced UEPSEUDO_PAT and attempt 2 of run 39521982058 succeeded
for 0.2.1-dev. See validation/BUILD_SUCCESS_0_2_1_ATTEMPT_2.md. Dependency access
is restored. The separate 0.3.0 read-only native observer is documented in
NATIVE_OBSERVER_0_3_0.md; its build/runtime status must be checked independently.
The local standalone DIA tool's successful build is not a build of the game mod.
