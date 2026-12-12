[CmdletBinding(SupportsShouldProcess = $true)]
param(
	[string]$InstallRoot,
	[string]$GameContentRoot,
	[switch]$Repair
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Find-PilotBotsCompatRoots.ps1')

$PackageRoot = $PSScriptRoot
$PackageManifestPath = Join-Path $PackageRoot 'package-manifest.json'
$PackageManifest = Get-Content -LiteralPath $PackageManifestPath -Raw | ConvertFrom-Json
$ExpectedVersion = '5.1.1'
$ExpectedGameContentExeSha256 = '6193C3EE12B662D182AAEC31C8AEF917186191D326F35B120C259BA296F4CC48'
$ExpectedAddonTreeSha256 = 'f338715632abcf2fcaf6e670fe8006e60f8a52558da1754384737717c47342be'
$ExpectedBaselines = @{
	'Titanfall.exe' = 'D14540537E793C7408FF457527ED65E45993A20E7032D04A6C34F4B894480D1F'
	'r1delta\bin_delta\r1delta.dll' = 'ADEE92CE715BD5D6B6F1D258CB68FE968F0B4736627250B997F5A6F03BFEC245'
	'r1delta\bin_tfo\server_local.dll' = '50FAAD928E0715A51AD624D0A3EB8F00F7FFAD9E66258DC95C960F9D11FF41E4'
	'r1delta\bin_tfo\engine.dll' = '7D85F8201F2A951A35DDB57DC8162169A1B3FA730B7A94B0CAEC002DCC569999'
	'r1delta\bin_tfo\launcher.dll' = '10B75ABC67EADC02CF0BDCEBAB8BCA1EB76FD241ACA4D5A2A69A125A1B4AA0F6'
}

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
		throw "Close the R1Delta client before installing. Processes still use a managed client root: $names"
	}
}

if (-not $InstallRoot) {
	$clientCandidates = foreach ($candidate in Get-PBClientCandidates) {
		$versionPath = Join-Path $candidate 'sq.version'
		if (Test-Path -LiteralPath $versionPath -PathType Leaf) {
			try {
				[xml]$candidateVersion = Get-Content -LiteralPath $versionPath -Raw
				if ($candidateVersion.package.metadata.version -eq $ExpectedVersion) { $candidate }
			} catch { }
		}
	}
	$InstallRoot = Select-PBInstallPath -Candidates @($clientCandidates) -Description 'R1Delta 5.1.1 client' -ParameterName 'InstallRoot'
}
$ClientRoot = Resolve-ClientRoot $InstallRoot
if (-not $GameContentRoot) {
	$GameContentRoot = Select-PBInstallPath -Candidates @(Get-PBGameContentCandidates $ExpectedGameContentExeSha256) -Description 'Titanfall content root for R1Delta 5.1.1' -ParameterName 'GameContentRoot'
}
if ($PackageManifest.status -ne 'runtime-validated') {
	throw "This package is not runtime validated. Installation is refused at status '$($PackageManifest.status)'."
}
if ($PackageManifest.supportedR1DeltaVersion -ne $ExpectedVersion) {
	throw 'The package manifest has an unexpected supported version.'
}
if ($PackageManifest.gameContentTitanfallExeSha256 -ne $ExpectedGameContentExeSha256) {
	throw 'The package manifest game-content baseline was changed.'
}
if ($PackageManifest.nativeDllSha256 -notmatch '^[A-Fa-f0-9]{64}$') {
	throw 'The package has no compiled native module hash yet. Build the port before installing it.'
}

$VersionFile = Join-Path $ClientRoot 'sq.version'
[xml]$VersionXml = Get-Content -LiteralPath $VersionFile -Raw
if ($VersionXml.package.metadata.version -ne $ExpectedVersion) {
	throw "R1Delta version must be $ExpectedVersion; found '$($VersionXml.package.metadata.version)'."
}

