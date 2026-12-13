--[[
Named Locations
Draws an FTL-style window over the space view showing the name of the beacon
you are currently sitting at.

Ordinary beacons are named by deriving, not storing. Every beacon in a sector
draws from a deterministic shuffle seeded by the sector's own layout, so the
same beacon always has the same name, no two beacons in a sector collide, two
runs name the same sector differently, and nothing touches the save file.

A random name is a base from names/firstwords.txt, sometimes followed by a
second word from names/secondwords.txt, sometimes by a suffix -- a Roman
numeral, a number or a Greek letter: "Kronos", "Kronos Reach", "Kronos IV",
"Arcadia Drift Theta".

Beacons listed in names/special.txt are handled separately: they are matched on
their event name and pinned, then written to player variables so the name
survives both save/reload and the event being replaced once you visit.

Edit the text files in names/ to change names; names.lua is generated from them
by dev/build.sh. Edit the CONFIG block below to move the box or change how
often second words and suffixes appear.
]]--

local vter = mods.multiverse.vter
local nl = mods.named_locations

--[[
////////////////////
CONFIG
////////////////////
]]--

-- Anchoring. With ANCHOR_TO_SHIP the box hangs off the player ship's origin at
-- OFFSET_X/OFFSET_Y -- the numbers Lightweight Lua's print_mouse_position
-- devtool reports in its meta-held "Player: (x, y)" mode. Otherwise it sits at
-- a fixed screen position, which is also the fallback if the ship origin can't
-- be read.
local ANCHOR_TO_SHIP = false
local OFFSET_X = 45
local OFFSET_Y = -120

-- Top-left corner of the frame's bright white line. The box grows down and
-- right from here.
local ABS_X = 392
local ABS_Y = 55

local BOX_WIDTH = 121

-- Measured in game with FTL's stock frame, which puts its bright white line
-- exactly at the coordinate it is given. The small frame images keep that
-- convention (their glow sits at negative offsets), so no correction is needed
-- and ABS_X/ABS_Y are the line's top-left corner directly. Kept as a constant
-- in case a future frame style differs.
local FRAME_OFFSET = 0

-- How far the frame's soft glow bleeds past the bright line (FTL's stock frame
-- bleeds 7). Baked into each frame image: BOX_WIDTH + 2*GLOW_MARGIN = 129px.
local GLOW_MARGIN = 4

-- A font id, not a point size. FTL ships 8 and 10 regular, 11 and 12 bold, so
-- dropping below 11 also drops the bold weight.
local FONT_SIZE = 10

-- Draws the name a second time 1px to the right, standing in for a bold weight
-- at sizes FTL only ships regular. Costs 1px of text width. Off: 10 regular
-- was chosen in game on 2026-09-10 over 8, 10 fake bold and 11 real bold.
local FAKE_BOLD = false

-- The name's colour. White is the colour of event text, and at the same font
-- the two read as one voice (user, 2026-09-18: "conflicts too much with event
-- text"), so it is grey 0.75 at font 10, picked off NAME_CARD the same day
-- over dim grey, grey-blue and font 8. Applied through GL_SetColor, as the "?"
-- is, and reset to white after.
local NAME_TEXT_COLOUR = { 0.75, 0.75, 0.75, 1 }

-- Centre the name horizontally in the box instead of leaving it against the
-- edge easy_printAutoNewlines pins it to. Every line is centred, however many
-- a name wraps to. Off falls back to the plain wrapped print.
local CENTER_TEXT = true

-- Roughly where the frame art's interior begins, so text clears the border.
local PAD_X = 11
-- Space above and below the text, at every height: the box is the measured
-- text plus 2*PAD_Y, so one line and ten get the same breathing room. 9 until
-- 2026-09-15, when the user asked for a box that starts smaller; all three
-- builds use 5. Nothing else reads PAD_Y, so it moves the name box and nothing
-- else.
local PAD_Y = 5

-- The box is drawn with a small-cornered frame (dev/gen_frames.py), chosen in
-- game on 2026-09-10 over FTL's stock frame, which can't go below 56px without
-- its corner glows smearing. Long names still grow the box downward; this is
-- only the floor. Text is centred vertically.
--
-- 32 until 2026-09-15, when it came down with PAD_Y. It is a floor, not the
-- usual height -- with PAD_Y 5 a single-line name already asks for about this,
-- so it only catches a measurement that comes back improbably small.
local MIN_BOX_HEIGHT = 24

-- FTL's measured line height carries more space above the glyphs than below,
-- so text centred on that measurement sits visibly high. The hover name box and
-- the compass's "?" both needed the same 2px down in game (user, 2026-09-15);
-- the name box is now the same 24px height as the hover box, so the same nudge
-- lands its text on exactly the same line as that box's.
local NAME_TEXT_DY = 2

-- Only hand out names that fit on one line, measured with the game's own font
-- metrics rather than guessed from character counts. Adapts automatically if
-- FONT_SIZE or BOX_WIDTH change. Names that never fit are still used as a last
-- resort, so a beacon is never left unnamed. Debug build only since 1.0.
local FIT_SINGLE_LINE = false

-- The beacon name box itself. Off, the compass carries on without it -- the two
-- are drawn on separate paths (see draw_box). SHOW_CONNECTIONS is the same
-- switch for the compass.
local SHOW_NAME_BOX = true

-- Either part can also be switched off in game, from the mod's entry in MV's
-- addon menu. The store is Hyperspace.metaVariables, so a setting lives in the
-- player's profile and survives starting a new run -- the same place MV keeps
-- speedui_setting (MV/data/mv_scripts/core.lua:523). The constants above stay
-- the build-time master switch: a part draws only if its constant AND its
-- setting say so, which keeps the debug variant working as it is.
--
-- Values are 0 = never set, 1 = on, 2 = off, and anything that is not 2 reads as
-- on. The roundabout encoding earns its keep: a metaVariable declared val="1"
-- does NOT reach a player who already has an MV profile -- they read 0 -- and MV
-- guards against exactly that (MV/data/mv_scripts/events.lua:105). Defaulting to
-- "not off" is therefore right for old and new profiles alike, and it means
-- nothing depends on whether the declaration in hyperspace.xml.append is read at
-- all, which is still an open question for our playerVariables too.
--
-- Adding a setting is one row here and one pair of choices in
-- events_addon_icon.xml.append. Nothing else knows the list.
local SETTING_OFF = 2
local SETTINGS = {
    nameBox = { var = "nl_set_name_box", label = "name box" },
    compass = { var = "nl_set_compass",  label = "compass" },
}

-- A compass ribbon, in a box of its own: one dot per beacon connected to this
-- one, placed by bearing. Straight ahead -- towards the right edge of the star
-- map, the way you travel -- sits at the middle of the ribbon; the dot slides
-- left or right as the connection turns away from that, reaching the ends when
-- it doubles back. Screen y grows downward, so the right half is below you and
-- the left half above.
local SHOW_CONNECTIONS = true

-- The compass is one box, img/named_locations/frame_compass_24.png from
-- dev/gen_frames.py, drawn at COMPASS_WIDTH x CONN_HEIGHT -- change either and
-- regenerate. COMPASS_X/RIBBON_Y are the top-left of its bright line, the same
-- convention as ABS_X/ABS_Y. Chosen in game off the readout; 640,3 at 121
-- wide, then widened 7px each side about the same centre (x 700) and raised 2.
--
-- It holds three parts, divided by lines of the frame's own weight: the "?"
-- help pane on the left, HELP_WIDTH wide; the dot ribbon; and the jumps-to-exit
-- pane on the right, EXIT_WIDTH wide, mirroring the help pane exactly (user,
-- 2026-09-15). The compass grew rightwards to take it -- 163 to 191, right edge
-- 796 to 824 -- rather than compressing the ribbon, which would have moved
-- every dot. Until 2026-09-15 the
-- help pane was a separate octagonal tab with a TAB_GAP between the two boxes
-- (that gap was a guess, never confirmed in game); folding it in kept the same
-- footprint, so every number confirmed in game still holds and no dot moved.
-- RIBBON_X/RIBBON_WIDTH still describe the dot pane exactly as they did when
-- it was its own box -- that is what keeps the dots and the centre tick (728)
-- where the user placed them -- so RIBBON_INSET is no longer a gap between two
-- boxes, just the slack it leaves between the divider and the dot pane.
local CONN_HEIGHT = 24
local COMPASS_X = 633
local RIBBON_Y = 1
local HELP_WIDTH = 24
local RIBBON_INSET = 4
local RIBBON_WIDTH = 135
local EXIT_WIDTH = 24
local RIBBON_X = COMPASS_X + HELP_WIDTH + RIBBON_INSET
local COMPASS_WIDTH = HELP_WIDTH + RIBBON_INSET + RIBBON_WIDTH + RIBBON_INSET + EXIT_WIDTH
local EXIT_X = COMPASS_X + COMPASS_WIDTH - EXIT_WIDTH

-- Dot size by distance (2026-09-14): the nearest connection gets the first
-- size, the farthest the last, the rest spread between by rank, and equal
-- distances share a size. Ranked against each other rather than by map
-- distance, so there is always a difference and no threshold to guess. A
-- beacon behind you -- left of here on the map -- is drawn hollow (a 1px
-- outline); ahead or exactly level, filled. 4 is the smallest size that still
-- reads as hollow (a 2x2 hole).
local CONN_DOT_SIZES = { 8, 6, 4 }   -- chosen from the debug card, 2026-09-14
-- Clear pixels kept between neighbouring dots' edges. Connections often share
-- a bearing; without this they stack.
local CONN_MIN_GAP = 2

-- A dim tick at the middle, marking straight ahead. Without it the ribbon has
-- no reference point and a single dot says nothing.
local CONN_CENTRE_TICK = true

-- Dot colours, most specific first: the sector exit wins over everything, then
-- somewhere you have already been, then somewhere new.
local CONN_COLOUR_EXIT      = { 0.85, 0.22, 0.22, 1 }
local CONN_COLOUR_VISITED   = { 0.45, 0.45, 0.45, 1 }
local CONN_COLOUR_UNVISITED = { 1, 1, 1, 1 }
local CONN_COLOUR_TICK      = { 0.30, 0.34, 0.40, 1 }

-- Rebel fleet (2026-09-17). A connection whose beacon the fleet has reached is
-- drawn as an exclamation mark instead of a dot, in the dot's own colour -- so
-- exit/visited/new still reads, and the fleet is a shape rather than a fourth
-- colour (red is already the exit). The flag is Location.dangerZone, the same
-- one the star map's red overlay is drawn from; MV writes it itself in
-- oneoffs/her-sector.lua.
--
-- It is NOT cached, unlike names and the exit count: the fleet advances while
-- you are standing in the sector, so a cached answer would go stale mid-play.
-- It is a single field read per connection per frame.
--
-- The glyph gives up the dot's hollow/filled "is it behind me" channel -- an
-- exclamation mark has no inside -- which the bearing already tells you, since
-- a beacon behind you sits away from the centre tick. It keeps the distance
-- rank: one height AND one stem width per rank, both moving together, because
-- at a 2px height step alone the middle and far ranks read alike (user, from
-- dev/fleet-bang-spread.png, 2026-09-17 -- variant S6).
--
-- Indexed by rank, parallel to CONN_DOT_SIZES: nearest first. No stem is wider
-- than its own dot, so a fleet glyph never exceeds the footprint the dot
-- already had and the CONN_MIN_GAP nudge below needs no changes.
local CONN_FLEET_MARK = true
local CONN_FLEET_HEIGHTS = { 10, 8, 6 }
local CONN_FLEET_WIDTHS  = {  3, 2, 1 }

-- Hover a ribbon dot to see where it leads: that beacon's name in a
-- compass-sized box HOVER_GAP below the compass (2026-09-14; widened from the
-- ribbon's width to the whole compass's on 2026-09-15, so the two line up as a
-- column). Its art is frame_hover_24.png -- the compass frame without the help
-- pane. HOVER_SLOP widens
-- each dot's target either side so a 4px dot is easy to hit; the target spans
-- the ribbon's full height.
local HOVER_NAMES = true
local HOVER_GAP = 6
local HOVER_SLOP = 2
-- Measured centring leaves text high in a 24px frame (the "?" tab needed the
-- same), so the hover name is nudged down (user, 2026-09-15).
local HOVER_TEXT_DY = 2

-- The "?" help pane, the compass's left HELP_WIDTH: hovering it, and only it,
-- shows FTL's own tooltip with HELP_TEXT (set through Hyperspace.Mouse.tooltip,
-- as MV's addon-icon.lua does). The pane's grey fill and divider are baked into
-- the compass frame, so nothing is drawn here but the "?" itself. Hidden while
-- an event or the pause menu is up, as MV's hazard tooltips are. Plain ASCII:
-- FTL's fonts may lack dashes and dots.
local SHOW_HELP_TAB = true
local HELP_MARK_COLOUR = { 1, 1, 1, 1 }   -- white (user, 2026-09-14; was a muted grey-blue)
-- The "?" is bolded the way FAKE_BOLD does it (the glyph again 1px right) and
-- nudged HELP_MARK_DX right / HELP_MARK_DY down from the pane's centre (user,
-- 2026-09-14: 3 down, then 1 up and 1 left; then 2 right on 2026-09-15, moving
-- it inwards towards the middle of the box -- the exit count moved 2 inwards
-- too, which is 2 the other way).
local HELP_MARK_BOLD = true
local HELP_MARK_DX = 1
local HELP_MARK_DY = 2
-- The jumps-to-exit pane, the compass's right EXIT_WIDTH: how many more times
-- you must jump to stand on the sector exit. Breadth-first over the map's own
-- connections from where you are, so it is derived like everything else here --
-- nothing stored, nothing guessed. The whole sector map is known from the
-- start, so the count is always complete.
--
-- It counts the jumps still to make (user, 2026-09-15): a directly connected
-- exit is 1, and it ticks down by one per jump. That means when it reads 1 the
-- red dot in the ribbon is one of your current options -- the two readouts
-- agree by construction. Standing on the exit shows EXIT_NONE, and so does an
-- exit that can't be reached at all: the pane declines rather than inventing a
-- number. Where a sector has more than one exit, the nearest wins.
--
-- The count is map distance and knows nothing about the rebel fleet: three
-- jumps to the exit is not three safe jumps. The ribbon's fleet marks
-- (CONN_FLEET_MARK) are the part that does know, and only about the beacons
-- you are connected to.
local SHOW_EXIT_PANE = true
local EXIT_NONE = "-"
-- Its own nudges rather than the "?"'s: a digit is not a question mark. Both
-- start from the pane's centre. DY is a guess until seen in game; DX is -2,
-- inwards towards the middle of the box (user, 2026-09-15) -- the same 2px
-- inwards as the "?", which being on the left pane went the other way.
local EXIT_MARK_COLOUR = { 1, 1, 1, 1 }
local EXIT_MARK_BOLD = true
local EXIT_MARK_DX = -2
local EXIT_MARK_DY = 2
local EXIT_HELP_TEXT = "Minimum FTL jumps to exit"
-- A runaway search would cost a frame, so the walk is bounded. No FTL sector is
-- anywhere near this deep; reaching it means the map is not what we think.
local EXIT_SEARCH_LIMIT = 64

