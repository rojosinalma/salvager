-- Salvager Day Details (the user, 2026-12-02): a click on a day's row of the Charts' Profit opens what sold on that
-- day, by material and by the gear the units came from (whenever it was bought); only real sales count ("if a sale
-- was cancelled then it wasnt sold"), a deposit lost only lowers the profit; both subtabs add up to the day's profit.
local helper = require("spec.helper")
local wow = require("spec.wow")

local DUST, SHARD = 11083, 11084

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function rec(t, itemID, got)
    return { t = t, itemID = itemID, link = "[Gear " .. itemID .. "]", ilvl = 30, quality = 2, classID = 4, band = 30,
        cost = 500, costKnown = true, got = got, vals = {} }
end
local function sale(t, id, count, net, cost)
    return { t = t, id = id, count = count, net = net, cost = cost, profit = net - cost, untracked = 0 }
end
local function lost(t, id, amount)
    return { t = t, id = id, count = 0, net = -amount, cost = 0, profit = -amount, untracked = 0, lost = "expired" }
end
local function dayOf(t) return t < 1000 and "d1" or "d2" end
local function sum(list, field)
    local n = 0
    for _, x in ipairs(list) do n = n + x[field] end
    return n
end

describe("Ledger.Day (pure)", function()
    local Ledger
    before_each(function() Ledger = helper.load().Ledger end)

    it("counts real sales only, charges the deposits lost, and shares each sale over the gear its units came from",
        function()
        local state = Ledger.Init({
            disenchants = { rec(100, 1, { [DUST] = 2 }), rec(200, 2, { [DUST] = 2 }) },
            sales = { sale(150, DUST, 1, 400, 300), sale(1100, DUST, 3, 900, 600), lost(1200, DUST, 30) } })
        local d = Ledger.Day(state, "d2", dayOf)
        assert.are.same({ 1, 1, 3, 900, 600, 30, 270 }, { d.sales, d.lost, d.units, d.net, d.cost, d.deposits, d.profit })
        assert.is_false(d.rolled)
        assert.are.equal(1, #d.mats)
        assert.are.same({ DUST, 1, 3, 900, 600, 30, 270 }, { d.mats[1].id, d.mats[1].sales, d.mats[1].units,
            d.mats[1].net, d.mats[1].cost, d.mats[1].deposits, d.mats[1].profit })
        -- The day-1 sale took one unit of gear 1; the day-2 sale its other one and both of gear 2 (bought before).
        assert.are.equal(2, #d.gear)
        assert.are.same({ 2, 1, 2, 600, 400, 20, 180 }, { d.gear[1].itemID, d.gear[1].pieces, d.gear[1].units,
            d.gear[1].net, d.gear[1].cost, d.gear[1].deposits, d.gear[1].profit })
        assert.are.same({ 1, 1, 1, 300, 200, 10, 90 }, { d.gear[2].itemID, d.gear[2].pieces, d.gear[2].units,
            d.gear[2].net, d.gear[2].cost, d.gear[2].deposits, d.gear[2].profit })
        -- The other day has its own sale only.
        local d1 = Ledger.Day(state, "d1", dayOf)
        assert.are.same({ 1, 0, 1, 100 }, { d1.sales, d1.lost, d1.units, d1.profit })
    end)

    it("adds up to the copper when the shares do not divide, the most pieces first", function()
        local state = Ledger.Init({
            disenchants = { rec(100, 1, { [DUST] = 1 }), rec(110, 2, { [DUST] = 1 }), rec(120, 2, { [DUST] = 1 }) },
            sales = { sale(1100, DUST, 3, 1000, 100), lost(1200, DUST, 10) } })
        local d = Ledger.Day(state, "d2", dayOf)
        assert.are.same({ 2, 1 }, { d.gear[1].itemID, d.gear[2].itemID })
        assert.are.same({ 2, 1 }, { d.gear[1].pieces, d.gear[2].pieces })
        for _, field in ipairs({ "units", "net", "cost", "deposits", "profit" }) do
            assert.are.equal(d[field], sum(d.gear, field), field)
            assert.are.equal(d[field], sum(d.mats, field), field)
        end
        assert.are.equal(890, d.profit)
    end)

    it("keeps the units no disenchant explains, and a deposit of a material with no sale, apart and last", function()
        local state = Ledger.Init({
            disenchants = { rec(100, 1, { [DUST] = 1 }) },
            sales = { sale(1100, DUST, 2, 800, 200), lost(1200, SHARD, 40) } })
        local d = Ledger.Day(state, "d2", dayOf)
        assert.are.equal(2, #d.gear)
        assert.are.same({ 1, 1, 400, 100, 0 }, { d.gear[1].itemID, d.gear[1].units, d.gear[1].net, d.gear[1].cost,
            d.gear[1].deposits })
        assert.is_true(d.gear[2].none)
        assert.are.same({ 1, 400, 100, 40, 260 }, { d.gear[2].units, d.gear[2].net, d.gear[2].cost, d.gear[2].deposits,
            d.gear[2].profit })
        assert.are.equal(d.profit, sum(d.gear, "profit"))
        -- A day with a deposit lost only: no sale, the loss stays.
        state = Ledger.Init({ disenchants = {}, sales = { lost(1200, SHARD, 40) } })
        d = Ledger.Day(state, "d2", dayOf)
        assert.are.same({ 0, 1, -40 }, { d.sales, d.lost, d.profit })
    end)

    it("gives a rolled-up day its sums only", function()
        local state = Ledger.Init({ disenchants = {}, sales = {} })
        state.archive = Ledger.NewArchive()
        state.archive.s = { { id = DUST, n = 2, ts = 2200, count = 5, untracked = 0, net = 1000, cost = 600, profit = 400 },
            { id = DUST, n = 1, ts = 1300, count = 0, untracked = 0, net = -25, cost = 0, profit = -25, lost = true } }
        local d = Ledger.Day(state, "d2", dayOf)
        assert.is_true(d.rolled)
        assert.are.same({ 2, 1, 5, 1000, 600, 25, 375 }, { d.sales, d.lost, d.units, d.net, d.cost, d.deposits, d.profit })
        assert.are.same({ 0, 0 }, { #d.mats, #d.gear })
    end)
end)

describe("The Salvager Day Details window", function()
    local env, ns, day
    local BOOTS = 7001
    local LINK = "|cff1eff00|Hitem:7001::::::::60:::::|h[Test Boots]|h|r"

    setup(function()
        env = wow.install({ layout = true })
        env.items[BOOTS] = { name = "Test Boots", quality = 2, ilvl = 28, classID = 4 }
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        local L = ns.db.ledger
        -- The boots were bought and disenchanted three days before their dust sold.
        L.disenchants[#L.disenchants + 1] = { t = env.clock - 3 * 86400, itemID = BOOTS, link = LINK, quality = 2,
            classID = 4, band = 30, ilvl = 28, got = { [DUST] = 4 }, vals = { [DUST] = 1800 }, value = 1800, cost = 600,
            costKnown = true }
        L.sales[#L.sales + 1] = sale(env.clock - 60, DUST, 3, 1500, 450)
        L.sales[#L.sales + 1] = lost(env.clock - 30, DUST, 20)
        day = ns.Util.FormatDate(env.clock - 60)
    end)

    it("opens from a click on the day's row of the Charts' Profit, which has the picked band while it shows", function()
        local M = ns.Market
        M.view, M.range = "profit", "all"
        local row
        for _, r in ipairs(M.Rows()) do if plain(r.cells[1]) == day then row = r end end
        assert.is_truthy(row)
        assert.is_falsy(row.picked)
        assert.is_nil(ns.Day.Shown())
        row.onClick()
        assert.is_true(_G.SalvagerDayFrame:IsShown())
        assert.are.equal("Salvager Day Details", _G.SalvagerDayFrame.titleText:GetText())
        assert.are.equal(day, ns.Day.Shown())
        for _, r in ipairs(M.Rows()) do assert.are.equal(plain(r.cells[1]) == day, r.picked) end
        _G.SalvagerDayFrame:Hide()
        assert.is_nil(ns.Day.Shown())
        assert.are.equal(day, ns.Day.Latest())
    end)

    it("has Materials and Gear subtabs, each adding up to the day's profit, a deposit lost being no sale", function()
        ns.Day.Open(day)
        local D = ns.Day
        assert.are.equal("day.materials", rawget(D.list, "columnSet"))
        assert.is_truthy(plain(D.summary[1]:GetText()):find("Sales 1    Total units sold 3    Deposits lost 1", 1, true))
        local d = D.Data(day)
        assert.are.same({ 1, 1, 1030 }, { d.sales, d.lost, d.profit })
        local rows = D.MaterialRows(d)
        assert.are.same({ "Total", "Soul Dust" }, { plain(rows[1].cells[1]), plain(rows[2].cells[1]) })
        assert.are.same({ "under", true }, { rows[1].rule, rows[1].pinned })
        assert.are.equal(DUST, rows[2].itemID)                              -- a click: its Materials Breakdown
        assert.are.equal("material", ns.RowKind(rows[2]))
        assert.are.equal(plain(rows[1].cells[7]), plain(rows[2].cells[7]))
        D.tabs.gear:Click()
        assert.are.equal("day.gear", rawget(D.list, "columnSet"))
        assert.are.equal("gear", ns.db.windows.day.tab)
        assert.are.same({ "Gear", "Item level" }, { D.COLUMNS.gear[1][1], D.COLUMNS.gear[2][1] })
        rows = D.GearRows(d)
        assert.are.equal(2, #rows)
        assert.is_truthy(plain(rows[2].cells[1]):find("Test Boots", 1, true))
        assert.are.equal("28", plain(rows[2].cells[2]))
        assert.are.equal("gear", ns.RowKind(rows[2]))                       -- a click: its Gear Breakdown
        assert.are.equal(1030, rows[2].sort[8])
        assert.are.equal(plain(rows[1].cells[8]), plain(rows[2].cells[8]))
        assert.are.equal(plain(D.MaterialRows(d)[1].cells[7]), plain(rows[1].cells[8]))
        D.tabs.materials:Click()
    end)

    it("keeps the Gear subtab with a note on a day with no gear, and a rolled-up day with its sums and a note",
        function()
        local D = ns.Day
        local rows = D.GearRows({ rolled = false, sales = 1, gear = { { none = true } } })
        assert.are.equal(1, #rows)
        assert.is_true(rows[1].span)
        assert.is_truthy(plain(rows[1].cells[1]):find("no gear to show", 1, true))
        local rolled = { rolled = true, sales = 2, lost = 0, units = 5, net = 1000, cost = 600, deposits = 0, profit = 400,
            mats = {}, gear = {} }
        for _, r in ipairs({ D.GearRows(rolled), D.MaterialRows(rolled) }) do
            assert.are.equal(1, #r)
            assert.is_truthy(plain(r[1].cells[1]):find("rolled up (Options, Data, Days kept in full)", 1, true))
        end
        assert.is_truthy(plain(select(2, D.Summary(rolled))):find("Total actual profit +", 1, true))
    end)
end)
