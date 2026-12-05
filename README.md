# OofGotEm

A WoW addon that plays the Roblox "oof" when you land a killing blow or die.
Works on retail (Midnight) and WoW Forever.

## Install

Clone or copy this repository into `World of Warcraft\_retail_\Interface\AddOns\`
(or `World of Warcraft\_forever_\Interface\AddOns\` for WoW Forever) so the folder
is named **`OofGotEm`**. The folder name has to match
`OofGotEm.toc`, or WoW won't load the addon.

## Options

Open **Options → AddOns → OOF Kill**, or type `/oof`.

| Option | Default | What it does |
|---|---|---|
| Sound Channel | Master | Which volume slider the sound follows. |
| Play on party kills | On | Plays when you, your pet, or anyone in your party/raid lands a killing blow. |
| Play on my death | On | Plays when you die. |
| Play on group member deaths | Off | Plays when a party/raid member dies. |

Slash commands: `/oof` opens the options, `/oof test` or `/ooftest` plays the
sound, and `/oof debug` prints each event that plays the sound.

## How it works in Midnight (12.x) and Forever

Patch 12.0 took the combat log away from addons, and WoW Forever has the same
restrictions, so the addon now listens to the
`PARTY_KILL`, `UNIT_DIED` and `PLAYER_DEAD` events instead. `PARTY_KILL` hides
who landed the killing blow, so the addon can't tell your kills from your
group's. It plays the sound for every party or raid kill.

## Development and releases

Work happens on the `dev` branch. Merging into `main` runs the **Draft release**
workflow, which reads `## Version:` from `OofGotEm.toc`, builds `OofGotEm-<version>.zip`,
and drafts a `v<version>` release with a changelog generated from the commits since
the last release. Publish the draft on GitHub when it's ready. If that version is
already published, the workflow skips it, so bump the TOC version for each release.
You can also run the workflow by hand from the Actions tab.
