-- Scratch: if one beacon's environment changes on revisit, how many names move?
dofile("stubs.lua")
local root = "../NamedLocations/data/named_locations/"
local src = io.open(root.."named_locations.lua"):read("a")
renderCallbacks = {}
assert(loadfile(root.."names.lua"))()
assert(loadfile(root.."environments.lua"))()
assert(load(src, "nl"))()
local nl = mods.named_locations

registerCustomEvent("EVT_BLUEGIANT", { "BLUE_GIANT_FLARE" })

-- Same world level and same layout, so the sector seed is identical; only
-- beacon 3's event differs. A reload clears the name cache between runs.
local function namesWith(worldLevel, salt, envAt3)
    for _, cb in ipairs(loadCallbacks) do cb() end
    local events = {}
    for i = 1, 15 do events[i] = (i == 3 and envAt3) or "GENERIC_"..i end
    local locs = loadSector(worldLevel, "NEBULA", layout(15, salt), events)
    local out = {}
    for i, loc in ipairs(locs) do
        starMap.currentLoc = loc
        out[i] = nl.current_name() or "-"
    end
    return out
end

local totalRuns, onlyTarget, cascaded, unchanged = 0, 0, 0, 0
for salt = 1, 60 do
    -- same sector layout, beacon 3 seen once as a blue giant and once as plain
    local a = namesWith(salt, salt, "EVT_BLUEGIANT")
    local b = namesWith(salt, salt, "PLAIN_EVENT")
    local moved, movedElsewhere = false, 0
    for i = 1, 15 do
        if a[i] ~= b[i] then
            if i == 3 then moved = true else movedElsewhere = movedElsewhere + 1 end
        end
    end
    totalRuns = totalRuns + 1
    if movedElsewhere > 0 then cascaded = cascaded + 1
    elseif moved then onlyTarget = onlyTarget + 1
    else unchanged = unchanged + 1 end
    if salt <= 3 then
        io.write(("salt %d: beacon 3  %-16s -> %-16s   others moved: %d\n")
            :format(salt, a[3], b[3], movedElsewhere))
    end
end
io.write(("\n%d sectors: %d unchanged, %d only the beacon itself, %d cascaded to others\n")
    :format(totalRuns, unchanged, onlyTarget, cascaded))
