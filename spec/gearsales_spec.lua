-- Reports > Sales > Gear (the user, 2026-11-30): each gear's disenchants, what their materials really brought,
-- traced from the sales first in, first out (Ledger.GearSales); the table under gear type and quality headings, the
-- best average actual profit first, the Purchases filters and the period.
local helper = require("spec.helper")
local wow = require("spec.wow")

local DUST, LMAGIC, GMAGIC = 11083, 10938, 10939

local function rec(t, itemID, cost, got, vals, extra)
    local r = { t = t, itemID = itemID, link = "[Gear " .. itemID .. "]", ilvl = 30, quality = 2, classID = 4,
        band = 30, cost = cost, costKnown = true, got = got, vals = vals }
    for k, v in pairs(extra or {}) do r[k] = v end
    return r
end
local function sale(t, id, count, net, extra)
    local s = { t = t, id = id, count = count, net = net, untracked = 0 }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
local function byItem(list)
    local out = {}
    for _, x in ipairs(list) do out[x.itemID] = x end
    return out
end

describe("Ledger.GearSales", function()
    local ns, Ledger
    before_each(function()
        ns = helper.load()
        Ledger = ns.Ledger
    end)

    it("traces each sale to the oldest units first, charges the deposits lost per unit sold, leaves out a piece "
        .. "not sold in full", function()
        local state = Ledger.Init({
            disenchants = { rec(100, 1, 1000, { [DUST] = 2 }, { [DUST] = 600 }),
                rec(200, 2, 500, { [DUST] = 2 }, { [DUST] = 600 }) },
            sales = { sale(150, DUST, 1, 400), sale(250, DUST, 2, 1000),
                sale(260, DUST, 0, -30, { lost = "expired" }) } })
        local tr = Ledger.Trace(state)
        local one, two = tr[state.disenchants[1]], tr[state.disenchants[2]]
        -- The first sale took one of piece 1's; the second its other one and one of piece 2's.
        assert.are.same({ 1, 1000, 2, 2, 0, 900 }, { one.n, one.paid, one.units, one.sold, one.left, one.net })
        assert.are.equal(20, one.deposits)                     -- 30 lost over 3 units sold: 10 each
        assert.are.same({ true, 880 }, { one.full, one.adv })
        assert.are.same({ 1, 1, 500, 10 }, { two.sold, two.left, two.net, two.deposits })
        assert.are.equal(300, two.unsold)                      -- the unit not sold: half its value at the disenchant
        assert.are.equal(1, two.leftQty)
        assert.is_false(two.full)
        -- Sales > Gear: only piece 1 has an actual value; piece 2 waits for its last unit (SDD NEXT), no stand-in.
        local g = byItem(Ledger.GearSales(state))
        assert.are.same({ 1, 1, 1000, 880 }, { g[1].n, g[1].an, g[1].apaid, g[1].adv })
        assert.are.same({ 1, 0, 0, 0, 1, 1, 1 }, { g[2].n, g[2].an, g[2].apaid, g[2].adv, g[2].sold, g[2].left,
            g[2].leftQty })
    end)

    it("takes only units made before the sale, an essence and its other form as one queue, crafts at the "
        .. "average sale", function()
        local state = Ledger.Init({
            disenchants = { rec(100, 1, 300, { [GMAGIC] = 1 }, { [GMAGIC] = 900 }),
                rec(300, 2, 100, { [DUST] = 1 }, { [DUST] = 300 }) },
            sales = { sale(50, DUST, 1, 999), sale(200, LMAGIC, 3, 600) },
            crafts = { { t = 400, used = { [DUST] = 1 } } } })
        local tr = Ledger.Trace(state)
        local one, two = tr[state.disenchants[1]], tr[state.disenchants[2]]
        assert.are.same({ 3, 3, 0, 600 }, { one.units, one.sold, one.left, one.net })   -- 3 lesser = 1 greater
        -- The dust sale came before piece 2: it took nothing; the craft took its unit at the average sale (999).
        assert.are.same({ 0, 1, 0, 0 }, { two.sold, two.used, two.left, two.net })
        assert.are.equal(999, two.reinvested)
        local g = byItem(Ledger.GearSales(state))
        assert.are.same({ 1, 999 }, { g[2].an, g[2].adv })
        assert.are.same({ 1, 600 }, { g[1].an, g[1].adv })
    end)

    it("gives a piece whose units a craft took of a material never sold no actual value", function()
        local state = Ledger.Init({
            disenchants = { rec(100, 1, 300, { [DUST] = 1 }, { [DUST] = 300 }) },
            sales = {}, crafts = { { t = 400, used = { [DUST] = 1 } } } })
        local one = Ledger.Trace(state)[state.disenchants[1]]
        assert.are.same({ 1, 0, false }, { one.used, one.left, one.full })
        assert.are.equal(0, byItem(Ledger.GearSales(state))[1].an)
    end)

    it("counts the period by the disenchant's time, `keep`, the known cost only, and rolled-up days", function()
        local state = Ledger.Init({
            disenchants = { rec(100, 1, 1000, { [DUST] = 1 }, { [DUST] = 300 }),
                rec(200, 2, 500, { [DUST] = 1 }, { [DUST] = 300 }),
                rec(210, 3, 0, { [DUST] = 1 }, { [DUST] = 300 }, { costKnown = false }) },
            sales = { sale(300, DUST, 3, 1500) } })
        state.archive = Ledger.NewArchive()
        state.archive.d = { { itemID = 5, link = "[Gear 5]", quality = 2, classID = 4, band = 30, n = 2, known = 2,
            paid = 800, ts = 2 * 40, mats = { [DUST] = { u = 4, h = 2, ku = 4, kv = 1200 } } } }
        state.archive.s = { { id = DUST, n = 1, ts = 60, count = 4, net = 2000, untracked = 0, cost = 0, profit = 0 } }
        local all = byItem(Ledger.GearSales(state))
        assert.is_nil(all[3])                                  -- no known cost: left out
        assert.are.same({ 2, 800, 4, 2, 2000 }, { all[5].n, all[5].paid, all[5].sold, all[5].an, all[5].adv })
        assert.are.same({ 500 }, { all[1].adv })               -- the sale at 300 took piece 1's unit first
        local period = byItem(Ledger.GearSales(state, 150, 250))
        assert.is_nil(period[1])
        assert.is_nil(period[5])
        assert.are.equal(1, period[2].n)
        local kept = Ledger.GearSales(state, nil, nil, function(r) return r.itemID == 2 end)
        assert.are.same({ 1, 2 }, { #kept, kept[1].itemID })
    end)
end)

describe("The Reports' Sales > Gear subtab", function()
    local function load()
        local env = wow.install()
        local now = time()
        local function d(dt, id, cost, qty, val, extra)
            local r = rec(now - dt, id, cost, { [DUST] = qty }, { [DUST] = val }, extra)
            r.link = "[Gear " .. id .. "]"
            return r
        end
        _G.SalvagerDB = { ledger = { disenchants = {
            d(3 * 86400, 1, 100, 1, 300),                                     -- AP +200, 3 days old
            d(3600, 2, 100, 2, 600),                                          -- AP +400
            d(3500, 3, 300, 1, 300, { quality = 3 }),                         -- Rare, AP -100
            d(3400, 4, 100, 1, 300, { classID = 2, salvager = true }),        -- a weapon, with the Salvager
        }, sales = { sale(now - 60, DUST, 5, 1000) } },
            windows = { reports = { view = "materials", salesTab = "materials", range = "all" } } }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.Reports.Show()
        ns.Reports.salesTabs.gear:Click()
        return env, ns
    end
    local function names(rows)
        local out = {}
        for _, r in ipairs(rows) do out[#out + 1] = (r.cells[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        return out
    end

    it("comes first, with its columns, the Purchases filters, its search and its headings", function()
        local _, ns = load()
        local R = ns.Reports
        local subtabs = {}
        for _, b in ipairs(R.bars.sales.items) do subtabs[#subtabs + 1] = b:GetText() end
        assert.are.same({ "Gear", "Materials", "Auctions", "Competition" }, subtabs)
        assert.are.equal("gear", ns.db.windows.reports.salesTab)
        assert.are.equal("reports.gearSales", rawget(R.list, "columnSet"))
        local titles = {}
        for _, c in ipairs(R.COLUMNS.gearSales) do titles[#titles + 1] = c[1] end
        assert.are.same({ "Gear", "Item level", "Disenchanted", "Sold share", "Total units not sold",
            "Average purchase price (APP)", "Average actual disenchant value (ADV)", "Average actual profit (AP)",
            "Actual Return (AR %)" }, titles)                              -- no Actual profit total (the user)
        -- The help says the trace is an estimate.
        assert.is_truthy(table.concat(R.COLUMNS.gearSales[7].help, " "):find("estimate", 1, true))
        assert.is_truthy(table.concat(R.COLUMNS.gearSales[4].help, " "):find("estimate", 1, true))
        assert.is_true(R.bars.gearFilters:IsShown())                       -- the Purchases filters
        assert.is_true(R.GearFiltered())
        assert.are.equal("sales.gear", R.SearchKey())
        R.salesTabs.materials:Click()
        assert.is_false(R.bars.gearFilters:IsShown())
    end)

    it("has the totals first, gear type and quality headings, the best average actual profit first", function()
        local _, ns = load()
        local R = ns.Reports
        R.range = "all"
        local rows = R.GearSalesRows()
        assert.are.same({ "Total", "Armor", "Uncommon", "[Gear 2]", "[Gear 1]", "Rare", "[Gear 3]", "Weapons",
            "Uncommon", "[Gear 4]" }, names(rows))
        assert.are.same({ "under", true, true }, { rows[1].rule, rows[1].pinned, rows[1].bold })
        assert.are.equal("4", (rows[1].cells[3]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
        assert.is_true(rows[2].group and rows[2].open)
        assert.are.equal(22, rows[3].indent)
        assert.are.equal(44, rows[4].indent)
        -- 5 dust sold for 1000 net: 200 each. Piece 2: 2 units, 400; paid 100.
        assert.are.equal(400, rows[4].sort[7])
        assert.are.equal(300, rows[4].sort[8])
        assert.are.equal(9, #rows[4].cells)
        -- A heading closes, keeps its sums, and is remembered.
        rows[3].onClick()
        rows = R.GearSalesRows()
        assert.are.same({ "Total", "Armor", "Uncommon", "Rare", "[Gear 3]", "Weapons", "Uncommon", "[Gear 4]" },
            names(rows))
        assert.are.equal("2", (rows[3].cells[3]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
        assert.is_true(ns.db.groups["reports.gearSales"]["4:2"])
    end)

    it("shows a grey - for a gear no unit of which sold, and says on the hover how many pieces sold in full", function()
        local _, ns = load()
        local R = ns.Reports
        R.range = "all"
        local L = ns.db.ledger
        L.disenchants[#L.disenchants + 1] = rec(time() - 30, 5, 100, { [DUST] = 1 }, { [DUST] = 300 })   -- after the sale
        local rows = R.GearSalesRows()
        local five
        for _, r in ipairs(rows) do if r.itemID == 5 then five = r end end
        assert.are.same({ "|cff808080-|r", "|cff808080-|r", "|cff808080-|r" }, { five.cells[7], five.cells[8], five.cells[9] })
        assert.is_truthy(five.hover:find("0 of 1 piece had every unit", 1, true))
        assert.is_truthy(rows[1].hover:find("4 of 5 pieces had every unit", 1, true))
        -- The totals are of the 4 sold in full: 1000 net over 4 pieces, against their own price (600).
        assert.are.equal(250, rows[1].sort[7])
        assert.are.equal(100, rows[1].sort[8])
    end)

    it("follows the Purchases filters and the period", function()
        local _, ns = load()
        local R = ns.Reports
        R.range = "all"
        R.filter.classes[4] = nil                                          -- weapons only
        assert.are.same({ "Total", "Weapons", "Uncommon", "[Gear 4]" }, names(R.GearSalesRows()))
        R.filter.classes[4] = true
        R.filter.salvager = "without"
        assert.are.equal(7, #R.GearSalesRows())                            -- the weapon (with it) and its headings gone
        R.filter.salvager = "all"
        R.filter.qualities[3] = nil
        assert.is_nil(table.concat(names(R.GearSalesRows()), ","):find("Rare", 1, true))
        R.filter.qualities[3] = true
        R.range = "24h"                                                    -- piece 1 is 3 days old
        assert.is_nil(table.concat(names(R.GearSalesRows()), ","):find("[Gear 1]", 1, true))
        R.Refresh()
        R.filter.classes[4], R.filter.classes[2] = nil, nil
        local rows = R.GearSalesRows()
        assert.are.equal(1, #rows)
        assert.is_truthy(rows[1].cells[1]:find("filters", 1, true))
    end)
end)
