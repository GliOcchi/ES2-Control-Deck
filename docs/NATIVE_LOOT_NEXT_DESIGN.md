# Loot options — offline design notes after XP 0.4.0

Status: static evidence retained for the implemented 0.5.0 candidate; see
`NATIVE_LOOT_0_5_0.md` for the final interception design and validation status.
The installed test build remains XP 0.4.0. Keep the loot candidate separate from
its runtime result. Source evidence is local disassembly from the matching EXE/PDB.

## Confirmed generation points

ULootDropComponent::InitLootDrop:
- RVA 0x149c971 tests the saved harmless result in SIL.
- Conditional branch at 0x149c974 skips to fixed entries at 0x149d719.
- The ordinary-path continuation is 0x149c97a.
- A named unique LootID follows a separate branch and jumps to fixed entries at
  0x149c96c; it never reaches the ordinary harmless gate.
- LootQuantityFactor is loaded at 0x149d3b5 and 0x149d3f1, and passed as the
  final float to UItemLib::GetRandomLoot at call sites 0x149d3db / 0x149d41a.
- Those calls are alternative ordinary branches, with native append/assignment
  afterward. Fixed/unique entry handling does not consume that quantity parameter.
- DropLoot should remain untouched: consume the prepared list once with normal
  bEnableLootDrop, repeated-drop, proximity and player-contribution safeguards.

The shared IsHarmlessNPCForPlayer predicate and HarmlessLevelDifference must
remain unchanged globally. A future build can override only the ordinary
InitLootDrop gate, leaving enemy levels, health and classification unchanged.

## Quantity factor semantics verified offline

Matching DIA symbols:
- UItemLib::GetRandomLoot: RVA 0x149e720, primary length 0x612.
- UItemLib::GetRandomItemGenerationInfo: RVA 0x149d9c8, length 0x5bd.

GetRandomLoot forwards the original random stream, item level and rarity/quantity
parameters to GetRandomItemGenerationInfo. It constructs the returned pickup list
through the normal native item-generation path. No extra containers are needed.

At 0x149da5c..0x149daa0 the latter function draws an integer between configured
min/max counts using the native stream. At 0x149daaa it multiplies that count by
the final quantity factor; 0x149daaf truncates it to an integer iteration count.
Non-positive counts skip the generation loop. Individual weighted outcomes can
also yield no item.

Therefore a 2x quantity factor means more native generation attempts, not a
guarantee of two pickups or a duplicated copy of each item. A drawn zero remains
zero. Rarity is a different argument and should remain unchanged in the first
quantity experiment. Item level should remain native.

## Candidate implementation constraints

- Separate OFF-by-default remove-penalty and multiplier flags, independent of XP.
- Scope a coherent settings snapshot to a single natural InitLootDrop invocation.
- Override the harmless result only at the verified ordinary init call site
  inside an eligible NPC scope. The final candidate uses a function-boundary
  detour with an exact return-address filter; other callers receive the original
  result. Never write the global threshold.
- For quantity, alter only the argument on the two verified ordinary call paths,
  forwarding the original generator exactly once. Never replay generation/drop.
- Restrict quantity changes to ESPawn/NPC owners: components on crates, asteroids
  and other actors must not be changed merely because they use InitLootDrop.
- Use the verified native ESPawn class and IsPlayerPawn queries for this filter;
  the candidate guards both helper bodies and their callees. Do not assume a raw
  owner class pointer is validated solely because ReadProcessMemory succeeded.
- Preserve random-stream identity, item level, rarity, fixed/unique branches,
  normal list ownership and the hidden-return-buffer ABI of TArray.
- Refuse unsupported EXE/modified entries; test native trampoline layouts,
  all machine state and independent OFF modes before requesting gameplay.
- Existing generated lists remain unchanged after toggling. A future runtime test
  must enable the option before spawning a fresh area's actors.

The NPC filter and quantity boundary are now implemented and covered by native
fixtures. In-game reward behavior remains unverified. XP runtime validation
comes first, followed by a separate fresh-area loot test.

Local evidence:
validation/phase_b/native_reward_symbols_loot_quantity.tsv
validation/phase_b/native_reward_symbols_loot_generation.tsv
validation/phase_b/disassembly/UItemLib_GetRandomLoot.asm.txt
validation/phase_b/disassembly/UItemLib_GetRandomItemGenerationInfo.asm.txt

