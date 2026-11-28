-- The colour of a Highest at / Lowest at cell (UI.md Tables 7: a time is no signed number, red means bad): white with a
-- time, grey with "few data" / "no clear time", whatever the row's other cells are and whatever the reused font string
-- drew before (the sim showed a Lowest at in red on the Arcane Salvager tab: its font string had drawn a Gear range
-- that began in red, and the time had no colour of its own). SDD 131b.
local wow = require("spec.wow")

describe("Highest at / Lowest at colours", function()
    local env, ns, D
    local WHITE, GREY = "ffffffff", "ff808080"

    setup(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        D = ns.Data
        ns.db.settings.materialsDataOnly = false
        local function hourOf(t) return tonumber(ns.Date("%H", t)) end
        local function fill(id, price)
            for t = env.clock - 14 * 86400 + 1, env.clock, 3600 do ns.History.Add(ns.db.history, id, t, price(hourOf(t))) end
        end
        -- Vision Dust: a clear time both ways; Lesser Nether Essence: flat (no clear time); the Blueprint: none.
        fill(D.DUST.vision, function(h) return (h >= 18 and h <= 20) and 1100 or ((h >= 4 and h <= 6) and 900 or 1000) end)
        fill(D.ESS.lnether, function() return 1000 end)
        -- A red price and a red profit in the same row (below the break-even).
        ns.db.prices[D.DUST.vision] = { p = 10, t = env.clock }
        ns.Fire("SALVAGER_PRICES_DONE")
    end)

    --- The colour a font string draws its text in: its first colour code, else its own colour (white).
    local function colourOf(fs)
        local code = tostring(fs:GetText() or ""):match("^|c(%x%x%x%x%x%x%x%x)")
        return code and code:lower() or "own"
    end
    local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function expect(fs, where)
        local text = plain(fs:GetText())
        if text:find("^%d%d:00%-%d%d:00$") then
            assert.are.equal(WHITE, colourOf(fs), where .. " " .. text)
        elseif text == "few data" or text == "no clear time" then
            assert.are.equal(GREY, colourOf(fs), where .. " " .. text)
        end
        return text
    end
    --- Every font string of a table's cells as another tab's rows left them: a range that begins in red.
    local function dirty(rows)
        for _, row in ipairs(rows) do
            for _, fs in ipairs(row.cells) do fs:SetText("|cffff4040-7s 43c|r - |cff40ff40+3s|r") end
        end
    end
    local function tabClick(name)
        local function walk(x)
            for _, c in ipairs(x._children) do
                if rawget(c, "uiKind") == "tab" and tostring(c.text) == name then c:Click() return true end
                if walk(c) then return true end
            end
        end
        assert.is_true(walk(_G.SalvagerFrame) == true, name)
    end

    it("are white with a time and grey without, on the main window's tabs, after another tab's rows", function()
        ns.UI.Show()
        for _, case in ipairs({ { "Arcane Salvager", { 4, 5 } }, { "Materials", { 12, 13 } } }) do
            tabClick("Gear")
            dirty(ns.UI.rows)
            tabClick(case[1])
            local seen = {}
            for r, row in ipairs(ns.UI.rows) do
                if row:IsShown() then
                    for _, i in ipairs(case[2]) do seen[expect(row.cells[i], case[1] .. " row " .. r)] = true end
                end
            end
            assert.is_true(seen["04:00-07:00"] or seen["18:00-21:00"], case[1] .. ": a time shown")
            assert.is_true(seen["no clear time"] or false, case[1] .. ": no clear time shown")
            assert.is_true(seen["few data"] or false, case[1] .. ": few data shown")
        end
    end)

    it("are white with a time and grey without in the Materials window", function()
        ns.Materials.PopOut()
        local list
        local function walk(x)
            for _, c in ipairs(x._children) do
                if rawget(c, "rows") and rawget(c, "headers") then list = c end
                walk(c)
            end
        end
        walk(_G.SalvagerMaterialsFrame)
        dirty(list.rows)
        ns.Materials.Refresh()
        local seen = {}
        for r, row in ipairs(list.rows) do
            if row:IsShown() then
                for _, i in ipairs({ 12, 13 }) do seen[expect(row.cells[i], "window row " .. r)] = true end
            end
        end
        local texts = {}
        for k in pairs(seen) do texts[#texts + 1] = k end
        assert.is_true(seen["04:00-07:00"] or seen["18:00-21:00"], "a time shown: " .. table.concat(texts, ","))
        ns.Materials.PutBack()
    end)
end)