$R1DeltaRoot = Join-Path $ClientRoot 'r1delta'
if (-not (Test-Path -LiteralPath $R1DeltaRoot -PathType Container) -or
	((Get-Item -LiteralPath $R1DeltaRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
	throw "The R1Delta SDK folder is missing or is a reparse point: $R1DeltaRoot"
}
if (-not (Test-Path -LiteralPath $GameContentRoot -PathType Container)) {
	throw "The paired Titanfall content root is missing: $GameContentRoot"
}
$GameContentRoot = (Resolve-Path -LiteralPath $GameContentRoot).Path.TrimEnd('\')
if ((Get-Sha256 (Join-Path $GameContentRoot 'Titanfall.exe')) -ne $ExpectedGameContentExeSha256) {
	throw 'The Titanfall content executable does not match the supported baseline.'
}
if ((Get-Item -LiteralPath $GameContentRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
	throw "The paired Titanfall content root is a reparse point: $GameContentRoot"
}
$GameModRoot = Join-Path $GameContentRoot 'r1'

if (-not (Test-Path -LiteralPath $GameModRoot -PathType Container) -or
	-not (Test-Path -LiteralPath (Join-Path $GameModRoot 'GameInfo.txt') -PathType Leaf)) {
	throw "The active Titanfall MOD directory is missing: $GameModRoot"
}
Assert-NoReparsePath $GameModRoot $GameContentRoot
$NativeRelativePath = 'r1delta\bin_delta\r1delta.dll'
$NativeTarget = Join-Path $ClientRoot $NativeRelativePath
$GameBin = Join-Path $R1DeltaRoot 'bin_tfo'
$InstallManifestPath = Join-Path $R1DeltaRoot 'PilotBotsCompat.install.json'
$BaselineFiles = @(
	'Titanfall.exe',
	'r1delta\bin_delta\r1delta.dll',
	'r1delta\bin_tfo\server_local.dll',
	'r1delta\bin_tfo\engine.dll',
	'r1delta\bin_tfo\launcher.dll'
)

foreach ($relative in $BaselineFiles) {
	$target = Join-Path $ClientRoot $relative
	if ($relative -eq $NativeRelativePath -and $Repair -and (Test-Path -LiteralPath $InstallManifestPath -PathType Leaf)) {
		$repairRecord = Get-Content -LiteralPath $InstallManifestPath -Raw | ConvertFrom-Json
		if ($repairRecord.version -ne $ExpectedVersion -or
			$repairRecord.installedNativeSha256.ToUpperInvariant() -ne $PackageManifest.nativeDllSha256.ToUpperInvariant() -or
			$repairRecord.addonTreeSha256.ToLowerInvariant() -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
			throw 'The existing install record does not match this package; repair refused.'
		}
		if (Test-Path -LiteralPath $target -PathType Leaf) {
			Assert-NoReparsePath $target $ClientRoot
			$installedHash = Get-Sha256 $target
			if ($installedHash -ne $PackageManifest.nativeDllSha256.ToUpperInvariant()) {
				throw 'The installed native DLL was modified; repair will not overwrite it.'
			}
		}
		continue
	}
	if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
		throw "Required R1Delta 5.1.1 file is missing: $relative"
	}
	Assert-NoReparsePath $target $ClientRoot
	$expected = $ExpectedBaselines[$relative]
	$manifestExpected = $PackageManifest.baselineBinarySha256.PSObject.Properties[$relative].Value
	if ($manifestExpected -ne $expected) { throw "The package manifest baseline was changed for $relative." }
	$actual = Get-Sha256 $target
	if ($actual -ne $expected.ToUpperInvariant()) {
		throw "Binary hash mismatch for $relative. Expected $expected; found $actual."
	}
}

if ($PackageManifest.addonTreeSha256.ToLowerInvariant() -ne $ExpectedAddonTreeSha256) {
	throw 'The package manifest add-on hash was changed.'
}

$PackageNative = Join-Path $PackageRoot 'payload\native\r1delta.dll'
$PackageAddon = Join-Path $PackageRoot 'payload\addons\PilotBotsCompat'
if (-not (Test-Path -LiteralPath $PackageNative -PathType Leaf)) {
	throw 'The built r1delta.dll is missing from payload\native.'
}
if ((Get-Sha256 $PackageNative) -ne $PackageManifest.nativeDllSha256.ToUpperInvariant()) {
	throw 'The packaged r1delta.dll does not match package-manifest.json.'
}
if (-not (Test-Path -LiteralPath $PackageAddon -PathType Container)) {
	throw 'The PilotBotsCompat add-on payload is missing.'
}
Assert-NoReparsePoints $PackageAddon
if ((Get-TreeSha256 $PackageAddon) -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
	throw 'The add-on payload does not match package-manifest.json.'
}

$AddonRootRelativePath = 'r1\addons'
$AddonRelativePath = 'r1\addons\PilotBotsCompat'
$AddonRoot = Join-Path $GameModRoot 'addons'
$AddonTarget = Join-Path $AddonRoot 'PilotBotsCompat'
Assert-NoReparsePath $AddonTarget $GameContentRoot
if ((Test-Path -LiteralPath $AddonRoot) -and
	((Get-Item -LiteralPath $AddonRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
	throw "Refusing an add-ons directory that is a reparse point: $AddonRoot"
}

if (Test-Path -LiteralPath $InstallManifestPath -PathType Leaf) {
	if (-not $Repair) {
		throw "Pilot Bots is already installed at '$ClientRoot'. Use -Repair to verify or restore missing managed files, or run the uninstaller first."
	}
	$existing = Get-Content -LiteralPath $InstallManifestPath -Raw | ConvertFrom-Json
	if ($existing.version -ne $ExpectedVersion -or
		$existing.installedNativeSha256.ToUpperInvariant() -ne $PackageManifest.nativeDllSha256.ToUpperInvariant() -or
		$existing.addonTreeSha256.ToLowerInvariant() -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
		throw 'The existing install record does not match this package; repair refused.'
	}
	$expectedBackupPrefix = [System.IO.Path]::GetFullPath((Join-Path (Split-Path $ClientRoot -Parent) 'PilotBotsCompatBackups\5.1.1')).TrimEnd('\') + '\'
	$originalBackup = [System.IO.Path]::GetFullPath($existing.originalDllBackup)
	if (-not $originalBackup.StartsWith($expectedBackupPrefix, [System.StringComparison]::OrdinalIgnoreCase) -or
		-not (Test-Path -LiteralPath $originalBackup -PathType Leaf) -or
		(Get-Sha256 $originalBackup) -ne $existing.originalNativeSha256.ToUpperInvariant()) {
		throw 'The original DLL backup is missing or changed; repair refused.'
	}
	$repairDll = -not (Test-Path -LiteralPath $NativeTarget -PathType Leaf)
	if (-not $repairDll -and (Get-Sha256 $NativeTarget) -ne $PackageManifest.nativeDllSha256.ToUpperInvariant()) {
		throw 'The installed native DLL was modified; repair will not overwrite it.'
	}
	$repairAddon = -not (Test-Path -LiteralPath $AddonTarget -PathType Container)
	if (-not $repairAddon) {
		Assert-NoReparsePoints $AddonTarget
		if ((Get-TreeSha256 $AddonTarget) -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
			throw 'The installed add-on was modified; repair will not overwrite it.'
		}
	}
	if (-not $repairDll -and -not $repairAddon) {
		Write-Output "Pilot Bots compatibility is already intact at '$ClientRoot'."
		return
	}
	Assert-ClientIsClosed @($ClientRoot, $GameContentRoot)
	if (-not $PSCmdlet.ShouldProcess($ClientRoot, 'Repair missing Pilot Bots compatibility files')) { return }
	$repairStage = Join-Path $R1DeltaRoot ('.pilotbots-repair-' + [guid]::NewGuid().ToString('N'))
	$createdDll = $false
	$createdAddon = $false
	$createdAddonRoot = -not (Test-Path -LiteralPath $AddonRoot)
	try {
		New-Item -ItemType Directory -Path $repairStage -Force | Out-Null
		if ($repairDll) {
			$stageDll = Join-Path $repairStage 'r1delta.dll'
			Copy-Item -LiteralPath $PackageNative -Destination $stageDll
			if ((Get-Sha256 $stageDll) -ne $PackageManifest.nativeDllSha256.ToUpperInvariant()) { throw 'Repair DLL staging failed hash verification.' }
			Move-Item -LiteralPath $stageDll -Destination $NativeTarget
			$createdDll = $true
		}
		if ($repairAddon) {
			if ($createdAddonRoot) { New-Item -ItemType Directory -Path $AddonRoot -Force | Out-Null }
			Copy-Item -LiteralPath $PackageAddon -Destination $AddonTarget -Recurse
			$createdAddon = $true
		}
		if ((Get-Sha256 $NativeTarget) -ne $PackageManifest.nativeDllSha256.ToUpperInvariant() -or
			(Get-TreeSha256 $AddonTarget) -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
			throw 'Repaired files failed final hash verification.'
		}
		Write-Output "Repaired missing Pilot Bots compatibility files at '$ClientRoot'."
	}
	catch {
		if ($createdDll -and (Test-Path -LiteralPath $NativeTarget)) { Remove-Item -LiteralPath $NativeTarget -Force }
		if ($createdAddon -and (Test-Path -LiteralPath $AddonTarget)) { Remove-Item -LiteralPath $AddonTarget -Recurse -Force }
		if ($createdAddonRoot -and (Test-Path -LiteralPath $AddonRoot) -and @(Get-ChildItem -LiteralPath $AddonRoot -Force).Count -eq 0) { Remove-Item -LiteralPath $AddonRoot -Force }
		throw
	}
	finally {
		if (Test-Path -LiteralPath $repairStage) { Remove-Item -LiteralPath $repairStage -Recurse -Force }
	}
	return
}

$PreexistingAddon = Test-Path -LiteralPath $AddonTarget
if ($PreexistingAddon) {
	if (-not (Test-Path -LiteralPath $AddonTarget -PathType Container)) {
		throw "The add-on path exists and is not a directory: $AddonTarget"
	}
	Assert-NoReparsePoints $AddonTarget
	if ((Get-TreeSha256 $AddonTarget) -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
		throw "An unrelated or modified add-on already exists at '$AddonTarget'; refusing to overwrite it."
	}
}

$CreatedAddonRoot = -not (Test-Path -LiteralPath $AddonRoot)
Assert-ExactChild $AddonTarget $AddonRoot 'PilotBotsCompat'
	Assert-ClientIsClosed @($ClientRoot, $GameContentRoot)

$BackupBase = Join-Path (Split-Path $ClientRoot -Parent) 'PilotBotsCompatBackups\5.1.1'
$BackupRoot = Join-Path $BackupBase (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
$StageRoot = Join-Path $R1DeltaRoot ('.pilotbots-stage-' + [guid]::NewGuid().ToString('N'))
$OriginalDll = Join-Path $BackupRoot 'original-r1delta.dll'
$OriginalAddon = Join-Path $BackupRoot 'preexisting-PilotBotsCompat'
$AddonWasCreatedByTransaction = $false
$InstallManifestWasWritten = $false
$TransactionStarted = $false

if (-not $PSCmdlet.ShouldProcess($ClientRoot, "Install Pilot Bots compatibility for R1Delta $ExpectedVersion")) {
	return
}

try {
	if ($CreatedAddonRoot) { New-Item -ItemType Directory -Path $AddonRoot -Force | Out-Null }
	New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null
	New-Item -ItemType Directory -Path $StageRoot -Force | Out-Null
	$StageDll = Join-Path $StageRoot 'r1delta.dll'
	$StageAddon = Join-Path $StageRoot 'PilotBotsCompat'
	Copy-Item -LiteralPath $PackageNative -Destination $StageDll
	Copy-Item -LiteralPath $PackageAddon -Destination $StageAddon -Recurse
	if ((Get-Sha256 $StageDll) -ne $PackageManifest.nativeDllSha256.ToUpperInvariant() -or
		(Get-TreeSha256 $StageAddon) -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
		throw 'Staged package verification failed.'
	}

	Copy-Item -LiteralPath $NativeTarget -Destination $OriginalDll
	if ((Get-Sha256 $OriginalDll) -ne $PackageManifest.baselineBinarySha256.PSObject.Properties[$NativeRelativePath].Value.ToUpperInvariant()) {
		throw 'The pre-install native backup failed hash verification.'
	}
	if ($PreexistingAddon) {
		Copy-Item -LiteralPath $AddonTarget -Destination $OriginalAddon -Recurse
		if ((Get-TreeSha256 $OriginalAddon) -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
			throw 'The pre-existing add-on backup failed hash verification.'
		}
	}

	$TransactionStarted = $true
	$SwapBackup = Join-Path $StageRoot 'stock-r1delta.dll'
	[System.IO.File]::Replace($StageDll, $NativeTarget, $SwapBackup, $true)
	if (-not $PreexistingAddon) {
		$AddonWasCreatedByTransaction = $true
		Copy-Item -LiteralPath $StageAddon -Destination $AddonTarget -Recurse
	}
	if ((Get-Sha256 $NativeTarget) -ne $PackageManifest.nativeDllSha256.ToUpperInvariant()) {
		throw 'Installed native module failed hash verification.'
	}
	if ((Get-TreeSha256 $AddonTarget) -ne $PackageManifest.addonTreeSha256.ToLowerInvariant()) {
		throw 'Installed add-on failed hash verification.'
	}

	$InstallRecord = [ordered]@{
		port = $PackageManifest.port
		version = $ExpectedVersion
		isIsolatedTest = $false
		clientRoot = $ClientRoot
		gameContentRoot = $GameContentRoot
		gameContentTitanfallExeSha256 = $ExpectedGameContentExeSha256
		nativeRelativePath = $NativeRelativePath
		installedNativeSha256 = $PackageManifest.nativeDllSha256.ToUpperInvariant()
		originalNativeSha256 = $PackageManifest.baselineBinarySha256.PSObject.Properties[$NativeRelativePath].Value.ToUpperInvariant()
		originalDllBackup = $OriginalDll
		addonPathBase = 'game-content'
		addonRootRelativePath = $AddonRootRelativePath
		addonRelativePath = $AddonRelativePath
		addonTreeSha256 = $PackageManifest.addonTreeSha256.ToLowerInvariant()
		preexistingAddonRestoredOnUninstall = [bool]$PreexistingAddon
		preexistingAddonBackup = if ($PreexistingAddon) { $OriginalAddon } else { $null }
		createdAddonRoot = [bool]$CreatedAddonRoot
		backupRoot = $BackupRoot
		sourceCommit = $PackageManifest.r1deltaSourceCommit
		installedUtc = [DateTime]::UtcNow.ToString('o')
	}
	$manifestTemp = Join-Path $R1DeltaRoot ('PilotBotsCompat.install.' + [guid]::NewGuid().ToString('N') + '.tmp')
	[System.IO.File]::WriteAllText($manifestTemp, ($InstallRecord | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))
	Move-Item -LiteralPath $manifestTemp -Destination $InstallManifestPath
	$InstallManifestWasWritten = $true
	Write-Output "Installed Pilot Bots compatibility for R1Delta $ExpectedVersion. Backup: $BackupRoot"
}
catch {
	if ($TransactionStarted) {
		if (Test-Path -LiteralPath $OriginalDll -PathType Leaf) {
			Copy-Item -LiteralPath $OriginalDll -Destination $NativeTarget -Force
		}
		if ($AddonWasCreatedByTransaction -and (Test-Path -LiteralPath $AddonTarget)) {
			Assert-ExactChild $AddonTarget $AddonRoot 'PilotBotsCompat'
			Remove-Item -LiteralPath $AddonTarget -Recurse -Force
		}
		if ($InstallManifestWasWritten -and (Test-Path -LiteralPath $InstallManifestPath)) {
			Remove-Item -LiteralPath $InstallManifestPath -Force
		}
	}
	if ($CreatedAddonRoot -and (Test-Path -LiteralPath $AddonRoot) -and
		@(Get-ChildItem -LiteralPath $AddonRoot -Force).Count -eq 0) {
		Remove-Item -LiteralPath $AddonRoot -Force
	}
	if (Test-Path -LiteralPath $StageRoot) { Remove-Item -LiteralPath $StageRoot -Recurse -Force }
	throw
}
finally {
	if (Test-Path -LiteralPath $StageRoot) { Remove-Item -LiteralPath $StageRoot -Recurse -Force }
}
