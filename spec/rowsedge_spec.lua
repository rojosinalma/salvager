-- No row over its table's border (the user, 2026-12-02: "Some tabes seem to have their rows outside of the table
-- limits"): a Widgets.List row starts at the table's left edge, and its opaque backgrounds (the heading strips and the
-- light stripes under them) covered the table's 1 px border there and at the bottom, so the rows read as outside the
-- table. Its backgrounds start 1 px in, the rows end over the bottom border, and the self-check
-- (Widgets.RowsOverEdge, in Widgets.CheckLayout) says so for any table where one does not.
local wow = require("spec.wow")

describe("Rows inside their table's border", function()
    local ns, W

    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        W = ns.Widgets
    end)

    local function table_(n)
        local list = W.List(UIParent, { rowHeight = 22 })
        list:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
        list:SetSize(400, 22 + 22 * n)
        list:SetColumns({ { "Band", 100, kind = "raw" }, { "Disenchanted", 80, kind = "raw" } }, "spec.rowsedge")
        local rows = { { cells = { "Armor", "3" }, group = true } }
        for i = 2, n do rows[i] = { cells = { "1-" .. i, tostring(i) }, indent = 22 } end
        list:SetSource(#rows, function(i) return rows[i] end)
        list:Refresh()
        return list
    end

    it("draws no row's background over the border: left, right or bottom", function()
        local list = table_(6)
        local shown = 0
        for _, row in ipairs(list.rows) do if row:IsShown() and row.data then shown = shown + 1 end end
        assert.is_true(shown >= 5)
        assert.is_number(list:GetLeft())   -- (placed: the check measures)
        assert.is_nil(W.RowsOverEdge(list))
    end)

    it("is found by the self-check where a row's background covers the border", function()
        local list = table_(4)
        local row = list.rows[1]
        row.headStrip:ClearAllPoints()
        row.headStrip:SetAllPoints()   -- (as before 2026-12-02: from the row's left edge, over the border)
        assert.are.equal("1 rows (first: left)", W.RowsOverEdge(list))
    end)
end)
