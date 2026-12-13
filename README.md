# Pilot Bots for R1Delta — Updated Compatibility Fork

**Compatibility:** R1Delta client **v5.1.1** · Titanfall 1 · Windows x64 · listen-hosted private matches · up to **11 bots**

This independently maintained fork ports the original Pilot Bots mod to the newer R1Delta architecture and provides an updated installer. The original bot AI and gameplay were created by **lcvb1997**; this fork does not claim authorship of that work. See the [upstream project](https://github.com/lcvb1997/R1Delta-PilotBots-Mod) and its preserved [original README and changelog](docs/upstream-pilotbots-2.1.7-README.md).

## Download and install

Get the standalone installer archive from [this fork's Releases](https://github.com/schnippshly-sudo/R1Delta-PilotBots-Mod/releases/latest). It includes the prebuilt native module, scripts, resources, installer, repair support, uninstaller, and license notices. It does not include Titanfall game files or require a compiler.

1. Extract the release ZIP and close R1Delta.
2. Double-click `Install-PilotBotsCompat.cmd`. It detects common client/content folders, verifies the supported v5.1.1 version and binary hashes, and backs up the original R1Delta DLL.
3. Launch R1Delta. If needed, enable PilotBotsCompat in the Mods screen. In a private match, set bot count and lethality under Match Settings.

For repair, run `Install-PilotBotsCompat.cmd -Repair`. To uninstall, run `Uninstall-PilotBotsCompat.cmd`; it restores the backed-up DLL and removes only the managed add-on. See the [installer guide](compat/r1delta-5.1.1/README.md) for custom paths and details.

## What this fork changes

The port restores compatibility with R1Delta v5.1.1; it does not replace or claim the original AI implementation.

- The native integration registers Pilot Bots functions through the v5.1.1 server VM interfaces and callbacks.
- Bot creation uses the current R1Delta bot manager and fake-client/player-slot interfaces; bot commands use the current movement wrapper.
- The `PilotBotsCompat` add-on carries the original 2.1.7 bot scripts with the R1Delta-compatible server script entry points, settings, menus, and localization integration.
- The standalone PowerShell installer detects installations, checks supported version and file hashes, backs up the original DLL, supports repair, and uninstalls only managed files.
- A pinned R1Delta source patch and build procedure document how to reproduce the native module.

## Verified behavior and limits

**Runtime validation:** one isolated R1Delta v5.1.1 client hosted Angel City / Attrition with 10 bots at Normal lethality. The run showed native and script initialization, bot spawning, node-graph navigation, detours and jumps, targeting, combat, deaths, respawns, and advancing match time and score. The 11-bot setting was added later and is statically verified only; it has not been runtime-tested.

The mod's broader modes and AI behaviors come from the upstream Pilot Bots 2.1.7 project; they were not newly validated by this port. Other maps and modes, campaign transitions, dedicated servers, Frontier Overhaul combinations, long-duration stability, and R1Delta versions after v5.1.1 are unverified. The test log recorded one `PlayerMelee_ExecutionEndTarget()` exception while melee execution target mode was 0; bot activity continued, but its gameplay effect was not isolated.

The 11-bot setting uses the existing 12-player playlist limit for one human and eleven bots. Lower counts keep a slot available for another human; the game player limit is unchanged.

### Game-mode menu investigation

The installed R1Delta v5.1.1 `menu_mode_select.nut` matches official [CORE revision `a4b3b4d793e0b483356d9ccea1e50f923f4b49d5`](https://github.com/r1delta/CORE/commit/a4b3b4d793e0b483356d9ccea1e50f923f4b49d5) in content. PilotBotsCompat overrides the script to connect its match-setting controls; comparison shows the mode list is unchanged. No modes or variants are made inaccessible by the current override. The retained entries are campaign carousel and playlists; Attrition/Fireteam; Capture Point; CTF/CTT; Co-op; SCV; Survival/Survival Trios; TDM/TFFA variants; MFD variants; LTS/WLTS; TDM/PS/LF; and FFA/GG/BCE/WFFA. Retain the menu override based on the matching CORE file while it supplies Pilot Bots settings; do not substitute the older upstream menu.

## Compatibility changelog

- **R1Delta v5.1.1 compatibility release:** updated native VM integration, bot-manager/player creation and movement interfaces; added compatible server scripts, match settings and menu integration; supplied a standalone install/repair/uninstall package; removed temporary native diagnostics from the release build.
- **2.1.8 compatibility update:** raises the private-match bot limit to 11 and lets the explicit 11-bot setting use all 12 existing player slots. No new modes or bot behaviors are added. The new setting is not runtime-tested.
- No new bot behaviors or balance changes are claimed in this port.

## Upstream Changelog

The original Pilot Bots 2.1.7 and earlier changelog is preserved in the [upstream README](docs/upstream-pilotbots-2.1.7-README.md#changelog). Those entries describe the original project and are not claims of new work or validation by this fork.

## Build from source

End users can use the prebuilt module in the release archive. To reproduce it, use Visual Studio 2022 Build Tools with MSVC v143 x64, a Windows SDK, CMake, and Ninja; clone R1Delta with submodules, check out pinned commit `6f9d3ce78f0f9a4f21f191a739813306d487c397`, then run `Build-PilotBotsCompat.ps1 -R1DeltaSourceRoot <path>`. The script applies `patches/r1delta-v5.1.1.patch` and builds the native module. Full steps and hashes are in [compat/r1delta-5.1.1](compat/r1delta-5.1.1/README.md).

## Attribution and license

Original Pilot Bots implementation: **lcvb1997**, distributed under GPL-3.0; see [LICENSE.md](LICENSE.md). This fork's R1Delta compatibility changes are a separate contribution. R1Delta and third-party license notices are included under `compat/r1delta-5.1.1/licenses/`.
