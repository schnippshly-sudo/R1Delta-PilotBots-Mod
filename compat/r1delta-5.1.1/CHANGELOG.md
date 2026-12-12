# Pilot Bots 2.1.7 for R1Delta 5.1.1

- Updated the original Pilot Bots 2.1.7 native integration and add-on scripts for the R1Delta 5.1.1 client. Original gameplay behavior and settings are retained.
- Added a standalone PowerShell installer package with version checks, stock DLL backup, repair, and an uninstaller that restores the original DLL and removes only the managed add-on.
- Removed temporary native debug counters, rebuilt the clean DLL, and revalidated it in one listen-hosted Angel City Attrition match with 10 bots and Normal lethality. Verification observed bot spawning, navigation, combat, deaths, respawns, and live match timer and score updates.
- Documented one observed melee target-mode script exception; the match continued, and its gameplay effect was not isolated.

Only that map, mode, configuration, and client version are claimed as runtime verified. Other maps and modes, dedicated servers, campaign transitions, Frontier Overhaul combinations, long-duration stability, and later R1Delta versions remain unverified.
