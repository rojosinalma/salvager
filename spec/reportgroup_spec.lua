-- Reports: group by item or date (the user, 2026-12-01: "In sales, materials and gear subtabs should have the option
-- to group by date or item"; "In purchases tab rename history to gear and move it to be the first subtab, bands
-- second. Make the gear subtab groupable by item or date").
local wow = require("spec.wow")

local DUST = 11083

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function firsts(rows)
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = plain(r.cells[1]) end
    return out
end

local function load(windows)
    local env = wow.install()
    local now = time()
    local function d(dt, id, cost, qty, val)
        return { t = now - dt, itemID = id, link = "[Gear " .. id .. "]", ilvl = 30, quality = 2, classID = 4, band = 30,
            cost = cost, costKnown = true, got = { [DUST] = qty }, vals = { [DUST] = val } }
    end
    _G.SalvagerDB = { ledger = { disenchants = {
        d(40 * 86400, 1, 100, 1, 300), d(40 * 86400 + 60, 1, 100, 1, 300),   -- one day, the same gear twice
        d(3 * 86400, 2, 100, 2, 600),
        d(3600, 1, 100, 1, 300),
    }, sales = { { t = now - 2 * 86400, id = DUST, count = 3, net = 600, cost = 200, profit = 400, untracked = 0 },
        { t = now - 60, id = DUST, count = 2, net = 400, cost = 100, profit = 300, untracked = 0 } } },
        windows = { reports = windows or { view = "materials", range = "all" } } }
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    ns.Reports.Show()
    return env, ns, now
end

--- Opens every date heading of the table on show, then its rows.
local function opened(ns, fn, id)
    ns.GroupAll(ns.GroupState(id), "open")
    fn()
    return fn()
end

describe("The Reports' Group by", function()
    it("Purchases: Gear (History before) is the first subtab and the one a new install opens, Bands the second", function()
        local _, ns = load()
        local R = ns.Reports
        R.tabs.gear:Click()
        local names = {}
        for _, b in ipairs(R.bars.gear.items) do names[#names + 1] = b:GetText() end
        assert.are.same({ "Gear", "Bands" }, names)
        assert.is_true(R.gearTabs.history.selected)
        assert.are.equal("reports.items", rawget(R.list, "columnSet"))
        assert.are.equal("gear.history", R.SearchKey())                      -- its search of before
    end)

    it("shows on Sales' Gear and Materials and Purchases' Gear only, Item first, and is kept per view", function()
        local _, ns = load()
        local R = ns.Reports
        local function shown() return R.bars.groupDrop:IsShown() end
        R.tabs.materials:Click()
        assert.are.same({ "sales.gear", true, "item" }, { R.GroupKey(), shown(), R.Group() })
        R.salesTabs.materials:Click()
        assert.are.same({ "materials", true }, { R.GroupKey(), shown() })
        R.SetGroup("date")
        assert.are.equal("date", ns.db.windows.reports.group.materials)
        R.salesTabs.auctions:Click()
        assert.is_false(shown())
        R.tabs.gear:Click()
        assert.are.same({ "gear.history", true, "item" }, { R.GroupKey(), shown(), R.Group() })   -- its own choice
        R.gearTabs.bands:Click()
        assert.is_false(shown())
        R.tabs.materials:Click()
        R.salesTabs.materials:Click()
        assert.are.equal("date", R.Group())
    end)

    it("Purchases' Gear by date: year, month and day headings with their sums, the days closed at first", function()
        local _, ns, now = load({ view = "gear", gearTab = "history", range = "all", group = { ["gear.history"] = "date" } })
        local R = ns.Reports
        local rows = R.ItemRows()
        assert.are.equal("Total", plain(rows[1].cells[1]))
        assert.are.equal("4", plain(rows[1].cells[3]))
        for _, r in ipairs(rows) do if r.depth == 3 then error("a day is open at first") end end
        rows = opened(ns, R.ItemRows, "reports.items.date")
        local days, pieces = 0, 0
        for _, r in ipairs(rows) do
            if r.group and r.depth == 2 then days = days + 1 end
            if not r.group and r.depth == 3 then pieces = pieces + tonumber(plain(r.cells[3])) end
        end
        assert.are.same({ 3, 4 }, { days, pieces })                           -- three days; the gear twice in one day: one row
        -- The newest day first; a heading only its own part of the date, the full date on its hover.
        local day = ns.Util.FormatDate(now - 3600)
        assert.are.equal(day:sub(1, 4), plain(rows[2].cells[1]))
        assert.are.equal(tostring(tonumber(day:sub(9, 10))), plain(rows[4].cells[1]))
        assert.are.equal(day, rows[4].tip[1])
        assert.are.equal("[Gear 1]", plain(rows[5].cells[1]))
        -- Back by item: the table of before.
        R.SetGroup("item")
        local names = firsts(R.ItemRows())
        table.sort(names)
        assert.are.same({ "Total", "[Gear 1]", "[Gear 2]" }, names)
    end)

    it("Sales' Gear by date: each day's gear under its day, the totals as by item", function()
        local _, ns = load({ view = "materials", salesTab = "gear", range = "all" })
        local R = ns.Reports
        local total = R.GearSalesRows()[1].cells
        R.SetGroup("date")
        local rows = opened(ns, R.GearSalesRows, "reports.gearSales.date")
        assert.are.same(total, rows[1].cells)
        local n = 0
        for _, r in ipairs(rows) do if not r.group and r.depth == 3 then n = n + tonumber(plain(r.cells[3])) end end
        assert.are.equal(4, n)
        assert.are.equal("reports.gearSales", rawget(R.list, "columnSet"))
    end)

    it("Sales' Materials by date: got at the disenchant's day, sold at the sale's; held and listed only in the totals",
        function()
        local _, ns = load({ view = "materials", salesTab = "materials", range = "all" })
        local R = ns.Reports
        local total = R.MaterialRows()[1].cells
        R.SetGroup("date")
        local rows = opened(ns, R.MaterialRows, "reports.materials.date")
        assert.are.same(total, rows[1].cells)
        local got, sold = 0, 0
        for _, r in ipairs(rows) do
            if not r.group and r.depth == 3 then
                got, sold = got + tonumber(r.cells[2]), sold + tonumber(r.cells[3])
                assert.are.same({ "", "", "" }, { r.cells[8], r.cells[9], r.cells[10] })
            end
        end
        assert.are.same({ 5, 5 }, { got, sold })
    end)
end)
