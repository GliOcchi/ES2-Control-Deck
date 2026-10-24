# Native bridge investigation — 0.2.1-dev

## Verified evidence

The development branch was inspected at ead008ee30c901faa77f6e3bb77df2c108d7e677.
Its latest successful Actions run was 38474928575. The source accepts both
CheatMenu and ES2RewardsBridgeTest.

The installed game DLL inspected on 2026-10-20 instead contains version
0.1.0-dev and only the CheatMenu context string:
SHA256 3D5100C40C2524CF13681849BCB06FBCC1DC31BF10F09CA82025ACC32124C456.

The supplied v0.2 artifact and Development/ControlDeck DLL are byte-identical:
SHA256 028DDBD8EBE75384C1D6F8C4A4C35238CDD95D48BCE52630C6DC8129F6ACC0B6.
They contain version 0.2.0-dev and the diagnostic context.

The current UE4SS.log (2026-10-20 session) reproduces CheatMenu registration and
0/6 diagnostic failures with missing globals. The older attached log has the
same pattern. The current installed binary cannot by itself prove which binary
was present during the older session, but its v0.1 filter explains this behavior.

## Pinned UE4SS source findings

Revision: e3ba1016562d6c0868c410d0a71e88bfcdbf691b
Repository: https://github.com/UE4SS-RE/RE-UE4SS

- UE4SS/include/Mod/CppUserModBase.hpp:150: the named callback with Lua* hook_lua
  exactly matches our override. The unnamed overload applies to same-name mods.
- UE4SS/src/Mod/CppMod.cpp:99: forwards the named callback to the user mod, then
  invokes the deprecated vector overload separately. We override only the former.
- UE4SS/src/Mod/LuaMod.cpp:697: each Lua mod receives a separate new_state().
- LuaMod.cpp:842 and 5895-6030: main_lua is a child thread of that mod's root;
  all started C++ mods receive its name before main.lua executes.
- deps/first/LuaMadeSimple/src/LuaMadeSimple.cpp:700: register_function stores
  the callback in the shared callback vector, pushes its ID/type into a C closure
  and uses lua_setglobal(get_lua_state(), name).
- LuaMadeSimple.cpp:1013: new_thread uses lua_newthread, sharing globals with
  the parent. Registering on lua therefore makes functions visible to main_lua.
- process_lua_function dispatches using the calling lua_State's Lua wrapper,
  so return values are pushed to the caller's stack.
- is_global_function uses lua_getglobal and lua_pop, leaving the stack balanced.

No source evidence supports changing the Lua-state argument, context comparisons
or load order. The verified deployment mismatch is the strongest explanation.

## Focused change

0.2.1-dev preserves the five function names, protocol, results and registration
target. It adds versioned startup/callback messages and checks that all five
globals are visible on both root and main thread. It stores no Lua/UE pointers.
The dedicated six-check Lua suite identifies itself and verifies Ping/Status
return counts and rejection of Set for both loot and XP.

No gameplay hooks, memory writes, stable Lua/UI changes or main-branch changes.
No delayed retries, key binds, scans or per-frame diagnostics.

## Validation and limitations

Build this revision through the existing build-native.yml workflow. A successful
compile verifies build/API compatibility only. Native logs check visibility;
actual Lua calls are verified by the separate Lua suite in the game runtime.

One runtime session is sufficient: expect version 0.2.1-dev at native startup,
selected=true for ES2RewardsBridgeTest, globals lua=true main_lua=true,
then SUMMARY 6/6 passed; failures=0. Open Control Deck once with INSERT to
confirm coexistence. Do not change load order or enable reward features.

Install only ES2RewardsNative and ES2RewardsBridgeTest under
ES2/Binaries/Win64/ue4ss/Mods with the game closed. Back up those two folders
first, outside Mods. Do not copy CheatMenu/shared or UE4SS framework binaries.
Rollback by restoring those two original folders; remove any folders that were
absent before installation. Disable/remove the test mod after validation.
