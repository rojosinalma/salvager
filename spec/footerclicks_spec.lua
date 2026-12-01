-- Nothing lies over a footer button (the user, 2026-12-01: "The buttons for buy top, scan owned and scan materials are
-- behaving weird, when I put my mouse pointer in the middle its not clickable"): the hover areas of the gold and the
-- bag space stayed on show on the Materials tab, over Scan owned and Scan materials, and took their clicks. On every
-- tab of the main window, no other frame that takes the mouse is on show over a button of its footer.
local wow = require("spec.wow")

describe("The main window's footer buttons", function()
    local env, ns

    local function rect(x)
        local l, b, w, h = x:GetRect()
        if not (l and b and w and h) then return nil end
        return { l = l, r = l + w, b = b, t = b + h }
    end
    local function overlap(a, b)
        return math.min(a.r, b.r) - math.max(a.l, b.l) > 0.5 and math.min(a.t, b.t) - math.max(a.b, b.b) > 0.5
    end
    local function under(x, top)
        while type(x) == "table" do
            if x == top then return true end
            x = rawget(x, "parent")
        end
        return false
    end
    local function what(x)
        return tostring(rawget(x, "uiKind") or x.kind) .. " " .. tostring(rawget(x, "text") or rawget(x, "tipTitle") or "")
    end

    -- The buttons on show in the footer rows, and each frame taking the mouse that lies over one.
    local function covered()
        local buttons, out = {}, {}
        for _, bar in ipairs({ ns.UI.footerBar, ns.UI.materialsFooter }) do
            for _, c in ipairs(bar._children) do
                if c.kind == "Button" and c:IsVisible() then buttons[#buttons + 1] = c end
            end
        end
        for _, b in ipairs(buttons) do
            local br = rect(b)
            for _, fr in ipairs(env.frames) do
                if fr ~= b and fr:IsVisible() and fr:IsMouseEnabled() and under(fr, ns.UI.Frame())
                    and not under(fr, b) and not under(b, fr) then
                    local r = rect(fr)
                    if br and r and overlap(br, r) then
                        out[#out + 1] = what(fr) .. " over " .. what(b)
                    end
                end
            end
        end
        return out, #buttons
    end

    before_each(function()
        env = wow.install({ layout = true })
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        ns.UI.Show()
    end)

    for _, tab in ipairs({ { "deals", "Scan" }, { "materials", "Materials" }, { "salvager", "Arcane Salvager" },
        { "limits", "Limits" } }) do
        it("have no frame that takes the mouse over them on the " .. tab[2] .. " tab", function()
            ns.UI.ShowView(tab[1])
            ns.UI.Refresh()
            local over, n = covered()
            assert.are.same({}, over)
            if tab[1] == "deals" or tab[1] == "materials" then assert.is_true(n > 0, "no footer button on show") end
        end)
    end

    it("finds a hover area left on show over a button (the check itself)", function()
        ns.UI.ShowView("materials")
        ns.UI.Refresh()
        local b
        for _, c in ipairs(ns.UI.materialsFooter._children) do if c.kind == "Button" and c:IsVisible() then b = c end end
        local area = ns.Widgets.HelpArea(ns.UI.footerBar, b, "x", "y")
        assert.is_true(#covered() > 0)
        area:Hide()
        assert.are.same({}, (covered()))
    end)
end)
