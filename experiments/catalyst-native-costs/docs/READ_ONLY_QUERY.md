# Native catalyst application costs, isolated v0.1 query

Not a crafting or free-application implementation. No item/material mutations,
detours, or replacement of the existing reward DLL. Experimental and unvalidated
in Unreal until a focused test has been completed.

Exact EXE SHA256 a1a9fddc28be71d2564755f64d34eff93c41af0367ef78071a7f0b19546e3815.
UE4SS build pinned to e3ba1016562d6c0868c410d0a71e88bfcdbf691b. The matching PDB
identifies UGameData::GetSingleton RVA0x152064c and GGameThreadId RVA0x99432b4.
Before queries, check executable hash, singleton entry bytes and actual native
game-thread ID. Resolve the singleton freshly; never accept Lua raw addresses.

Runtime class/property guards check GameData and ItemTemplates, CraftingData's
map offset/size, byte-key type/size/alignment and row-value type/size/alignment.
The pinned SDK supplies FScriptMap layouts, sparse valid-index iteration and
entry lookup. The unreflected AddCatalystData offset0x198 was established by
matching PDB UDT members and native ModifyWithCatalyst code, independently of
the reflected outer map. Do not substitute AdaptLevelData or infer free from an
empty GetCraftingResources(type7) result.

Copy bounded maps twice and compare before converting names to owned scalar
rows. Reject empty maps, duplicates, nonpositive amounts, oversized/invalid
containers, malformed material names, wrong thread/build/class/layout and
changed snapshots. Narrow read-only access violation guards return unavailable;
they are not a recovery mechanism for mutation. No pointers or remote map
references survive a query. Win32 last-error state restored after each query.

Lua interface registered only for CheatMenu:

* ES2CatalystCosts_Ready() -> bool
* ES2CatalystCosts_Read(rarity) -> success, canonicalRows, reason

canonicalRows contains bounded `material_id|positiveInt32` lines sorted by ID.
IDs are display scalars; Lua must explicitly construct typed FName userdata
before any native material-availability call. Native quote success is not an
unlock/ownership/affordability check and does not authorize a crafting action.

Source guard/serialization tests do not execute Unreal. Full native compilation
against the pinned private dependency and a no-mutation runtime test are required
before enabling application or fabrication controls. Preserve Jackzxy123's
ES2 CheatMenu/Nexus19 attribution and existing third-party notices.