-- The tooltip's wording comes from names/compass_help.txt, baked into
-- nl.helpText by dev/gen_names.py. This is only the fallback for an empty file.
local HELP_TEXT ="Compass: beacons connected to this one. The middle is straight ahead"..
    " (towards the right of the star map); dots slide to the ends as a beacon"..
    " lies further behind.\n"..
    "Filled: ahead - Hollow: behind - Bigger: closer\n"..
    "White: unexplored - Grey: visited - Red: exit"

-- Debug build only (build.sh flips both). DEBUG_READOUT prints the box's
-- resolved position, the ship origin and the absolute screen coordinate under
-- the cursor -- hover the spot you want a box moved to and read ABS_X/ABS_Y
-- straight off. RIBBON_CARD draws the compass ribbon three more times with
-- different CONN_DOT_SIZES, so one trip to the game settles them.
-- NAME_CARD draws the name box again for every NAME_CARD_SIZES x
-- NAME_CARD_COLOURS pairing, labelled, to pick a quieter name in one trip; it
-- replaced the ribbon card in the debug build on 2026-09-18, the dot sizes
-- being settled. When both are on, the name card comes first.
local DEBUG_READOUT = false
local RIBBON_CARD = false
local NAME_CARD = false

-- Debug build only. Shows the crew log at work under the name card: the last
-- few event names seen at this beacon, and the log's newest lines -- so a join
-- or a death can be checked against what happened without opening the
-- mission report. It began as the probe that settled how the log could be
-- built (see CREW LOG below).
local CREW_PROBE = false

