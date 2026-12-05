# Native observer 0.3.0 — runtime capture, 2026-10-21

Source: 9b8043c45cfc3d93c1e39a969443e19481f9eb14.
Installed DLL SHA256: BF19EC381BA22F2B73CBB4B8901100E8343A5845A5F9D80C0E724D76EA21F112.
Local capture: validation/runtime_0_3_0_2026-10-21/UE4SS.log.
Capture SHA256: 04D36D68F1BAA5C83965E4598709C71E9671A5D5E2418330662F0E27AAFE3BC6.
Captured log length: 76993 bytes; session started 01:31 local time.

## Verified observations

The exact-build guards passed; READY native_detours=4/4 read_only=true.
Both selected Lua contexts saw all five globals; bridge SUMMARY 6/6 passed.
No observer ABORT appeared. This establishes successful activation and event
capture in this session, not general stability across every save/travel/mod mix.

| Event | Matched begin/end pairs |
| --- | ---: |
| loot.init | 32 (capture limit reached) |
| loot.drop | 3 |
| xp.death | 3 |
| xp.grant | 3 |

The first two init calls producing nonempty lists generated 2 and 1 entries.
The three defeated owners were NOT among the 32 captured init owners, so this
capture does not link their drop lists to an observed initialization.

| Drop/death IDs | Prepared loot | Spawned pickups | XP before/after and grant argument |
| --- | ---: | ---: | ---: |
| 33 / 34 | 0 | 0 | 322.99475 |
| 35 / 36 | 1 | 1 | 322.99475 |
| 37 / 38 | 0 | 0 | 311.62576 |

Each death had one same-thread native AddXP invocation, with hide=false,
ignore_cap=false, delay=0. The observer forwarded it once. The XP field
was unchanged by vanilla death processing in all three samples.

All three AddXP return values were false. This is NOT an XP-rejection signal:
the inspected UPlayerData::AddXP adds to PlayerXP at RVA 0x60544ff, broadcasts
the change at 0x6054507 and then executes xor al,al at 0x605450c.
The wrapper forwards that result. This observer did not sample PlayerXP before
and after, so it proves the grant invocation/amount, not the actual save delta.

## Limits and next work

No NPC/player levels are recorded. The absence of scaling in these three
samples cannot identify their exact level differences. Empty drop lists alone
do not establish level suppression; the loot init cap was reached before
these owners were observed. Do not ask for a repeat of the same capture.

Phase A communication and Phase B native interception milestones are met for
this session. Both reward capabilities remain OFF/unavailable in the V1 bridge.
The user selected BOTH future options: remove level-based penalties and allow
configurable multipliers. Keep XP/loot independent and disabled by default.
Implement and isolate XP first, preserving native eligibility, level cap,
HUD, prevention checks and the single original AddXP lifecycle. Loot follows
as a separate focused change. Stable Lua/UI and main remain untouched.

