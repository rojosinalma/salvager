-- Every main tab of every window pops out into a window of its own and back (SDD 138, UI.md Layout 13): one
-- mechanism (Widgets.PopOuts): the button in the title bar, the title "Salvager <Window> – <Tab>", the parent's tab
-- dimmed with "(popped out)" on its hover, put back by a click on that tab, the pop-out's X or its own button; several
-- at once, the last tab stays; remembered across sessions; the tab's state is one object in both places. The main
-- window's Gear never pops out (0.4.14, the user: "the main window and tab"): its icon is off with the reason.
local wow = require("spec.wow")

local function walk(x, fn)
    for _, c in ipairs(x._children) do
        if fn(c) then return c end
        local hit = walk(c, fn)
        if hit then return hit end
    end
end
local function shownOf(win, kind)
    local out = {}
    walk(win, function(c) if rawget(c, "uiKind") == kind and c:IsVisible() then out[#out + 1] = c end end)
    return out
end
local function click(win, kind, text)
    local b = walk(win, function(c)
        return rawget(c, "uiKind") == kind and c:IsVisible() and tostring(c.text):find(text, 1, true) == 1
    end)
    assert.is_truthy(b, "no " .. kind .. " " .. text)
    b:Click()
end

-- Each window: how to show it on a tab, its pop-outs, its tabs, and one piece of a tab's state to carry across.
local function windows(ns)
    return {
        {
            name = "", frame = "SalvagerFrame",
            fixed = { deals = true },   -- (Gear stays: the main window's own tab)
            pops = function() return ns.UI.pops end,
            show = function(tab) ns.UI.ShowView(tab) end,
            view = function() return ns.UI.view end,
            tabs = function() return ns.UI.tabs end,
            -- (A setting of the Materials tab, ticked in its pop-out: the window's box shows it.)
            state = { tab = "materials", box = "Only materials with my data",
                check = function() return ns.db.settings.materialsDataOnly == true end,
                reset = function() ns.db.settings.materialsDataOnly = false end },
        },
        {
            name = "Reports", frame = "SalvagerReportsFrame",
            pops = function() return ns.Reports.pops end,
            show = function(tab) ns.Reports.ShowView(tab) end,
            view = function() return ns.Reports.view end,
            -- (The Breakdown's two subtabs pop out each on its own, the user 2026-12-02: their buttons dim.)
            tabs = function() return ns.Reports.popTabs end,
            state = { tab = "gold", sub = "All", check = function() return ns.Reports.goldTab == "changes" end,
                reset = function() ns.Reports.goldTab = "statement" end },
        },
        {
            name = "Ledger", frame = "SalvagerLedgerFrame",
            pops = function() return ns.LedgerWindow.pops end,
            show = function(tab) ns.LedgerWindow.ShowView(tab) end,
            view = function() return ns.LedgerWindow.view end,
            tabs = function() return ns.LedgerWindow.tabs end,
            state = { tab = "sales", sub = "History", check = function() return ns.db.windows.ledger.salesTab == "history" end,
                reset = function() ns.db.windows.ledger.salesTab = nil end },
        },
        {
            name = "Charts", frame = "SalvagerMarketFrame",
            pops = function() return ns.Market.pops end,
            show = function(tab) ns.Market.ShowView(tab) end,
            view = function() return ns.Market.view end,
            tabs = function() return ns.Market.tabs or {} end,
            -- (No subtabs: the Time filter, picked in the pop-out, is the window's too.)
            state = { tab = "material", drop = "7 days", check = function() return ns.Market.range == "7d" end,
                reset = function() ns.Market.range = "24h" end },
        },
    }
end

describe("Every tab pops out into a window of its own (SDD 138)", function()
    local ns

    setup(function()
        wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        ns.db.settings.restoreWindows = true
    end)

    it("pops each tab out with the title button and puts it back with the pop-out's own button", function()
        for _, w in ipairs(windows(ns)) do
            local P = w.pops()
            w.show(w.state.tab)
            for key in pairs(w.tabs()) do
              if not (w.fixed and w.fixed[key]) then
                ns.UI.Show()
                w.show(key)
                local parent = _G[w.frame]
                assert.are.equal(key, w.view(), w.name .. " shows " .. key)
                P.buttons.main:Click()
                local where = w.name .. "/" .. key
                assert.is_true(P.IsOut(key), where .. " is out")
                local pop = P.frames[key]
                assert.is_true(pop:IsShown(), where)
                local want = "Salvager " .. (w.name ~= "" and (w.name .. " ") or "") .. "– " .. P.Title(key)
                assert.are.equal(want, pop.titleText:GetText())
                assert.is_true(ns.db.windows[P.Host(key).key].open, where .. ": remembered open")
                -- The pop-out has no row of tabs; the window's tab dims and the window shows another one.
                assert.are.equal(0, #shownOf(pop, "tab"), where .. ": tabs in the pop-out")
                assert.is_true(rawget(w.tabs()[key], "poppedOut"), where .. ": dimmed")
                assert.are_not.equal(key, w.view(), where .. ": the window shows another tab")
                assert.is_true(parent:IsShown())
                -- Its button puts it back, and the window shows it again.
                P.buttons[key]:Click()
                assert.is_false(P.IsOut(key), where .. " back")
                assert.is_false(ns.db.windows[P.Host(key).key].open, where .. ": remembered closed")
                assert.is_nil(rawget(w.tabs()[key], "poppedOut"))
                assert.are.equal(key, w.view(), where .. ": shown again")
              end
            end
        end
    end)

    it("puts a tab back with a click on its dimmed tab, or the pop-out's X; says so on the tab's hover", function()
        for _, w in ipairs(windows(ns)) do
            local P = w.pops()
            local key = w.state.tab
            ns.UI.Show()
            w.show(key)
            P.buttons.main:Click()
            local tab = w.tabs()[key]
            local lines = {}
            local add = GameTooltip.AddLine
            GameTooltip.AddLine = function(self, text, ...) lines[#lines + 1] = tostring(text) return add(self, text, ...) end
            tab.scripts.OnEnter(tab)
            GameTooltip.AddLine = add
            assert.is_truthy(table.concat(lines, "\n"):find("(popped out)", 1, true))
            tab:Click()
            assert.is_false(P.IsOut(key), w.name .. ": the tab's click")
            assert.are.equal(key, w.view())
            P.PopOut(key)
            P.frames[key].UserHide()   -- (what its X does)
            assert.is_false(P.IsOut(key), w.name .. ": the X")
        end
    end)

    it("keeps the tab's state one object: a subtab picked in the pop-out shows in the window after", function()
        for _, w in ipairs(windows(ns)) do
            local P, s = w.pops(), w.state
            s.reset()
            ns.UI.Show()
            w.show(s.tab)
            P.PopOut(s.tab)
            local pop = P.frames[s.tab]
            if s.sub then
                click(pop, "subtab", s.sub)
            elseif s.box then
                local c = walk(pop, function(x)
                    return rawget(x, "uiKind") == "check" and x.label and x.label:GetText() == s.box and x:IsVisible()
                end)
                assert.is_truthy(c, w.name .. ": no check box " .. s.box)
                c:SetChecked(true)   -- (the client ticks it before OnClick)
                c:Click()
            else
                -- A one-choice dropdown of the pop-out: its option row is clicked.
                local opt = walk(pop, function(c)
                    return rawget(c, "uiKind") == "option" and c.label and c.label:GetText() == s.drop
                end)
                assert.is_truthy(opt, w.name .. ": no option " .. s.drop)
                opt:Click()
            end
            assert.is_true(s.check(), w.name .. ": the state changed in the pop-out")
            P.PutBack(s.tab)
            assert.is_true(s.check(), w.name .. ": the same state in the window")
            local sel = walk(_G[w.frame], function(c)
                if s.sub then return rawget(c, "uiKind") == "subtab" and c:IsVisible() and tostring(c.text) == s.sub end
                if s.box then
                    return rawget(c, "uiKind") == "check" and c.label and c.label:GetText() == s.box and c:IsVisible()
                        and c:GetChecked()
                end
                return rawget(c, "uiKind") == "dropdown" and c:IsVisible() and tostring(c.text) == s.drop
            end)
            assert.is_truthy(sel, w.name .. ": the window shows it")
            if s.sub then assert.is_true(sel.selected, w.name .. ": its subtab selected in the window") end
            s.reset()
        end
    end)

    it("has several out at once; the last tab stays in the window; they come back as they were", function()
        for _, w in ipairs(windows(ns)) do
            local P = w.pops()
            ns.UI.Show()
            w.show(P.FirstIn(w.view()))
            -- (The tab that stays last: a fixed one (the main window's Gear), else the last by key.)
            local keys, stays = {}, nil
            for key in pairs(w.tabs()) do
                if w.fixed and w.fixed[key] then stays = key else keys[#keys + 1] = key end
            end
            table.sort(keys)
            if stays then keys[#keys + 1] = stays end
            for i = 1, #keys - 1 do P.PopOut(keys[i]) end
            for i = 1, #keys - 1 do assert.is_true(P.IsOut(keys[i]), w.name .. "/" .. keys[i]) end
            assert.are.equal(keys[#keys], w.view(), w.name .. ": the last tab shows")
            assert.is_false(P.buttons.main:IsEnabled(), w.name .. ": the last tab cannot pop out")
            assert.is_truthy(P.buttons.main.reason)
            if stays then assert.are.equal(ns.UI.GEAR_STAYS, P.buttons.main.reason) end
            P.PopOut(keys[#keys])
            assert.is_false(P.IsOut(keys[#keys]))
            -- Escape (or the window closing) hides them without changing what is remembered; they come back.
            for i = 1, #keys - 1 do P.frames[keys[i]]:Hide() end
            for i = 1, #keys - 1 do assert.is_false(P.IsOut(keys[i])) end
            P.Restore()
            for i = 1, #keys - 1 do assert.is_true(P.IsOut(keys[i]), w.name .. "/" .. keys[i] .. " restored") end
            for i = 1, #keys - 1 do P.PutBack(keys[i], true) end
            for i = 1, #keys - 1 do assert.is_false(ns.db.windows[P.Host(keys[i]).key].open) end
        end
    end)

    it("never pops the main window's Gear out: its icon off with the reason, the command says it", function()
        local P = ns.UI.pops
        ns.UI.Show()
        ns.UI.ShowView("deals")
        assert.are.equal("deals", ns.UI.view)
        local b = P.buttons.main
        assert.is_true(b:IsShown())                              -- (the icon keeps its place, off)
        assert.is_false(b:IsEnabled())
        assert.are.equal("Scan is the main window's own tab: it stays here.", b.reason)
        b:Click()
        P.PopOut("deals")
        assert.is_false(P.IsOut("deals"))
        assert.is_nil(P.frames.deals)
        assert.is_nil(_G.SalvagerGearPopOut)
        local chat = {}
        local print0 = ns.Print
        ns.Print = function(fmt, ...) chat[#chat + 1] = string.format(fmt, ...) end
        SlashCmdList.SALVAGER("popout main deals")
        ns.Print = print0
        assert.is_nil(P.frames.deals)
        assert.are.same({ "Scan is the main window's own tab: it stays here." }, chat)
        -- The other two still pop out from Gear's window (Gear stays: the window is never empty).
        P.PopOut("materials")
        P.PopOut("salvager")
        assert.is_true(P.IsOut("materials") and P.IsOut("salvager"))
        assert.are.equal("deals", ns.UI.view)
        P.PutBack("materials", true)
        P.PutBack("salvager", true)
        -- The window's own Buy Top is the macro's.
        assert.are.equal(_G.SalvagerFrame, _G.SalvagerBuyTopButton:GetParent():GetParent())
    end)
end)

describe("Gear popped out in 0.4.12 or 0.4.13", function()
    it("is back in the main window at load, with one log line; the other pop-outs come back", function()
        wow.install()
        local ns = wow.loadAddon()
        _G.SalvagerDB = { windows = { ["main.deals"] = { open = true, x = 10, y = 10 },
            ["main.salvager"] = { open = true } }, settings = { restoreWindows = true } }
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        assert.is_nil(ns.db.windows["main.deals"].open)
        local lines = 0
        for i = 1, #ns.db.log do
            if ns.LogText(ns.db.log[i]):find("Scan put back: Scan is the main window's own tab", 1, true) then
                lines = lines + 1
            end
        end
        assert.are.equal(1, lines)
        ns.UI.Show()
        ns.UI.RestoreWindows()
        assert.is_false(ns.UI.pops.IsOut("deals"))
        assert.is_nil(_G.SalvagerGearPopOut)
        assert.is_true(ns.UI.pops.IsOut("salvager"))
        assert.are.equal("deals", ns.UI.view)
    end)
end)
