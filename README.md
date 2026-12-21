# Pilot Bots for R1Delta — 11-bot fork

This minimally modified fork of [the official Pilot Bots mod by lcvb1997](https://github.com/lcvb1997/R1Delta-PilotBots-Mod) raises the private-match maximum to 11 bots. In a standard 12-player match, one human and 11 bots can fill balanced 6v6 teams. The installer recognizes R1Delta 5.1.3.

## Upstream

Based on [Pilot Bots 3.0.1](https://github.com/lcvb1997/R1Delta-PilotBots-Mod/releases/tag/v3.0.1), commit [c4c2961f07d5febc86ee5d72d159452cb472bec0](https://github.com/lcvb1997/R1Delta-PilotBots-Mod/commit/c4c2961f07d5febc86ee5d72d159452cb472bec0). Upstream supplies the native module, scripts, resources and installer. See the [upstream project](https://github.com/lcvb1997/R1Delta-PilotBots-Mod) for its changelog and contributors. Upstream also credits Aphelion for Frontier Overhaul compatibility. The project remains GPL-3.0 under the included LICENSE.md. MinHook retains its [BSD-2-Clause license](native/thirdparty/minhook/LICENSE.txt).

## Install

1. Close Titanfall and the R1Delta launcher. Uninstall any existing Pilot Bots installation using its own uninstaller first.
2. Download the installer from [this fork's releases](https://github.com/schnippshly-sudo/R1Delta-PilotBots-Mod/releases).
3. Run it and select the R1Delta 5.1.3 client. The default is `%LOCALAPPDATA%\R1Delta\current`.
4. Host a private match and select the bot count in match settings. The default remains 10. Selecting 11 permits the last slot to fill; joining humans still replace bots as slots become available.

The installer warns for other or unrecognized client versions. It backs up the files it changes and registers its own uninstaller. Run it again after an R1Delta update. The bundled Frontier Overhaul/AllStar compatibility data was built for 5.1.2 and remains version-gated. Its compatibility addons are skipped on 5.1.3 when applicable.

## Differences from upstream

- The menu, server setting validation and bot manager accept 11. The private-match maximum releases the reserved human slot while continuing to honor the playlist's player limit and connecting humans.
- The matching AllStar menu copy exposes the same count. Native bot behavior and the existing team-balancing logic remain unchanged.
- The installer targets 5.1.3 and uses a separate installation identity. The bundled 5.1.2 compatibility data retains its original version check.

## Build

Run `build.bat` from Windows with Visual Studio C++ desktop tools and Inno Setup 6 installed. Outputs are in `release`. The release workflow builds the same source and publishes the installer when the version files change.

## Validation

The owner reported upstream 3.0.1 gameplay working on R1Delta 5.1.3. Live logs for this fork showed 11 bots joining Fracture Capture Point and balanced teams with one human. See [RELEASE_NOTES.md](RELEASE_NOTES.md) for the validation details and remaining limits.
