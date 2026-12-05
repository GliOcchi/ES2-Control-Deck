# Equipment level candidate checkpoint

Native reflective CheatSetItemLevel verified offline against matching EXE/PDB.
Actual inline Lua policy passes deterministic tests; full monolith compiles.
Shared UI unchanged. No game installation or runtime/save test has occurred.
Staged ZIP SHA256 3A972A7A5CC7CA972A8712721C5ED1F5726D2DEDC9967888ED4966D1D28CE157.
First phase only: levels for unequipped equipment; attributes/catalysts pending.
Do not combine with AutoCollectCandidate or installed XP 0.4.0 for first test.

Revision 2 supersedes the earlier staged level overlay. It cancels the previous
form when a new selection is refused. Regression fixture passes.
Source 630ee0d090dc34621d198a571b9052087ff3a702.
Use ES2_Control_Deck_Equipment_Level_CANDIDATE_r2.zip, SHA256
B32DEA692135E778A45181527DA7828965453AA927CAB1D7D7ADD1CC66BAA56F.
Old r1 ZIP retained as historical evidence; do not select it for testing.
New ZIP digest/path/complete manifest verification PASS. Not installed.

Revision r3 supersedes all earlier overlays for testing.
Rendered-row identity race fixed; full monolith and callback fixtures PASS.
Prior archived overlay fails the new negative control as expected.
Use ES2_Control_Deck_Equipment_Level_CANDIDATE_r3.zip
SHA256 CA5FECCC28E00D50F09CB07C8FEFB423AD29001BD8D5092B3E40E2F6BBAE16DF.
Digest, safe paths and complete manifest verified. Not installed.

Current corrected source published on dev/native-bridge: 7a127cf8e7859145e875cf9d6b8ccb51699d5885.


INSTALLED r3 after user close confirmation and successful exclusive DLL-open
check. Only CheatMenu/Scripts/main.lua replaced, SHA256 E73383BDE73A91496E9249DF0E9A9F4A92A79185134E8517F280C3225EDDFADA.
Backup D:\Mods\Codex\Everspace 2 Control Deck\Development\Roadmap\EquipmentLevelCandidate\backups\2026-10-21_210344_before_level_r3;36 saves hash-verified unchanged. Shared UI, native0.5.0 DLL
and XP/loot dedicated controls unchanged (6 preserved-file hash checks). No other
Lua candidates stacked. First gameplay/visual/native persistence test pending:
spare unequipped ordinary gear, nearby level, native recalculated tooltip,
equip/unequip, travel and save reload. Native XP/loot options stay OFF.


R3 runtime BLOCKED: user sees equipped-slot gear, desequipping moves the target
out of eligible slot arrays; general Cargo had no edit control. No successful
native level write confirmed. Guard against equipped edits worked. Prepared r4
with native category validation for Cargo equipment and bounded scan diagnostics.
Full actual ScanCargo/transition/callback fixtures PASS; archived r3 fails new
regression. New ZIP ES2_Control_Deck_Equipment_Level_CANDIDATE_r4.zip, SHA256 81965934F5551D44DFB6EB1090043AC7449360FA5C5092D9FD3E01BD53B51088, complete manifest VERIFIED.
R4 NOT INSTALLED; wait for game close, preserve installed r3/native0.5/UI.

R4 INSTALLED_VERIFIED mainSHA256 C1E6EE9303413E9D5E8FB9DECF4D64D77FD5220E9E8BE99E5DCF59C83C990BC5; backup Development\Roadmap\EquipmentLevelCandidate\backups\2026-10-21_211617_before_level_r4. Fresh 36 saves and all preserved hashes verified. Cargo equipment selection runtime retest pending.
