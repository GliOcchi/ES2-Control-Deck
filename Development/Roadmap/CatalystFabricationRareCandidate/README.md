# Rare kinetic catalyst fabrication candidate

Isolated Lua overlay. Offline checks passed for both catalyst IDs. In-game verification is pending.

- Extends CRAFT ONE to Kinetic Damage [Rare]. The live cost query already distinguished its ID and recipe from Uncommon.
- Keeps the existing native compatibility, blueprint, seed, affordability, debit and inventory readback checks. Application eligibility is unchanged.
- Base Lua SHA-256: 8F4EC799C61A75E0145E65DB042AD5DC1C41CFF9116FBFF20FC3F8424D7AEC66
- Candidate Lua SHA-256: 96A33534345B9695AD5CFD9E2981372536521D98D7A1474F41FBDCD836B2199E
- Run the existing regression suite with Python 3.14 and test_candidate.py in tools, once with --uncommon and once with --rare. Both execute the composed Lua with simulated game interfaces.

Include one Rare fabrication in a later gameplay batch. Check the displayed recipe, one additional owned catalyst and the matching material debit. Use a save made after the batch to check persistence. If the game refuses the action, inspect the log before retrying.

Control Deck is based on EVERSPACE 2 Cheat Menu by Jackzxy123. Existing attribution and notices apply.
