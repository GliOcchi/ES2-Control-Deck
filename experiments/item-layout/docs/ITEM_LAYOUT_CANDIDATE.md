# Compact item overview and cargo sorting candidate r2

Separate candidate based on Equipment Level r4 (source commit
0b7d903d007c51707df73f93ce304ce1867b1d8a) and the frozen shared UI. Not installed.
Native rewards DLL, save files, settings and the UI shim are not changed.

Equipment, consumables and devices use 72px read-only slot buttons, grouped by
native inventory slot order. Equipment separates weapons from ship modules.
Text abbreviations identify each slot. Names appear in native tooltips, levels
at top left, stack quantities at bottom right. No equipped-item edit buttons
remain. Cargo keeps editable list rows.
Rarity borders are approximate theme colors rather than a copy of the game UI.

R1 caused an access violation when opening Item Manager. The crash stack and
narrow offline disassembly strongly implicate UE4SS copying the template Icon
soft pointer, before UMG could display it. Lua pcall cannot contain native access
violations. R1 was rolled back to the verified level-r4 main and frozen UI.
R2 removes both GetItemTemplate/Icon reads and Image/soft-texture setters from
the new tile path. It does not merely disable them with a setting or pcall.
Native thumbnails are deferred; no asset extraction, engine update, replacement
DLL, or save repair is required by the available evidence.

Cargo sort controls use readable TYPE / LEVEL captions with small Unicode
symbols, rather than claiming to reproduce the game's exact sort artwork.
TYPE uses localized category/subcategory as the primary key, then name A-Z.
LEVEL uses level descending as the primary key, then name A-Z. Remaining ties
use type, level, original inventory category/index and address for a strict,
deterministic comparator. Clicking the active sort restores default name A-Z.
Sorting never substitutes display rank for the original native Cargo slot.

Opening/applying the inline level form rebuilds the content tree. This revision
opts Items into scroll retention on rebuilds within the same cargo/materials
view. It captures the old native ScrollBox offset before clearing children,
restores immediately and once after 32ms for layout, and carries a pending
offset across same-frame rebuilds. Tab, tree generation, widget identity and
menu-open guards cancel stale restores. Switching cargo/materials resets the
scroll as before. Other tabs do not opt into this change.

## Validation and limits

Actual Lua 5.4 code fixtures pass: both monoliths compile; cargo type/level
sorting and name ties; stable original-slot selection; no edit callbacks on
overview slots; same-view registration; multiple rebuilds whose early offsets
are clamped to zero; stale tab/root cancellation; zero template/icon/soft-texture
calls even if an icon is supplied to the renderer.
The original level-editor lifecycle and classification suite also passes.
Fixtures do not validate UMG pixel layout or frame timing. R1's mocked successful
soft pointer did not reproduce the runtime native copy failure; r2 explicitly
tests absence of that path instead of treating pcall fallback as crash protection.

The r4 live log reports Equipment level updated to 20; the user's screenshots
show Nano Plating armor changing from 2034 at level 17 to 3174 at level 20.
Save/reload persistence is not established by that evidence alone.

First runtime check: open Item Manager without a crash. Then review text slots,
hover names/levels, cargo sorts and EDIT LEVEL scroll retention low in the list.
Keep rewards OFF for this UI check. Applying another level change is optional.
Install only after game closure and exclusive rewards-DLL readiness, with fresh
verified backups of both installed Lua files and all existing saves. Rollback
restores the two backed-up Lua files together. Do not overwrite the pending
installation while the game is running.

Attribution: derived from Jackzxy123's ES2 CheatMenu (Nexus Mods mod 19) and
the existing ES2 Control Deck / ES2TrainerUI source. Existing license notices
remain intact. Runtime Lua modularization remains suspended; fragments are
inlined at build time. This does not implement attribute/catalyst editing.
