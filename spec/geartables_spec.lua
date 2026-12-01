-- Tables of gear (UI.md Tables 30, the user 2026-12-01: "Any table showing gear should have an item level column
-- after the gear name"): one column definition, a check every table goes through, and every table of gear today.
local wow = require("spec.wow")

describe("Tables of gear: the item level right after the gear's name (UI.md Tables 30)", function()
    local ns, W
    setup(function()
        wow.install({ layout = true })
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        W = ns.Widgets
    end)

    it("one definition of the column, raw, with its help", function()
        local c = W.ItemLevelColumn("As it was.")
        assert.are.same({ "Item level", "raw", "As it was." }, { c[1], c.kind, c.help[2] })
        assert.is_nil(W.KindProblem(c))
    end)

    it("the check names a table of gear without it, and leaves the other tables alone", function()
        assert.is_truthy(W.GearProblem({ { "Gear", 200 }, { "Bought", 80 } }):find("Item level", 1, true))
        assert.is_truthy(W.GearProblem({ { "Gear", 200 }, { "Type", 40 }, { "Item level", 60 } }))
        assert.is_truthy(W.GearProblem({ { "Gear or band", 200 }, { "Disenchanted", 80 } }))
        assert.is_truthy(W.GearProblem({ { "Piece", 200, gear = true }, { "Bought", 80 } }))
        assert.is_truthy(W.GearProblem({ { "Gear", 200 } }))
        assert.is_nil(W.GearProblem({ { "Gear", 200 }, W.ItemLevelColumn() }))
        assert.is_nil(W.GearProblem({ { "Piece", 200, gear = true }, W.ItemLevelColumn(), { "Bought", 80 } }))
        assert.is_nil(W.GearProblem({ { "Material", 200 }, { "Rate", 80 } }))
        assert.is_nil(W.GearProblem({ { "Band", 200 }, { "Rate", 80 } }))
    end)

    it("every table of gear has it as its second column", function()
        local sets = {
            scan = ns.UI.ViewDefs(ns.UI.VIEWS.deals),
            purchases = ns.LedgerWindow.COLUMNS.purchases, mail = ns.LedgerWindow.COLUMNS.waiting,
            pending = ns.LedgerWindow.COLUMNS.batch,
            reportsGear = ns.Reports.COLUMNS.items, reportsGearSales = ns.Reports.COLUMNS.gearSales,
            bags = ns.DisenchantPanel.BAG_COLS, results = ns.DisenchantPanel.RESULT_COLS,
            breakdownGear = ns.Breakdown.Columns("Gear"),
        }
        local n = 0
        for name, cols in pairs(sets) do
            n = n + 1
            assert.is_true(W.IsGearColumn(cols[1]), name .. ": its first column is not the gear")
            assert.are.equal("Item level", cols[2][1], name)
            assert.is_nil(W.GearProblem(cols), name)
        end
        assert.are.equal(9, n)
        assert.are.equal("Band", ns.Breakdown.Columns("Band")[1][1])
        assert.are_not.equal("Item level", ns.Breakdown.Columns("Band")[2][1])
    end)

    it("a material's By gear rows carry the level as their second cell; the band rows do not", function()
        ns.db.ilvl[7001] = 27
        local src = { { all = 3, gave = 2, units = 5, knownUnits = 5, cost = 1500, known = 2, got = 2000, paid = 1500,
            itemID = 7001 } }
        local gear = ns.Breakdown.Rows(src, 11083, function(s) return "x", s.itemID end, true)
        local band = ns.Breakdown.Rows(src, 11083, function() return "x" end)
        assert.are.equal("27", gear[1].cells[2])
        assert.are.equal(#band[1].cells + 1, #gear[1].cells)
        assert.are.equal(band[1].cells[2], gear[1].cells[3])
    end)

    it("the level of a record: its own, its journal's, its link's, the learned one; a band is none", function()
        ns.db.ilvl[7002] = 31
        assert.are.equal(40, ns.GearLevel({ ilvl = 40, itemID = 7002 }))
        assert.are.equal(35, ns.GearLevel({ j = { ilvl = 35 }, itemID = 7002 }))
        assert.are.equal(31, ns.GearLevel({ itemID = 7002, band = 35 }))
        assert.is_nil(ns.GearLevel({ itemID = 999999, band = 35 }))
        assert.are.equal("31", ns.GearLevelText({ itemID = 7002 }))
        assert.is_truthy(ns.GearLevelText({ itemID = 999999 }):find("-", 1, true))
    end)
end)
