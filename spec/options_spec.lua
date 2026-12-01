local wow = require("spec.wow")

-- The Options in seven tabs (SDD 133): every setting in its tab, a row each (name, control, a grey line), sliders whose
-- last step is "Unlimited", the log's and the archive's bounds following them, the sizes on the Data tab, the game's
-- AddOns panel with the same tabs, and no top text.

local DUST = 11083

local function load()
    local env = wow.install({ layout = true })
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return env, ns
end

local function texts(frame, out)
    out = out or {}
    for _, r in ipairs(frame._regions or {}) do
        if r.kind == "FontString" and r:IsVisible() and (rawget(r, "text") or "") ~= "" then out[#out + 1] = r.text end
    end
    for _, c in ipairs(frame._children or {}) do texts(c, out) end
    return out
end

local function has(list, text)
    for _, t in ipairs(list) do if t == text then return true end end
    return false
end

local function tab(panel, key) panel.tabs[key]:Click() return panel.pages[key] end

-- The settings each tab has, by the names of their rows (the brief of 2026-11-28).
local ROWS = {
    scanning = { "Required level", "Rest between Live rounds", "Play, Live: deals wait before the next look (seconds)",
        "Full round every", "Scan prices again after",
        "Price from the cheapest" },
    buying = { "Starting odds", "Highlight returns from" },
    disenchant = { "Quality", "Gear", "Item level", "Open by itself" },
    windows = { "Times shown in", "Tooltips show", "Open with the auction house", "Reopen windows", "Minimap button", "Mini panel" },
    macros = { "Macros" },
    integrations = { "TradeSkillMaster", "Material prices from TSM" },
    data = { "Log lines kept", "Days kept in full", "Estimated size", "Backup", "History" },
}

describe("The Options (SDD 133)", function()
    local env, ns, win
    setup(function()
        env, ns = load()
        ns.Options.Open()
        win = _G.SalvagerOptionsFrame
    end)

    it("has seven tabs, each with its settings, one page shown at a time", function()
        local keys = {}
        for _, t in ipairs(ns.Options.TABS) do keys[#keys + 1] = t[2] end
        assert.are.same({ "Scanning", "Buying", "Disenchant", "Windows", "Macros", "Integrations", "Data" }, keys)
        for key, names in pairs(ROWS) do
            local page = tab(win, key)
            assert.is_true(page:IsVisible(), key)
            for other, p in pairs(win.pages) do if other ~= key then assert.is_false(p:IsVisible(), other) end end
            local shown = texts(page)
            for _, name in ipairs(names) do assert.is_true(has(shown, name), key .. ": " .. name) end
            -- Each row: its name, then a grey line under it.
            for _, it in ipairs(page.items) do
                if it.label then
                    assert.is_true(#it.hints >= 1, it.label.text)
                    assert.are.equal("GameFontDisableSmall", it.hints[1].template, it.label.text)
                end
            end
            -- The controls in one column.
            local x
            for _, it in ipairs(page.items) do
                if it.control then
                    local p = it.control.points[1]
                    x = x or p[4]
                    assert.are.equal(x, p[4], key .. ": " .. it.label.text)
                end
            end
        end
    end)

    it("has no line about what the addon is, in the window and in the game's panel", function()
        for _, f in ipairs({ win, _G.SalvagerOptionsPanel }) do
            for _, fr in ipairs(env.frames) do
                for _, r in ipairs(fr._regions or {}) do
                    if (rawget(r, "text") or ""):find("Disenchant trading", 1, true) then
                        error("the top text is still there: " .. tostring(f))
                    end
                end
            end
        end
    end)

    it("remembers its tab, and is as wide and as tall as the tab on show", function()
        local data = tab(win, "data")
        assert.are.equal("data", ns.db.windows.options.tab)
        assert.is_true(math.abs(win:GetWidth() - math.max(ns.Widgets.ControlsWidth(win), data.need + 24)) < 1)
        local tall = win:GetHeight()
        tab(win, "buying")
        assert.is_true(win:GetHeight() < tall)
    end)

    it("sliders: the last step is Unlimited (0), the first the least; the value shows next to the bar", function()
        local page = tab(win, "data")
        local log, days = page.logSlider, page.daySlider
        log:Pick(#log.values)
        assert.are.equal(0, ns.db.settings.logLines)
        assert.are.equal("Unlimited", log.valueText.text)
        log:Pick(1)
        assert.are.equal(500, ns.db.settings.logLines)
        assert.are.equal("500", log.valueText.text)
        log:Pick(log.StepOf(5000))
        assert.are.equal(5000, ns.db.settings.logLines)
        assert.are.equal("5000", log.valueText.text)
        days:Pick(#days.values)
        assert.are.equal(0, ns.db.settings.fullDays)
        assert.are.equal("Unlimited", days.valueText.text)
        days:Pick(1)
        assert.are.equal(7, ns.db.settings.fullDays)
        days:Pick(days.StepOf(30))
        assert.are.equal(30, ns.db.settings.fullDays)
        -- A drag through the steps saves once, when it is let go.
        local saves = 0
        local before = #ns.db.log
        log.scripts.OnMouseDown(log)
        log:SetValue(1) log:SetValue(2) log:SetValue(3)
        assert.are.equal(5000, ns.db.settings.logLines)
        log.scripts.OnMouseUp(log)
        assert.are.equal(2000, ns.db.settings.logLines)
        for i = before + 1, #ns.db.log do if ns.db.log[i].cat == "options" then saves = saves + 1 end end
        assert.are.equal(1, saves)
        log:Pick(log.StepOf(5000))
        -- The other ends: Never, Off.
        local scan = tab(win, "scanning").sliders.rescan
        scan:Pick(#scan.values)
        assert.are.same({ 0, "Never" }, { ns.db.settings.priceRescan, scan.valueText.text })
        scan:Pick(scan.StepOf(10))
        local high = tab(win, "buying").sliders.high
        high:Pick(1)
        assert.are.same({ 0, "Off" }, { ns.db.settings.highlightReturn, high.valueText.text })
        high:Pick(high.StepOf(50))
        assert.are.equal(50, ns.db.settings.highlightReturn)
    end)

    it("shows a value saved off the steps as it is, on the nearest step", function()
        ns.db.settings.liveInterval = 7
        ns.db.settings.priceUnits = 23
        local page = tab(win, "scanning")
        ns.Options.Refresh()
        assert.are.equal("7 s", page.sliders.live.valueText.text)
        assert.are.equal("23 units", page.sliders.units.valueText.text)
        assert.are.equal(page.sliders.units.StepOf(25), page.sliders.units:GetValue())
        ns.db.settings.priceUnits = 20
        ns.Options.Refresh()
    end)

    it("sets how long the deals of a Live round wait before the next look (findLife, SDD 142d)", function()
        assert.are.equal(30, ns.db.settings.findLife)
        local page = tab(win, "scanning")
        local life = page.sliders.life
        assert.are.same({ 10, 120 }, { life.values[1], life.values[#life.values] })
        assert.are.equal("30 s", life.valueText.text)
        assert.is_true(has(texts(page), "While a round's deals wait in the Scan List, no new looks go out this long or "
            .. "until you buy them."))
        life:Pick(#life.values)
        assert.are.equal(120, ns.db.settings.findLife)
        life:Pick(1)
        assert.are.equal(10, ns.db.settings.findLife)
        life:Pick(life.StepOf(30))
        assert.are.equal(30, ns.db.settings.findLife)
    end)

    it("keeps the log at Log lines kept, and all of it at Unlimited", function()
        ns.db.settings.logLines = 500
        for i = 1, 600 do ns.Log("DEBUG", "search", "line " .. i) end
        assert.is_true(#ns.db.log <= 501)
        ns.db.settings.logLines = 0
        local n = #ns.db.log
        for i = 1, 600 do ns.Log("DEBUG", "search", "more " .. i) end
        assert.are.equal(n + 600, #ns.db.log)
        ns.db.settings.logLines = 5000
    end)

    it("shows the size now and at the setting, with a warning over 20 MB", function()
        local MB = 1024 * 1024
        local m = { data = 6 * MB, backups = 0, logBytes = MB, logLines = 5000, logDays = 10, fullBytes = 3 * MB,
            fullDays = 30 }
        local a, b = ns.Options.SizeLines("log", 10000, m)
        assert.are.equal("Estimated now 1.00 MB (5000 lines). At 10000 lines: estimated 2.00 MB.", a)
        assert.are.equal("", b)
        a = ns.Options.SizeLines("log", 0, m)
        assert.are.equal("Estimated now 1.00 MB (5000 lines). Unlimited: it grows an estimated 102.4 KB a day.", a)
        a, b = ns.Options.SizeLines("full", 365, m)
        assert.are.equal("Estimated now 3.00 MB (the full records of 30 days). At 365 days: estimated 36.50 MB.", a)
        assert.are.equal("Estimated saved data 39.50 MB: the game loads all of it at every login.", b)
        a, b = ns.Options.SizeLines("full", 0, m)
        assert.are.equal("Estimated now 3.00 MB (the full records of 30 days). Unlimited: it grows an estimated 102.4 KB a day.", a)
        assert.are.equal("Estimated in a year 39.50 MB: the game loads all of it at every login.", b)
        -- On the tab: measured from the saved data.
        local page = tab(win, "data")
        win:Hide() ns.Options.Open()
        assert.is_true(has(texts(page), "Older records are rolled up per day: the totals stay."))
        -- Ledger.EXPIRE_AFTER stays 30 days whatever the setting (SDD 133e), and the row says so.
        assert.is_true(has(texts(page), "Unmatched purchases still go after 30 days."))
        local found
        for _, t in ipairs(texts(page)) do if t:find("^Estimated now .* lines%)%. At 5000 lines: estimated ") then found = t end end
        assert.is_string(found)
        -- No warning (the saved data is small): its line takes no room.
        for _, it in ipairs(page.items) do
            for _, h in ipairs(it.hints or {}) do
                if rawget(h, "optional") then assert.is_false(h:IsShown(), it.label.text) end
            end
        end
    end)

    it("keeps the TSM setting on the Integrations tab, its status by the heading, off while TSM is not loaded",
        function()
        local page = tab(win, "integrations")
        local data, status = page.tsmData, page.tsmStatus
        _G.TSM_API = nil
        ns.Options.Refresh()
        assert.is_false(data:IsEnabled())
        assert.are.equal("TradeSkillMaster is not loaded.", data.reason)
        assert.are.equal("|cffff2020Not loaded|r", status.text)
        assert.is_true(status:IsVisible())
        -- The default: only missing data.
        assert.are.equal("missing", ns.db.settings.tsmData)
        assert.are.equal("Only missing data", data:GetText())
        _G.TSM_API = {}
        ns.Options.Refresh()
        assert.is_true(data:IsEnabled())
        assert.is_nil(rawget(data, "reason"))
        assert.are.equal("|cff1eff00Loaded|r", status.text)
        -- A one-choice list (UI.md Controls 2): three values, a click picks one and closes the list.
        assert.is_true(data.single)
        local values = {}
        for _, o in ipairs(data.options) do values[#values + 1] = o[2] end
        assert.are.same({ "No data", "Only missing data", "All data (override Salvager data)" }, values)
        data:Click()
        assert.is_true(data.list:IsShown())
        data.checks[3]:Click()
        assert.is_false(data.list:IsShown())
        assert.are.equal("all", ns.db.settings.tsmData)
        data:Click() data.checks[1]:Click()
        assert.are.equal("none", ns.db.settings.tsmData)
        data:Click() data.checks[2]:Click()
        assert.are.equal("missing", ns.db.settings.tsmData)
        -- The window is as wide as the heading with its status needs.
        assert.is_true(page.need >= 4 + ns.Widgets.TextWidth("TradeSkillMaster", "GameFontNormal"))
        _G.TSM_API = nil
        ns.Options.Refresh()
        -- Off, a check box keeps its box (greyed), not a lone tick (UI.md Controls 2, 5).
        assert.are.equal("Interface\\Buttons\\UI-CheckBox-Up", rawget(tab(win, "windows").miniBox, "disabledTexture"))
    end)

    it("makes the macros again from the Macros tab", function()
        local page = tab(win, "macros")
        local called
        local create = ns.Macros.Create
        ns.Macros.Create = function(force) called = force end
        for _, it in ipairs(page.items) do
            if it.label and it.label.text == "Macros" then it.control:Click() end
        end
        ns.Macros.Create = create
        assert.is_true(called)
    end)

    it("keeps Clear history apart from Restore backup, on its own row under it (UI.md Controls 7)", function()
        local page = tab(win, "data")
        local restoreRow, clearRow
        for i, it in ipairs(page.items) do
            if it.label and it.label.text == "Backup" then restoreRow = i end
            if it.label and it.label.text == "History" then clearRow = i end
        end
        assert.is_true(restoreRow < clearRow)
        assert.are.equal(page.clearButton, page.items[clearRow].control)
        assert.are_not.equal(page.items[restoreRow].control, page.clearButton)
        assert.are.equal(page.restoreButton.parent, page.items[restoreRow].control)
        -- Counts as everywhere in the addon: digits only.
        for _, t in ipairs(texts(page)) do assert.is_nil(t:find("%d %d%d%d"), t) end
    end)

    it("leaves no control off without its reason, on every tab of the window and the game's panel (UI.md Actions 3)",
        function()
        local function walk(frame, out)
            for _, c in ipairs(frame._children or {}) do
                if c:IsVisible() and c.IsEnabled and not c:IsEnabled() then out[#out + 1] = c end
                walk(c, out)
            end
            return out
        end
        _G.TSM_API = nil
        _G.SalvagerBackup = nil                        -- (no copy yet: Restore backup is off)
        local off = 0
        for _, panel in ipairs({ win, _G.SalvagerOptionsPanel }) do
            panel:Show()
            for _, t in ipairs(ns.Options.TABS) do
                local page = tab(panel, t[1])
                ns.Options.Refresh(true)
                for _, c in ipairs(walk(page, {})) do
                    off = off + 1
                    local reason = rawget(c, "reason")
                    assert.is_true(type(reason) == "string" and reason ~= "", t[1] .. ": " .. tostring(c.text))
                    if c.scripts.OnEnter then c.scripts.OnEnter(c) end   -- (its hover runs while off)
                end
            end
        end
        assert.is_true(off >= 2)   -- (the TSM row and Restore backup, before a copy)
    end)

    it("shows and hides the mini panel and the minimap button from the Windows tab", function()
        local page = tab(win, "windows")
        ns.MiniPanel.Show()
        ns.Options.Refresh()
        assert.is_true(page.miniBox:GetChecked())
        page.miniBox:SetChecked(false) page.miniBox:Click()
        assert.is_false(ns.MiniPanel.Frame():IsShown())
        assert.is_false(ns.db.windows.mini.open)
        page.miniBox:SetChecked(true) page.miniBox:Click()
        assert.is_true(ns.MiniPanel.Frame():IsShown())
    end)

    it("works in the game's AddOns panel: the same tabs, its title and the Open Salvager button", function()
        local panel = _G.SalvagerOptionsPanel
        assert.is_true(env.settingsRegistered)
        panel:Show()
        local shown = texts(panel)
        assert.is_true(has(shown, "Salvager"))
        for key, names in pairs(ROWS) do
            local page = tab(panel, key)
            assert.is_true(page:IsVisible())
            for _, name in ipairs(names) do assert.is_true(has(texts(page), name), "panel " .. key .. ": " .. name) end
        end
        -- A setting changed there is one setting: the window shows it too.
        local box = tab(panel, "disenchant").disenchantAutoBox
        box:SetChecked(false) box:Click()
        assert.is_false(ns.db.settings.disenchantAutoOpen)
        ns.Fire("SALVAGER_SETTINGS")
        assert.is_false(tab(win, "disenchant").disenchantAutoBox:GetChecked())
        box:SetChecked(true) box:Click()
        local open
        for _, fr in ipairs(env.frames) do if fr.text == "Open Salvager" and fr.parent == panel then open = fr end end
        assert.is_table(open)
        -- Its smallest width is what its widest tab needs.
        for _, p in pairs(panel.pages) do assert.is_true(p.need + 24 <= panel.minWidth) end
    end)
end)

describe("Days kept in full (SDD 133)", function()
    it("rolls up the records older than Days kept in full, none at Unlimited", function()
        local _, ns = load()           -- (a fresh ledger: nothing rolled up past its first 30 days yet)
        local Ledger = ns.Ledger
        local now = time()
        local L = ns.db.ledger
        for d = 1, 40 do
            local t = now - d * 86400
            Ledger.Disenchant(L, { t = t, link = "[Gear]", itemID = 4001, ilvl = 28, quality = 2, classID = 4, band = 30,
                got = { [DUST] = 2 }, planned = 1000 }, nil, function() return 430 end, 0.05)
        end
        ns.Options.Open()
        local page = tab(_G.SalvagerOptionsFrame, "data")
        page.daySlider:Pick(#page.daySlider.values)        -- Unlimited
        assert.are.equal(40, #L.disenchants)
        page.daySlider:Pick(page.daySlider.StepOf(14))     -- 14 days: it rolls up now
        assert.are.equal(14, #L.disenchants)
        for _, r in ipairs(L.disenchants) do assert.is_true(r.t >= now - 14 * 86400) end
        -- The count bound grows with the days (MAX_FULL per 30 days), and goes at Unlimited.
        assert.are.same({ 30, Ledger.MAX_FULL }, { Ledger.FullBounds(30) })
        assert.are.same({ 7, Ledger.MAX_FULL }, { Ledger.FullBounds(7) })
        assert.are.same({ 365, math.ceil(Ledger.MAX_FULL * 365 / 30) }, { Ledger.FullBounds(365) })
        assert.are.same({ false, false }, { Ledger.FullBounds(0) })
        assert.are.same({ 30, Ledger.MAX_FULL }, { Ledger.FullBounds(nil) })
        page.daySlider:Pick(page.daySlider.StepOf(30))
    end)
end)
