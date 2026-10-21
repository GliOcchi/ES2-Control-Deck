# Auto-Harvest mineral candidate

Status: isolated candidate; full Lua 5.4 compilation and deterministic policy
tests pass. Gameplay, Blueprint event behavior and visual validation are pending.
Not installed. Keep this separate from reward, Auto-Collect and level-editor
experiments for the first test.

## Source evidence and behavior

The exact local reflection snapshot exposes parameterless
MinableBase:OnAutoHarvesting as a Blueprint event and its resource-base override.
MinableBase has RemainingYield; BP_Minable_Resource_Base also has MinedPercentage.
Actor:GetLevel and Level.OwningWorld provide an explicit current-world filter.
Upstream v1.4 calls this harvesting event, but discovers nodes through a scan of
up to 60,000 Actors plus a class-name substring fallback. This candidate requires
the canonical native MinableBase class instead.

The Loot tab gains an OFF-by-default Auto-Harvest Minerals switch at 2 km. It
uses existing persistence, master-switch and hotkey mechanisms. Auto-Collect
remains independent: harvesting produces native pickups and does not add items,
credits or resources directly. No reward hooks or container state are changed.

One MinableBase discovery pass runs after activation and ClientRestart, once a
valid player/world is available. New instances use one native-class notification
subscription, including inherited Blueprint classes. Official UE4SS documentation
confirms [inheritance in construction notifications](https://docs.ue4ss.com/lua-api/global-functions/notifyonnewobject.html).
The [FindAllOf documentation](https://docs.ue4ss.com/lua-api/global-functions/findallof.html)
explains its global-object-array traversal cost; there is no periodic discovery
scan in this candidate.

A 500 ms game-thread poll tracks at most 2,048 nodes, visits at most 64 per tick,
and calls at most four native harvesting events per tick using a round-robin
cursor. Each candidate must still be valid, match MinableBase, belong to the
player's world, have finite positive remaining yield and lie within a finite
2 km distance. A present mined percentage must be finite, nonnegative and below
one. Four readiness visits allow newly constructed nodes to initialize yield or
world references. Depleted, invalid, foreign-world or failed-event nodes leave
the list. OFF and travel clear every stored object reference. No global Actor
scan, guessed class-name match or native direct-yield write is used.

The first eight event attempts log RemainingYield before/after and call status.
A successful call is not itself proof of mining progress. Repeated successful
events are intentional while native remaining yield indicates unfinished mining;
the game controls the progress and actual pickup generation. A failed native
event is not retried automatically for that tracked node.

## Verification and later runtime check

`tools/test_harvest.py` executes the actual inline implementation. It verifies
OFF behavior, activation-only discovery, notification deduplication, native-class
and world filtering, the exact 2 km boundary, nonfinite reads, initialization and
depletion, operation/list bounds, master inhibition and error cleanup. Shared UI
renderer files remain identical to the stable baseline. Fixtures cannot prove
Blueprint mining or save behavior in the real game.

After the earlier focused candidates are validated, close the game and back up
the save plus installed CheatMenu/Scripts/main.lua outside Mods. Replace only
that script. With Auto-Harvest OFF, confirm ordinary mining. Enable it near a
spare ordinary mineral deposit within 2 km, leave Auto-Collect OFF, and inspect
mining progress and native pickups. Disable and verify mining stops. Travel with
it enabled and verify only the current area is affected. Read the capped samples
from UE4SS.log. Restore the original main.lua to roll back; restore the save if
undoing already mined deposits. Do not install several Lua candidates together.

Control Deck is based on EVERSPACE 2 Cheat Menu by Jackzxy123:
https://www.nexusmods.com/everspace2/mods/19 . Existing MIT UI notices are retained.
