# Frost Mage Suite

[![MasterRed](https://img.shields.io/badge/MasterRed-Play%20smarter%20%7C%20Know%20more-DB353A?labelColor=141416)](https://github.com/masterred92) ![WoW: Forever](https://img.shields.io/badge/WoW%3A%20Forever-Interface%2016001-C8A165?labelColor=141416) ![Independent developer](https://img.shields.io/badge/Independent-Developer-E7E7EA?labelColor=141416)

**Seven Frost Mage utilities. One configurable dock.**

[Download on CurseForge](https://www.curseforge.com/wow/addons/frost-mage-suite) · [Explore MasterRed addons](https://github.com/masterred92)

## Quick start

1. Install the WoW: Forever version from CurseForge.
2. Enable the addon at character selection and enter the game on the appropriate class.
3. Type `/frost` to open the configuration panel and select your modules.

## Overview

All seven Frost Suite boxes for Frost Mages in one addon, for **WoW: Forever** (Interface 16001). Version 1.0.0.

| Box | `/frost` word | What it does |
| --- | --- | --- |
| Hold the Weather | `weather` | Warns before Blizzard breaks your Frost Nova. |
| Eight Second Argument | `lance` | Shows Ice Lance or Fire Blast on the 8s cooldown. |
| Cone of Plenty | `cone` | Counts Winter's Chill stacks for Cone of Cold. |
| Barrier Reef | `reef` | Tracks Ice Barrier's +15% / +20% Frost buff. |
| Shatter Happens | `shatter` | Tracks Fingers of Frost procs and Ice Lance share. |
| Water Bill | `water` | Lists, drinks, or vendors your conjured water. |
| Scroll Call | `scroll` | Logs gold earned from Comprehension scrolls. |

Each box is the same box as its standalone addon (same logic, same look, same `/frost <word>` commands, same honest
"can't see that here" answers when the game hides a value). All seven are on by default and share one dock: one column,
one padlock, one glow at a time, one sound at most every 4 seconds. Water Bill and Scroll Call step aside in combat.
Low-level Mages see one calm line per box until they learn what it needs.

## Commands

The suite uses the Frost Suite's shared `/frost` command and registers no other slash command.

- `/frost` (or `/frostsuite`): opens or closes the Frost Mage Suite panel. One row per box with a checkbox, its icon,
  its name, one line about what it does and a pill: `Active`, `Off` or `Paused - standalone loaded`. Click a checkbox, or
  anywhere on the row, to turn that box on or off. `All On`, `All Off` and `Reset Positions` sit at the bottom. Escape closes
  it. In combat the checkboxes and buttons grey out until the fight ends (nothing on the panel moves or resizes mid-fight).
- `/frost status`: every box and whether it is `Active`, `Off` or `Paused - standalone loaded`
- `/frost on <box>` / `/frost off <box>`: `<box>` is the box's name, its `/frost` word or its initials, in any case
  (`cone`, `Cone of Plenty`, `cop`); `all` switches every box that isn't paused
- `/frost reset`: every box on, every box setting back to default, the dock back to its default spot
- `/frost reset position`: only the dock
- `/frost lock | unlock | scale 0.8-1.4 | debug`: the shared dock
- `/frost <word> ...`: each box's own commands, e.g. `/frost cone at 3`, `/frost weather test`, `/frost shatter meter`

Turning a box on during a fight waits until the fight ends. Turning one off is immediate.

## With the standalone addons

You can keep any of the standalone addons (Cone of Plenty, Hold the Weather, Shatter Happens, Eight Second Argument,
Barrier Reef, Water Bill, Scroll Call). While one is loaded, the suite's copy of that box pauses itself: it registers no
events, starts no timers, builds no box and plays no sound, so nothing shows twice. The standalone keeps its own box, its
own settings and its own SavedVariables. To use the suite's copy instead, turn the standalone off at the character screen.

## Saved settings

One table, `FrostMageSuiteDB`: `modules[box] = true/false` (the switches) and `config[box]` (each box's settings, the
dock position and "Hide until I learn"). Nothing here reads or writes a standalone addon's SavedVariables.

## For the panel (FrostMageSuite API)

`FrostMageSuite.ListModules()` returns the seven boxes in dock order, each `{ id, order, name, desc, cmd, alias, icon,
status, statusText, enabled, running, pausedByStandalone, standaloneAddon, pending }`. `status` is `"enabled"`,
`"disabled"` or `"paused_standalone"`. Also: `SetEnabled(id, on)`, `SetAllEnabled(on)`, `IsEnabled(id)`,
`IsPausedByStandalone(id)`, `GetModuleStatus(id)`, `CountActive()`, `ResetPositions()`, `Reset()`,
`RegisterPanelHandler(fn)`, `OpenPanel()`, `RegisterCallback(fn(id, status))`, `UnregisterCallback(fn)`, `InCombat()`.

## Checks

`tests/run.sh <wow-ui-source>`, `tools/verify_unit_events.py <wow-ui-source>`, `tools/check_lib.sh <wow-forever-addons>`,
`tools/check_suite_lib.sh <frost-suite-lib folder>`, `tools/verify_media.sh`. The tests include every standalone box's own
behaviour tests, run against the suite's copy of that box, plus the suite's core, coexistence and dock tests.

MIT licence. Uses the game's own sounds and textures only. It never casts, targets, moves or lists anything for you.

## More from MasterRed

- [Hold the Weather](https://github.com/masterred92/HoldTheWeather)
- [Eight Second Argument](https://github.com/masterred92/EightSecondArgument)
- [Cone of Plenty](https://github.com/masterred92/ConeOfPlenty)
- [Barrier Reef](https://github.com/masterred92/BarrierReef)
- [Shatter Happens](https://github.com/masterred92/ShatterHappens)
- [Water Bill](https://github.com/masterred92/WaterBill)
- [Scroll Call](https://github.com/masterred92/ScrollCall)
- [Heat Check](https://github.com/masterred92/HeatCheck)
- [Complete addon collection](https://github.com/masterred92)

Independent project; not affiliated with Blizzard Entertainment.
