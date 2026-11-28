-- The AH button of a row (SDD 132): the Materials tab, the Materials window and the Arcane Salvager tab open the
-- Salvager Auction window with ns.Auction.Open: on Sell when you hold some, else on Buy; off for Runed Golden Rod (it
-- binds when picked up), with the reason. It replaced the Post button.
local wow = require("spec.wow")

describe("The AH button of a row (SDD 132)", function()
    local env, ns
    local DUST, VD, ROD, BLUEPRINT = 11083, 11137, 11130, 273103

    setup(function()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        env.items[VD] = { name = "Vision Dust", quality = 1, ilvl = 40, classID = 7, commodity = true }
        env.items[BLUEPRINT] = { name = "Blueprint: Arcane Salvager", quality = 2, ilvl = 25, classID = 9,
            commodity = false }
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

    it("opens Sell for a material you hold and Buy for one you do not, from the main window's Materials tab", function()
        ns.UI.Show()
        tabClick("Materials")
        local held, none = mainRow(DUST), mainRow(VD)
        assert.are.equal("AH", held.buy:GetText())
        assert.is_true(held.buy:IsEnabled())
        assert.is_truthy(rawget(held.buy, "tip"):find("on Sell", 1, true))
        held.buy:Click()
        opened(DUST, "sell", "Materials tab, held")
        assert.is_true(none.buy:IsEnabled())                  -- (away from the auction house too: Buy says why)
        assert.is_truthy(rawget(none.buy, "tip"):find("on Buy", 1, true))
        none.buy:Click()
        opened(VD, "buy", "Materials tab, none")
    end)

    it("does the same from the Materials window", function()
        ns.Materials.PopOut()
        local actions = {}
        for _, fr in ipairs(env.frames) do
            local data = rawget(fr, "data")
            if type(data) == "table" and data.action and data.itemID then actions[data.itemID] = data.action end
        end
        assert.are.equal("AH", actions[DUST].text)
        actions[DUST].onClick()
        opened(DUST, "sell", "Materials window, held")
        assert.is_true(actions[VD].enabled)
        actions[VD].onClick()
        opened(VD, "buy", "Materials window, none")
        ns.Materials.PutBack()
    end)

    it("opens Buy for the Blueprint on the Arcane Salvager tab, and is off for Runed Golden Rod with the reason", function()
        ns.UI.Show()
        tabClick("Arcane Salvager")
        local bp, rod, vd = mainRow(BLUEPRINT), mainRow(ROD), mainRow(VD)
        assert.is_true(bp.buy:IsShown() and bp.buy:IsEnabled())
        bp.buy:Click()
        opened(BLUEPRINT, "buy", "Arcane Salvager tab, Blueprint")
        vd.buy:Click()
        opened(VD, "buy", "Arcane Salvager tab, Vision Dust")
        assert.is_true(rod.buy:IsShown())
        assert.is_false(rod.buy:IsEnabled())
        assert.is_truthy(rawget(rod.buy, "reason"):find("binds when picked up", 1, true))
        env.bags[VD] = 4
        env.bagSlots = { [2] = DUST, [3] = VD }
        ns.UI.Refresh()
        vd = mainRow(VD)
        vd.buy:Click()
        opened(VD, "sell", "Arcane Salvager tab, Vision Dust held")
    end)
end)
