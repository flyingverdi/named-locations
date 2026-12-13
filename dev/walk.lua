-- Walks random sectors jump by jump under the release settings, flagging any
-- frame where the box or ribbon fails to draw or the mod logs an error.
dofile("stubs.lua")
local root = "../NamedLocations/data/named_locations/"

local logged = {}
local realPrint = print
print = function(...)
    local s = tostring((...))
    if s:match("^%[named_locations%]") then logged[#logged + 1] = s end
end

assert(loadfile(root.."names.lua"))()
assert(loadfile(root.."environments.lua"))()
local src = io.open(root.."named_locations.lua"):read("a")
renderCallbacks = {}
assert(load(src, "release"))()
local nl = mods.named_locations

local events = {}
for k in pairs(nl.eventEnv) do events[#events + 1] = k end
table.sort(events)
for _, e in ipairs({ "GENERIC", "NEBULA_LIGHT_SOMETHING", "START_BEACON" }) do
    events[#events + 1] = e
end

math.randomseed(1)
local problems, frames = {}, 0
for sector = 1, 300 do
    local n = math.random(14, 24)
    local coords, ev = {}, {}
    for i = 1, n do
        -- Floats, as the game hands them over.
        coords[i] = { math.random(20, 600) + 0.0, math.random(20, 420) + 0.0 }
        ev[i] = events[math.random(#events)]
    end
    local locs = loadSector(sector, "NEBULA", coords, ev)
    locs[n].beacon = true
    for i, a in ipairs(locs) do
        local byD = {}
        for j, b in ipairs(locs) do
            if j ~= i then
                byD[#byD + 1] = { j = j, d = (a.loc.x - b.loc.x)^2 + (a.loc.y - b.loc.y)^2 }
            end
        end
        table.sort(byD, function(p, q) return p.d < q.d end)
        local c = {}
        for k = 1, math.min(4, #byD) do c[#c + 1] = locs[byD[k].j] end
        a.connectedLocations = makeVector(c)
    end

    local here = locs[1]
    -- The rebel fleet advances from the left as you jump, so the ribbon's
    -- fleet marks get walked too -- and, like the real thing, the flag changes
    -- underneath a sector you are standing in.
    local front = 0
    for jump = 1, 10 do
        front = front + math.random(30, 70)
        for _, l in ipairs(locs) do l.dangerZone = l.loc.x < front end
        starMap.currentLoc = here
        local before, nlog = rendered, #logged
        renderCallbacks[#renderCallbacks]()
        frames = frames + 1
        if rendered - before < 2 or #logged > nlog then
            problems[#problems + 1] = ("sector %d jump %d event %s name %s frames %d log %s"):format(
                sector, jump, tostring(here.event.eventName), tostring(nl.current_name()),
                rendered - before, tostring(logged[#logged]))
        end
        here.visited = (here.visited or 0) + 1
        local c = here.connectedLocations
        here = c[math.random(0, c:size() - 1)]
    end
end
realPrint(("%d frames, %d problem frames, %d log lines"):format(frames, #problems, #logged))
for i = 1, math.min(20, #problems) do realPrint(problems[i]) end
for i = 1, math.min(10, #logged) do realPrint(logged[i]) end
