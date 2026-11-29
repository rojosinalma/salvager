-- Stream F (2026-11-28): the Ledger's Sales titles each or total with Profit each (item 12). (Accuracy's SV/EV % and
-- its section of gear bought under a pricing fault went with the Accuracy's move to the Reports: accuracy_spec.lua.)
local wow = require("spec.wow")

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
        assert.are.same({ "Material", "Sold", "Time left", "Price each", "Price total", "You get", "Cost", "Profit total",
            "Profit each" }, titles(cols.paid))
        assert.are.same({ "Material", "Sold", "Collected", "Price each", "Price total", "You got", "Cost",
            "Profit total", "Profit each" }, titles(cols.history))
        for _, set in ipairs({ cols.listed, cols.paid, cols.history }) do
            for i = 4, 9 do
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
        local rows = ns.LedgerWindow.SoldRows(false)
        assert.are.equal(2, #rows)
        local lost, sale = rows[1], rows[2]
        assert.are.equal(9, #sale.cells)
        assert.are.equal(ns.Money(500), sale.cells[4])                  -- Price each
        assert.are.equal(ns.Money(2500), sale.cells[5])                 -- Price total
        assert.is_truthy(sale.cells[7]:find("+1?", 1, true))            -- the unit of no known cost
        assert.are.equal("|cff40ff40+" .. ns.Money(780) .. "|r", sale.cells[8])   -- its "+" (0.4.8)
        assert.are.equal("|cff40ff40+" .. ns.Money(195) .. "|r", sale.cells[9])
        -- An auction that expired: its deposit in Profit total, nothing sold, so no Profit each.
        assert.are.equal(9, #lost.cells)
        assert.are.equal("", lost.cells[9])
        -- None of known cost: not known, in grey.
        L.sales = { { id = DUST, count = 2, gross = 1000, net = 950, cost = 0, untracked = 2, profit = 0, t = t } }
        local h = ns.LedgerWindow.SoldRows(true)[1]
        assert.is_truthy(h.cells[9]:find("not known", 1, true))
        -- An open auction: the profit it would make, and each.
        ns.Ledger.AddStock(L, DUST, 20, 20 * 300)
        ns.db.listings.rows = { { itemID = DUST, qty = 20, each = 500, commodity = true, t = t } }
        local open = ns.LedgerWindow.ListingRows()[1]
        assert.are.equal(9, #open.cells)
        assert.are.equal("|cff40ff40+" .. ns.Money(3500) .. "|r", open.cells[8])   -- 20 x 500 x 0.95 - 20 x 300
        assert.are.equal("|cff40ff40+" .. ns.Money(175) .. "|r", open.cells[9])
    end)
end)
