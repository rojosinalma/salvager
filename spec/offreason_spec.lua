-- BUG-08 (the scenario stream): a control that is off says why in its tooltip (UI.md Actions 3). Every button on show
-- in the Materials tab and window, the Arcane Salvager tab and the Breakdown window, in each state: the auction house
-- open and closed, a material scan running, no price, a price search on its way (the AH button's "...").
local wow = require("spec.wow")

describe("Off controls say why (BUG-08, SDD 139e)", function()
    local env, ns, D

    setup(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        D = ns.Data
        ns.db.settings.materialsDataOnly = false
    end)

    local function tabClick(name)
        local function walk(x)
            for _, c in ipairs(x._children) do
                if rawget(c, "uiKind") == "tab" and tostring(c.text) == name then c:Click() return true end
                if walk(c) then return true end
            end
        end
        assert.is_true(walk(_G.SalvagerFrame) == true, name)
    end

    --- The buttons that are off with no reason, in `frame` (a list row's button: the reason in its row's data).
    local function silent(frame)
        local out = {}
        local function walk(x, row)
            for _, c in ipairs(x._children or {}) do
                local r = (rawget(c, "cells") and rawget(c, "data") ~= nil or rawget(c, "item") ~= nil) and c or row
                if c.IsEnabled and rawget(c, "text") ~= nil and c:IsVisible() and not c:IsEnabled() then
                    local why = rawget(c, "reason")
                    local d = r and (rawget(r, "data") or rawget(r, "item"))
                    if not why and d and type(d.action) == "table" and rawget(r, "action") == c then why = d.action.reason end
                    if not why or why == "" then out[#out + 1] = tostring(c.text) end
                end
                walk(c, r)
            end
        end
        walk(frame)
        return out
    end

    local function each(state)
        ns.UI.Show()
        for _, t in ipairs({ "Materials", "Arcane Salvager" }) do
            tabClick(t)
            ns.UI.Refresh()
            ns.Materials.UpdateScans()
            assert.are.same({}, silent(_G.SalvagerFrame), state .. ", " .. t .. " tab")
        end
        ns.Materials.PopOut()
        ns.Materials.Refresh()
        ns.Materials.UpdateScans()
        assert.are.same({}, silent(_G.SalvagerMaterialsFrame), state .. ", Materials window")
        ns.Materials.PutBack()
        ns.Breakdown.Open(D.DUST.soul)
        ns.Breakdown.Refresh()
        assert.are.same({}, silent(_G.SalvagerBreakdownFrame), state .. ", Breakdown")
    end

    it("in every state", function()
        ns.Queue.open = false
        each("auction house closed, no price")
        ns.Queue.open = true
        each("auction house open, no price, nothing in the bags")
        for _, m in ipairs(D.MATERIALS) do ns.db.prices[m.id] = { p = 500, t = env.clock - 60 } end
        ns.Prices.scanning = true
        each("a material scan running")
        ns.Prices.scanning = false
        ns.Post.loading[D.DUST.soul] = true
        ns.Post.loading[D.DUST.vision] = true
        each("a price search on its way")
        ns.Post.loading[D.DUST.soul], ns.Post.loading[D.DUST.vision] = nil, nil
        ns.Breakdown.scanning[D.DUST.soul] = true
        each("the Breakdown's scan on its way")
        ns.Breakdown.scanning[D.DUST.soul] = nil
        ns.Queue.open = false
    end)

    it("gives the AH button a reason while its price loads, and the Rod's reason", function()
        ns.Post.loading[D.DUST.soul] = true
        local on, text, _, reason = ns.Materials.AhState(D.DUST.soul)
        assert.are.same({ false, "..." }, { on, text })
        assert.truthy(reason and reason:find("searched", 1, true))
        ns.Post.loading[D.DUST.soul] = nil
        on, _, _, reason = ns.Materials.AhState(D.RUNED_GOLDEN_ROD)
        assert.is_false(on)
        assert.truthy(reason:find("binds when picked up", 1, true))
    end)
end)
