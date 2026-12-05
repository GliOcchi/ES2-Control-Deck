# Phase B — read-only reward path investigation

## Evidence examined

- Local ES2 JMap, generated 2026-10-10, UE5.6 / e3ba1016, 49,888 objects.
- SHA256: b686f20c9222edbcce6de9a9b7cf5e6b27be44df5dab0d9d889484b641685042.
- Installed ES2EnemyLootProbe v0.10.2 and LegendariesRebalanceMod source.
- Successful bridge validation log from 2026-10-20.
- Pinned UE4SS LuaMod.cpp hook implementation at
  e3ba1016562d6c0868c410d0a71e88bfcdbf691b (native callbacks and RegisterHook).

## Verified reflection facts

ESPawn has separate LootDrop and XP component properties.
LootDropComponent exposes:
- InitLootDrop(int ItemLevelOverride, int Seed)
- OwnerHealthDepleted(Actor Owner, Actor DamageCauser, Controller DamageInstigator, float DamageAmount)
- DropLoot(bool AllowSubsequentDrops)
- LootToDrop: transient PickupEntry array; LastSpawnedPickups: PickupBase array.
- LootQuantityFactor, LootRarityBonus, bEnableLootDrop, RandomLootFromTable and LootID.

XPComponent exposes:
- XP (float), GainCondition, NeededPlayerDamageRatio.
- OwnerHealthDepleted(Actor Owner, Actor DamageCauser, Controller DamageInstigator).
- Default GainCondition=HealthDepleted and NeededPlayerDamageRatio=0.2 in the class default object.
  These defaults are not evidence of the values on any particular enemy.

GameplayLib.AddXP(float XP, bool bHideLevelUpAnimation, bool bIgnoreLevelCap,
float LevelUpAnimationDelay) returns bool. It is a general XP grant function;
a blanket multiplier there could affect non-enemy XP.

## Existing-mod interactions

ES2EnemyLootProbe changes the global HarmlessLevelDifference on Numpad 5; it
does not trace death or generation and is not used by the new observer.
Keep its toggle OFF during the capture to preserve the intended baseline.

The folder LegendariesRebalanceMod identifies its implementation as
RadiantLegendaryDrops v1.0.4. Its DropLoot pre hook processes LootToDrop and its
post hook processes LastSpawnedPickups, applying a legendary-item policy. It
also hooks AddLootFromItems and spawning/inventory functions. This is a verified
interaction point, not evidence that the mod caused a defect.

The JMap shows some native Func pointers outside the game image and shared
between functions already intercepted by other mods. This is consistent with
hook redirection, but the dump alone cannot identify the target module.
Absolute pointers were excluded from the extracted map; never use them as
patch addresses or assume they are original implementations.

## Evidence-based hypotheses, still unverified

InitLootDrop may generate/cache rewards before death; DropLoot may primarily
spawn already-generated entries. Only pre/post snapshots can establish timing.
XPComponent.OwnerHealthDepleted may grant enemy XP via GameplayLib.AddXP.
The trace labels only same-thread nested calls as xp_death_scope. Temporal
proximity alone is not considered proof. Deferred grants appear unassociated.
Direct native calls that bypass reflected UFunction dispatch may not be seen;
absence from the trace is not proof of absence of behavior.

## Temporary observer

ES2RewardsTrace v0.1 uses UE4SS Lua RegisterHook to observe five native
UFunctions. This is a dedicated diagnostic, not Lua application modularization,
a C++ DLL update or an implemented reward feature.

No property assignments, parameter setters, return overrides, manual grants,
spawning, global thresholds, engine object caches, key binds or polling.
Callbacks explicitly return no values. Pinned UE4SS processes nil as no override;
native post callbacks receive ReturnValue immediately after Context.
Scopes retain only strings and are keyed by current thread ID.
Capture is bounded to 12 records per function/phase (120 event lines total).
After the cap, event callbacks remain registered but stop collecting snapshots.
Disable/remove the diagnostic after capture.

The stable bridge DLL remains 0.2.0-dev. A 0.2.1 native rebuild remains blocked
by the previously documented UEPseudo authentication failure; no retry was made.

## Validation performed

tools/test_reward_trace.py ran under Lua 5.4 via Lupa 2.8 with immutable engine
doubles. Checked native pre/post parameter positions, nil callback returns,
same-thread XP attribution and cleanup, cross-thread exclusion, array counts,
log bounds, duplicate execution, missing UFunction preflight, missing APIs.
All passed. This does not establish game compatibility.

tools/extract_reward_map.py successfully extracted 21 expected targets into
validation/phase_b/reward_reflection.json and reward_signatures.md.

## One runtime capture

With this temporary mod enabled, launch once, load a save and visit a fresh
combat area. Defeat 2-3 ordinary enemies near the player's level. Do not enable
the Numpad 5 threshold experiment. No reward multiplier is being tested.
Expected: READY hooks=5/5, then EVENT records for loot.init, loot.death,
loot.drop, xp.death and xp.add where the engine invokes those UFunctions.
Some enemies can legitimately yield no loot/XP. Missing calls remain diagnostic
evidence, not a reason to repeat speculative tests.

The agent can inspect UE4SS.log directly after the user reports completion.
Use matching component/owner names and pre/post order to determine when entries
appear and whether XP grants are nested inside the enemy's XP death event.

Rollback: close the game, remove only Mods/ES2RewardsTrace. No original mod,
configuration file or game executable is replaced by this package.
