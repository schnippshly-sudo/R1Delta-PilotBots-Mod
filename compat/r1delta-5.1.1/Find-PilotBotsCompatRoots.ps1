Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Add-PBPath([System.Collections.Generic.List[string]]$List, [string]$Path) {
	if ([string]::IsNullOrWhiteSpace($Path)) { return }
	try { $full = [System.IO.Path]::GetFullPath($Path.Trim('"')) } catch { return }
	foreach ($existing in $List) {
		if ($existing.Equals($full, [System.StringComparison]::OrdinalIgnoreCase)) { return }
	}
	$List.Add($full)
}

function Get-PBPropertyValue([object]$Object, [string]$Name) {
	if (-not $Object) { return $null }
	$property = $Object.PSObject.Properties[$Name]
	if ($property) { return $property.Value }
	return $null
}

function Get-PBClientCandidates {
	$roots = [System.Collections.Generic.List[string]]::new()
	if ($env:LOCALAPPDATA) {
		$base = Join-Path $env:LOCALAPPDATA 'R1Delta'
		Add-PBPath $roots $base
		Add-PBPath $roots (Join-Path $base 'current')
		if (Test-Path -LiteralPath $base -PathType Container) {
			foreach ($dir in Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue) {
				Add-PBPath $roots $dir.FullName
				Add-PBPath $roots (Join-Path $dir.FullName 'current')
				foreach ($nested in Get-ChildItem -LiteralPath $dir.FullName -Directory -ErrorAction SilentlyContinue) {
					if ($nested.Name -like 'app-*' -or $nested.Name -eq 'current') { Add-PBPath $roots $nested.FullName }
				}
			}
		}
	}

	$uninstallKeys = @(
		'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
		'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
		'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
	)
	foreach ($key in $uninstallKeys) {
		foreach ($entry in Get-ChildItem -LiteralPath $key -ErrorAction SilentlyContinue) {
			$props = Get-ItemProperty -LiteralPath $entry.PSPath -ErrorAction SilentlyContinue
			if ((Get-PBPropertyValue $props 'DisplayName') -match 'R1Delta') {
				Add-PBPath $roots (Get-PBPropertyValue $props 'InstallLocation')
				$displayIcon = Get-PBPropertyValue $props 'DisplayIcon'
				if ($displayIcon -match '^\s*"?(.+?\.exe)"?(?:,.*)?$') {
					Add-PBPath $roots (Split-Path -Parent $Matches[1])
				}
			}
		}
	}

	$clients = [System.Collections.Generic.List[string]]::new()
	foreach ($root in $roots) {
		if (Test-Path -LiteralPath (Join-Path $root 'sq.version') -PathType Leaf) {
			Add-PBPath $clients $root
		}
		$current = Join-Path $root 'current'
		if (Test-Path -LiteralPath (Join-Path $current 'sq.version') -PathType Leaf) {
			Add-PBPath $clients $current
		}
	}
	return @($clients)
}

