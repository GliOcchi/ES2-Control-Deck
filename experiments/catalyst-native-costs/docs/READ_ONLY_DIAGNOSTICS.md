# R3 inner-map refusal diagnostics (read only)

R2 loaded READY=true. Six completed quotes for catalyst_damage_uncommon all
refused with NATIVE_QUERY_UNAVAILABLE_STAGE_9; fabrication returned three
material rows. No relevant error in the captured log. User confirms rarity names;
visual click feedback is not explicitly confirmed. Private evidence remains in
CatalystNativeCostCandidateR2/validation/RUNTIME_QUERY_R2_RESULT.json and .log.

Matching-PDB recheck confirms FCraftingDataRow size0x238, AddCatalystData offset
0x198 and TMap<FName,int> type/size0x50. Stage9 does not distinguish bounds from
iteration or nonpositive amount. Do not assume a zero-cost map or corruption.

R3 leaves all admission, bounds, positive-quantity checks, double snapshots,
canonical names, exact empty-map proof and mutation refusal unchanged. It adds
only owned signed scalar diagnostics to unavailable results: map count/maxindex,
entry index and quantity if already read. No unknown FName conversion after
refusal, no extra native reads, no addresses. Bounds remain stage9; capacity11,
data12, nonpositive amount13, final count10. Access fault remains separate.
No failure becomes a successful or free quote.

UI/main stay exactly the installed r2 pair. Native0.3.0-read-only identifies the
diagnostic build. Encoder/diagnostic contracts cover negative map count,
zero/negative quantity and access-fault classification. Full SDK CI and a
closed-game guarded upgrade are required before another runtime check.
