-- The main window's Materials and Arcane Salvager tabs showed one row on their first view, all of them after a scroll
-- or a pop-out (the user, 2026-11-29, 0.4.15). The client gives a list's GetHeight() 0 before it first places it, and
-- the height of its old anchors for a frame after a tab change; the rows that fit were read from it. The stand-in
-- here answers as the client does.
local wow = require("spec.wow")

describe("The first view of a tab shows every row that fits (the user, 2026-11-29)", function()
    local env, ns

    setup(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.db.settings.materialsDataOnly = false
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = { p = 1234, t = env.clock - 60 } end
    end)

    local function shownRows()
        local n = 0
        for _, row in ipairs(ns.UI.list.tableParts.rows) do if row:IsShown() and row.item then n = n + 1 end end
        return n
    end
    --- The rows the view has, and the rows that fit once the list is placed (a scroll draws them).
    local function settled()
        ns.UI.Refresh()
        return shownRows()
    end
    --- Makes the list's GetHeight() answer `h` (nil: as placed) and opens the window again on `view`.
    local function reopen(view, h)
        local list = ns.UI.list
        _G.SalvagerFrame:Hide()
        ns.db.window.view = view
        ns.UI.view = view
        rawset(list, "GetHeight", h and function() return h end or nil)
        ns.UI.Show()
        local n = shownRows()
        rawset(list, "GetHeight", nil)
        return n
    end

    for _, view in ipairs({ "materials", "salvager" }) do
        it(view .. ": the window's first show, its list not placed yet (height 0)", function()
            ns.UI.Show()
            ns.UI.ShowView(view)
            local want = settled()
            assert.is_true(want > 1, view .. ": only " .. want .. " rows once placed")
            assert.are.equal(want, reopen(view, 0))
        end)

        it(view .. ": a tab change, its list's height still the Gear tab's", function()
            ns.UI.Show()
            ns.UI.ShowView("deals")
            local gearH = ns.UI.list:GetHeight()
            ns.UI.ShowView(view)
            local want = settled()
            ns.UI.ShowView("deals")
            rawset(ns.UI.list, "GetHeight", function() return gearH end)
            ns.UI.ShowView(view)
            local n = shownRows()
            rawset(ns.UI.list, "GetHeight", nil)
            assert.are.equal(want, n)
        end)
    end

    it("the Materials window's first show, its list not placed yet (height 0)", function()
        ns.Materials.PopOut()
        local f = _G.SalvagerMaterialsFrame
        local list
        for _, c in ipairs(f._children) do if rawget(c, "columnSet") == "materials" then list = c end end
        local function shown()
            local n = 0
            for _, row in ipairs(list.rows) do if row:IsShown() and row.data then n = n + 1 end end
            return n
        end
        ns.Materials.Refresh()
        local want = shown()
        assert.is_true(want > 1)
        rawset(list, "GetHeight", function() return 0 end)
        ns.Materials.Refresh()
        local n = shown()
        rawset(list, "GetHeight", nil)
        assert.are.equal(want, n)
        ns.Materials.PutBack()
    end)
end)
