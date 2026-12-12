# Pilot Bots 2.1.7 for R1Delta 5.1.1

This fork keeps the original Pilot Bots 2.1.7 work by lcvb1997 and adds a compatibility port for the R1Delta 5.1.1 client. The compatibility work is maintained separately under compat/r1delta-5.1.1; the upstream commit history and license are preserved.

## Install and remove

Download the release archive and follow the [R1Delta 5.1.1 instructions](compat/r1delta-5.1.1/README.md). The package contains the prebuilt native module, add-on scripts and resources, installer, repair path, uninstaller, and license notices. It does not include Titanfall game files.

The installer detects common R1Delta and Titanfall locations, prompts when it finds more than one, and accepts explicit paths for nonstandard installations. It verifies the R1Delta 5.1.1 version and recorded binary hashes before writing. It backs up the original SDK DLL and refuses to overwrite a modified PilotBotsCompat add-on.

## Compatibility and runtime validation

Supported baseline: Windows x64, R1Delta client 5.1.1, Titanfall 1 content. Runtime validation was performed on Angel City in Attrition with 10 Pilot Bots at Normal lethality. The clean release DLL matches the tested DLL hash recorded in the package manifest.

Validation observed server VM and native/script initialization, fake-client bot spawning, node-graph navigation and detours, rooftop jumps, targeting, combat, deaths, respawns, and advancing match time and score. This is a listen-hosted private match. One server script exception was logged when `PlayerMelee_ExecutionEndTarget()` ran while melee execution target mode was 0; the match and bot activity continued, but its effect was not isolated. Other maps, modes, campaign transitions, Frontier Overhaul combinations, dedicated servers, and later R1Delta versions are not claimed as validated.

## Compatibility changes

The native patch registers the 2.1.7 Pilot Bots functions through the R1Delta 5.1.1 server VM interfaces, creates fake player clients through the current bot manager, and applies bot commands through the current movement wrapper. The separate PilotBotsCompat add-on contains the 2.1.7 bot scripts and the matching R1Delta 5.1.1 menu and script integrations.

The original Pilot Bots implementation and history remain in this repository; the original 2.1.7 README is preserved at [docs/upstream-pilotbots-2.1.7-README.md](docs/upstream-pilotbots-2.1.7-README.md). The native compatibility patch, source build procedure, add-on payload, installer, and [release changelog](compat/r1delta-5.1.1/CHANGELOG.md) are in compat/r1delta-5.1.1.

## License and attribution

Pilot Bots is distributed under GPL-3.0; see LICENSE.md. The compatibility port is marked as a separate contribution. R1Delta source and third-party notices are included in compat/r1delta-5.1.1/licenses/r1delta. See the original [Pilot Bots project](https://github.com/lcvb1997/R1Delta-PilotBots-Mod) for its upstream history and credits.
