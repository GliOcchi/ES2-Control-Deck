# Attribute range candidate checkpoint

Source commit 630ee0d090dc34621d198a571b9052087ff3a702 on dev/native-bridge.
Full Lua 5.4 monolith compilation and actual UI callback fixtures PASS.
All shared UI files equal the stable baseline. No game/save writes.
ZIP SHA256 0459B2B9C5A43ACC2E457D4CAA4A75A3ABDF1E1F005496DA6C5B5D30F3408635.
Archive digest, safe paths and all four manifest entries verified.
Uses native SetAttribute with exact item/attribute scalar snapshots and readback.
Only finite native ranges on unequipped, unmodified, modifier-free items.
Gameplay, native notifications and actual save/load remain pending.
Separate overlay; never combine with other Lua candidates for first validation.

Revision r2 supersedes all earlier overlays for testing.
Rendered-row identity race fixed; full monolith and callback fixtures PASS.
Prior archived overlay fails the new negative control as expected.
Use ES2_Control_Deck_Attribute_Roll_CANDIDATE_r2.zip
SHA256 86A6D4B19B2F1FC05ECEB29F7A893286B3B987D818BE55AB4B5D6223277AD8BD.
Digest, safe paths and complete manifest verified. Not installed.

Current corrected source published on dev/native-bridge: 7a127cf8e7859145e875cf9d6b8ccb51699d5885.
