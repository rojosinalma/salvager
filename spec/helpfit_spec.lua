-- An open "?" help box follows its window (monkey seed 404, 2026-11-30): the main window's Materials help stayed as
-- wide as the window was when it opened; columns hidden made the window narrower, and the box stood past its left
-- edge (the self-check: "cut text: Materials", "Price: the average of the cheapest 20 un...").
local wow = require("spec.wow")

describe("The help box of a window that gets narrower", function()
    local ns
    setup(function()
        wow.install({ layout = true })
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    it("fits the window again, inside its edges, when the window is laid out (Widgets.PlaceOpenLists)", function()
        local f = CreateFrame("Frame", "SalvagerSpecHelpFit", UIParent)
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 900, -100)
        f:SetSize(700, 400)
        local b = ns.Widgets.HelpButton(f, "Materials", function()
            return { "Price: the average of the cheapest 20 units on the auction house, without your own.",
                "Bags: how many you carry." }
        end)
        b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -40)
        b:Click()
        assert.is_true(b.panel:IsShown())
        assert.are.equal(470, b.panel:GetWidth())
        -- The window gets narrower while the box is open (columns hidden): laid out again, the box fits it.
        f:SetWidth(442)
        ns.Widgets.PlaceOpenLists(f)
        assert.is_true(b.panel:IsShown())
        assert.is_true(b.panel:GetLeft() >= f:GetLeft() - 0.5,
            string.format("the box starts at %.0f, the window at %.0f", b.panel:GetLeft(), f:GetLeft()))
        assert.is_true(b.panel:GetRight() <= f:GetRight() + 0.5)
        assert.are.same({}, ns.Widgets.CutTexts(f))
        b:Click()
    end)

    it("is laid out again by the main window's draw, as its dropdown lists are", function()
        local calls = 0
        local orig = ns.Widgets.PlaceOpenLists
        ns.Widgets.PlaceOpenLists = function(f) if f == _G.SalvagerFrame then calls = calls + 1 end return orig(f) end
        ns.UI.Show()
        ns.UI.ShowView("materials")
        ns.UI.Refresh()
        ns.Widgets.PlaceOpenLists = orig
        assert.is_true(calls > 0)
    end)
end)
