-- Stream P (0.4.8, SDD 141): the picture review's findings in signs, colours, money and titles. Each case failed on
-- the code before it (UI.md Tables 7: a signed number is green with "+" or red with "-", 0 plain; grey only for what
-- is not known or rests on few data; a plain value has a colour code of its own, SDD 132h).
local wow = require("spec.wow")

local DUST = 11083
local GREEN, RED, WHITE, GREY = "|cff40ff40", "|cffff4040", "|cffffffff", "|cff808080"

local function load()
    local env = wow.install({ layout = true })
    env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
    _G.SalvagerDB = nil
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return env, ns
end
local function starts(text, prefix) return tostring(text):sub(1, #prefix) == prefix end

describe("Gear Details' signs and colours (findings 11, 12, 31)", function()
    local ns
    setup(function() ns = select(2, load()) end)
    local function deal(t)
        local d = { auctionID = 1, itemID = 5001, quality = 2, classID = 4, ilvl = 28, buyout = 10000, value = 30000,
            profit = 20000, lose = 0.27, days = 1, sellSeconds = 3600, link = "|cff1eff00|Hitem:5001::|h[Alpha Boots]|h|r" }
        for k, v in pairs(t or {}) do d[k] = v end
        return d
    end

    it("shows Avg return and its per day green with +, red with -; Loss chance plain, no green", function()
        local m = ns.GearWindow.MeasureRows(deal())[1].cells
        assert.is_true(starts(m[1], GREEN .. "+200%"), m[1])
        assert.are.equal("27%", m[2])   -- (plain: Tables.lua draws it white, SDD 142c)
        assert.is_true(starts(m[6], GREEN .. "+"), m[6])
        local loss = ns.GearWindow.MeasureRows(deal({ profit = -2000, value = 8000 }))[1].cells
        assert.is_true(starts(loss[1], RED .. "-20%"), loss[1])
        assert.is_true(starts(loss[6], RED .. "-"), loss[6])
        -- On few sales the per day rests on all your sales together: grey with "*".
        local few = ns.GearWindow.MeasureRows(deal({ daysFew = true }))[1].cells
        assert.is_true(starts(few[6], GREY .. "+") and few[6]:find("*", 1, true) ~= nil, few[6])
    end)

    it("shows the buyout red with - in the deal, the other auctions' state first and the room to the limit signed", function()
        local d = deal()
        assert.are.equal(RED .. "-" .. ns.MoneyColumn(10000) .. "|r", ns.GearWindow.DealRows(d)[2].cells[2])
        local realLimit = ns.GearWindow.Limit
        ns.GearWindow.Limit = function() return { limit = 12000, band = 30, setBy = "Min profit" } end
        ns.Scanner.deals = { deal({ auctionID = 2, buyout = 11000 }), deal({ auctionID = 3, buyout = 13000, pending = true }) }
        local rows = ns.GearWindow.OtherRows(d)
        ns.GearWindow.Limit = realLimit
        ns.Scanner.deals = {}
        assert.are.same({ "For sale", "Being bought" }, { rows[1].cells[1], rows[2].cells[1] })
        assert.are.equal(GREEN .. "+" .. ns.MoneyColumn(1000) .. "|r", rows[1].cells[4])
        assert.are.equal(RED .. "-" .. ns.MoneyColumn(1000) .. "|r", rows[2].cells[4])
    end)
end)

describe("The Ledger's numbers (findings 6, 10, 20, 27, 30)", function()
    local env, ns
    setup(function() env, ns = load() end)

    it("draws a sale's countdown white, not in the titles' gold, also in a reused cell and when it ticks", function()
        ns.db.ledger.sales = { { id = DUST, count = 2, gross = 1000, net = 950, cost = 400, profit = 550, t = env.clock,
            unpaid = 950, due = env.clock + 3000 } }
        -- Drawn in the Sales view after the cells held gold text: the countdown cell has its own colour code.
        ns.LedgerWindow.Toggle()
        ns.LedgerWindow.view = "sales"
        local listB = ns.LedgerWindow.salesParts[4]
        for _, r in ipairs(listB.rows) do for _, fs in ipairs(r.cells or {}) do fs:SetText("|cffffd1000:00|r") end end
        ns.LedgerWindow.Refresh()
        -- (The totals first, then the material's heading, then the sale, SDD 146.)
        local cell = listB.rows[3].cells[3]
        assert.is_true(starts(cell:GetText(), WHITE), cell:GetText())
        -- and when it ticks (a live cell, Tables.lua's own colour too, SDD 142c).
        cell:SetText("|cffffd1000:00|r")
        listB.RefreshLive()
        assert.is_true(starts(cell:GetText(), WHITE), cell:GetText())
    end)


    it("names its time columns for what they hold", function()
        local cols = ns.LedgerWindow.COLUMNS
        assert.are.equal("Time left", cols.listed[3][1])
        assert.are.equal("Time", ns.Widgets.ColumnKey(cols.listed[3]))   -- (the saved column choices stay)
        assert.are.equal("Materials", cols.batch[6][1])
    end)
end)

describe("The Charts' and Reports' signs (findings 4, 10)", function()
    local env, ns
    setup(function() env, ns = load() end)

    it("shows a day's profit with its sign and a change of 0% plain white, not grey", function()
        ns.db.ledger.sales = { { id = DUST, count = 1, gross = 600, net = 570, cost = 70, profit = 500, t = env.clock - 60 } }
        local profit = ns.Market.VIEWS.profit.Rows()[1].cells[3]
        assert.are.equal(GREEN .. "+" .. ns.Money(500) .. "|r", profit)
        ns.History.Add(ns.db.history, DUST, env.clock - 3600, 900, 900, 10)
        ns.History.Add(ns.db.history, DUST, env.clock - 60, 900, 900, 10)
        ns.Market.view = "material"
        local row
        for _, r in ipairs(ns.Market.Rows()) do if r.key == DUST then row = r end end
        assert.are.equal(WHITE .. "0%|r", row.cells[4])
        assert.are.equal("Calculated price change", ns.Market.VIEWS.material.columns[4][1])
        assert.are.equal(WHITE .. "0%|r", ns.Reports.Pct(0, 100))
        assert.are.equal(GREEN .. "+5%|r", ns.Reports.Pct(5, 100))
    end)

    it("counts real sales only in Profit's Sales and summary; a deposit lost is only a loss (audit 13)", function()
        local t = env.clock - 60
        ns.db.ledger.sales = {
            { id = DUST, count = 1, gross = 600, net = 570, cost = 70, profit = 500, t = t },
            { id = DUST, count = 0, gross = 0, net = -100, untracked = 0, profit = -100, lost = "expired", t = t },
        }
        -- A rolled-up day of 3 sales and one of 2 deposits lost (Ledger.Archive's buckets).
        ns.db.ledger.archive = { s = {
            { id = DUST, n = 3, ts = 3 * (t - 1), count = 3, untracked = 0, profit = 300 },
            { id = DUST, n = 2, ts = 2 * (t - 1), count = 0, untracked = 0, profit = -50, lost = "expired" },
        } }
        ns.Market.range = "24h"
        local row = ns.Market.VIEWS.profit.Rows()[1]
        assert.are.equal("4", row.cells[2])
        assert.are.equal(GREEN .. "+" .. ns.Money(650, "column") .. "|r", row.cells[3])
        local _, _, text = ns.Market.VIEWS.profit.Chart()
        assert.is_truthy(text:find("Sales|r 4 ", 1, true), text)
        assert.is_truthy(text:find("3 deposits lost count as a loss", 1, true), text)
        ns.db.ledger.archive, ns.db.ledger.sales = nil, {}
    end)

    it("says in the EDV formulas and Avg cost each what the code does (audit 20)", function()
        for _, f in ipairs({ ns.Market.VIEWS.value.columns[2].formula, ns.GearBreakdown.COLUMNS.auction[3].formula }) do
            assert.is_truthy(f:find("sell price ratio", 1, true) and f:find("deposits lost", 1, true), f)
        end
        local cost = ns.Materials.COLUMNS[8]
        assert.are.equal("Avg cost each", cost[1])
        assert.is_nil(cost.formula:find("unpaid", 1, true))
        assert.is_nil(ns.Materials.HELP[8][2]:find("not paid yet", 1, true))
    end)

    it("scrolls the picked row into view on opening and when it changes, never on a tab change", function()
        for _, m in ipairs(ns.Data.MATERIALS) do
            ns.db.prices[m.id] = { p = 1000, t = env.clock }
            ns.History.Add(ns.db.history, m.id, env.clock - 3600, 900, 900, 10)
            ns.History.Add(ns.db.history, m.id, env.clock - 60, 1000, 1000, 10)
        end
        local rows = ns.Market.VIEWS.hour.Rows()
        local last = rows[#rows].key
        ns.db.windows.market = { view = "hour", pick = { hour = last } }
        ns.Market.Toggle()
        assert.are.equal("hour", ns.Market.view)
        local shown, picked = ns.Market.Rows()
        assert.are.equal(last, picked)
        local list = ns.Market.list
        assert.is_true(list.offset > 0, "offset " .. tostring(list.offset))
        assert.is_true(#shown - list.offset >= 1)
        -- A tab away and back keeps the scroll the player left, the picked row out of view or not (BUG-07).
        list.offset = 0
        ns.Market.Refresh()
        ns.Market.tabs.value:Click()
        ns.Market.tabs.hour:Click()
        assert.are.equal(0, ns.Market.list.offset)
        -- Another picked row out of view (here: the one before the last) is scrolled into view.
        ns.Market.Select(rows[#rows - 1].key)
        assert.is_true(ns.Market.list.offset > 0, "offset " .. tostring(ns.Market.list.offset))
        ns.Market.Toggle()
    end)

    it("keeps one picked material across Materials and Time of day, and on a tab change (the user, 2026-12-02)", function()
        for _, m in ipairs(ns.Data.MATERIALS) do
            ns.db.prices[m.id] = { p = 1000, t = env.clock }
            ns.History.Add(ns.db.history, m.id, env.clock - 60, 1000, 1000, 10)
        end
        local rows = ns.Market.VIEWS.material.Rows()
        local third = rows[3].key
        ns.Market.ShowView("material")
        ns.Market.Select(third)
        ns.Market.tabs.hour:Click()
        assert.are.equal("hour", ns.Market.view)
        assert.are.equal(third, select(2, ns.Market.Rows()))
        -- Picked on Time of day, it is Materials' pick too; the Bands tab between keeps its own.
        ns.Market.Select(rows[2].key)
        ns.Market.tabs.value:Click()
        ns.Market.tabs.material:Click()
        assert.are.equal(rows[2].key, select(2, ns.Market.Rows()))
        assert.are.equal(rows[2].key, ns.db.windows.market.pick.material)
        -- A search on Time of day that hides it shows that tab's first row, and the pick stays for Materials.
        ns.Market.tabs.hour:Click()
        ns.Market.search.hour = ns.MaterialName(rows[1].key)
        assert.are.equal(rows[1].key, select(2, ns.Market.Rows()))
        ns.Market.search.hour = nil
        ns.Market.tabs.material:Click()
        assert.are.equal(rows[2].key, select(2, ns.Market.Rows()))
        ns.Market.Toggle()
    end)
end)

describe("The Odds' facts on the gold band (findings 3, 23)", function()
    local ns
    setup(function() ns = select(2, load()) end)

    it("say which disenchant count is with the Salvager, draw the labels light grey and no count red or green", function()
        local d = ns.Odds.DisenchantsText(112, 759)
        assert.is_truthy(d:find("|cffffffff871|r", 1, true))                 -- total / without / with (SDD 152)
        assert.is_truthy(d:find("|cffffffff112|r", 1, true))
        assert.is_truthy(d:find(ns.SALVAGER_COLOR .. "759|r", 1, true))
        local w = ns.Odds.WeightedText({ n = 3, few = true })
        assert.is_nil(w:find(RED, 1, true))
        assert.is_nil(w:find(GREY, 1, true))
        assert.is_truthy(w:find("(few)", 1, true))
        assert.is_nil(ns.Odds.WeightedText({ n = 80 }):find(GREEN, 1, true))
        assert.is_nil(ns.Odds.ResultsText(5):find(GREY, 1, true))
    end)
end)

describe("The Disenchant panel's footer (finding 34)", function()
    local ns
    setup(function() ns = select(2, load()) end)

    it("says once that nothing is left: the reason, no \"0 left\" next to it", function()
        local P = ns.DisenchantPanel
        P.Show()
        P.Update({})
        assert.is_truthy(P.nextLabel:GetText():find("Nothing left to disenchant", 1, true))
        assert.are.equal("", P.leftLabel:GetText())
    end)
end)

describe("Bugs of the scenario stream in Reports and Chart (BUG-06, BUG-09)", function()
    local ns
    setup(function() ns = select(2, load()) end)

    it("fits the Reports window again after a sort click in its main table (BUG-06)", function()
        ns.Reports.Show()
        ns.Reports.ShowView("materials")
        local real, calls = ns.Reports.Refresh, 0
        ns.Reports.Refresh = function(...) calls = calls + 1 return real(...) end
        ns.Reports.list:SortBy(2)
        ns.Reports.Refresh = real
        assert.is_true(calls > 0)
    end)

    it("hides the time marks and labels of the chart before when a chart is empty (BUG-09)", function()
        local chart = ns.Widgets.Chart(_G.UIParent)
        chart:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 0, 0)
        chart:SetSize(500, 300)
        local ticks = {}
        for h = 0, 23 do ticks[#ticks + 1] = { h, h % 3 == 0 and string.format("%02d:00", h) or nil } end
        chart:SetData({ from = 0, to = 23, xTicks = ticks, xFormat = function(h) return h .. "" end,
            lines = { { points = { { 0, 100 }, { 12, 200 }, { 23, 150 } }, color = { 1, 1, 1 }, label = "Price" } } })
        chart:Refresh()
        local shown = 0
        for _, l in ipairs(chart.tickLabels) do if l:IsShown() then shown = shown + 1 end end
        assert.is_true(shown > 0)
        chart:SetData({ empty = "Nothing matches zzz" })
        chart:Refresh()
        for _, l in ipairs(chart.tickLabels) do assert.is_false(l:IsShown(), tostring(l:GetText())) end
        for _, m in ipairs(chart.tickMarks) do assert.is_false(m:IsShown()) end
    end)
end)

describe("The Disenchant panel closed with the main window (a suspect of the scenario stream)", function()
    local ns
    setup(function() ns = select(2, load()) end)

    it("is no close by the player: the next batch may still open it; its own close is one", function()
        local P = ns.DisenchantPanel
        local auto = P.Auto()
        auto.had, auto.dismissed = true, false
        ns.UI.Show()
        P.Show()                                    -- opened while the main window shows: owner "main"
        _G.SalvagerFrame:Hide()                     -- the main window's X: the panel closes with it
        assert.is_false(P.Frame():IsShown())
        assert.is_false(P.Auto().dismissed)
        P.Show()
        P.Frame().UserHide()                        -- its own Close
        assert.is_true(P.Auto().dismissed)
    end)
end)

describe("The polish fixes in a popped-out tab (SDD 138, 141)", function()
    local env, ns
    setup(function() env, ns = load() end)
    local function find(win, test)
        local function walk(x)
            for _, c in ipairs(rawget(x, "_children") or {}) do
                if test(c) then return c end
                local hit = walk(c)
                if hit then return hit end
            end
        end
        return walk(win)
    end
    local function isList(c) return rawget(c, "getRow") ~= nil and rawget(c, "columns") ~= nil end

    it("scrolls the picked row into view in the Charts' Time of day pop-out", function()
        for _, m in ipairs(ns.Data.MATERIALS) do
            ns.db.prices[m.id] = { p = 1000, t = env.clock }
            ns.History.Add(ns.db.history, m.id, env.clock - 3600, 900, 900, 10)
            ns.History.Add(ns.db.history, m.id, env.clock - 60, 1000, 1000, 10)
        end
        local rows = ns.Market.VIEWS.hour.Rows()
        ns.db.windows.market = { view = "material", pick = { hour = rows[#rows].key } }
        ns.Market.Toggle()
        ns.Market.pops.PopOut("hour")
        local win = _G.SalvagerChartsHourPopOut
        assert.is_true(win:IsShown())
        local list = find(win, isList)
        assert.is_true(list.offset > 0, "offset " .. tostring(list.offset))
        ns.Market.pops.PutBack("hour", true)
        ns.Market.Toggle()
    end)

    it("fits the Reports' Materials pop-out again after a sort click (BUG-06)", function()
        ns.Reports.Show()
        ns.Reports.pops.PopOut("materials")
        local list = find(_G.SalvagerReportsMaterialsPopOut, isList)
        assert.is_function(rawget(list, "onColumnsChanged"))
        local real, calls = ns.Reports.Refresh, 0
        ns.Reports.Refresh = function(...) calls = calls + 1 return real(...) end
        list:SortBy(2)
        ns.Reports.Refresh = real
        assert.is_true(calls > 0)
        ns.Reports.pops.PutBack("materials", true)
    end)
end)

describe("The values audit's small ones (22)", function()
    local env, ns
    setup(function() env, ns = load() end)

    it("a: the Weighted fact shows both weights, without / with the Salvager", function()
        local w = ns.Odds.WeightedText({ n = 645.8 }, 44.6, 645.8)
        assert.is_truthy(w:find("|cffffffff44.6|r", 1, true), w)
        assert.is_truthy(w:find(ns.SALVAGER_COLOR .. "645.8|r", 1, true), w)
    end)

    it("b: a chart point with no count of units listed has none (no 'Units listed 0')", function()
        ns.db.history[DUST] = { { t = env.clock - 600, p = 400, lo = 390 } }
        ns.Market.range = "24h"
        local data = ns.Market.VIEWS.material.Chart(DUST)
        assert.are.equal(1, #data.bars.points)
        assert.is_nil(data.bars.points[1][2])
        ns.db.history[DUST] = nil
    end)

    it("c: a gear with one possible outcome shows one value in its tooltip, not a range of two equal ones", function()
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = { p = 1000, lo = 1000, units = 20, t = env.clock } end
        env.items[5003] = { name = "Blue Cloak", quality = 3, ilvl = 30, classID = 4 }
        local lines = {}
        local real = GameTooltip.AddDoubleLine
        GameTooltip.AddDoubleLine = function(_, l, r) lines[#lines + 1] = tostring(l) .. " = " .. tostring(r) end
        env.tooltipPost(GameTooltip, { hyperlink = "|cff0070dd|Hitem:5003::|h[Blue Cloak]|h|r" })
        GameTooltip.AddDoubleLine = real
        local text = table.concat(lines, "\n")
        assert.is_truthy(text:find("Salvager only outcome", 1, true), text)
        assert.is_nil(text:find("pessimistic - optimistic", 1, true), text)
    end)

    it("e: an auction undercut by less than the repost cost is not 'lowest'", function()
        local L = ns.Listings
        local real = { L.Undercut, L.Lowest }
        L.Undercut, L.Lowest = function() return nil end, function() return 390 end
        local was = ns.db.listings.rows
        ns.db.listings.rows = { { auctionID = 1, itemID = DUST, qty = 1, each = 400, commodity = true } }
        local rows = ns.LedgerWindow.ListingRows()
        L.Undercut, L.Lowest, ns.db.listings.rows = real[1], real[2], was
        local status
        for _, r in ipairs(rows) do if r.auctionID == 1 then status = r.cells[2] end end
        assert.are.equal("|cffffffffundercut, under the repost cost|r", status)
    end)

    it("f: unknown values say so: no 0c for a deposit, a price each, a stake or a stock value", function()
        local AH = _G.C_AuctionHouse
        local real = { AH.GetCancelCost, AH.CalculateCommodityDeposit }
        AH.GetCancelCost, AH.CalculateCommodityDeposit = nil, nil
        local cost, lost, again = ns.Listings.RepostCost({ auctionID = 77, itemID = DUST, qty = 1 })
        AH.GetCancelCost, AH.CalculateCommodityDeposit = real[1], real[2]
        assert.are.same({ 0, true, true }, { cost, lost == nil, again == nil })
        local S = { last = {}, posts = {}, cancels = {}, reposts = {} }
        local _, _, _, unknown = ns.Competition.AtStake(S, { { auctionID = 3, id = DUST, qty = 5, each = 400 } }, env.clock)
        assert.are.equal(1, unknown)
        local stock = ns.Statement.StockValue({ stock = { [99999] = { qty = 2, cost = 300 } }, purchases = {} },
            function() return nil end)
        assert.are.same({ 300, 1 }, { stock.mv, stock.atCost })
    end)

    it("g, h: the Breakdown's heading names when its price was scanned; the Blueprint's row says cheapest buyout", function()
        ns.db.prices[DUST] = { p = 437, lo = 437, units = 20, t = env.clock - 600 }
        local _, line2 = ns.Breakdown.Summary(DUST)
        assert.is_truthy(line2:find("(avg of the cheapest 20, scanned 10 min ago)", 1, true), line2)
        local BP = ns.Data.SALVAGER_BLUEPRINT
        ns.db.prices[BP] = { p = 50000, lo = 50000, units = 1, t = env.clock - 600 }
        local note
        for _, r in ipairs(ns.SalvagerTab.Rows()) do
            if r.itemID == BP then for _, n in ipairs(r.notes) do if n:find("cheapest buyout", 1, true) then note = n end end end
        end
        assert.is_truthy(note)
        ns.db.prices[BP] = nil
    end)
end)
