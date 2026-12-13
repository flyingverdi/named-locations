#!/usr/bin/env bash
# Builds two mods from NamedLocations/ into dist/:
#   NamedLocations.ftl        release   -- the source as it stands (SHOW_ERRORS on)
#   NamedLocations-debug.ftl  debug     -- FIT_SINGLE_LINE, LOG_ENVIRONMENTS, the readout,
#                                          the name card and the crew probe on,
#                                          titled "Named Locations (DEBUG)"
#
# The debug build is generated, never edited by hand: only those flags and the
# mod title differ, so the builds can never drift apart. (Until 1.0 there was
# also a beta build; it became the release.)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/NamedLocations"
LUA=data/named_locations/named_locations.lua
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

DIST="$ROOT/dist"
mkdir -p "$DIST"

# names.lua is baked from names/*.txt -- the game can't read loose text files.
python3 "$ROOT/dev/gen_names.py"
# environments.lua and crew_joins.lua are scanned from a local copy of
# Multiverse in MV/ (not in the repo). Without one, the committed files are used.
if [ -d "$ROOT/MV/data" ]; then
    python3 "$ROOT/dev/gen_environments.py"
    # Loaded by every build: the crew log reads it to say how someone joined.
    python3 "$ROOT/dev/gen_crew_joins.py" --report
else
    echo "  no MV/data -- using the committed environments.lua and crew_joins.lua" >&2
fi

# data/, img/ and mod-appendix/ must sit at the ARCHIVE ROOT, so zip from inside
# the mod folder -- zipping the folder itself produces a mod that loads
# without error and silently does nothing.
rm -f "$DIST/NamedLocations.ftl"
(cd "$SRC" && zip -r -q "$DIST/NamedLocations.ftl" data img mod-appendix)

# variant <name> <title suffix> <sed expressions for named_locations.lua...>
variant() {
    local name="$1" suffix="$2"; shift 2
    local dir="$TMP/$name"
    mkdir -p "$dir"
    cp -r "$SRC/data" "$SRC/img" "$SRC/mod-appendix" "$dir/"
    sed -i "$@" "$dir/$LUA"
    sed -i "s|<title><!\[CDATA\[Named Locations\]\]></title>|<title><![CDATA[Named Locations ($suffix)]]></title>|" \
           "$dir/mod-appendix/metadata.xml"
    rm -f "$DIST/NamedLocations-$name.ftl"
    (cd "$dir" && zip -r -q "$DIST/NamedLocations-$name.ftl" data img mod-appendix)
}

variant debug DEBUG \
    -e 's/^local FIT_SINGLE_LINE = false$/local FIT_SINGLE_LINE = true/' \
    -e 's/^local LOG_ENVIRONMENTS = false$/local LOG_ENVIRONMENTS = true/' \
    -e 's/^local DEBUG_READOUT = false$/local DEBUG_READOUT = true/' \
    -e 's/^local NAME_CARD = false$/local NAME_CARD = true/' \
    -e 's/^local CREW_PROBE = false$/local CREW_PROBE = true/'

# To build a variant without the per-type second words, add this expression
# to its sed list (each ---[[ENV region becomes a block comment):
#     -e 's/^\(\s*\)---\[\[ENV$/\1--[[ENV/'

echo "built:"
rm -f "$DIST/NamedLocations-beta.ftl"   # retired in 1.0; don't leave a stale one
for f in "$DIST/NamedLocations.ftl" "$DIST/NamedLocations-debug.ftl"; do
    body=$(unzip -p "$f" "$LUA")
    flags=$(grep -oE "^local (FIT_SINGLE_LINE|LOG_ENVIRONMENTS|DEBUG_READOUT|RIBBON_CARD|NAME_CARD|CREW_PROBE|SHOW_ERRORS|PAD_Y|MIN_BOX_HEIGHT) = \w+" <<<"$body" | tr '\n' ' ')
    if grep -qE '^\s*---\[\[ENV$' <<<"$body"; then env="env=on"; else env="env=commented-out"; fi
    printf "  %-28s %s%s\n" "$(basename "$f")" "$flags" "$env"
done

# Optional: set NL_DELIVER to a folder to copy the builds there too (e.g. one
# shared with the machine FTL runs on). A failed copy is reported rather than
# fatal: the build itself succeeded, but the copy there is now stale.
[ -n "${NL_DELIVER:-}" ] || exit 0
DELIVER="$NL_DELIVER"
for f in "$DIST/NamedLocations.ftl" "$DIST/NamedLocations-debug.ftl"; do
    if cp "$f" "$DELIVER/" 2>/dev/null; then
        printf "  copied to %-19s %s\n" "$DELIVER" "$(md5sum < "$DELIVER/$(basename "$f")" | cut -c1-8)"
    else
        echo "  WARNING: could not copy $(basename "$f") to $DELIVER -- the copy there is STALE" >&2
    fi
done
