# Named Locations

A mod for **FTL: Faster Than Light** with **[Multiverse](https://ftlmultiverse.boards.net/)**
that gives every beacon a name and adds a small navigation compass to the HUD.

![The compass](docs/img/compass-built-3x.png)

## Features

- **Beacon names.** The beacon you're at is named in an FTL-style window over
  the space view. Names come from word lists, and their second words suit the
  beacon: stars, asteroids, nebulae, pulsars, storms, stores, exits, and
  Multiverse's blue giants, gravastars and light nebulae.
- **Stable without saving.** Each beacon in a sector gets a different name, and
  the same beacon keeps its name across save and reload. Names are worked out
  from the sector's layout, so nothing goes into your save file except pinned
  quest beacons.
- **Compass.** A strip at the top right shows the beacons you can jump to, the
  minimum number of jumps to the exit, and where the rebel fleet is. Hover a
  dot to see that beacon's name. Hover the **?** for help.
- **Crew log.** "Check the crew log" in the storage menu lists who joined and
  who was lost, and how.
- **Settings.** Turn the name box or the compass off from the mod's icon in
  Multiverse's addon strip.

## Install

1. Download `NamedLocations.ftl` from the
   [latest release](https://github.com/flyingverdi/named-locations/releases/latest).
2. Add it in your mod manager (Slipstream or FTLMan). **Patch it after
   Multiverse.**

### Builds

| File | What it is |
|---|---|
| `NamedLocations.ftl` | The mod. If it ever hits an error, a red strip under the name box says what went wrong. Include that text in bug reports. |
| `NamedLocations-debug.ftl` | For development: on-screen readouts, layout test cards, logging, and names limited to one line. |

Install only one of them.

## Customising names

The word lists are plain text in [`names/`](names/). Edit them, then
[rebuild](docs/DEVELOPING.md#building). The game can't read loose text files,
so the lists are compiled into Lua at build time.

| File | Holds |
|---|---|
| `firstwords.txt` | Base names, one per line |
| `secondwords.txt` | General second words |
| `secondwords_<type>.txt` | Second words for one beacon type. An empty file falls back to the general list. |
| `special.txt` | `EVENT_NAME = Display Name` fixed names for specific events |
| `compass_help.txt` | The compass's **?** tooltip |
| `crew_joins.txt`, `crew_losses.txt` | Crew log wording |

## Compatibility

Requires Multiverse (and Hyperspace, which it ships with). Other mods that add
sectors work too. For events it doesn't know, the mod asks the game what the
beacon is: a store, a sun, an asteroid field, a nebula, an ion storm or a
pulsar. So those beacons still get fitting words.
Anything else gets a name from the general list.

## Development

See [docs/DEVELOPING.md](docs/DEVELOPING.md).

## License

[MIT](LICENSE) © flyingverdi. FTL is © Subset Games; Multiverse is the work of
its own team. Neither is included in this repository.
