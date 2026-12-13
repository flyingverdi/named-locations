dofile("stubs.lua")
local root = "../NamedLocations/data/named_locations/"
assert(loadfile(root.."names.lua"))()
local src = io.open(root.."named_locations.lua"):read("a")
local patched, n = src:gsub("local FIT_SINGLE_LINE = false", "local FIT_SINGLE_LINE = true", 1)
print("gsub replacements:", n)
print("flag line now:", patched:match("local FIT_SINGLE_LINE = %a+"))
renderCallbacks = {}
assert(load(patched, "nl"))()
local nl = mods.named_locations

-- does the measurement stub behave as expected?
local tw = 121 - 22
print("measure 'X'  ->", Graphics.freetype.easy_measurePrintLines(10,0,0,tw,"X").y)
print("measure 18ch ->", Graphics.freetype.easy_measurePrintLines(10,0,0,tw,"Guttering Meridian").y)

local locs = loadSector(3, "NEBULA", layout(25, 0))
local longest = ""
for _, loc in ipairs(locs) do
    starMap.currentLoc = loc
    local nm = nl.current_name()
    if nm and #nm > #longest then longest = nm end
end
print("longest name handed out:", longest, #longest)
