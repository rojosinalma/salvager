-- Every main tab of every window pops out into a window of its own and back (SDD 138, UI.md Layout 13): one
-- mechanism (Widgets.PopOuts): the button in the title bar, the title "Salvager <Window> – <Tab>", the parent's tab
-- dimmed with "(popped out)" on its hover, put back by a click on that tab, the pop-out's X or its own button; several
-- at once, the last tab stays; remembered across sessions; the tab's state is one object in both places.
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
            tabs = function() return ns.Reports.tabs end,
            state = { tab = "gold", sub = "All gold changes", check = function() return ns.Reports.goldTab == "changes" end,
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
            local keys = {}
            for key in pairs(w.tabs()) do keys[#keys + 1] = key end
            table.sort(keys)
            for i = 1, #keys - 1 do P.PopOut(keys[i]) end
            for i = 1, #keys - 1 do assert.is_true(P.IsOut(keys[i]), w.name .. "/" .. keys[i]) end
            assert.are.equal(keys[#keys], w.view(), w.name .. ": the last tab shows")
            assert.is_false(P.buttons.main:IsEnabled(), w.name .. ": the last tab cannot pop out")
            assert.is_truthy(P.buttons.main.reason)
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

    it("pops the main window's Gear out with its settings, list and footer; the macro's Buy Top stays the window's", function()
        local P = ns.UI.pops
        ns.UI.Show()
        ns.UI.ShowView("deals")
        P.buttons.main:Click()
        local pop = P.frames.deals
        assert.is_true(pop:IsShown())
        assert.are.equal("SalvagerGearPopOut", pop:GetName())
        assert.is_truthy(walk(pop, function(c) return rawget(c, "uiKind") == "settings" and c:IsVisible() end))
        local top = walk(pop, function(c) return c.text == "Buy Top" end)
        assert.is_truthy(top, "the pop-out's Buy Top")
        assert.are_not.equal(_G.SalvagerBuyTopButton, top)
        assert.are.equal(_G.SalvagerFrame, _G.SalvagerBuyTopButton:GetParent():GetParent())
        assert.are.equal("materials", ns.UI.view)
        -- Refreshes draw both; the window's own widgets stay its own between them.
        ns.UI.Refresh()
        assert.are.equal(_G.SalvagerFrame, ns.UI.Frame())
        assert.are.equal(_G.SalvagerBuyTopButton, ns.UI.buyTop)
        P.PutBack("deals")
        assert.are.equal("deals", ns.UI.view)
    end)
end)
