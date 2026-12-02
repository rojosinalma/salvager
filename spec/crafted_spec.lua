local wow = require("spec.wow")
local helper = require("spec.helper")

describe("Crafting the Arcane Salvager, booked (Crafted, SDD 132)", function()
    local VD, LNE = 11137, 11174

    it("takes the materials out of stock at their cost into `crafted`, and the books still hold", function()
        local ns = helper.load()
        assert(loadfile("Salvager/Crafted.lua"))("Salvager", ns)
        local L = ns.Ledger.Init({})
        ns.Ledger.BuyMaterial(L, VD, 4, 4000, 1000)
        ns.Ledger.BuyMaterial(L, LNE, 2, 3000, 1000)
        local rec = ns.Crafted.Book(L, 2000)
        assert.are.equal(2, L.stock[VD].qty)
        assert.are.equal(2000, L.stock[VD].cost)
        assert.are.equal(1, L.stock[LNE].qty)
        assert.are.equal(1500, L.stock[LNE].cost)
        assert.are.same({ id = 279985, qty = 1, cost = 3500, unknown = 0 },
            { id = rec.id, qty = rec.qty, cost = rec.cost, unknown = rec.unknown })
        local b = ns.Ledger.Books(L)
        assert.are.equal(3500, b.crafted)
        assert.are.equal(0, b.off)
        -- A second craft: the last essence; a third has no essence left (one unit of no known cost).
        ns.Crafted.Book(L, 2100)
        rec = ns.Crafted.Book(L, 2200)
        assert.is_nil(L.stock[VD])
        assert.is_nil(L.stock[LNE])
        assert.are.equal(3, rec.unknown)
        assert.are.equal(0, rec.cost)
        assert.are.equal(7000, ns.Crafted.Total(L))
        assert.are.equal(0, ns.Ledger.Books(L).off)
        -- Clear history and the cost replay keep the books.
        ns.Ledger.BuyMaterial(L, VD, 2, 1800, 2300)
        ns.Ledger.ClearHistory(L)
        ns.Ledger.Recost(L)
        assert.are.equal(0, ns.Ledger.Books(L).off)
        assert.are.equal(3, #L.crafts)
    end)

    it("books a successful cast of the recipe once, the player's only, with a Log line; the Reports say it", function()
        local env = wow.install()
        env.items[VD] = { name = "Vision Dust", quality = 1, ilvl = 40, classID = 7 }
        env.items[LNE] = { name = "Lesser Nether Essence", quality = 2, ilvl = 40, classID = 7 }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        local L = ns.db.ledger
        ns.Ledger.BuyMaterial(L, VD, 6, 6000, env.clock)
        ns.Ledger.BuyMaterial(L, LNE, 3, 4500, env.clock)
        ns.db.prices[VD] = { p = 2000, t = env.clock }
        env.bags[VD] = 4
        wow.fire(ns, "PLAYER_ENTERING_WORLD", true, false)   -- (the session: the stock's value at its start)
        env.clock = env.clock + 10
        wow.fire(ns, "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1263056)
        wow.fire(ns, "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1263056)   -- (the same cast again)
        wow.fire(ns, "UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast-2", 1263056)   -- not yours
        wow.fire(ns, "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 13262)     -- a disenchant
        assert.are.equal(4, L.stock[VD].qty)
        assert.are.equal(2, L.stock[LNE].qty)
        assert.are.equal(3500, L.crafted)
        assert.are.equal(0, ns.Ledger.Books(L).off)
        local found
        for _, r in ipairs(ns.db.log) do
            if ns.LogText(r):find("crafted 1x Arcane Salvager: 1x Lesser Nether Essence and 2x Vision Dust out of stock",
                1, true) then found = true end
        end
        assert.is_true(found)
        -- The Reports' books check: the lines of the materials bought and of the crafts.
        ns.Reports.Show()
        ns.Reports.ShowView("gold")
        local labels = {}
        for _, row in ipairs(ns.Reports.StatementRows()) do
            if row.cells then labels[#labels + 1] = tostring(row.cells[1]) end
        end
        local text = table.concat(labels, "\n")
        assert.is_truthy(text:find("Total materials bought", 1, true))
        assert.is_truthy(text:find("Less the total cost of your crafts' materials", 1, true))
        assert.is_truthy(text:find("Books check difference, every record: in balance", 1, true))
        -- The reinvestment (SDD 157): its grey line, worth the dust at its value and the essence (no price) at cost.
        local each = ns.UnitValue(VD)
        assert.is_truthy(text:find(string.format("Reinvested in 1 Arcane Salvager craft: estimated worth %s, total cost %s",
            ns.Money(math.floor(each * 2) + 1500, "estimate"), ns.Money(3500, "calculated")), 1, true), text)
        assert.are.equal(math.floor(each * 2) + 1500, L.crafts[1].value)
        -- Reports, Sales, Materials: the units used on the material's hover.
        ns.Reports.view, ns.Reports.range = "materials", "all"
        local hover
        for _, r in ipairs(ns.Reports.MaterialRows()) do if r.itemID == VD then hover = r.hover end end
        assert.are.equal("2 used in Arcane Salvager crafts: reinvested, not lost.", hover)
    end)
    describe("reinvested at value = cost (SDD 157)", function()
        local function priceOf(id) return (id == VD and 1000) or (id == LNE and 3000) or nil end
        local ns, L, S, J
        local function stock() return ns.Statement.StockValue(L, priceOf, { cut = 0.05 }) end
        local function compute(now)
            return ns.Statement.Compute({ ledger = L, journal = J, char = "A", from = 30, now = now, snaps = S.snaps,
                stockNow = stock() })
        end
        before_each(function()
            ns = helper.load()
            assert(loadfile("Salvager/Crafted.lua"))("Salvager", ns)
            L, S, J = ns.Ledger.Init({}), ns.Statement.Init({}), ns.Journal.Init({})
            ns.Ledger.MailPurchase(L, 7001, 1, 1000, 900, 10, "[A]")
            ns.Ledger.Disenchant(L, { t = 20, itemID = 7001, quality = 2, classID = 4, band = 30,
                got = { [VD] = 2, [LNE] = 1 } }, ns.Ledger.TakePurchase(L, 7001), priceOf, 0.05)
            ns.Statement.Login(S, "A", 30, false, stock())
        end)

        it("a craft leaves the Gold total, Accuracy and Profit by band as they were; the Batch loses its units", function()
            local before, acc, prof = compute(40), ns.Ledger.Accuracy(L), ns.Ledger.Profits(L)
            local b = ns.Ledger.Batch(L, {})
            assert.are.same({ 1, 3 }, { #b.done, b.done[1].units })
            local rec = ns.Crafted.Book(L, 50, nil, 1, function(id) return ns.Model.UnitValue(id, priceOf, { cut = 0.05 }) end)
            -- Worth 2 x 950 + 2850 = 4750 at the craft; cost 1000 (the disenchant's).
            assert.are.same({ 4750, 1000 }, { rec.value, rec.cost })
            assert.are.same({ [VD] = 2, [LNE] = 1 }, L.craftedUnits)
            local after = compute(60)
            assert.are.equal(before.total, after.total)
            assert.are.equal(before.stock.change, after.stock.change)
            assert.are.same({ n = 1, value = 4750, cost = 1000, atCost = 0 }, after.reinvest)
            assert.is_nil(before.reinvest)
            -- (The craft took the units, SDD NEXT: they count as used; no sale of them, so no actual value yet.)
            local accAfter, profAfter = ns.Ledger.Accuracy(L).total, ns.Ledger.Profits(L).total
            assert.are.same({ 0, 3, 0 }, { acc.total.soldUnits, accAfter.soldUnits, accAfter.an })
            assert.are.same({ 0, 3, 0 }, { prof.total.soldUnits, profAfter.soldUnits, profAfter.an })
            accAfter.soldUnits, profAfter.soldUnits = 0, 0
            assert.are.same(acc.total, accAfter)
            assert.are.same(prof.total, profAfter)
            -- Gone as a post, first in, first out: no unit of the disenchant is left in the batch.
            assert.are.equal(0, #ns.Ledger.Batch(L, {}).done)
            -- The rolled-up batch head counts it gone too.
            ns.Ledger.Archive(L, 100 * 86400, { fullDays = 1 })
            assert.is_nil(next(L.archive.head))
        end)

        it("values the old records once (no price: at cost) and counts the units used", function()
            L.crafts = { { t = 10, qty = 1, cost = 900, unknown = 0, used = { [VD] = 2, [LNE] = 1 } },
                { t = 20, qty = 1, cost = 600, unknown = 0, used = { [VD] = 2, [LNE] = 1 } },
                { t = 30, qty = 1, cost = 500, unknown = 0, used = { [VD] = 2, [LNE] = 1 }, value = 777 } }
            local n = ns.Crafted.ValueOld(L, function(id, t)
                if t == 20 then return nil end
                return id == VD and 100 or 400
            end)
            assert.are.equal(2, n)
            assert.are.same({ 600, 600, 777 }, { L.crafts[1].value, L.crafts[2].value, L.crafts[3].value })
            assert.are.same({ [VD] = 6, [LNE] = 3 }, L.craftedUnits)
            assert.is_nil(ns.Crafted.ValueOld(L, function() return 1 end))   -- once
            assert.are.same({ [VD] = 4, [LNE] = 2 }, ns.Crafted.UnitsUsed(L, 15, 40))
            assert.are.same({ [VD] = 6, [LNE] = 3 }, ns.Crafted.UnitsUsed(L))
            -- In the statement: the record with no value counts at its cost.
            L.crafts[3].value = nil
            assert.are.same({ n = 2, value = 1100, cost = 1100, atCost = 1 }, ns.Statement.Reinvested(L, 15, 40))
        end)
    end)
end)
