-- Every Salvager window comes to the front when clicked (the user, 2026-12-02: "The main window should come on top
-- when clicked, just like the others"). The client raises a toplevel frame in its strata on a click: Widgets.Window
-- sets it for every window and pop-out; the main window builds its own frame (UI.lua) and did not.
local wow = require("spec.wow")

describe("Windows come to the front when clicked", function()
    it("the main window, its pop-outs and every other window are toplevel, in one strata", function()
        local env = wow.install({ layout = true })   -- (the frames' strata)
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "PLAYER_LOGIN")
        ns.UI.Show()
        ns.Materials.PopOut()
        ns.Reports.Show()
        ns.LedgerWindow.Show()
        assert.is_true(_G.SalvagerFrame:IsToplevel(), "the main window is not toplevel")
        local windows = 0
        for _, f in ipairs(env.frames) do
            local t = rawget(f, "_template")
            if f.parent == _G.UIParent and type(t) == "string" and t:find("BasicFrameTemplate", 1, true) then
                windows = windows + 1
                assert.is_true(f:IsToplevel(), tostring(rawget(f, "_name")) .. " is not toplevel")
                assert.are.equal("HIGH", f:GetFrameStrata(), tostring(rawget(f, "_name")))
            end
        end
        assert.is_true(windows >= 4, "windows checked: " .. windows)
    end)
end)
