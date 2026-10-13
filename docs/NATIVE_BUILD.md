# Native build — experimental

The C++ source in native/ES2RewardsNative is a **fail-closed diagnostic**: no loot, XP, enemy color or level hooks are implemented.

The GitHub Actions workflow will pin RE-UE4SS to commit e3ba1016562d6c0868c410d0a71e88bfcdbf691b (matching the user's UE4SS beta).

The upstream RE-UE4SS source includes a UEPseudo submodule. If Actions fails fetching it, access may require a GitHub token with read permission to that dependency. Store it only as a repository Actions secret named **UEPSEUDO_PAT**; never commit or paste tokens.

A passing build is **not proof of game compatibility**. Test the compiled DLL on a backed-up save and exact UE4SS runtime before enabling anything. Until further testing, the bridge always reports loot and XP features as unavailable.
