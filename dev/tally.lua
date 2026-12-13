dofile("stubs.lua")
local root = "../NamedLocations/data/named_locations/"

local GREEK = {}
for _, g in ipairs({ "Alpha", "Beta", "Gamma", "Delta", "Epsilon", "Zeta", "Eta",
        "Theta", "Iota", "Kappa", "Lambda", "Mu", "Nu", "Xi", "Omicron", "Pi", "Rho",
        "Sigma", "Tau", "Upsilon", "Phi", "Chi", "Psi", "Omega" }) do GREEK[g] = true end

local function run(fitOn, label)
    -- fresh load so the allocator state and flags are clean
    local src = io.open(root.."named_locations.lua"):read("a")
    if fitOn then src = src:gsub("local FIT_SINGLE_LINE = false", "local FIT_SINGLE_LINE = true", 1) end
    renderCallbacks = {}
    assert(loadfile(root.."names.lua"))()
    assert(load(src, "nl"))()
    local nl = mods.named_locations

    local secondSet = {}
    for _, w in ipairs(nl.seconds) do secondSet[w] = true end
    for _, list in pairs(nl.secondsByEnv or {}) do
        for _, w in ipairs(list) do secondSet[w] = true end
    end

    local c = { plain = 0, second = 0, roman = 0, number = 0, greek = 0 }
    local total, wide, longest = 0, 0, ""
    for sector = 1, 200 do
        local locs = loadSector(sector % 8, "NEBULA", layout(20, sector))
        for _, loc in ipairs(locs) do
            starMap.currentLoc = loc
            local n = nl.current_name()
            if n then
                total = total + 1
                local last = n:match("(%S+)$")
                local hasSecond = false
                for w in n:gmatch("%S+") do if secondSet[w] then hasSecond = true end end
                if last:match("^[IVX]+$") then c.roman = c.roman + 1
                elseif last:match("^%d+$") then c.number = c.number + 1
                elseif GREEK[last] and n:find(" ") then c.greek = c.greek + 1 end
                if hasSecond then c.second = c.second + 1 end
                if not n:find(" ") then c.plain = c.plain + 1 end
                if #n > 13 then wide = wide + 1 end
                if #n > #longest then longest = n end
            end
        end
    end
    local function pct(k) return c[k] / total * 100 end
    print(("%-18s n=%d  bare %.1f%%  +second %.1f%%  roman %.1f%%  number %.1f%%  greek %.1f%%  would-wrap %.1f%%  longest %q")
        :format(label, total, pct("plain"), pct("second"), pct("roman"),
                pct("number"), pct("greek"), wide / total * 100, longest))
end

run(false, "release (fit off)")
run(true,  "debug (fit on)")
