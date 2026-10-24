# Native zero quantities and clarified catalyst UI

User confirms installation costs no crafting materials: normal fabrication uses
materials, installation uses the owned catalyst. Direct cheat application is the
separate requested mode that will require neither a catalyst nor materials.
Neither mutation mode is enabled in this query-only candidate.

R3 runtime evidence: READY0.3 true, four completed uncommon quotes all refused
STAGE_13_COUNT_4_MAX_4_INDEX_0_AMOUNT_0. The reader rejected a zero quantity in
the authoritative map. Other entries were not reached; their values are not known.
User also confirms button pulse. Private R3 evidence is preserved separately.

Matching native HasCraftingResources at RVA0x60a0468 reads map entries with stride
0x14, quantity at +8, and compares owned quantity against required quantity with
signed less-than. Zero is not rejected as an invalid requirement there.
RemoveCraftingResources at RVA0x60a18e4 likewise uses stride0x14 and +8, forwarding
each quantity to RemoveOwnedItemAmount. These functions were only disassembled,
never called by this investigation. No statement about negative-cost acceptance
or mutation success follows from the affordability comparison.

Reader now fixes the exact inner map layout to key size8/alignment4 and int4/4,
verifying value offset8 AND sparse-set stride0x14 against those native consumers.
No SDK FName alignment assumption is used for the serialized/native map layout.
Row count bounds, sparse-index admission, classes, executable, game thread,
double snapshots and owned name conversion remain. Snapshot copies retain zero
rows. Negative amounts still refuse. Every key, amount and duplicate is validated
before zero requirements are omitted from the transmitted quote. A validated
all-zero map returns the existing exact true/empty/OK_EMPTY protocol. Unknown,
negative, malformed, duplicate or changed data never implies zero costs.

The details panel states catalyst-only installation and shows fabrication recipe
materials separately. The misleading hypothetical application material section
is removed. Readback diagnostics remain internal logs. No fabrication or install
button is enabled. Native zero/mixed/hostile-zero contracts and actual composed
Lua lifecycle/UI tests pass offline; native SDK build and runtime remain gates.

Preserve original Jackzxy123 / Nexus19 attribution and notices.
