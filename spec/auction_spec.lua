local wow = require("spec.wow")

-- The Breakdown window's last scan and its Scan button, and the Salvager Auction window (Sell, Buy): SDD 132.

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- The rows' cells as the player reads them (no colour codes).
local function cellsOf(list)
    local out = {}
    for r = 1, rawget(list, "count") or 0 do
        local cells = {}
        for i, c in ipairs(list.getRow(r).cells) do cells[i] = plain(c) end
        out[#out + 1] = cells
    end
    return out
end

describe("The Breakdown window's last scan (SDD 132)", function()
    local env, ns, scan
    local DUST = 11083

    setup(function()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.Breakdown.Open(DUST)
        scan = ns.Breakdown.scanParts
    end)

    it("says why its table is empty and what fills it; Scan is off away from the auction house, with the reason", function()
        local rows = cellsOf(scan.list)
        assert.are.equal(1, #rows)
        assert.is_truthy(rows[1][1]:find("No scan of Soul Dust yet: click Scan Soul Dust at the auction house.", 1, true))
        assert.is_truthy(scan.title:GetText():find("never scanned", 1, true))
        assert.are.equal("Scan Soul Dust", scan.button:GetText())
        assert.is_false(scan.button:IsEnabled())
        assert.is_truthy(rawget(scan.button, "reason"):find("Open the auction house first", 1, true))
        assert.is_true(scan.auction:IsEnabled())
    end)

    it("scans the material through the queue at a click, and shows its price lines with yours and the sellers", function()
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        assert.is_true(scan.button:IsEnabled())
        env.ah.commodities[DUST] = {
            { unitPrice = 480, quantity = 20, numOwnerItems = 0, owners = { "" }, totalNumberOfOwners = 1 },
            { unitPrice = 520, quantity = 8, numOwnerItems = 3, owners = { "player", "Thrallbank" }, totalNumberOfOwners = 2 },
        }
        local sent = #env.ah.sent
        scan.button:Click()
        assert.are.equal("Scanning...", scan.button:GetText())
        assert.is_false(scan.button:IsEnabled())
        wow.tick(ns, 0.2)
        assert.are.equal(sent + 1, #env.ah.sent)
        wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", DUST)
        assert.are.equal("Scan Soul Dust", scan.button:GetText())
        local rows = cellsOf(scan.list)
        assert.are.equal(2, #rows)
        assert.are.equal("Unknown seller", rows[1][1])
        assert.are.equal(ns.Money(480), rows[1][2])
        assert.are.equal("20", rows[1][3])
        assert.are.equal("20", rows[1][4])
        assert.is_truthy(rows[2][1]:find("Thrallbank", 1, true) and rows[2][1]:find("You", 1, true))
        assert.is_truthy(rows[2][3]:find("5", 1, true) and rows[2][3]:find("+3 yours", 1, true))
        assert.are.equal("25", rows[2][4])
        assert.is_truthy(scan.title:GetText():find("last scan now", 1, true))
        assert.are.equal(480, ns.db.prices[DUST].lo)          -- the material's price follows the answer
        -- Its age in the heading, live.
        env.clock = env.clock + 600
        wow.tick(ns, 0.2)
        assert.is_truthy(scan.title:GetText():find("last scan 10 min ago", 1, true))
        -- Sortable by a click on a title (UI.md Tables 10): Price each, the dearest first, then the cheapest.
        assert.is_true(scan.list:Sortable(2))
        scan.list:SortBy(2)
        scan.list:Refresh()
        assert.are.equal(ns.Money(520), cellsOf(scan.list)[1][2])
        scan.list:SortBy(2)
        scan.list:Refresh()
        assert.are.equal(ns.Money(480), cellsOf(scan.list)[1][2])
        ns.db.sorts = nil
    end)

    it("never searches while a purchase is on its way: the click waits for it, the reason in the tooltip", function()
        local done = wow.buying(ns)
        local sent = #env.ah.sent
        scan.button:Click()
        wow.tick(ns, 0.3)
        assert.are.equal(sent, #env.ah.sent)
        assert.is_false(scan.button:IsEnabled())
        assert.is_truthy(rawget(scan.button, "reason"):find("A purchase is on its way", 1, true))
        done()
        wow.tick(ns, 1.5)
        assert.are.equal(sent + 1, #env.ah.sent)
        wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", DUST)
        assert.is_nil(ns.Breakdown.scanning[DUST])
    end)

    it("opens the Salvager Auction window from its footer: Buy when you hold none", function()
        scan.auction:Click()
        assert.is_true(_G.SalvagerAuctionFrame:IsShown())
        assert.are.equal("buy", ns.Auction.tab)
        assert.are.equal(DUST, ns.Auction.itemID)
        _G.SalvagerAuctionFrame:Hide()
    end)
end)

describe("The Salvager Auction window (SDD 132)", function()
    local env, ns, buy, sell
    local VD, BLUEPRINT = 11137, 273103

    local function answer(times)
        for _ = 1, times or 10 do
            wow.tick(ns, 0.2)
            local c = ns.Queue.current
            if c and c.commodity then wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", c.commodity) end
            if c and c.itemKey then wow.fire(ns, "ITEM_SEARCH_RESULTS_UPDATED", c.itemKey) end
        end
    end

    setup(function()
        env = wow.install()
        env.items[VD] = { name = "Vision Dust", quality = 1, ilvl = 40, classID = 7, commodity = true }
        env.items[BLUEPRINT] = { name = "Blueprint: Arcane Salvager", quality = 2, ilvl = 25, classID = 9,
            commodity = false }
        env.bags[VD] = 6
        env.bagSlots = { [3] = VD }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        env.ah.commodities[VD] = { { unitPrice = 900, quantity = 5, numOwnerItems = 0 },
            { unitPrice = 1000, quantity = 10, numOwnerItems = 0 } }
    end)

    it("opens on Sell when you hold some (the Post form, its price searched first), else on Buy", function()
        ns.Auction.Open(VD)
        assert.is_true(ns.Post.loading[VD])
        answer(2)
        sell = _G.SalvagerPostFrame
        assert.is_true(_G.SalvagerAuctionFrame:IsShown())
        assert.are.equal("sell", ns.Auction.tab)
        assert.are.equal(899, sell.price:Get())
        assert.are.equal("6", sell.qty:GetText())
        assert.is_true(sell.post:IsEnabled())
        -- One function opens either tab.
        ns.Auction.Open(VD, "buy")
        assert.are.equal("buy", ns.Auction.tab)
        buy = _G.SalvagerBuyPanel
        env.bags[VD] = 0
        ns.Auction.Open(VD)
        assert.are.equal("buy", ns.Auction.tab)
        env.bags[VD] = 6
    end)

    it("fills the Sell tab when its tab is clicked after Buy; the Blueprint cannot be posted, with the reason", function()
        ns.Auction.Open(VD, "buy")
        local tab
        for _, c in ipairs(_G.SalvagerAuctionFrame._children) do
            for _, b in ipairs(c._children or {}) do if rawget(b, "uiKind") == "tab" and b.text == "Sell" then tab = b end end
        end
        assert.is_table(tab)
        tab:Click()
        answer(2)
        assert.are.equal("sell", ns.Auction.tab)
        assert.are.equal("Vision Dust", sell.name:GetText())
        assert.are.equal("6", sell.qty:GetText())
        ns.Auction.Open(BLUEPRINT, "sell")
        assert.are.equal("sell", ns.Auction.tab)
        assert.is_false(sell.post:IsEnabled())
        assert.is_truthy(rawget(sell.post, "reason"):find("single auctions", 1, true))
        ns.Auction.Open(VD, "buy")
    end)

    it("shows the last scan's price lines and what the cheapest N cost; one click buys them, into stock", function()
        ns.Auction.Open(VD, "buy")
        buy.qty:SetText("8")
        buy.qty.scripts.OnTextChanged(buy.qty, true)
        assert.are.equal("Buy cheapest 8", buy.buy:GetText())
        assert.is_nil(rawget(buy.buy, "reason"))
        assert.is_true(buy.buy:IsEnabled())
        assert.is_truthy(buy.lines[1]:GetText():find("Total cost of the cheapest 8: " .. ns.Money(7500, "calculated"), 1, true))
        assert.are.equal(2, #cellsOf(buy.list))
        buy.buy:Click()
        assert.are.same({ kind = "start", itemID = VD, quantity = 8 }, env.ah.commodityBuys[#env.ah.commodityBuys])
        -- Never a second purchase while this one is on its way.
        assert.is_false(buy.buy:IsEnabled())
        assert.is_truthy(rawget(buy.buy, "reason"):find("on its way", 1, true))
        wow.fire(ns, "COMMODITY_PRICE_UPDATED", 938, 7500)
        env.money = env.money - 7500
        wow.fire(ns, "COMMODITY_PURCHASE_SUCCEEDED")
        assert.are.equal(8, ns.db.ledger.stock[VD].qty)
        assert.are.equal(7500, ns.db.ledger.stock[VD].cost)
        -- Its price lines are searched again after the purchase.
        local sent = #env.ah.sent
        wow.tick(ns, 1.5)
        assert.is_true(#env.ah.sent > sent)
        answer(2)
        assert.is_true(buy.buy:IsEnabled())
    end)

    it("switches Buy off while the auction house answers a request, and on the moment it is ready", function()
        env.ah.ready = false
        wow.tick(ns, 0.2)
        assert.is_false(buy.buy:IsEnabled())
        assert.is_truthy(rawget(buy.buy, "reason"):find("answering a request", 1, true))
        env.ah.ready = true
        wow.tick(ns, 0.2)
        assert.is_true(buy.buy:IsEnabled())
    end)

    it("buys the Blueprint's cheapest auction by the single-auction path", function()
        env.ah.itemResults[BLUEPRINT] = { { auctionID = 71, buyoutAmount = 52000, quantity = 1 },
            { auctionID = 72, buyoutAmount = 48000, quantity = 1 } }
        ns.Auction.Open(BLUEPRINT, "buy")
        answer(3)                                            -- (its search, made on show: the click buys at once)
        assert.are.equal("Buy cheapest", buy.buy:GetText())
        assert.is_true(buy.buy:IsEnabled())
        assert.are.equal(2, #cellsOf(buy.list))
        buy.buy:Click()
        assert.are.same({ id = 72, amount = 48000 }, env.ah.bids[#env.ah.bids])
        wow.fire(ns, "AUCTION_HOUSE_PURCHASE_COMPLETED", 72)
        assert.is_false(ns.Buy.Busy())
    end)

    it("stays open away from the auction house, with Buy and Post off and the reason", function()
        ns.Auction.Open(VD, "buy")
        wow.fire(ns, "AUCTION_HOUSE_CLOSED")
        assert.is_true(_G.SalvagerAuctionFrame:IsShown())
        assert.is_false(buy.buy:IsEnabled())
        assert.is_truthy(rawget(buy.buy, "reason"):find("Open the auction house first", 1, true))
        assert.is_false(buy.search:IsEnabled())
        ns.Auction.Open(VD, "sell")
        assert.are.equal("sell", ns.Auction.tab)
        assert.is_false(sell.post:IsEnabled())
        assert.is_truthy(rawget(sell.post, "reason"):find("closed", 1, true))
    end)
end)
