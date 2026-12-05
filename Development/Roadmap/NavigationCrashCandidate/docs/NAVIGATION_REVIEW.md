# Navigation hardening r1

Status: isolated candidate, pending focused gameplay validation. This is a
mitigation for demonstrated unsafe dispatch paths, not a proven crash root cause.

## Evidence

The preserved local minidump records an execute fault at 0x41200000. The UE4SS
ProcessEvent dispatch wrapper selected that value from the calling context's
virtual table; its caller returns to RVA 0x2c36ba. Object/function/vtable heap
memory is absent from MemoryList, and the dump has no Memory64List stream.
The exact UFunction/widget cannot be identified from these bytes. IsPressed text
exists in captured stack memory below the exception stack pointer, which is a
clue only: it can be an earlier call's residue. Do not attribute this to a
particular tab, third-party injected module, or delayed catalyst cost corruption.
The available UE4SS log belongs to the relaunch, not the crashed session.

Pinned UE4SS UObject validity implementation checks the global Unreal object map
and IsUnreachable. Its generic base has a simpler validity implementation, but
the UObject override is the relevant one for constructed UMG widgets:

https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/UE4SS/include/LuaType/LuaUObject.hpp

The installed WidgetIsDown/WidgetHovered paths checked only nil, then dispatched
IsPressed/HasMouseCapture/IsHovered inside pcall. A Lua pcall cannot recover from
a native access violation. Removed native widgets can retain Lua wrappers.

## Changes

- Validate UObject before hover/press/capture dispatch; revalidate before the
  second dispatch if IsPressed returned false or raised a Lua error.
- Stop the poll pass when a callback changes content generation, replaces the
  control list, or closes the menu. Skip remaining controls, click latch and
  queued tab/fold flush in that retired pass.
- Log NAV_SELECT before a real tab transition and NAV_READY after rebuilding.
  No per-frame native logging or new hooks.
- CONFIG Show Diagnostics checkbox controls both navigation layouts; hidden by
  default, persisted in settings independently of cheat-state preferences.
  Registered diagnostic sections and existing logging remain available.
  Hidden tab selections, including already queued selections, are refused;
  hiding an active Diagnostics returns to Config. Visibility rebuild is deferred
  and coalesced, and cancelled while closed. At least one tab remains visible.

## Validation and limits

Real Lua input routines tested with invalid wrappers whose native-member lookup
raises an error. No native method is touched for these wrappers. Valid clicks
continue working; invalidation between two dispatches suppresses the second.
Actual poll routine tested with synchronous generation/list replacement and close.
Actual tab module tested for hidden selection, Config recovery, repeated changes,
queued hidden selection, last-visible-tab refusal and closed rebuild cancellation.
Full candidate Lua compiles. Existing composed editor and typed cost fixtures pass.
These fixtures do not execute Unreal, prove all UObject lifetimes, or establish
that the reported crash is fixed. A pointer reused for another live UObject is a
remaining limitation of plain UObject validity checks.

No save edits, new native DLL, catalyst mutations, or stat storage changes.
Existing level persistence validation remains valid; no repeat level test needed.
Original Jackzxy123 ES2 CheatMenu / Nexus19 attribution remains in the base source.

## Focused test

Open Control Deck, switch deliberately through Stats, Systems, Overrides, Actions,
Items, Loot and Config. In Config enable Show Diagnostics, visit Diagnostics,
return to Config and disable it. Verify it disappears and close/reopen the menu.
Do not change equipment, cheats, resources or catalysts during this test.
Agent reviews NAV_SELECT/NAV_READY and any fresh crash evidence afterward.
