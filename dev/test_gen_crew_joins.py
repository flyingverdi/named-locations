"""Checks gen_crew_joins.py's parsing and scanning. Run by test.sh before the Lua suite."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_crew_joins import (LIST, LOSSES, LOSS_SITUATIONS, ListError, classify, generate,  # noqa: E402
                            grants_in, parse_list, parse_losses)

fails = 0


def check(label, ok, detail=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + label + ("" if ok else f"  {detail}"))
    if not ok:
        fails += 1


BASIC = """# comment
created aboard = @storage_menu CLONE
freed from slavers = slaver SLAVES
surrendered = @surrender SURRENDER

hired = @store_beacon HIRE
joined the crew = @fallback
"""

lines, warnings = parse_list(BASIC)
check("joins: comments and blanks ignored, one entry a line", len(lines) == 5, lines)
check("joins: keywords are case-insensitive", "SLAVER" in lines[1][1], lines[1])
check("joins: @ situations kept apart from keywords",
      lines[0][2] == {"storage_menu"} and lines[0][1] == {"CLONE"}, lines[0])
check("joins: a clean list warns nothing", warnings == [], warnings)

text, _, _, _ = generate(BASIC + "rescued = SLAVER HELP 2ND\n", [])
check("joins: a keyword that isn't a Lua identifier is quoted", '["2ND"] = 6,' in text, text)
check("joins: a word on two lines keeps the earlier line's index",
      '["SLAVER"] = 2,' in text and '["HELP"] = 6,' in text, text)
_, warnings = parse_list(BASIC + "rescued = SLAVER\n")
check("joins: a keyword on two lines is warned", any("SLAVER" in w for w in warnings), warnings)

for label, text in [
    ("joins: no @fallback rejected", "hired = HIRE\n"),
    ("joins: unknown @ situation rejected", "x = @bogus\njoined = @fallback\n"),
    ("joins: an @ situation on two lines rejected", "a = @surrender\nb = @surrender\nc = @fallback\n"),
    ("joins: line without '=' rejected", "hired HIRE\njoined = @fallback\n"),
    ("joins: '=' with no phrase rejected", "= HIRE\njoined = @fallback\n"),
]:
    try:
        parse_list(text)
        check(label, False, "no error raised")
    except ListError:
        check(label, True)

# Classification: whole words, first line wins, the storage menu by prefix.
check("joins: a keyword matches a whole word", classify("DUSK_SLAVER_TRADE", lines) == 1)
check("joins: a keyword doesn't match inside a longer word",
      classify("SLAVERSHIP_THING", lines) is None)
check("joins: first matching line wins", classify("SLAVER_HIRE", lines) == 1)
check("joins: every STORAGE_CHECK_ event is the storage menu, whatever else it says",
      classify("STORAGE_CHECK_SLAVER_THING", lines) == 0)
check("joins: no match is the fallback", classify("REBEL_CIRCUS", lines) is None)

# Scanning the XML.
XML = """
<!-- <event name="COMMENTED"><crewMember amount="1" class="human"/></event> -->
<event name="OUTER">
  <choice><text>Take them.</text>
    <event><crewMember amount="1" class="engi">X</crewMember></event>
  </choice>
  <crewMember amount="-1"/>
</event>
<eventList name="A_LIST">
  <event><crewMember amount="1" class="human"/></event>
</eventList>
<sectorDescription><crewMember type="slug" prop="0.25"/></sectorDescription>
<ship name="SOME_SHIP">
  <surrender><choice><event><crewMember amount="1" class="rock"/></event></choice></surrender>
  <deadCrew><event><crewMember amount="2" class="mantis"/></event></deadCrew>
</ship>
<event load="REFERENCE_ONLY"/>
"""
g = grants_in(XML)
check("joins: an unnamed step belongs to its nearest named event", ("OUTER", None) in g, g)
check("joins: an eventList's name counts", ("A_LIST", None) in g, g)
check("joins: removals, species odds and comments aren't grants", len(g) == 4, g)
check("joins: a ship's surrender and dead-crew grants carry the outcome",
      (None, "surrender") in g and (None, "deadCrew") in g, g)

text, _, lines, per_line = generate(BASIC, [
    ("DUSK_SLAVER_TRADE", None), ("REBEL_CIRCUS", None), ("STORAGE_CHECK_CLONE_CANNON", None),
    (None, "surrender"), (None, "destroyed")])
check("joins: keywords are exported with their line's index",
      '["SLAVER"] = 2,' in text and '["CLONE"] = 1,' in text, text)
check("joins: no per-event table -- names are classified at runtime",
      "DUSK_SLAVER_TRADE" not in text and "eventJoin" not in text, text)
check("joins: a ship outcome counts under its @ line", per_line[2][0] == 1, per_line)
check("joins: an outcome with no @ line counts as the fallback", per_line[4][0] == 2, per_line)
check("joins: situations are exported by index",
      "storage_menu = 1," in text and "fallback = 5," in text, text)

# The list that ships -- whatever the user has changed in it, it must parse.
try:
    shipped, _ = parse_list(LIST.read_text(encoding="utf-8"))
    check("joins: names/crew_joins.txt parses", bool(shipped))
except ListError as e:
    check("joins: names/crew_joins.txt parses", False, e)

# Loss phrases -----------------------------------------------------------------

LOSS_OK = "\n".join(f"{s} phrase = @{s}" for s in LOSS_SITUATIONS) + "\n# a comment\n"
losses = parse_losses(LOSS_OK)
check("losses: one phrase per situation", losses == {s: f"{s} phrase" for s in LOSS_SITUATIONS}, losses)
check("losses: order in the file doesn't matter",
      parse_losses("\n".join(reversed(LOSS_OK.strip().splitlines()))) == losses)


def refused(text, word):
    try:
        parse_losses(text)
    except ListError as e:
        return word in str(e)
    return False


check("losses: a missing situation is refused, and named",
      refused(LOSS_OK.replace("gone = @left", "").replace("left phrase = @left", ""), "@left"))
check("losses: a situation twice is refused", refused(LOSS_OK + "again = @died\n", "@died"))
check("losses: an unknown situation is refused", refused(LOSS_OK + "eaten = @grue\n", "@grue"))
check("losses: a keyword instead of a situation is refused", refused(LOSS_OK + "eaten = GRUE\n", "GRUE"))
check("losses: two situations on one line are refused",
      refused(LOSS_OK.replace("@burned", "@burned @died"), "@burned @died"))
text, _, _, _ = generate(BASIC, [], LOSS_OK.replace('died phrase', 'said "bye"'))
check("losses: exported by situation, quotes escaped",
      'left = "left phrase",' in text and 'died = "said \\"bye\\"",' in text, text)
check("losses: situations are the mod's, in its fixed order",
      LOSS_SITUATIONS == ("left", "died", "suffocated", "burned", "boarders", "boarding", "enemy_ship"))
try:
    check("losses: names/crew_losses.txt parses", bool(parse_losses(LOSSES.read_text(encoding="utf-8"))))
except ListError as e:
    check("losses: names/crew_losses.txt parses", False, e)

if fails:
    print(f"\n{fails} crew_joins generator FAILURES")
    sys.exit(1)