-- Shows the last error the mod hit on a red strip under the box, only when
-- there is one. Which log file print() reaches in game is still unconfirmed,
-- so this is the only sure way to see an error. On in the release (it was the
-- beta's, which became the release in 1.0); the debug build shows the same
-- strip as part of its readout instead.
local SHOW_ERRORS = true
-- How long the strip stays up after an error first happens; a repeat of the
-- same error doesn't restart it (user, 2026-09-14). Timed by os.time; without
-- the os library, by ERROR_FRAMES drawn frames instead.
local ERROR_SECONDS = 5
local ERROR_FRAMES = 300

-- What a beacon is called if, against expectation, it has no name: the box and
-- ribbon still draw, and the error says why, instead of both silently
-- vanishing (the beta, 2026-09-14).
local UNNAMED = "Uncharted"

-- The size sets the card offers, nearest first. The last is uniform, to show
-- the ribbon without distance.
local RIBBON_CARD_VARIANTS = { { 6, 5, 4 }, { 8, 6, 4 }, { 5, 5, 5 } }

-- The name card's rows (font ids -- 8 is the only regular one below 10) and
-- columns (text colours).
local NAME_CARD_SIZES = { 10, 8 }
local NAME_CARD_COLOURS = {
    { label = "white",     colour = { 1, 1, 1, 1 } },
    { label = "grey",      colour = { 0.75, 0.75, 0.75, 1 } },
    { label = "dim grey",  colour = { 0.55, 0.55, 0.55, 1 } },
    { label = "grey-blue", colour = { 0.62, 0.72, 0.82, 1 } },
}

-- How many pinned beacons a single sector can persist. Each slot costs two
-- player variables, declared in hyperspace.xml.append -- raising this means
-- declaring more there to match.
local PIN_SLOTS = 8

-- Name generation, out of 100. SECOND_PART_CHANCE of names get one extra part
-- after the base; NUMERAL_SHARE of those get a numeral ("Kronos IV"), the rest
-- a second word ("Kronos Reach"). Never both. With the defaults: ~30% bare,
-- ~30% second word, ~40% numeral.
local SECOND_PART_CHANCE = 70
local NUMERAL_SHARE = 57

-- Relative weights between the numeral kinds. Set one to 0 to drop it.
-- 2:2:1 = 40% Roman, 40% Arabic, 20% Greek letter.
local SUFFIX_WEIGHTS = { roman = 2, number = 2, greek = 1 }

-- Suffixes run from 1 up to these. Roman numerals are capped at 39 (XXXIX).
local ROMAN_MAX = 12
local NUMBER_MAX = 20

-- Beacon environments with their own second-word list (names/
-- secondwords_<env>.txt).
--
-- Everything between ---[[ENV and --ENV]] is this feature. Dropping one dash
-- makes each a block comment, so every beacon uses secondwords.txt (the old
-- beta did this; the sed expression is kept as a note in build.sh).
---[[ENV
-- Multiverse's own environments are read off the beacon's event, the same way
-- MV detects them itself (MV/data/mv_scripts/environments/): blue giants and
-- gravastars are events carrying the BLUE_GIANT_FLARE / GRAVITY_SURGE
-- triggered event, and a light nebula is an event whose name starts
-- NEBULA_LIGHT_. None of the three is the vanilla hazard it resembles -- a
-- blue giant sets no sunLevel and a light nebula is explicitly the case where
-- bNebula is false -- so they are checked first and never reach ENV_BY_CODE.
local ENV_BY_TRIGGERED_EVENT = {
    BLUE_GIANT_FLARE = "blue_giant",
    GRAVITY_SURGE    = "gravastar",
}
local ENV_BY_EVENT_PREFIX = {
    ["NEBULA_LIGHT_"] = "light_nebula",
}

-- Vanilla's five (sun, asteroid, nebula, storm, pulsar) come from nl.eventEnv
-- in the generated environments.lua, which dev/gen_environments.py reads out of
-- MV's event XML: the XML says the environment in words where the event object
-- only offers an undocumented number. That table also carries "store" for
-- beacons in one of MV's STORELIST_* slots, which beats the environment -- a
-- store in a nebula is a store first.
--
-- A NEBULA_LIGHT_ event can also carry a real vanilla environment (33 of them
-- do, e.g. NEBULA_LIGHT_ENCOUNTER_SUN), and there the vanilla hazard is the
-- real one -- the light nebula is only a backdrop -- so the table is consulted
-- before the prefix.

-- For an event the table doesn't know -- another mod's, most often -- the
-- beacon is read off the game itself, so it needs none of that mod's code:
--   1. a store, if the event says it has one (LocationEvent.store);
--   2. ENV_BY_CODE, the number on the event. Nothing documents which number
--      means what (Hyperspace exposes the field, not its meaning), so these
--      were read in game off the debug build's readout (user, 2026-12-12/13),
--      each agreeing with the table above on the same event. 0 is no
--      environment -- an empty beacon, and also the rebel fleet's ASB, which
--      comes from the pursuit, not the event. A standalone ASB beacon's number
--      was never seen; like any unmapped number it falls through;
--   3. a nebula, if the star map draws this beacon inside one (Location.nebula).
-- Each accepts only a plain true from the game, so a field that is missing or
-- of an unexpected type changes nothing. All come after the table, so a
-- Multiverse beacon the table knows is named exactly as before.
local ENV_BY_CODE = {
    [1] = "asteroid",
    [2] = "star",
    [3] = "nebula",
    [4] = "storm",   -- the map flags these as nebula too, so this must win
    [5] = "pulsar",
}
--ENV]]

-- Logs each beacon's raw environment number on arrival next to what the game
-- says is really there (sun, asteroids, nebula), to fill in ENV_BY_CODE. On in
-- the debug build only.
local LOG_ENVIRONMENTS = false

--[[
////////////////////
HASHING AND RANDOMNESS
////////////////////
]]--

local MASK = 0xFFFFFFFF
local SIGNED_MASK = 0x7FFFFFFF
local FNV_OFFSET = 2166136261
local FNV_PRIME = 16777619

local function mix(h, n)
    return ((h ~ (math.floor(n) & MASK)) * FNV_PRIME) & MASK
end

local function mix_string(h, str)
    for i = 1, #str do h = mix(h, str:byte(i)) end
    return h
end

-- Player variables are signed 32-bit, so keep hashes inside 31 bits.
local function hash_string(str)
    return mix_string(FNV_OFFSET, str) & SIGNED_MASK
end

-- A small self-contained PRNG (Lehmer/MINSTD) so seeding this doesn't disturb
-- math.random, which other scripts share.
local function seeded_random(seed)
    local state = seed % 2147483647
    if state <= 0 then state = state + 2147483646 end
    return function(n)
        state = (state * 48271) % 2147483647
        return (state % n) + 1
    end
end

local function shuffled(list, rand)
    local out = {}
    for i = 1, #list do out[i] = list[i] end
    for i = #out, 2, -1 do
        local j = rand(i)
        out[i], out[j] = out[j], out[i]
    end
    return out
end

--[[
////////////////////
BEACON KEYS
////////////////////
]]--

-- Beacon coordinates are floats but are placed on whole pixels, so rounding
-- gives a key that survives serialization intact.
local function beacon_coords(loc)
    return math.floor(loc.loc.x + 0.5), math.floor(loc.loc.y + 0.5)
end

local function beacon_key(loc)
    local x, y = beacon_coords(loc)
    return x..","..y
end

-- Packs a beacon's coordinates into one player variable. The map is 1280x720,
-- comfortably inside 11 bits per axis. Offset by one so zero means "empty".
local COORD_SHIFT = 2048
local function pack_coords(x, y)
    if x < 0 or x >= COORD_SHIFT or y < 0 or y >= COORD_SHIFT then return 0 end
    return x * COORD_SHIFT + y + 1
end

local function unpack_coords(packed)
    if packed <= 0 then return nil end
    packed = packed - 1
    return math.floor(packed / COORD_SHIFT)..","..(packed % COORD_SHIFT)
end

--[[
////////////////////
FIXED-NAME LOOKUP
////////////////////
]]--

-- Persisting the event name's hash rather than a table index means reordering
-- or adding entries in names.lua doesn't invalidate an existing save.
local nameByEventHash = {}
local hashByName = {}

do
    local collisions = {}
    for eventName, displayName in pairs(nl.fixed or {}) do
        local h = hash_string(eventName)
        if nameByEventHash[h] and nameByEventHash[h] ~= displayName then
            collisions[#collisions + 1] = eventName
        end
        nameByEventHash[h] = displayName
        hashByName[displayName] = h
    end
    for _, eventName in ipairs(collisions) do
        print("[named_locations] hash collision on fixed event '"..eventName..
              "' -- rename one of the colliding entries")
    end
end

--[[
////////////////////
PERSISTED PINS
////////////////////
]]--

local function pin_var(i, suffix)
    return "nl_pin_"..i.."_"..suffix
end

local function read_saved_pins(stamp)
    local pv = Hyperspace.playerVariables
    local saved = {}
    if pv.nl_pin_seed ~= stamp then return saved end
    for i = 1, PIN_SLOTS do
        local key = unpack_coords(pv[pin_var(i, "loc")])
        local displayName = nameByEventHash[pv[pin_var(i, "evt")]]
        if key and displayName then saved[key] = displayName end
    end
    return saved
end

local function clear_saved_pins(stamp)
    local pv = Hyperspace.playerVariables
    pv.nl_pin_seed = stamp
    for i = 1, PIN_SLOTS do
        pv[pin_var(i, "loc")] = 0
        pv[pin_var(i, "evt")] = 0
    end
end

-- Called while standing at a pinned beacon. Visiting is what eventually
-- replaces the beacon's event, so this is the moment the name has to be
-- written down if it's going to survive a later reload.
local function save_pin(loc, displayName)
    local eventHash = hashByName[displayName]
    if not eventHash then return end

    local x, y = beacon_coords(loc)
    local packed = pack_coords(x, y)
    if packed == 0 then return end

    local pv = Hyperspace.playerVariables
    local free = nil
    for i = 1, PIN_SLOTS do
        local slot = pv[pin_var(i, "loc")]
        if slot == packed then return end
        if slot == 0 and not free then free = i end
    end

    if not free then
        print("[named_locations] all "..PIN_SLOTS.." pin slots used this sector; "..
              "'"..displayName.."' will not survive a reload")
        return
    end
    pv[pin_var(free, "loc")] = packed
    pv[pin_var(free, "evt")] = eventHash
end

--[[
////////////////////
NAME ASSIGNMENT
////////////////////
]]--

local function sector_type()
    local ok, sectorType = pcall(function()
        return Hyperspace.App.world.starMap.currentSector.description.type
    end)
    if ok and sectorType then return tostring(sectorType) end
    return ""
end

-- Asks the game how tall a name renders, rather than counting characters --
-- the font is proportional, so "Willow Reach" and "MMMMMM MMMMM" are the same
-- length and nothing like the same width.
-- Fake bold's second pass lands 1px right, so wrap 1px early to keep both
-- passes breaking in the same place and inside the box.
local function text_width(fakeBold)
    return BOX_WIDTH - 2*PAD_X - (fakeBold and 1 or 0)
end

local oneLineHeight = nil
local function fits_one_line(name)
    local ok, result = pcall(function()
        local textWidth = text_width(FAKE_BOLD)
        if not oneLineHeight then
            oneLineHeight = Graphics.freetype.easy_measurePrintLines(
                FONT_SIZE, 0, 0, textWidth, "X").y
        end
        return Graphics.freetype.easy_measurePrintLines(
            FONT_SIZE, 0, 0, textWidth, name).y <= oneLineHeight
    end)
    -- If the measurement is unavailable, don't filter anything out.
    if not ok then return true end
    return result
end

local GREEK = {
    "Alpha", "Beta", "Gamma", "Delta", "Epsilon", "Zeta", "Eta", "Theta",
    "Iota", "Kappa", "Lambda", "Mu", "Nu", "Xi", "Omicron", "Pi",
    "Rho", "Sigma", "Tau", "Upsilon", "Phi", "Chi", "Psi", "Omega",
}

local function roman(n)
    local out = ""
    for _, pair in ipairs({ {10, "X"}, {9, "IX"}, {5, "V"}, {4, "IV"}, {1, "I"} }) do
        while n >= pair[1] do out, n = out..pair[2], n - pair[1] end
    end
    return out
end

local function random_suffix(rand)
    local w = SUFFIX_WEIGHTS
    local roll = rand(math.max(1, w.roman + w.number + w.greek))
    if roll <= w.roman then return roman(rand(math.min(ROMAN_MAX, 39))) end
    if roll <= w.roman + w.number then return tostring(rand(NUMBER_MAX)) end
    return GREEK[rand(#GREEK)]
end

-- True if `word` already appears as a whole word in `name`, so we never make
-- "Alpha Alpha" or "Rift Rift".
local function has_word(name, word)
    for w in name:gmatch("%S+") do if w == word then return true end end
    return false
end

-- "exit", "store", an environment ("star", "nebula", ...), or nil for anything
-- else or not yet mapped.
local function beacon_environment(loc) return nil end
---[[ENV
-- The game hands the number over as a float (5.0); a whole number is turned
-- into an integer so table lookups never depend on how floats are keyed.
local function environment_code(loc)
    local ok, code = pcall(function() return loc.event.environment end)
    if ok and type(code) == "number" and code == math.floor(code) then
        return math.floor(code)
    end
end

-- True only for a real boolean true: anything else -- nil, a number, an
-- unreadable field -- is "don't know", never "yes".
local function game_flag(read)
    local ok, value = pcall(read)
    return ok and value == true
end

-- MV's star-like hazards are marked by a triggered event on the beacon's event
-- rather than by any environment field, so ask the events parser what that
-- event carries. This reads a beacon we are not standing at, which is why it
-- can't use MV's live loc_environment_* player variables -- those describe the
-- current beacon only, and every beacon in the sector is named at once.
local function triggered_environment(eventName)
    local parser = Hyperspace.CustomEventsParser.GetInstance()
    local customEvent = parser and parser:GetCustomEvent(eventName)
    if not customEvent then return nil end
    for id in vter(customEvent.triggeredEvents) do
        local def = Hyperspace.TriggeredEventDefinition.defs[id]
        local env = def and ENV_BY_TRIGGERED_EVENT[def.event]
        if env then return env end
    end
end

local function beacon_environment(loc)
    -- The sector exit beats everything, a store included: loc.beacon is a map
    -- flag, not an event, so an exit keeps its word however its event changes.
    local okExit, isExit = pcall(function() return loc.beacon end)
    if okExit and isExit == true then return "exit" end
    local okName, eventName = pcall(function() return loc.event.eventName end)
    if okName and type(eventName) == "string" then
        local okTrig, env = pcall(triggered_environment, eventName)
        if okTrig and env then return env end
        local known = (nl.eventEnv or {})[eventName]
        if known then return known end
        for prefix, prefixEnv in pairs(ENV_BY_EVENT_PREFIX) do
            if eventName:sub(1, #prefix) == prefix then return prefixEnv end
        end
    end
    -- Read off the game: see ENV_BY_CODE. A store first, as in the table.
    if game_flag(function() return loc.event.store end) then return "store" end
    local code = environment_code(loc)
    local byCode = code ~= nil and ENV_BY_CODE[code]
    if byCode then return byCode end
    if game_flag(function() return loc.nebula end) then return "nebula" end
    return nil
end
--ENV]]

-- Hands out names one at a time, never repeating. Bases are walked in shuffled
-- order so every base is used once before any repeats; a second word or a
-- numeral suffix is then rolled on top.
local function make_allocator(rand, taken)
    local bases = shuffled(nl.bases or {}, rand)
    -- A beacon's environment (or store, or exit) may have a second-word list of
    -- its own. Such a beacon always takes a word from it -- the word is the
    -- point of the list (user's choice, 2026-09-14). nil = no list of its own,
    -- so the beacon rolls from the general list like any other.
    local function own_list(env) return nil end
    ---[[ENV
    local function own_list(env)
        local list = env and (nl.secondsByEnv or {})[env]
        if list and #list > 0 then return list end
    end
    --ENV]]
    local bi = 0

    -- nil when a forced word can't be added (it repeats the base's own word).
    local function next_candidate(forceSuffix, seconds, forceWord)
        bi = (bi % #bases) + 1
        local name = bases[bi]
        local part
        if forceWord then
            part = seconds[rand(#seconds)]
            if has_word(name, part) then return nil end
        elseif forceSuffix then
            part = random_suffix(rand)
        elseif rand(100) <= SECOND_PART_CHANCE then
            if rand(100) <= NUMERAL_SHARE then
                part = random_suffix(rand)
            elseif #seconds > 0 then
                part = seconds[rand(#seconds)]
            end
        end
        if part and not has_word(name, part) then name = name.." "..part end
        return name
    end

    local exhaustedLogged = false
    return function(env)
        if #bases == 0 then return nil end
        -- Bounded because a small base list can keep producing names already
        -- taken. After one full pass through the bases every candidate gets a
        -- suffix, which is what lets a short list cover a large sector.
        local own = own_list(env)
        for attempt = 1, 60 do
            -- An own-list beacon keeps its word through the relaxed-fit attempts
            -- too, and only falls back to the usual roll for the last few rather
            -- than go unnamed.
            local forceWord = own ~= nil and attempt <= 50
            local candidate = next_candidate(attempt > #bases and not forceWord,
                                             own or nl.seconds or {}, forceWord)
            -- Insist on a one-line fit at first, then relax, so a sector whose
            -- pool is mostly long names still gets every beacon named.
            local requireFit = FIT_SINGLE_LINE and attempt <= 45
            if candidate and not taken[candidate]
                    and (not requireFit or fits_one_line(candidate)) then
                taken[candidate] = true
                return candidate
            end
        end
        if not exhaustedLogged then
            exhaustedLogged = true
            print("[named_locations] ran out of unused names; "..
                  "add entries to names/firstwords.txt to cover every beacon")
        end
        return nil
    end
end

local nameCache = nil
local pinCache = nil
-- Jumps to the exit, per beacon. A sector's connections never change while you
-- are in it, so this is computed once per beacon and dropped with the names.
local exitCache = nil
-- Whether this sector has had its one second naming pass (see current_name),
-- and whether the last naming threw.
local retried = false
local lastNamingFailed = false
local cachedWorldLevel = nil
local cachedBeaconCount = nil

-- One sector's map once hid the box for that entire sector (2026-09-13, cause
-- still unknown): an error while naming it was retried, and re-thrown, every
-- frame. So each stage below fails on its own -- the error is logged once and
-- naming carries on without that part.
local reported = {}
-- The debug readout shows this on screen: which log file print() reaches in
-- game is still unconfirmed, so an error there may never be seen.
local lastReport, lastReportAt, errorFrames = nil, nil, 0

-- Wall-clock seconds, or nil without the os library. Not os.clock: that is
-- CPU time, which runs far slower than real time in a game that isn't busy.
local function clock()
    local ok, t = pcall(os.time)
    if ok and type(t) == "number" then return t end
end

local function report(what, err)
    local line = "[named_locations] "..what.." failed: "..tostring(err)
    if reported[line] then return end
    reported[line] = true
    lastReport, lastReportAt, errorFrames = line, clock(), 0
    print(line)
end

local function traceback(err)
    if debug and debug.traceback then return debug.traceback(tostring(err), 2) end
    return tostring(err)
end

-- Is this part of the mod switched on? See SETTINGS. An unreadable setting is
-- never a reason to hide the mod, so it fails to on, and says so once rather
-- than once a frame -- the same shape as the fleet flag's reader.
local settingReported = {}
local function setting(key)
    local s = SETTINGS[key]
    if not s then return true end
    local ok, value = pcall(function() return Hyperspace.metaVariables[s.var] end)
    if not ok then
        if not settingReported[key] then
            settingReported[key] = true
            report("reading the "..s.label.." setting", value)
        end
        return true
    end
    return value ~= SETTING_OFF
end

local function rebuild_names()
    nameCache = {}
    pinCache = {}
    exitCache = {}

    -- Mark the sector done before anything can throw, so a failure is reported
    -- once instead of retried every frame.
    local starMap = Hyperspace.App.world.starMap
    cachedWorldLevel = starMap.worldLevel
    cachedBeaconCount = starMap.locations:size()

    -- A beacon we can't read is left unnamed rather than sinking the rest.
    -- Coordinates must be true integers: NaN or infinity would break the sort
    -- or the hash.
    local beacons = {}
    for loc in vter(starMap.locations) do
        local ok, x, y = pcall(beacon_coords, loc)
        if ok and math.type(x) == "integer" and math.type(y) == "integer" then
            beacons[#beacons + 1] = { loc = loc, x = x, y = y, key = x..","..y }
        else
            report("reading a beacon in sector "..tostring(cachedWorldLevel),
                   ok and ("bad coordinates "..tostring(x)..","..tostring(y)) or x)
        end
    end
    if #beacons == 0 then return end

    -- Sort into a canonical order so assignment doesn't depend on the order the
    -- game happens to hand us the beacons in.
    table.sort(beacons, function(a, b)
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)

    -- Seeding on the whole beacon layout is what makes names differ between
    -- runs: sector 3 is laid out differently every time. It doubles as a
    -- fingerprint telling us whether saved pins belong to this sector.
    local seed = mix(FNV_OFFSET, starMap.worldLevel)
    seed = mix_string(seed, sector_type())
    for _, b in ipairs(beacons) do
        seed = mix(seed, b.x)
        seed = mix(seed, b.y)
    end
    local stamp = seed & SIGNED_MASK

    -- A stamp mismatch means these pins belong to some other sector or run.
    -- Pins are an extra: if they can't be read, name the sector without them.
    local okPins, saved = pcall(function()
        local s = read_saved_pins(stamp)
        if Hyperspace.playerVariables.nl_pin_seed ~= stamp then clear_saved_pins(stamp) end
        return s
    end)
    if not okPins then
        report("reading saved pins", saved)
        saved = {}
    end

    -- Read the live events first. Multiverse relocates some quest events when a
    -- sector loads (see MV events.lua), so scanning fresh every rebuild is what
    -- keeps us correct regardless of what ran before us.
    for _, b in ipairs(beacons) do
        local ok, eventName = pcall(function() return b.loc.event.eventName end)
        if ok and eventName then
            local displayName = (nl.fixed or {})[eventName]
            if displayName then pinCache[b.key] = displayName end
        end
    end

    -- Saved pins fill in beacons whose event has since been replaced.
    for key, displayName in pairs(saved) do
        if not pinCache[key] then pinCache[key] = displayName end
    end

    -- Pinned names are spoken for and must not also come out of the pool.
    local taken = {}
    for _, displayName in pairs(pinCache) do taken[displayName] = true end

    local nextName = make_allocator(seeded_random(seed), taken)
    for _, b in ipairs(beacons) do
        if pinCache[b.key] then
            nameCache[b.key] = pinCache[b.key]
        else
            local ok, name = pcall(function() return nextName(beacon_environment(b.loc)) end)
            if ok then nameCache[b.key] = name else report("naming a beacon", name) end
        end
    end
end

-- Returns the name of the beacon the player is currently at, or nil.
function nl.current_name()
    if not Hyperspace.App.world.bStartedGame then return nil end

    local starMap = Hyperspace.App.world.starMap
    local loc = starMap.currentLoc
    if not loc then return nil end

    if not nameCache
        or cachedWorldLevel ~= starMap.worldLevel
        or cachedBeaconCount ~= starMap.locations:size() then
        retried = false
        local ok, err = xpcall(rebuild_names, traceback)
        lastNamingFailed = not ok
        if not ok then report("naming sector "..tostring(starMap.worldLevel), err) end
    end

    local okKey, key = pcall(beacon_key, loc)
    if not okKey then return nil end
    -- A beacon missing from a sector that named cleanly means the map changed
    -- afterwards (MV can move beacons -- her-sector.lua does). Name it again,
    -- once per sector. Never after a naming that threw: that would bring back
    -- the retry-every-frame failure of 2026-09-13.
    if nameCache and nameCache[key] == nil and not retried and not lastNamingFailed then
        retried = true
        local ok, err = xpcall(rebuild_names, traceback)
        lastNamingFailed = not ok
        if not ok then report("naming sector "..tostring(starMap.worldLevel), err) end
    end
    local displayName = nameCache and nameCache[key]
    if displayName and pinCache[key] then
        local ok, err = pcall(save_pin, loc, displayName)
        if not ok then report("saving a pin", err) end
    end
    return displayName
end

-- Loading a save can land us on a different map with the same sector index and
-- beacon count, so drop the cache outright rather than trusting the check above.
-- Rebuilding is lazy, which also means it happens after Multiverse's own load
-- handlers have finished moving quest events around.
local function invalidate()
    nameCache = nil
    pinCache = nil
    exitCache = nil
    retried = false
end
mods.multiverse.on_load_game(invalidate)
mods.multiverse.on_new_game(invalidate)

-- Maps FTL's per-beacon environment numbers to what they mean. Once you've
-- arrived the game knows for certain what's here -- MV reads the same live
-- fields (see value-trackers.lua) -- so log that beside the beacon's number.
---[[ENV
if LOG_ENVIRONMENTS then
    local lastLogged = nil
    script.on_internal_event(Defines.InternalEvents.POST_CREATE_CHOICEBOX, function()
        local ok, err = pcall(function()
            local starMap = Hyperspace.App.world.starMap
            local loc = starMap.currentLoc
            if not loc then return end
            local where = starMap.worldLevel..":"..beacon_key(loc)
            if where == lastLogged then return end
            lastLogged = where

            local space = Hyperspace.App.world.space
            local function field(read)
                local okField, value = pcall(read)
                return okField and tostring(value) or "?"
            end
            print(string.format(
                "[named_locations] env code=%s target=%s | live: sun=%s asteroids=%s nebula=%s | event=%s list=%s",
                field(function() return loc.event.environment end),
                field(function() return loc.event.environmentTarget end),
                field(function() return space.sunLevel end),
                field(function() return space.asteroidGenerator.bRunning end),
                field(function() return space.bNebula end),
                field(function() return loc.event.eventName end),
                beacon_environment(loc) or "default"))
        end)
        if not ok then print("[named_locations] env log failed: "..tostring(err)) end
    end)
end
--ENV]]

--[[
////////////////////
RENDERING
////////////////////
]]--

-- The player ship's screen origin. Read through combatControl the same way
-- Lightweight Lua's mouse helpers do (see ll_scripts/utils.lua).
local function ship_position()
    local ok, pos = pcall(function()
        return Hyperspace.Global.GetInstance():GetCApp().gui.combatControl.playerShipPosition
    end)
    if ok and pos then return pos.x, pos.y end
    return nil
end

local function anchor_position()
    if ANCHOR_TO_SHIP then
        local shipX, shipY = ship_position()
        if shipX then return shipX + OFFSET_X, shipY + OFFSET_Y end
    end
    return ABS_X, ABS_Y
end

-- easy_printAutoNewlines wraps for us but pins every line to the same edge;
-- easy_printCenter centres on a point but doesn't wrap. So to centre a name we
-- do the wrapping ourselves and hand it one whole line at a time. Words are
-- added while the result still measures one line tall -- the same test the fit
-- filter uses, so it agrees with the game's own metrics rather than guessing.
local function wrap_lines(text)
    local lines, line = {}, nil
    for word in text:gmatch("%S+") do
        local candidate = line and (line.." "..word) or word
        if line and not fits_one_line(candidate) then
            lines[#lines + 1] = line
            line = word
        else
            line = candidate
        end
    end
    if line then lines[#lines + 1] = line end
    return lines
end

-- totalHeight is the game's own measurement of the whole wrapped name, so
-- dividing it by the line count gives the line spacing the box was sized for.
local function print_centered(fontSize, x, y, width, text, fakeBold, totalHeight)
    local lines = wrap_lines(text)
    if #lines == 0 then return false end
    local centerX = math.floor(x + width / 2)
    local advance = totalHeight / #lines
    for i, line in ipairs(lines) do
        local lineY = y + math.floor(advance * (i - 1))
        Graphics.freetype.easy_printCenter(fontSize, centerX, lineY, line)
        if fakeBold then
            Graphics.freetype.easy_printCenter(fontSize, centerX + 1, lineY, line)
        end
    end
    return true
end

local function print_name(fontSize, x, y, width, text, fakeBold, totalHeight)
    if CENTER_TEXT then
        -- A missing easy_printCenter or an unmeasurable name must not lose the
        -- name entirely; fall back to the plain wrapped print.
        local ok, printed = pcall(print_centered, fontSize, x, y, width, text,
                                  fakeBold, totalHeight)
        if ok and printed then return end
    end
    Graphics.freetype.easy_printAutoNewlines(fontSize, x, y, width, text)
    if fakeBold then
        Graphics.freetype.easy_printAutoNewlines(fontSize, x + 1, y, width, text)
    end
end

-- The box's frame: FTL's stock art redrawn at half scale by dev/gen_frames.py,
-- one image per height since only the height ever changes. Each image carries
-- its glow margin, so the white line's top-left sits GLOW_MARGIN in from its
-- corner. 100px covers four wrapped lines; anything taller is clamped.
-- What dev/gen_frames.py ships (HEIGHTS there). The floor is where the 6px
-- corner cuts leave no flat side left; 20 still has 8px of one.
local FRAME_MIN_HEIGHT, FRAME_MAX_HEIGHT = 20, 100
local frames = {}
-- kind picks the art: "small" (default, the name box, every height), "compass"
-- (the compass, help pane and divider baked in) or "hover" (the same width with
-- no pane, for the hover name box). The last two exist at CONN_HEIGHT only.
local function draw_frame(x, y, height, kind)
    -- The game measures text in floats, and Lua turns even a whole float into
    -- "32.0" -- which names a file that doesn't exist, so the box silently
    -- vanished while the text still drew. Round up to a true integer first.
    height = math.ceil(math.max(FRAME_MIN_HEIGHT, math.min(FRAME_MAX_HEIGHT, height)))
    local path = string.format("named_locations/frame_%s_%d.png", kind or "small", height)
    if not frames[path] then
        frames[path] = Hyperspace.Resources:CreateImagePrimitiveString(
            path, -GLOW_MARGIN, -GLOW_MARGIN, 0, Graphics.GL_Color(1, 1, 1, 1), 1, false)
    end
    Graphics.CSurface.GL_PushMatrix()
    Graphics.CSurface.GL_Translate(x, y, 0)
    Graphics.CSurface.GL_RenderPrimitive(frames[path])
    Graphics.CSurface.GL_PopMatrix()
end

-- A name in its frame, with the frame's bright line at x,y, in the given font
-- and colour. Returns the box's height. The name box and NAME_CARD both draw
-- through here, so the card shows exactly what the box would.
local function draw_named_frame(x, y, name, fontSize, colour)
    local textWidth = text_width(FAKE_BOLD)
    local textHeight = Graphics.freetype.easy_measurePrintLines(fontSize, 0, 0, textWidth, name).y
    local height = math.max(textHeight + 2*PAD_Y, MIN_BOX_HEIGHT)
    -- Text is placed against the bright line, not the draw coordinate, so it
    -- stays inside the box however FRAME_OFFSET is tuned. Rounded to the
    -- nearest pixel rather than always down: an odd gap used to lose its half
    -- pixel upwards, on top of the optical lift NAME_TEXT_DY corrects.
    local textY = y + math.floor((height - textHeight) / 2 + 0.5) + NAME_TEXT_DY

    draw_frame(x - FRAME_OFFSET, y - FRAME_OFFSET, height)
    pcall(Graphics.CSurface.GL_SetColor, Graphics.GL_Color(colour[1], colour[2], colour[3], colour[4]))
    -- Reset to white even if printing fails, or everything drawn after it --
    -- the compass included -- inherits the tint.
    local ok, err = pcall(print_name, fontSize, x + PAD_X, textY, textWidth, name, FAKE_BOLD, textHeight)
    pcall(Graphics.CSurface.GL_SetColor, Graphics.GL_Color(1, 1, 1, 1))
    if not ok then error(err, 0) end
    return height
end

-- Has the rebel fleet reached this beacon? Location.dangerZone, read fresh --
-- never cached, the fleet moves while you are in the sector. Guarded on its
-- own so a Hyperspace without the field costs the fleet marks and nothing
-- else, and reported once rather than once per connection per frame (the
-- 2026-09-13 lesson).
local fleetReadable = true
local function in_fleet(loc)
    if not fleetReadable then return false end
    local ok, value = pcall(function() return loc.dangerZone end)
    if not ok then
        fleetReadable = false
        report("reading the fleet flag", value)
        return false
    end
    return value == true
end

-- One dot per connection: its left edge as an offset in pixels from the left of
-- the ribbon's interior, its size, colour, and whether it is behind you.
-- Bearing is measured from straight ahead (+x) and mapped linearly onto the
-- width, so -180 degrees puts the dot's centre at the left edge, 0 at the
-- middle and +180 at the right.
local function connection_dots(loc, width, sizes, gap)
    local dots = {}
    local ok, err = pcall(function()
        local fromX, fromY = beacon_coords(loc)
        for other in vter(loc.connectedLocations) do
            local toX, toY = beacon_coords(other)
            local dx, dy = toX - fromX, toY - fromY
            -- Two beacons on the same spot have no bearing; skip rather than
            -- letting atan2(0,0) decide one for us.
            if dx ~= 0 or dy ~= 0 then
                local bearing = math.atan(dy, dx)          -- -pi .. pi
                local colour = CONN_COLOUR_UNVISITED
                if other.beacon then
                    colour = CONN_COLOUR_EXIT
                elseif (other.visited or 0) > 0 then
                    colour = CONN_COLOUR_VISITED
                end
                dots[#dots + 1] = {
                    loc = other,
                    centre = ((bearing / math.pi) + 1) / 2 * (width - 1),
                    colour = colour,
                    behind = dx < 0,
                    distance = dx*dx + dy*dy,
                    fleet = CONN_FLEET_MARK and in_fleet(other) or false,
                }
            end
        end
    end)
    if not ok then
        report("reading connections", err)
        return {}
    end

    -- Size by distance rank, equal distances sharing a rank.
    local distances = {}
    for i, dot in ipairs(dots) do distances[i] = dot.distance end
    table.sort(distances)
    local rankOf, ranks = {}, 0
    for _, d in ipairs(distances) do
        if not rankOf[d] then ranks = ranks + 1; rankOf[d] = ranks end
    end
    for _, dot in ipairs(dots) do
        local t = ranks > 1 and (rankOf[dot.distance] - 1) / (ranks - 1) or 0
        -- The rank index is kept as well as the size: the fleet glyph is sized
        -- by rank too, and RIBBON_CARD hands this function other size sets.
        dot.rank = 1 + math.floor(t * (#sizes - 1) + 0.5)
        dot.size = sizes[dot.rank]
        dot.x = math.max(0, math.min(width - dot.size,
                                     math.floor(dot.centre - dot.size / 2 + 0.5)))
    end

    -- Nudge apart anything that would overlap, left to right, keeping every
    -- dot inside the ribbon.
    table.sort(dots, function(a, b) return a.x < b.x end)
    for i = 2, #dots do
        local clear = dots[i-1].x + dots[i-1].size + gap
        if dots[i].x < clear then
            dots[i].x = math.min(clear, width - dots[i].size)
        end
    end
    return dots
end

-- The mouse's screen position, or nil if it can't be read.
local function mouse_xy()
    local ok, x, y = pcall(function()
        local p = Hyperspace.Mouse.position
        return p.x, p.y
    end)
    if ok and type(x) == "number" and type(y) == "number" then return x, y end
end

-- Returns the number of dots drawn and the beacon under the mouse, if any.
local function draw_connections(anchorX, anchorY, sizes, gap)
    local loc = Hyperspace.App.world.starMap.currentLoc
    if not loc then return end
    sizes, gap = sizes or CONN_DOT_SIZES, gap or CONN_MIN_GAP

    -- anchorX is the dot pane's left edge, as it was when the ribbon was its own
    -- box; the frame is the whole compass, which starts HELP_WIDTH +
    -- RIBBON_INSET further left.
    draw_frame(anchorX - HELP_WIDTH - RIBBON_INSET - FRAME_OFFSET,
               anchorY - FRAME_OFFSET, CONN_HEIGHT, "compass")

    local width = RIBBON_WIDTH - 2*PAD_X
    local left = anchorX + PAD_X

    if CONN_CENTRE_TICK then
        local t = CONN_COLOUR_TICK
        Graphics.CSurface.GL_DrawRect(
            left + math.floor((width - 1) / 2), anchorY + 5, 1, CONN_HEIGHT - 10,
            Graphics.GL_Color(t[1], t[2], t[3], t[4]))
    end

    local dots = connection_dots(loc, width, sizes, gap)
    for _, dot in ipairs(dots) do
        local c = dot.colour
        local colour = Graphics.GL_Color(c[1], c[2], c[3], c[4])
        local x, s = left + dot.x, dot.size
        -- Each size centred on the ribbon's middle line on its own.
        local y = anchorY + math.floor((CONN_HEIGHT - s) / 2)
        if dot.fleet then
            -- An exclamation mark in place of the dot: stem, a 1px gap, then
            -- the point. Height and stem width both come from the distance
            -- rank; clamped so a size set longer than the tables still draws.
            local r = math.max(1, math.min(dot.rank or 1, #CONN_FLEET_HEIGHTS))
            local h, w = CONN_FLEET_HEIGHTS[r], CONN_FLEET_WIDTHS[r]
            -- Centred on the dot's own span, never wider than it.
            local gx = x + math.floor((s - w) / 2)
            local gy = anchorY + math.floor((CONN_HEIGHT - h) / 2)
            Graphics.CSurface.GL_DrawRect(gx, gy, w, h - 2, colour)
            Graphics.CSurface.GL_DrawRect(gx, gy + h - 1, w, 1, colour)
        elseif dot.behind then
            -- A 1px outline, so the frame shows through the middle.
            Graphics.CSurface.GL_DrawRect(x, y, s, 1, colour)
            Graphics.CSurface.GL_DrawRect(x, y + s - 1, s, 1, colour)
            Graphics.CSurface.GL_DrawRect(x, y + 1, 1, s - 2, colour)
            Graphics.CSurface.GL_DrawRect(x + s - 1, y + 1, 1, s - 2, colour)
        else
            Graphics.CSurface.GL_DrawRect(x, y, s, s, colour)
        end
    end

    -- The dot under the mouse: its span plus HOVER_SLOP either side, anywhere
    -- in the ribbon's height. Where targets overlap, the nearest centre wins.
    local hovered, best = nil, nil
    local mx, my = mouse_xy()
    if mx and my >= anchorY and my < anchorY + CONN_HEIGHT then
        for _, dot in ipairs(dots) do
            local x0 = left + dot.x
            if mx >= x0 - HOVER_SLOP and mx < x0 + dot.size + HOVER_SLOP then
                local off = math.abs(mx - (x0 + dot.size / 2))
                if not best or off < best then hovered, best = dot.loc, off end
            end
        end
    end
    return #dots, hovered
end

-- Dots the real ribbon drew this frame, or nil if it didn't draw -- for the
-- debug readout.
local ribbonDrawn = nil

-- Debug build only ----------------------------------------------------------

-- The game measures in floats, and a float where an integer is meant has taken
-- the box out before (see draw_frame). Debug drawing gets the same treatment.
local function dbg_int(v) return math.floor((tonumber(v) or 0) + 0.5) end

-- Where the box resolved this frame, the ship origin it hangs off, and the
-- absolute screen coordinate under the cursor. Hover the spot you want the box
-- moved to and read ABS_X/ABS_Y straight off it -- no modifier keys, no devtool.
-- The last error, first line only, on a red plate, for ERROR_SECONDS after it
-- first happened. Returns the y below it.
local function draw_last_error(x, y)
    if not lastReport then return y end
    errorFrames = errorFrames + 1
    local t = clock()
    if t and lastReportAt then
        if t - lastReportAt >= ERROR_SECONDS then return y end
    elseif errorFrames > ERROR_FRAMES then
        return y
    end
    local text = lastReport:match("[^\n]*"):sub(1, 110)
    Graphics.CSurface.GL_DrawRect(x, y, 620, 14, Graphics.GL_Color(0.5, 0, 0, 0.85))
    Graphics.freetype.easy_print(9, x + 2, y, text)
    return y + 16
end

-- One line on the current beacon: the game's raw environment fields and the
-- type the mod picked from them. Star map only, so safe from a render callback.
local function environment_readout()
    local loc = Hyperspace.App.world.starMap.currentLoc
    if not loc then return "env: no current beacon" end
    local function field(read)
        local ok, value = pcall(read)
        return ok and tostring(value) or "?"
    end
    return string.format("env code=%s target=%s store=%s nebula=%s  %s -> %s",
        field(function() return loc.event.environment end),
        field(function() return loc.event.environmentTarget end),
        field(function() return loc.event.store end),
        field(function() return loc.nebula end),
        field(function() return loc.event.eventName end),
        beacon_environment(loc) or "general")
end

local function draw_readout(anchorX, anchorY, height)
    local shipX, shipY = ship_position()
    local mouseText = "unreadable"
    local okMouse, mouse = pcall(function() return Hyperspace.Mouse.position end)
    if okMouse and mouse then
        mouseText = dbg_int(mouse.x)..","..dbg_int(mouse.y)
    end

    local ribbonText = "ribbon off"
    if SHOW_CONNECTIONS then
        ribbonText = ribbonDrawn
            and string.format("ribbon %d,%d drew %d dots", RIBBON_X, RIBBON_Y, ribbonDrawn)
            or "ribbon NOT DRAWN"
    end
    local line = string.format("abs %d,%d  ship %s  mouse %s  %s",
        dbg_int(anchorX), dbg_int(anchorY),
        shipX and (dbg_int(shipX)..","..dbg_int(shipY)) or "unreadable",
        mouseText, ribbonText)

    local x = dbg_int(anchorX - GLOW_MARGIN)
    local y = dbg_int(anchorY + height + GLOW_MARGIN + 4)
    -- Dark plate behind the text so it stays readable over any background.
    Graphics.CSurface.GL_DrawRect(x, y, 420, 14, Graphics.GL_Color(0, 0, 0, 0.7))
    Graphics.freetype.easy_print(9, x + 2, y, line)
    y = y + 16

    -- What the game says about this beacon, next to the type the mod chose --
    -- read the code here against what is on screen to fill in ENV_BY_CODE.
    local okEnv, envLine = pcall(environment_readout)
    Graphics.CSurface.GL_DrawRect(x, y, 420, 14, Graphics.GL_Color(0, 0, 0, 0.7))
    Graphics.freetype.easy_print(9, x + 2, y, okEnv and envLine or "env unreadable")
    y = y + 16

    return draw_last_error(x, y)
end

-- The ribbon again at each RIBBON_CARD_VARIANTS entry, labelled, so one trip to
-- the game settles the dot sizes instead of three.
local function draw_ribbon_card(anchorX, y)
    for _, sizes in ipairs(RIBBON_CARD_VARIANTS) do
        Graphics.freetype.easy_print(9, dbg_int(anchorX - GLOW_MARGIN - 64), dbg_int(y),
            "sizes "..table.concat(sizes, " "))
        draw_connections(anchorX, dbg_int(y), sizes)
        y = y + CONN_HEIGHT + GLOW_MARGIN + 6
    end
end

-- The current name in a real box at every NAME_CARD_SIZES x NAME_CARD_COLOURS
-- pairing, a row per size, each cell under a label plate, so one trip to the
-- game settles how quiet the name should be. Returns the y below it.
local function draw_name_card(anchorX, y, name)
    local colStep = BOX_WIDTH + 2*GLOW_MARGIN + 6
    for _, size in ipairs(NAME_CARD_SIZES) do
        local rowHeight = MIN_BOX_HEIGHT
        for i, v in ipairs(NAME_CARD_COLOURS) do
            local cellX = anchorX + (i - 1) * colStep
            local c = v.colour
            local label = size.." "..v.label
            if size == FONT_SIZE and c[1] == NAME_TEXT_COLOUR[1] and c[2] == NAME_TEXT_COLOUR[2]
                    and c[3] == NAME_TEXT_COLOUR[3] then
                label = label.." (now)"
            end
            Graphics.CSurface.GL_DrawRect(cellX - GLOW_MARGIN, y, BOX_WIDTH + 2*GLOW_MARGIN, 14,
                Graphics.GL_Color(0, 0, 0, 0.7))
            Graphics.freetype.easy_print(9, cellX, y, label)
            local height = draw_named_frame(cellX, y + 14 + GLOW_MARGIN, name, size, c)
            rowHeight = math.max(rowHeight, height)
        end
        y = y + 14 + rowHeight + 2*GLOW_MARGIN + 6
    end
    return y
end

-- The name of the beacon a hovered ribbon dot leads to, in a ribbon-sized box
-- under the ribbon, centred like the name box. From the same cache as the name
-- box, pins included, so it always matches what that beacon will be called.
local function draw_hover_label(loc)
    local okKey, key = pcall(beacon_key, loc)
    local name = okKey and nameCache and nameCache[key] or UNNAMED
    local y = RIBBON_Y + CONN_HEIGHT + HOVER_GAP
    draw_frame(COMPASS_X - FRAME_OFFSET, y - FRAME_OFFSET, CONN_HEIGHT, "hover")
    local lineHeight = Graphics.freetype.easy_measurePrintLines(
        FONT_SIZE, 0, 0, COMPASS_WIDTH - 2*PAD_X, "X").y
    Graphics.freetype.easy_printCenter(FONT_SIZE, COMPASS_X + math.floor(COMPASS_WIDTH / 2),
        y + math.floor((CONN_HEIGHT - lineHeight) / 2) + HOVER_TEXT_DY, name)
end

-- How many more jumps to the sector exit: a breadth-first walk out from this
-- beacon over the map's own connections, stopping at the first beacon flagged
-- as the exit -- so where a sector has several, the nearest wins. Returns the
-- count and whether the search finished: nil,true is "no reachable exit" and
-- 0,true "you are standing on it" (the pane draws EXIT_NONE for both), while
-- nil,false means the map couldn't be read and the answer isn't worth keeping.
--
-- Unreadable connections are not reported here on purpose: the ribbon walks the
-- same vector a moment earlier and reports it, and the 2026-09-13 lesson is
-- that one fault must not turn into a line per frame per reader.
local function jumps_to_exit(loc)
    if loc.beacon then return 0, true end
    local okKey, key = pcall(beacon_key, loc)
    if not okKey then return nil, false end
    local found = nil
    local ok = pcall(function()
        local seen, frontier, distance = { [key] = true }, { loc }, 0
        while #frontier > 0 and distance < EXIT_SEARCH_LIMIT do
            distance = distance + 1
            local nextRing = {}
            for _, node in ipairs(frontier) do
                for other in vter(node.connectedLocations) do
                    local okOther, otherKey = pcall(beacon_key, other)
                    if okOther and not seen[otherKey] then
                        seen[otherKey] = true
                        -- Found on the ring we are expanding into, so this
                        -- distance is the shortest there is.
                        if other.beacon then found = distance; return end
                        nextRing[#nextRing + 1] = other
                    end
                end
            end
            frontier = nextRing
        end
    end)
    if not ok then return nil, false end
    return found, true
end

-- The number in the compass's exit pane, and FTL's own tooltip while the mouse
-- is over that pane. Like the "?", the pane itself is part of the compass
-- frame; only the text is drawn here.
local function draw_exit_pane(loc)
    local okKey, key = pcall(beacon_key, loc)
    local jumps
    if okKey and exitCache then
        jumps = exitCache[key]
        if jumps == nil then
            local found, searched = jumps_to_exit(loc)
            jumps = found
            -- false, not nil: "searched, found nothing" must not look like
            -- "not searched yet", or every frame would walk the map again.
            -- A search that couldn't read the map isn't cached at all, so it
            -- can answer properly once the map is readable.
            if searched then exitCache[key] = found or false end
        end
        if jumps == false then jumps = nil end
    else
        jumps = jumps_to_exit(loc)
    end

    local text = (jumps and jumps > 0) and tostring(jumps) or EXIT_NONE
    local lineHeight = Graphics.freetype.easy_measurePrintLines(
        FONT_SIZE, 0, 0, COMPASS_WIDTH - 2*PAD_X, "X").y
    local c = EXIT_MARK_COLOUR
    pcall(Graphics.CSurface.GL_SetColor, Graphics.GL_Color(c[1], c[2], c[3], c[4]))
    local markX = EXIT_X + math.floor(EXIT_WIDTH / 2) + EXIT_MARK_DX
    local markY = RIBBON_Y + math.floor((CONN_HEIGHT - lineHeight) / 2) + EXIT_MARK_DY
    Graphics.freetype.easy_printCenter(FONT_SIZE, markX, markY, text)
    if EXIT_MARK_BOLD then
        Graphics.freetype.easy_printCenter(FONT_SIZE, markX + 1, markY, text)
    end
    pcall(Graphics.CSurface.GL_SetColor, Graphics.GL_Color(1, 1, 1, 1))

    local mx, my = mouse_xy()
    if mx and mx >= EXIT_X and mx < EXIT_X + EXIT_WIDTH
            and my >= RIBBON_Y and my < RIBBON_Y + CONN_HEIGHT then
        local gui = Hyperspace.App.gui
        if not (gui.event_pause or gui.menu_pause) then
            Hyperspace.Mouse.tooltip = EXIT_HELP_TEXT
        end
    end
end

-- The "?" in the compass's help pane, and FTL's own tooltip while the mouse is
-- over that pane -- the only thing in the compass that shows one. The pane
-- itself is part of the compass frame, already drawn.
local function draw_help_tab()
    local lineHeight = Graphics.freetype.easy_measurePrintLines(
        FONT_SIZE, 0, 0, COMPASS_WIDTH - 2*PAD_X, "X").y
    -- Muted, as MV tints its text (core.lua:563), then back to white so
    -- nothing drawn after is tinted.
    local c = HELP_MARK_COLOUR
    pcall(Graphics.CSurface.GL_SetColor, Graphics.GL_Color(c[1], c[2], c[3], c[4]))
    local markX = COMPASS_X + math.floor(HELP_WIDTH / 2) + HELP_MARK_DX
    local markY = RIBBON_Y + math.floor((CONN_HEIGHT - lineHeight) / 2) + HELP_MARK_DY
    Graphics.freetype.easy_printCenter(FONT_SIZE, markX, markY, "?")
    if HELP_MARK_BOLD then
        Graphics.freetype.easy_printCenter(FONT_SIZE, markX + 1, markY, "?")
    end
    pcall(Graphics.CSurface.GL_SetColor, Graphics.GL_Color(1, 1, 1, 1))

    local mx, my = mouse_xy()
    if mx and mx >= COMPASS_X and mx < COMPASS_X + HELP_WIDTH
            and my >= RIBBON_Y and my < RIBBON_Y + CONN_HEIGHT then
        local gui = Hyperspace.App.gui
        if not (gui.event_pause or gui.menu_pause) then
            local text = nl.helpText
            if type(text) ~= "string" or text == "" then text = HELP_TEXT end
            Hyperspace.Mouse.tooltip = text
        end
    end
end

-- Whether the current beacon is one of the map's beacons, and its key.
local function current_on_map(starMap)
    local okKey, key = pcall(beacon_key, starMap.currentLoc)
    if not okKey then return false, nil end
    for loc in vter(starMap.locations) do
        local ok, other = pcall(beacon_key, loc)
        if ok and other == key then return true, key end
    end
    return false, key
end

-- Mid-jump there is no beacon to name, so the box stays hidden, as it did
-- before UNNAMED existed -- which otherwise showed "Uncharted" in hyperspace
-- (2026-09-14). MV reads the same flag (events.lua:126).
local function jumping()
    local ok, j = pcall(function() return Hyperspace.ships.player.bJumping end)
    return ok and j == true
end

-- The name box, and only the name box. The name is passed in because deciding
-- whether there is one to draw belongs to the caller -- it is the same decision
-- that used to gate the compass as well. Returns where the box landed, for the
-- debug readout to hang off.
local function draw_name_box(name)
    local anchorX, anchorY = anchor_position()
    local height = draw_named_frame(anchorX, anchorY, name, FONT_SIZE, NAME_TEXT_COLOUR)
    return anchorX, anchorY, height
end

-- The compass, and only the compass: its own frame, the hover label, the "?" and
-- the exit pane. Drawn at its own fixed coordinates, so it needs nothing from
-- the name box -- which is why it can outlive it.
local function draw_compass()
    local ok, result, hovered = pcall(draw_connections, RIBBON_X, RIBBON_Y)
    if ok then ribbonDrawn = result else report("drawing the connections", result) end
    if ok and hovered and HOVER_NAMES then
        local okLabel, errLabel = pcall(draw_hover_label, hovered)
        if not okLabel then report("drawing the hover label", errLabel) end
    end
    -- Drawn last, so the name box, compass and hover box keep their draw
    -- order. It adds no frame of its own -- only the "?" and the tooltip.
    if SHOW_HELP_TAB then
        local okTab, errTab = pcall(draw_help_tab)
        if not okTab then report("drawing the help tab", errTab) end
    end
    if SHOW_EXIT_PANE then
        local loc = Hyperspace.App.world.starMap.currentLoc
        local okExit, errExit = pcall(draw_exit_pane, loc)
        if not okExit then report("drawing the exit pane", errExit) end
    end
end

-- What the two parts genuinely share is this precondition block: the star map
-- open, mid-jump, no run yet, or a beacon that isn't on this sector's map. None
-- of those is about the name, which is why they belong here and not inside
-- either part. Before 2026-09-18 the compass was drawn from inside the name
-- box's own code, past the name box's early returns, so switching the name box
-- off would have taken the compass down with it.
local draw_crew_probe   -- the CREW LOG section, further down
local function draw_box()
    if Hyperspace.App.world.starMap.bOpen or jumping() then return end

    -- No game or no beacon yet is normal, and neither part has anything to say.
    local world = Hyperspace.App.world
    if not (world.bStartedGame and world.starMap.currentLoc) then return end

    local showName = SHOW_NAME_BOX and setting("nameBox")
    local showCompass = SHOW_CONNECTIONS and setting("compass")

    local name = nl.current_name()
    if not name then
        -- A beacon that isn't on the map is the game between sectors -- one
        -- sector's beacon against the other's map. There's nothing to name
        -- there, so stay hidden, as the box always did. This doesn't lean on
        -- bJumping lasting the whole transition. The compass hides too: its
        -- dots would be the wrong sector's connections.
        local okMap, onMap, key = pcall(current_on_map, world.starMap)
        if not (okMap and onMap) then return end
        -- On the map with no name is a real fault: show it, and say so. Worth
        -- reporting even with the name box switched off -- the compass's hover
        -- labels and the pins come from the same naming.
        report("naming this beacon", string.format(
            "no name for beacon %s, which is on the map; map has %d beacons, named with %s",
            tostring(key), world.starMap.locations:size(), tostring(cachedBeaconCount)))
        name = UNNAMED
    end

    local anchorX, anchorY, height
    if showName then anchorX, anchorY, height = draw_name_box(name) end

    ribbonDrawn = nil
    if showCompass then draw_compass() end

    -- The debug extras below hang off the name box's geometry. With the box
    -- switched off there is none, so they fall back to where it would have sat.
    if not anchorX then
        anchorX, anchorY = anchor_position()
        height = MIN_BOX_HEIGHT
    end

    -- Debug extras last, and each on its own pcall: they must never be what
    -- takes the box down.
    if DEBUG_READOUT then
        local ok, below = pcall(draw_readout, anchorX, anchorY, height)
        if not ok then
            report("drawing the readout", below)
        end
        if ok and NAME_CARD then
            local okCard, cardBelow = pcall(draw_name_card, anchorX, below, name)
            if okCard then below = cardBelow else report("drawing the name card", cardBelow) end
        end
        if ok and RIBBON_CARD then
            local okCard, errCard = pcall(draw_ribbon_card, anchorX, below)
            if not okCard then report("drawing the ribbon card", errCard) end
        end
        if ok and CREW_PROBE then
            local okProbe, errProbe = pcall(draw_crew_probe, dbg_int(anchorX - GLOW_MARGIN), below)
            if not okProbe then report("drawing the crew probe", errProbe) end
        end
    elseif SHOW_ERRORS then
        -- Nowhere left to report a failure here, so it is simply skipped.
        pcall(draw_last_error, dbg_int(anchorX - GLOW_MARGIN),
              dbg_int(anchorY + height + GLOW_MARGIN + 4))
    end
end

--[[
////////////////////
CREW LOG
////////////////////
]]--

-- In a function of its own: the main chunk is near Lua's limit of 200 local
-- variables, and this section's would take it over.
local function crew_log_section()

-- A page in the storage menu naming the beacon where each crew member
-- joined or was lost: "Sector 3 - Rankin (Engi), suffocated at Vega Rift III".
--
-- STORING IS THE EXCEPTION HERE, NOT THE RULE. Everywhere else the mod derives
-- names instead of saving them, and a jump log was turned down for that
-- reason. The crew log is the one agreed exception (user, 2026-09-17:
-- "storing is okay in this isolated case"), because a beacon's name can't be
-- derived again once its sector is gone. Don't take it as a precedent.
--
-- It lives in player variables, not a file: the save is the only store that
-- rewinds when the game does, so a reload can't leave entries for crew not yet
-- lost, and two runs can't share one log. The variables are created at runtime
-- and declared nowhere -- they survive a full FTL relaunch (user, 2026-09-18,
-- the debug build's probe).
--
-- One entry is:
--   nl_log_<slot>_n1..4  the crew member's name, 4 characters a variable
--   nl_log_<slot>_s1..4  their species, the same way
--   nl_log_<slot>_p      the beacon's name as a recipe (see encode_place)
--   nl_log_<slot>_w      what happened: joined or lost, and which phrase
-- and nl_log_count counts every entry this run, so the newest is slot
-- (count - 1) % LOG_ENTRIES + 1 and the oldest drop off past LOG_ENTRIES.
--
-- Recipes and phrases are indices into names.lua and crew_joins.lua, so
-- editing names/firstwords.txt, the second-word lists or crew_joins.txt and
-- rebuilding changes what an old save's entries say. That is the same class of
-- thing as beacon types being derived fresh each visit; it is written down
-- here so it is not found by surprise.
local LOG_ENTRIES = 200        -- user, 2026-09-18 ("200 sounds fine for now")
-- Entries on one page of the log. A dialog doesn't scroll; how many lines fit
-- before the text runs off the screen has not been measured -- a guess.
local LOG_PAGE_SIZE = 10
local LOG_TEXT_VARS = 4        -- 16 characters of name, and of species
local LOG_COUNT = "nl_log_count"
-- The log's dialog, in data/events_special_storage.xml.append. Its choices
-- set LOG_STEP and load it again: 0 = the newest page, 1 = older, 2 = newer.
-- Known by its name, or by its placeholder text in case the game reports a
-- different name for an event reached through <loadEvent>.
local LOG_EVENT = "NL_CREW_LOG"
local LOG_PLACEHOLDER = "The crew log could not be read."
local LOG_STEP = "nl_log_step"
-- A departure is only logged once it has lasted this many game ticks, so a
-- crew member who stops counting for a moment and comes straight back (a
-- clone-bay revival did, in the probe) never gets a false entry.
local LOSS_CONFIRM_TICKS = 60

-- How someone was lost. Nothing in the game records why a crew member died and
-- Hyperspace has no death hook, so this is a best guess from where they were
-- and what was happening around them in the last tick they counted (user,
-- 2026-09-18: best guess is fine). Anyone who goes without dying "left the
-- crew" -- MV events remove crew that way too.
--
-- The save stores the situation's number, so this order is fixed: add at the
-- end, never reorder. The words are the user's, in names/crew_losses.txt,
-- generated into nl.lossPhrases -- rewording them never changes what an old
-- entry means. dev/gen_crew_joins.py holds the same list and refuses a
-- crew_losses.txt that misses one.
local LOSS_SITUATIONS = { "left", "died", "suffocated", "burned", "boarders", "boarding", "enemy_ship" }
local LOSS = {}
for i, situation in ipairs(LOSS_SITUATIONS) do LOSS[situation] = i end
local function loss_phrase(index)
    local phrases = nl.lossPhrases or {}
    return phrases[LOSS_SITUATIONS[index] or "left"] or phrases.left or "left the crew"
end
local KIND_JOIN, KIND_LOSS = 1, 2

-- Text in player variables, which hold integers: 4 printable ASCII characters
-- a variable, 7 bits each, the first in the high bits. 0 ends the text.
-- Anything outside printable ASCII (an accent, say) is stored as "?".
local function pack_text(pv, prefix, text, nvars)
    text = tostring(text or "")
    for v = 1, nvars do
        local n = 0
        for c = 1, 4 do
            local b = text:byte((v - 1) * 4 + c) or 0
            if b ~= 0 and (b < 32 or b > 126) then b = 63 end
            n = n * 128 + b
        end
        pv[prefix..v] = n
    end
end

local function unpack_text(pv, prefix, nvars)
    local out = {}
    for v = 1, nvars do
        local n = tonumber(pv[prefix..v]) or 0
        local chars = {}
        for c = 4, 1, -1 do
            chars[c] = n % 128
            n = n // 128
        end
        for c = 1, 4 do
            if chars[c] == 0 then return table.concat(out) end
            out[#out + 1] = string.char(chars[c])
        end
    end
    return table.concat(out)
end

-- A beacon name as one integer: which base, which part after it, and the
-- sector -- the same move pack_coords makes. Every name the allocator makes is
-- a base alone or a base and one part: a second word (from any list), a Roman
-- numeral, a number or a Greek letter. Pinned quest names are stored as their
-- place in nl.fixed's sorted names instead.
local PLACE_BASES = 512        -- base index, 0 = no name
local PLACE_PARTS = 1024       -- part code, below
local PLACE_SECTORS = 64
local PART_ROMAN_MAX = 39      -- codes 1..39 are the Roman numerals I..XXXIX
local PART_NUMBER_BASE = 39    -- codes 40..139 are the numbers 1..100
local PART_NUMBER_MAX = 100
local PART_WORD_BASE = 139     -- codes 140.. are words, see place_tables

local placeTables = nil
local function place_tables()
    if placeTables then return placeTables end
    local t = { baseIndex = {}, partCode = {}, partByCode = {}, fixedNames = {}, fixedIndex = {} }
    for i, b in ipairs(nl.bases or {}) do
        if not t.baseIndex[b] then t.baseIndex[b] = i end
    end
    for n = 1, PART_ROMAN_MAX do
        t.partCode[roman(n)] = n
        t.partByCode[n] = roman(n)
    end
    for n = 1, PART_NUMBER_MAX do
        t.partCode[tostring(n)] = PART_NUMBER_BASE + n
        t.partByCode[PART_NUMBER_BASE + n] = tostring(n)
    end
    -- Words in a fixed order: the general list, each environment's list by
    -- environment name, then the Greek letters. A word in two lists is
    -- stored once.
    local words = {}
    local function add(list)
        for _, w in ipairs(list or {}) do
            if not t.partCode[w] then
                words[#words + 1] = w
                t.partCode[w] = PART_WORD_BASE + #words
                t.partByCode[PART_WORD_BASE + #words] = w
            end
        end
    end
    add(nl.seconds)
    local envs = {}
    for env in pairs(nl.secondsByEnv or {}) do envs[#envs + 1] = env end
    table.sort(envs)
    for _, env in ipairs(envs) do add(nl.secondsByEnv[env]) end
    add(GREEK)
    local seen = {}
    for _, displayName in pairs(nl.fixed or {}) do
        if not seen[displayName] then
            seen[displayName] = true
            t.fixedNames[#t.fixedNames + 1] = displayName
        end
    end
    table.sort(t.fixedNames)
    for i, displayName in ipairs(t.fixedNames) do t.fixedIndex[displayName] = i end
    placeTables = t
    return t
end

-- 0-based sector (worldLevel) and a name, or nil for none.
local function encode_place(name, sector)
    local t = place_tables()
    local s = math.max(0, math.min(PLACE_SECTORS - 1, math.floor(tonumber(sector) or 0)))
    local base, part, fixed = 0, 0, 0
    if name and t.fixedIndex[name] then
        fixed, part = 1, t.fixedIndex[name]
    elseif name then
        -- The longest base the name starts with, then what follows it.
        local best
        for b, i in pairs(t.baseIndex) do
            if (name == b or name:sub(1, #b + 1) == b.." ") and (not best or #b > #best) then
                best = b
            end
        end
        if best and t.baseIndex[best] < PLACE_BASES then
            local rest = name:sub(#best + 2)
            if rest == "" then
                base = t.baseIndex[best]
            elseif t.partCode[rest] and t.partCode[rest] < PLACE_PARTS then
                base, part = t.baseIndex[best], t.partCode[rest]
            end
        end
    end
    return base + PLACE_BASES * (part + PLACE_PARTS * (s + PLACE_SECTORS * fixed))
end

-- The name (nil if none or no longer in the lists) and the 0-based sector.
local function decode_place(recipe)
    local t = place_tables()
    recipe = math.floor(tonumber(recipe) or 0)
    local base = recipe % PLACE_BASES
    recipe = recipe // PLACE_BASES
    local part = recipe % PLACE_PARTS
    recipe = recipe // PLACE_PARTS
    local sector = recipe % PLACE_SECTORS
    local fixed = recipe // PLACE_SECTORS
    if fixed == 1 then return t.fixedNames[part], sector end
    local name = base > 0 and (nl.bases or {})[base] or nil
    if name and part > 0 then
        local word = t.partByCode[part]
        name = word and (name.." "..word) or nil
    end
    return name, sector
end

local crewlog = {}

-- A load, a new game, or the mod seeing a run for the first time: forget the
-- crew as last seen and take them as they are on the next tick. Only a new
-- game logs that first look, as the original crew.
local function log_reset(newGame)
    crewlog.known = nil           -- id -> true, crew counting last tick
    crewlog.info = {}             -- id -> { who, species } read at first sight
    crewlog.ctx = {}              -- id -> circumstances in the last tick they counted
    crewlog.pending = {}          -- id -> a departure waiting LOSS_CONFIRM_TICKS
    crewlog.ticks = 0
    crewlog.beacon = nil          -- sector:beacon of the names below
    crewlog.boxBeacon = nil       -- sector:beacon of the last dialog
    crewlog.names = {}            -- event names seen at this beacon, oldest first
    crewlog.fight = nil           -- how a fight here ended: { situation, mark }
    crewlog.enemyCrewSeen = 0
    crewlog.place = nil           -- this beacon's recipe as of the last tick
    crewlog.startPending = newGame
    crewlog.page = 0
end
log_reset(false)

local function own_ship(id)
    if id == 0 then return Hyperspace.ships.player end
    return Hyperspace.ships.enemy
end

-- Every crew member, wherever they are standing, from the game's one list --
-- LL's crew_change_observer reads the same. Own crew are iShipId 0, boarders
-- included. Membership is the game's own CountForVictory(): not a drone, and
-- alive or waiting in the clone bay. The list keeps the dead, so "left the
-- list" alone never caught a death (user, 2026-09-18).
--
-- Returns own crew counting now, every own crew member still in the list
-- (dead or not) so a departure can say whether they died from this tick's
-- objects -- one kept from an earlier tick may since have been freed -- and
-- how many of the enemy's crew count.
--
-- Read only on ON_TICK, never from a render callback: the probe's first
-- version walked the ships' crew lists while drawing, every frame including
-- mid-jump, and crashed FTL (2026-09-18) -- a jump tears the enemy ship down
-- and a native crash is past any pcall. MV and LL touch crew on ON_TICK only.
local function read_crew()
    local now, present, enemyCrew = {}, {}, 0
    local factory = Hyperspace.Global.GetInstance():GetCrewFactory()
    for crew in vter(factory.crewMembers) do
        if crew.iShipId == 0 then
            local id = crew.extend.selfId
            present[id] = crew
            if crew:CountForVictory() then now[id] = crew end
        elseif crew:CountForVictory() then
            enemyCrew = enemyCrew + 1
        end
    end
    return now, present, enemyCrew
end

local function crew_info(crew)
    local okName, name = pcall(function() return crew:GetName() end)
    -- The species' display name, as the crew screen shows it; its id if that
    -- can't be read.
    local okSpecies, species = pcall(function() return crew.blueprint.desc.title:GetText() end)
    if not (okSpecies and type(species) == "string" and species ~= "") then
        species = tostring(crew.species or "")
    end
    return { who = okName and tostring(name) or "?", species = species }
end

-- What was going on around a crew member this tick, for the cause of death if
-- they don't count next tick. Each part fails on its own.
local function crew_context(crew)
    local ctx = {}
    local okShip, shipId = pcall(function() return crew.currentShipId end)
    ctx.ship = okShip and shipId or 0
    local okFight, fighting = pcall(function() return crew.bFighting end)
    ctx.fighting = okFight and fighting or false
    local okAir, suffocating = pcall(function() return crew.bSuffocating end)
    ctx.suffocating = okAir and suffocating or false
    local okFire, fires = pcall(function()
        return own_ship(ctx.ship):GetFireCount(crew.iRoomId)
    end)
    ctx.fire = okFire and (tonumber(fires) or 0) > 0
    return ctx
end

local function enemy_gone()
    local ok, gone = pcall(function()
        local enemy = Hyperspace.ships.enemy
        return not enemy or enemy.bDestroyed
    end)
    return not ok or gone
end

-- body: this tick's object if they are still in the list, else nil.
local function loss_cause(ctx, body)
    local dead = false
    if body then
        local okHp, hp = pcall(function() return body.health.first end)
        dead = body.bDead or (okHp and tonumber(hp) and tonumber(hp) <= 0) or false
    end
    -- Off our ship, and either gone from the list or the ship they were on is:
    -- left behind on it, or went down with it.
    if ctx and ctx.ship ~= 0 and (not body or enemy_gone()) then return LOSS.enemy_ship end
    if not dead then return LOSS.left end
    if ctx then
        if ctx.suffocating then return LOSS.suffocated end
        if ctx.fire then return LOSS.burned end
        if ctx.ship ~= 0 then return LOSS.boarding end
        if ctx.fighting then return LOSS.boarders end
    end
    return LOSS.died
end

-- Which of crew_joins.txt's phrases an event name calls for, by the rules the
-- file states: whole words split on "_", the earliest line wins. nil if no
-- line matches. Any name the game reports, not only ones that grant crew
-- themselves: SLAVER_FRIENDLY hands crew over through an event it loads, and
-- the game reports SLAVER_FRIENDLY (user, 2026-09-18).
local function join_index(name)
    local words = nl.joinWords
    if not (name and words) then return nil end
    local best
    for word in name:gmatch("[^_]+") do
        local i = words[word:upper()]
        if i and (not best or i < best) then best = i end
    end
    return best
end

local function is_storage_menu(name)
    local prefix = nl.joinStoragePrefix
    return prefix and name and name:sub(1, #prefix) == prefix
end

-- The phrase for a join now, as an index into nl.joinPhrases, and what
-- decided it. Newest first, among the names seen at this beacon since a
-- fight here ended; then how it ended; then the names before that; then
-- whether this is a store; then the fallback. MV's storage menu only counts
-- while it is the newest thing shown -- anything later is a real event.
local function join_phrase_index()
    local situations = nl.joinSituations or {}
    local names = crewlog.names
    if is_storage_menu(names[#names]) then return situations.storage_menu, names[#names] end
    local mark = crewlog.fight and crewlog.fight.mark or #names
    for i = #names, mark + 1, -1 do
        local idx = join_index(names[i])
        if idx then return idx, names[i] end
    end
    if crewlog.fight and situations[crewlog.fight.situation] then
        return situations[crewlog.fight.situation], crewlog.fight.situation
    end
    for i = mark, 1, -1 do
        local idx = join_index(names[i])
        if idx then return idx, names[i] end
    end
    local okHere, here = pcall(function() return Hyperspace.App.world.starMap.currentLoc.event.eventName end)
    if okHere and here and (nl.eventEnv or {})[here] == "store" then
        return situations.store_beacon, "store beacon"
    end
    return situations.fallback, names[#names] or "no event yet"
end

-- The beacon we're at, as a recipe; 0 if it has no name. Asked every tick, so
-- the last answer is kept: encoding searches every base.
local placeMemo = {}
local function current_place()
    local starMap = Hyperspace.App.world.starMap
    local okName, name = pcall(nl.current_name)
    name = okName and name or nil
    local level = starMap.worldLevel
    if placeMemo.name ~= name or placeMemo.level ~= level or not placeMemo.recipe then
        placeMemo.name, placeMemo.level = name, level
        placeMemo.recipe = encode_place(name, level)
    end
    return placeMemo.recipe
end

local function log_write(kind, index, info, place)
    local pv = Hyperspace.playerVariables
    local n = (tonumber(pv[LOG_COUNT]) or 0) + 1
    local prefix = "nl_log_"..((n - 1) % LOG_ENTRIES + 1).."_"
    pack_text(pv, prefix.."n", info.who, LOG_TEXT_VARS)
    pack_text(pv, prefix.."s", info.species, LOG_TEXT_VARS)
    pv[prefix.."p"] = place
    pv[prefix.."w"] = kind + 4 * (index or 0)
    pv[LOG_COUNT] = n
end

-- A new beacon: its own events only, and no fight yet.
local function log_enter_beacon(here)
    if here == crewlog.beacon then return false end
    crewlog.beacon = here
    crewlog.names = {}
    crewlog.fight = nil
    crewlog.enemyCrewSeen = 0
    return true
end

local function here_key()
    local starMap = Hyperspace.App.world.starMap
    return starMap.currentLoc and (starMap.worldLevel..":"..beacon_key(starMap.currentLoc))
end

-- via is what noticed a change: "tick" or "dialog" (an event dialog opening,
-- so a join is filed under the step that granted it, before the next step's
-- name is recorded).
local function log_update(via)
    local world = Hyperspace.App.world
    if not (world and world.bStartedGame) then return end
    local ship = Hyperspace.ships and Hyperspace.ships.player
    if not ship or ship.bJumping or ship.iCustomizeMode == 2 then return end
    crewlog.ticks = crewlog.ticks + (via == "tick" and 1 or 0)

    local here = here_key()
    if here then log_enter_beacon(here) end

    local now, present, enemyCrew = read_crew()

    -- How a fight here ended, for the joins that follow it. The mark is how
    -- many names had been seen, so later names still come first.
    if not crewlog.fight then
        local okEnemy, destroyed = pcall(function()
            local enemy = Hyperspace.ships.enemy
            if enemy then return enemy.bDestroyed == true end
        end)
        local situation
        if okEnemy and destroyed then
            situation = "ship_destroyed"
        elseif okEnemy and destroyed == false and enemyCrew == 0 and crewlog.enemyCrewSeen > 0 then
            situation = "crew_killed"
        end
        if situation then crewlog.fight = { situation = situation, mark = #crewlog.names } end
    end
    if enemyCrew > crewlog.enemyCrewSeen then crewlog.enemyCrewSeen = enemyCrew end

    if not crewlog.known then
        for id, crew in pairs(now) do
            crewlog.info[id] = crew_info(crew)
            if crewlog.startPending then
                log_write(KIND_JOIN, (nl.joinSituations or {}).start, crewlog.info[id], current_place())
            end
        end
        crewlog.startPending = false
    else
        for id, crew in pairs(now) do
            if crewlog.pending[id] then
                -- Back before the departure was confirmed: it never happened.
                crewlog.pending[id] = nil
            elseif not crewlog.known[id] then
                crewlog.info[id] = crewlog.info[id] or crew_info(crew)
                local index = join_phrase_index()
                log_write(KIND_JOIN, index, crewlog.info[id], current_place())
            end
        end
        for id in pairs(crewlog.known) do
            if not now[id] and not crewlog.pending[id] then
                -- The cause and the place are settled now, while the body and
                -- the beacon they went at are still here to read: after a jump
                -- this tick is already at the next beacon, so the place is the
                -- one remembered from the last tick.
                crewlog.pending[id] = {
                    at = crewlog.ticks,
                    cause = loss_cause(crewlog.ctx[id], present[id]),
                    place = crewlog.place or current_place(),
                }
            end
        end
    end
    for id, p in pairs(crewlog.pending) do
        if crewlog.ticks - p.at >= LOSS_CONFIRM_TICKS then
            log_write(KIND_LOSS, p.cause, crewlog.info[id] or { who = "?", species = "" }, p.place)
            crewlog.pending[id] = nil
        end
    end

    local known = {}
    for id, crew in pairs(now) do
        known[id] = true
        crewlog.info[id] = crewlog.info[id] or crew_info(crew)
        crewlog.ctx[id] = crew_context(crew)
    end
    -- Anyone departing keeps their last circumstances until confirmed.
    for id in pairs(crewlog.pending) do known[id] = true end
    crewlog.known = known
    crewlog.place = current_place()
end

-- One entry as a line of the log; k = 1 is the newest.
local function log_line(k)
    local pv = Hyperspace.playerVariables
    local n = tonumber(pv[LOG_COUNT]) or 0
    local prefix = "nl_log_"..((n - k) % LOG_ENTRIES + 1).."_"
    local who = unpack_text(pv, prefix.."n", LOG_TEXT_VARS)
    local species = unpack_text(pv, prefix.."s", LOG_TEXT_VARS)
    local what = tonumber(pv[prefix.."w"]) or 0
    local kind, index = what % 4, what // 4
    local phrase
    if kind == KIND_JOIN then
        phrase = (nl.joinPhrases or {})[index] or "joined the crew"
    else
        phrase = loss_phrase(index)
    end
    local place, sector = decode_place(pv[prefix.."p"])
    return string.format("Sector %d - %s%s, %s at %s", sector + 1,
        who ~= "" and who or "Someone", species ~= "" and (" ("..species..")") or "",
        phrase, place or "an uncharted beacon")
end

local function log_size()
    return math.min(tonumber(Hyperspace.playerVariables[LOG_COUNT]) or 0, LOG_ENTRIES)
end

-- The page's text, 0 = newest. Clamped, so paging past either end shows the
-- end page again.
local function log_page_text(page)
    local size = log_size()
    if size == 0 then
        return "CREW LOG\n\nNo one has joined or left the crew yet this run.", 0
    end
    local pages = (size + LOG_PAGE_SIZE - 1) // LOG_PAGE_SIZE
    page = math.max(0, math.min(pages - 1, page))
    local first = page * LOG_PAGE_SIZE + 1
    local last = math.min(size, first + LOG_PAGE_SIZE - 1)
    local lines = { string.format("CREW LOG - newest first, %d-%d of %d", first, last, size), "" }
    for k = first, last do lines[#lines + 1] = log_line(k) end
    return table.concat(lines, "\n"), page
end

-- For the tests, and for anyone poking at the log from the console.
nl.crewLog = {
    pack_text = pack_text, unpack_text = unpack_text,
    encode_place = encode_place, decode_place = decode_place,
    line = log_line, size = log_size, page_text = log_page_text,
    ENTRIES = LOG_ENTRIES, PAGE_SIZE = LOG_PAGE_SIZE, CONFIRM_TICKS = LOSS_CONFIRM_TICKS,
}

-- The debug build's view of it: the last few event names and log lines.
function draw_crew_probe(x, y)
    local names = {}
    for i = #crewlog.names, math.max(1, #crewlog.names - 3), -1 do names[#names + 1] = crewlog.names[i] end
    local lines = { "events: "..(#names > 0 and table.concat(names, " < ") or "none yet") }
    for k = 1, math.min(4, log_size()) do lines[#lines + 1] = "log "..log_line(k) end
    for _, line in ipairs(lines) do
        Graphics.CSurface.GL_DrawRect(x, y, 620, 14, Graphics.GL_Color(0, 0, 0, 0.7))
        Graphics.freetype.easy_print(9, x + 2, y, line:sub(1, 110))
        y = y + 16
    end
    return y
end

mods.multiverse.on_load_game(function() log_reset(false) end)
mods.multiverse.on_new_game(function()
    Hyperspace.playerVariables[LOG_COUNT] = 0
    log_reset(true)
end)

script.on_internal_event(Defines.InternalEvents.PRE_CREATE_CHOICEBOX, function(event)
    local ok, err = pcall(function()
        -- Look at the crew before this dialog's name is recorded, so a join
        -- from the step before is filed under that step's event. Not on a
        -- beacon's first dialog: that is the arrival, when the new beacon's
        -- ships are still being set up.
        local here = here_key()
        local firstDialog = here ~= crewlog.boxBeacon
        crewlog.boxBeacon = here
        if here then log_enter_beacon(here) end
        if here and not firstDialog then log_update("dialog") end
        local name = event and event.eventName
        if name and name ~= "" then crewlog.names[#crewlog.names + 1] = name end
    end)
    if not ok then report("watching the crew", err) end
end)

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    local ok, err = pcall(log_update, "tick")
    if not ok then report("watching the crew", err) end
end)

-- Fill in the log's dialog. Its text is a placeholder in the XML: the dialog
-- is static, so the real lines are written when it opens, as MV's own
-- custom-gatling-name.lua does.
script.on_internal_event(Defines.InternalEvents.POST_CREATE_CHOICEBOX, function(choiceBox, event)
    local ok, err = pcall(function()
        local name = event and event.eventName
        local text = choiceBox.mainText
        if name ~= LOG_EVENT and not (type(text) == "string" and text:find(LOG_PLACEHOLDER, 1, true)) then
            return
        end
        local pv = Hyperspace.playerVariables
        local step = tonumber(pv[LOG_STEP]) or 0
        pv[LOG_STEP] = 0
        if step == 1 then crewlog.page = crewlog.page + 1
        elseif step == 2 then crewlog.page = crewlog.page - 1
        else crewlog.page = 0 end
        text, crewlog.page = log_page_text(crewlog.page)
        choiceBox.mainText = text
    end)
    if not ok then report("showing the crew log", err) end
end)
end
crew_log_section()

script.on_render_event(Defines.RenderEvents.SPACE_STATUS, function() end, function()
    local ok, err = xpcall(draw_box, traceback)
    if not ok then report("drawing the box", err) end
end)
