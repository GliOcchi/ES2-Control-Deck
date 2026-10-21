# Loot candidate production build result

Source: `f6747cf5654ff451e38cc94dce63bb26185431db` on dev/native-bridge.
[Actions run 39591928846](https://github.com/luccasfs/ES2-Control-Deck/actions/runs/39591928846)
completed successfully on 2026-10-21. Job: 119194765204.

All three native contract suites passed in CI before the full pinned-UE4SS
Game__Shipping__Win64 DLL compilation and package creation succeeded. Artifact
12343342455 is `ES2RewardsNative-v0.5.0-Loot-Candidate-Win64` (199,951 bytes).

- ZIP SHA256: `9774e17d52b66b24a626c94e0d0f8037394f3c74682ab03a9f26c154e288f098`
- DLL SHA256: `11315bd426b4942a07d3039daa6237ba6d41037bd6e457054c4c1658f6dbcdc2`

The downloaded archive matches GitHub's digest, all 18 files match its complete
manifest, BUILD_SOURCE matches the source commit, and the native version string
is 0.5.0-loot-candidate. Safe extraction is staged locally under
Development/LootCandidate/deliverables/loot_0_5_0_f6747cf5.

**Not installed and not gameplay-validated.** Installed XP 0.4.0 and the stable
Lua/UI hashes were rechecked unchanged. Review that XP runtime test first, then
install loot with fresh save/mod backups and its independent fresh-area scenario.
A successful build and fixtures do not prove actual game reward behavior.
