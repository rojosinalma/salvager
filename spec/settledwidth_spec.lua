-- The real client's self-check of 2026-11-29 (0.4.13, the user's saved data; the stand-in and the sim missed them):
-- 1. "materials/materials cut text: Material" and "... cut text: Price: the average of the cheapest 20 un";
-- 2. "main/deals column gaps over 16 px: Gear>Type 26"; 3. "main/salvager cut text: One Arcane Salvager, at the prices
-- now, ". The client resolves anchors on the next frame: a list's GetWidth() lags its window for a frame after the
-- window is sized (a pop-out, a tab change), and the layout read from it drew the first column too narrow (a title
-- cut) or too wide (a gap) when the self-check ran. And a wrapping help text with no height of its own has a box one
-- line high in the client. The stand-in here lags as the client does.
local wow = require("spec.wow")

describe("Layout read from settled widths (the client's log of 2026-11-29)", function()
    local env, ns, W

    setup(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        W = ns.Widgets
        ns.db.settings.materialsDataOnly = false
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = { p = 1234, t = env.clock - 60 } end
    end)

    --- Makes `fr`'s GetWidth() return `w` (the width before its window was sized: what the client gives for a frame).
    local function lag(fr, w)
        local real = fr.GetWidth
        fr.GetWidth = function() return w end
        return function() fr.GetWidth = real end
    end

    it("keeps the Materials window's first title whole while its list's width lags (1)", function()
        ns.Materials.PopOut()
        local f = _G.SalvagerMaterialsFrame
        local list
        for _, c in ipairs(f._children) do if rawget(c, "columnSet") == "materials" then list = c end end
        local undo = lag(list, 0)                                       -- (its first show: not sized yet)
        ns.Materials.Refresh()
        undo()
        local h = list.headers[1]
        local title = h:GetText()
        assert.is_true(h:GetWidth() >= W.TextWidth(title, W.TITLE_FONT), string.format("%q in %.0f px", title, h:GetWidth()))
        local cut = W.CutTexts(f)
        for _, t in ipairs(cut) do assert.is_nil(t:find("^Material"), "cut: " .. t) end
        ns.Materials.PutBack()
    end)

    it("gives the help box's text a box as tall as its lines (1)", function()
        ns.Materials.PopOut()
        local f = _G.SalvagerMaterialsFrame
        local help
        local function walk(x)
            for _, c in ipairs(x._children or {}) do
                if rawget(c, "panel") and rawget(c, "body") then help = c end
                walk(c)
            end
        end
        walk(f)
        assert.is_table(help, "the Materials window's ?")
        -- (The client: a font string with no height of its own is one line high.)
        local body, own = help.body, nil
        local setH, getH = body.SetHeight, body.GetHeight
        body.SetHeight = function(self, h) own = h return setH(self, h) end
        body.GetHeight = function() return own or 12 end
        help:Click()
        assert.is_true(help.panel:IsShown())
        assert.is_number(own, "the help text has no height of its own")
        assert.is_true(own >= body:GetStringHeight(), string.format("%.0f px for %.0f", own, body:GetStringHeight()))
        for _, t in ipairs(W.CutTexts(f)) do assert.is_nil(t:find("^Price: the average", 1), "cut: " .. t) end
        help:Click()
        body.SetHeight, body.GetHeight = setH, getH
        ns.Materials.PutBack()
    end)

    it("gives the Gear list's first column its text's width while the list's width lags wider (2)", function()
        ns.UI.Show()
        ns.UI.ShowView("deals")
        ns.UI.Refresh()
        local h1 = ns.UI.mainTable.columnsOf()[1].header
        local settled = h1:GetWidth()                                   -- (the width it has once settled)
        local undo = lag(ns.UI.list, 1400)
        ns.UI.Refresh()
        undo()
        assert.are.equal(settled, h1:GetWidth(), "the Gear column while the list's width lags")
        local problems = {}
        W.layoutLogged["main/deals"] = nil
        local log = ns.Log
        ns.Log = function(_, _, msg) problems[#problems + 1] = msg end
        undo = lag(ns.UI.list, 1400)
        ns.UI.Refresh()
        undo()
        ns.Log = log
        for _, p in ipairs(problems) do assert.is_nil(tostring(p):find("column gaps", 1, true), p) end
    end)

    it("keeps the Arcane Salvager statement's title whole while its width lags (3)", function()
        ns.UI.Show()
        ns.UI.ShowView("salvager")
        local st = ns.SalvagerTab.statement
        local undo = lag(st, 200)
        ns.UI.Refresh()
        undo()
        local h = st.headers[1]
        local title = h:GetText()
        assert.truthy(title:find("One Arcane Salvager, at the prices now", 1, true))
        assert.is_true(h:GetWidth() >= W.TextWidth(title, W.TITLE_FONT), string.format("%q in %.0f px", title, h:GetWidth()))
        ns.UI.ShowView("deals")
    end)
end)
