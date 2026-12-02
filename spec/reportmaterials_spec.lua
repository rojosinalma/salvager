-- Reports, Sales > Materials (audit finding 7, the user 2026-12-02): one rule for units sold with no known cost, as in
-- the Gold statement: they have no profit, their net is in no column (the row's hover says it), so in every row
-- Net you got - Cost total - Deposits lost total = Actual profit total.
local wow = require("spec.wow")

local DUST, ESSENCE = 11083, 11082

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("The Reports' Sales > Materials", function()
    it("leaves the net of units with no known cost out of Net you got and the profit, on the hover", function()
        wow.install()
        local now = time()
        _G.SalvagerDB = { ledger = { sales = {
            -- 3 units, 1 with no known cost: net 900, 600 of it known, cost 200, profit 400.
            { t = now - 60, id = DUST, count = 3, net = 900, cost = 200, untracked = 1, netUntracked = 300, profit = 400 },
            { t = now - 30, id = DUST, count = 0, net = -15, cost = 0, untracked = 0, netUntracked = 0, profit = -15,
                lost = "expired" },
            -- Every unit with no known cost: nothing known, "-".
            { t = now - 60, id = ESSENCE, count = 2, net = 500, cost = 0, untracked = 2, netUntracked = 500, profit = 0 },
        } }, windows = { reports = { view = "materials", salesTab = "materials", range = "all" } } }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.Reports.Show()
        local function m(c) return plain(ns.MoneyColumn(c, "column")) end
        local rows, by = ns.Reports.MaterialRows(), {}
        for _, r in ipairs(rows) do if r.itemID then by[r.itemID] = r end end
        local function money(r) return { plain(r.cells[4]), plain(r.cells[5]), plain(r.cells[6]), plain(r.cells[7]) } end
        assert.are.same({ m(600), m(200), m(-15), "+" .. m(385) }, money(by[DUST]))
        assert.is_truthy(by[DUST].hover:find("1 unit sold with no known cost: net " .. ns.Money(300, "raw"), 1, true))
        assert.are.same({ "-", "-", "-", "-" }, money(by[ESSENCE]))
        assert.is_truthy(by[ESSENCE].hover:find("2 units sold with no known cost", 1, true))
        -- The totals: the same rule, the units with no known cost on its hover.
        assert.are.same({ m(600), m(200), m(-15), "+" .. m(385) }, money(rows[1]))
        assert.is_truthy(rows[1].tip[2]:find("3 units sold with no known cost: net " .. ns.Money(800, "raw"), 1, true))
    end)
end)
