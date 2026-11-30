-- The Limits tab and its pop-out fit their table (0.4.30): every column shows, Weapons: Override with its boxes too,
-- and the window is as wide as the table needs, no wider; also where the client gives a width back a hair short (a UI
-- scale that is not 1: 818.9999 for 819), which left the last column out in the game.
local wow = require("spec.wow")

local function walk(x, fn)
    for _, c in ipairs(x._children) do
        if fn(c) then return c end
        local hit = walk(c, fn)
        if hit then return hit end
    end
end
local function clickTab(text)
    local b = walk(_G.SalvagerFrame, function(c) return rawget(c, "uiKind") == "tab" and tostring(c.text) == text end)
    assert.is_truthy(b, "no tab " .. text)
    b:Click()
end
-- The weapon boxes on show in a list's rows.
local function weaponBoxes(list)
    local n = 0
    for _, row in ipairs(list.rows) do
        local e = rawget(row, "edits") and row.edits.weapon
        if e and e.frame:IsVisible() then n = n + 1 end
    end
    return n
end
local function assertFits(list, f, what)
    assert.are.same({}, list.leftOut, what .. ": columns left out")
    assert.is_true(weaponBoxes(list) > 0, what .. ": no weapon override box on show")
    local need = math.ceil(rawget(list, "neededWidth") + 24)
    local w = f:GetWidth()
    assert.is_true(math.abs(w - need) <= 1, what .. string.format(": %d px wide, the table needs %d", w, need))
end

describe("The Limits tab and window fit their table", function()
    local ns, W, settled

    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        ns.GroupAll(ns.GroupState("limits"), "open")
        W = ns.Widgets
        settled = W.SettledWidth
    end)
    after_each(function() W.SettledWidth = settled end)

    local function short() W.SettledWidth = function(fr) return settled(fr) - 0.01 end end

    for _, case in ipairs({ { "", function() end }, { " (a width a hair short)", short } }) do
        it("in the main window's tab" .. case[1], function()
            case[2]()
            ns.UI.Show()
            clickTab("Scan")
            clickTab("Limits")
            assertFits(ns.UI.limits.list, _G.SalvagerFrame, "tab")
            -- A limit of your own widens the boxes' columns by its x: still all there, the window wider with them.
            local lim = ns.Limits(true)[1].weapon
            ns.SetLimitOverride(lim.quality, lim.classID, lim.band, lim.recommended + 100)
            assertFits(ns.UI.limits.list, _G.SalvagerFrame, "tab with an override")
            ns.SetLimitOverride(lim.quality, lim.classID, lim.band, nil)
            clickTab("Scan")
        end)

        it("in its pop-out" .. case[1], function()
            case[2]()
            ns.UI.Show()
            clickTab("Limits")
            ns.UI.pops.PopOut("limits")
            assertFits(ns.LimitsWindow.list, _G.SalvagerLimitsFrame, "pop-out")
            ns.UI.pops.PutBack("limits", true)
        end)
    end
end)
