# Development roadmap

## Verified reference
- Control Deck v0.6.3.2 BETA: approved Lua/UI baseline. **Source import pending**; keep local backup until it is committed.
- Do not silently change approved UI or stable features.

## In progress
- Native bridge (C++ ↔ Lua), first binary build on Windows Actions. **Loot and XP patches not implemented.**
- Verify exact UE4SS runtime compatibility before user testing.

## Later
- Native low-level enemy loot and XP as independent opt-in toggles, preserving enemy level, colors, AI, and native reward rules.
- Auto-Harvest with safe cache/budget.
- Auto-Sell consumables and commodities with independent toggles and rarity filters.
- Auto-Dismantle equipment with safeguards for locked/favorited/equipped/quest items.

No original game binary or unlicensed third-party runtime should be checked into Git.
