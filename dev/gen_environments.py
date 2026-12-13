#!/usr/bin/env python3
"""Generates NamedLocations/data/named_locations/environments.lua from MV's event XML.

FTL stores a beacon's vanilla environment on its event as a number, and which
number means what isn't documented (see ENV_BY_CODE in named_locations.lua).
The event XML says it in words, though -- `<environment type="nebula"/>` -- so
this bakes an event-name -> environment table at build time and the mod looks
the beacon's event up in it instead of decoding the number.

Only an event's own top-level <environment> counts. One inside a <choice>'s
nested event fires when that choice is taken, which is not what the beacon is
when you arrive.

Store beacons ride along in the same table under the key "store". They can't
use the same rule: STOREEVENT_ is not a reliable prefix (12 of 79) and most
<store> tags sit inside a <choice>, not on the event itself. What does hold is
MV's own category -- a sector description asks for N beacons from a STORELIST_*
slot, so anything reachable from one of those lists is a store beacon. Events
carrying a top-level <store> of their own are added too, for stores that turn
up outside a store slot. So are events that give their beacon a store icon on
the map (<beaconType id="map_icon_store_*"> or map_icon_hostilestore): MV's
nebula stores open their store a choice or two in, but the player sees a store
on the map before arriving, so that is what the beacon is (user, 2026-12-12,
hostile stores included). Store wins over environment when an event is both.

MV's own environments (blue giant, gravastar, light nebula) are not in here:
they carry no <environment> tag at all and the mod detects them off the event's
triggered events and name instead.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MV = ROOT / "MV" / "data"
OUT = ROOT / "NamedLocations" / "data" / "named_locations" / "environments.lua"

# XML type -> the key used by names/secondwords_<env>.txt. PDS (the anti-ship
# battery) and oxygen are left out by choice: they aren't a place, they're a
# thing shooting at you.
TYPES = {"sun": "star", "asteroid": "asteroid", "nebula": "nebula",
         "storm": "storm", "pulsar": "pulsar"}

EVENT_OPEN = re.compile(r'<event\b([^>]*)>')
EVENT_CLOSE = re.compile(r'</event>')
NAME_ATTR = re.compile(r'\bname\s*=\s*"([^"]+)"')
ENVIRONMENT = re.compile(r'<environment\b([^>]*)>')
TYPE_ATTR = re.compile(r'\btype\s*=\s*"([^"]+)"')


def top_level_events(text):
    """(event name, body) for every named event definition, bodies not nested."""
    out = []
    # Walk opens and closes together so nesting depth is always known.
    tokens = sorted(
        [(m.start(), "open", m) for m in EVENT_OPEN.finditer(text)]
        + [(m.start(), "close", m) for m in EVENT_CLOSE.finditer(text)])
    stack = []
    for pos, kind, m in tokens:
        if kind == "open":
            if m.group(0).endswith("/>"):
                continue                      # <event load="X"/>, no body
            name = NAME_ATTR.search(m.group(1))
            stack.append((name.group(1) if name else None, m.end()))
        elif stack:
            name, start = stack.pop()
            if name and not stack:            # ignore events nested in a choice
                out.append((name, text[start:pos]))
    return out


def strip_nested(body):
    """The event's own markup, with any nested <event>...</event> removed."""
    out, depth, last = [], 0, 0
    for m in re.finditer(r'<event\b[^>]*>|</event>', body):
        if m.group(0).startswith("</"):
            depth -= 1
            if depth == 0:
                last = m.end()
        else:
            if m.group(0).endswith("/>"):
                continue
            if depth == 0:
                out.append(body[last:m.start()])
            depth += 1
    out.append(body[last:])
    return "".join(out)


EVENT_LIST = re.compile(r'<eventList name="([^"]+)">(.*?)</eventList>', re.S)
LOAD_LIST = re.compile(r'<event name="([^"]+)">\s*<loadEventList[^>]*>(.*?)</loadEventList>', re.S)
LOAD_REF = re.compile(r'<event\b[^>]*\bload="([^"]+)"')
NAME_REF = re.compile(r'<event\b[^>]*\bname="([^"]+)"')
# The map icons MV gives store beacons: map_icon_store_<faction> and the
# hostile store's map_icon_hostilestore.
STORE_ICON = re.compile(r'<beaconType\b[^>]*\bid\s*=\s*"map_icon_(?:store(?:_\w+)?|hostilestore)"')


def store_events(texts):
    """Event names that make a beacon a store."""
    lists = {}
    for t in texts:
        for name, body in EVENT_LIST.finditer(t) and EVENT_LIST.findall(t):
            lists.setdefault(name, []).extend(LOAD_REF.findall(body))
        for name, body in LOAD_LIST.findall(t):
            lists.setdefault(name, []).extend(NAME_REF.findall(body))

    found, stack = set(), [k for k in lists if k.startswith("STORELIST_")]
    while stack:
        for ref in lists.get(stack.pop(), []):
            if ref not in found:
                found.add(ref)
                if ref in lists:
                    stack.append(ref)

    # Plus any event that opens a store on arrival rather than after a choice,
    # or that marks its beacon with a store icon on the map. Both are read off
    # the event's own markup only, never a choice's nested event.
    for t in texts:
        for name, body in top_level_events(t):
            own = strip_nested(body)
            if "<store" in own or STORE_ICON.search(own):
                found.add(name)
    return found


def scan(mv_dir=MV):
    found, conflicts = {}, []
    files = sorted(list(mv_dir.glob("*.xml")) + list(mv_dir.glob("*.xml.append")))
    if not files:
        raise SystemExit(f"gen_environments: no event XML under {mv_dir}")
    texts = [p.read_text(encoding="utf-8", errors="replace") for p in files]
    for text in texts:
        for name, body in top_level_events(text):
            for m in ENVIRONMENT.finditer(strip_nested(body)):
                t = TYPE_ATTR.search(m.group(1))
                env = TYPES.get(t.group(1)) if t else None
                if not env:
                    continue
                if found.get(name, env) != env:
                    conflicts.append(f"{name}: {found[name]} and {env}")
                found[name] = env

    # Store last, so it overrides an environment on the same event.
    for name in store_events(texts):
        found[name] = "store"
    return found, conflicts, len(files)


def render(found):
    lines = [
        "-- GENERATED by dev/gen_environments.py from MV's event XML -- do not edit.",
        "-- Maps a beacon's event name to its vanilla environment. Rebuild after",
        "-- updating the copy of Multiverse in MV/.",
        "",
        "mods.named_locations = mods.named_locations or {}",
        "local nl = mods.named_locations",
        "",
        "nl.eventEnv = {",
        *(f'    ["{name}"] = "{found[name]}",' for name in sorted(found)),
        "}",
        "",
    ]
    return "\n".join(lines)


def main():
    found, conflicts, nfiles = scan()
    for c in conflicts:
        print(f"gen_environments: warning: two environments on one event -- {c}",
              file=sys.stderr)
    OUT.write_text(render(found), encoding="utf-8", newline="\n")
    counts = {}
    for env in found.values():
        counts[env] = counts.get(env, 0) + 1
    print("environments.lua: %d events over %d files  (%s)" % (
        len(found), nfiles, ", ".join(f"{e} {n}" for e, n in sorted(counts.items()))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
