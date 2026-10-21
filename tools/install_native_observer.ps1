param(
    [Parameter(Mandatory=$true)][string]$PackageDirectory,
    [Parameter(Mandatory=$true)][string]$BackupDirectory,
    [Parameter(Mandatory=$true)][string]$ExpectedCommit,
    [ValidateSet('observer','xp','loot')][string]$PackageKind = 'observer',
    [string]$GameRoot = 'E:\Programas\Steam\steamapps\common\EVERSPACE™ 2'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Assert-Under([string]$Path, [string]$Root) {
    $full = [IO.Path]::GetFullPath($Path)
    $prefix = [IO.Path]::GetFullPath($Root).TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Path is outside the intended root: $full"
    }
    return $full
}

if (Get-Process -Name 'ES2-Win64-Shipping' -ErrorAction SilentlyContinue) {
    throw 'Game is running. Close it before installing the observer.'
}
$packageRoot = (Resolve-Path -LiteralPath $PackageDirectory).Path
$mods = Join-Path (Resolve-Path -LiteralPath $GameRoot).Path 'ES2\Binaries\Win64\ue4ss\Mods'
if (-not (Test-Path -LiteralPath $mods -PathType Container)) { throw 'UE4SS Mods directory not found' }
$backup = [IO.Path]::GetFullPath($BackupDirectory)
if ($backup.StartsWith($mods.TrimEnd('\')+'\', [StringComparison]::OrdinalIgnoreCase) -or $backup -eq $mods) {
    throw 'Backup must be outside Mods'
}
if (Test-Path -LiteralPath $backup) { throw 'Backup destination must be new' }
$commit = ([IO.File]::ReadAllText((Join-Path $packageRoot 'BUILD_SOURCE.txt'))).Trim()
if ($commit -ne $ExpectedCommit) { throw 'Package source commit mismatch' }

$manifest = Get-Content -LiteralPath (Join-Path $packageRoot 'SHA256_MANIFEST.txt')
$manifestHashes = @{}
foreach ($line in $manifest) {
    if ($line -notmatch '^([0-9a-fA-F]{64})\s{2}(.+)$') { throw "Invalid manifest line: $line" }
    $expected = $Matches[1]
    $file = Assert-Under (Join-Path $packageRoot $Matches[2]) $packageRoot
    if ($manifestHashes.ContainsKey($file)) { throw "Duplicate manifest file: $file" }
    $manifestHashes[$file] = $expected
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected) {
        throw "Package hash mismatch: $file"
    }
}
$dll = Join-Path $packageRoot 'ES2RewardsNative\dlls\main.dll'
$expectedVersion = switch ($PackageKind) { 'loot' { '0.5.0-loot-candidate' } 'xp' { '0.4.0-xp-dev' } default { '0.3.0-observer-dev' } }
if (-not [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($dll)).Contains($expectedVersion)) {
    throw 'Unexpected DLL version'
}
$marker = Join-Path $packageRoot 'ES2RewardsNative\observer.enabled'
if ((Get-Content -LiteralPath $marker -TotalCount 1) -ne 'READ_ONLY_OBSERVER_V1') { throw 'Observer opt-in marker missing' }
if ($PackageKind -in @('xp','loot') -and (Get-Content -LiteralPath (Join-Path $packageRoot 'ES2RewardsNative\xp_experiment.enabled') -TotalCount 1) -ne 'XP_POLICY_EXPERIMENT_V1') {
    throw 'XP experiment opt-in marker missing'
}
if ($PackageKind -eq 'loot' -and (Get-Content -LiteralPath (Join-Path $packageRoot 'ES2RewardsNative\loot_experiment.enabled') -TotalCount 1) -ne 'LOOT_POLICY_EXPERIMENT_V1') {
    throw 'Loot experiment opt-in marker missing'
}
$modsFile = Join-Path $mods 'mods.txt'
if ((Test-Path -LiteralPath $modsFile) -and
    ([IO.File]::ReadAllText($modsFile) -match '(?m)^\s*ES2RewardsTrace\s*:\s*1\s*(?:;.*)?$')) {
    throw 'The previous Lua tracer is enabled explicitly in mods.txt; inspect before changing it'
}

$stable = @('CheatMenu\Scripts\main.lua','shared\ES2TrainerUI\ES2TrainerUI.lua','shared\ES2TrainerUI\ModMenu.lua','shared\ES2TrainerUI\THIRD_PARTY_NOTICES.md')
$before = @{}
foreach ($relative in $stable) { $before[$relative] = (Get-FileHash -LiteralPath (Join-Path $mods $relative)).Hash }
$sourceFolders = @('ES2RewardsNative','ES2RewardsBridgeTest')
if ($PackageKind -in @('xp','loot')) { $sourceFolders += 'ES2RewardsXPTest' }
if ($PackageKind -eq 'loot') { $sourceFolders += 'ES2RewardsLootTest' }
$copyPlan = @(foreach ($folder in $sourceFolders) {
    $source = Join-Path $packageRoot $folder
    if (-not (Test-Path -LiteralPath $source -PathType Container)) { throw "Missing package folder $folder" }
    foreach ($file in Get-ChildItem -LiteralPath $source -Recurse -File) {
        if (-not $manifestHashes.ContainsKey($file.FullName)) { throw "Unlisted package file: $($file.FullName)" }
        $relative = [IO.Path]::GetRelativePath($packageRoot, $file.FullName)
        $destination = Assert-Under (Join-Path $mods $relative) $mods
        [pscustomobject]@{ Source=$file.FullName; Relative=$relative; Destination=$destination; Existed=(Test-Path -LiteralPath $destination); ExpectedHash=$manifestHashes[$file.FullName] }
    }
})

New-Item -ItemType Directory -Path $backup | Out-Null
foreach ($folder in $sourceFolders) {
    $old = Join-Path $mods $folder
    if (Test-Path -LiteralPath $old) { Copy-Item -LiteralPath $old -Destination $backup -Recurse }
}
$luaMarker = Join-Path $mods 'ES2RewardsTrace\enabled.txt'
$hadLuaMarker = Test-Path -LiteralPath $luaMarker
if ($hadLuaMarker) { Copy-Item -LiteralPath $luaMarker -Destination (Join-Path $backup 'ES2RewardsTrace_enabled.txt') }
$record = [ordered]@{
    SourceCommit=$commit; PackageDirectory=$packageRoot; ModsDirectory=$mods;
    BackupDirectory=$backup; PreviousLuaTraceEnabled=$hadLuaMarker;
    OriginalStableHashes=$before; Files=$copyPlan; Status='BACKED_UP'
}
$recordFile = Join-Path $backup 'INSTALL_RECORD.json'
$record | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $recordFile
try {
    foreach ($file in $copyPlan) {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $file.Destination) | Out-Null
        Copy-Item -LiteralPath $file.Source -Destination $file.Destination -Force
        if ((Get-FileHash -LiteralPath $file.Destination).Hash -ne $file.ExpectedHash) {
            throw "Installed hash mismatch: $($file.Relative)"
        }
    }
    if ($hadLuaMarker) { Remove-Item -LiteralPath $luaMarker }
    foreach ($relative in $stable) {
        if ((Get-FileHash -LiteralPath (Join-Path $mods $relative)).Hash -ne $before[$relative]) { throw "Stable file changed: $relative" }
    }
    $record.Status = 'INSTALLED_VERIFIED'
    $record.InstalledDLLSHA256 = (Get-FileHash -LiteralPath (Join-Path $mods 'ES2RewardsNative\dlls\main.dll')).Hash
    $record | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $recordFile
    $record | ConvertTo-Json -Depth 6
} catch {
    $reason = $_.Exception.Message
    # Remove only newly introduced files in this transaction; never recursively delete a mod.
    foreach ($file in $copyPlan) {
        $verified = Assert-Under $file.Destination $mods
        if (-not $file.Existed -and (Test-Path -LiteralPath $verified -PathType Leaf)) { Remove-Item -LiteralPath $verified }
    }
    foreach ($folder in $sourceFolders) {
        $saved = Join-Path $backup $folder
        if (Test-Path -LiteralPath $saved) {
            foreach ($file in Get-ChildItem -LiteralPath $saved -Recurse -File) {
                $relative = [IO.Path]::GetRelativePath($backup, $file.FullName)
                $destination = Assert-Under (Join-Path $mods $relative) $mods
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
                if (-not (Test-Path -LiteralPath $destination -PathType Leaf) -or
                    (Get-FileHash -LiteralPath $destination).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
                    Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
                }
            }
        }
    }
    if ($hadLuaMarker) { Copy-Item -LiteralPath (Join-Path $backup 'ES2RewardsTrace_enabled.txt') -Destination $luaMarker -Force }
    $record.Status = 'ROLLED_BACK_AFTER_ERROR'
    $record.Error = $reason
    $record | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $recordFile
    throw "Installation rolled back: $reason"
}
