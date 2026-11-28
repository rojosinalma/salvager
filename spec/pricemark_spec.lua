-- The price marks of the Materials table (UI.md Tables 2, 7; SDD 134h, 139a): the one mark of ns.PriceMark before the
-- price ("*" the last price seen, "~" the other essence form or TSM's market value, grey "TSM" TSM filling a gap), the
-- age cell grey "TSM, 3 h old" for a price TSM filled, the mark's meaning on the row's hover; no mark without TSM but
-- "*" and the other form's "~". Every cell has its own colour code, in the tab and the window, after another table's
-- rows left red text in the font strings. TSM's values are its AppHelper values of 2026-11-28 (Normal-Horde), copper.
local wow = require("spec.wow")

describe("Materials price marks (SDD 139a)", function()
    local env, ns
    local LGS, SRS, GASTRAL, LASTRAL, DUST = 11084, 11177, 11082, 10998, 11083
    local WHITE, GREY, RED = "ffffffff", "ff808080", "ffff4040"
    -- TSM's values: minimum buyout, recent value, market value (Normal-Horde).
    local NORMAL = { [LGS] = { 3197, 3797, 3998 }, [SRS] = { 7235, 7235, 7570 }, [DUST] = { 426, 426, 425 } }

    local function tsm(values)
        local v = { DBMinBuyout = {}, DBRecent = {}, DBMarket = {} }
        for id, x in pairs(values) do
            v.DBMinBuyout["i:" .. id], v.DBRecent["i:" .. id], v.DBMarket["i:" .. id] = x[1], x[2], x[3]
        end
        return { GetCustomPriceValue = function(source, item) return v[source] and v[source][item] end }
    end

    local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function colourOf(t) return (tostring(t or ""):match("^|c(%x%x%x%x%x%x%x%x)") or "own"):lower() end
    local function rowOf(id)
        for _, r in ipairs(ns.Materials.Rows()) do if r.itemID == id then return r end end
    end
    local function hasNote(row, text)
        for _, n in ipairs(row.notes or {}) do if n:find(text, 1, true) then return true end end
        return false
    end

    setup(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.db.settings.materialsDataOnly = false
    end)

    before_each(function()
        ns.Tsm.Clear()
        ns.Tsm.loaded = {}
        _G.TSM_API = nil
        ns.db.settings.tsmPrices, ns.db.settings.tsmRealm = true, "auto"
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = nil end
        -- Large Glimmering Shard at the ceiling (its jump to 92.20s), Greater Astral Essence scanned, Soul Dust's last
        -- price seen (the last scan found none).
        ns.db.prices[LGS] = { p = 9220, lo = 9220, units = 20, t = env.clock - 600, cap = 6239 }
        ns.db.prices[GASTRAL] = { p = 1718, lo = 1718, units = 20, t = env.clock - 600 }
        ns.db.prices[DUST] = { last = 437, lastT = env.clock - 3600, t = env.clock - 3600 }
    end)

    teardown(function() _G.TSM_API = nil end)

    it("marks each source with TSM installed: ~ for the guard and the other form, grey TSM for a gap, * last seen",
        function()
        _G.TSM_API = tsm(NORMAL)
        ns.Tsm.loaded["AUCTIONDB_NON_COMMODITY_DATA|Normal-Horde"] = env.clock - 3 * 3600 - 100
        local lgs = rowOf(LGS)
        assert.are.equal("~" .. plain(ns.Money(3998)), plain(lgs.cells[2]))
        assert.are.equal(WHITE, colourOf(lgs.cells[2]))
        assert.is_true(hasNote(lgs, "TSM's market value"))
        assert.are.equal(3998, lgs.sort[2])
        local srs = rowOf(SRS)
        assert.are.equal("TSM " .. plain(ns.Money(7235)), plain(srs.cells[2]))
        assert.are.equal(GREY, colourOf(srs.cells[2]))
        assert.truthy(srs.cells[2]:find("|r " .. "|cffffffff", 1, true))   -- the price itself white
        assert.are.equal("TSM, 3 h old", plain(srs.cells[3]))
        assert.are.equal(GREY, colourOf(srs.cells[3]))
        assert.is_true(hasNote(srs, "TSM, 3 h old: TSM's lowest value"))
        assert.are.equal(7235, srs.sort[2])
        local lastral = rowOf(LASTRAL)
        assert.are.equal("~", plain(lastral.cells[2]):sub(1, 1))
        assert.is_true(hasNote(lastral, "other essence form"))
        local dust = rowOf(DUST)
        assert.are.equal("*" .. plain(ns.Money(437)), plain(dust.cells[2]))
        assert.is_true(hasNote(dust, "The last price seen"))
        -- TSM's age not known: "TSM" alone.
        ns.Tsm.loaded = {}
        assert.are.equal("TSM", plain(rowOf(SRS).cells[3]))
    end)

    it("shows no TSM mark without TSM: the ceiling's price plain, no price '-'; * and the other form's ~ stay",
        function()
        local lgs = rowOf(LGS)
        assert.are.equal(plain(ns.Money(6239)), plain(lgs.cells[2]))
        assert.are.equal(WHITE, colourOf(lgs.cells[2]))
        assert.is_false(hasNote(lgs, "TSM"))
        local srs = rowOf(SRS)
        assert.are.same({ "-", "-" }, { plain(srs.cells[2]), plain(srs.cells[3]) })
        assert.are.equal(false, srs.sort[2])
        assert.are.equal("~", plain(rowOf(LASTRAL).cells[2]):sub(1, 1))
        assert.are.equal("*", plain(rowOf(DUST).cells[2]):sub(1, 1))
        for _, r in ipairs(ns.Materials.Rows()) do
            assert.is_nil(plain(r.cells[2]):find("TSM", 1, true), r.cells[1])
            assert.is_nil(plain(r.cells[3]):find("TSM", 1, true), r.cells[1])
        end
        -- TSM installed but turned off in the options: the same.
        _G.TSM_API = tsm(NORMAL)
        ns.db.settings.tsmPrices = false
        assert.are.equal(plain(ns.Money(6239)), plain(rowOf(LGS).cells[2]))
        assert.are.equal("-", plain(rowOf(SRS).cells[2]))
    end)

    it("draws a price below the break-even white: the Profit says the loss (SDD 139c)", function()
        ns.db.ledger.stock[LGS] = { qty = 4, cost = 4 * 9000, unknown = 0 }
        local be = ns.Ledger.BreakEven(ns.db.ledger, LGS, ns.Cut())
        assert.is_true(be and be > 6239)
        assert.are.equal(WHITE, colourOf(rowOf(LGS).cells[2]))
        assert.are.equal(RED, colourOf(rowOf(LGS).cells[9]))
        ns.db.ledger.stock[LGS] = nil
    end)

    --- Every font string of a table's cells as another table left them: red text.
    local function dirty(rows)
        for _, row in ipairs(rows) do
            for _, fs in ipairs(row.cells) do fs:SetText("|cffff4040-7s 43c|r") end
        end
    end
    local function check(rows, where)
        local seen = 0
        for r, row in ipairs(rows) do
            local d = row:IsShown() and (rawget(row, "data") or rawget(row, "item"))
            if d and d.itemID then
                seen = seen + 1
                for _, i in ipairs({ 2, 3 }) do
                    local c, want = colourOf(row.cells[i]:GetText()), colourOf(d.cells[i])
                    assert.is_true(want ~= "own", where .. " row " .. r .. " cell " .. i .. ": no colour code")
                    assert.are.equal(want, c, where .. " row " .. r .. " cell " .. i)
                end
            end
        end
        assert.is_true(seen > 3, where .. ": rows shown")
    end

    it("gives every price and age cell its own colour in the tab and the window", function()
        _G.TSM_API = tsm(NORMAL)
        ns.UI.Show()
        ns.UI.view = "materials"
        dirty(ns.UI.rows)
        ns.UI.Refresh()
        check(ns.UI.rows, "tab")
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
        check(list.rows, "window")
        ns.Materials.PutBack()
    end)
end)
