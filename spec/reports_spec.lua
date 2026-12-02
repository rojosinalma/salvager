-- Stream F (2026-11-28): the Ledger's Sales titles each or total with Profit each (item 12). (Accuracy's SV/EV % and
-- its section of gear bought under a pricing fault went with the Accuracy's move to the Reports: accuracy_spec.lua.)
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
        assert.are.same({ "Material", "Status", "Time left", "Price each", "Price total", "Net you get", "Cost total",
            "Expected profit total", "Avg expected profit each" }, titles(cols.listed))
        -- Not sold yet: expected, never "actual" (values audit 14); the keys of the Actual ones (saved columns, sort).
        for i, key in pairs({ [8] = "Profit total", [9] = "Profit each" }) do
            assert.are.equal("estimate", cols.listed[i].kind)
            assert.is_truthy(cols.listed[i].formula:find("%S"))
            assert.are.equal(key, cols.listed[i].key)
            assert.are.equal(key, cols.paid[i - 1].key)
        end
        -- The Sold table and the History in the user's order (2026-11-29), no You get / You got.
        assert.are.same({ "Material", "Sold", "Time left", "Cost total", "Price total", "Price each", "Actual profit total",
            "Avg actual profit each" }, titles(cols.paid))
        assert.are.same({ "Material", "Sold", "Collected", "Cost total", "Price total", "Price each", "Actual profit total",
            "Avg actual profit each" }, titles(cols.history))
        for _, set in ipairs({ cols.listed, cols.paid, cols.history }) do
            for i = 4, #set do
                local c = set[i]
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
        -- An open auction: the profit it would make, and each, grey: expected, not sold yet (SDD 159).
        ns.Ledger.AddStock(L, DUST, 20, 20 * 300)
        ns.db.listings.rows = { { itemID = DUST, qty = 20, each = 500, commodity = true, t = t } }
        local open = ns.LedgerWindow.ListingRows()[1]
        assert.are.equal(9, #open.cells)
        assert.are.equal("|cff808080+" .. ns.Money(3500) .. "|r", open.cells[8])   -- 20 x 500 x 0.95 - 20 x 300
        assert.are.equal("|cff808080+" .. ns.Money(175) .. "|r", open.cells[9])
        assert.is_truthy(open.hover:find("expected", 1, true))
    end)
end)
