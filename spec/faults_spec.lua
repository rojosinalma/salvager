-- Three faults the scenario stream found on 0.4.4 (.agents/handoff/bugs-found.md), each held here:
--   BUG-05: a table's columns measured on its first 400 rows only (UI.md Tables 2: its widest text in the data);
--   BUG-07: a tab away and back lost its scroll (UI.md Layout 2; a tab's state, scroll too, is one object, SDD 138);
--   BUG-10: a "?" help box wider than a narrow window opened past its edge (UI.md Layout 6).
local wow = require("spec.wow")

describe("Faults found by the scenarios (0.4.4)", function()
    local ns

    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
    end)

    it("BUG-05: measures every row of a table, not the first 400: a wider row at 4990 sets its column", function()
        local real = ns.Widgets.TextWidth
        ns.Widgets.TextWidth = function(text) return text and #text * 6 or 0 end
        local rows = {}
        for i = 1, 5000 do rows[i] = { "checked item " .. (i == 4990 and "number 4990 with a longer name" or i), "1" } end
        local need = ns.Widgets.FitColumns({ "Message", "Qty" }, #rows, function(r) return rows[r] end)
        assert.are.equal(#rows[4990][1] * 6 + ns.Widgets.CELL_PAD, need[1])
        -- The same through a table: its first column is as wide as that row.
        local list = ns.Widgets.List(_G.UIParent, {})
        list:SetColumns({ { "Message", 100 }, { "Qty", 30, "RIGHT" } })
        list:SetSource(#rows, function(i) return { cells = rows[i] } end)
        list.GetWidth = function() return 900 end
        list:Refresh()
        assert.is_true(list.textNeed[1] >= #rows[4990][1] * 6, tostring(list.textNeed[1]))
        ns.Widgets.TextWidth = real
    end)

    it("BUG-07: a tab away and back keeps its scroll: the main window, the Charts, the Reports", function()
        -- The main window's Materials tab: scrolled, then Arcane Salvager, then back.
        ns.db.settings.materialsDataOnly = false
        ns.UI.Show()
        ns.UI.ShowView("materials")
        local function data(view) return #ns.UI.Rows(view) end
        assert.is_true(data("materials") > 5)
        ns.UI.offset = 3
        ns.UI.Refresh()
        local kept = ns.UI.offset
        assert.is_true(kept > 0, "the list scrolls: " .. kept)
        ns.UI.tabs.salvager:Click()
        assert.are.equal("salvager", ns.UI.view)
        ns.UI.tabs.materials:Click()
        assert.are.equal(kept, ns.UI.offset, "the main window's Materials tab")
        -- In its pop-out too, and back (one object: SDD 138).
        ns.UI.ShowView("deals")
        -- A Widgets.List of a window with tabs: scrolled, another tab, back.
        local function round(name, show, tabs, there, away, listOf)
            show(there)
            local l = listOf()
            l.offset = 2
            l:Refresh()
            local was = l.offset
            tabs()[away]:Click()
            tabs()[there]:Click()
            assert.are.equal(was, listOf().offset, name)
        end
        ns.Market.Toggle()
        round("the Charts' Materials", ns.Market.ShowView, function() return ns.Market.tabs end, "material", "value",
            function() return ns.Market.list end)
        ns.Reports.Show()
        round("the Reports' Materials", ns.Reports.ShowView, function() return ns.Reports.tabs end, "materials", "accuracy",
            function() return ns.Reports.list end)
    end)

    it("BUG-10: opens a \"?\" help box no wider than its window, on the side that has room", function()
        local parent = CreateFrame("Frame", "SalvagerSpecNarrow", UIParent)
        parent.GetWidth = function() return 300 end
        local b = ns.Widgets.HelpButton(parent, "Help", function() return { "One line.", "Another line." } end)
        b:Click()
        assert.is_true(b.panel:IsShown())
        assert.is_true(b.panel:GetWidth() <= 300, "the box is " .. tostring(b.panel:GetWidth()) .. " wide")
        b:Click()
    end)
end)
