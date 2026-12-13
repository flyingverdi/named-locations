-- Stubs enough of the Hyperspace/Multiverse API to exercise named_locations.lua.
print("lua version: ".._VERSION)
probeLines = 0
local realPrint = print
function print(...)
    local first = select(1, ...)
    if type(first) == "string" and (first:match("^%[named_locations%] font")
            or first:match("^%[named_locations%] typical")) then
        probeLines = probeLines + 1
        realPrint("  PROBE -> "..first)
        return
    end
    realPrint(...)
end

local renderCallbacks = {}
internalCallbacks = {}
Defines = { RenderEvents = { SPACE_STATUS = "SPACE_STATUS" },
            InternalEvents = { POST_CREATE_CHOICEBOX = "POST_CREATE_CHOICEBOX",
                               PRE_CREATE_CHOICEBOX = "PRE_CREATE_CHOICEBOX",
                               ON_TICK = "ON_TICK" } }
script = { on_render_event = function(ev, before, after)
    renderCallbacks[#renderCallbacks+1] = after
end, on_internal_event = function(ev, cb)
    internalCallbacks[ev] = internalCallbacks[ev] or {}
    table.insert(internalCallbacks[ev], cb)
end }

-- Rough per-font advance widths so wrap estimates are plausible.
local CHAR_W = { [8]=6.1, [9]=6.8, [10]=7.6, [11]=8.9, [12]=9.7 }
local outlines = {}
local imagePaths, scales, rendered = {}, {}, 0
local images, tx, ty = {}, 0, 0
-- Real dimensions of a shipped image, read from its PNG header, so tests check
-- the actual art rather than a number the stub made up.
local function pngSize(path)
    local f = io.open("../NamedLocations/img/"..path, "rb")
    if not f then return nil end
    local header = f:read(24); f:close()
    return string.unpack(">I4I4", header, 17)
end
local centered = {}
local textColour = nil
local rects = {}
local debugPrinted = {}
Graphics = { GL_Color = function(r,g,b,a) return {r=r,g=g,b=b,a=a} end,
  CSurface = { GL_DrawRectOutline = function(x,y,w,h) outlines[#outlines+1]={x=x,y=y,w=w,h=h} end,
               GL_DrawRect = function(x,y,w,h,c) rects[#rects+1]={x=x,y=y,w=w,h=h,c=c} end,
               GL_PushMatrix = function() end, GL_PopMatrix = function() tx, ty = 0, 0 end,
               GL_Translate = function(x,y,z) tx, ty = tx + x, ty + y end,
               GL_Scale = function(x,y,z) scales[#scales+1] = {x=x,y=y} end,
               -- Tints freetype text until reset; each printCenter records the tint.
               GL_SetColor = function(c) textColour = c end,
               GL_RenderPrimitive = function(p) rendered = rendered + 1
                   images[#images+1] = { x = tx + p.x, y = ty + p.y, w = p.w, h = p.h, path = p.path } end },
  freetype = {
    easy_measurePrintLines = function(size, x, y, w, text)
        local cw = CHAR_W[size] or 6
        local lines = math.max(1, math.ceil((#text * cw) / w))
        return { x = w, y = 14 * lines }
    end,
    easy_print = function(size, x, y, text)
        debugPrints = (debugPrints or 0) + 1
        debugPrinted[#debugPrinted + 1] = { size=size, x=x, y=y, text=tostring(text) }
        local cw = CHAR_W[size] or 6
        return { x = math.floor(#text * cw), y = y + 14 }
    end,
    easy_printAutoNewlines = function(size, x, y, w, text)
        lastPrinted = { size=size, x=x, y=y, w=w, text=text }
    end,
    -- Centres on x rather than wrapping inside a width, so the mod hands it one
    -- already-wrapped line at a time.
    easy_printCenter = function(size, x, y, text)
        centered[#centered + 1] = { size=size, x=x, y=y, text=text, colour=textColour }
    end,
} }

local loadCallbacks, newCallbacks = {}, {}
mods = { multiverse = {
    vter = function(vec)
        local i = -1
        return function()
            i = i + 1
            if i < vec:size() then return vec[i] end
        end
    end,
    on_load_game = function(cb) loadCallbacks[#loadCallbacks+1] = cb end,
    on_new_game = function(cb) newCallbacks[#newCallbacks+1] = cb end,
} }

-- Fake game state -----------------------------------------------------------

local function makeVector(items)
    return setmetatable({ size = function() return #items end },
        { __index = function(_, k) if type(k) == "number" then return items[k+1] end end })
end

local drawn = {}
local crewFactory = { crewMembers = makeVector({}) }   -- every crew member, both ships
local pvStore = {}
local mvStore = {}

-- MV marks blue giants and gravastars with a triggered event on the beacon's
-- event rather than with any environment field, so the mod asks the events
-- parser what a beacon's event carries. Mirror that shape here.
local triggeredEventDefs = {}       -- id -> { event = "BLUE_GIANT_FLARE" }
local customEvents = {}             -- event name -> { triggeredEvents = vector of ids }
local function registerCustomEvent(eventName, triggeredEventNames)
    local ids = {}
    for _, name in ipairs(triggeredEventNames) do
        local id = #triggeredEventDefs + 1
        triggeredEventDefs[id] = { event = name }
        ids[#ids + 1] = id
    end
    customEvents[eventName] = { triggeredEvents = makeVector(ids) }
end

Hyperspace = {
    CustomEventsParser = { GetInstance = function()
        return { GetCustomEvent = function(_, name) return customEvents[name] end } end },
    TriggeredEventDefinition = { defs = triggeredEventDefs },
    WindowFrame = function(a,b,w,h) return { Draw = function(self,x,y)
        drawn[#drawn+1] = {x=x, y=y, w=w, h=h} end } end,
    App = { world = { bStartedGame = true, starMap = {} },
            gui = { combatControl = { playerShipPosition = { x = 300, y = 200 } } } },
    Global = { GetInstance = function()
        return { GetCApp = function() return Hyperspace.App end,
                 GetCrewFactory = function() return crewFactory end } end },
    Mouse = { position = { x = 512, y = 384 } },
    Resources = { CreateImagePrimitiveString = function(self, path, x, y, ...)
        imagePaths[#imagePaths+1] = path
        local w, h = pngSize(path)
        return { path = path, x = x, y = y, w = w, h = h } end },
    playerVariables = setmetatable({}, {
        __index = function(_, k) return pvStore[k] or 0 end,
        __newindex = function(_, k, v) pvStore[k] = v end,
    }),
    -- The profile's own store, where the mod's settings live. Reads 0 for a
    -- setting nobody has touched, as a real profile does for a metaVariable it
    -- has never seen -- which is the case that has to default to on.
    metaVariables = setmetatable({}, {
        __index = function(_, k) return mvStore[k] or 0 end,
        __newindex = function(_, k, v) mvStore[k] = v end,
    }),
}
local starMap = Hyperspace.App.world.starMap

local function loadSector(worldLevel, sectorType, coords, events)
    local locs = {}
    for i, c in ipairs(coords) do
        locs[i] = { loc = { x = c[1], y = c[2] }, visited = 0, beacon = false,
                    connectedLocations = makeVector({}),
                    event = { eventName = (events and events[i]) or "GENERIC" } }
    end
    starMap.worldLevel = worldLevel
    starMap.currentSector = { description = { type = sectorType } }
    starMap.locations = makeVector(locs)
    starMap.currentLoc = locs[1]
    starMap.bOpen = false
    return locs
end

-- Load the mod --------------------------------------------------------------

local root = "../NamedLocations/data/named_locations/"
assert(loadfile(root.."names.lua"))()
assert(loadfile(root.."environments.lua"))()
assert(loadfile(root.."crew_joins.lua"))()
mods.named_locations.fixed = {
    QUEST_LISTENING_POST = "Stargrove Listening Post",
    QUEST_SUNDERED_RUIN  = "The Sundered Ruin",
}
assert(loadfile(root.."named_locations.lua"))()
local nl = mods.named_locations
print(("bases=%d  seconds=%d"):format(#nl.bases, #nl.seconds))

-- Helpers -------------------------------------------------------------------

local function layout(n, salt)
    local c = {}
    for i = 1, n do c[i] = { 100 + i*37 + salt, 50 + (i*61 + salt*7) % 400 } end
    return c
end

local function namesFor(locs)
    local out = {}
    for i, loc in ipairs(locs) do
        starMap.currentLoc = loc
        out[i] = nl.current_name()
    end
    return out
end

local function reload() for _, cb in ipairs(loadCallbacks) do cb() end end

local fails = 0
local function check(label, ok, detail)
    if ok then print("PASS  "..label)
    else fails = fails + 1; print("FAIL  "..label.."  "..tostring(detail)) end
end

-- Runs fn, capturing the mod's "[named_locations] ... failed: ..." log lines.
-- Returns those lines, then pcall's results.
function failuresDuring(fn)
    local lines, prevPrint = {}, print
    print = function(line, ...)
        if type(line) == "string" and line:match("^%[named_locations%].- failed: ") then
            lines[#lines + 1] = line
        else prevPrint(line, ...) end
    end
    local ok, err = pcall(fn)
    print = prevPrint
    return lines, ok, err
end

local function indexOf(list, want)
    for i, v in ipairs(list) do if v == want then return i end end
end

-- Core naming ---------------------------------------------------------------

local locs = loadSector(3, "NEBULA", layout(25, 0))
local n1 = namesFor(locs)
local seen, dupes, blanks = {}, 0, 0
for _, name in ipairs(n1) do
    if not name then blanks = blanks + 1
    elseif seen[name] then dupes = dupes + 1 else seen[name] = true end
end
check("all 25 beacons named", blanks == 0, blanks.." blank")
check("no duplicates within a sector", dupes == 0, dupes.." dupes")

reload()
local n2 = namesFor(locs)
local same = true
for i = 1, #n1 do if n1[i] ~= n2[i] then same = false end end
check("names stable after reload", same, "drifted")

local nB = namesFor(loadSector(3, "NEBULA", layout(25, 11)))
local overlap = 0
for i = 1, #nB do if nB[i] == n1[i] then overlap = overlap + 1 end end
check("different run differs", overlap < 8, overlap.."/25 identical")

-- Generated names -----------------------------------------------------------

-- Parses "<base> [second] [suffix]" and returns the kinds present, or nil if
-- the name isn't something the generator could have produced.
local baseSet, secondSet = {}, {}
for _, w in ipairs(nl.bases) do baseSet[w] = true end
for _, w in ipairs(nl.seconds) do secondSet[w] = true end
for _, list in pairs(nl.secondsByEnv or {}) do
    for _, w in ipairs(list) do secondSet[w] = true end
end
local greekSet = {}
for _, g in ipairs({ "Alpha", "Beta", "Gamma", "Delta", "Epsilon", "Zeta", "Eta",
        "Theta", "Iota", "Kappa", "Lambda", "Mu", "Nu", "Xi", "Omicron", "Pi", "Rho",
        "Sigma", "Tau", "Upsilon", "Phi", "Chi", "Psi", "Omega" }) do greekSet[g] = true end
local romanSet = {}
for _, r in ipairs({ "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
        "XI", "XII" }) do romanSet[r] = true end  -- ROMAN_MAX = 12

local function suffixKind(tok)
    if romanSet[tok] then return "roman" end
    local n = tonumber(tok)
    if n and tok:match("^%d+$") and n >= 1 and n <= 20 then return "number" end  -- NUMBER_MAX
    if greekSet[tok] then return "greek" end
end

local function classify(name)
    local words = {}
    for w in name:gmatch("%S+") do words[#words + 1] = w end
    -- bases may be more than one word, so try every split point
    for cut = #words, 1, -1 do
        if baseSet[table.concat(words, " ", 1, cut)] then
            local rest = { table.unpack(words, cut + 1) }
            if #rest == 0 then return { plain = true } end
            if #rest == 1 and secondSet[rest[1]] then return { second = true } end
            if #rest == 1 and suffixKind(rest[1]) then return { [suffixKind(rest[1])] = true } end
            if #rest == 2 and secondSet[rest[1]] and suffixKind(rest[2]) then
                return { second = true, [suffixKind(rest[2])] = true }
            end
        end
    end
end

local kinds, malformed, repeated, total = {}, {}, 0, 0
for sector = 1, 40 do
    for _, name in ipairs(namesFor(loadSector(sector % 8, "NEBULA", layout(20, sector + 100)))) do
        total = total + 1
        local c = classify(name)
        if not c then malformed[#malformed + 1] = name
        else for k in pairs(c) do kinds[k] = (kinds[k] or 0) + 1 end end
        local seenWord = {}
        for w in name:gmatch("%S+") do
            if seenWord[w] then repeated = repeated + 1 end
            seenWord[w] = true
        end
    end
end
check("every name is base [second] [suffix]", #malformed == 0,
      #malformed.." malformed, e.g. "..tostring(malformed[1]))
check("no word repeats within a name", repeated == 0, repeated.." repeats")
-- A second word OR a numeral, never both.
local both = (kinds.second or 0) + (kinds.roman or 0) + (kinds.number or 0) + (kinds.greek or 0)
    + (kinds.plain or 0) - total
check("no name has both a second word and a numeral", both == 0, both.." with both")
-- 70% get an extra part, 57% of those a numeral split 2:2:1 roman/number/greek:
-- 30% bare, 30% second word, 16% roman, 16% number, 8% greek. Allow +-50%
-- (greek's 64 expected in 800 is ~8 sd from either edge).
local expected = { plain = 0.30, second = 0.30, roman = 0.16, number = 0.16, greek = 0.08 }
for _, k in ipairs({ "plain", "second", "roman", "number", "greek" }) do
    local want = expected[k] * total
    check(("%s names near %d%%"):format(k, expected[k] * 100),
          (kinds[k] or 0) >= want * 0.5 and (kinds[k] or 0) <= want * 1.5,
          (kinds[k] or 0).."/"..total)
end

-- Fixed beacons -------------------------------------------------------------

local questLocs = loadSector(5, "STARGROVE", layout(20, 4),
    { [7] = "QUEST_LISTENING_POST", [13] = "QUEST_SUNDERED_RUIN" })
local nq = namesFor(questLocs)
check("fixed beacon named by event", nq[7] == "Stargrove Listening Post", nq[7])
check("second fixed beacon named", nq[13] == "The Sundered Ruin", nq[13])

local poolDupes = 0
for i, name in ipairs(nq) do
    if i ~= 7 and name == "Stargrove Listening Post" then poolDupes = poolDupes + 1 end
    if i ~= 13 and name == "The Sundered Ruin" then poolDupes = poolDupes + 1 end
end
check("pinned names excluded from pool", poolDupes == 0, poolDupes.." leaks")
check("pin written to player variables",
      pvStore.nl_pin_1_loc and pvStore.nl_pin_1_loc > 0, pvStore.nl_pin_1_loc)

-- Persistence through the event being replaced ------------------------------

questLocs[7].event.eventName = "NOTHING"
questLocs[13].event.eventName = "NOTHING"
reload()
local nq2 = namesFor(questLocs)
check("pinned name survives event change + reload",
      nq2[7] == "Stargrove Listening Post", nq2[7])
check("second pinned name survives", nq2[13] == "The Sundered Ruin", nq2[13])

local rest = true
for i = 1, #nq do if i ~= 7 and i ~= 13 and nq[i] ~= nq2[i] then rest = false end end
check("other beacons unchanged by pin restore", rest, "pool drifted")

-- A new sector must not inherit the old sector's pins
local fresh = loadSector(6, "PIRATE", layout(18, 9))
local nf = namesFor(fresh)
check("pins cleared on new sector",
      not indexOf(nf, "Stargrove Listening Post"), "stale pin leaked")
check("pin slots reset", pvStore.nl_pin_1_loc == 0, pvStore.nl_pin_1_loc)

-- Capacity ------------------------------------------------------------------

local big = loadSector(1, "CIVILIAN", layout(60, 3))
local nBig = namesFor(big)
local missing, bigSeen, bigDupes = 0, {}, 0
for _, name in ipairs(nBig) do
    if not name then missing = missing + 1
    elseif bigSeen[name] then bigDupes = bigDupes + 1 else bigSeen[name] = true end
end
check("60-beacon sector fully named", missing == 0, missing.." blank")
check("60-beacon sector has no dupes", bigDupes == 0, bigDupes.." dupes")

-- Rendering -----------------------------------------------------------------

-- The name reaches the screen by one of two paths -- centred line by line, or
-- as one wrapped block -- so tests ask for it in the same shape either way.
-- The compass's panes print centred text too -- the "?" and the jumps-to-exit
-- number -- and counting those made every name look a line (bold: two lines)
-- taller. Filtering on position rather than on the text itself: a wrapped name
-- can legitimately be a bare numeral, which "not a digit" would have dropped.
local COMPASS_LEFT = 633
local function nameOnly(prints)
    local out = {}
    for _, c in ipairs(prints) do
        if c.x < COMPASS_LEFT then out[#out + 1] = c end
    end
    return out
end

local function drawnText()
    local lines = nameOnly(centered)
    if #lines > 0 then
        local cw = CHAR_W[lines[1].size] or 6
        local parts, widest = {}, 0
        for _, c in ipairs(lines) do
            parts[#parts + 1] = c.text
            widest = math.max(widest, #c.text * cw)
        end
        return { x = lines[1].x - math.floor(widest / 2), y = lines[1].y,
                 centerX = lines[1].x, text = table.concat(parts, " "),
                 lines = #lines }
    end
    if lastPrinted then
        local cw = CHAR_W[lastPrinted.size] or 6
        return { x = lastPrinted.x, y = lastPrinted.y, text = lastPrinted.text,
                 lines = math.max(1, math.ceil((#lastPrinted.text * cw) / lastPrinted.w)) }
    end
end

loadSector(2, "PIRATE", layout(20, 5))
images, outlines, debugPrints, centered = {}, {}, nil, {}
for _, cb in ipairs(renderCallbacks) do cb() end
-- Two frames: the name box, then the compass. The "?" pane is part of the
-- compass's own art, so it adds none.
check("render draws a frame", #images == 2 and drawnText() ~= nil, #images.." frames")
-- The debug overlay was removed on 2026-09-10; nothing but box and name draws.
check("no debug outlines or readouts drawn", #outlines == 0 and debugPrints == nil,
      #outlines.." outlines, "..tostring(debugPrints).." readout prints")

starMap.bOpen = true; images, centered = {}, {}
for _, cb in ipairs(renderCallbacks) do cb() end
check("hidden while star map open", #images == 0, #images)

starMap.bOpen = false
Hyperspace.App.world.bStartedGame = false; images, centered = {}, {}
for _, cb in ipairs(renderCallbacks) do cb() end
check("hidden outside a run", #images == 0, #images)

-- Anchor maths ------------------------------------------------------------

Hyperspace.App.world.bStartedGame = true  -- the visibility tests above cleared it
loadSector(4, "CIVILIAN", layout(20, 2))
images, centered = {}, {}
for _, cb in ipairs(renderCallbacks) do cb() end
-- FRAME_OFFSET is 0, so the bright line sits at ABS (392,55). The frame image
-- carries a 4px glow margin, so the image itself starts at (388,51).
check("absolute anchor applied",
      images[1] and images[1].x == 388 and images[1].y == 51,
      images[1] and (images[1].x..","..images[1].y))
local shown = drawnText()
check("text sits inside the bright line, not left of it",
      shown and shown.x >= 392, shown and shown.x)
check("text sits below the top line", shown and shown.y >= 55, shown and shown.y)
-- BOX_WIDTH 121 less PAD_X 11 each side leaves 99px of text, so its middle is
-- 392 + 11 + 49 = 452 whatever the name is.
check("the name is centred in the box", shown and shown.centerX == 452,
      shown and tostring(shown.centerX))
check("box footprint is 129px (121 + 4px glow each side)",
      images[1] and images[1].w == 129, images[1] and images[1].w)

local savedGui = Hyperspace.App.gui
Hyperspace.App.gui = nil
images, centered = {}, {}
for _, cb in ipairs(renderCallbacks) do cb() end
-- The box must still draw when the ship origin can't be read.
check("unreadable ship position is harmless in absolute mode",
      images[1] and images[1].x == 388 and images[1].y == 51,
      images[1] and (images[1].x..","..images[1].y))
Hyperspace.App.gui = savedGui

-- Wrap rate at the new width -----------------------------------------------

local wrapped, longest = 0, ""
for _, name in ipairs(n1) do
    if #name > 13 then wrapped = wrapped + 1 end  -- measured in game at font 10
    if #name > #longest then longest = name end
end
print(("\nfont 10 in 99px of text width: ~%d/25 names wrap to two lines")
    :format(wrapped))
print("longest sampled name: "..longest.." ("..#longest.." chars)")

-- Box height ----------------------------------------------------------------

-- Fixed beacons give exact control over the name. The stub wraps at 13 chars
-- and gives each line 14px; the box is max(lines*14 + 2*PAD_Y, MIN_BOX_HEIGHT),
-- PAD_Y 5 and floor 24 -- the same in all three builds since 2026-09-15.
Hyperspace.App.world.bStartedGame = true
local nlh = mods.named_locations
nlh.fixed.TEST_SHORT = "Kal Tereth"                                            -- 1 line
nlh.fixed.TEST_TWO   = "Stargrove Listening Post"                              -- 2 lines
nlh.fixed.TEST_FOUR  = "The Long Unmapped Reach Past The Ninth Harbour"        -- 4 lines
nlh.fixed.TEST_HUGE  = string.rep("Endless ", 15)                              -- 10 lines
local heightLocs = loadSector(8, "CIVILIAN", layout(12, 6),
    { "TEST_SHORT", "TEST_TWO", "TEST_FOUR", "TEST_HUGE" })
local boxes = {}
for i = 1, 4 do
    starMap.currentLoc = heightLocs[i]
    images, lastPrinted, centered = {}, nil, {}
    for _, cb in ipairs(renderCallbacks) do cb() end
    local shownHere = drawnText()
    boxes[i] = { img = images[1], text = shownHere, lines = shownHere.lines }
end
local function boxH(b) return b.img and b.img.h and b.img.h - 8 end  -- minus 4px glow each side

-- One line of 14 plus 2*5 is 24, which is also the floor: the two meet, so a
-- one-line box is as short as the art allows it to be.
check("one-line name sits at the 24px release minimum", boxH(boxes[1]) == 24, boxH(boxes[1]))
check("wrapped special name grows the box downward",
      boxH(boxes[2]) == 2*14 + 10 and boxes[2].img.y == boxes[1].img.y,
      boxH(boxes[2]))
check("four-line name still has a shipped frame", boxH(boxes[3]) == 4*14 + 10, boxH(boxes[3]))
-- Each extra line adds exactly its own height and nothing more: the padding is
-- paid once, not per line.
check("every extra line costs one line height",
      boxH(boxes[2]) - boxH(boxes[1]) == 14
          and boxH(boxes[3]) - boxH(boxes[2]) == 2*14,
      ("%d,%d,%d"):format(boxH(boxes[1]), boxH(boxes[2]), boxH(boxes[3])))
-- FTL's line measurement leaves more room above the glyphs than below, so the
-- name is nudged NAME_TEXT_DY down from the measured centre. A 24px box with a
-- 14px line centres its text at ABS_Y 55 + 5, then 2 lower -- the same offset
-- from the frame the hover name box uses (see the compass section), so the two
-- boxes, now the same height, put their text on the same line.
check("the name sits 2px below its box's measured centre",
      boxes[1].text.y == 55 + 5 + 2, boxes[1].text.y)
-- Applied once to the whole block, not per line: a two-line name's first line
-- starts at the same offset.
check("the nudge is applied to the block, not to each line",
      boxes[2].text.y == 55 + 5 + 2 and boxes[3].text.y == 55 + 5 + 2,
      ("%d,%d"):format(boxes[2].text.y, boxes[3].text.y))

local inside = true
for i = 1, 3 do
    local b = boxes[i]
    local lineTop = b.img.y + 4
    -- The block's height is the game's own measurement of the whole name, not
    -- the line count times a guessed spacing.
    local blockH = Graphics.freetype.easy_measurePrintLines(10, 0, 0, 99, b.text.text).y
    if b.text.y < lineTop + 1 or b.text.y + blockH > lineTop + boxH(b) - 1 then inside = false end
end
check("text stays inside the box at every height", inside)
check("oversized name clamps to the tallest frame instead of vanishing",
      boxH(boxes[4]) == 100, boxH(boxes[4]))

-- The game's text metrics are floats. A whole float like 14.0 stringifies as
-- "14.0" in Lua 5.3+, which once made the box ask for frame_small_32.0.png and
-- vanish in game while the text still drew. The stub's integers hid it.
do
    local realMeasure = Graphics.freetype.easy_measurePrintLines
    for _, extra in ipairs({ 0.0, 0.5 }) do
        Graphics.freetype.easy_measurePrintLines = function(...)
            local r = realMeasure(...)
            return { x = r.x + 0.0, y = r.y + extra + 0.0 }
        end
        for i = 1, 2 do
            starMap.currentLoc = heightLocs[i]
            images, imagePaths = {}, {}
            for _, cb in ipairs(renderCallbacks) do cb() end
            local img = images[1]
            check(("float metrics (+%s) still draw a shipped frame, %s line(s)"):format(extra, i),
                  img and img.w and img.path:match("^named_locations/frame_small_%d+%.png$"),
                  img and img.path)
        end
    end
    Graphics.freetype.easy_measurePrintLines = realMeasure
end

-- Single-line fit filter ----------------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    local patched, n = src:gsub("local FIT_SINGLE_LINE = false", "local FIT_SINGLE_LINE = true", 1)
    check("FIT_SINGLE_LINE constant found", n == 1, "gsub replaced "..n)
    assert(load(patched, "named_locations_fit"))()

    Hyperspace.App.world.bStartedGame = true
    local fitLocs = loadSector(9, "NEBULA", layout(25, 13))
    local fitNames = namesFor(fitLocs)

    -- Measured in game: 99px at font 10 fits ~13 typical characters. Nothing
    -- longer should be handed out while fitting candidates remain.
    local tooLong, blanks2 = 0, 0
    for _, nm in ipairs(fitNames) do
        if not nm then blanks2 = blanks2 + 1
        elseif #nm > 13 then tooLong = tooLong + 1 end
    end
    check("fit filter keeps names on one line", tooLong == 0, tooLong.." overlong")
    check("fit filter still names every beacon", blanks2 == 0, blanks2.." blank")

    local uniq, dup2 = {}, 0
    for _, nm in ipairs(fitNames) do
        if uniq[nm] then dup2 = dup2 + 1 else uniq[nm] = true end
    end
    check("fit filter keeps names unique", dup2 == 0, dup2.." dupes")
end

-- Environment second-word lists ---------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    -- A made-up mapping, 3 = star and 5 = asteroid, in place of the real one.
    local patched, nMap = src:gsub("local ENV_BY_CODE = %b{}",
        'local ENV_BY_CODE = { [3] = "star", [5] = "asteroid" }', 1)
    check("ENV_BY_CODE constant found", nMap == 1, "gsub replaced "..nMap)
    local nLog
    patched, nLog = patched:gsub("local LOG_ENVIRONMENTS = false", "local LOG_ENVIRONMENTS = true", 1)
    check("environment log is off by default", nLog == 1, "gsub replaced "..nLog)

    local savedSeconds, savedByEnv = nl.seconds, nl.secondsByEnv
    nl.seconds = { "Reach", "Drift", "Harbour" }
    -- asteroid's list is empty (falls back); nebula's is never mapped (unused)
    nl.secondsByEnv = { star = { "Corona", "Flare", "Halo" }, asteroid = {}, nebula = { "Veil" } }
    local starWord = { Corona = true, Flare = true, Halo = true }
    local defaultWord = { Reach = true, Drift = true, Harbour = true }

    local function envSector(salt)
        local ls = loadSector(12, "CIVILIAN", layout(45, salt))
        for i, loc in ipairs(ls) do
            -- every third is a star, every third an asteroid field, the rest
            -- carry a number nothing maps
            loc.event.environment = ({ 3, 5, 0 })[(i % 3) + 1]
        end
        return ls
    end
    local function tally(ls, names)
        local t = { starAtStar = 0, defaultAtStar = 0, starElsewhere = 0, veil = 0, blanks = 0 }
        for i, loc in ipairs(ls) do
            local n = names[i]
            if not n then t.blanks = t.blanks + 1 else
                for w in n:gmatch("%S+") do
                    if loc.event.environment == 3 then
                        if starWord[w] then t.starAtStar = t.starAtStar + 1 end
                        if defaultWord[w] then t.defaultAtStar = t.defaultAtStar + 1 end
                    elseif starWord[w] then t.starElsewhere = t.starElsewhere + 1 end
                    if w == "Veil" then t.veil = t.veil + 1 end
                end
            end
        end
        return t
    end

    local nPostBefore = #(internalCallbacks.POST_CREATE_CHOICEBOX or {})
    assert(load(patched, "named_locations_env"))()
    local ls = envSector(41)
    local t = tally(ls, namesFor(ls))
    check("star beacons draw second words from the star list", t.starAtStar >= 3, t.starAtStar)
    check("star beacons never use the general list", t.defaultAtStar == 0, t.defaultAtStar)
    check("star words stay at star beacons", t.starElsewhere == 0, t.starElsewhere)
    check("unmapped environment's list is never used", t.veil == 0, t.veil)
    check("environment lists still name every beacon", t.blanks == 0, t.blanks.." blank")

    -- The arrival log: one line per beacon, naming the code and the live truth.
    -- The first hook that load added; the crew log adds one after it.
    local logCb = internalCallbacks.POST_CREATE_CHOICEBOX[nPostBefore + 1]
    local logged, realPrint = {}, print
    print = function(line) logged[#logged + 1] = line end
    Hyperspace.App.world.space = { sunLevel = true, asteroidGenerator = { bRunning = false }, bNebula = false }
    starMap.currentLoc = ls[3]          -- i = 3: code 3, a star
    logCb(); logCb()                    -- event boxes can open several times per beacon
    Hyperspace.App.world.space = nil    -- and the live fields may be unreadable
    starMap.currentLoc = ls[4]
    local okNoSpace, errNoSpace = pcall(logCb)
    print = realPrint
    check("environment log: one line per beacon", #logged == 2, #logged.." lines")
    check("environment log shows code, live sun and chosen list",
          logged[1] and logged[1]:find("code=3", 1, true) and logged[1]:find("sun=true", 1, true)
              and logged[1]:find("list=star", 1, true), logged[1])
    check("environment log survives unreadable live fields",
          okNoSpace and logged[2] and logged[2]:find("sun=?", 1, true), logged[2] or errNoSpace)

    -- The shipped build has no mapping yet, so it must behave exactly as before.
    assert(load(src, "named_locations_env_unmapped"))()
    local t2 = tally(ls, namesFor(ls))
    check("with no mapping, star beacons use the general list", t2.starAtStar == 0 and t2.blanks == 0,
          t2.starAtStar.." star words")

    -- The beta build comments the feature out the way build.sh does. Start
    -- from the mapped, logging copy so this can't pass just because nothing
    -- was mapped anyway.
    local nOpen = select(2, src:gsub("\n%s*%-%-%-%[%[ENV\n", ""))
    local nClose = select(2, src:gsub("\n%s*%-%-ENV%]%]\n", ""))
    check("ENV markers present and paired", nOpen >= 4 and nOpen == nClose, nOpen.." open, "..nClose.." close")
    local beta, nBeta = patched:gsub("(\n%s*)%-%-%-%[%[ENV\n", "%1--[[ENV\n")
    check("beta transform comments out every ENV region", nBeta == nOpen, nBeta.." of "..nOpen)
    local nCallbacks = #internalCallbacks.POST_CREATE_CHOICEBOX
    local okBeta, errBeta = pcall(function() assert(load(beta, "named_locations_beta"))() end)
    check("beta build loads", okBeta, errBeta)
    local t3 = tally(ls, namesFor(ls))
    check("beta: star beacons use the general list", t3.starAtStar == 0 and t3.defaultAtStar > 0,
          t3.starAtStar.." star, "..t3.defaultAtStar.." general")
    check("beta: every beacon named", t3.blanks == 0, t3.blanks.." blank")
    -- Only the crew log's own hook, which every build has.
    check("beta: no environment log hook", #internalCallbacks.POST_CREATE_CHOICEBOX == nCallbacks + 1,
          (#internalCallbacks.POST_CREATE_CHOICEBOX - nCallbacks).." added")

    nl.seconds, nl.secondsByEnv = savedSeconds, savedByEnv
end

-- Environments read off the beacon's event ---------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    -- A numeric mapping alongside, to prove it is only the last resort.
    local patched = src:gsub("local ENV_BY_CODE = %b{}", 'local ENV_BY_CODE = { [7] = "asteroid" }', 1)

    local savedSeconds, savedByEnv, savedEventEnv = nl.seconds, nl.secondsByEnv, nl.eventEnv
    nl.seconds = { "Reach", "Drift", "Harbour" }
    nl.secondsByEnv = {
        star         = { "Corona" },
        asteroid     = { "Belt" },
        blue_giant   = { "Azure" },
        gravastar    = { "Maw" },
        light_nebula = { "Clearing" },
        store        = { "Market" },
        exit         = { "Gate" },
    }
    -- Stands in for the generated environments.lua.
    nl.eventEnv = { NEBULA_LIGHT_ENCOUNTER_SUN = "star", EXIT_STORE_IN_SUN = "store" }

    -- MV's real shapes: a blue giant event that is also NEBULA_LIGHT_ (both
    -- occur together in events_sector_stargrove.xml), a gravastar, a light
    -- nebula with no vanilla environment, a NEBULA_LIGHT_ event that does carry
    -- one, and a beacon known only by its number.
    registerCustomEvent("NEBULA_LIGHT_STARGROVE_THEOCRACY_RECOVERY", { "BLUE_GIANT_FLARE" })
    registerCustomEvent("QUEST_STARGROVE_GRAVASTAR", { "GRAVITY_SURGE" })
    registerCustomEvent("NEBULA_LIGHT_ENCOUNTER_REBEL_LIGHTNEBULA", { "NOTHING_RELEVANT" })

    local events = { "NEBULA_LIGHT_STARGROVE_THEOCRACY_RECOVERY", "QUEST_STARGROVE_GRAVASTAR",
                     "NEBULA_LIGHT_ENCOUNTER_REBEL_LIGHTNEBULA", "NEBULA_LIGHT_ENCOUNTER_SUN",
                     "UNLISTED_EVENT", "EXIT_STORE_IN_SUN" }
    -- The last beacon is the sector exit, and its event is a store: the exit
    -- flag must win over the store, and over the code-7 asteroid fallback.
    local expected = { "Azure", "Maw", "Clearing", "Corona", "Belt", "Gate" }

    assert(load(patched, "named_locations_env_events"))()

    -- One sector can't show every list (a beacon may take a numeral instead),
    -- so re-roll until each environment has been seen at least once. The world
    -- level has to change too, or the name cache is never rebuilt.
    local seen, wrong, missing = {}, {}, {}
    for salt = 1, 40 do
        -- Every beacon carries code 7 (asteroid): only the unlisted one may use it.
        local ls = loadSector(salt, "CIVILIAN", layout(#events, salt), events)
        for _, loc in ipairs(ls) do loc.event.environment = 7 end
        ls[#events].beacon = true
        for i, name in ipairs(namesFor(ls)) do
            local hasOwn = false
            for w in (name or ""):gmatch("%S+") do
                if w == expected[i] then seen[i] = true; hasOwn = true end
                for j, other in ipairs(expected) do
                    if w == other and j ~= i then
                        wrong[#wrong + 1] = events[i].." got "..w
                    end
                end
            end
            if not hasOwn then missing[#missing + 1] = events[i].." named "..tostring(name) end
        end
    end
    -- Every beacon here has a list of its own, so none may go without its word
    -- -- no bare names, no numerals.
    check("own-list beacons always carry their word", #missing == 0, missing[1])

    check("blue giant read from its triggered event", seen[1], "never saw Azure")
    check("gravastar read from its triggered event", seen[2], "never saw Maw")
    check("light nebula read from its event name", seen[3], "never saw Clearing")
    check("vanilla environment read from the event table", seen[4], "never saw Corona")
    check("the event number is still the last resort", seen[5], "never saw Belt")
    check("sector exit uses its own list, over a store", seen[6], "never saw Gate")
    check("no beacon took another environment's word", #wrong == 0, wrong[1])

    nl.seconds, nl.secondsByEnv, nl.eventEnv = savedSeconds, savedByEnv, savedEventEnv
    assert(load(src, "named_locations_restore"))()
end

-- Other mods' events, read off the game ------------------------------------
-- An event the generated table doesn't know (another mod's) still gets a type
-- from what the game says: a store flag, a mapped environment number, or the
-- star map's nebula flag. None of it may change a beacon the table knows.

do
    local src = io.open(root.."named_locations.lua"):read("a")
    local patched, nMap = src:gsub("local ENV_BY_CODE = %b{}",
        'local ENV_BY_CODE = { [7] = "asteroid" }', 1)
    check("ENV_BY_CODE replaced for the runtime test", nMap == 1, "gsub replaced "..nMap)

    local savedSeconds, savedByEnv, savedEventEnv = nl.seconds, nl.secondsByEnv, nl.eventEnv
    nl.seconds = { "Reach", "Drift", "Harbour" }
    nl.secondsByEnv = {
        star = { "Corona" }, asteroid = { "Belt" }, nebula = { "Veil" }, store = { "Market" },
    }
    nl.eventEnv = { KNOWN_SUN = "star" }

    -- { event, store, nebula, environment code, expected word or false for general }
    local cases = {
        { "OTHERMOD_SHOP",       true,  false, 0, "Market" },  -- store flag
        { "OTHERMOD_CLOUD",      false, true,  0, "Veil"   },  -- nebula flag
        { "OTHERMOD_SHOP_CLOUD", true,  true,  0, "Market" },  -- store beats nebula
        { "OTHERMOD_ROCKS",      false, true,  7, "Belt"   },  -- mapped number beats nebula
        { "KNOWN_SUN",           true,  true,  7, "Corona" },  -- the table beats all three
        { "OTHERMOD_ODD",        1,     "yes", 0, false    },  -- not a real true: general
        { "OTHERMOD_PLAIN",      false, false, 0, false    },  -- nothing said: general
    }
    local own = { Corona = true, Belt = true, Veil = true, Market = true }
    local events = {}
    for i, c in ipairs(cases) do events[i] = c[1] end

    assert(load(patched, "named_locations_runtime_env"))()
    local seen, wrong = {}, {}
    for salt = 1, 40 do
        local ls = loadSector(300 + salt, "CIVILIAN", layout(#cases, salt), events)
        for i, loc in ipairs(ls) do
            local c = cases[i]
            loc.event.store, loc.nebula, loc.event.environment = c[2], c[3], c[4]
        end
        for i, name in ipairs(namesFor(ls)) do
            local want = cases[i][5]
            for w in (name or ""):gmatch("%S+") do
                if w == want then seen[i] = true end
                if own[w] and w ~= want then wrong[#wrong + 1] = cases[i][1].." got "..w end
            end
            if not want then seen[i] = seen[i] ~= false and name ~= nil end
        end
    end
    check("another mod's store is a store", seen[1], "never saw Market")
    check("another mod's nebula beacon is a nebula", seen[2], "never saw Veil")
    check("a store in a nebula is a store", seen[3], "never saw Market")
    check("a mapped environment number beats the nebula flag", seen[4], "never saw Belt")
    check("the generated table beats every runtime reading", seen[5], "never saw Corona")
    check("runtime readings that aren't a real true are ignored", seen[6], "unnamed")
    check("no runtime reading names a beacon the wrong type", #wrong == 0, wrong[1])

    -- Unreadable fields must cost the type, never the name.
    local ls = loadSector(390, "CIVILIAN", layout(6, 9))
    for _, loc in ipairs(ls) do
        loc.event = setmetatable({ eventName = "OTHERMOD_BROKEN" },
            { __index = function() error("unreadable") end })
    end
    local failed, ok = failuresDuring(function() namesFor(ls) end)
    local named = 0
    for _, n in ipairs(namesFor(ls)) do if n then named = named + 1 end end
    check("unreadable runtime fields still leave every beacon named",
          ok and named == #ls, failed[1] or (named.." of "..#ls))

    nl.seconds, nl.secondsByEnv, nl.eventEnv = savedSeconds, savedByEnv, savedEventEnv
    assert(load(src, "named_locations_runtime_env_restore"))()
end

-- The environment numbers read in game ------------------------------------
-- 0 none, 1 asteroid, 2 star, 3 nebula, 4 storm, 5 pulsar (user, debug build,
-- 2026-12-12/13). The game reports them as floats (5.0). Real source, no patch.

do
    local src = io.open(root.."named_locations.lua"):read("a")
    local savedSeconds, savedByEnv, savedEventEnv = nl.seconds, nl.secondsByEnv, nl.eventEnv
    nl.seconds = { "Reach", "Drift", "Harbour" }
    nl.secondsByEnv = { star = { "Corona" }, asteroid = { "Belt" }, nebula = { "Veil" },
                        storm = { "Squall" }, pulsar = { "Beat" } }
    nl.eventEnv = {}
    assert(load(src, "named_locations_env_codes"))()

    -- { code as the game sends it, nebula flag, expected word or false }
    local cases = {
        { 1.0, false, "Belt" }, { 2.0, false, "Corona" }, { 3.0, true, "Veil" },
        { 4.0, true, "Squall" },                 -- a storm is in a nebula: the number wins
        { 5.0, false, "Beat" }, { 5, false, "Beat" },   -- integer form too
        { 0.0, false, false },  { 6.0, false, false },  -- none, and a number never seen
        { 2.5, false, false },                          -- not a whole number: ignored
    }
    local own = { Belt = true, Corona = true, Veil = true, Squall = true, Beat = true }
    local events = {}
    for i in ipairs(cases) do events[i] = "OTHERMOD_"..i end
    local seen, wrong = {}, {}
    for salt = 1, 40 do
        local ls = loadSector(400 + salt, "CIVILIAN", layout(#cases, salt), events)
        for i, loc in ipairs(ls) do loc.event.environment, loc.nebula = cases[i][1], cases[i][2] end
        for i, name in ipairs(namesFor(ls)) do
            for w in (name or ""):gmatch("%S+") do
                if w == cases[i][3] then seen[i] = true end
                if own[w] and w ~= cases[i][3] then
                    wrong[#wrong + 1] = tostring(cases[i][1]).." got "..w
                end
            end
        end
    end
    local missing = {}
    for i, c in ipairs(cases) do
        if c[3] and not seen[i] then missing[#missing + 1] = tostring(c[1]).." never "..c[3] end
    end
    check("each environment number read in game gives its own word", #missing == 0, missing[1])
    check("no environment number gives another's word", #wrong == 0, wrong[1])

    nl.seconds, nl.secondsByEnv, nl.eventEnv = savedSeconds, savedByEnv, savedEventEnv
    assert(load(src, "named_locations_env_codes_restore"))()
end

-- The generated environments.lua -------------------------------------------

do
    local known, byEnv = 0, {}
    for name, env in pairs(nl.eventEnv or {}) do
        known = known + 1
        byEnv[env] = (byEnv[env] or 0) + 1
        if type(name) ~= "string" or type(env) ~= "string" then known = -1 break end
    end
    check("environments.lua maps a useful number of events", known > 300, known.." events")
    check("environments.lua covers all five vanilla environments",
          byEnv.star and byEnv.asteroid and byEnv.nebula and byEnv.storm and byEnv.pulsar,
          "missing one of star/asteroid/nebula/storm/pulsar")
    -- MV's own three carry no <environment> tag, so they must not appear here --
    -- if they did, the table would shadow the triggered-event detection.
    check("environments.lua has no MV-only environment",
          not (byEnv.blue_giant or byEnv.gravastar or byEnv.light_nebula),
          "an MV environment leaked into the generated table")
    check("environments.lua marks store beacons too", (byEnv.store or 0) > 100,
          (byEnv.store or 0).." stores")
    -- The store slots MV actually uses, as a spot check that the closure ran.
    check("a store slot's events are marked as stores",
          nl.eventEnv.STOREEVENT_OUTPOST == "store"
              and nl.eventEnv.STOREEVENT_MERCHANTS == "store",
          tostring(nl.eventEnv.STOREEVENT_OUTPOST))
    -- A store icon on the map makes a store, even when the store itself opens a
    -- choice or two in: a nebula store, a hostile store, a light-nebula one.
    local iconStores = { "NEBULA_STOREEVENT_ZOLTAN_MERCHANT", "STORE_HOSTILE_MORPH",
                         "NEBULA_STORE_HOSTILE_MORPH", "NEBULA_LIGHT_STARGROVE_SMUGGLER_STORE" }
    local notStore = {}
    for _, e in ipairs(iconStores) do
        if nl.eventEnv[e] ~= "store" then notStore[#notStore + 1] = e.." = "..tostring(nl.eventEnv[e]) end
    end
    check("a beacon with a store map icon is a store, hostile stores included",
          #notStore == 0, notStore[1])
    -- A plain nebula event keeps its nebula.
    check("a nebula event without a store icon stays a nebula",
          nl.eventEnv.NEBULA_MANTIS_CHOICE_MV == "nebula", tostring(nl.eventEnv.NEBULA_MANTIS_CHOICE_MV))
end

-- Fake bold on the real box ------------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    local patched, n = src:gsub("local FAKE_BOLD = false", "local FAKE_BOLD = true", 1)
    check("FAKE_BOLD constant found, off by default", n == 1, "gsub replaced "..n)
    assert(load(patched, "named_locations_bold"))()
    local boldCb = renderCallbacks[#renderCallbacks]

    Hyperspace.App.world.bStartedGame = true
    loadSector(10, "NEBULA", layout(12, 21))
    -- Centred names go out through easy_printCenter, one call per line; a
    -- one-line name with FAKE_BOLD on is therefore two calls.
    centered = {}
    -- The render callback swallows its own errors, so look for the log line.
    local failed, okBold, errBold = failuresDuring(boldCb)
    -- The name's prints only; the compass's panes are centred text too.
    local prints = nameOnly(centered)
    check("FAKE_BOLD box renders", okBold and #failed == 0, failed[1] or errBold)
    -- One pair of calls per line: the same line 1px to the right, same y.
    local paired = #prints >= 2 and #prints % 2 == 0
    for i = 1, #prints, 2 do
        if prints[i+1].x ~= prints[i].x + 1 or prints[i+1].y ~= prints[i].y
                or prints[i+1].text ~= prints[i].text then
            paired = false
        end
    end
    check("FAKE_BOLD draws each line twice, 1px apart", paired, #prints.." prints")
end

-- Centred text --------------------------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    check("CENTER_TEXT constant found, on by default",
          src:find("local CENTER_TEXT = true", 1, true) ~= nil)

    Hyperspace.App.world.bStartedGame = true
    nlh.fixed.TEST_CENTER_LONG = "The Long Unmapped Reach Past The Ninth Harbour"
    nlh.fixed.TEST_CENTER_SHORT = "Kal"
    local locs = loadSector(9, "CIVILIAN", layout(12, 31),
        { "TEST_CENTER_LONG", "TEST_CENTER_SHORT" })

    -- Only the copy just loaded: every earlier one is still registered.
    -- Keeps only the name's centred prints: the compass's "?" tab is one too.
    local function render(loc)
        starMap.currentLoc = loc
        images, centered, lastPrinted = {}, {}, nil
        renderCallbacks[#renderCallbacks]()
        centered = nameOnly(centered)
    end

    assert(load(src, "named_locations_centred"))()
    render(locs[1])
    local wrapped = centered
    check("a wrapped name is drawn a line at a time", #wrapped > 1, #wrapped.." lines")
    local sameX, rising = true, true
    for i, c in ipairs(wrapped) do
        if c.x ~= wrapped[1].x then sameX = false end
        if i > 1 and c.y <= wrapped[i-1].y then rising = false end
    end
    check("every line of a wrapped name shares one centre", sameX,
          wrapped[1] and wrapped[1].x)
    check("wrapped lines step downward", rising)
    check("no line of a centred name is drawn wrapped", lastPrinted == nil)

    render(locs[2])
    check("a short name is centred on the same x as a long one",
          centered[1] and wrapped[1] and centered[1].x == wrapped[1].x,
          centered[1] and centered[1].x)

    -- Off, the name goes out as one wrapped block against the box edge.
    local plain = src:gsub("local CENTER_TEXT = true", "local CENTER_TEXT = false", 1)
    assert(load(plain, "named_locations_uncentred"))()
    render(locs[1])
    check("CENTER_TEXT off falls back to the wrapped print",
          #centered == 0 and lastPrinted ~= nil, #centered.." centred")

    assert(load(src, "named_locations_centred_restore"))()
    nlh.fixed.TEST_CENTER_LONG, nlh.fixed.TEST_CENTER_SHORT = nil, nil
end

-- Compass ribbon -------------------------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    check("SHOW_CONNECTIONS constant found, on by default",
          src:find("local SHOW_CONNECTIONS = true", 1, true) ~= nil)

    Hyperspace.App.world.bStartedGame = true
    assert(load(src, "named_locations_compass"))()

    -- A cross centred on the current beacon: one connection each way, plus one
    -- sharing a bearing with another to exercise the nudge.
    local function compass(connections)
        local locs = loadSector(6, "CIVILIAN", layout(12, 44))
        local here = locs[1]
        here.loc = { x = 500, y = 300 }
        local others = {}
        for i, c in ipairs(connections) do
            others[i] = { loc = { x = 500 + c.dx, y = 300 + c.dy },
                          visited = c.visited or 0, beacon = c.exit or false,
                          dangerZone = c.fleet or false,
                          event = { eventName = "GENERIC" } }
        end
        here.connectedLocations = makeVector(others)
        starMap.currentLoc = here
        images, rects, centered = {}, {}, {}
        renderCallbacks[#renderCallbacks]()
    end

    local function dots()
        local out = {}
        -- A filled dot is one square rect. A hollow one is four 1px strips,
        -- found by its top and bottom strips (same x, same width, 1px tall).
        -- The tick is 1px wide and 14 tall, so it matches neither.
        local strips = {}
        for _, r in ipairs(rects) do
            if r.w == r.h and r.w >= 2 then
                out[#out + 1] = { x = r.x, y = r.y, w = r.w, c = r.c, hollow = false }
            elseif r.h == 1 and r.w >= 3 then
                local key = r.x..":"..r.w
                local other = strips[key]
                if other then
                    out[#out + 1] = { x = r.x, y = math.min(other.y, r.y), w = r.w,
                                      c = r.c, hollow = true }
                    strips[key] = nil
                else
                    strips[key] = r
                end
            end
        end
        table.sort(out, function(a, b) return a.x < b.x end)
        return out
    end
    local function isColour(r, red, green, blue)
        return r.c and math.abs(r.c.r - red) < 0.01 and math.abs(r.c.g - green) < 0.01
               and math.abs(r.c.b - blue) < 0.01
    end

    -- Straight ahead is +x, which is the middle of the interior: the box's
    -- bright line is at 661 (RIBBON_X), PAD_X is 11 and the interior 113px
    -- (135 - 2*11), so the centre lands at 672 + 56 = 728.
    compass({ { dx = 200, dy = 0 } })
    local d = dots()
    -- Compare the dot's centre, not its left edge: an 8px dot at 696 covers
    -- 724-731, centred on the tick at 728.
    check("a connection straight ahead sits at the middle",
          #d == 1 and d[1].x + math.floor(d[1].w / 2) == 728,
          d[1] and d[1].x)
    check("a lone connection is filled and the largest size",
          #d == 1 and not d[1].hollow and d[1].w == 8, d[1] and d[1].w)
    check("the ribbon draws a centre tick",
          #rects == 2 and rects[1].w == 1 and rects[1].x == 728, #rects.." rects")
    -- Placed on its own at 633,1 -- the compass's left edge, which is the help
    -- pane's -- not under the name box at 392,55.
    check("the compass is a second frame at its own position",
          #images == 2 and images[2].x - images[1].x == 633 - 392
              and images[2].y - images[1].y == 1 - 55,
          #images.." frames")
    -- One box for both panes and the ribbon: 191 + 2*4 glow = 199 on disk,
    -- against the name box's 129. Neither pane may move the dots, so the checks
    -- above still pin the tick at 728.
    check("the compass uses its own wider frame art",
          images[2] and images[2].path == "named_locations/frame_compass_24.png"
              and images[2].w == 199 and images[1].w == 129,
          images[2] and (tostring(images[2].path).." "..tostring(images[2].w)))

    compass({ { dx = 200, dy = 0 }, { dx = 0, dy = 200 }, { dx = 0, dy = -200 },
              { dx = -200, dy = 0 } })
    d = dots()
    check("every connection gets a dot", #d == 4, #d.." dots")
    -- Screen y grows downward, so below you is the right half, above the left.
    check("above sits left of centre and below sits right",
          d[1].x < 728 and d[3].x > 728, ("%d,%d"):format(d[1].x, d[3].x))
    check("doubling back reaches an end of the ribbon",
          d[4].x >= 728 + 40, d[4].x)

    compass({ { dx = 200, dy = 0 }, { dx = 200, dy = 1 }, { dx = 200, dy = 2 } })
    d = dots()
    local spaced = true
    for i = 2, #d do if d[i].x < d[i-1].x + d[i-1].w + 2 then spaced = false end end
    check("dots sharing a bearing are nudged apart, 2px between edges", #d == 3 and spaced,
          ("%d,%d,%d"):format(d[1].x, d[2].x, d[3].x))

    -- Behind is left of here on the map. Exactly level (dx 0) counts as ahead.
    compass({ { dx = 200, dy = 0 }, { dx = -200, dy = 0 }, { dx = 0, dy = 200 },
              { dx = -150, dy = -150 } })
    d = dots()
    local hollow, filled = 0, 0
    for _, r in ipairs(d) do
        if r.hollow then hollow = hollow + 1 else filled = filled + 1 end
    end
    check("beacons behind are hollow, ahead and level are filled",
          #d == 4 and hollow == 2 and filled == 2,
          ("%d hollow, %d filled"):format(hollow, filled))

    -- Three distances, all ahead so they sort left to right as listed:
    -- nearest 8, middle 6, farthest 4.
    compass({ { dx = 100, dy = -60 }, { dx = 200, dy = 0 }, { dx = 300, dy = 60 } })
    d = dots()
    check("dot size ranks by distance, nearest largest",
          #d == 3 and d[1].w == 8 and d[2].w == 6 and d[3].w == 4,
          #d == 3 and ("%d,%d,%d"):format(d[1].w, d[2].w, d[3].w))
    local centred = #d == 3
    for _, r in ipairs(d) do
        -- Middle line of a ribbon whose bright line is at y 1: 1 + 24/2 = 13.
        if math.abs(r.y + r.w / 2 - 13) > 0.5 then centred = false end
    end
    check("each dot size sits on the ribbon's middle line", centred)

    compass({ { dx = 200, dy = 0 }, { dx = 0, dy = 200 } })
    d = dots()
    check("equal distances share a size", #d == 2 and d[1].w == d[2].w and d[1].w == 8,
          #d == 2 and ("%d,%d"):format(d[1].w, d[2].w))

    compass({ { dx = 200, dy = 0 },
              { dx = 0, dy = 200, visited = 1 },
              { dx = 0, dy = -200, exit = true },
              { dx = -200, dy = 0, visited = 3, exit = true } })
    d = dots()
    local white, grey, red = 0, 0, 0
    for _, r in ipairs(d) do
        if isColour(r, 1, 1, 1) then white = white + 1
        elseif isColour(r, 0.45, 0.45, 0.45) then grey = grey + 1
        elseif isColour(r, 0.85, 0.22, 0.22) then red = red + 1 end
    end
    check("unvisited is white, visited grey, exit red",
          white == 1 and grey == 1 and red == 2,
          ("%d white, %d grey, %d red"):format(white, grey, red))
    check("the exit colour wins over visited", red == 2, red.." red")

    -- Rebel fleet marks (2026-09-17). A beacon the fleet has reached draws an
    -- exclamation mark in place of its dot: a stem w x (h-2), a 1px gap, then
    -- a w x 1 point, both in the dot's own colour. dots() above sees neither
    -- (the stem is not square and not 1px tall; a 3px point can enter its
    -- strip table but never pairs with a 4/6/8-wide hollow strip), so the
    -- glyphs are extracted separately here.
    local function bangs()
        local out = {}
        local points = {}
        for _, r in ipairs(rects) do
            if r.h == 1 and r.w <= 3 then points[r.x..":"..r.w] = r end
        end
        for _, r in ipairs(rects) do
            -- The stem: at most 3 wide, at least 4 tall, so the centre tick
            -- (1 x 14) is the one thing that could collide -- it is excluded by
            -- needing a point 1px below it.
            if r.w <= 3 and r.h >= 4 then
                local point = points[r.x..":"..r.w]
                if point and point.y == r.y + r.h + 1 then
                    out[#out + 1] = { x = r.x, y = r.y, w = r.w,
                                      h = point.y - r.y + 1, c = r.c }
                end
            end
        end
        table.sort(out, function(a, b) return a.x < b.x end)
        return out
    end

    check("CONN_FLEET_MARK constant found, on by default",
          src:find("local CONN_FLEET_MARK = true", 1, true) ~= nil)

    -- One connection, straight ahead, with the fleet on it.
    compass({ { dx = 200, dy = 0, fleet = true } })
    local b = bangs()
    check("a beacon in the fleet draws an exclamation mark, not a dot",
          #b == 1 and #dots() == 0, ("%d marks, %d dots"):format(#b, #dots()))
    -- The lone connection is the nearest rank: 10 tall, 3px stem. The dot it
    -- replaces is the 8px one at 724 (724..731, centred on the tick at 728),
    -- so the stem sits at 724 + (8-3)//2 = 726.
    check("the nearest rank's mark is 10 tall with a 3px stem",
          #b == 1 and b[1].h == 10 and b[1].w == 3,
          #b == 1 and ("%dx%d"):format(b[1].w, b[1].h))
    check("the mark sits on the ribbon's middle line",
          #b == 1 and b[1].y + b[1].h / 2 == 13, #b == 1 and b[1].y)
    check("the mark is centred on the dot's own span, so nothing moves",
          #b == 1 and b[1].x == 726, #b == 1 and b[1].x)

    -- Three distances, all ahead, all in the fleet: nearest first.
    compass({ { dx = 100, dy = -60, fleet = true },
              { dx = 200, dy = 0,   fleet = true },
              { dx = 300, dy = 60,  fleet = true } })
    b = bangs()
    check("mark height ranks by distance, nearest tallest",
          #b == 3 and b[1].h == 10 and b[2].h == 8 and b[3].h == 6,
          #b == 3 and ("%d,%d,%d"):format(b[1].h, b[2].h, b[3].h))
    -- Height alone at a 2px step left the middle and far ranks reading alike
    -- (user, 2026-09-17), so the stem width carries the rank as well.
    check("stem width ranks by distance too, so no two ranks differ by height alone",
          #b == 3 and b[1].w == 3 and b[2].w == 2 and b[3].w == 1,
          #b == 3 and ("%d,%d,%d"):format(b[1].w, b[2].w, b[3].w))
    -- 3 on an 8px dot, 2 on a 6px, 1 on a 4px: the glyph never spills past the
    -- footprint the dot had, so CONN_MIN_GAP and the nudge pass are untouched.
    check("no stem is wider than the dot it replaces",
          #b == 3 and b[1].w <= 8 and b[2].w <= 6 and b[3].w <= 4)

    -- Colour is still the beacon's own: the fleet is a shape, not a colour.
    compass({ { dx = 100, dy = -60, fleet = true },
              { dx = 200, dy = 0,   fleet = true, visited = 2 },
              { dx = 300, dy = 60,  fleet = true, exit = true } })
    b = bangs()
    check("a mark keeps the dot's colour -- new white, visited grey, exit red",
          #b == 3 and isColour(b[1], 1, 1, 1)
              and isColour(b[2], 0.45, 0.45, 0.45)
              and isColour(b[3], 0.85, 0.22, 0.22))

    -- Mixed: only the fleet beacons become marks, and a beacon behind you that
    -- the fleet has not reached is still a hollow dot.
    compass({ { dx = 200, dy = 0, fleet = true }, { dx = -200, dy = 0 } })
    b = bangs()
    d = dots()
    check("a clear beacon still draws its dot beside a fleet mark",
          #b == 1 and #d == 1 and d[1].hollow,
          ("%d marks, %d dots"):format(#b, #d))

    -- The fleet advances while you stand in the sector, so the flag must never
    -- be cached: the same beacon, same sector, drawn twice.
    compass({ { dx = 200, dy = 0 } })
    check("a beacon the fleet has not reached draws a dot",
          #bangs() == 0 and #dots() == 1)
    local fleetLoc = starMap.currentLoc.connectedLocations[0]
    fleetLoc.dangerZone = true
    images, rects, centered = {}, {}, {}
    renderCallbacks[#renderCallbacks]()
    check("the fleet arriving changes the same beacon's mark -- the flag is not cached",
          #bangs() == 1 and #dots() == 0,
          ("%d marks, %d dots"):format(#bangs(), #dots()))
    fleetLoc.dangerZone = false
    images, rects, centered = {}, {}, {}
    renderCallbacks[#renderCallbacks]()
    check("the fleet leaving puts the dot back",
          #bangs() == 0 and #dots() == 1,
          ("%d marks, %d dots"):format(#bangs(), #dots()))

    -- Beacons on the same spot have no bearing and must not invent one.
    compass({ { dx = 0, dy = 0 }, { dx = 200, dy = 0 } })
    check("a connection with no bearing is skipped", #dots() == 1, #dots().." dots")

    -- Unreadable connections must cost the ribbon, not the name.
    local locs = loadSector(7, "CIVILIAN", layout(12, 45))
    starMap.currentLoc = locs[1]
    locs[1].connectedLocations = setmetatable({}, { __index = function() error("no vector") end })
    images, rects, centered = {}, {}, {}
    local failedConn, okConn = failuresDuring(renderCallbacks[#renderCallbacks])
    check("unreadable connections don't stop the name drawing",
          okConn and #centered > 0, failedConn[1])
    check("unreadable connections are logged once", #failedConn == 1, #failedConn.." lines")

    -- An unreadable fleet flag must cost the fleet marks and nothing else --
    -- not the dots, not the name -- and be reported once, not once per
    -- connection per frame. This goes last on purpose: the reader latches off
    -- for the rest of the run once it has failed, so any fleet test after it
    -- would be testing the latch rather than the drawing.
    compass({ { dx = 200, dy = 0 }, { dx = -200, dy = 0 } })
    local unreadable = setmetatable(
        { loc = { x = 700, y = 300 }, visited = 0, beacon = false,
          event = { eventName = "GENERIC" } },
        { __index = function(_, k)
              if k == "dangerZone" then error("no fleet flag") end
          end })
    starMap.currentLoc.connectedLocations = makeVector({ unreadable })
    images, rects, centered = {}, {}, {}
    local failedFleet, okFleet = failuresDuring(renderCallbacks[#renderCallbacks])
    check("an unreadable fleet flag doesn't stop the ribbon drawing",
          okFleet and #dots() == 1 and #bangs() == 0,
          ("%d dots, %d marks"):format(#dots(), #bangs()))
    check("an unreadable fleet flag is logged once", #failedFleet == 1,
          #failedFleet.." lines")
    images, rects, centered = {}, {}, {}
    local failedAgain = failuresDuring(renderCallbacks[#renderCallbacks])
    check("an unreadable fleet flag isn't reported again next frame",
          #failedAgain == 0 and #dots() == 1, #failedAgain.." lines")

    -- Hover a dot to see where it leads. A real beacon of the sector, placed
    -- straight ahead, so its dot sits under x 728; its own world level so the
    -- name cache is fresh.
    do
        local hl = loadSector(63, "CIVILIAN", layout(12, 46))
        local here, there = hl[1], hl[2]
        there.loc = { x = here.loc.x + 200, y = here.loc.y }
        here.connectedLocations = makeVector({ there })
        starMap.currentLoc = there
        local expected = nl.current_name()
        starMap.currentLoc = here
        local savedMouse = Hyperspace.Mouse

        Hyperspace.Mouse = { position = { x = 728, y = 13 } }
        images, rects, centered = {}, {}, {}
        renderCallbacks[#renderCallbacks]()
        local label = nil
        for _, c in ipairs(centered) do if c.text == expected then label = c end end
        check("hovering a dot shows that beacon's name",
              expected and expected ~= "Uncharted" and label ~= nil, tostring(expected))
        check("the name sits in a compass-sized frame under the compass",
              #images == 3 and images[3].path == "named_locations/frame_hover_24.png"
                  and images[3].x == images[2].x and images[3].y > images[2].y
                  and images[3].w == images[2].w,
              #images.." frames")
        -- Centred on the whole compass, not on the dot pane: 633 + 191/2 = 728.
        -- That it equals the ribbon's centre tick is a coincidence of the two
        -- panes being the same width -- the tick is at 728 for its own reasons.
        check("the hover label is centred on the compass", label and label.x == 728,
              label and label.x)
        -- Box top at 1 + 24 + 6 = 31; stub line 14 centres at +5; then 2 lower.
        check("the hover label sits 2px below its box's centre line",
              label and label.y == 31 + 5 + 2, label and label.y)

        Hyperspace.Mouse = { position = { x = 728, y = 60 } }
        images, rects, centered = {}, {}, {}
        renderCallbacks[#renderCallbacks]()
        check("no label when the mouse is off the ribbon", #images == 2, #images.." frames")

        Hyperspace.Mouse = setmetatable({}, { __index = function() error("no mouse") end })
        images, rects, centered = {}, {}, {}
        local failedM, okM = failuresDuring(renderCallbacks[#renderCallbacks])
        check("an unreadable mouse costs only the label, not the ribbon",
              okM and #images == 2 and #centered > 0 and #failedM == 0, failedM[1])
        Hyperspace.Mouse = savedMouse
    end

    -- The "?" help pane: the compass's left 24px, and the only tooltip trigger.
    do
        local savedMouse = Hyperspace.Mouse
        Hyperspace.Mouse = { position = { x = 512, y = 384 } }
        compass({ { dx = 200, dy = 0 } })
        -- It brings no frame of its own any more: the pane and its divider are
        -- baked into the compass art, so the count stays at two.
        check("the help pane adds no frame of its own",
              #images == 2 and images[2].path == "named_locations/frame_compass_24.png",
              #images.." frames")
        local mark = false
        for _, c in ipairs(centered) do
            if c.text == "?" and c.x == 633 + 12 + 1 then mark = true end
        end
        check("the pane shows a ?, 2px inwards from its centre", mark)
        local marks = {}
        for _, c in ipairs(centered) do
            if c.text == "?" then marks[#marks + 1] = c end
        end
        check("the ? is bold: drawn twice, 1px apart",
              #marks == 2 and marks[2].x == marks[1].x + 1 and marks[2].y == marks[1].y,
              #marks.." prints")
        -- Stub line height 14 in a 24px pane at y 1 centres at 1 + 5; then 2 lower.
        check("the ? sits 2px below the pane's centre line",
              marks[1] and marks[1].y == 1 + 5 + 2, marks[1] and marks[1].y)
        check("no tooltip with the mouse elsewhere", Hyperspace.Mouse.tooltip == nil,
              tostring(Hyperspace.Mouse.tooltip))

        Hyperspace.Mouse = { position = { x = 640, y = 13 } }
        compass({ { dx = 200, dy = 0 } })
        local tip = Hyperspace.Mouse.tooltip
        check("hovering the ? shows the ribbon's explanation",
              type(tip) == "string" and tip:find("Compass", 1, true) ~= nil, tostring(tip))
        check("the tooltip is names/compass_help.txt's text, a line per line",
              type(nl.helpText) == "string" and nl.helpText ~= "" and tip == nl.helpText
                  and select(2, tip:gsub("\n", "")) >= 1,
              tostring(nl.helpText))

        -- An empty file falls back to the built-in wording rather than nothing.
        local savedHelp = nl.helpText
        nl.helpText = ""
        compass({ { dx = 200, dy = 0 } })
        local fallback = Hyperspace.Mouse.tooltip
        nl.helpText = savedHelp
        check("an empty help file falls back to the built-in text",
              type(fallback) == "string" and fallback:find("Compass", 1, true) ~= nil,
              tostring(fallback))
        check("hovering the ? shows no beacon name box", #images == 2, #images.." frames")

        -- The ribbon between dots shows nothing; a dot shows its name box only.
        Hyperspace.Mouse = { position = { x = 670, y = 13 } }
        compass({ { dx = 200, dy = 0 } })
        check("the rest of the ribbon shows no tooltip and no name box",
              Hyperspace.Mouse.tooltip == nil and #images == 2, #images.." frames")
        Hyperspace.Mouse = { position = { x = 728, y = 13 } }
        compass({ { dx = 200, dy = 0 } })
        check("a dot shows its name box but no tooltip",
              Hyperspace.Mouse.tooltip == nil and #images == 3, #images.." frames")

        Hyperspace.App.gui.event_pause = true
        Hyperspace.Mouse = { position = { x = 640, y = 13 } }
        compass({ { dx = 200, dy = 0 } })
        check("no tooltip while an event is open", Hyperspace.Mouse.tooltip == nil)
        Hyperspace.App.gui.event_pause = nil
        Hyperspace.Mouse = savedMouse
    end

    -- The jumps-to-exit pane: the compass's right 24px. Counts the jumps still
    -- to make, so a directly connected exit is 1 and standing on it is a dash.
    do
        local savedMouse = Hyperspace.Mouse
        Hyperspace.Mouse = { position = { x = 512, y = 384 } }

        -- A path 1-2-3-...-n, walked from beacon 1, with the exit wherever
        -- asked. Each case gets its own world level: sharing one would reuse
        -- the previous case's name AND exit caches (see Gotchas).
        local function chain(level, count, exits)
            local locs = loadSector(level, "CIVILIAN", layout(12, level))
            for i = 1, count do
                local neighbours = {}
                if i > 1 then neighbours[#neighbours + 1] = locs[i - 1] end
                if i < count then neighbours[#neighbours + 1] = locs[i + 1] end
                locs[i].connectedLocations = makeVector(neighbours)
                locs[i].beacon = false
            end
            for _, at in ipairs(exits) do locs[at].beacon = true end
            starMap.currentLoc = locs[1]
            images, rects, centered = {}, {}, {}
            renderCallbacks[#renderCallbacks]()
            return locs
        end
        -- The pane's own print: the compass's right pane spans 800..824. Its
        -- text is nudged 2px inwards from the pane's centre, so match on the
        -- pane, not on where the text lands.
        local EXIT_PANE_X = 633 + 191 - 24
        local function paneText()
            for _, c in ipairs(centered) do
                if c.x >= EXIT_PANE_X then return c.text end
            end
        end

        chain(70, 4, { 2 })
        check("an exit one jump away reads 1", paneText() == "1", tostring(paneText()))
        chain(71, 4, { 3 })
        check("an exit two jumps away reads 2", paneText() == "2", tostring(paneText()))
        chain(72, 5, { 5 })
        check("the count is the whole path, not just the neighbours",
              paneText() == "4", tostring(paneText()))
        -- Standing on it: 0 jumps left, which reads as the dash rather than "0"
        -- (user, 2026-09-15).
        chain(73, 4, { 1 })
        check("standing on the exit reads a dash", paneText() == "-", tostring(paneText()))
        chain(74, 4, {})
        check("a sector with no exit reads a dash", paneText() == "-", tostring(paneText()))
        -- Nearest wins where a sector has more than one.
        chain(75, 6, { 3, 5 })
        check("the nearest of several exits wins", paneText() == "2", tostring(paneText()))

        -- An exit that exists but can't be reached: beacon 4 is cut off from
        -- the chain, so the walk must end rather than answer.
        do
            local locs = loadSector(76, "CIVILIAN", layout(12, 76))
            locs[1].connectedLocations = makeVector({ locs[2] })
            locs[2].connectedLocations = makeVector({ locs[1] })
            locs[3].connectedLocations = makeVector({ locs[4] })
            locs[4].connectedLocations = makeVector({ locs[3] })
            locs[4].beacon = true
            starMap.currentLoc = locs[1]
            images, rects, centered = {}, {}, {}
            renderCallbacks[#renderCallbacks]()
            check("an unreachable exit reads a dash", paneText() == "-", tostring(paneText()))
        end

        -- It is part of the compass's art, like the "?": no frame of its own.
        chain(77, 4, { 2 })
        check("the exit pane adds no frame of its own", #images == 2, #images.." frames")
        local marks = {}
        for _, c in ipairs(centered) do
            if c.x >= EXIT_PANE_X then marks[#marks + 1] = c end
        end
        check("the count is bold: drawn twice, 1px apart",
              #marks == 2 and marks[2].x == marks[1].x + 1 and marks[2].y == marks[1].y,
              #marks.." prints")
        -- Stub line height 14 in a 24px pane at y 1 centres at 1 + 5; then 2 lower.
        check("the count sits 2px below the pane's centre line",
              marks[1] and marks[1].y == 1 + 5 + 2, marks[1] and marks[1].y)

        -- Walking the map every frame would be the expensive way to do this, so
        -- the answer is cached per beacon and dropped with the names. Proved by
        -- moving the exit underneath it: within a sector the map doesn't change,
        -- so the stale answer is the correct behaviour, not a bug.
        local locs = chain(78, 4, { 2 })
        check("the count is right before the map is meddled with",
              paneText() == "1", tostring(paneText()))
        locs[2].beacon = false
        locs[4].beacon = true
        images, rects, centered = {}, {}, {}
        renderCallbacks[#renderCallbacks]()
        check("the count is cached per beacon, not re-walked each frame",
              paneText() == "1", tostring(paneText()))

        -- Hovering it, and only it, shows its own tooltip.
        Hyperspace.Mouse = { position = { x = EXIT_PANE_X + 12, y = 13 } }
        chain(79, 4, { 2 })
        check("hovering the exit pane names what the number is",
              Hyperspace.Mouse.tooltip == "Minimum FTL jumps to exit",
              tostring(Hyperspace.Mouse.tooltip))
        check("the exit pane's tooltip is not the compass's",
              Hyperspace.Mouse.tooltip ~= nl.helpText, tostring(Hyperspace.Mouse.tooltip))

        -- A fresh mouse: the stub keeps whatever tooltip was set last, where
        -- the game clears it every frame.
        Hyperspace.App.gui.event_pause = true
        Hyperspace.Mouse = { position = { x = EXIT_PANE_X + 12, y = 13 } }
        chain(80, 4, { 2 })
        check("no exit tooltip while an event is open", Hyperspace.Mouse.tooltip == nil,
              tostring(Hyperspace.Mouse.tooltip))
        Hyperspace.App.gui.event_pause = nil

        -- One pixel past the pane's left edge is the ribbon, which has none.
        Hyperspace.Mouse = { position = { x = 633 + 191 - 24 - 1, y = 13 } }
        chain(81, 4, { 2 })
        check("just left of the exit pane shows no tooltip",
              Hyperspace.Mouse.tooltip == nil, tostring(Hyperspace.Mouse.tooltip))
        Hyperspace.Mouse = savedMouse
    end

    -- Off, only the name box draws.
    local plain = src:gsub("local SHOW_CONNECTIONS = true", "local SHOW_CONNECTIONS = false", 1)
    assert(load(plain, "named_locations_no_compass"))()
    compass({ { dx = 200, dy = 0 } })
    check("SHOW_CONNECTIONS off draws neither ribbon nor dots",
          #images == 1 and #rects == 0, ("%d frames, %d rects"):format(#images, #rects))

    assert(load(src, "named_locations_compass_restore"))()
end

-- Debug readout and ribbon card ----------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    local patched, nR = src:gsub("local DEBUG_READOUT = false", "local DEBUG_READOUT = true", 1)
    check("DEBUG_READOUT constant found, off by default", nR == 1, "gsub replaced "..nR)
    local nC
    patched, nC = patched:gsub("local RIBBON_CARD = false", "local RIBBON_CARD = true", 1)
    check("RIBBON_CARD constant found, off by default", nC == 1, "gsub replaced "..nC)

    -- build.sh must actually turn both on in the debug variant.
    local build = io.open("build.sh"):read("a")
    check("build.sh turns the readout and name card on for the debug build",
          build:find("local DEBUG_READOUT = true", 1, true)
              and build:find("local NAME_CARD = true", 1, true))

    Hyperspace.App.world.bStartedGame = true
    local function render()
        local locs = loadSector(5, "CIVILIAN", layout(12, 52))
        locs[1].connectedLocations = makeVector({
            { loc = { x = locs[1].loc.x + 200, y = locs[1].loc.y }, visited = 0,
              beacon = false, event = { eventName = "GENERIC" } } })
        starMap.currentLoc = locs[1]
        images, rects, centered, debugPrinted, debugPrints = {}, {}, {}, {}, nil
        renderCallbacks[#renderCallbacks]()
    end

    -- Shipped build: nothing extra.
    assert(load(src, "named_locations_nodebug"))()
    render()
    check("the release build draws no readout", #debugPrinted == 0, #debugPrinted.." prints")

    assert(load(patched, "named_locations_debug"))()
    render()
    local readout = debugPrinted[1] and debugPrinted[1].text or ""
    check("the readout reports the box, ship, mouse and ribbon positions",
          readout:find("abs 392,55", 1, true) and readout:find("mouse 512,384", 1, true)
              and readout:find("ribbon ", 1, true), readout)
    check("the readout says the ribbon drew, where, and its dot count",
          readout:find("ribbon 661,1 drew 1 dots", 1, true), readout)
    local envLine = debugPrinted[2] and debugPrinted[2].text or ""
    check("the readout shows the beacon's raw environment fields and chosen type",
          envLine:find("^env code=") and envLine:find("store=", 1, true)
              and envLine:find("nebula=", 1, true) and envLine:find("GENERIC -> ", 1, true),
          envLine)

    -- The name box and the real compass, plus one per card variant, each with
    -- its own label.
    check("the card draws a ribbon per variant", #images == 2 + 3, #images.." frames")
    local labels = 0
    for _, t in ipairs(debugPrinted) do
        if t.text:find("^sizes %d %d %d$") then labels = labels + 1 end
    end
    check("each card row is labelled with its dot sizes", labels == 3, labels.." labels")
    local ys = {}
    for i = 3, #images do ys[#ys + 1] = images[i].y end
    check("card rows step downward", ys[1] < ys[2] and ys[2] < ys[3],
          table.concat(ys, ","))

    -- Which log file print() reaches in game is unconfirmed, so the debug
    -- build shows the last error on screen too. One unreadable connection:
    -- the ribbon's own pcall catches it, so the name and readout still draw.
    do
        -- Its own world level, or the name cache isn't rebuilt and the box
        -- returns before drawing anything.
        local locs = loadSector(57, "CIVILIAN", layout(12, 54))
        locs[1].connectedLocations = makeVector({
            setmetatable({}, { __index = function() error("bad connection") end }) })
        starMap.currentLoc = locs[1]
        images, rects, centered, debugPrinted = {}, {}, {}, {}
        renderCallbacks[#renderCallbacks]()
        local shown, texts = false, {}
        for _, t in ipairs(debugPrinted) do
            texts[#texts + 1] = t.text
            if t.text:find("reading connections failed", 1, true) then shown = true end
        end
        check("the debug build shows the last error on screen", shown,
              table.concat(texts, " | "))
    end

    -- A broken readout must cost the debug extras, not the name.
    local brokenMouse = Hyperspace.Mouse
    Hyperspace.Mouse = setmetatable({}, { __index = function() error("no mouse") end })
    local failedDbg, okDbg = failuresDuring(function()
        local locs = loadSector(11, "CIVILIAN", layout(12, 53))
        starMap.currentLoc = locs[1]
        images, centered, debugPrinted = {}, {}, {}
        renderCallbacks[#renderCallbacks]()
    end)
    Hyperspace.Mouse = brokenMouse
    check("an unreadable mouse doesn't stop the name drawing", okDbg and #centered > 0,
          failedDbg[1])

    assert(load(src, "named_locations_debug_restore"))()
end

-- Name colour and the name card ----------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    Hyperspace.App.world.bStartedGame = true
    local level = 60
    local function render()
        level = level + 1
        local locs = loadSector(level, "CIVILIAN", layout(12, level))
        starMap.currentLoc = locs[1]
        images, rects, centered, debugPrinted, debugPrints = {}, {}, {}, {}, nil
        textColour = nil
        renderCallbacks[#renderCallbacks]()
        return nl.current_name()
    end
    local function named(name)
        local out = {}
        for _, c in ipairs(centered) do
            if c.text == name then out[#out + 1] = c end
        end
        return out
    end
    local function isWhite(c) return c and c.r == 1 and c.g == 1 and c.b == 1 end

    local _, nColour = src:gsub("local NAME_TEXT_COLOUR = { 0.75, 0.75, 0.75, 1 }", "", 1)
    check("NAME_TEXT_COLOUR found, grey 0.75 (user, 2026-09-18)", nColour == 1, "found "..nColour)

    assert(load(src, "named_locations_grey"))()
    local shipped = named(render())
    check("the shipped name is printed grey",
          #shipped == 1 and shipped[1].colour and shipped[1].colour.r == 0.75
              and shipped[1].colour.b == 0.75, #shipped.." prints")

    -- A tint: the name wears it, and it is taken off again before anything else
    -- draws, or the compass would inherit it.
    local tinted = src:gsub("local NAME_TEXT_COLOUR = { 0.75, 0.75, 0.75, 1 }",
                            "local NAME_TEXT_COLOUR = { 0.5, 0.6, 0.7, 1 }", 1)
    assert(load(tinted, "named_locations_tinted"))()
    local name = render()
    local prints = named(name)
    check("a tinted name is printed in NAME_TEXT_COLOUR",
          #prints == 1 and prints[1].colour and prints[1].colour.r == 0.5
              and prints[1].colour.b == 0.7, #prints.." prints")
    check("the tint is reset to white after the name", isWhite(textColour))
    local others = 0
    for _, c in ipairs(centered) do
        if c.text ~= name and not isWhite(c.colour) then others = others + 1 end
    end
    check("nothing but the name is tinted", others == 0, others.." other tinted prints")

    -- A print that fails outright must still reset the tint.
    local realCenter, realAuto = Graphics.freetype.easy_printCenter,
                                 Graphics.freetype.easy_printAutoNewlines
    Graphics.freetype.easy_printCenter = function() error("no font") end
    Graphics.freetype.easy_printAutoNewlines = function() error("no font") end
    failuresDuring(render)
    Graphics.freetype.easy_printCenter, Graphics.freetype.easy_printAutoNewlines = realCenter, realAuto
    check("a failed name print still resets the tint", isWhite(textColour))

    -- The card: every size x colour, labelled, one marked as the current look.
    local _, nCard = src:gsub("local NAME_CARD = false", "", 1)
    check("NAME_CARD found, off by default", nCard == 1, "found "..nCard)
    local card = src:gsub("local DEBUG_READOUT = false", "local DEBUG_READOUT = true", 1)
                    :gsub("local NAME_CARD = false", "local NAME_CARD = true", 1)
    assert(load(card, "named_locations_namecard"))()
    name = render()
    check("the card draws a box per size x colour", #images == 2 + 8, #images.." frames")
    local labels, now = 0, {}
    for _, t in ipairs(debugPrinted) do
        if t.text:find("^%d+ [%a%- ]+") then labels = labels + 1 end
        if t.text:find("(now)", 1, true) then now[#now + 1] = t.text end
    end
    check("each card cell is labelled", labels == 8, labels.." labels")
    check("exactly the shipped look is marked (now)",
          #now == 1 and now[1] == "10 grey (now)", table.concat(now, ","))
    prints = named(name)
    local sizes, colours = {}, {}
    for _, c in ipairs(prints) do
        sizes[c.size] = (sizes[c.size] or 0) + 1
        if c.colour then colours[c.colour.r..","..c.colour.b] = true end
    end
    local nColours = 0
    for _ in pairs(colours) do nColours = nColours + 1 end
    check("the card prints the name at 8 and at 10, four colours each",
          sizes[8] == 4 and sizes[10] == 5 and nColours == 4,
          tostring(sizes[8]).."x8 "..tostring(sizes[10]).."x10 "..nColours.." colours")
    -- The name box is images[1] and the compass images[2]; the card follows.
    local boxBottom = images[1].y + images[1].h
    local cardTop, rowYs = math.huge, {}
    for i = 3, #images do
        cardTop = math.min(cardTop, images[i].y)
        rowYs[images[i].y] = true
    end
    local rows = 0
    for _ in pairs(rowYs) do rows = rows + 1 end
    check("the card sits below the name box, in two rows",
          cardTop > boxBottom and rows == 2, "top "..cardTop.." rows "..rows)
    check("the tint is reset to white after the card", isWhite(textColour))

    assert(load(src, "named_locations_namecard_restore"))()
end

-- Crew log ------------------------------------------------------------------

do
    local src = io.open(root.."named_locations.lua"):read("a")
    local build = io.open("build.sh"):read("a")
    check("build.sh turns the crew log's debug view on for the debug build",
          build:find("local CREW_PROBE = true", 1, true) ~= nil)
    local xml = io.open(root.."../hyperspace.xml.append"):read("a")
    check("crew_joins.lua is loaded by the mod",
          xml:find("data/named_locations/crew_joins.lua", 1, true) ~= nil)
    check("the probe's variable is no longer declared",
          not xml:find("nl_probe", 1, true))

    -- The storage menu entry and the dialog.
    local ev = io.open(root.."../events_special_storage.xml.append"):read("a")
    check("not in STORAGE_CHECK_REAL, the menu at empty beacons and after events",
          not ev:find('name="STORAGE_CHECK_REAL"', 1, true))
    for _, menu in ipairs({ "STORAGE_CHECK_BUTTON" }) do
        local hook = ev:match('<mod:findName type="event" name="'..menu..'">(.-)</mod:findName>')
        check(menu.." gets a Check the crew log choice at its top level",
              hook and hook:find("<mod%-append:choice") and hook:find("Check the crew log.", 1, true)
                   and hook:find("<loadEvent>NL_CREW_LOG</loadEvent>", 1, true)
                   and hook:find('name="nl_log_step" op="set" val="0"', 1, true), hook)
    end
    check("the mission report is left alone", not ev:find("STORAGE_CHECK_STATUS", 1, true))
    -- The crash of 2026-09-18: <event load> is built with the event holding
    -- it, so a log dialog loading a log dialog built forever. Only
    -- <loadEvent> may reach one.
    check("nothing <event load>s a log dialog (it built forever and crashed FTL)",
          not ev:find('load="NL_', 1, true))
    local body = ev:match('<event name="NL_CREW_LOG">(.-)\n</event>')
    check("the log pages older and newer through nl_log_step and loadEvent",
          body and body:find('name="nl_log_step" op="set" val="1"/>%s*<loadEvent>NL_CREW_LOG</loadEvent>')
               and body:find('name="nl_log_step" op="set" val="2"/>%s*<loadEvent>NL_CREW_LOG</loadEvent>'), body)
    check("Return goes back to the storage menu", body and body:find('<event load="STORAGE_CHECK"/>', 1, true), body)
    check("the placeholder is the text the mod looks for",
          body and body:find("<text>The crew log could not be read.</text>", 1, true)
               and src:find('"The crew log could not be read."', 1, true), body)
    check("nl_log_step is declared", xml:find('name="nl_log_step"', 1, true) ~= nil)
    check("no log event is named STORAGE_CHECK_*, which reads as the storage menu",
          not ev:find('<event name="STORAGE_CHECK_', 1, true))

    local patched, nP = src:gsub("local CREW_PROBE = false", "local CREW_PROBE = true", 1)
    check("CREW_PROBE found, off by default", nP == 1, "found "..nP)
    patched = patched:gsub("local DEBUG_READOUT = false", "local DEBUG_READOUT = true", 1)
    local nRender = #renderCallbacks
    assert(load(patched, "named_locations_crewlog"))()
    local pre = internalCallbacks.PRE_CREATE_CHOICEBOX[#internalCallbacks.PRE_CREATE_CHOICEBOX]
    local post = internalCallbacks.POST_CREATE_CHOICEBOX[#internalCallbacks.POST_CREATE_CHOICEBOX]
    local tick = internalCallbacks.ON_TICK[#internalCallbacks.ON_TICK]
    check("the log reads crew on ON_TICK, not from a render callback",
          tick ~= nil and #renderCallbacks == nRender + 1, (#renderCallbacks - nRender).." render callbacks")
    local log = nl.crewLog

    -- Storage ---------------------------------------------------------------
    local pv = Hyperspace.playerVariables
    log.pack_text(pv, "nl_t_", "Rankin", 4)
    check("a name packs and unpacks", log.unpack_text(pv, "nl_t_", 4) == "Rankin")
    log.pack_text(pv, "nl_t_", "Abcdefghijklmnopqrst", 4)
    check("a long name is cut at 16 characters", log.unpack_text(pv, "nl_t_", 4) == "Abcdefghijklmnop")
    log.pack_text(pv, "nl_t_", "O'Neil-J. 7", 4)
    check("punctuation, spaces and digits survive", log.unpack_text(pv, "nl_t_", 4) == "O'Neil-J. 7")
    log.pack_text(pv, "nl_t_", "Jos\195\169", 4)
    check("non-ASCII is stored as ?", log.unpack_text(pv, "nl_t_", 4) == "Jos??")
    local maxv = 0
    log.pack_text(pv, "nl_t_", "~~~~~~~~~~~~~~~~", 4)
    for i = 1, 4 do maxv = math.max(maxv, pvStore["nl_t_"..i]) end
    check("a packed variable fits a signed 32-bit int", maxv < 2^31, maxv)
    log.pack_text(pv, "nl_t_", "", 4)
    check("an empty name stays empty", log.unpack_text(pv, "nl_t_", 4) == "")

    -- Every name the allocator makes comes back from its recipe.
    local bad, total = {}, 0
    for sector = 0, 7 do
        for salt = 1, 12 do
            local locs = loadSector(sector, "CIVILIAN", layout(20, salt * 13 + sector))
            for _, name in ipairs(namesFor(locs)) do
                total = total + 1
                local back, s = log.decode_place(log.encode_place(name, sector))
                if back ~= name or s ~= sector then bad[#bad + 1] = name.." -> "..tostring(back) end
            end
        end
    end
    check("every generated name survives its recipe ("..total.." names)", #bad == 0, bad[1])
    for _, displayName in pairs(nl.fixed) do
        check("pinned name '"..displayName.."' survives its recipe",
              log.decode_place(log.encode_place(displayName, 3)) == displayName)
    end
    for _, words in pairs(nl.secondsByEnv) do
        for _, w in ipairs(words) do
            local name = nl.bases[1].." "..w
            if log.decode_place(log.encode_place(name, 1)) ~= name then bad[#bad + 1] = name end
        end
    end
    check("every environment word survives, two-word ones too", #bad == 0, bad[1])
    local none, s = log.decode_place(log.encode_place(nil, 5))
    check("no name is stored as none, sector kept", none == nil and s == 5)
    check("a name not from the lists is stored as none",
          log.decode_place(log.encode_place("Nowhere Special", 2)) == nil)
    check("a recipe fits a signed 32-bit int",
          log.encode_place(nl.bases[#nl.bases].." Omega", 63) < 2^31)

    -- Watching the crew -----------------------------------------------------
    local function crewmem(id, name, species)
        -- CountForVictory: alive, or dead and waiting in the clone bay. A
        -- dying crew member (health 0, animation still playing) has stopped
        -- counting before bDead is set -- seen in game, 2026-09-18.
        return { iShipId = 0, currentShipId = 0, iRoomId = 1, species = species,
                 bDead = false, cloning = false, bFighting = false, bSuffocating = false,
                 health = { first = 100, second = 100 }, extend = { selfId = id },
                 blueprint = { desc = { title = { GetText = function() return species:sub(1,1):upper()..species:sub(2) end } } },
                 CountForVictory = function(self)
                     return (not self.bDead and self.health.first > 0) or self.cloning
                 end,
                 GetName = function() return name end }
    end
    local fires = {}
    local function shipmgr(id)
        return { bJumping = false, iCustomizeMode = 0, bDestroyed = false,
                 GetFireCount = function(_, room) return fires[id.."/"..room] or 0 end }
    end
    local drone = crewmem(99, "Drone", "drone")
    drone.CountForVictory = function() return false end
    local crew = { crewmem(1, "Rankin", "engi"), crewmem(2, "Vasquez", "human"), drone }
    local realShips = Hyperspace.ships
    Hyperspace.ships = { player = shipmgr(0) }
    for k in pairs(pvStore) do if k:find("^nl_log") then pvStore[k] = nil end end

    local function ticks(n)
        crewFactory.crewMembers = makeVector(crew)
        for _ = 1, n or 1 do tick() end
    end
    local function confirm() ticks(log.CONFIRM_TICKS + 1) end
    local function newest(k) return log.line(k or 1) end
    local function has(text, s) return text:find(s, 1, true) ~= nil end

    local locs = loadSector(2, "CIVILIAN", layout(12, 70))
    local names = namesFor(locs)
    starMap.currentLoc = locs[1]
    for _, cb in ipairs(newCallbacks) do cb() end
    ticks()
    check("a new game logs the starting crew as original crew, drones left out",
          log.size() == 2 and has(newest(), "was original crew at "..names[1])
              and not has(newest(1)..newest(2), "Drone"), newest())
    check("an entry reads sector, name, species, phrase and beacon",
          newest(2) == "Sector 3 - Rankin (Engi), was original crew at "..names[1]
              or newest(1) == "Sector 3 - Rankin (Engi), was original crew at "..names[1],
          newest(1).." | "..newest(2))

    -- Joins, from the event showing.
    starMap.currentLoc = locs[2]
    pre({ eventName = "DUSK_SLAVER_TRADE_BUY_2" })   -- the beacon's first dialog
    crew[#crew + 1] = crewmem(3, "Bob", "human")
    ticks()
    check("a join takes its phrase from the event showing, at this beacon",
          newest() == "Sector 3 - Bob (Human), freed from slavers at "..names[2], newest())
    -- Caught when the next dialog opens, before its own name counts.
    crew[#crew + 1] = crewmem(4, "Ana", "zoltan")
    crewFactory.crewMembers = makeVector(crew)
    pre({ eventName = "REPUTATION_UPDATE_REBEL" })
    check("a dialog opening catches a join under the previous event",
          has(newest(), "Ana (Zoltan), freed from slavers"), newest())
    -- SLAVER_FRIENDLY loads SLAVER_OFFERS, and the game reports the outer name.
    starMap.currentLoc = locs[3]
    pre({ eventName = "SLAVER_FRIENDLY" })
    pre({ eventName = "REPUTATION_UPDATE_REBEL" })
    crew[#crew + 1] = crewmem(5, "Tam", "orchid")
    ticks()
    check("SLAVER_FRIENDLY's slave is freed from slavers",
          has(newest(), "Tam (Orchid), freed from slavers at "..names[3]), newest())
    starMap.currentLoc = locs[4]
    pre({ eventName = "REBEL_CIRCUS" })
    crew[#crew + 1] = crewmem(6, "Lu", "rock")
    ticks()
    check("a new beacon forgets the last one's events",
          has(newest(), "Lu (Rock), joined the crew at "..names[4]), newest())
    -- The storage menu only counts while it is the newest thing shown.
    pre({ eventName = "STORAGE_CHECK_CLONECANNON" })
    crew[#crew + 1] = crewmem(7, "Kit", "human")
    ticks()
    check("a crew member made in the storage menu was created aboard",
          has(newest(), "Kit (Human), created aboard"), newest())
    pre({ eventName = "DISTRESS_STRANDED" })
    crew[#crew + 1] = crewmem(8, "Dee", "human")
    ticks()
    check("after the storage menu, a later event decides",
          has(newest(), "Dee (Human), rescued"), newest())

    -- A beacon's first dialog is the arrival: no crew read there.
    starMap.currentLoc = locs[5]
    local touched = false
    crew[#crew + 1] = setmetatable({}, { __index = function() touched = true end })
    crewFactory.crewMembers = makeVector(crew)
    pre({ eventName = "ARRIVAL" })
    table.remove(crew)
    check("a beacon's first dialog doesn't read the crew", not touched)
    -- Mid-jump the crew list must not be touched at all (crashed FTL, 2026-09-18).
    crew[#crew + 1] = setmetatable({}, { __index = function() touched = true end })
    Hyperspace.ships.player.bJumping = true
    ticks()
    Hyperspace.ships.player.bJumping = false
    table.remove(crew)
    check("the crew list isn't read mid-jump", not touched)

    -- Losses ------------------------------------------------------------------
    local function find(id) for i, c in ipairs(crew) do if c.extend.selfId == id then return c, i end end end
    local before = log.size()
    local r = find(1)
    r.bDead, r.cloning = true, true
    confirm()
    check("a death waiting in the clone bay is no loss", log.size() == before)
    r.bDead, r.cloning = false, false
    -- Stops counting for a moment and comes back: never logged.
    r.health.first = 0
    ticks(5)
    r.health.first = 100
    confirm()
    check("a blip shorter than the confirmation is never logged", log.size() == before, newest())
    -- Dying: health 0 before bDead is set.
    r.health.first = 0
    ticks()
    check("a loss waits for confirmation", log.size() == before)
    confirm()
    check("a crew member dying before bDead is set died",
          log.size() == before + 1 and newest() == "Sector 3 - Rankin (Engi), died at "..names[5], newest())

    local function dies(id, setup)
        local c = find(id)
        setup(c)
        ticks()                 -- the last tick they count, circumstances read
        c.bDead = true
        confirm()
        return newest()
    end
    check("dying while suffocating: suffocated",
          has(dies(2, function(c) c.bSuffocating = true end), "Vasquez (Human), suffocated"), newest())
    fires["0/4"] = 2
    check("dying in a burning room: burned to death",
          has(dies(3, function(c) c.iRoomId = 4 end), "Bob (Human), burned to death"), newest())
    check("dying while fighting aboard: killed by boarders",
          has(dies(4, function(c) c.bFighting = true end), "Ana (Zoltan), killed by boarders"), newest())
    Hyperspace.ships.enemy = shipmgr(1)
    check("dying aboard the enemy ship: killed while boarding",
          has(dies(5, function(c) c.currentShipId = 1; c.bFighting = true end), "Tam (Orchid), killed while boarding"), newest())
    -- Left aboard the enemy ship when we jump: gone from the list, filed at
    -- the beacon they were lost at, not the one we arrive at.
    local lu = find(6)
    lu.currentShipId = 1
    ticks()
    local _, iLu = find(6)
    table.remove(crew, iLu)
    Hyperspace.ships.enemy = nil
    starMap.currentLoc = locs[6]
    confirm()
    check("left aboard an enemy ship: lost aboard it, at the old beacon",
          newest() == "Sector 3 - Lu (Rock), lost aboard an enemy ship at "..names[5], newest())
    -- The words are the user's, from names/crew_losses.txt.
    check("loss phrases come from crew_losses.txt",
          nl.lossPhrases and nl.lossPhrases.enemy_ship == "lost aboard an enemy ship")
    local savedPhrase = nl.lossPhrases.enemy_ship
    nl.lossPhrases.enemy_ship = "left behind"
    check("rewording a loss phrase rewords old entries, meaning kept",
          has(newest(), "Lu (Rock), left behind at"), newest())
    nl.lossPhrases.enemy_ship = savedPhrase
    -- The situation numbers are in saves: the mod and the generator must agree.
    local gen = io.open("gen_crew_joins.py"):read("a")
    local pyList = gen:match('LOSS_SITUATIONS = %(([^)]*)%)')
    local luaList = src:match('local LOSS_SITUATIONS = {([^}]*)}')
    check("the mod's loss situations match the generator's, in order",
          pyList and luaList and pyList:gsub("[%s\"]", "") == luaList:gsub("[%s\"]", ""),
          tostring(pyList).." | "..tostring(luaList))
    -- Gone without dying: left the crew.
    local _, iKit = find(7)
    table.remove(crew, iKit)
    confirm()
    check("gone from the list without dying: left the crew",
          has(newest(), "Kit (Human), left the crew at "..names[6]), newest())
    -- Revived after a logged loss: joins again.
    local rankin = find(1)
    rankin.health.first = 100
    ticks()
    check("someone back after a logged loss joins again",
          has(newest(), "Rankin (Engi), joined the crew"), newest())

    -- How a fight ended ---------------------------------------------------------
    starMap.currentLoc = locs[7]
    pre({ eventName = "DISTRESS_PIRATE_AMBUSH" })     -- rescued, but the fight comes after
    local grunt = crewmem(50, "Grunt", "human")
    grunt.iShipId = 1
    crew[#crew + 1] = grunt
    Hyperspace.ships.enemy = shipmgr(1)
    ticks()
    Hyperspace.ships.enemy.bDestroyed = true
    ticks()
    crew[#crew + 1] = crewmem(9, "Wren", "slug")
    ticks()
    check("found after destroying a ship: pulled from the wreckage, over earlier events",
          has(newest(), "Wren (Slug), pulled from the wreckage"), newest())
    starMap.currentLoc = locs[8]
    Hyperspace.ships.enemy = shipmgr(1)
    grunt.health.first = 100
    ticks()
    grunt.health.first = 0
    ticks()
    crew[#crew + 1] = crewmem(10, "Oz", "mantis")
    ticks()
    check("freed after killing a ship's crew: freed from a defeated ship",
          has(newest(), "Oz (Mantis), freed from a defeated ship"), newest())
    pre({ eventName = "PIRATE_SURRENDER_ACCEPT" })
    crew[#crew + 1] = crewmem(11, "Pim", "human")
    ticks()
    check("an event after the fight's end still comes first",
          has(newest(), "Pim (Human), surrendered"), newest())
    local _, iG = find(50)
    table.remove(crew, iG)
    Hyperspace.ships.enemy = nil

    -- A store: its own event isn't a join event, so the beacon decides.
    local storeEvent
    for name, env in pairs(nl.eventEnv) do
        local matched = name:find("^STORAGE_CHECK_") ~= nil
        for w in name:gmatch("[^_]+") do matched = matched or nl.joinWords[w] ~= nil end
        if env == "store" and not matched then storeEvent = name break end
    end
    starMap.currentLoc = locs[9]
    locs[9].event = { eventName = storeEvent }
    pre({ eventName = storeEvent })
    crew[#crew + 1] = crewmem(12, "Sal", "mantis")
    ticks()
    check("a join at a store beacon is a hire", has(newest(), "Sal (Mantis), hired"), newest())

    -- A reload: the save's entries stay, the crew as they are is no join.
    local size = log.size()
    for _, cb in ipairs(loadCallbacks) do cb() end
    ticks()
    check("a reload is a new baseline, not a wave of joins", log.size() == size, log.size())

    -- The debug view.
    images, rects, centered, debugPrinted = {}, {}, {}, {}
    local drawFailed = failuresDuring(renderCallbacks[#renderCallbacks])
    local shown = { drawFailed[1] }
    for _, t in ipairs(debugPrinted) do shown[#shown + 1] = t.text end
    shown = table.concat(shown, "\n")
    check("the debug view shows the events (none since the reload) and the newest log line",
          has(shown, "events: none yet") and has(shown, "log "..newest()), shown)
    pre({ eventName = "REBEL_CIRCUS" })
    images, rects, centered, debugPrinted = {}, {}, {}, {}
    renderCallbacks[#renderCallbacks]()
    -- Found by text, not position: the readout's own lines come first.
    local eventsLine
    for _, t in ipairs(debugPrinted) do
        if t.text:find("^events: ") then eventsLine = t.text end
    end
    check("the debug view shows events seen since the reload",
          eventsLine == "events: REBEL_CIRCUS", eventsLine)

    -- The ring: past LOG_ENTRIES the oldest drop off.
    local first = newest(size)
    for i = 1, log.ENTRIES do
        crew[#crew + 1] = crewmem(1000 + i, "N"..i, "human")
        ticks()
    end
    check("the log holds "..log.ENTRIES.." entries", log.size() == log.ENTRIES, log.size())
    check("the newest is first", has(newest(), "N"..log.ENTRIES.." (Human)"), newest())
    check("the oldest dropped off", has(newest(log.ENTRIES), "N1 (Human)"), newest(log.ENTRIES))
    check("the variables stay within "..log.ENTRIES.." slots",
          pvStore["nl_log_"..(log.ENTRIES + 1).."_w"] == nil)

    -- The dialogs ----------------------------------------------------------------
    local PLACEHOLDER = "The crew log could not be read."
    local box = {}
    local function open(step, name)
        pvStore.nl_log_step = step
        box.mainText = PLACEHOLDER
        post(box, { eventName = name or "NL_CREW_LOG" })
        return box.mainText
    end
    local page1 = open(0)
    check("the log dialog's text is replaced with the newest page",
          has(page1, "newest first, 1-"..log.PAGE_SIZE.." of "..log.ENTRIES) and has(page1, newest()), page1)
    check("the step is used up", pvStore.nl_log_step == 0)
    local _, lines = page1:gsub("\nSector ", "")
    check("a page holds "..log.PAGE_SIZE.." entries", lines == log.PAGE_SIZE, lines)
    local page2 = open(1)
    check("Older shows the next page", has(page2, (log.PAGE_SIZE + 1).."-"..(2 * log.PAGE_SIZE)), page2)
    check("Newer goes back", open(2) == page1)
    check("Newer on the newest page stays there", open(2) == page1)
    for _ = 1, log.ENTRIES do open(1) end
    local lastPage = box.mainText
    check("Older past the end stays on the last page",
          has(lastPage, "of "..log.ENTRIES) and open(1) == lastPage, lastPage)
    check("reopening from the storage menu starts at the newest", open(0) == page1)
    check("known by its text if the game reports another name", open(1, "") == page2)
    box.mainText = "other"
    post(box, { eventName = "SOME_OTHER_EVENT" })
    check("other dialogs are left alone", box.mainText == "other")
    -- A new game empties it.
    for _, cb in ipairs(newCallbacks) do cb() end
    check("a new game starts an empty log", has(open(0), "No one has joined or left"), box.mainText)

    -- A crew member the log can't read costs the log, not the name box.
    crew[#crew + 1] = setmetatable({}, { __index = function() error("bad crew") end })
    crewFactory.crewMembers = makeVector(crew)
    local failed = failuresDuring(tick)
    images, centered = {}, {}
    local okDraw = pcall(renderCallbacks[#renderCallbacks])
    table.remove(crew)
    check("an unreadable crew member doesn't take the name box down",
          okDraw and #centered > 0 and failed[1] and failed[1]:find("watching the crew", 1, true), failed[1])
    -- Without Hyperspace.ships (the menu, or the other tests) the log keeps out of the way.
    Hyperspace.ships = nil
    check("no ships: the tick does nothing and reports nothing", #failuresDuring(tick) == 0)

    Hyperspace.ships = realShips
    crewFactory.crewMembers = makeVector({})
    assert(load(src, "named_locations_crewlog_restore"))()
end

-- A beacon with no name -----------------------------------------------------
-- 2026-09-14: the beta lost the box and ribbon after the first beacon of a
-- base MV sector. The one silent path was a beacon missing from the name
-- cache, so it now renames once, then draws as UNNAMED and says why.

do
    local src = io.open(root.."named_locations.lua"):read("a")
    -- Since 1.0 the release ships with the strip on (it was the beta's).
    local beta = src
    check("SHOW_ERRORS on in the release source",
          src:find("\nlocal SHOW_ERRORS = true\n", 1, true) ~= nil)
    check("FIT_SINGLE_LINE off in the release source",
          src:find("\nlocal FIT_SINGLE_LINE = false\n", 1, true) ~= nil)
    local build = io.open("build.sh"):read("a")
    check("build.sh makes no beta build",
          not build:find("variant beta", 1, true))

    Hyperspace.App.world.bStartedGame = true
    assert(load(beta, "named_locations_show_errors"))()
    local function render()
        images, centered, rects, debugPrinted = {}, {}, {}, {}
        renderCallbacks[#renderCallbacks]()
    end

    -- A beacon MV moves after the sector was named: named again, not lost.
    local locs = loadSector(61, "CIVILIAN", layout(12, 61))
    starMap.currentLoc = locs[1]
    render()
    locs[2].loc = { x = locs[2].loc.x + 3, y = locs[2].loc.y + 5 }
    starMap.currentLoc = locs[2]
    local failedMoved = failuresDuring(render)
    local movedName = centered[1] and centered[1].text
    check("a beacon moved after naming is named again, not lost",
          movedName and movedName ~= "Uncharted" and #failedMoved == 0,
          failedMoved[1] or tostring(movedName))

    -- Mid-jump: nothing drawn, nothing reported, and no rename spent.
    Hyperspace.ships = { player = { bJumping = true } }
    local failedJump = failuresDuring(render)
    check("mid-jump the box hides instead of showing Uncharted",
          #images == 0 and #centered == 0 and #failedJump == 0,
          failedJump[1] or (#images.." frames"))
    Hyperspace.ships = { player = { bJumping = false } }
    render()
    check("after the jump the box is back", #images == 2 and centered[1] ~= nil,
          #images.." frames")
    Hyperspace.ships = nil

    -- Between sectors the current beacon isn't on the map (one sector's
    -- beacon against the other's map): nothing to name, nothing drawn or logged.
    starMap.currentLoc = { loc = { x = 9999, y = 9999 }, visited = 0, beacon = false,
                           connectedLocations = makeVector({}),
                           event = { eventName = "GENERIC" } }
    local failedGap = failuresDuring(render)
    check("between sectors (beacon not on the map) the box hides silently",
          #images == 0 and #centered == 0 and #failedGap == 0,
          failedGap[1] or (#images.." frames"))

    -- A beacon on the map with no name is a real fault: it draws as Uncharted
    -- and says why. An empty base list is the easy way to get one.
    local savedBases = nl.bases
    nl.bases = {}
    local ul = loadSector(64, "CIVILIAN", layout(12, 64))
    starMap.currentLoc = ul[1]
    local failedGone, okGone = failuresDuring(render)
    local shown = centered[1] and centered[1].text
    check("a beacon with no name draws as Uncharted, box and compass both",
          okGone and shown == "Uncharted" and #images == 2,
          tostring(shown).." "..#images.." frames")
    local said = false
    for _, line in ipairs(failedGone) do
        if line:find("which is on the map", 1, true) then said = true end
    end
    check("a beacon with no name says why", said, failedGone[1])
    local strip = false
    for _, t in ipairs(debugPrinted) do
        if t.text:find("no name for beacon", 1, true) then strip = true end
    end
    check("the release shows the error on screen", strip)

    -- Five seconds on, the same error (still happening, so still reported)
    -- must not keep the strip up.
    local realTime = os.time
    local later = realTime() + 6
    os.time = function() return later end
    failuresDuring(render)
    local stillShown = false
    for _, t in ipairs(debugPrinted) do
        if t.text:find("failed:", 1, true) then stillShown = true end
    end
    os.time = realTime
    check("the error strip clears after 5 seconds", not stillShown)
    check("the name still shows once the strip clears",
          centered[1] and centered[1].text == "Uncharted")

    -- With SHOW_ERRORS off it still names it Uncharted, but draws no strip.
    local quiet, nQ = src:gsub("\nlocal SHOW_ERRORS = true\n", "\nlocal SHOW_ERRORS = false\n", 1)
    check("SHOW_ERRORS can be switched off", nQ == 1, "gsub replaced "..nQ)
    assert(load(quiet, "named_locations_no_show_errors"))()
    local rl = loadSector(62, "CIVILIAN", layout(12, 62))
    starMap.currentLoc = rl[1]
    failuresDuring(render)
    check("SHOW_ERRORS off shows no error strip",
          #debugPrinted == 0 and centered[1] and centered[1].text == "Uncharted",
          #debugPrinted.." prints")
    nl.bases = savedBases
end

-- Failures stay contained -------------------------------------------------
-- One sector once lost its box entirely (2026-09-13). Whatever goes wrong must
-- cost at most the part that broke, be logged once, and never repeat per frame.

do
    -- Two unreadable beacons: one throws, one has NaN coordinates.
    local ls = loadSector(13, "CIVILIAN", layout(12, 31))
    ls[5].loc = nil
    ls[6].loc = { x = 0/0, y = 10 }
    local names
    local failed, ok, err = failuresDuring(function()
        names = namesFor(ls); namesFor(ls)
    end)
    local named, uniq, dup = 0, {}, 0
    for i = 1, 12 do
        if names[i] then
            named = named + 1
            if uniq[names[i]] then dup = dup + 1 end
            uniq[names[i]] = true
        end
    end
    check("bad beacons don't stop the rest being named", ok and named == 10 and dup == 0,
          (err or "")..named.." named, "..dup.." dupes")
    check("each bad beacon logged once", #failed == 2, #failed.." lines: "..tostring(failed[1]))

    -- A throw partway through naming: logged once, and not retried every frame.
    local reads = 0
    local items = loadSector(14, "CIVILIAN", layout(12, 32))
    starMap.locations = setmetatable({ size = function() return #items end }, {
        __index = function(_, k)
            if type(k) == "number" then reads = reads + 1; return items[k + 1] end
        end })
    local savedFixed = nl.fixed
    nl.fixed = setmetatable({}, { __index = function() error("boom") end })
    failed, ok, err = failuresDuring(function() for _ = 1, 5 do namesFor(items) end end)
    nl.fixed = savedFixed
    check("a naming error doesn't escape", ok, err)
    check("a naming error is logged once", #failed == 1 and failed[1]:find("boom", 1, true),
          #failed.." lines: "..tostring(failed[1]))
    check("a naming error isn't retried every frame", reads == #items, reads.." beacon reads")

    -- Saved pins unreadable: name the sector without them.
    local realPv = Hyperspace.playerVariables
    Hyperspace.playerVariables = setmetatable({}, {
        __index = function() error("no variables") end,
        __newindex = function() error("no variables") end })
    ls = loadSector(15, "CIVILIAN", layout(12, 33))
    failed, ok, err = failuresDuring(function() names = namesFor(ls) end)
    Hyperspace.playerVariables = realPv
    local blank = 0
    for i = 1, 12 do if not names[i] then blank = blank + 1 end end
    check("unreadable pins still name every beacon", ok and blank == 0, err or (blank.." blank"))
    check("unreadable pins logged once", #failed == 1 and failed[1]:find("saved pins", 1, true),
          #failed.." lines: "..tostring(failed[1]))

    -- Drawing throws: the callback survives and logs once, however many frames.
    local drawCb = renderCallbacks[#renderCallbacks]
    local realMeasure = Graphics.freetype.easy_measurePrintLines
    Graphics.freetype.easy_measurePrintLines = function() error("no font") end
    failed, ok, err = failuresDuring(function() drawCb(); drawCb(); drawCb() end)
    Graphics.freetype.easy_measurePrintLines = realMeasure
    check("a drawing error doesn't escape", ok, err)
    check("a drawing error is logged once", #failed == 1 and failed[1]:find("drawing the box", 1, true),
          #failed.." lines: "..tostring(failed[1]))
end

-- Settings: the addon menu's two toggles ------------------------------------

do
    -- The whole point of the 2026-09-18 restructure is that these are
    -- independent. Identify the frames by their art rather than by index:
    -- which frame is images[1] is exactly what a toggle changes.
    local function framePaths()
        local seen = {}
        for _, img in ipairs(images) do
            if img.path:match("^named_locations/frame_small_%d+%.png$") then seen.name = true
            elseif img.path == "named_locations/frame_compass_24.png" then seen.compass = true end
        end
        return seen
    end

    -- Its own copy of the mod, and its own callback: by this point in the suite
    -- every earlier block has left a patched copy registered, and rendering all
    -- of them at once would count their frames too.
    assert(load(io.open(root.."named_locations.lua"):read("a"), "named_locations_settings"))()
    local drawCb = renderCallbacks[#renderCallbacks]

    local function renderWith(nameBox, compass)
        Hyperspace.metaVariables.nl_set_name_box = nameBox
        Hyperspace.metaVariables.nl_set_compass = compass
        images, rects, centered = {}, {}, {}
        drawCb()
        return framePaths()
    end

    Hyperspace.App.world.bStartedGame = true
    Hyperspace.App.world.starMap.bOpen = false
    loadSector(2, "PIRATE", layout(20, 5))

    -- 0 is what a profile that has never opened the menu reads, and it has to
    -- mean on -- a metaVariable declared val="1" does not reach an existing
    -- profile. This is the check that the whole encoding exists for.
    local both = renderWith(0, 0)
    check("never-set settings default to showing both parts",
          both.name and both.compass, "name="..tostring(both.name).." compass="..tostring(both.compass))

    local noName = renderWith(2, 1)
    check("the name box off leaves the compass drawing",
          not noName.name and noName.compass,
          "name="..tostring(noName.name).." compass="..tostring(noName.compass))

    local noCompass = renderWith(1, 2)
    check("the compass off leaves the name box drawing",
          noCompass.name and not noCompass.compass,
          "name="..tostring(noCompass.name).." compass="..tostring(noCompass.compass))

    local neither = renderWith(2, 2)
    check("both off draws nothing at all",
          not neither.name and not neither.compass and #images == 0, #images.." frames")

    local on = renderWith(1, 1)
    check("explicitly on shows both parts", on.name and on.compass,
          "name="..tostring(on.name).." compass="..tostring(on.compass))

    -- The compass still lands where it always did with no name box above it:
    -- it is drawn at its own fixed coordinates, which is why it can outlive the
    -- box. 633,1 is the bright line, less the 4px glow margin.
    renderWith(2, 1)
    check("the compass keeps its position with the name box off",
          #images == 1 and images[1].x == 633 - 4 and images[1].y == 1 - 4,
          #images.." frames at "..tostring(images[1] and (images[1].x..","..images[1].y)))

    -- An unreadable store must not take the mod down with it: fail to on, and
    -- say so once rather than once a frame.
    local realMv = Hyperspace.metaVariables
    Hyperspace.metaVariables = nil
    local failed, ok, err = failuresDuring(function()
        images = {}
        drawCb(); drawCb()
    end)
    local shown = framePaths()
    Hyperspace.metaVariables = realMv
    check("an unreadable setting still draws both parts", ok and shown.name and shown.compass,
          err or ("name="..tostring(shown.name).." compass="..tostring(shown.compass)))
    check("an unreadable setting is logged once per part", #failed == 2,
          #failed.." lines: "..tostring(failed[1]))

    renderWith(0, 0)
end

-- The settings menu's XML ----------------------------------------------------

do
    local xml = io.open("../NamedLocations/data/"
                        .."events_addon_icon.xml.append"):read("a")
    local decl = io.open("../NamedLocations/data/"
                         .."hyperspace.xml.append"):read("a")
    local src = io.open(root.."named_locations.lua"):read("a")

    -- Every setting the Lua knows about must be reachable from the menu, and
    -- both of its states must be. A pair that covers only lvl 1 and lvl 2 would
    -- leave a never-opened profile (0) with no choice shown at all -- a menu
    -- with a missing row, which nothing in game would explain.
    for key, var in src:gmatch("(%w+) = { var = \"([%w_]+)\"") do
        check("the menu offers a setting for "..key,
              xml:find('req="'..var..'"', 1, true) ~= nil, var.." missing from the menu")
        check(var.." covers never-set and on in one choice",
              xml:find('req="'..var..'" blue="false" lvl="0" max_lvl="1"', 1, true) ~= nil,
              "no lvl=0 max_lvl=1 choice")
        check(var.." has an off choice", xml:find('req="'..var..'" blue="false" lvl="2"', 1, true) ~= nil,
              "no lvl=2 choice")
        check(var.." is declared as a metaVariable",
              decl:find('<metaVariable name="'..var..'"', 1, true) ~= nil, "not declared")
        -- Each choice must set the other value and reopen the menu, or the
        -- toggle is one-way or silently closes.
        local sets = select(2, xml:gsub('<metaVariable name="'..var..'" op="set"', ""))
        check(var.." is set from both of its choices", sets == 2, sets.." setters")
    end

    -- The icon's art is named from the event, so a rename silently loses it.
    local event = xml:match('<event name="(ADDON_[%w_]+)"')
    check("the menu hangs off an ADDON_ event", event ~= nil, tostring(event))
    local icon = event and event:sub(7):lower()
    for _, suffix in ipairs({ "_on", "_select2" }) do
        local path = "../NamedLocations/img/addons/"
                     ..icon..suffix..".png"
        local fh = io.open(path, "rb")
        check("the addon strip's "..icon..suffix..".png exists", fh ~= nil, path)
        if fh then fh:close() end
    end
end

print("\nsample: "..table.concat({n1[1], n1[2], n1[3], n1[4], n1[5], n1[6]}, " | "))
print(fails == 0 and "\nALL PASS" or ("\n"..fails.." FAILURES"))
