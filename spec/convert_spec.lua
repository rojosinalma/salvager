-- Essence conversions only move units and their cost (the user, 2026-12-02: "when transforming greater essences into
-- lesser or vice versa, they are not counted as new entries, they were just transformed so the cost and profit should
-- not be counted as new items"): a split and a combine through the bags leave every total as it was.
local wow = require("spec.wow")

local GREATER, LESSER = 16203, 16202   -- Greater and Lesser Eternal Essence
local DUST = 16204                     -- Illusion Dust

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function load(db)
    local env = wow.install()
    _G.SalvagerDB = db
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return env, ns
end

-- A ledger as the user's: greater essences from disenchants with a known cost (a band pool), sales of them, a dust.
local function ledger(now)
    return {
        prices = { [GREATER] = { p = 35500, t = now }, [LESSER] = { p = 12065, t = now }, [DUST] = { p = 1520, t = now } },
        ledger = {
            jointCost = 1, doubleSalesFixed = 2, other = 0,
            stock = {},
            disenchants = {},
            purchases = { [15238] = { { each = 50698, t = now - 7200 } } },
        },
    }
end

-- Every total a conversion must leave alone, as the windows show them.
local function totals(ns)
    local R, L = ns.Reports, ns.db.ledger
    R.range = "all"
    local out = {}
    local b = ns.Ledger.Books(L)
    out.books = string.format("paid %d bought %d other %d sold %d stock %d crafted %d off %d", b.paid, b.bought,
        b.other, b.sold, b.stock, b.crafted, b.off)
    local sv = ns.Gold.Stock()
    out.stockValue, out.stockCost = sv.v, sv.c
    out.records = string.format("%d disenchants, %d sales, %d material buys", #L.disenchants, #L.sales,
        #(L.matBuys or {}))
    local p = ns.Ledger.Profits(L)
    out.profits = string.format("n %d paid %d value %d sold %d", p.total.n, p.total.paid, p.total.value, p.total.sold)
    local m = R.MaterialRows()[1].cells
    -- Got, Sold, Net, Cost, Deposits lost, Profit, (Held, Listed: units of either form), Expected value.
    out.materials = table.concat({ plain(m[2]), plain(m[3]), plain(m[4]), plain(m[5]), plain(m[6]), plain(m[7]),
        plain(m[10]) }, " | ")
    for _, r in ipairs(R.StatementRows()) do
        if r.cells and plain(r.cells[1]) == "Total" then out.statement = plain(r.cells[2]) end
    end
    local g = 0
    for _, x in ipairs(ns.Ledger.GearSales(L)) do g = g + (x.adv or 0) end
    out.gearSales = math.floor(g + 0.5)
    return out
end

describe("Essence conversions", function()
    local env, ns, now
    before_each(function()
        local t = os.time()
        local db = ledger(t)
        env, ns = load(db)
        now = time()
        local L = ns.db.ledger
        -- 4 greater from a disenchant with its purchase (a band pool), 3 of them sold later; 2 greater from one of no
        -- known cost; and 6 lesser in the bags the ledger has no record of.
        local link = "|cff1eff00|Hitem:15238::::::::40:::::|h[Warlord's Axe]|h|r"
        env.items[15238] = { name = "Warlord's Axe", quality = 2, ilvl = 46, req = 41, classID = 2 }
        ns.Ledger.Disenchant(L, { t = now - 3600, link = link, itemID = 15238, quality = 2, classID = 2, band = 50,
            got = { [GREATER] = 4, [DUST] = 2 } }, ns.Ledger.TakePurchase(L, 15238), ns.PriceOf, 0.05)
        ns.Ledger.Disenchant(L, { t = now - 3000, link = link, itemID = 15238, quality = 2, classID = 2, band = 50,
            got = { [GREATER] = 2 } }, nil, ns.PriceOf, 0.05)
        ns.Ledger.Sell(L, GREATER, 1, 35500, 1775, now - 1800)
        env.bags[GREATER], env.bags[LESSER], env.bags[DUST] = 5, 6, 2
        wow.fire(ns, "BAG_UPDATE_DELAYED")   -- (the first look)
        wow.tick(ns, 3)
    end)

    local function bags(g, l)
        env.bags[GREATER], env.bags[LESSER] = g, l
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 3)
    end

    it("split and combined both ways leave every total as it was", function()
        local s = ns.db.ledger.stock
        local before = totals(ns)
        assert.are.same({ 5, 2 }, { s[GREATER].qty, s[GREATER].unknown })
        -- Two greater split into six lesser: their units and cost move, nothing else.
        bags(3, 12)
        assert.are.same({ 6, 0 }, { s[LESSER].qty, s[LESSER].unknown })
        assert.are.same({ 3, 2 }, { s[GREATER].qty, s[GREATER].unknown })
        assert.are.same(before, totals(ns))
        -- Twelve lesser combined into four greater: only the six of them the ledger holds become two greater; the six
        -- with no record make none in the ledger (before the fix of 2026-12-02 they came in as two new greater of no known cost).
        bags(7, 0)
        assert.is_nil(s[LESSER])
        assert.are.same({ 5, 2 }, { s[GREATER].qty, s[GREATER].unknown })
        assert.are.same(before, totals(ns))
        -- One greater of no known cost split and back: no cost appears, nothing moves.
        bags(6, 3)
        bags(7, 0)
        assert.are.same(before, totals(ns))
        local lines = {}
        for _, e in ipairs(ns.db.log) do if e.cat == "ledger" then lines[#lines + 1] = e.msg end end
        assert.is_truthy(table.concat(lines, "\n"):find("2 of the new units stay out of the ledger", 1, true))
    end)

    it("value an essence at the better of its forms, so the stock's value does not move with a conversion", function()
        local v = ns.Model.StockUnitValue
        local opts = ns.ValueOptions()
        local g, l = ns.Model.UnitValue(GREATER, ns.PriceOf, opts), ns.Model.UnitValue(LESSER, ns.PriceOf, opts)
        assert.are.equal(math.max(g, 3 * l), v(GREATER, ns.PriceOf, opts))
        assert.are.equal(math.max(l, g / 3), v(LESSER, ns.PriceOf, opts))
        assert.are.equal(ns.Model.UnitValue(DUST, ns.PriceOf, opts), v(DUST, ns.PriceOf, opts))
    end)
end)

describe("Conversions before the fix of 2026-12-02, repaired on load", function()
    local function db(now)
        local d = ledger(now)
        -- As the user's data of 2026-12-01: 3 greater of no known cost made by combining 9 lesser with no record.
        d.ledger.stock = { [GREATER] = { qty = 32, cost = 1320138, unknown = 3 } }
        d.sessions = { snaps = { { t = now - 9000, v = 900000, c = 1320138 }, { t = now - 600, v = 1000000, c = 1320138 } },
            list = {} }
        d.log = {}
        for i, u in ipairs({ 0, 3, 3, 3 }) do
            d.log[#d.log + 1] = { t = now - 5000 + i, cat = "ledger", lvl = "INFO", msg = "converted 3x Lesser Eternal "
                .. "Essence into 1x Greater Eternal Essence, cost moved 0c",
                kv = { from = LESSER, fromQty = 3, to = GREATER, toQty = 1, unknown = u, cost = u == 0 and 45522 or 0 } }
        end
        return d
    end

    it("take the units they made out of nothing out of the stock, once, with no cost moved", function()
        local _, ns = load(db(os.time()))
        local s = ns.db.ledger.stock[GREATER]
        assert.are.same({ 29, 1320138, 0 }, { s.qty, s.cost, s.unknown })
        assert.are.equal(ns.Ledger.CONVERT_REPAIR, ns.db.ledger.convertFixed)
        -- The snapshot after the first of them loses their value (no session's change in the stock moves), the one
        -- before stays.
        local value = math.floor(ns.StockUnitValue(GREATER) * 3)
        assert.are.same({ 900000, 1000000 - value }, { ns.db.sessions.snaps[1].v, ns.db.sessions.snaps[2].v })
        local found
        for _, e in ipairs(ns.db.log) do
            if tostring(e.msg):find("^conversions booked 3x Greater Eternal Essence") then found = e end
        end
        assert.is_truthy(found)
        assert.are.equal(3, found.kv.units)
        -- Once: a second load changes nothing.
        local again = ns.Ledger.FixConversions(ns.db.ledger, ns.db.log)
        assert.are.same({}, again)
        assert.are.equal(29, s.qty)
    end)

    it("never take a unit with a cost, and leave a new ledger alone", function()
        local d = db(os.time())
        d.ledger.stock[GREATER] = { qty = 30, cost = 1320138, unknown = 1 }
        local _, ns = load(d)
        assert.are.same({ 29, 0 }, { ns.db.ledger.stock[GREATER].qty, ns.db.ledger.stock[GREATER].unknown })
        local fresh = ns.Ledger.Init({})
        assert.are.equal(ns.Ledger.CONVERT_REPAIR, fresh.convertFixed)
    end)
end)
