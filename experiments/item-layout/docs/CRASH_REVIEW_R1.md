# Item Manager r1 native crash review

User report: clicking Item Manager causes a null-read access violation. The
captured UE4SS log ends after LEVEL_CARGO slots=41 valid=41. No Lua error follows.
Crash files and failing Lua pair are preserved locally under
validation/crash_2026-10-21_192117; do not publish raw crash metadata or save data.

Offline evidence from the installed UE4SS.dll and local crash context:

- Crash returns through UE4SS RVAs 0x234560, 0x4704e9 and 0x2cb91c.
- At 0x23455b, a copy is called with length equal to twice the source count and
  source pointer loaded from a string-like array. The reported fault is a null
  source read in the runtime library. Exact register values were not decoded.
- The 0x2cb91c return follows copying a nested value at source+0x10. The same
  branch references the embedded string TSoftObjectPtr at RVA 0x10e2178.
- Pinned UE4SS source push_softobjectproperty invokes TSoftObjectPtr::construct
  with a by-value copy of the engine's FSoftObjectPtr. R1 newly reads template.Icon
  before invoking the UMG setter; that is the matching new marshalling path.
- Reflection confirms ItemTemplate.Icon is a 40-byte SoftObjectProperty at
  offset 112. Metadata alone did not prove that the SDK can safely copy it.

Together these strongly implicate the soft-pointer copy during Icon access.
No matching UE4SS PDB is installed; do not claim an exact source line, a proven
underlying layout mismatch, a corrupt save, or an engine texture-loader failure.
The matching R1 mocked-Lua fixtures could validate logic but not C++ ABI safety.

Recovery verified: prior level-r4 main and frozen shared UI restored together;
36 current saves backed up and source hashes unchanged; other 10 tracked mod
files unchanged. No game process launch/kill, save restoration or engine patch.

R2 removes the new template/Icon access and all image/soft-texture operations
from slot construction. The compact overview, cargo sorting and guarded scroll
retention remain. New fixtures instrument template/setter calls and require
zero calls, including when an icon-like value is passed to tile rendering.
Actual game opening and UMG layout still need a focused user test.

Primary source examined at the installed revision:
https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/UE4SS/src/LuaType/LuaUObject.cpp
https://github.com/UE4SS-RE/RE-UE4SS/blob/e3ba1016562d6c0868c410d0a71e88bfcdbf691b/UE4SS/src/LuaType/LuaTSoftObjectPtr.cpp
