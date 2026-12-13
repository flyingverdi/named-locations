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

renderCallbacks = {}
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
imagePaths, scales, rendered = {}, {}, 0
images, tx, ty = {}, 0, 0
-- Real dimensions of a shipped image, read from its PNG header, so tests check
-- the actual art rather than a number the stub made up.
local function pngSize(path)
    local f = io.open("../NamedLocations/img/"..path, "rb")
    if not f then return nil end
    local header = f:read(24); f:close()
    return string.unpack(">I4I4", header, 17)
end
centered = {}
textColour = nil
rects = {}
debugPrinted = {}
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

loadCallbacks, newCallbacks = {}, {}   -- global: scratch scripts trigger a reload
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

function makeVector(items)
    return setmetatable({ size = function() return #items end },
        { __index = function(_, k) if type(k) == "number" then return items[k+1] end end })
end

drawn = {}
crewFactory = { crewMembers = makeVector({}) }   -- every crew member, both ships
pvStore = {}
mvStore = {}

-- MV marks blue giants and gravastars with a triggered event on the beacon's
-- event rather than with any environment field, so the mod asks the events
-- parser what a beacon's event carries. Mirror that shape here.
triggeredEventDefs = {}       -- id -> { event = "BLUE_GIANT_FLARE" }
customEvents = {}             -- event name -> { triggeredEvents = vector of ids }
function registerCustomEvent(eventName, triggeredEventNames)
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
starMap = Hyperspace.App.world.starMap

function loadSector(worldLevel, sectorType, coords, events)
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


function layout(n, salt)
    local c = {}
    for i = 1, n do c[i] = { 100 + i*37 + salt, 50 + (i*61 + salt*7) % 400 } end
    return c
end
