# General fabrication candidate

Based on CompletionBatchCandidate. CRAFT ONE accepts any compatible catalog
entry with a valid native ID, category, rarity, unlocked blueprint, seed and
affordable nonempty recipe. The native preflight, single-attempt handling,
debit and inventory verification are retained. Automated Lua fixtures passed
for Uncommon, Rare, EMP and an affix catalyst. Only Uncommon and EMP have
prior in-game fabrication evidence. General fabrication is not installed or
game-tested.

tools/sale_eligibility.lua is a separate read-only policy fixture, not an
automatic sale implementation. It requires explicit consent flags, known
false protection fields, bounded quantity and an unambiguous primary
consumable or commodity category. Other category mappings require evidence.

Open work remains merchant transaction execution, saved fixed-attribute
restoration, and catalyst removal/replacement. Keep this candidate internal.

Based on EVERSPACE 2 Cheat Menu by Jackzxy123, Nexus mod 19.

The installation guard remains restricted to Kinetic Damage. Its status
message was corrected so it no longer claims EMP installation is supported.
