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

    it("is the third tab, after Gear and Materials", function()
        ns.UI.Show()
        local names = {}
        for _, t in ipairs(tabs()) do names[#names + 1] = tostring(t.text) end
        assert.are.same({ "Gear", "Materials", "Arcane Salvager" }, names)
    end)

    it("lists the recipe's items in order, not the tool (0.4.14), without prices", function()
        for _, id in ipairs({ VD, LNE, SALV, BP }) do ns.db.prices[id] = nil end
        open()
        local rows = ns.UI.Rows("salvager")
        local ids = {}
        for _, r in ipairs(rows) do ids[#ids + 1] = r.itemID end
        assert.are.same({ BP, SALV, VD, LNE }, ids)                 -- (no Runed Golden Rod: the user, 2026-11-29)
        assert.is_false(ns.Data.SALVAGER_ITEM_BY_ID[ROD].auction)   -- (it stays a recipe fact: the tool)
        assert.are.same(ns.SalvagerTab.HEADER, { "Item", "Price now", "Age of the price", "Highest at", "Lowest at" })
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
        assert.is_truthy(st:find("Cost to craft one=not scanned", 1, true), st)
        assert.is_truthy(st:find("Crafts sold to pay it back=not known", 1, true), st)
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
        assert.is_truthy(st:find("2 Vision Dust, at the price now=-" .. ns.MoneyColumn(2000), 1, true), st)
        assert.is_truthy(st:find("Cost to craft one=-" .. ns.MoneyColumn(5000), 1, true), st)
        assert.is_truthy(st:find("Price to buy one crafted=-" .. ns.MoneyColumn(9000), 1, true), st)
        assert.is_truthy(st:find("Cheaper: craft, it saves=+" .. ns.MoneyColumn(4000), 1, true), st)
        assert.is_truthy(st:find("Profit per craft=+" .. ns.MoneyColumn(s.profit), 1, true), st)
        assert.is_truthy(st:find("Profit per stack of 20=+" .. ns.MoneyColumn(s.profitStack), 1, true), st)
        assert.is_truthy(st:find("Crafts sold to pay it back=" .. s.payback, 1, true), st)
        -- Signed amounts in green or red (UI.md Tables 7).
        for _, r in ipairs(ns.SalvagerTab.StatementRows()) do
            if plain(r.cells[1]):find("^Profit per craft") then assert.is_truthy(r.cells[2]:find("|cff40ff40", 1, true)) end
        end
        -- A craft that loses: red, and the Blueprint never pays back.
        ns.db.prices[SALV] = { p = 4000, t = t }
        st = cellsOf(ns.SalvagerTab.StatementRows())
        assert.is_truthy(st:find("Cheaper: buy, crafting costs more by=-" .. ns.MoneyColumn(1000), 1, true), st)
        assert.is_truthy(st:find("Crafts sold to pay it back=never at these prices", 1, true), st)
        ns.db.prices[SALV] = { p = 9000, t = t }
    end)

    it("with the recipe known: no Blueprint lines; with reagents in stock: at their Avg cost, labelled Avg", function()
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
        assert.is_truthy(st:find("Avg cost to craft one=-" .. ns.MoneyColumn(1500), 1, true), st)
        assert.is_truthy(st:find("Avg profit per craft=", 1, true), st)
        ns.Ledger.AvgCost, ns.Ledger.KnownQty = real.avg, real.known
        _G.IsPlayerSpell = was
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
        assert.are.equal(ns.Materials.HELP[12], ns.SalvagerTab.HELP[4])
    end)
end)
