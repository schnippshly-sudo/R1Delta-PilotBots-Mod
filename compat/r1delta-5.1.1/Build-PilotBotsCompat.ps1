[CmdletBinding()]
param(
	[Parameter(Mandatory = $true)]
	[string]$R1DeltaSourceRoot,
	[string]$BuildRoot = (Join-Path $PSScriptRoot 'build'),
	[string]$VisualStudioRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$BaseCommit = '6f9d3ce78f0f9a4f21f191a739813306d487c397'
$ReleaseVersion = 'v5.1.1'
$ReleaseCommit = $BaseCommit.Substring(0, 12)
$PatchPath = Join-Path $PSScriptRoot 'patches\r1delta-v5.1.1.patch'
$PackageManifestPath = Join-Path $PSScriptRoot 'package-manifest.json'
$AddonPayload = Join-Path $PSScriptRoot 'payload\addons\PilotBotsCompat'
$NativePayload = Join-Path $PSScriptRoot 'payload\native\r1delta.dll'
$OutputRoot = Join-Path $BuildRoot 'output'
$VersionHeader = Join-Path $R1DeltaSourceRoot 'src\public\r1dversion.h'
$ExpectedAddonHash = 'c53c17589c39b91a2ac149b5e30b0ea1d1f6d323dd0d88bde438a8084db74f5b'

function Get-TreeSha256([string]$Path) {
	$base = (Resolve-Path -LiteralPath $Path).Path.TrimEnd('\')
	$rows = foreach ($file in Get-ChildItem -LiteralPath $base -File -Recurse) {
		$relative = $file.FullName.Substring($base.Length + 1).Replace('\', '/')
		$hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
		[pscustomobject]@{ SortKey = $relative.ToLowerInvariant(); Line = "$relative $hash" }
	}
	$serialized = [string]::Join([string][char]10, @($rows | Sort-Object SortKey | ForEach-Object Line))
	$sha = [System.Security.Cryptography.SHA256]::Create()
	try {
		$bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($serialized))
		return ([System.BitConverter]::ToString($bytes).Replace('-', '')).ToLowerInvariant()
	}
	finally { $sha.Dispose() }
}

$R1DeltaSourceRoot = (Resolve-Path -LiteralPath $R1DeltaSourceRoot).Path.TrimEnd('\')
if (-not (Test-Path -LiteralPath $PatchPath -PathType Leaf) -or
	-not (Test-Path -LiteralPath $PackageManifestPath -PathType Leaf) -or
	-not (Test-Path -LiteralPath $AddonPayload -PathType Container)) {
	throw 'The compatibility patch, package manifest, or add-on source is missing.'
}
if ((Get-TreeSha256 $AddonPayload) -ne $ExpectedAddonHash) {
	throw 'The packaged PilotBotsCompat source tree does not match its recorded hash.'
}

$currentCommit = (& git -C $R1DeltaSourceRoot rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $currentCommit -ne $BaseCommit) {
	throw "R1Delta source must be checked out at $BaseCommit; found '$currentCommit'."
}
$dirty = @(& git -C $R1DeltaSourceRoot status --porcelain --untracked-files=no)
if ($LASTEXITCODE -ne 0 -or $dirty.Count -gt 0) {
	throw 'The R1Delta source worktree must be clean before applying the compatibility patch.'
}
& git -C $R1DeltaSourceRoot apply --check $PatchPath
if ($LASTEXITCODE -ne 0) { throw 'The compatibility patch does not apply cleanly to the pinned R1Delta source.' }
& git -C $R1DeltaSourceRoot apply $PatchPath
if ($LASTEXITCODE -ne 0) { throw 'Applying the compatibility patch failed.' }

if (-not $VisualStudioRoot) {
	$vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio\Installer\vswhere.exe'
	if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
		$VisualStudioRoot = (& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1)
	}
}
if (-not $VisualStudioRoot) {
	throw 'Visual Studio 2022 Build Tools with MSVC v143 was not detected. Pass -VisualStudioRoot if installed outside its default path.'
}
$VsDevCmd = Join-Path $VisualStudioRoot 'Common7\Tools\VsDevCmd.bat'
$CMake = Join-Path $VisualStudioRoot 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$Ninja = Join-Path $VisualStudioRoot 'Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja\ninja.exe'
if (-not (Test-Path -LiteralPath $VsDevCmd -PathType Leaf)) { throw "VsDevCmd.bat is missing under '$VisualStudioRoot'." }
if (-not (Test-Path -LiteralPath $CMake -PathType Leaf)) { throw 'Visual Studio CMake tools are missing.' }
if (-not (Test-Path -LiteralPath $Ninja -PathType Leaf)) { throw 'Visual Studio Ninja is missing.' }

$envDump = & $env:ComSpec /d /s /c ('call "' + $VsDevCmd + '" -no_logo -arch=x64 -host_arch=x64 >nul && set')
if ($LASTEXITCODE -ne 0) { throw 'VsDevCmd.bat could not initialize the x64 compiler environment.' }
foreach ($line in $envDump) {
	if ($line -match '^([^=]+)=(.*)$') {
		[System.Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
	}
}
if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) { throw 'MSVC cl.exe was not added to the x64 build environment.' }

New-Item -ItemType Directory -Path $BuildRoot,$OutputRoot,(Split-Path -Parent $NativePayload) -Force | Out-Null
$LogPath = Join-Path $BuildRoot 'build.log'
Start-Transcript -Path $LogPath -Append | Out-Null
$originalVersionHeader = [System.IO.File]::ReadAllText($VersionHeader)
try {
	if ($originalVersionHeader -notmatch '(?m)^#define R1D_VERSION "[^"]*"' -or
		$originalVersionHeader -notmatch '(?m)^#define R1D_DISPLAY_VERSION "[^"]*"' -or
		$originalVersionHeader -notmatch '(?m)^#define R1D_COMMIT "[^"]*"') {
		throw "R1Delta version macros could not be found in $VersionHeader"
	}
	$stamped = [regex]::Replace($originalVersionHeader, '(?m)^#define R1D_VERSION "[^"]*"', ('#define R1D_VERSION "' + $ReleaseVersion + '"'))
	$stamped = [regex]::Replace($stamped, '(?m)^#define R1D_DISPLAY_VERSION "[^"]*"', ('#define R1D_DISPLAY_VERSION "' + $ReleaseVersion + '"'))
	$stamped = [regex]::Replace($stamped, '(?m)^#define R1D_COMMIT "[^"]*"', ('#define R1D_COMMIT "' + $ReleaseCommit + '"'))
	[System.IO.File]::WriteAllText($VersionHeader, $stamped, [System.Text.UTF8Encoding]::new($false))

	$cmakeArgs = @(
		'-S', $R1DeltaSourceRoot,
		'-B', $BuildRoot,
		'-G', 'Ninja',
		"-DCMAKE_MAKE_PROGRAM:FILEPATH=$Ninja",
		'-DCMAKE_BUILD_TYPE=Release',
		'-DCMAKE_C_COMPILER=cl',
		'-DCMAKE_CXX_COMPILER=cl',
		'-DCMAKE_LINKER=link.exe',
		'-DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded',
		"-DR1D_BINARY_DIR:PATH=$OutputRoot"
	)
	& $CMake @cmakeArgs
	if ($LASTEXITCODE -ne 0) { throw "CMake configure failed with exit code $LASTEXITCODE. See $LogPath" }

	& $CMake --build $BuildRoot --target r1delta --parallel 4
	if ($LASTEXITCODE -ne 0) { throw "R1Delta build failed with exit code $LASTEXITCODE. See $LogPath" }
}
finally {
	[System.IO.File]::WriteAllText($VersionHeader, $originalVersionHeader, [System.Text.UTF8Encoding]::new($false))
	Stop-Transcript | Out-Null
}

$BuiltDll = Join-Path $OutputRoot 'r1delta\bin_delta\r1delta.dll'
if (-not (Test-Path -LiteralPath $BuiltDll -PathType Leaf)) {
	throw "The r1delta target built without the expected output: $BuiltDll"
}
Copy-Item -LiteralPath $BuiltDll -Destination $NativePayload -Force
$nativeHash = (Get-FileHash -LiteralPath $NativePayload -Algorithm SHA256).Hash.ToUpperInvariant()
$packageManifest = Get-Content -LiteralPath $PackageManifestPath -Raw | ConvertFrom-Json
$packageManifest.nativeDllSha256 = $nativeHash
$packageManifest.status = 'built-not-runtime-validated'
$packageManifest.compiledAtUtc = [DateTime]::UtcNow.ToString('o')
$packageManifest.compiler = 'MSVC v143 x64; Release; C++20'
$tempManifest = Join-Path $PSScriptRoot ('package-manifest.' + [guid]::NewGuid().ToString('N') + '.tmp')
[System.IO.File]::WriteAllText($tempManifest, ($packageManifest | ConvertTo-Json -Depth 8), [System.Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath $tempManifest -Destination $PackageManifestPath -Force
Write-Output "Build complete. Native SHA-256: $nativeHash"
Write-Output "Build log: $LogPath"
