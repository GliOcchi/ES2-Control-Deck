# Native build — experimental

The V1 bridge remains fail-closed. The 0.3.0 read-only observer passed one runtime capture; see `NATIVE_OBSERVER_0_3_0_RUNTIME.md`. Version 0.4.0 adds a separate OFF-by-default enemy XP experiment, documented in `NATIVE_XP_0_4_0.md`, with gameplay validation pending. Candidate 0.5.0 adds independent OFF-by-default NPC loot experiments; see `NATIVE_LOOT_0_5_0.md`. Keep it staged until the installed XP experiment is validated. The historical bridge-only instructions below apply to earlier packages.

The GitHub Actions workflow pins RE-UE4SS to commit `e3ba1016562d6c0868c410d0a71e88bfcdbf691b` (matching the tested UE4SS beta).

## UEPseudo private dependency — required setup

RE-UE4SS references `git@github.com:Re-UE4SS/UEPseudo.git` as a private submodule. An ordinary Actions `GITHUB_TOKEN` can read this Control Deck repository but **cannot automatically read a different private repository**.

1. Connect your GitHub account to Epic Games using the official Epic account Connections/Apps page.
2. Accept the GitHub organization invitation that follows; check https://github.com/settings/organizations and your GitHub notifications/email. The UE4SS upstream docs require this access.
3. While signed in to the authorized GitHub account, open https://github.com/Re-UE4SS/UEPseudo . Confirm the source is visible. Do not continue if it says 404; an Actions token cannot fix missing repository permission.
4. Create a GitHub personal access token with the narrowest possible read-only scope for `Re-UE4SS/UEPseudo` (fine-grained, **Contents: read**, if the organization permits it).
5. On https://github.com/luccasfs/ES2-Control-Deck/settings/secrets/actions choose **New repository secret**, name `UEPSEUDO_PAT`, paste the token value **there only**, and save.
6. Trigger a fresh workflow run by pushing a commit on `dev/native-bridge` (automatic); GitHub Actions manual dispatch may require the workflow also to be present on the default branch.

Never paste a token in ChatGPT, an issue, a commit, a workflow file, or a log. The workflow uses ephemeral Git configuration environment variables so the token isn't written to persistent git config. GitHub masks registered Actions secrets in logs.

## Troubleshooting

- **Missing `UEPSEUDO_PAT`**: the workflow now stops immediately with a clear missing-authorization error.
- **403 / 404 even with a token**: check that the GitHub account has actually accepted the Epic/organization invitation and that the token can read the `Re-UE4SS/UEPseudo` repository.
- **Other compile errors after UEPseudo succeeds**: a separate C++/UE4SS compatibility investigation will be necessary. Do not conflate access errors with compiler errors.

A passing build is **not proof of game compatibility**. Test any compiled DLL separately on an exact matching UE4SS runtime and backed-up save. Until further testing, the bridge always reports loot and XP features as unavailable.

## Smoke test — native bridge v0.2.0-dev

The Actions artifact includes `ES2RewardsBridgeTest` (Lua-only diagnostics). Install both `ES2RewardsNative` and `ES2RewardsBridgeTest` folders into `ue4ss/Mods`. The native mod registers functions for the existing `CheatMenu` and the isolated diagnostic Lua state; neither the game's files nor the Control Deck UI are changed. Look for `[ES2RewardsBridgeTest] SUMMARY 6/6 passed; failures=0` in UE4SS.log. Disable/remove the test folder after validation. Keep the original Control Deck intact. Both reward features remain unavailable.
