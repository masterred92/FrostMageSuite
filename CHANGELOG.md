# Changelog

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
