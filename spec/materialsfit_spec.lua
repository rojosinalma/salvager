-- The Materials window is as tall as its rows (the user, 2026-11-29: "the materials popped out window is not sized to
-- fit all items without scrolling"). The client gives sizes back with a rounding error at a UI scale like 0.7
-- (625.9999 for 626): a list that floors its rows from that lost its last row to the scroll bar.
local wow = require("spec.wow")

describe("The Materials window's height", function()
    local ns
    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        ns.db.settings.materialsDataOnly = false
    end)

    local function listOf(f)
        for _, c in ipairs(f._children) do if rawget(c, "getRow") and rawget(c, "count") then return c end end
    end

    it("shows every row without scrolling, also where the client's sizes come back a little short", function()
        ns.UI.pops.PopOut("materials")
        local f = _G.SalvagerMaterialsFrame
        local exact = f.GetHeight
        f.GetHeight = function(self) return exact(self) - 0.0001 end   -- (the client at scale 0.7)
        ns.Materials.Refresh()
        local list = listOf(f)
        assert.is_true(list.count > 1)
        assert.are.equal(#ns.Materials.Rows(), list.count)
        assert.are.equal(0, list.offset)
        assert.is_true(list.atBottom, "the last row needs the scroll bar")
        f.GetHeight = exact
        ns.UI.pops.PutBack("materials", true)
    end)
end)