function Get-PBGameContentCandidates([string]$ExpectedExeSha256) {
	$roots = [System.Collections.Generic.List[string]]::new()
	$programFiles = [Environment]::GetFolderPath('ProgramFiles')
	$programFilesX86 = [Environment]::GetFolderPath('ProgramFilesX86')
	$known = @(
		'C:\Games\Titanfall',
		'C:\Program Files\Titanfall',
		'C:\Program Files (x86)\Titanfall',
		'C:\Program Files\EA Games\Titanfall',
		'C:\Program Files (x86)\EA Games\Titanfall',
		'C:\Program Files (x86)\Origin Games\Titanfall',
		'C:\Program Files (x86)\Steam\steamapps\common\Titanfall',
		'C:\Program Files\Steam\steamapps\common\Titanfall'
	)
	if ($programFiles) {
		$known += (Join-Path $programFiles 'EA Games\Titanfall')
		$known += (Join-Path $programFiles 'Titanfall')
		$known += (Join-Path $programFiles 'Steam\steamapps\common\Titanfall')
	}
	if ($programFilesX86) {
		$known += (Join-Path $programFilesX86 'EA Games\Titanfall')
		$known += (Join-Path $programFilesX86 'Origin Games\Titanfall')
		$known += (Join-Path $programFilesX86 'Steam\steamapps\common\Titanfall')
	}
	if ($env:LOCALAPPDATA) {
		$known += (Join-Path $env:LOCALAPPDATA 'R1Delta\content')
		$known += (Join-Path $env:LOCALAPPDATA 'R1Delta\Titanfall')
	}
	foreach ($path in $known) { Add-PBPath $roots $path }

	$steamRoots = [System.Collections.Generic.List[string]]::new()
	foreach ($path in @(
		'HKCU:\Software\Valve\Steam',
		'HKLM:\Software\WOW6432Node\Valve\Steam',
		'HKLM:\Software\Valve\Steam'
	)) {
		$props = Get-ItemProperty -LiteralPath $path -ErrorAction SilentlyContinue
		if ($props) {
			Add-PBPath $steamRoots (Get-PBPropertyValue $props 'SteamPath')
			Add-PBPath $steamRoots (Get-PBPropertyValue $props 'InstallPath')
		}
	}
	if ($programFilesX86) { Add-PBPath $steamRoots (Join-Path $programFilesX86 'Steam') }
	if ($programFiles) { Add-PBPath $steamRoots (Join-Path $programFiles 'Steam') }
	foreach ($steam in $steamRoots) {
		$vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
		if (Test-Path -LiteralPath $vdf -PathType Leaf) {
			$text = Get-Content -LiteralPath $vdf -Raw
			foreach ($match in [regex]::Matches($text, '"path"\s+"([^"]+)"')) {
				$library = $match.Groups[1].Value.Replace('\\', '\')
				Add-PBPath $roots (Join-Path $library 'steamapps\common\Titanfall')
			}
		}
		Add-PBPath $roots (Join-Path $steam 'steamapps\common\Titanfall')
	}

	$eaKeys = @(
		'HKLM:\SOFTWARE\WOW6432Node\EA Games\Titanfall',
		'HKLM:\SOFTWARE\EA Games\Titanfall',
		'HKLM:\SOFTWARE\WOW6432Node\Origin Games\Titanfall'
	)
	foreach ($key in $eaKeys) {
		$props = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
		if ($props) {
			Add-PBPath $roots (Get-PBPropertyValue $props 'Install Dir')
			Add-PBPath $roots (Get-PBPropertyValue $props 'InstallDir')
		}
	}

	$games = [System.Collections.Generic.List[string]]::new()
	foreach ($root in $roots) {
		$exe = Join-Path $root 'Titanfall.exe'
		$gameInfo = Join-Path $root 'r1\GameInfo.txt'
		if (-not (Test-Path -LiteralPath $exe -PathType Leaf) -or
			-not (Test-Path -LiteralPath $gameInfo -PathType Leaf)) { continue }
		if ($ExpectedExeSha256) {
			try {
				if ((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash -ne $ExpectedExeSha256.ToUpperInvariant()) { continue }
			} catch { continue }
		}
		Add-PBPath $games $root
	}
	return @($games)
}

function Select-PBInstallPath([string[]]$Candidates, [string]$Description, [string]$ParameterName) {
	$unique = [System.Collections.Generic.List[string]]::new()
	foreach ($candidate in $Candidates) { Add-PBPath $unique $candidate }
	if ($unique.Count -eq 1) { return $unique[0] }
	if ($unique.Count -eq 0) {
		throw "No $Description was detected. Pass -$ParameterName with its full path."
	}
	Write-Host "Detected $Description candidates:"
	for ($i = 0; $i -lt $unique.Count; $i++) {
		Write-Host ("  [{0}] {1}" -f ($i + 1), $unique[$i])
	}
	while ($true) {
		$choice = Read-Host "Choose a number, or press Enter to cancel"
		if ([string]::IsNullOrWhiteSpace($choice)) { throw "Selection cancelled. Pass -$ParameterName with the desired path." }
		$n = 0
		if ([int]::TryParse($choice, [ref]$n) -and $n -ge 1 -and $n -le $unique.Count) {
			return $unique[$n - 1]
		}
		Write-Host "Enter a number from 1 to $($unique.Count)."
	}
}
