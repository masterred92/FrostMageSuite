# Changelog

## 1.1.1
- Supports WoW: Forever 1.60.1 and 1.60.2.

## 1.1.0
- Raid and leveling HUD with Auto / Raid / Leveling mode (`/frost mode`, and Auto / Raid / Leveling on the `/frost` panel). Auto uses Raid in a raid or party and Leveling while solo.
- Raid: cooldown strip for Cold Snap, Icy Veins, Ice Block, Evocation, Counterspell and Mana Gem count, filtered to spells this Mage knows. Cold Snap clears the Frost cooldowns it resets.
- Raid: out-of-combat reminder when Arcane Intellect / Brilliance, armor, or a conjured Mana Gem is missing. Hidden in combat. Unreadable auras stay quiet.
- Leveling: freeze and kite cues (FROZEN, Frost Nova, Cone of Cold, Ice Barrier) and an out-of-combat water count with a low-mana drink reminder.
- Cone of Plenty shows Winter's Chill remaining duration when the client lets the addon read it.
- SavedVariables schema 2: existing 1.0.x switches, box settings and dock positions are kept; `mode` and `hud` are added with defaults.
- `/frost status` and `/frost debug` include the current mode and HUD state. `/frost reset` also restores Auto and the HUD defaults.

## 1.0.2
- FrostSuite library r7: on WoW: Forever, where the client reports no realm name, the "Hide until I learn" choice is now saved per character name. Choices saved before Nov 19 are asked once more, and characters with the same name on different realms share the choice.
- KennyShared 2.0.1: settings load safely after going back to an older version of the addon; saved data from a newer version no longer causes a Lua error on login.

## 1.0.1

- Repair bundled Frost Mage box state and keep auction advice scoped to a current trusted price.

## 1.0.0 (Nov 27, 2026)

First release: the seven Frost Suite boxes in one addon.

- Hold the Weather, Eight Second Argument, Cone of Plenty, Barrier Reef, Shatter Happens, Water Bill and Scroll Call, each
  with the same logic, look and `/frost <word>` commands as its standalone 1.0.1 addon. All seven are on by default.
- `/frost status`, `/frost on <box>`, `/frost off <box>` (a box's name, its `/frost` word or its initials; `all` for every
  box), `/frost reset` (every box on, settings and dock position back to default) and `/frost reset position`.
- Standalone coexistence: while a box's standalone addon is loaded, the suite's copy of that box pauses itself. It registers
  no events, starts no timers, builds no box and plays no sound, and the standalone keeps its own box and SavedVariables.
  `/frost status` says `Paused - standalone loaded`. The suite lists the seven standalones as optional dependencies, so they
  load first; one that loads later (load on demand) pauses its box at once.
- One saved-variables table, `FrostMageSuiteDB`: the on/off switches in `modules` and each box's settings in `config`.
  It never reads or writes a standalone addon's SavedVariables.
- Combat-safe: turning a box on during a fight waits until the fight ends; turning one off is immediate.
- A module registry for the `/frost` panel (`FrostMageSuite.ListModules`, `SetEnabled`, `GetModuleStatus`, ...).
- The `/frost` panel: a checkbox per box with its icon, a one-line description and an `Active` / `Off` /
  `Paused - standalone loaded` pill, plus `All On`, `All Off` and `Reset Positions`. Click a row to switch its box. Escape
  closes it. In combat its controls grey out and the subtitle says changes apply after the fight; it never moves or resizes
  mid-fight. Blizzard fonts, textures and sounds only.
- The suite's own Frost Mage crest icon in the addon list (`Media/icon.tga`).
- FrostSuite-1.0 r6 and KennyShared 2.0.0, unchanged copies of the shared libraries.
