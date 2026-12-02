-- "Highest at" / "Lowest at" in the Materials tab and window (SDD 128g, 131b): History.BestTime per material, cached,
-- grey "few data" / "no clear time", the hover with how much higher or lower, sorted by the hour, help with the clock.
local wow = require("spec.wow")

describe("Highest at / Lowest at columns", function()
    local env, ns, DUST, ESS

    setup(function()
        env = wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        DUST, ESS = ns.Data.DUST.vision, ns.Data.ESS.lnether
        ns.db.settings.materialsDataOnly = false
    end)

    local function hourOf(t) return tonumber(ns.Date("%H", t)) end
    -- 14 days of one price an hour; `price(hour)` gives it.
    local function fill(id, price)
        ns.db.history[id] = nil
        for t = env.clock - 14 * 86400 + 1, env.clock, 3600 do ns.History.Add(ns.db.history, id, t, price(hourOf(t))) end
    end
    local function rowOf(id, rows)
        for _, r in ipairs(rows or ns.Materials.Rows()) do if r.itemID == id then return r end end
    end

    it("show the 3 hours of the highest and the lowest price, on the shown clock, with the hover", function()
        fill(DUST, function(h) return (h >= 18 and h <= 20) and 1100 or ((h >= 4 and h <= 6) and 900 or 1000) end)
        ns.Fire("SALVAGER_PRICES_DONE")
        local r = rowOf(DUST)
        assert.are.equal("|cffffffff18:00-21:00|r", r.cells[13])
        assert.are.equal("|cffffffff04:00-07:00|r", r.cells[14])
        assert.are.equal(18, r.sort[13])
        assert.are.equal(4, r.sort[14])
        local tip = table.concat(r.notes, "\n")
        assert.is_truthy(tip:find("Highest avg at 18:00%-21:00: %d+%% higher than the day's average"), tip)
        assert.is_truthy(tip:find("Lowest avg at 04:00%-07:00: %d+%% lower than the day's average"), tip)
        assert.is_truthy(tip:find(ns.TimesName(), 1, true))
        -- The window's own prices and days first (SDD NEXT), then all the 14 days'.
        assert.is_truthy(tip:find("(42 prices on 14 days in these 3 hours, of 336 on 15 days;", 1, true), tip)
        -- The main window's Materials tab has the same cells.
        local main = rowOf(DUST, ns.UI.Unsorted("materials"))
        assert.are.equal("|cffffffff18:00-21:00|r", main.cells[13])
    end)

    it("say few data or no clear time in grey, and sort them last", function()
        fill(DUST, function(h) return (h >= 18 and h <= 20) and 1100 or 1000 end)
        fill(ESS, function() return 1000 end)                 -- flat: no clear time
        ns.db.history[ns.Data.DUST.dream] = nil                -- none: few data
        ns.Fire("SALVAGER_PRICES_DONE")
        local ess, dream = rowOf(ESS), rowOf(ns.Data.DUST.dream)
        assert.are.equal("|cff808080no clear time|r", ess.cells[13])
        assert.are.equal("|cff808080few data|r", dream.cells[13])
        assert.is_false(ess.sort[13])
        assert.is_truthy(table.concat(dream.notes, " "):find("few data (prices on 0 days", 1, true))
        for _, desc in ipairs({ false, true }) do
            local sorted = ns.Widgets.SortRows(ns.Materials.Rows(), 13, desc)
            assert.are.equal(DUST, sorted[1].itemID)           -- the one with a time first, both ways
        end
    end)

    it("are cached until the prices or the settings change", function()
        local calls, real = 0, ns.Prices.BestTime
        ns.Prices.BestTime = function(...) calls = calls + 1 return real(...) end
        ns.Fire("SALVAGER_PRICES_DONE")
        ns.Materials.Rows()
        local first = calls
        assert.is_true(first > 0)
        ns.Materials.Rows()
        ns.UI.Unsorted("materials")
        assert.are.equal(first, calls)                         -- no new work for a redraw
        ns.Fire("SALVAGER_SETTINGS")                           -- (the Times option is a setting)
        ns.Materials.Rows()
        assert.are.equal(2 * first, calls)
        ns.Prices.BestTime = real
    end)

    it("have help on their titles that names the clock, in the tab and the window", function()
        for _, i in ipairs({ 13, 14 }) do
            local col = ns.Materials.COLUMNS[i]
            assert.are.equal(i == 13 and "Highest avg at" or "Lowest avg at", col[1])
            local lines = ns.Widgets.Explanations(col.help[2])
            assert.is_true(#lines >= 4)
            assert.is_truthy(lines[#lines]:find("Times in ", 1, true))
        end
        assert.are.equal("Highest avg at", ns.Materials.HELP[13][1])
    end)
end)
