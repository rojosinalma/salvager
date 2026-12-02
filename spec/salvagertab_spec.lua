-- The main window's Arcane Salvager tab (SDD 131c): its items' table, the statement of one craft (Craft.Summary via
-- Prices.Salvager), its Scan; with prices and without, the recipe known and not.
local wow = require("spec.wow")

describe("The Arcane Salvager tab", function()
    local env, ns, D
    local VD, LNE, SALV, BP, ROD

    setup(function()
        env = wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        D = ns.Data
        VD, LNE, SALV, BP, ROD = D.DUST.vision, D.ESS.lnether, D.SALVAGER_ITEM, D.SALVAGER_BLUEPRINT, D.RUNED_GOLDEN_ROD
    end)

    local function tabs()
        local out = {}
        local function walk(x)
            for _, c in ipairs(x._children) do
                if rawget(c, "uiKind") == "tab" then out[#out + 1] = c end
                walk(c)
            end
        end
        walk(_G.SalvagerFrame)
        return out
    end
    local function open()
        ns.UI.Show()
        for _, t in ipairs(tabs()) do if tostring(t.text) == "Arcane Salvager" then t:Click() end end
        assert.are.equal("salvager", ns.UI.view)
    end
    local function cellsOf(rows)
        local out = {}
        for _, r in ipairs(rows) do out[#out + 1] = (tostring(r.cells[1]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            .. "=" .. tostring(r.cells[2]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
        return table.concat(out, "\n")
    end
    local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

    it("is the third tab, after Gear and Materials, Limits after it (SDD 156)", function()
        ns.UI.Show()
        local names = {}
        for _, t in ipairs(tabs()) do names[#names + 1] = tostring(t.text) end
        assert.are.same({ "Scan", "Materials", "Arcane Salvager", "Limits" }, names)
    end)

    it("lists the recipe's items in order, not the tool (0.4.14), without prices", function()
        for _, id in ipairs({ VD, LNE, SALV, BP }) do ns.db.prices[id] = nil end
        open()
        local rows = ns.UI.Rows("salvager")
        local ids = {}
        for _, r in ipairs(rows) do ids[#ids + 1] = r.itemID end
        assert.are.same({ BP, SALV, VD, LNE }, ids)                 -- (no Runed Golden Rod: the user, 2026-11-29)
        assert.is_false(ns.Data.SALVAGER_ITEM_BY_ID[ROD].auction)   -- (it stays a recipe fact: the tool)
        assert.are.same(ns.SalvagerTab.HEADER, { "Item", "Average price now", "Age of the price", "Highest avg at", "Lowest avg at" })
        assert.are.equal("not scanned", plain(rows[1].cells[2]))
        assert.is_nil(ns.SalvagerTab.HELP[2][2]:find("Runed Golden Rod", 1, true))
        -- Its Scan searches the four only, never the Rod.
        local scanned
        local scan = ns.Prices.Scan
        ns.Prices.Scan = function(ids2) scanned = ids2 end
        ns.Prices.ScanSalvager()
        ns.Prices.Scan = scan
        table.sort(scanned)
        local want = { BP, SALV, VD, LNE }
        table.sort(want)
        assert.are.same(want, scanned)
        assert.are.equal("few data", plain(rows[2].cells[4]))
        -- The statement: nothing known yet, said in grey, no total made up.
        local st = cellsOf(ns.SalvagerTab.StatementRows())
        assert.is_truthy(st:find("You know the recipe=No", 1, true), st)
        assert.is_truthy(st:find("Total Craft Cost=not scanned", 1, true), st)
        assert.is_truthy(st:find("Calculated crafts to pay it back=not known", 1, true), st)
        assert.is_true(ns.SalvagerTab.statement:IsShown())
        -- Worked out from the other essence form: "~", as the Materials' price, said on the hover.
        ns.db.prices[D.ESS.gnether] = { p = 9000, t = env.clock }
        local lne = ns.UI.Rows("salvager")[4]
        assert.is_truthy(plain(lne.cells[2]):find("^~"), tostring(lne.cells[2]))
        assert.is_truthy(table.concat(lne.notes, " "):find("other essence form", 1, true))
        ns.db.prices[D.ESS.gnether] = nil
    end)

    it("shows the prices and one craft in money from Craft.Summary, recipe not known: the Blueprint's payback", function()
        local t = env.clock
        ns.db.prices[VD] = { p = 1000, t = t - 120 }
        ns.db.prices[LNE] = { p = 3000, t = t }
        ns.db.prices[SALV] = { p = 9000, t = t }
        ns.db.prices[BP] = { p = 50000, t = t }
        ns.Fire("SALVAGER_PRICES_DONE")
        open()
        local rows = ns.UI.Rows("salvager")
        assert.are.equal(plain(ns.Money(50000)), plain(rows[1].cells[2]))
        assert.are.equal("2m", plain(rows[3].cells[3]))
        assert.are.equal(9000, rows[2].sort[2])
        local s = ns.Prices.Salvager()
        assert.are.equal(5000, s.cost.total)                       -- 2 x 10s + 30s
        local st = cellsOf(ns.SalvagerTab.StatementRows())
        assert.is_truthy(st:find("2 Vision Dust, at the average price now=-" .. ns.MoneyColumn(2000), 1, true), st)
        assert.is_truthy(st:find("Total Craft Cost=-" .. ns.MoneyColumn(5000), 1, true), st)
        assert.is_truthy(st:find("Average price to buy one crafted=-" .. ns.MoneyColumn(9000), 1, true), st)
        assert.is_truthy(st:find("Calculated difference: crafting saves=+" .. ns.MoneyColumn(4000), 1, true), st)
        assert.is_truthy(st:find("Expected Craft Profit=+" .. ns.MoneyColumn(s.profit), 1, true), st)
        assert.is_truthy(st:find("Expected profit per stack of 20=+" .. ns.MoneyColumn(s.profitStack), 1, true), st)
        assert.is_truthy(st:find("Calculated crafts to pay it back=" .. s.payback, 1, true), st)
        -- Signed amounts in green or red (UI.md Tables 7).
        for _, r in ipairs(ns.SalvagerTab.StatementRows()) do
            if plain(r.cells[1]):find("^Expected Craft Profit") then assert.is_truthy(r.cells[2]:find("|cff40ff40", 1, true)) end
        end
        -- A craft that loses: red, and the Blueprint never pays back.
        ns.db.prices[SALV] = { p = 4000, t = t }
        st = cellsOf(ns.SalvagerTab.StatementRows())
        assert.is_truthy(st:find("Calculated difference: crafting costs more by=-" .. ns.MoneyColumn(1000), 1, true), st)
        assert.is_truthy(st:find("Calculated crafts to pay it back=never at these prices", 1, true), st)
        ns.db.prices[SALV] = { p = 9000, t = t }
    end)

    it("with the recipe known: no Blueprint lines; with materials in stock: at their Avg cost, labelled Avg", function()
        local was = _G.IsPlayerSpell
        _G.IsPlayerSpell = function(id) return id == D.SALVAGER_RECIPE_SPELL end
        local st = cellsOf(ns.SalvagerTab.StatementRows())
        assert.is_truthy(st:find("You know the recipe=Yes", 1, true), st)
        assert.is_falsy(st:find("Blueprint", 1, true))
        local L = ns.db.ledger
        local real = { avg = ns.Ledger.AvgCost, known = ns.Ledger.KnownQty }
        ns.Ledger.AvgCost = function(_, id) return (id == VD or id == LNE) and 500 or real.avg(L, id) end
        ns.Ledger.KnownQty = function(_, id) return (id == VD or id == LNE) and 10 or real.known(L, id) end
        st = cellsOf(ns.SalvagerTab.StatementRows())
        assert.is_truthy(st:find("2 Vision Dust, at your Avg cost=-" .. ns.MoneyColumn(1000), 1, true), st)
        assert.is_truthy(st:find("Avg Craft Cost=-" .. ns.MoneyColumn(1500), 1, true), st)
        assert.is_truthy(st:find("Avg Craft Profit=", 1, true), st)
        -- A stack takes the stock only for the units it holds (10 + 10 of 40 + 20), the rest at the price now (va 5).
        local s = ns.Prices.Salvager()
        assert.are.equal(20 * s.sale - (10 * 500 + 30 * 1000 + 10 * 500 + 10 * 3000), s.profitStack)
        assert.is_truthy(st:find("Avg profit per stack of 20 (20 of 60 from your stock)=" .. (s.profitStack > 0 and "+" or "")
            .. ns.MoneyColumn(s.profitStack), 1, true), st)
        for _, r in ipairs(ns.SalvagerTab.StatementRows()) do
            if plain(r.cells[1]):find("^Avg profit per stack") then
                assert.is_truthy(r.tip[2]:find("40 Vision Dust: 10 from your stock at their Avg cost", 1, true), r.tip[2])
                assert.is_truthy(r.tip[2]:find("30 at the average price now", 1, true), r.tip[2])
            end
        end
        ns.Ledger.AvgCost, ns.Ledger.KnownQty = real.avg, real.known
        _G.IsPlayerSpell = was
    end)

    it("has Craft Cost and Craft Profit as two insets, each total in its title, each opening and closing (0.4.17)",
            function()
        local t = env.clock
        ns.db.prices[VD] = { p = 1000, t = t }
        ns.db.prices[LNE] = { p = 3000, t = t }
        ns.db.prices[SALV] = { p = 9000, t = t }
        ns.db.prices[BP] = { p = 50000, t = t }
        open()
        local cost, profit = ns.SalvagerTab.statement, ns.SalvagerTab.profit
        assert.are_not.equal(cost, profit)
        assert.is_true(cost:IsVisible())
        assert.is_true(profit:IsVisible())
        local s = ns.Prices.Salvager()
        -- The totals are in the titles, not in a row of their own.
        assert.are.equal("Total Craft Cost", plain(cost.columns[1][1]))
        assert.are.equal("-" .. plain(ns.MoneyColumn(5000)), plain(cost.columns[2][1]))
        assert.are.equal("Expected Craft Profit", plain(profit.columns[1][1]))
        assert.are.equal("+" .. plain(ns.MoneyColumn(s.profit)), plain(profit.columns[2][1]))
        assert.is_truthy(profit.columns[2][1]:find("|cff40ff40", 1, true))   -- a gain, green
        local function labels(l)
            local out = {}
            for i = 1, l.count do out[#out + 1] = plain(l.getRow(i).cells[1]) end
            return table.concat(out, "\n")
        end
        assert.is_falsy(labels(cost):find("Craft Cost", 1, true), labels(cost))
        assert.is_truthy(labels(cost):find("2 Vision Dust", 1, true), labels(cost))
        assert.is_falsy(labels(profit):find("Vision Dust", 1, true))
        assert.is_truthy(labels(profit):find("Expected profit per stack of 20", 1, true), labels(profit))
        -- Profit per craft (the title) and per stack (a row): one font size, no total in the larger font.
        for _, l in ipairs({ cost, profit }) do
            for i = 1, l.count do assert.is_falsy(l.getRow(i).bold, plain(l.getRow(i).cells[1])) end
        end
        assert.are.equal(ns.Widgets.TITLE_FONT, cost.headers[1].measureFont)
        -- The whole title band opens and closes it, its arrow says which; the state is kept in the saved data.
        assert.is_true(cost.titleOpen)
        assert.is_true(cost.titleToggle:IsShown())
        assert.is_true(cost.titleToggle.arrow.open)
        local n = cost.count
        cost.titleToggle:Click()
        assert.is_false(cost.titleOpen)
        assert.are.equal(0, cost.count)
        assert.is_false(cost.titleToggle.arrow.open)
        assert.is_true(ns.db.groups["salvager.statement"].cost)
        assert.are.equal("-" .. plain(ns.MoneyColumn(5000)), plain(cost.columns[2][1]))   -- (its total stays)
        assert.is_true(profit.count > 0)
        profit.titleToggle:Click()
        assert.are.equal(0, profit.count)
        cost.titleToggle:Click()
        profit.titleToggle:Click()
        assert.are.equal(n, cost.count)
        assert.is_nil(ns.db.groups["salvager.statement"].cost)
        -- A click on a title's help area does the same (it is on the band).
        cost.helps[1].scripts.OnMouseUp(cost.helps[1])
        assert.are.equal(0, cost.count)
        cost.helps[1].scripts.OnMouseUp(cost.helps[1])
        assert.are.equal(n, cost.count)
        -- The tables of other windows have no such band.
        assert.is_nil(rawget(ns.UI.list, "titleOpen"))
    end)

    it("has a Scan for these items: off away from the auction house with the reason, on at it", function()
        open()
        local b = ns.SalvagerTab.scanButton
        ns.Queue.open = false
        ns.UI.Refresh()
        assert.is_false(b:IsEnabled())
        assert.are.equal(ns.Widgets.AH_CLOSED, b.reason)
        assert.is_true(b:IsVisible())
        ns.Queue.open = true
        ns.UI.Refresh()
        assert.is_true(b:IsEnabled())
        assert.is_nil(rawget(b, "reason"))
        local asked
        local realScan = ns.Prices.Scan
        ns.Prices.Scan = function(ids) asked = ids end
        b:Click()
        ns.Prices.Scan = realScan
        assert.are.same({ BP, SALV, VD, LNE }, asked)              -- the tool is never on the auction house
        ns.Queue.open = false
    end)

    it("has help on its titles and a ? with one point per line", function()
        open()
        for i = 2, 5 do assert.is_table(ns.SalvagerTab.HELP[i], tostring(i)) end
        assert.is_true(#ns.SalvagerTab.HelpLines() >= 4)
        assert.are.equal(ns.Materials.HELP[13], ns.SalvagerTab.HELP[4])
    end)
end)
