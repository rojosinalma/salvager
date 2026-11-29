-- The Sell and Buy buttons of a row (SDD 132g, 0.4.14): the Materials tab and the Materials window say "Sell" and open
-- the Salvager Auction window on its Sell tab (off with none in the bags, with the reason), the Arcane Salvager tab
-- says "Buy" and opens Buy, whatever the bags hold; the text and the tab that opens always agree. The Runed Golden
-- Rod has no row (0.4.14). The column is titled "Auction" (UI.md Words 3: no verbs as titles).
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

    -- A Sell button: on with some in the bags (it opens the Sell tab), off with none, with the reason (the user,
    -- 2026-11-29: "like it used to be").
    local function sellOn(b, id, hold, where)
        assert.are.equal("Sell", b:GetText(), where)
        assert.is_true(b:IsEnabled(), where)
        assert.is_truthy(rawget(b, "tip"):find("on its Sell tab", 1, true), where)
        assert.is_truthy(rawget(b, "tip"):find(hold, 1, true), where)
        b:Click()
        opened(id, TAB_OF[b:GetText()], where)
    end
    local function sellOff(b, id, where)
        assert.are.equal("Sell", b:GetText(), where)
        assert.is_false(b:IsEnabled(), where)
        assert.are.equal("You hold no " .. env.items[id].name .. ": nothing to sell.", rawget(b, "reason"), where)
        b:Click()
        assert.is_falsy(_G.SalvagerAuctionFrame and _G.SalvagerAuctionFrame:IsShown(), where .. ": nothing opened")
    end
    local function actionOn(a, id, where)
        assert.are.equal("Sell", a.text, where)
        assert.is_true(a.enabled, where)
        assert.is_nil(a.reason, where)
        assert.is_truthy(a.tip:find("on its Sell tab", 1, true), where)
        a.onClick()
        opened(id, TAB_OF[a.text], where)
    end
    local function actionOff(a, id, where)
        assert.are.equal("Sell", a.text, where)
        assert.is_false(a.enabled, where)
        assert.are.equal("You hold no " .. env.items[id].name .. ": nothing to sell.", a.reason, where)
    end

    it("says Sell in the main window's Materials tab: on with some in the bags, off with none and why", function()
        ns.UI.Show()
        tabClick("Materials")
        assert.is_truthy(titled(_G.SalvagerFrame, "Auction"), "the column title")
        assert.is_falsy(titled(_G.SalvagerFrame, "AH"))
        sellOn(mainRow(DUST).buy, DUST, "You hold 7.", "Materials tab, held")
        sellOff(mainRow(VD).buy, VD, "Materials tab, none")
    end)

    it("says Sell in the Materials window: on with some, off with none and why", function()
        ns.Materials.PopOut()
        assert.is_truthy(titled(_G.SalvagerMaterialsFrame, "Auction"), "the column title")
        local actions = windowActions()
        actionOn(actions[DUST], DUST, "Materials window, held")
        actionOff(actions[VD], VD, "Materials window, none")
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

    it("follows a bag change: Sell on or off at the next refresh; the tab never follows the bags", function()
        local function check(place, held, none)
            ns.UI.Show()
            tabClick("Materials")
            sellOn(mainRow(held).buy, held, "You hold", place .. ", Materials tab")
            sellOff(mainRow(none).buy, none, place .. ", Materials tab")
            tabClick("Arcane Salvager")
            for _, id in ipairs({ VD, LNE }) do       -- (Buy, on, whatever the bags hold)
                local b = mainRow(id).buy
                assert.are.equal("Buy", b:GetText(), place)
                assert.is_true(b:IsEnabled(), place)
                b:Click()
                opened(id, "buy", place .. ", Arcane Salvager tab")
            end
            ns.Materials.PopOut()
            ns.Materials.Refresh()
            local actions = windowActions()
            actionOn(actions[held], held, place .. ", Materials window")
            actionOff(actions[none], none, place .. ", Materials window")
            ns.Materials.PutBack()
        end
        check("dust held, Vision Dust none", DUST, VD)
        -- The bags change (the client's event): the buttons follow without a click.
        env.bags[DUST], env.bags[VD] = nil, 4
        env.bagSlots = { [3] = VD }
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
        check("dust none, Vision Dust held", VD, DUST)
        env.bags[DUST], env.bags[VD] = 7, nil
        env.bagSlots = { [2] = DUST }
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
    end)
end)
