-- Every plain table cell has its own colour code, white (SDD 142c, UI.md Tables 2): the client's reused font string
-- drew a plain cell in the colour of the text it drew before (SDD 132h, 139c: five tables fixed one by one). Here in
-- Tables.lua for every table: a list's cells, its live cells, a card's cells.
local wow = require("spec.wow")

describe("A plain cell draws in its own colour (SDD 142c)", function()
    local ns, W

    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        W = ns.Widgets
    end)

    local function code(fs) return (tostring(fs:GetText() or ""):match("^|c(%x%x%x%x%x%x%x%x)") or "none"):lower() end

    it("a list's cell, after a coloured text in the same font string", function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(400, 200)
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        local list = W.List(f, { rowHeight = 20 })
        list:SetAllPoints()
        list:SetColumns({ { "Name", 100, "LEFT" }, { "Age", 60, "RIGHT" } })
        local rows = { { cells = { "Vision Dust", "|cffff8000" .. "3 days|r" } } }
        list:SetSource(1, function(i) return rows[i] end)
        list:Refresh()
        assert.are.equal("ffff8000", code(list.rows[1].cells[2]))
        rows[1] = { cells = { "Vision Dust", "10 min" } }
        list:Refresh()
        assert.are.equal("ffffffff", code(list.rows[1].cells[2]))
        assert.are.equal("ffffffff", code(list.rows[1].cells[1]))
        -- A live cell (a countdown) too.
        rows[1] = { cells = { "Vision Dust", "|cff808080-|r" }, live = { [2] = function() return "5 min", 300 end } }
        list:Refresh()
        list.RefreshLive()
        assert.are.equal("ffffffff", code(list.rows[1].cells[2]))
        -- (A cell that has its own code keeps it; an empty one stays empty.)
        rows[1] = { cells = { "|cff808080Unknown|r", "" } }
        list:Refresh()
        assert.are.equal("ff808080", code(list.rows[1].cells[1]))
        assert.are.equal("", list.rows[1].cells[2]:GetText())
    end)
end)
