-- BUG-08 (the scenario stream): a control that is off says why in its tooltip (UI.md Actions 3). Every button on show
-- in the Materials tab and window, the Arcane Salvager tab and the Breakdown window, in each state: the auction house
-- open and closed, a material scan running, no price, a price search on its way (the Sell and Buy buttons' "...").
local wow = require("spec.wow")

describe("Off controls say why (BUG-08, SDD 139e)", function()
    local env, ns, D

    setup(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        D = ns.Data
        ns.db.settings.materialsDataOnly = false
        -- (Soul Dust in the bags: its Sell is on, and "..." while its price loads; the other materials' Sell is off.)
        env.bags[D.DUST.soul] = 3
        env.bagSlots = { [2] = D.DUST.soul }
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

    --- The buttons that are off with no reason of their own, in `frame` (a table row's action too, SDD 142a).
    local function silent(frame)
        local out = {}
        local function walk(x)
            for _, c in ipairs(x._children or {}) do
                if c.IsEnabled and rawget(c, "text") ~= nil and c:IsVisible() and not c:IsEnabled() then
                    local why = rawget(c, "reason")
                    if not why or why == "" then out[#out + 1] = tostring(c.text) end
                end
                walk(c)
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

    it("gives the Sell and Buy buttons a reason while the price loads, and why one is off", function()
        ns.Post.loading[D.DUST.soul] = true
        for _, tab in ipairs({ "sell", "buy" }) do
            local on, text, _, reason = ns.Materials.AhState(D.DUST.soul, tab)
            assert.are.same({ false, "..." }, { on, text })
            assert.truthy(reason and reason:find("searched", 1, true))
        end
        ns.Post.loading[D.DUST.soul] = nil
        local onS, textS = ns.Materials.AhState(D.DUST.soul, "sell")
        local onB, textB = ns.Materials.AhState(D.DUST.soul, "buy")
        assert.are.same({ true, "Sell", true, "Buy" }, { onS, textS, onB, textB })
        -- (An item the auction house does not sell, the Runed Golden Rod: off with the reason; no row shows it since
        -- 0.4.14.)
        local on, text, _, reason = ns.Materials.AhState(D.RUNED_GOLDEN_ROD, "buy")
        assert.is_false(on)
        assert.are.equal("Buy", text)
        assert.truthy(reason:find("not sold at the auction house", 1, true))
        -- None in the bags: Sell off with its own reason, also while a price loads (Buy stays on).
        ns.Post.loading[D.DUST.vision] = true
        on, text, _, reason = ns.Materials.AhState(D.DUST.vision, "sell")
        assert.are.same({ false, "Sell" }, { on, text })
        assert.are.equal("You hold no Vision Dust: nothing to sell.", reason)
        ns.Post.loading[D.DUST.vision] = nil
        assert.is_true((ns.Materials.AhState(D.DUST.vision, "buy")))
    end)

    it("the Materials window's \"...\" says why on hover (a table row's action, SDD 142a)", function()
        ns.Queue.open = true
        for _, m in ipairs(D.MATERIALS) do ns.db.prices[m.id] = { p = 500, t = env.clock - 60 } end
        ns.Post.loading[D.DUST.soul] = true
        ns.UI.Show()
        ns.Materials.PopOut()
        ns.Materials.Refresh()
        local hit
        local function walk(x)
            for _, c in ipairs(x._children or {}) do
                if rawget(c, "text") == "..." and c:IsVisible() then hit = c end
                walk(c)
            end
        end
        walk(_G.SalvagerMaterialsFrame)
        assert.is_table(hit, "no \"...\" in the Materials window")
        assert.is_false(hit:IsEnabled())
        local tip = _G.GameTooltip
        local addLine, setText, isOwned = tip.AddLine, tip.SetText, tip.IsOwned
        tip.lines = {}
        tip.AddLine = function(self, t) table.insert(self.lines, t) end
        tip.SetText = function(self, t) self.lines = { t } end
        tip.IsOwned = function() return true end
        hit.scripts.OnEnter(hit)
        local text = table.concat(tip.lines, "\n")
        tip.AddLine, tip.SetText, tip.IsOwned = addLine, setText, isOwned
        assert.truthy(text:find("being searched", 1, true), text)
        ns.Post.loading[D.DUST.soul] = nil
        ns.Materials.PutBack()
        ns.Queue.open = false
    end)
end)
