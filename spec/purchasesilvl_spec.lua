-- The Reports' Purchases, History (the user, 2026-11-30: "The purchases tab in reports need a column for the item
-- level after the item name"): Item level right after Gear, the level each disenchant record kept (else the link's,
-- else the one the Scan learned), empty on the totals row, grey "-" when unknown, sorted as a number.
local wow = require("spec.wow")

local GREY_DASH = "|cff808080-|r"

local function load()
    wow.install()
    _G.SalvagerDB = {}
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return ns
end

-- One disenchant of a known price of item `id` at level `ilvl` (nil: the record kept none).
local function disenchant(ns, id, ilvl, cost)
    ns.Ledger.AuctionPurchase(ns.db.ledger, id, cost, cost * 2, time() - 60, nil)
    ns.Ledger.Disenchant(ns.db.ledger, { t = time() - 30, itemID = id, ilvl = ilvl, quality = 2, classID = 4,
        band = 30, got = { [11083] = 1 } }, ns.Ledger.TakePurchase(ns.db.ledger, id), function() return 300 end, 0.05)
end

local function cellsOf(rows, i)
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = r.cells[i] end
    return out
end

describe("The Reports' Purchases History", function()
    it("has Item level right after Gear: the level, empty on the totals, grey - when unknown, sorted as a number", function()
        local ns = load()
        disenchant(ns, 4251, 9, 1000)
        disenchant(ns, 4252, 28, 900)
        disenchant(ns, 4253, 105, 800)
        disenchant(ns, 4254, nil, 700)      -- no level kept, none learned: unknown
        ns.db.ilvl[4254] = nil
        ns.Reports.range = "all"
        ns.Reports.Show()
        ns.Reports.ShowView("gear")
        ns.Reports.gearTab = "history"
        ns.Reports.Refresh()
        assert.are.equal("reports.items", rawget(ns.Reports.list, "columnSet"))
        -- The column: the second, right after the name, a title of its own with help.
        local cols = ns.Reports.list.columns or ns.Reports.list.cols
        local items = {}
        for _, c in ipairs(cols) do items[#items + 1] = c[1] or c.title end
        assert.are.equal("Gear", items[1])
        assert.are.equal("Item level", items[2])
        local rows = ns.Reports.ItemRows()
        assert.are.same({ "Total", "" }, { rows[1].cells[1], rows[1].cells[2] })   -- the totals: no level
        local level = {}
        for i = 2, #rows do level[rows[i].itemID] = rows[i].cells[2] end
        assert.are.same({ [4251] = "9", [4252] = "28", [4253] = "105", [4254] = GREY_DASH }, level)
        -- The level the Scan learned fills a record that kept none.
        ns.db.ilvl[4254] = 61
        local learned
        for _, r in ipairs(ns.Reports.ItemRows()) do if r.itemID == 4254 then learned = r.cells[2] end end
        assert.are.equal("61", learned)
        ns.db.ilvl[4254] = nil
        -- Sorted by the number (9 < 28 < 105, not as text), unknown last both ways, the totals stay first.
        local up = ns.Widgets.SortRows(rows, 2, false)
        assert.are.same({ "", "9", "28", "105", GREY_DASH }, cellsOf(up, 2))
        local down = ns.Widgets.SortRows(rows, 2, true)
        assert.are.same({ "", "105", "28", "9", GREY_DASH }, cellsOf(down, 2))
    end)
end)
