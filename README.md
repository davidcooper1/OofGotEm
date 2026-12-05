# OofGotEm

A WoW addon that plays the Roblox "oof" when you land a killing blow or die.

## Install

Clone or copy this repository into `World of Warcraft\_retail_\Interface\AddOns\`
so the folder is named **`OofGotEm`**. The folder name has to match
`OofGotEm.toc`, or WoW won't load the addon.

## Options

Open **Options → AddOns → OOF Kill**, or type `/oof`.

| Option | Default | What it does |
|---|---|---|
| Sound Channel | Master | Which volume slider the sound follows. |
| Play on my kills | On | Plays when you or your pet land a killing blow. |
| Play on my death | On | Plays when you die. |
| Play when killer is hidden | On | Plays for any group kill when the game hides who landed it (see below). |
| Play on all group kills | Off | Plays for every party/raid killing blow. |
| Play on group member deaths | Off | Plays when a party/raid member dies. |

Slash commands: `/oof` opens the options, `/oof test` or `/ooftest` plays the
sound, and `/oof debug` prints how each kill was attributed.

## How it works in Midnight (12.x)

Patch 12.0 took the combat log away from addons, so the addon now listens to the
`PARTY_KILL`, `UNIT_DIED` and `PLAYER_DEAD` events instead. When restrictions are
active, these events can send their GUIDs as hidden "secret" values. The addon
looks up the killer with `UnitTokenFromGUID`, which still reports you, your pet
and your group members. If even that can't identify the killer, the
"Play when killer is hidden" option decides whether the sound plays.
