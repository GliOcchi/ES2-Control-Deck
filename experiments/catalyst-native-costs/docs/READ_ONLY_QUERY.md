# Read-only cost query r2 and button feedback

Candidate only. Does not craft/apply/remove catalysts, debit materials, edit item
stats or saves. Keep installed r1 unchanged until a verified closed-game upgrade.

R1 runtime: module loaded READY=true, but eight observed cost queries returned
NATIVE_LAYOUT_OR_COST_UNAVAILABLE. Fabrication quotes completed for two distinct
native kinetic catalyst IDs (uncommon/rare), with different ingredient recipes.
Application costs remain unverified. Shared localized names caused apparent
duplicates because the UI had discarded native rarity metadata.

## User-requested UI changes

- Action buttons briefly tint amber when clicked, then restore their variant,
  active/disabled state. Item tiles and sort icons pulse their existing thin rim
  and restore original rarity/dark colors. No extra timer captures native widgets;
  the current-tree poll services the pulse and stops on invalid/retired controls.
- Cost/Refresh buttons show READING... and refuse another click while their
  admitted query is pending. Completion or scheduler failure restores captions.
- Catalyst labels/details retain native rarity: Kinetic Damage [Uncommon] and
  Kinetic Damage [Rare]. Unknown rarity falls back to native ID, never merges by
  display name. Enum mapping verified in current game reflection.
- Navigation r1 validity guards and the Config Show Diagnostics toggle retained.

## Native query refinement

Retains exact EXE SHA, pinned SDK and singleton-entry guards, native game-thread
check, runtime classes/property layouts, bounded sparse iteration and two copied
snapshots. No new native mutation entry points. Version0.2 adds failure-stage
reasons to distinguish a structural refusal from an access fault.

R1 conservatively refused an empty AddCatalystData map. R2 recognizes a verified
empty map only after resolving the exact native rarity row, checking its owning
class/layout/field and reading matching snapshots. It returns success=true,
empty payload, reason=OK_EMPTY. Lua accepts only that precise protocol; the
public type7 query's empty result is still not authoritative. Empty/unavailable
or malformed replies with any other status remain unverified/refused.

A verified zero-additional-material quote says nothing about catalyst ownership,
unlock state or normal/free application permission. The UI explicitly states a
catalyst is still required. No empty-map HasCraftingResources check is used as
proof; no mutation controls are enabled here.

## Verification and build

Real Lua button routines tested for one callback per click, feedback restoration,
disabled/invalid widgets and no pulse timer. Actual composed editor/cost fixtures
pass pending Read/Refresh state and scheduler-failure reset, same-name/different-
rarity entries, typed native IDs, stale/cancel checks, verified-empty protocol and
zero mutation callbacks. Native quote encoder contracts pass locally. Full pinned
SDK compilation and runtime are additional required gates.

The CI cache stores pinned SDK sources/build outputs inside this private GitHub
repository to reduce subsequent rebuild time. It stores no tokens; the authorized
private dependency fetch still uses the existing step-scoped secret and the SDK
commit is checked out explicitly. Current module files overwrite cached module
sources and CMake registration is idempotent. Exact source/artifact manifests and
runtime build guards remain required.

Preserve existing Jackzxy123 ES2 CheatMenu / Nexus19 attribution and notices.
