-- Stream F (2026-11-28): the Ledger's Sales titles each or total with Profit each (item 12), Accuracy's SV/EV %
-- (item 10) and its section of gear bought under a pricing fault (item 11).
local wow = require("spec.wow")
local helper = require("spec.helper")

local DUST = 11083

local function load()
    local env = wow.install()
    env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
    _G.SalvagerDB = nil
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return env, ns
end

local function titles(cols)
    local out = {}
    for i, c in ipairs(cols) do out[i] = c[1] end
    return out
end

describe("The Ledger's Sales tables (item 12)", function()
    local ns
    setup(function() ns = select(2, load()) end)

    it("say in every money title whether it is one unit's or the row's, each with its help", function()
        local cols = ns.LedgerWindow.COLUMNS
        assert.are.same({ "Material", "Status", "Time left", "Price each", "Price total", "You get", "Cost", "Profit total",
            "Profit each" }, titles(cols.listed))
        -- The Sold table and the History in the user's order (2026-11-29), no You get / You got.
        assert.are.same({ "Material", "Sold", "Time left", "Cost", "Price total", "Price each", "Profit total",
            "Profit each" }, titles(cols.paid))
        assert.are.same({ "Material", "Sold", "Collected", "Cost", "Price total", "Price each", "Profit total",
            "Profit each" }, titles(cols.history))
        for _, set in ipairs({ cols.listed, cols.paid, cols.history }) do
            for i = 4, #set do
                local c = set[i]
                assert.are.equal("RIGHT", c[3], c[1])
                assert.is_table(c.help, c[1])
                assert.are.equal(c[1], c.help[1])
            end
        end
    end)

    it("shows Profit each: the profit of the units with a known cost, divided by them", function()
        local L = ns.db.ledger
        local t = time()
        -- 5 sold, 1 of them with no known cost: the profit is the 4 known units', 4 x 1s 95c.
        L.sales = { { id = DUST, count = 5, gross = 2500, net = 2375, cost = 1120, untracked = 1, profit = 780, t = t,
            unpaid = 5, due = t + 3600 },
            { id = DUST, qty = 10, count = 0, lost = "expired", net = -60, profit = -60, t = t, unpaid = 5 } }
        local rows = helper.saleRows(ns, false)
        assert.are.equal(2, #rows)
        local lost, sale = rows[1], rows[2]
        assert.are.equal(8, #sale.cells)
        assert.are.equal(ns.Money(500), sale.cells[6])                  -- Price each
        assert.are.equal(ns.Money(2500), sale.cells[5])                 -- Price total
        assert.is_truthy(sale.cells[4]:find("+1?", 1, true))            -- the unit of no known cost
        assert.are.equal("|cff40ff40+" .. ns.Money(780) .. "|r", sale.cells[7])   -- its "+" (0.4.8)
        assert.are.equal("|cff40ff40+" .. ns.Money(195) .. "|r", sale.cells[8])
        -- An auction that expired: its deposit in Profit total, nothing sold, so no Profit each.
        assert.are.equal(8, #lost.cells)
        assert.are.equal("", lost.cells[8])
        -- None of known cost: not known, in grey.
        L.sales = { { id = DUST, count = 2, gross = 1000, net = 950, cost = 0, untracked = 2, profit = 0, t = t } }
        local h = helper.saleRows(ns, true)[1]
        assert.is_truthy(h.cells[8]:find("not known", 1, true))
        -- An open auction: the profit it would make, and each.
        ns.Ledger.AddStock(L, DUST, 20, 20 * 300)
        ns.db.listings.rows = { { itemID = DUST, qty = 20, each = 500, commodity = true, t = t } }
        local open = ns.LedgerWindow.ListingRows()[1]
        assert.are.equal(9, #open.cells)
        assert.are.equal("|cff40ff40+" .. ns.Money(3500) .. "|r", open.cells[8])   -- 20 x 500 x 0.95 - 20 x 300
        assert.are.equal("|cff40ff40+" .. ns.Money(175) .. "|r", open.cells[9])
    end)
end)

describe("Accuracy's SV/EV % (item 10)", function()
    local ns
    setup(function() ns = select(2, load()) end)

    it("compares the Sold value with the Average value next to AP/EP %, signed, grey with * on few data", function()
        local cols = ns.LedgerWindow.COLUMNS.accBands
        assert.are.equal("AP/EP %", cols[11][1])
        assert.are.equal("SV/EV %", cols[12][1])
        assert.is_truthy(cols[12].help[2]:find("Sold value (SV) and Average value (EV)", 1, true))
        local real = ns.Ledger.Accuracy
        local function cell(n, promised, sold, units, soldUnits)
            ns.Ledger.Accuracy = function()
                return { total = { n = n, paid = 1000, promised = promised, got = promised, sold = sold, units = units,
                    soldUnits = soldUnits }, bands = {}, mats = {} }
            end
            local c = ns.LedgerWindow.AccuracyBandRows()[1].cells
            ns.Ledger.Accuracy = real
            return c[12], c[11]
        end
        -- 3 % less value is 6 % less profit here (EV 2000, paid 1000): the two columns side by side.
        local sv, ap = cell(30, 2000, 1940, 10, 10)
        assert.are.same({ "|cffff4040-3%|r", "|cffff4040-6%|r" }, { sv, ap })
        assert.are.equal("|cff40ff40+3%|r", (cell(30, 2000, 2060, 10, 10)))
        assert.are.equal("|cffffffff0%|r", (cell(30, 2000, 2000, 10, 10)))
        assert.are.equal("|cff808080-3%*|r", (cell(19, 2000, 1940, 10, 10)))       -- under 20 disenchants
        assert.are.equal("|cff808080+3%*|r", (cell(30, 2000, 2060, 10, 4)))        -- most materials not sold yet
        assert.are.equal("|cff808080-|r", (cell(30, 0, 100, 10, 10)))              -- no Average value
    end)
end)

describe("Gear bought under a pricing fault (item 11)", function()
    local Fault
    setup(function()
        local ns = helper.load()
        assert(loadfile("Salvager/Fault.lua"))("Salvager", ns)
        Fault = ns.Fault
    end)

    local function rec(q, ev, judged, extra)
        local r = { quality = q, classID = 4, band = 50, costKnown = true, evAtBuy = ev, cost = 9125 }
        if judged then r.judged = { q = judged, cls = 4, band = 50 } end
        for k, v in pairs(extra or {}) do r[k] = v end
        return r
    end

    it("finds them by a rule from the records, never by a name", function()
        -- Judged right: two Uncommon and two Rare of the same gear type and band (the medians).
        local list = { rec(2, 8477, 2), rec(2, 8510, 2), rec(3, 21753, 3), rec(3, 22000, 3) }
        -- Kept before the judgment: two valued at the Rare's value (the headbands of 2026-11-26), one at its own.
        local a, b, fine = rec(2, 22328), rec(2, 22328), rec(2, 9000)
        -- Judged as Rare, but Uncommon; and one a repair marked.
        local judged, marked = rec(2, 21000, 3), rec(2, 8500, 2, { pricingFault = true })
        local unknown = rec(2, 22328, nil, { costKnown = false })   -- no known cost: not in Accuracy
        for _, r in ipairs({ a, b, fine, judged, marked, unknown }) do list[#list + 1] = r end
        local found = Fault.Find(list)
        assert.are.equal(4, Fault.Count(found))
        assert.are.same({ "valued", 3 }, { found[a].why, found[a].as })
        assert.are.equal(8493.5, found[a].own)
        assert.are.equal((21753 + 22000) / 2, found[a].other)
        assert.is_table(found[b])
        assert.are.same({ "judged", 3 }, { found[judged].why, found[judged].as })
        assert.are.equal("marked", found[marked].why)
        assert.is_nil(found[fine])
        assert.is_nil(found[unknown])
    end)

    it("says nothing without enough records judged right, or where the qualities are valued alike", function()
        local one = { rec(2, 8477, 2), rec(2, 8510, 2), rec(3, 21753, 3), rec(2, 22328) }
        assert.are.equal(0, Fault.Count(Fault.Find(one)))                    -- one Rare record: no median
        local alike = { rec(2, 10000, 2), rec(2, 10000, 2), rec(3, 13000, 3), rec(3, 13000, 3), rec(2, 13000) }
        assert.are.equal(0, Fault.Count(Fault.Find(alike)))                  -- 1.3 times apart: under APART
        assert.are.equal(0, Fault.Count(Fault.Find(nil)))
    end)
end)

describe("Accuracy's section of gear bought under a pricing fault (item 11)", function()
    local ns
    setup(function() ns = select(2, load()) end)

    local function rec(q, ev, judged, t, extra)
        local r = { t = t, itemID = 10033, link = "|cff1eff00|Hitem:10033::::::::50:::::|h[Red Mageweave Headband]|h|r",
            quality = q, classID = 4, band = 50, ilvl = 48, costKnown = true, evAtBuy = ev, cost = 9125, boughtAt = t - 60,
            value = 8000, got = { [DUST] = 2 }, vals = { [DUST] = 8000 } }
        if judged then r.judged = { q = judged, cls = 4, band = 50 } end
        for k, v in pairs(extra or {}) do r[k] = v end
        return r
    end

    it("shows them apart with their own totals, out of All bands, each with why on hover", function()
        local t = time()
        local L = ns.db.ledger
        L.disenchants = { rec(2, 8477, 2, t - 900), rec(2, 8510, 2, t - 800), rec(3, 21753, 3, t - 700),
            rec(3, 22000, 3, t - 600), rec(2, 22328, nil, t - 500), rec(2, 22328, nil, t - 400) }
        ns.db.windows.ledger = nil
        local rows = ns.LedgerWindow.AccuracyBandRows()
        assert.is_truthy(rows[1].cells[1]:find("All bands", 1, true))
        assert.is_truthy(rows[1].cells[2]:find("^|c%x+4|r$"))             -- 4 counted, grey: few
        assert.is_truthy(rows[1].tip[2]:find("2 pieces bought under a pricing fault left out", 1, true))
        local head
        for i, r in ipairs(rows) do if r.cells[1]:find("Bought under a pricing fault", 1, true) then head = i end end
        assert.are.equal(#rows - 2, head)                                 -- the last section: its heading, 2 pieces
        local h = rows[head]
        assert.is_true(h.group and h.open)
        assert.is_truthy(h.cells[1]:find("2 pieces", 1, true))
        assert.is_truthy(h.cells[2]:find("2", 1, true))
        assert.are.equal(ns.Money(2 * 9125), h.cells[3])                  -- its own totals: Paid
        assert.are.equal(ns.Money(2 * 22328), h.cells[4])                 -- and Average value
        assert.are.equal("Bought under a pricing fault", h.tip[1])
        local piece = rows[head + 1]
        assert.is_truthy(piece.cells[1]:find("Red Mageweave Headband", 1, true))
        assert.is_truthy(piece.tip[2]:find("Rare|r gear of its band", 1, true))
        assert.are.equal(12, #piece.cells)
        -- The heading closes, keeping its totals.
        h.onClick()
        rows = ns.LedgerWindow.AccuracyBandRows()
        assert.is_truthy(rows[#rows].cells[1]:find("Bought under a pricing fault", 1, true))
        assert.is_false(rows[#rows].open)
        -- Only faults under the filters: the note says so and the section stays.
        ns.db.windows.ledger = nil
        L.disenchants = { rec(2, 22328, 3, t - 100) }
        rows = ns.LedgerWindow.AccuracyBandRows()
        assert.is_truthy(rows[1].cells[1]:find("but the gear bought under a pricing fault", 1, true))
        assert.is_truthy(rows[2].cells[1]:find("Bought under a pricing fault", 1, true))
        assert.is_truthy(rows[3].tip[2]:find("Rare|r Armor 46-50 when you bought", 1, true))
        -- None: no section.
        L.disenchants = { rec(2, 8477, 2, t) }
        for _, r in ipairs(ns.LedgerWindow.AccuracyBandRows()) do
            assert.is_nil(r.cells[1]:find("pricing fault", 1, true))
        end
    end)
end)
