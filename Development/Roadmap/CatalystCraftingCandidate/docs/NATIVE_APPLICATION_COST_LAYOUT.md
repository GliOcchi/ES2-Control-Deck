# Native application-cost contract, 2026-10-22

Offline source analysis only. No new runtime adapter or game mutation enabled.

The matching executable/PDB was loaded by DIA, using a separate inspector derived
from the existing offline tool. Reports are in validation/NATIVE_CRAFTING_LAYOUT.tsv,
NATIVE_GAME_DATA_LAYOUT.tsv and NATIVE_CRAFTING_READ_SYMBOLS.tsv. Native disassembly
remains private local evidence under Roadmap/validation.

| Owner | Member | Offset | Size | Native type |
| --- | --- | --- | --- | --- |
| UGameData | ItemTemplates | 0x60 | 0x8 | UItemTemplates pointer |
| UItemTemplates | CraftingData | 0x118 | 0x50 | Map of rarity byte to FCraftingDataRow |
| FCraftingDataRow | AddCatalystData | 0x198 | 0x50 | Map of FName to int |
| FCraftingDataRow | AdaptLevelData | 0xF8 | 0x50 | Map of FName to int |
| FCraftingIngredientRow | Ingredients | 0x8 | 0x50 | Map of FName to int |

FCraftingDataRow size is 0x238; FCraftingIngredientRow size is 0x58.
ItemTemplates and its CraftingData map are reflected in the current jmap, including
the byte key and 568-byte row value. Row fields themselves have no reflected
properties. Historical jmap object addresses are not usable runtime pointers.

CraftingAction_Internal resolves the rarity row using GameData.ItemTemplates;
its ModifyWithCatalyst action selects AddCatalystData before native affordability
and debit. The public GetCraftingResources path does not expose that action's
map. An empty type7 public quote is a capability limitation, not evidence of
zero cost. Do not replace it with the similarly sized AdaptLevelData map.

The inspected symbol names include no separate reflected/native GetCraftingData
or GetCraftingCatalystCosts getter. This search is not proof that no other route
exists. A read-only native adapter must resolve the current GameData instance,
validate actual class/layout/build, copy the correct rarity row and map through
the matching SDK's container semantics, and return only bounded owned scalar
rows plus a status. Do not manufacture unreflected row fields in a Lua table or
reinterpret an opaque struct returned by the generic Lua marshaller as valid.

SDK header inspection through the current GitHub connector did not succeed for
the private UEPseudo dependency. That does not establish missing user/CI access:
the existing build workflow has separately configured access. Do not request a
new token or print existing credentials merely because this connector returned404.

Before enabling normal mutations, finish native cost readback and inventory
insertion/ownership verification. CraftCatalyst creates/returns an Item and
updates counters; the inspected counter functions do not store that Item.
Free application still needs a distinct verified lower-level integration;
preview mode is not a free mode. Persistent arbitrary stats remain separate.
