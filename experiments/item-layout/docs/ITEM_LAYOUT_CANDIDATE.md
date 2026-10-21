# Compact item overview and cargo sorting candidate r4

Separate candidate based on Equipment Level r4 (source commit
0b7d903d007c51707df73f93ce304ce1867b1d8a) and the frozen shared UI. Not installed.
Native rewards DLL, save files, settings and the UI shim are not changed.

Equipment, consumables and devices use 56px read-only slot buttons, grouped by
native inventory slot order. Equipment separates weapons from ship modules.
Names appear alone in native tooltips (the user explicitly removed level from
hover text). Levels appear in a rarity-colored badge
at top left, stack quantities at bottom right. No equipped-item edit buttons
remain. Cargo keeps editable list rows.
Rarity borders are approximate theme colors rather than a copy of the game UI.
Shorter equipment rows are centered against the longest equipment row. Four
weapons above six modules use a 62px leading spacer (56px slots, 6px gaps).
Consumables and devices remain separate rows. R2 opened successfully in game,
but its text/level overlays were blank: UButton has no SetPadding function in
this build, and that call interrupted overlay attachment inside a pcall. R3
removes the unsupported call; regression fixtures model its absence and require
the label to be attached to the visible button overlay.

R1 caused an access violation when opening Item Manager. The crash stack and
narrow offline disassembly strongly implicate UE4SS copying the template Icon
soft pointer, before UMG could display it. Lua pcall cannot contain native access
violations. R1 was rolled back to the verified level-r4 main and frozen UI.
R2 removes both GetItemTemplate/Icon reads and Image/soft-texture setters from
the new tile path. It does not merely disable them with a setting or pcall.
R4 can reuse a thumbnail already resolved by the native UI: enumerate current
WG_Item_Icon_C widgets, match ItemRef to the exact currently scanned item, then
read Image_Icon.Brush.ResourceObject only when it is a valid Texture2D. Do not
copy template Icon or any soft pointer. The native widget is read only, never
reparented or changed. Missing UI/texture uses an abbreviation. No item/template
texture cache is retained across travel. This cannot supply artwork for items
whose native icon widget has not resolved its texture in this session.
No asset extraction, engine update, replacement DLL, or save repair is required.

Cargo sort controls are matching 32px icon-only buttons with explanatory native
hover tooltips. The local pakchunk6 directory index proves the exact assets:
/Game/UI/Images/Icons/Sort/icon_sorting_type_28x28_2x and
/Game/UI/Images/Icons/Sort/icon_sorting_level_28x28_2x. R3 resolves only already
loaded objects with StaticFindObject, checks Texture2D class, and passes the
hard object to Image:SetBrushFromTexture (the existing header renderer uses
the same native setter). No template/Icon/soft pointer, MapProperty copying,
forced loading, art extraction or bundled game textures. If an asset is not
loaded or fails class validation, a small # or * remains as a fallback; names
appear only in tooltips. Real artwork availability needs the user's check.
The r3 screenshot showed empty sorting controls and overlapping item text.
Reflection defaults confirm UButton style has 12px left/right padding. R4 puts
all visible art/text in a fixed outer overlay, as siblings of the empty button,
so button content padding cannot constrain them. Item levels align top left in
a separate badge, quantity bottom right, artwork/abbreviation centered. Visual
widgets are HitTestInvisible; button hover/clicks remain available beneath.
Sorting images are explicitly 24px inside matching 32px outer controls.
Bounded ITEM_ICONS and SORT_ICON logs distinguish missing resources from layout.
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
calls even if an icon is supplied to the item-slot renderer. R3 also tests
56px geometry, 4-over-6 row centering, missing UButton.SetPadding, exact native
sorting texture paths and Texture2D identity/missing/wrong-class cases. R4 tests
name-only hover, matching native widget item/texture identity, foreign item
refusal, level badge alignment and art/text outside the button content subtree.
The original level-editor lifecycle and classification suite also passes.
Fixtures do not validate UMG pixel layout or frame timing. R1's mocked successful
soft pointer did not reproduce the runtime native copy failure; r2 explicitly
tests absence of that path instead of treating pcall fallback as crash protection.

The r4 live log reports Equipment level updated to 20; the user's screenshots
show Nano Plating armor changing from 2034 at level 17 to 3174 at level 20.
Save/reload persistence is not established by that evidence alone.

R3 remained playable but the screenshot exposed layout/resource problems.
Next: inspect r4 native icons where available, separated corner levels,
icon-only sort controls and name-only hover text; then check
sorting and EDIT LEVEL scroll retention low in the list.
Keep rewards OFF for this UI check. Applying another level change is optional.
Install only after game closure and exclusive rewards-DLL readiness, with fresh
verified backups of both installed Lua files and all existing saves. Rollback
restores the two backed-up Lua files together. R4 expects the installed r3 pair
as its baseline, although generation still derives from r4/frozen UI. Do not overwrite the pending
installation while the game is running.

Attribution: derived from Jackzxy123's ES2 CheatMenu (Nexus Mods mod 19) and
the existing ES2 Control Deck / ES2TrainerUI source. Existing license notices
remain intact. Runtime Lua modularization remains suspended; fragments are
inlined at build time. This does not implement attribute/catalyst editing.
