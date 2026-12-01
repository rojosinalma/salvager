-- The main window's Limits tab (SDD 158): after Arcane Salvager, the Limits table with its boxes in the main window,
-- its pop-out the Limits window, /salv limits opens it, the saved tab comes back. And "Highest at" / "Lowest at"
-- on the game clock's 12 or 24 hours (Util.FormatHour).
local wow = require("spec.wow")

local function walk(x, fn)
    for _, c in ipairs(x._children) do
        if fn(c) then return c end
        local hit = walk(c, fn)
        if hit then return hit end
    end
end
local function tabTexts()
    local out = {}
    walk(_G.SalvagerFrame, function(c) if rawget(c, "uiKind") == "tab" then out[#out + 1] = tostring(c.text) end end)
    return out
end
local function clickTab(text)
    local b = walk(_G.SalvagerFrame, function(c) return rawget(c, "uiKind") == "tab" and tostring(c.text) == text end)
    assert.is_truthy(b, "no tab " .. text)
    b:Click()
end
-- The money boxes of a list's rows on show.
local function boxesOf(list)
    local n = 0
    for _, row in ipairs(list.rows) do
        for _, e in pairs(rawget(row, "edits") or {}) do if e.frame:IsVisible() then n = n + 1 end end
    end
    return n
end

describe("The main window's Limits tab", function()
    local ns

    setup(function()
        wow.install({ layout = true })   -- (the stand-in measures texts: the columns and their boxes show)
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        ns.GroupAll(ns.GroupState("limits"), "open")   -- (its headings start closed)
    end)

    it("is the fourth tab, after Arcane Salvager", function()
        ns.UI.Show()
        assert.are.same({ "Scan", "Materials", "Arcane Salvager", "Limits" }, tabTexts())
    end)

    it("shows the Limits table with its boxes instead of the window's own list, and remembers the tab", function()
        ns.UI.Show()
        clickTab("Limits")
        assert.are.equal("limits", ns.UI.view)
        assert.are.equal("limits", ns.db.window.view)
        local c = ns.UI.limits
        assert.is_true(c.list:IsVisible())
        assert.is_true(c.bar:IsVisible())
        assert.is_false(ns.UI.listArea:IsVisible())          -- the window's own list
        assert.is_false(ns.UI.materialsBar:IsVisible())
        assert.are.equal(#ns.LimitsWindow.Rows(), c.list.count)
        assert.is_true(boxesOf(c.list) > 0, "no limit box on show")
        assert.is_false(ns.UI.buyTop:IsVisible())             -- no Buy Top here (the user, 2026-12-01), as Arcane Salvager's
        assert.is_false(ns.UI.playButton:IsVisible())
        -- A limit typed in the tab is the scan's: the tab draws it in yellow with its x.
        local lim
        for _, r in ipairs(ns.Limits(true)) do if r.armor then lim = r.armor break end end
        ns.SetLimitOverride(lim.quality, lim.classID, lim.band, lim.recommended + 100)
        ns.UI.Refresh()
        local manual = false
        for _, row in ipairs(c.list.rows) do
            for _, e in pairs(rawget(row, "edits") or {}) do
                if e.frame:IsVisible() and e.limit and e.limit.manual and e.reset:IsShown() then manual = true end
            end
        end
        assert.is_true(manual, "the override in the tab")
        ns.SetLimitOverride(lim.quality, lim.classID, lim.band, nil)
        -- The window is as wide as the Limits table needs.
        local need = rawget(c.list, "neededWidth")
        assert.is_true(_G.SalvagerFrame:GetWidth() >= math.ceil(need + 24) - 1)
        -- The self-check (SDD 120) has nothing to say about the tab: no bloat, no gaps, no cut text.
        for i = 1, #ns.db.log do
            local line = ns.LogText(ns.db.log[i])
            assert.is_nil(line:find("main/limits", 1, true), line)
        end
        clickTab("Scan")
        assert.is_false(c.list:IsVisible())
        assert.is_true(ns.UI.listArea:IsVisible())
    end)

    it("pops out into the Limits window and back; /salv limits opens the main window on it", function()
        ns.UI.Show()
        clickTab("Limits")
        ns.UI.pops.PopOut("limits")
        assert.is_true(_G.SalvagerLimitsFrame:IsShown())
        assert.is_true(ns.LimitsWindow.IsPoppedOut())
        assert.are_not.equal("limits", ns.UI.view)            -- the window shows the first tab still in it
        assert.is_true(boxesOf(ns.LimitsWindow.list) > 0)
        ns.UI.pops.PutBack("limits")
        assert.is_false(_G.SalvagerLimitsFrame:IsShown())
        assert.are.equal("limits", ns.UI.view)
        clickTab("Scan")
        _G.SalvagerFrame:Hide()
        SlashCmdList.SALVAGER("limits")
        assert.is_true(_G.SalvagerFrame:IsShown())
        assert.are.equal("limits", ns.UI.view)
        -- Popped out, the command brings its window to the front.
        ns.UI.pops.PopOut("limits")
        SlashCmdList.SALVAGER("limits")
        assert.is_true(_G.SalvagerLimitsFrame:IsShown())
        ns.UI.pops.PutBack("limits", true)
    end)
end)

describe("The Limits tab saved", function()
    it("comes back on the next load", function()
        wow.install()
        local ns = wow.loadAddon()
        _G.SalvagerDB = { window = { view = "limits" } }
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.UI.Show()
        assert.are.equal("limits", ns.UI.view)
        assert.is_true(ns.UI.limits.list:IsVisible())
    end)
end)

describe("Highest at / Lowest at on the game clock", function()
    local env, ns

    setup(function()
        env = wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.db.settings.materialsDataOnly = false
    end)

    it("formats whole hours as the clock shows them: 04:00 or 4 AM", function()
        local U = ns.Util
        assert.are.equal("04:00", U.FormatHour(4))
        assert.are.equal("23:00", U.FormatHour(23))
        env.cvars.timeMgrUseMilitaryTime = false
        assert.are.equal("4 AM", U.FormatHour(4))
        assert.are.equal("12 AM", U.FormatHour(0))
        assert.are.equal("12 PM", U.FormatHour(12))
        assert.are.equal("9 PM", U.FormatHour(21))
        assert.are.equal("11 PM-2 AM", ns.History.WindowText({ from = 23, to = 2 }))
        env.cvars.timeMgrUseMilitaryTime = true
        assert.are.equal("23:00-02:00", ns.History.WindowText({ from = 23, to = 2 }))
    end)

    it("shows the cells, their hover and the Arcane Salvager tab's in 12 hours on a 12-hour game clock", function()
        local DUST = ns.Data.DUST.vision
        local function hourOf(t) return tonumber(ns.Date("%H", t)) end
        ns.db.history[DUST] = nil
        for t = env.clock - 14 * 86400 + 1, env.clock, 3600 do
            local h = hourOf(t)
            ns.History.Add(ns.db.history, DUST, t, (h >= 18 and h <= 20) and 1100 or ((h >= 4 and h <= 6) and 900 or 1000))
        end
        env.cvars.timeMgrUseMilitaryTime = false
        ns.Fire("SALVAGER_PRICES_DONE")
        local text, from, note = ns.Materials.BestCell(DUST, "high")
        assert.are.equal("|cffffffff6 PM-9 PM|r", text)
        assert.are.equal(18, from)                              -- (it still sorts by the hour)
        assert.is_truthy(note:find("Highest avg at 6 PM-9 PM:", 1, true), note)
        assert.are.equal("|cffffffff4 AM-7 AM|r", (ns.Materials.BestCell(DUST, "low")))
        env.cvars.timeMgrUseMilitaryTime = true
        assert.are.equal("|cffffffff18:00-21:00|r", (ns.Materials.BestCell(DUST, "high")))
    end)
end)
