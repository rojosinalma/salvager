local wow = require("spec.wow")
local helper = require("spec.helper")

describe("Crafting the Arcane Salvager, booked (Crafted, SDD 132)", function()
    local VD, LNE = 11137, 11174

    it("takes the reagents out of stock at their cost into `crafted`, and the books still hold", function()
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
        assert.is_truthy(text:find("Materials bought", 1, true))
        assert.is_truthy(text:find("Less the reagents of your crafts", 1, true))
        assert.is_truthy(text:find("Books check, every record: in balance", 1, true))
    end)
end)
