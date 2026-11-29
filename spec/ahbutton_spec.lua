-- The Sell and Buy buttons of a row (SDD 132g, 0.4.14): the Materials tab and the Materials window say "Sell" and open
-- the Salvager Auction window on its Sell tab, the Arcane Salvager tab says "Buy" and opens Buy, whatever the bags
-- hold; the text and the tab that opens always agree. The Runed Golden Rod has no row (0.4.14). The column is titled
-- "Auction" (UI.md Words 3: no verbs as titles).
local wow = require("spec.wow")

describe("The Sell and Buy buttons of a row (SDD 132g)", function()
    local env, ns
    local DUST, VD, ROD, BLUEPRINT, LNE = 11083, 11137, 11130, 273103, 11174

    setup(function()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        env.items[VD] = { name = "Vision Dust", quality = 1, ilvl = 40, classID = 7, commodity = true }
        env.items[BLUEPRINT] = { name = "Blueprint: Arcane Salvager", quality = 2, ilvl = 25, classID = 9,
            commodity = false }
        env.items[LNE] = { name = "Lesser Nether Essence", quality = 2, ilvl = 40, classID = 7, commodity = true }
        env.items[ROD] = { name = "Runed Golden Rod", quality = 1, ilvl = 30, classID = 7 }
        env.bags[DUST] = 7
        env.bagSlots = { [2] = DUST }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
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
    local function mainRow(id)
        for _, row in ipairs(ns.UI.rows) do
            if row:IsShown() and row.item and row.item.itemID == id then return row end
        end
    end
    local function opened(id, tab, where)
        assert.is_true(_G.SalvagerAuctionFrame:IsShown(), where)
        assert.are.equal(id, ns.Auction.itemID, where)
        assert.are.equal(tab, ns.Auction.tab, where)
        _G.SalvagerAuctionFrame:Hide()
    end

    local function windowActions()
        local actions = {}
        for _, fr in ipairs(env.frames) do
            local data = rawget(fr, "data")
            if type(data) == "table" and data.action and data.itemID and fr:IsVisible() then
                actions[data.itemID] = data.action
            end
        end
        return actions
    end
    local function titled(frame, text)
        local hit
        local function walk(x)
            for _, c in ipairs(x._children or {}) do
                if rawget(c, "text") == text and c:IsVisible() then hit = c end
                walk(c)
            end
            for _, r in ipairs(x._regions or {}) do
                if rawget(r, "text") == text and r:IsVisible() then hit = r end
            end
        end
        walk(frame)
        return hit
    end
    -- Each button's text is the tab its click opens: "Sell" opens Sell, "Buy" opens Buy.
    local TAB_OF = { Sell = "sell", Buy = "buy" }

    it("says Sell and opens Sell in the main window's Materials tab, held or not; the tooltip says so", function()
        ns.UI.Show()
        tabClick("Materials")
        assert.is_truthy(titled(_G.SalvagerFrame, "Auction"), "the column title")
        assert.is_falsy(titled(_G.SalvagerFrame, "AH"))
        local held, none = mainRow(DUST), mainRow(VD)
        for _, x in ipairs({ { held, DUST, "You hold 7." }, { none, VD, "You hold none." } }) do
            local b, id, hold = x[1].buy, x[2], x[3]
            assert.are.equal("Sell", b:GetText())
            assert.is_true(b:IsEnabled())
            assert.is_truthy(rawget(b, "tip"):find("on its Sell tab", 1, true))
            assert.is_truthy(rawget(b, "tip"):find(hold, 1, true))
            b:Click()
            opened(id, TAB_OF[b:GetText()], "Materials tab, " .. hold)
        end
    end)

    it("says Sell and opens Sell in the Materials window, held or not", function()
        ns.Materials.PopOut()
        assert.is_truthy(titled(_G.SalvagerMaterialsFrame, "Auction"), "the column title")
        local actions = windowActions()
        for _, id in ipairs({ DUST, VD }) do
            local a = actions[id]
            assert.are.equal("Sell", a.text)
            assert.is_true(a.enabled)
            assert.is_truthy(a.tip:find("on its Sell tab", 1, true))
            a.onClick()
            opened(id, TAB_OF[a.text], "Materials window")
        end
        ns.Materials.PutBack()
    end)

    it("says Buy and opens Buy in the Arcane Salvager tab, every row; no Runed Golden Rod row", function()
        ns.UI.Show()
        tabClick("Arcane Salvager")
        assert.is_truthy(titled(_G.SalvagerFrame, "Auction"), "the column title")
        local bp = mainRow(BLUEPRINT)
        for _, id in ipairs({ BLUEPRINT, VD, LNE }) do
            local b = mainRow(id).buy
            assert.are.equal("Buy", b:GetText())
            assert.is_true(b:IsShown() and b:IsEnabled())
            assert.is_truthy(rawget(b, "tip"):find("on its Buy tab", 1, true))
            b:Click()
            opened(id, TAB_OF[b:GetText()], "Arcane Salvager tab")
        end
        assert.is_true(bp.buy:IsShown())
        assert.is_nil(mainRow(ROD))
        local n = 0
        for _, row in ipairs(ns.UI.rows) do
            if row:IsShown() and row.item then
                n = n + 1
                assert.are.equal("Buy", row.buy:GetText())
                assert.is_true(row.buy:IsEnabled())
            end
        end
        assert.are.equal(4, n)
    end)

    it("keeps each place's text and tab when the bag count changes", function()
        local function check(place)
            ns.UI.Show()
            tabClick("Materials")
            for _, id in ipairs({ DUST, VD }) do
                local b = mainRow(id).buy
                assert.are.equal("Sell", b:GetText(), place)
                b:Click()
                opened(id, "sell", place .. ", Materials tab")
            end
            tabClick("Arcane Salvager")
            for _, id in ipairs({ VD, LNE }) do
                local b = mainRow(id).buy
                assert.are.equal("Buy", b:GetText(), place)
                b:Click()
                opened(id, "buy", place .. ", Arcane Salvager tab")
            end
            ns.Materials.PopOut()
            ns.Materials.Refresh()
            local actions = windowActions()
            for _, id in ipairs({ DUST, VD }) do
                assert.are.equal("Sell", actions[id].text, place)
                actions[id].onClick()
                opened(id, "sell", place .. ", Materials window")
            end
            ns.Materials.PutBack()
        end
        check("dust held, Vision Dust none")
        env.bags[DUST], env.bags[VD] = nil, 4
        env.bagSlots = { [3] = VD }
        ns.UI.Refresh()
        check("dust none, Vision Dust held")
        env.bags[DUST], env.bags[VD] = 7, nil
        env.bagSlots = { [2] = DUST }
        ns.UI.Refresh()
    end)
end)
