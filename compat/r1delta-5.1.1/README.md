# Pilot Bots 2.1.8 for R1Delta — v5.1.1 Compatibility Port

This independently maintained fork ports the original Pilot Bots 2.1.7 by lcvb1997 to R1Delta v5.1.1. The original bot AI is upstream work; the native runtime integration, script compatibility, and deployment tooling are this fork’s contribution. Download the release archive from [this fork’s Releases](https://github.com/schnippshly-sudo/R1Delta-PilotBots-Mod/releases/latest).

See [CHANGELOG.md](CHANGELOG.md) for this compatibility release's changes and the exact runtime validation scope.

## Supported installation

- Windows x64.
- R1Delta client version 5.1.1 with the exact baseline binaries listed in package-manifest.json.
- A Titanfall content root containing Titanfall.exe and r1/GameInfo.txt.
- A listen-hosted private match. The bot setting now ranges from 0 to 11; one human plus eleven bots can use the existing 12-player playlist capacity. The 11-bot selection has only been statically verified and has not been runtime-tested.

Extract the archive, then double-click `Install-PilotBotsCompat.cmd`. The installer searches common R1Delta and Titanfall locations. If more than one compatible client or game root is found, it lists the candidates and asks which to use. For a nonstandard location, run the PowerShell installer with both full paths:

    .\Install-PilotBotsCompat.ps1 -InstallRoot "D:\R1Delta\current" -GameContentRoot "E:\Games\Titanfall"

Close the R1Delta client before installing or repairing. The installer verifies the version, hashes, payload, and managed paths. It backs up the original r1delta.dll next to the client under PilotBotsCompatBackups\5.1.1 and records the selected paths. It installs only r1delta.dll and the PilotBotsCompat add-on directory; it does not replace Titanfall assets or other add-ons.

After installation, launch R1Delta and host a private match. R1Delta reconciles newly installed add-ons into its add-on list. If PilotBotsCompat is disabled, enable it in the Mods screen. Open Match Settings to set Pilot Bot Count and Lethality.

## Repair and uninstall

Repair verifies a complete installation. If one managed component is missing, it restores that component from this package. It refuses to overwrite a changed DLL or add-on:

    .\Install-PilotBotsCompat.cmd -Repair

Uninstall restores the exact backed-up R1Delta DLL and removes only PilotBotsCompat. Other add-ons and their files are preserved:

    .\Uninstall-PilotBotsCompat.cmd

The uninstaller locates the installation record automatically. If several R1Delta installs exist, pass `-InstallRoot` with the recorded current directory (or its parent) to select the intended install. It restores files only at the paths recorded during installation. Backups are retained after uninstall.

## Build from source

The prebuilt DLL is supplied in the release archive so users do not need a compiler. To reproduce the native integration, install Visual Studio 2022 Build Tools with MSVC v143 x64, a Windows SDK, CMake, and Ninja. Clone the pinned R1Delta source with its submodules, check out the exact source commit, and run the build script from a clean worktree. The script applies the compatibility patch and emits the native DLL into payload/native.

    git clone --recurse-submodules https://github.com/r1delta/r1delta.git r1delta-v5.1.1
    git -C r1delta-v5.1.1 checkout 6f9d3ce78f0f9a4f21f191a739813306d487c397
    .\Build-PilotBotsCompat.ps1 -R1DeltaSourceRoot .\r1delta-v5.1.1

The pinned R1Delta source commit, patch SHA-256, native DLL SHA-256, add-on tree hash, compiler, and tested runtime details are in package-manifest.json. The patch is patches/r1delta-v5.1.1.patch.

## Runtime validation and limits

The clean DLL was verified in one isolated R1Delta 5.1.1 client on Angel City / Attrition with 10 bots and Normal lethality. The run confirmed script/native initialization, fake-client spawning, navigation, jumps and detours, targeting, combat, deaths, respawns, and advancing match time and score.

Only that map/mode/configuration is claimed as runtime validated. The server log also recorded one `PlayerMelee_ExecutionEndTarget()` exception while melee execution target mode was 0; bot activity and the match continued, but the gameplay effect was not isolated. Other modes and maps, campaign mission transitions, Frontier Overhaul, dedicated servers, long-duration stability, and R1Delta versions after 5.1.1 remain unverified. Revalidate against a new R1Delta build before installing after an update.

## Source and license notices

Pilot Bots source commit: 58ae751c8211a8d7da2608740968cb61bac71dda.

R1Delta source commit: 6f9d3ce78f0f9a4f21f191a739813306d487c397. The modified R1Delta module is built from that source with the included patch. This package contains the required R1Delta/Source SDK license and third-party notices under `licenses/r1delta`. The release archive is provided free of charge and contains no Titanfall game assets or binaries. Pilot Bots is distributed under GPL-3.0; see `LICENSE.md` in this package.
