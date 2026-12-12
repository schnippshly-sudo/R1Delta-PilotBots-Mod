[CmdletBinding(SupportsShouldProcess = $true)]
param(
	[string]$InstallRoot,
	[string]$GameContentRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Find-PilotBotsCompatRoots.ps1')

function Resolve-ClientRoot([string]$Path) {
	$full = [System.IO.Path]::GetFullPath($Path)
	$candidates = @($full, (Join-Path $full 'current')) | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'sq.version') }
	$candidates = @($candidates)
	if ($candidates.Count -ne 1) {
		throw "Pass either the R1Delta current directory or its parent; found $($candidates.Count) versioned roots at '$Path'."
	}
	return (Resolve-Path -LiteralPath $candidates[0]).Path.TrimEnd('\')
}

function Get-Sha256([string]$Path) {
	return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}

function Get-TreeSha256([string]$Path) {
	$base = (Resolve-Path -LiteralPath $Path).Path.TrimEnd('\')
	$rows = foreach ($file in Get-ChildItem -LiteralPath $base -File -Recurse) {
		$relative = $file.FullName.Substring($base.Length + 1).Replace('\', '/')
		$hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
		[pscustomobject]@{ SortKey = $relative.ToLowerInvariant(); Line = "$relative $hash" }
	}
	$serialized = [string]::Join("`n", @($rows | Sort-Object SortKey | ForEach-Object Line))
	$sha = [System.Security.Cryptography.SHA256]::Create()
	try {
		$bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($serialized))
		return ([System.BitConverter]::ToString($bytes).Replace('-', '')).ToLowerInvariant()
	}
	finally { $sha.Dispose() }
}

function Assert-NoReparsePoints([string]$Path) {
	$items = @((Get-Item -LiteralPath $Path -Force)) + @(Get-ChildItem -LiteralPath $Path -Force -Recurse)
	foreach ($item in $items) {
		if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
			throw "Refusing a reparse point in managed tree: $($item.FullName)"
		}
	}
}

