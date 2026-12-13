# Changelog

## 1.0 — unreleased

First public release.

- Beacon names in an FTL-style box over the space view, with second words
  matched to the beacon's type (star, asteroid, nebula, pulsar, storm, store,
  exit, blue giant, gravastar, light nebula).
- Names are stable across save and reload, unique within a sector, and not
  stored in the save file.
- Fixed names for specific events via `names/special.txt` (pinned beacons).
- Compass: the beacons you can jump to (hover a dot for its name), minimum
  jumps to the exit, rebel fleet marks, and a **?** help tooltip.
- Crew log, under "Check the crew log." in the storage menu: who joined, who
  was lost, and how.
- Every beacon with a store icon on the map counts as a store, including
  Multiverse's nebula stores and hostile stores, whose store opens a choice
  or two in.
- Settings menu in Multiverse's addon strip to switch the name box and the
  compass on or off.
- Beacons from other mods' events are typed from what the game reports (a
  store, the beacon's sun, asteroid, nebula, ion storm or pulsar, or a nebula
  on the star map), so they get matching second words too.
- If the mod hits an error, a red strip under the name box says what went
  wrong for a few seconds.

The 1.0 release is the pre-release beta build, the most-tested one, except that
names are no longer limited to one line. That filter is now in the debug build
only.
