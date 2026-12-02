-- The price marks of the Materials table (UI.md Tables 2, 7; SDD 139a, 166): the one mark of ns.PriceMark before the
-- price ("*" the last price seen, "~" the other essence form), the mark's meaning on the row's hover. Every cell has
-- its own colour code, in the tab and the window, after another table's rows left red text in the font strings.
local wow = require("spec.wow")

describe("Materials price marks (SDD 139a)", function()
    local env, ns
    local LGS, SRS, GASTRAL, LASTRAL, DUST = 11084, 11177, 11082, 10998, 11083
    local WHITE, RED = "ffffffff", "ffff4040"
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
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = nil end
        -- Large Glimmering Shard at the ceiling (its jump to 92.20s), Greater Astral Essence scanned, Soul Dust's last
        -- price seen (the last scan found none).
        ns.db.prices[LGS] = { p = 9220, lo = 9220, units = 20, t = env.clock - 600, cap = 6239 }
        ns.db.prices[GASTRAL] = { p = 1718, lo = 1718, units = 20, t = env.clock - 600 }
        ns.db.prices[DUST] = { last = 437, lastT = env.clock - 3600, t = env.clock - 3600 }
    end)

    it("marks each source: ^ the ceiling's price, no price '-', ~ the other essence form, * the last seen",
        function()
        local lgs = rowOf(LGS)
        assert.are.equal("^" .. plain(ns.Money(6239)), plain(lgs.cells[3]))
        assert.are.equal(WHITE, colourOf(lgs.cells[3]))
        assert.is_false(hasNote(lgs, "price seen") or hasNote(lgs, "essence form"))
        assert.is_true(hasNote(lgs, "Held at its calculated ceiling"))
        assert.are.equal(6239, lgs.sort[3])
        assert.are.equal(600, lgs.sort[4])
        local srs = rowOf(SRS)
        assert.are.same({ "-", "-" }, { plain(srs.cells[3]), plain(srs.cells[4]) })
        assert.are.equal(false, srs.sort[3])
        local lastral = rowOf(LASTRAL)
        assert.are.equal("~", plain(lastral.cells[3]):sub(1, 1))
        assert.are.equal(WHITE, colourOf(lastral.cells[3]))
        assert.is_true(hasNote(lastral, "other essence form"))
        local dust = rowOf(DUST)
        assert.are.equal("*" .. plain(ns.Money(437)), plain(dust.cells[3]))
        assert.is_true(hasNote(dust, "The last price seen"))
    end)

    it("marks a thin market's median, ages the price shown, and marks it in the Breakdown, Charts and Buy note "
        .. "(values audit 21)", function()
        ns.db.prices[SRS] = { p = 800, lo = 500, units = 20, thin = true, t = env.clock - 600 }
        local srs = rowOf(SRS)
        assert.are.equal("m" .. plain(ns.Money(800)), plain(srs.cells[3]))
        assert.is_true(hasNote(srs, "thin market"))
        -- The other form's price: its own scan's age; Cheapest at "-" (the stale own scan's 4.80s is not that price).
        ns.db.prices[LASTRAL] = { p = 500, lo = 480, units = 20, t = env.clock - 2 * 86400 }
        local lastral = rowOf(LASTRAL)
        assert.are.same({ "-", "10m" }, { plain(lastral.cells[2]), plain(lastral.cells[4]) })
        -- The last price seen: the age of that price, not of the scan that found none.
        ns.db.prices[DUST] = { last = 437, lastT = env.clock - 7200, t = env.clock - 600 }
        assert.are.equal("2h", plain(rowOf(DUST).cells[4]))
        assert.are.equal("the last price seen, scanned 2 h ago", ns.PriceSource(ns.PriceInfo(DUST)))
        assert.are.equal("avg of the cheapest 20, scanned 10 min ago", ns.PriceSource(ns.PriceInfo(GASTRAL)))
        -- Materials Breakdown: the column's cell and the heading's price carry the mark; the row's hover its meaning.
        local src = { all = 1, gave = 1, units = 1, knownUnits = 1, cost = 100, known = 1, got = 0, paid = 0 }
        local row = ns.Breakdown.Rows({ src }, LGS, function() return "x" end)[1]
        assert.are.equal("^", plain(row.cells[6]):sub(1, 1))
        assert.is_true(hasNote(row, "Held at its calculated ceiling"))
        local _, line2 = ns.Breakdown.Summary(DUST)
        assert.is_truthy(plain(line2):find("*" .. plain(ns.Money(437)), 1, true), plain(line2))
        assert.is_truthy(plain(line2):find("the last price seen", 1, true), plain(line2))
        -- Charts: the material's price marked; an EDV with a material without a price "?", N of M on the hover.
        ns.History.Add(ns.db.history, DUST, env.clock - 60, 437, 437, 10)
        ns.Market.view = "material"
        local chartRow
        for _, r in ipairs(ns.Market.VIEWS.material.Rows()) do if r.key == DUST then chartRow = r end end
        assert.are.equal("*" .. plain(ns.Money(437)), plain(chartRow.cells[3]))   -- after Disenchanted
        assert.is_true(hasNote(chartRow, "The last price seen"))
        local mark, notes = ns.Market.ValueMark({ results = { { id = DUST }, { id = 99999 } } }, { missing = { 99999 } })
        assert.are.equal("?", mark)
        assert.is_truthy(notes[1]:find("1 of 2 materials have no price", 1, true))
        assert.is_truthy(notes[2]:find("The last price seen", 1, true))
        -- The Blueprint's "Cheapest buyout now": its cheapest buyout as listed, never held at the ceiling.
        local BP = ns.Data.SALVAGER_BLUEPRINT
        ns.db.prices[BP] = { p = 50000, lo = 50000, units = 1, cap = 30000, t = env.clock - 600 }
        assert.are.equal(50000, ns.Prices.Salvager().blueprint)
        assert.are.equal("the cheapest buyout, scanned 10 min ago", ns.PriceSource({ p = 1, src = "scan", one = true,
            t = env.clock - 600 }))
        ns.db.prices[BP] = nil
    end)

    it("draws a price below the break-even white: the Profit says the loss (SDD 139c)", function()
        ns.db.ledger.stock[LGS] = { qty = 4, cost = 4 * 9000, unknown = 0 }
        local be = ns.Ledger.BreakEven(ns.db.ledger, LGS, ns.Cut())
        assert.is_true(be and be > 6239)
        assert.are.equal(WHITE, colourOf(rowOf(LGS).cells[3]))
        assert.are.equal(RED, colourOf(rowOf(LGS).cells[10]))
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
                for _, i in ipairs({ 2, 3, 4 }) do
                    local c, want = colourOf(row.cells[i]:GetText()), colourOf(d.cells[i])
                    assert.is_true(want ~= "own", where .. " row " .. r .. " cell " .. i .. ": no colour code")
                    assert.are.equal(want, c, where .. " row " .. r .. " cell " .. i)
                end
            end
        end
        assert.is_true(seen > 3, where .. ": rows shown")
    end

    it("gives every price and age cell its own colour in the tab and the window", function()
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
