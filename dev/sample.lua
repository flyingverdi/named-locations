-- Scratch: print a run of real generated names, exactly as the mod hands them out.
dofile("stubs.lua")
local root = "../NamedLocations/data/named_locations/"

local fitOn = (... == "fit")
local src = io.open(root.."named_locations.lua"):read("a")
if fitOn then src = src:gsub("local FIT_SINGLE_LINE = false", "local FIT_SINGLE_LINE = true", 1) end
renderCallbacks = {}
assert(loadfile(root.."names.lua"))()
assert(loadfile(root.."environments.lua"))()
assert(load(src, "nl"))()
local nl = mods.named_locations

local shown = 0
for sector = 1, 3 do
    local locs = loadSector(sector, "NEBULA", layout(15, sector * 7))
    io.write(("\n-- sector %d --\n"):format(sector))
    for _, loc in ipairs(locs) do
        starMap.currentLoc = loc
        local n = nl.current_name()
        if n then
            shown = shown + 1
            io.write(("  %-22s (%d chars)\n"):format(n, #n))
            if shown >= 30 then return end
        end
    end
end
