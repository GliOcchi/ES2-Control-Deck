param([ValidateSet('observer','xp','loot')][string]$PackageKind = 'observer')
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$fixture = Join-Path $root ('validation\installer-fixture-' + [guid]::NewGuid().ToString('N'))
$package = Join-Path $fixture 'package'
$game = Join-Path $fixture 'game'
$mods = Join-Path $game 'ES2\Binaries\Win64\ue4ss\Mods'
$commit = 'e9f5d4259749eb84e9bd54f88617b6e71a414c4d'
foreach ($relative in @('ES2RewardsNative\dlls','ES2RewardsBridgeTest\Scripts','ES2RewardsTrace',
    'CheatMenu\Scripts','shared\ES2TrainerUI')) {
    New-Item -ItemType Directory -Path (Join-Path $mods $relative) -Force | Out-Null
}
foreach ($relative in @('ES2RewardsNative\dlls','ES2RewardsBridgeTest\Scripts')) {
    New-Item -ItemType Directory -Path (Join-Path $package $relative) -Force | Out-Null
}
[IO.File]::WriteAllText((Join-Path $mods 'ES2RewardsNative\dlls\main.dll'),'old-dll-fixture')
[IO.File]::WriteAllText((Join-Path $mods 'ES2RewardsBridgeTest\Scripts\main.lua'),'old-diagnostic-fixture')
[IO.File]::WriteAllText((Join-Path $mods 'ES2RewardsTrace\enabled.txt'),'1')
foreach ($relative in @('CheatMenu\Scripts\main.lua','shared\ES2TrainerUI\ES2TrainerUI.lua',
    'shared\ES2TrainerUI\ModMenu.lua','shared\ES2TrainerUI\THIRD_PARTY_NOTICES.md')) {
    [IO.File]::WriteAllText((Join-Path $mods $relative),'stable-fixture-' + $relative)
}
$version = switch ($PackageKind) { 'loot' { '0.5.0-loot-candidate' } 'xp' { '0.4.0-xp-dev' } default { '0.3.0-observer-dev' } }
[IO.File]::WriteAllBytes((Join-Path $package 'ES2RewardsNative\dlls\main.dll'),[Text.Encoding]::Unicode.GetBytes($version))
if ($PackageKind -in @('xp','loot')) {
    New-Item -ItemType Directory -Path (Join-Path $package 'ES2RewardsXPTest\Scripts') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $package 'ES2RewardsNative\xp_experiment.enabled'),"XP_POLICY_EXPERIMENT_V1`n")
    [IO.File]::WriteAllText((Join-Path $package 'ES2RewardsXPTest\Scripts\main.lua'),'xp-test-fixture')
}
if ($PackageKind -eq 'loot') {
    New-Item -ItemType Directory -Path (Join-Path $package 'ES2RewardsLootTest\Scripts') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $package 'ES2RewardsNative\loot_experiment.enabled'),"LOOT_POLICY_EXPERIMENT_V1`n")
    [IO.File]::WriteAllText((Join-Path $package 'ES2RewardsLootTest\Scripts\main.lua'),'loot-test-fixture')
}
[IO.File]::WriteAllText((Join-Path $package 'ES2RewardsNative\observer.enabled'),"READ_ONLY_OBSERVER_V1`n")
[IO.File]::WriteAllText((Join-Path $package 'ES2RewardsNative\enabled.txt'),'1')
[IO.File]::WriteAllText((Join-Path $package 'ES2RewardsBridgeTest\Scripts\main.lua'),'new-diagnostic-fixture')
[IO.File]::WriteAllText((Join-Path $package 'BUILD_SOURCE.txt'),$commit)
function Write-Manifest {
    $rows = @(Get-ChildItem -LiteralPath $package -File -Recurse | Where-Object Name -ne 'SHA256_MANIFEST.txt' | ForEach-Object {
        '{0}  {1}' -f (Get-FileHash -LiteralPath $_.FullName).Hash,[IO.Path]::GetRelativePath($package,$_.FullName)
    })
    Set-Content -LiteralPath (Join-Path $package 'SHA256_MANIFEST.txt') -Value $rows
}
Write-Manifest
$backup = Join-Path $fixture 'backup-success'
& (Join-Path $PSScriptRoot 'install_native_observer.ps1') -PackageDirectory $package -BackupDirectory $backup -ExpectedCommit $commit -GameRoot $game -PackageKind $PackageKind | Out-Null
$record = Get-Content -LiteralPath (Join-Path $backup 'INSTALL_RECORD.json') -Raw | ConvertFrom-Json
if ($record.Status -ne 'INSTALLED_VERIFIED') { throw 'Successful transaction not recorded' }
if ($PackageKind -in @('xp','loot') -and [IO.File]::ReadAllText((Join-Path $mods 'ES2RewardsXPTest\Scripts\main.lua')) -ne 'xp-test-fixture') { throw 'XP test not installed' }
if ($PackageKind -eq 'loot' -and [IO.File]::ReadAllText((Join-Path $mods 'ES2RewardsLootTest\Scripts\main.lua')) -ne 'loot-test-fixture') { throw 'Loot test not installed' }
if (Test-Path -LiteralPath (Join-Path $mods 'ES2RewardsTrace\enabled.txt')) { throw 'Previous tracer still enabled' }
if ([IO.File]::ReadAllText((Join-Path $backup 'ES2RewardsNative\dlls\main.dll')) -ne 'old-dll-fixture') { throw 'Original DLL backup wrong' }

# Force a later file-copy failure after the native marker was copied.
$game2 = Join-Path $fixture 'rollback-game'
Copy-Item -LiteralPath $game -Destination $game2 -Recurse
$mods2 = Join-Path $game2 'ES2\Binaries\Win64\ue4ss\Mods'
[IO.File]::WriteAllText((Join-Path $mods2 'ES2RewardsNative\dlls\main.dll'),'rollback-original-dll')
[IO.File]::WriteAllText((Join-Path $mods2 'ES2RewardsTrace\enabled.txt'),'1')
New-Item -ItemType Directory -Path (Join-Path $package 'ES2RewardsNative\zz-conflict') | Out-Null
[IO.File]::WriteAllText((Join-Path $package 'ES2RewardsNative\zz-conflict\file.txt'),'new-file')
[IO.File]::WriteAllText((Join-Path $mods2 'ES2RewardsNative\zz-conflict'),'existing-file-blocks-directory')
Write-Manifest
$backup2 = Join-Path $fixture 'backup-rollback'
$failed = $false
try {
    & (Join-Path $PSScriptRoot 'install_native_observer.ps1') -PackageDirectory $package -BackupDirectory $backup2 -ExpectedCommit $commit -GameRoot $game2 -PackageKind $PackageKind | Out-Null
} catch { $failed = $true }
if (-not $failed) { throw 'Injected install error did not occur' }
$record2 = Get-Content -LiteralPath (Join-Path $backup2 'INSTALL_RECORD.json') -Raw | ConvertFrom-Json
if ($record2.Status -ne 'ROLLED_BACK_AFTER_ERROR') { throw 'Rollback not completed' }
if ([IO.File]::ReadAllText((Join-Path $mods2 'ES2RewardsNative\dlls\main.dll')) -ne 'rollback-original-dll') { throw 'Rollback did not restore DLL' }
if (-not (Test-Path -LiteralPath (Join-Path $mods2 'ES2RewardsTrace\enabled.txt'))) { throw 'Rollback did not restore tracer marker' }
"PASS installer: package hashes, stable-file preservation, original backup, tracer disable and rollback after injected copy failure. Fixture: $fixture"
