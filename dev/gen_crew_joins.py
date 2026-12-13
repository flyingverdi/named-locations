#!/usr/bin/env python3
"""Generates NamedLocations/data/named_locations/crew_joins.lua from
names/crew_joins.txt, names/crew_losses.txt and MV's event XML.

The loss phrases ride along in the same file rather than a crew_losses.lua of
their own, so the mod's script list doesn't grow. See parse_losses.

The crew log says how someone joined ("Rankin (Engi), freed from slavers at
Vega Rift III"). Nothing in the game records that, so it is a best guess from
the name of the event that was showing when they appeared (user, 2026-09-18:
best guess is fine). MV's event names are descriptive -- DUSK_SLAVER_TRADE_BUY,
DISTRESS_STRANDED_MADMAN -- and names/crew_joins.txt maps words in them to
phrases the user can edit.

A crew grant is a <crewMember amount="N"> with N > 0 inside an event. The
<crewMember type=... prop=...> form is a sector's species odds, not a grant.
A grant belongs to its nearest *named* <event> or <eventList>: MV often hands
crew over in an unnamed step inside a choice, and the mod will remember the
last named event it saw, so that is the name to classify. Grants inside a
ship's <surrender>/<deadCrew>/<destroyed> are left to the mod, which knows how
the fight ended without any name.

The mod classifies at runtime, by the same rules, whatever event name the game
reports: MV often grants crew in an event *loaded* from the one you arrived at
(SLAVER_FRIENDLY loads SLAVER_OFFERS), and the game reports the outer name --
a table of only the events that grant crew directly missed that (user,
2026-09-18). So what ships is the keyword -> phrase map; the MV scan is only
there to report coverage.

    python3 dev/gen_crew_joins.py            regenerate, print coverage
    python3 dev/gen_crew_joins.py --report   also write every grant's event and
                                             phrase to dev/crew-joins-report.txt
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MV = ROOT / "MV" / "data"
LIST = ROOT / "names" / "crew_joins.txt"
LOSSES = ROOT / "names" / "crew_losses.txt"
OUT = ROOT / "NamedLocations" / "data" / "named_locations" / "crew_joins.lua"
REPORT = ROOT / "dev" / "crew-joins-report.txt"

SPECIALS = ("start", "storage_menu", "store_beacon", "surrender", "crew_killed",
            "ship_destroyed", "fallback")
OUTCOMES = {"surrender": "surrender", "deadCrew": "crew_killed", "destroyed": "ship_destroyed"}
STORAGE_PREFIX = "STORAGE_CHECK_"


class ListError(Exception):
    pass


def parse_list(text):
    """[(phrase, set of KEYWORDS, set of specials)], and warnings."""
    lines, warnings, seen, specials_seen = [], [], {}, {}
    for n, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            raise ListError(f"crew_joins.txt line {n}: expected 'phrase = KEYWORDS'")
        phrase, _, rest = line.partition("=")
        phrase = phrase.strip()
        if not phrase:
            raise ListError(f"crew_joins.txt line {n}: no phrase before '='")
        words, specials = set(), set()
        for tok in rest.split():
            if tok.startswith("@"):
                name = tok[1:].lower()
                if name not in SPECIALS:
                    raise ListError(f"crew_joins.txt line {n}: unknown situation {tok} "
                                    f"(known: {' '.join('@' + s for s in SPECIALS)})")
                if name in specials_seen:
                    raise ListError(f"crew_joins.txt line {n}: {tok} is already on line "
                                    f"{specials_seen[name]}")
                specials_seen[name] = n
                specials.add(name)
            else:
                word = tok.upper()
                if word in seen:
                    warnings.append(f"crew_joins.txt line {n}: {word} is already on line "
                                    f"{seen[word]}, which wins")
                seen.setdefault(word, n)
                words.add(word)
        lines.append((phrase, words, specials))
    if "fallback" not in specials_seen:
        raise ListError("crew_joins.txt: no line has @fallback -- it is what an "
                        "unmatched join says")
    return lines, warnings


# The situations the mod tells apart when someone is lost. The mod stores one
# as a number in the save, in this order (LOSS in named_locations.lua), so
# the order is fixed: add new ones at the end, never reorder.
LOSS_SITUATIONS = ("left", "died", "suffocated", "burned", "boarders", "boarding", "enemy_ship")


def parse_losses(text):
    """{situation: phrase}. Every situation exactly once."""
    out, where = {}, {}
    for n, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            raise ListError(f"crew_losses.txt line {n}: expected 'phrase = @situation'")
        phrase, _, rest = line.partition("=")
        phrase, tok = phrase.strip(), rest.strip()
        if not phrase:
            raise ListError(f"crew_losses.txt line {n}: no phrase before '='")
        name = tok[1:].lower() if tok.startswith("@") else None
        if name not in LOSS_SITUATIONS:
            raise ListError(f"crew_losses.txt line {n}: expected one situation after '=', got "
                            f"'{tok}' (known: {' '.join('@' + s for s in LOSS_SITUATIONS)})")
        if name in out:
            raise ListError(f"crew_losses.txt line {n}: @{name} is already on line {where[name]}")
        out[name], where[name] = phrase, n
    missing = [s for s in LOSS_SITUATIONS if s not in out]
    if missing:
        raise ListError("crew_losses.txt: no line for " + " ".join("@" + s for s in missing))
    return out


TOKEN = re.compile(r'<!--.*?-->|<(/?)(event|eventList|surrender|destroyed|deadCrew|gotaway|escape'
                   r'|crewMember)\b([^>]*?)(/?)>', re.S)
NAME_ATTR = re.compile(r'\bname="([^"]+)"')
AMOUNT_ATTR = re.compile(r'\bamount="(-?\d+)"')


def grants_in(text):
    """(nearest named event or None, ship outcome or None) per crew grant."""
    out, stack = [], []
    for m in TOKEN.finditer(text):
        if m.group(0).startswith("<!--"):
            continue
        close, tag, attrs, self_closing = m.groups()
        if tag == "crewMember":
            amount = AMOUNT_ATTR.search(attrs)
            if close or not amount or int(amount.group(1)) <= 0:
                continue
            named = [n for t, n in stack if t in ("event", "eventList") and n]
            outcome = [t for t, _ in stack if t in OUTCOMES]
            out.append((named[-1] if named else None, outcome[-1] if outcome else None))
        elif close:
            if stack:
                stack.pop()
        elif not self_closing:
            name = NAME_ATTR.search(attrs)
            stack.append((tag, name.group(1) if name else None))
    return out


def classify(event, lines):
    """Index into lines for an event name, or None for the fallback."""
    if event.startswith(STORAGE_PREFIX):
        for i, (_, _, specials) in enumerate(lines):
            if "storage_menu" in specials:
                return i
    words = set(event.upper().split("_"))
    for i, (_, keys, _) in enumerate(lines):
        if words & keys:
            return i
    return None


def scan(mv_dir=MV):
    files = sorted(list(mv_dir.glob("*.xml")) + list(mv_dir.glob("*.xml.append")))
    if not files:
        raise SystemExit(f"gen_crew_joins: no event XML under {mv_dir}")
    grants = []
    for p in files:
        grants.extend(grants_in(p.read_text(encoding="utf-8", errors="replace")))
    return grants, len(files)


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def generate(list_text, grants, losses_text=None):
    lines, warnings = parse_list(list_text)
    losses = parse_losses(losses_text if losses_text is not None else LOSSES.read_text(encoding="utf-8"))
    fallback = next(i for i, (_, _, s) in enumerate(lines) if "fallback" in s)
    per_line = [[0, set()] for _ in lines]
    for event, outcome in grants:
        if event:
            i = classify(event, lines)
        else:
            i = next((j for j, (_, _, s) in enumerate(lines) if OUTCOMES.get(outcome) in s), None)
        if i is None:
            i = fallback
        per_line[i][0] += 1
        per_line[i][1].add(event or f"(ship {outcome or 'event'})")
    # First line wins, so a word on two lines keeps the earlier one.
    words = {}
    for i, (_, keys, _) in enumerate(lines):
        for w in keys:
            words.setdefault(w, i + 1)
    special_index = {s: i + 1 for i, (_, _, ss) in enumerate(lines) for s in ss}
    text = "\n".join([
        "-- GENERATED by dev/gen_crew_joins.py from names/crew_joins.txt,",
        "-- names/crew_losses.txt and MV's event XML -- do not edit. How the crew",
        "-- log says someone joined or was lost.",
        "",
        "mods.named_locations = mods.named_locations or {}",
        "local nl = mods.named_locations",
        "",
        "-- The phrases, in the order names/crew_joins.txt tries them.",
        "nl.joinPhrases = {",
        *(f"    {lua_str(p)}," for p, _, _ in lines),
        "}",
        "",
        "-- Situations the mod recognises itself -> index into nl.joinPhrases.",
        "nl.joinSituations = {",
        *(f"    {s} = {special_index[s]}," for s in SPECIALS if s in special_index),
        "}",
        "",
        "-- Word of an event name (split on _) -> index into nl.joinPhrases. When",
        "-- several words match, the lowest index wins, as the first line does in",
        "-- the file. Every STORAGE_CHECK_ event is nl.joinSituations.storage_menu.",
        f"nl.joinStoragePrefix = {lua_str(STORAGE_PREFIX)}",
        "nl.joinWords = {",
        # Quoted: the words are the user's, and "2ND" is no Lua identifier.
        *(f'    [{lua_str(w)}] = {words[w]},' for w in sorted(words)),
        "}",
        "",
        "-- How someone was lost, by the situation the mod guessed.",
        "nl.lossPhrases = {",
        *(f"    {s} = {lua_str(losses[s])}," for s in LOSS_SITUATIONS),
        "}",
        "",
    ])
    return text, warnings, lines, per_line


def main():
    try:
        grants, nfiles = scan()
        text, warnings, lines, per_line = generate(LIST.read_text(encoding="utf-8"), grants)
    except ListError as e:
        print(f"gen_crew_joins: {e}", file=sys.stderr)
        return 1
    for w in warnings:
        print(f"gen_crew_joins: warning: {w}", file=sys.stderr)
    OUT.write_text(text, encoding="utf-8", newline="\n")

    total = sum(n for n, _ in per_line)
    parts = [f"{p} {100 * n / total:.0f}%" for (p, _, _), (n, _) in zip(lines, per_line) if n]
    print(f"crew_joins.lua: {total} crew grants over {nfiles} files  ({', '.join(parts)})")

    if "--report" in sys.argv:
        out = ["Every MV crew grant, by the phrase the crew log would use.",
               "Grants = <crewMember> tags (a list event may offer several); events = distinct names.",
               "Regenerate: python3 dev/gen_crew_joins.py --report", ""]
        for (phrase, _, _), (n, events) in zip(lines, per_line):
            out.append(f"== {phrase}  --  {n} grants ({100 * n / total:.0f}%), {len(events)} events")
            out.extend(f"   {e}" for e in sorted(events))
            out.append("")
        REPORT.write_text("\n".join(out), encoding="utf-8", newline="\n")
        print(f"  report: {REPORT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