function Assert-NoReparsePath([string]$Path, [string]$Root) {
	$fullPath = [System.IO.Path]::GetFullPath($Path)
	$rootPath = [System.IO.Path]::GetFullPath($Root).TrimEnd('\')
	if (-not $fullPath.Equals($rootPath, [System.StringComparison]::OrdinalIgnoreCase) -and
		-not $fullPath.StartsWith($rootPath + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
		throw "Refusing a path outside the client root: $fullPath"
	}

	$current = $fullPath
	while ($current -and $current.StartsWith($rootPath, [System.StringComparison]::OrdinalIgnoreCase)) {
		if (Test-Path -LiteralPath $current) {
			$item = Get-Item -LiteralPath $current -Force
			if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
				throw "Refusing a reparse point in the managed client path: $($item.FullName)"
			}
		}
		if ($current.Equals($rootPath, [System.StringComparison]::OrdinalIgnoreCase)) { break }
		$current = Split-Path -Parent $current
	}
}
function Assert-ExactChild([string]$Path, [string]$Parent, [string]$Name) {
	$expected = [System.IO.Path]::GetFullPath((Join-Path $Parent $Name)).TrimEnd('\')
	$actual = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
	if (-not $actual.Equals($expected, [System.StringComparison]::OrdinalIgnoreCase)) {
		throw "Refusing recursive operation outside the managed add-on path: $actual"
	}
}

function Assert-ClientIsClosed([string[]]$Roots) {
	$prefixes = @($Roots | ForEach-Object { [System.IO.Path]::GetFullPath($_).TrimEnd('\') + '\' })
	$processes = @(Get-CimInstance Win32_Process | Where-Object {
		if (-not $_.ExecutablePath) { return $false }
		foreach ($prefix in $prefixes) {
			if ($_.ExecutablePath.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
		}
		return $false
	})
	if ($processes.Count -gt 0) {
		$names = ($processes | ForEach-Object { "$($_.Name) (PID $($_.ProcessId))" }) -join ', '
		throw "Close the R1Delta client before uninstalling. Processes still use a managed client root: $names"
	}
}

if (-not $InstallRoot) {
	$clientCandidates = foreach ($candidate in Get-PBClientCandidates) {
		if (Test-Path -LiteralPath (Join-Path $candidate 'r1delta\PilotBotsCompat.install.json') -PathType Leaf) { $candidate }
	}
	$InstallRoot = Select-PBInstallPath -Candidates @($clientCandidates) -Description 'Pilot Bots installation' -ParameterName 'InstallRoot'
}
$ClientRoot = Resolve-ClientRoot $InstallRoot
$InstallManifestPath = Join-Path $ClientRoot 'r1delta\PilotBotsCompat.install.json'
if (-not (Test-Path -LiteralPath $InstallManifestPath -PathType Leaf)) {
	throw "No Pilot Bots compatibility installation manifest was found at '$InstallManifestPath'."
}
$InstallRecord = Get-Content -LiteralPath $InstallManifestPath -Raw | ConvertFrom-Json
if ($InstallRecord.version -ne '5.1.1') {
	throw "This uninstaller only accepts a R1Delta 5.1.1 install manifest; found '$($InstallRecord.version)'."
}

[xml]$VersionXml = Get-Content -LiteralPath (Join-Path $ClientRoot 'sq.version') -Raw
if ($VersionXml.package.metadata.version -ne '5.1.1') {
	throw "R1Delta has changed since installation; refusing to restore files into version '$($VersionXml.package.metadata.version)'."
}

$R1DeltaRoot = Join-Path $ClientRoot 'r1delta'
$ExpectedOriginalNativeSha256 = 'ADEE92CE715BD5D6B6F1D258CB68FE968F0B4736627250B997F5A6F03BFEC245'
$ExpectedGameContentExeSha256 = '6193C3EE12B662D182AAEC31C8AEF917186191D326F35B120C259BA296F4CC48'
if ($InstallRecord.nativeRelativePath -ne 'r1delta\bin_delta\r1delta.dll') {
	throw 'The installation manifest names an unexpected native target; no files were changed.'
}
$NativeTarget = Join-Path $ClientRoot 'r1delta\bin_delta\r1delta.dll'
$NativeBackup = [System.IO.Path]::GetFullPath($InstallRecord.originalDllBackup)
if ($InstallRecord.PSObject.Properties.Name -contains 'gameContentRoot') {
	$recordedContentRoot = [System.IO.Path]::GetFullPath([string]$InstallRecord.gameContentRoot).TrimEnd('\')
	if ($GameContentRoot -and -not [System.IO.Path]::GetFullPath($GameContentRoot).TrimEnd('\').Equals($recordedContentRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
		throw 'The supplied Titanfall content root differs from the installation record.'
	}
	$GameContentRoot = $recordedContentRoot
}
if (-not $GameContentRoot) {
	$GameContentRoot = Select-PBInstallPath -Candidates @(Get-PBGameContentCandidates $ExpectedGameContentExeSha256) -Description 'paired Titanfall content root' -ParameterName 'GameContentRoot'
}
if (-not (Test-Path -LiteralPath $GameContentRoot -PathType Container)) {
	throw "The paired Titanfall content root is missing: $GameContentRoot"
}
$GameContentRoot = (Resolve-Path -LiteralPath $GameContentRoot).Path.TrimEnd('\')
if ((Get-Sha256 (Join-Path $GameContentRoot 'Titanfall.exe')) -ne $ExpectedGameContentExeSha256) {
	throw 'The paired Titanfall content executable changed; refusing to remove the add-on.'
}
if ((Get-Item -LiteralPath $GameContentRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
	throw 'The paired Titanfall content root is a reparse point; no files were changed.'
}
$GameModRoot = Join-Path $GameContentRoot 'r1'
if (-not (Test-Path -LiteralPath $GameModRoot -PathType Container) -or
	-not (Test-Path -LiteralPath (Join-Path $GameModRoot 'GameInfo.txt') -PathType Leaf)) {
	throw "The active Titanfall MOD directory is missing: $GameModRoot"
}
$AddonPathBase = $R1DeltaRoot
if ($InstallRecord.PSObject.Properties.Name -contains 'addonPathBase') {
	if ($InstallRecord.addonPathBase -ne 'game-content' -or
		$InstallRecord.addonRootRelativePath -ne 'r1\addons' -or
		$InstallRecord.addonRelativePath -ne 'r1\addons\PilotBotsCompat') {
		throw 'The installation manifest names an unexpected game-content add-on target; no files were changed.'
	}
	$AddonPathBase = $GameContentRoot
	$AddonRoot = Join-Path $GameModRoot 'addons'
}
else {
	# Accept the earlier isolated-package record so a partially tested install can be rolled back safely.
	if ($InstallRecord.addonRelativePath -ne 'r1delta\addons\PilotBotsCompat') {
		throw 'The legacy installation manifest names an unexpected add-on target; no files were changed.'
	}
	$AddonRoot = Join-Path $R1DeltaRoot 'addons'
}
$AddonTarget = Join-Path $AddonRoot 'PilotBotsCompat'
$AddonRootRelativePath = if ($AddonPathBase -eq $GameContentRoot) { 'r1\addons' } else { 'r1delta\addons' }
$ExpectedBackupBase = [System.IO.Path]::GetFullPath((Join-Path (Split-Path $ClientRoot -Parent) 'PilotBotsCompatBackups\5.1.1')).TrimEnd('\') + '\'
$BackupRoot = [System.IO.Path]::GetFullPath($InstallRecord.backupRoot).TrimEnd('\')

if (-not $NativeBackup.StartsWith($ExpectedBackupBase, [System.StringComparison]::OrdinalIgnoreCase)) {
	throw 'The stock module backup path is outside the version-specific backup directory.'
}
if (-not (Test-Path -LiteralPath $NativeBackup -PathType Leaf) -or
	$InstallRecord.originalNativeSha256.ToUpperInvariant() -ne $ExpectedOriginalNativeSha256 -or
	(Get-Sha256 $NativeBackup) -ne $ExpectedOriginalNativeSha256) {
	throw 'The stock native backup is missing or has an unexpected hash; no files were changed.'
}
if (-not $BackupRoot.StartsWith($ExpectedBackupBase, [System.StringComparison]::OrdinalIgnoreCase) -or
	-not (Test-Path -LiteralPath $BackupRoot -PathType Container)) {
	throw 'The installation backup root is outside the version-specific backup directory or missing.'
}
if ((Get-Sha256 $NativeTarget) -ne $InstallRecord.installedNativeSha256.ToUpperInvariant()) {
	throw 'The installed native module was changed after installation; refusing to overwrite it.'
}
Assert-ExactChild $AddonTarget $AddonRoot 'PilotBotsCompat'
if (-not (Test-Path -LiteralPath $AddonTarget -PathType Container)) {
	throw 'The installed add-on directory is missing; no files were changed.'
}
if ((Get-Item -LiteralPath $R1DeltaRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
	throw 'The R1Delta SDK folder is a reparse point; no files were changed.'
}
if ((Get-Item -LiteralPath $AddonRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
	throw 'The add-ons folder is a reparse point; no files were changed.'
}
Assert-NoReparsePath $NativeTarget $ClientRoot
Assert-NoReparsePath $AddonTarget $AddonPathBase
Assert-NoReparsePoints $AddonTarget
if ((Get-TreeSha256 $AddonTarget) -ne $InstallRecord.addonTreeSha256.ToLowerInvariant()) {
	throw 'The add-on files were changed after installation; refusing to remove them.'
}

$PreexistingAddon = [bool]$InstallRecord.preexistingAddonRestoredOnUninstall
$PreexistingAddonBackup = $null
if ($PreexistingAddon) {
	$PreexistingAddonBackup = [System.IO.Path]::GetFullPath($InstallRecord.preexistingAddonBackup)
	if (-not (Test-Path -LiteralPath $PreexistingAddonBackup -PathType Container) -or
		-not $PreexistingAddonBackup.StartsWith($ExpectedBackupBase, [System.StringComparison]::OrdinalIgnoreCase) -or
		(Get-TreeSha256 $PreexistingAddonBackup) -ne $InstallRecord.addonTreeSha256.ToLowerInvariant()) {
		throw 'The pre-install add-on backup is missing or has an unexpected hash; no files were changed.'
	}
}

Assert-ClientIsClosed @($ClientRoot, $GameContentRoot)

if (-not $PSCmdlet.ShouldProcess($ClientRoot, 'Restore the original R1Delta 5.1.1 module and remove the Pilot Bots add-on')) {
	return
}

$RollbackRoot = Join-Path $BackupRoot ('uninstall-rollback-' + [guid]::NewGuid().ToString('N'))
$RollbackDll = Join-Path $RollbackRoot 'installed-r1delta.dll'
$RollbackAddon = Join-Path $RollbackRoot 'installed-PilotBotsCompat'
$TransactionStarted = $false

try {
	New-Item -ItemType Directory -Path $RollbackRoot -Force | Out-Null
	Copy-Item -LiteralPath $NativeTarget -Destination $RollbackDll
	Copy-Item -LiteralPath $AddonTarget -Destination $RollbackAddon -Recurse
	$TransactionStarted = $true

	$StageDll = Join-Path $R1DeltaRoot ('.pilotbots-restore-' + [guid]::NewGuid().ToString('N') + '.dll')
	$SwapBackup = Join-Path $RollbackRoot 'compat-r1delta.dll'
	Copy-Item -LiteralPath $NativeBackup -Destination $StageDll
	[System.IO.File]::Replace($StageDll, $NativeTarget, $SwapBackup, $true)
	Remove-Item -LiteralPath $AddonTarget -Recurse -Force
	if ($PreexistingAddon) {
		Copy-Item -LiteralPath $PreexistingAddonBackup -Destination $AddonTarget -Recurse
	}

	if ((Get-Sha256 $NativeTarget) -ne $InstallRecord.originalNativeSha256.ToUpperInvariant()) {
		throw 'Restored native module failed hash verification.'
	}
	if ($PreexistingAddon -and (Get-TreeSha256 $AddonTarget) -ne $InstallRecord.addonTreeSha256.ToLowerInvariant()) {
		throw 'Restored pre-existing add-on failed hash verification.'
	}
	if (-not $PreexistingAddon -and (Test-Path -LiteralPath $AddonTarget)) {
		throw 'PilotBotsCompat still exists after removal.'
	}

	Copy-Item -LiteralPath $InstallManifestPath -Destination (Join-Path $RollbackRoot 'PilotBotsCompat.install.json')
	Remove-Item -LiteralPath $InstallManifestPath -Force
	if ([bool]$InstallRecord.createdAddonRoot -and (Test-Path -LiteralPath $AddonRoot) -and
		@(Get-ChildItem -LiteralPath $AddonRoot -Force).Count -eq 0) {
		Remove-Item -LiteralPath $AddonRoot -Force
	}
	Write-Output "Removed Pilot Bots compatibility from R1Delta $($InstallRecord.version). Backup retained: $($InstallRecord.backupRoot)"
}
catch {
	if ($TransactionStarted) {
		if (Test-Path -LiteralPath $RollbackDll -PathType Leaf) {
			Copy-Item -LiteralPath $RollbackDll -Destination $NativeTarget -Force
		}
		if (Test-Path -LiteralPath $AddonTarget) {
			Assert-ExactChild $AddonTarget $AddonRoot 'PilotBotsCompat'
			Remove-Item -LiteralPath $AddonTarget -Recurse -Force
		}
		if (Test-Path -LiteralPath $RollbackAddon -PathType Container) {
			Copy-Item -LiteralPath $RollbackAddon -Destination $AddonTarget -Recurse
		}
		$manifestBackup = Join-Path $RollbackRoot 'PilotBotsCompat.install.json'
		if (-not (Test-Path -LiteralPath $InstallManifestPath) -and (Test-Path -LiteralPath $manifestBackup)) {
			Copy-Item -LiteralPath $manifestBackup -Destination $InstallManifestPath
		}
	}
	throw
}
