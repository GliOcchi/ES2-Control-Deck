# Attribute persistence — matching native state path

Status: offline evidence only; no attribute mutation is installed. The current
equipment candidate changes levels only. This review supports a later separate
attribute phase without copying upstream direct MinValue/MaxValue writes.

## Confirmed functions

Matching EXE/PDB:

| Function | RVA | Length |
| --- | --- | --- |
| UItem::SetAttribute | 0x6107a2c | 0x80 |
| UItem::GetItemState | 0x60e7478 | 0x29a |
| UItem::CreateItemFromState | 0x60e4198 | 0x435 |
| UItemLib::MakeAttributeInstanceFromState | 0x60b8c18 | 0x13f |
| UItemLib::MakeAttributeInstance | 0x17d2e78 | 0x4b2 |

SetAttribute resolves the requested attribute, removes buffable modifiers,
writes BaseValue and broadcasts change notifications. When MaxValue-MinValue is
positive, it stores `(newValue-MinValue)/(MaxValue-MinValue)` in
ValuePositionInRange and returns true. For a degenerate range, it returns false
after changing the base value and notifying. False must not trigger a retry.

GetItemState copies scalar item metadata, installed catalysts and custom/original
state maps. Its loop at 0x60e7666 reads each attribute's ID at +0x68 and
ValuePositionInRange at +0xb0, appending a 12-byte ID-plus-float state entry. It
does not save the current BaseValue or edited MinValue/MaxValue in that loop.

CreateItemFromState iterates those entries and calls
MakeAttributeInstanceFromState at 0x60e44bb, using the stored level, virtual level,
rarity and grade. MakeAttributeInstanceFromState resolves the template/rarity
bounds and passes the saved entry's float to MakeAttributeInstance at 0x60b8ccd
through 0x60b8cf1. Affix and catalyst base values are reconstructed afterward.

## Implications

Native SetAttribute updates the float used by the native item-state path for
nondegenerate attributes. This supports testing persistence through the native
setter, with immediate BaseValue/ValuePositionInRange readback. It does not prove
that arbitrary out-of-range values survive every game recomputation or a real
save/load; MakeAttributeInstance and all downstream modifiers still matter.

The upstream editor writes BaseValue, MinValue, MaxValue and display text directly
but does not explicitly update ValuePositionInRange. That can leave the compact
state entry unrelated to the edited number. Do not treat a correct live tooltip
or a successful direct write as evidence of saved persistence.

A first bounded-roll candidate can restrict edits to a finite, nondegenerate
native interval, preserve its bounds and use SetAttribute once. It should reject
unknown/duplicate IDs and stale attribute identity, verify the resulting native
state and invalidate the form after any level/catalyst rebuild. Keep equipped
items excluded until their live-stat lifecycle is verified. Custom out-of-range
and degenerate attributes need a separate explicit representation, rather than
silently setting equal min/max values or spoofing display strings.

MakeAttributeInstance was also inspected. At 0x17d3061 it reads the supplied
position; 0x17d3069..0x17d308f substitutes a new random draw if it is negative.
At 0x17d3098 it stores the resulting position, then 0x17d30a7..0x17d30b7 computes
`min+(max-min)*position`. Thus values below the native minimum can reload as a
new random roll instead of the requested number. No upper clamp occurs in this
particular interpolation block, but that is not sufficient evidence to offer
unbounded edits across all downstream attribute/catalyst paths.

The next step is a separate bounded attribute candidate with scalar item plus
attribute identity checks, no raw min/max/display spoofing, and verified state
readback. Account for SetAttribute removing modifiers and CreateItemFromState
reapplying affix/catalyst base values before claiming exact live/reload equality
on modified equipment. A genuine engine-context state round trip cannot be
replaced by a fixture that merely repeats the interpolation formula. Actual
travel/save reload remains a focused runtime check. Raw local disassembly stays
outside the repository and distributable packages.
