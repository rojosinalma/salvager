-- The Buy tab opens with a quantity of 1 (SDD 132, 0.4.14, the user: "The default amount to buy is 1."): from a row's
-- Buy button, from the Breakdown's Auction button and at a tab change to Buy. Typing, or a click on a price line (its
-- Units up to here), still changes it; "Buy cheapest N" and its cost follow. The Blueprint stays 1 (single auctions).
local wow = require("spec.wow")

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("The Buy tab's quantity (SDD 132)", function()
    local env, ns, buy
    local DUST, VD, BLUEPRINT, LNE = 11083, 11137, 273103, 11174

    setup(function()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        env.items[VD] = { name = "Vision Dust", quality = 1, ilvl = 40, classID = 7, commodity = true }
        env.items[LNE] = { name = "Lesser Nether Essence", quality = 2, ilvl = 40, classID = 7, commodity = true }
        env.items[BLUEPRINT] = { name = "Blueprint: Arcane Salvager", quality = 2, ilvl = 25, classID = 9,
            commodity = false }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.db.settings.priceUnits = 20
        for _, id in ipairs({ DUST, VD, LNE }) do
            ns.LastScan.Put(id, { { p = 480, q = 3, mine = 0, who = { "" }, n = 1 },
                { p = 520, q = 8, mine = 0, who = { "" }, n = 1 } }, env.clock - 60)
        end
        ns.Auction.Open(VD, "buy")
        buy = _G.SalvagerBuyPanel
        _G.SalvagerAuctionFrame:Hide()
    end)

    local function typed(n)
        buy.qty:SetText(tostring(n))
        buy.qty.scripts.OnTextChanged(buy.qty, true)
    end
    local function startsAt1(where)
        assert.are.equal("buy", ns.Auction.tab, where)
        assert.are.equal("1", buy.qty:GetText(), where)
        assert.are.equal("Buy cheapest 1", buy.buy:GetText(), where)
        -- Buy cheapest 1 costs the cheapest unit's price.
        assert.is_truthy(plain(buy.lines[1]:GetText()):find("Total cost of the cheapest 1: " .. ns.Money(480), 1, true),
            where .. ": " .. plain(buy.lines[1]:GetText()))
        assert.is_truthy(plain(buy.lines[2]:GetText()):find("Avg price each of these 1:", 1, true), where)
    end
    local function tabClick(frame, name)
        local function walk(x)
            for _, c in ipairs(x._children) do
                if rawget(c, "uiKind") == "tab" and tostring(c.text) == name then c:Click() return true end
                if walk(c) then return true end
            end
        end
        assert.is_true(walk(frame) == true, name)
    end

    it("starts at 1 from a row's Buy button (the Arcane Salvager tab), also after a typed value", function()
        ns.UI.Show()
        tabClick(_G.SalvagerFrame, "Arcane Salvager")
        local function rowOf(id)
            for _, row in ipairs(ns.UI.rows) do
                if row:IsShown() and row.item and row.item.itemID == id then return row end
            end
        end
        rowOf(VD).buy:Click()
        startsAt1("row Buy")
        typed(7)
        assert.are.equal("Buy cheapest 7", buy.buy:GetText())
        rowOf(VD).buy:Click()                                   -- (the same item again, the window still open)
        startsAt1("row Buy again")
        rowOf(LNE).buy:Click()
        startsAt1("row Buy, another item")
        _G.SalvagerAuctionFrame:Hide()
    end)

    it("starts at 1 from the Breakdown's Auction button", function()
        ns.Breakdown.Open(DUST)
        typed(9)
        ns.Breakdown.scanParts.auction:Click()                  -- (none in the bags: it opens on Buy)
        startsAt1("Breakdown's Auction")
        _G.SalvagerAuctionFrame:Hide()
    end)

    it("starts at 1 at a tab change to Buy; a click on a price line sets its Units up to here", function()
        ns.Auction.Open(VD, "buy")
        typed(5)
        tabClick(_G.SalvagerAuctionFrame, "Sell")
        tabClick(_G.SalvagerAuctionFrame, "Buy")
        startsAt1("tab change")
        local second
        for r = 1, buy.list.count do
            local row = buy.list.getRow(r)
            if row.upTo == 11 then second = row end
        end
        assert.is_table(second, "the line at 520")
        second.onClick()
        assert.are.equal("11", buy.qty:GetText())
        assert.are.equal("Buy cheapest 11", buy.buy:GetText())
        assert.is_truthy(plain(buy.lines[1]:GetText()):find("Total cost of the cheapest 11: " .. ns.Money(3 * 480 + 8 * 520),
            1, true), plain(buy.lines[1]:GetText()))
        typed(4)
        assert.are.equal("Buy cheapest 4", buy.buy:GetText())
        _G.SalvagerAuctionFrame:Hide()
    end)

    it("keeps the Blueprint at 1, its box off with the reason", function()
        ns.Auction.Open(BLUEPRINT, "buy")
        assert.are.equal("1", buy.qty:GetText())
        assert.is_false(buy.qty:IsEnabled())
        assert.is_truthy(tostring(rawget(buy.qty, "reason")):find("single auctions", 1, true))
        _G.SalvagerAuctionFrame:Hide()
    end)
end)
