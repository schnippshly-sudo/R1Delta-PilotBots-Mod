# Pilot Bots 3.0.1 — R1Delta 5.1.3

Based on upstream [3.0.1](https://github.com/lcvb1997/R1Delta-PilotBots-Mod/commit/c4c2961f07d5febc86ee5d72d159452cb472bec0).

- Adds an explicit 11-bot private-match selection and permits the final slot to fill in standard 12-player modes.
- Recognizes R1Delta 5.1.3 in the installer. Other versions still trigger a warning.
- Keeps the existing 5.1.2 Frontier Overhaul/AllStar compatibility data version-gated.

The owner confirmed upstream 3.0.1 gameplay on 5.1.3. This fork's native module and installer built successfully. Installation and uninstall were checked against a 5.1.3 client copy, and the installer was also run against the live 5.1.3 client without a version warning. Nine source-level slot-count cases passed.

Live logs showed the module initializing and 11 bots joining Fracture Capture Point, with six on one team and five on the human's team. Bot activity was recorded. The owner reported responsive gameplay and a working second match. The logs did not independently confirm the second match's map or bot count. Angel City Attrition remains unverified in the captured logs.

Close the game and launcher, and uninstall any existing Pilot Bots installation before running this installer.
