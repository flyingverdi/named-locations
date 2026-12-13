"""Checks gen_names.py's parsing. Run by test.sh before the Lua suite."""
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_names import ListError, generate  # noqa: E402

fails = 0


def check(label, ok, detail=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + label + ("" if ok else f"  {detail}"))
    if not ok:
        fails += 1


def run(files):
    with tempfile.TemporaryDirectory() as d:
        for name, text in files.items():
            Path(d, name).write_text(text, encoding="utf-8")
        return generate(Path(d))


text, warnings, counts, _ = run({
    "firstwords.txt": "# comment\nKronos\n\n  Arcadia  \nKronos\n",
    "secondwords.txt": "Reach\n",
    "special.txt": "# header\nQUEST_A = Vandel's \"Rest\"\n\nQUEST_B=Dim Carrick\n",
})
check("gen: comments, blanks and whitespace ignored", counts == (2, 1, 2), counts)
check("gen: duplicate base warned", any("duplicate 'Kronos'" in w for w in warnings), warnings)
check("gen: quotes escaped for Lua", '"Vandel\'s \\"Rest\\""' in text, text)
check("gen: '=' without spaces accepted", '["QUEST_B"] = "Dim Carrick"' in text, text)

_, _, counts, env = run({"firstwords.txt": "Kronos\n"})
check("gen: second words and specials optional", counts == (1, 0, 0), counts)
check("gen: environment lists optional",
      {"star", "storm", "light_nebula"} <= set(env) and not any(env.values()), env)

text, _, _, env = run({"firstwords.txt": "A\n", "secondwords_star.txt": "# c\nCorona\nFlare\n",
                       "secondwords_nebula.txt": "\n# only comments\n",
                       "secondwords_light_nebula.txt": "Haze\n"})
check("gen: environment lists read, empty ones left out",
      env["star"] == 2 and env["light_nebula"] == 1 and sum(env.values()) == 3
      and 'star = { "Corona", "Flare" },' in text and 'light_nebula = { "Haze" },' in text
      and "    nebula =" not in text, (env, text))

for label, files in [
    ("gen: empty firstwords rejected", {"firstwords.txt": "# nothing\n"}),
    ("gen: special line without '=' rejected", {"firstwords.txt": "A\n", "special.txt": "QUEST_A Name\n"}),
    ("gen: event name with a space rejected", {"firstwords.txt": "A\n", "special.txt": "QUEST A = Name\n"}),
]:
    try:
        run(files)
        check(label, False, "no error raised")
    except ListError:
        check(label, True)

if fails:
    print(f"\n{fails} generator FAILURES")
    sys.exit(1)
