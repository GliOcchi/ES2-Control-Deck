# Dual-mode catalyst transaction core

Status: engine-independent source candidate and MSVC contract tests only. NOT a
native UE4SS adapter, DLL, installed feature, or gameplay-validated transaction.
No overlay/install package is produced for this core. The existing integrated
editor still offers catalyst inspection only.

## Confirmed behavior requested by the user

Offer two explicitly separate actions: apply without resource costs, or craft
through normal native resource consumption. Never silently route from one to the
other. The normal path will use the native crafting lifecycle with its ordinary
false preview argument. Free application requires its own guarded lower-native
adapter; bIsPreview=true is not a no-write/free mode and is not used as one.

src/catalyst_transaction.hpp implements the shared dispatch and request lifecycle:
- Immutable copied mode, catalyst ID and expected scalar snapshot across callbacks.
- Object-index/serial identity, current ship/inventory, GI/PlayerData and native
  state token supplied by a future adapter. Handles are not incoming addresses.
- Game-thread admission, one runner busy guard and consumed request before callbacks.
- Fresh native compatibility/affordability preflight, then a second state and
  capability check immediately before native effects.
- Exactly one selected backend operation, never fallback or automatic retry.
- Verification of source item, precise ID change, native derived state and mode-
  appropriate resource outcome; native false alone neither retries nor proves failure.
- An exception after the call starts is ambiguous and consumes the operation.
  Off-thread calls do not read or mutate shared request state.

The state token is a backend contract, not an implemented hash of game memory.
It must cover installed IDs, attribute/base/positions, original maps, affix/chips,
seed and relevant native state. Its equality is necessary, not sufficient for
accepting arbitrary native memory. Backend inspect must resolve through the actual
current ship, not find a stale previous inventory by a supplied handle.

## Offline verification

Run tools/build_tests.cmd from this candidate directory. It compiles C++20 under
MSVC /O2 /W4 and runs the actual header with a deterministic backend. Cases cover
both mutually exclusive calls, missing mode capability without fallback, wrong
thread, missing item, serial/seed/state changes, preflight state/context changes,
false return with confirmed readback, exceptions after effects/readback, all four
verification dimensions, same-request and different-request reentrancy, guard
release, and mutation of the original request mode/ID/expected snapshot during a
callback. Frozen input prevents changing an already chosen transaction mid-call.

The fixture backend does not establish native affordability, UObject ABI, resource
atomicity or correct catalyst lifecycle. These remain actual adapter/runtime work.
No full game build is triggered for this standalone policy candidate.

## Native boundary evidence and next adapter requirements

Inspected UE4SS exactly at pinned e3ba1016562d6c0868c410d0a71e88bfcdbf691b:
- UE4SS/include/LuaType/LuaUObject.hpp exposes typed UObject wrappers and its
  IsValid checks pointer/sentinel, global Unreal object map and unreachable state.
- UE4SS/src/LuaType/LuaUObject.cpp shows typed UObject/FName handling in engine
  wrappers; this is the relevant integration surface, not numeric Lua addresses.
- deps/first/LuaMadeSimple/include/LuaMadeSimple/LuaMadeSimple.hpp get_userdata
  distinguishes LuaOwnedStackObject/SharedHeapObject storage, but statically casts
  to the requested C++ type. is_userdata alone is not a UObject type check.
  Getters normally remove slots unless preserve_stack=true. Argument order and
  precise userdata type validation must be addressed before a live binding.
- Object deletion/lifetime cannot be replaced with a saved wrapper pointer.
  Resolve and validate object identity in the game-thread operation. Never retain
  an unchecked UObject or Lua userdata reference across asynchronous work.

The real adapter must remain unavailable until it verifies exact EXE/hash/RVA
signatures and ABI for AddCatalystToItem, current native object membership/type/
serial, game thread, fresh compatible catalog and resource checks. It must build
native FName values through the SDK, recheck all relevant source item state,
execute one false-preview lower call for free mode or the resource-consuming
wrapper for normal mode, and independently verify native results/resources.
Do not manipulate resources manually to simulate rollback, duplicate mode calls,
or use None/random IDs as a removal attempt. Original-map and native replacement/
equipment semantics remain unresolved for generic removal; no remove API here.

SDK primary source references (pinned, not current unversioned documentation):
https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/UE4SS/include/LuaType/LuaUObject.hpp
https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/deps/first/LuaMadeSimple/include/LuaMadeSimple/LuaMadeSimple.hpp

Control Deck attribution: EVERSPACE 2 Cheat Menu by Jackzxy123,
https://www.nexusmods.com/everspace2/mods/19 . Existing notices remain preserved.
