local wow = require("spec.wow")

-- While a purchase or a request is on its way, a Buy is off and back by itself: the user does not want its red
-- explanation (the user, 2026-11-29: "Remove the red explanation text from the buy button when an auction is being
-- processed"). With the mouse resting on Buy Top for fast clicks, each purchase swapped its tooltip to the red line
-- "The auction house is still answering your last purchase ...". The reason stays with the button (b.reason: the
-- gates' "off with a reason"); a reason that does not end by itself (no gold, the auction house closed) stays red.
describe("A Buy on its way says nothing in red (the user, 2026-11-29)", function()
    local env, ns, tip
    local BOOTS = 5001
    local BOOTS_LINK = "|cnIQ2:|Hitem:5001::::::::30:::::|h[Test Boots]|h|r"
    local KEY = { itemID = BOOTS, itemLevel = 28, itemSuffix = 0 }
    local VD = 11137   -- (Vision Dust: a commodity of the Buy tab)

    local function scan(n)
        ns.Scanner.Stop()
        env.ah.fullBrowse = true
        env.ah.browse = { { itemKey = KEY, minPrice = 100, totalQuantity = n } }
        local results = {}
        for i = 1, n do results[i] = { auctionID = 9 + i, buyoutAmount = 99 + i, itemLink = BOOTS_LINK } end
        env.ah.itemResults[BOOTS] = results
        ns.Scanner.Scan(true)
        wow.fire(ns, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        for _ = 1, 60 do
            local task = ns.Queue.current
            if task and task.itemKey then wow.fire(ns, "ITEM_SEARCH_RESULTS_UPDATED", task.itemKey) end
            wow.tick(ns, 0.2)
            if ns.Scanner.state == "idle" then break end
        end
        ns.Scanner.Stop()
        wow.tick(ns, 1.2)
        assert.are.equal(n, #ns.Scanner.deals)
    end
    --- The tooltip `b` shows on hover: { shown, lines = { { text, red } } }.
    local function hover(b)
        tip.lines, tip.shown = {}, false
        b.scripts.OnEnter(b)
        local out = { shown = tip.shown, lines = tip.lines }
        b.scripts.OnLeave(b)
        return out
    end
    local function red(t)
        local out = {}
        for _, l in ipairs(t.lines) do if l.red then out[#out + 1] = l.text end end
        return table.concat(out, "\n")
    end

    setup(function()
        env = wow.install()
        env.items[BOOTS] = { name = "Test Boots", quality = 2, ilvl = 28, req = 23, classID = 4 }
        env.items[VD] = { name = "Vision Dust", quality = 1, ilvl = 40, classID = 7, commodity = true }
        for _, m in ipairs({ { 11083, "Soul Dust" }, { 11082, "Greater Astral Essence" }, { 11084, "Large Glimmering Shard" } }) do
            env.items[m[1]] = { name = m[2], quality = 1, ilvl = 1, classID = 7 }
        end
        -- The tooltip keeps its lines and whether a line is red (its colour, or a red colour code in the text).
        tip = _G.GameTooltip
        local function add(text, r, g, b)
            text = tostring(text or "")
            local isRed = (r == 1 and (g or 1) < 0.5 and (b or 1) < 0.5) or text:find("|cffff[0-6]", 1) ~= nil
            table.insert(tip.lines, { text = text, red = isRed })
        end
        tip.lines = {}
        tip.SetOwner = function() tip.lines, tip.shown = {}, false end
        tip.SetText = function(_, t, r, g, b) tip.lines = {} add(t, r, g, b) end
        tip.AddLine = function(_, t, r, g, b) add(t, r, g, b) end
        tip.AddDoubleLine = function(_, a, b2) add(tostring(a) .. "  " .. tostring(b2)) end
        tip.Show = function() tip.shown = true end
        tip.Hide = function() tip.shown = false end
        tip.IsOwned = function() return false end
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        local s = ns.db.settings
        s.priceRescan = 0
        wow.filters(ns, { gear = "armor", minProfit = 0, minReturn = 0 })
        for _, id in ipairs({ 11083, 11082, 11084 }) do ns.db.prices[id] = { p = 433, units = 20, t = env.clock } end
        ns.UI.Show()
        ns.UI.view = "deals"
        ns.UI.Refresh()
        scan(2)
        ns.UI.Refresh()
    end)

    it("Buy Top and a Gear row's Buy, while the auction house answers your last purchase", function()
        local top = hover(ns.UI.buyTop)
        assert.is_true(ns.UI.buyTop:IsEnabled())
        assert.are.equal("", red(top))
        ns.UI.buyTop.scripts.OnClick(ns.UI.buyTop)                -- a purchase on its way
        assert.is_true(#env.ah.bids > 0)
        env.ah.ready = false
        wow.tick(ns, 0.1)
        ns.UI.Refresh()
        local b = ns.UI.buyTop
        assert.is_false(b:IsEnabled())                            -- off: a click now would be lost
        assert.is_truthy(rawget(b, "reason"))                     -- (the reason stays with it)
        assert.are.equal("...", b:GetText())                       -- (until the answer of the last purchase)
        -- A click meanwhile (the real client, 06:34: five of them): nothing sent, an INFO line, never a WARN.
        local bids = #env.ah.bids
        ns.db.buyResendBlocked = true
        ns.Scanner.Buy(ns.Scanner.deals[#ns.Scanner.deals], true)
        assert.are.equal(bids, #env.ah.bids)
        local said
        for _, rec in ipairs(ns.LogBook.Records()) do
            if tostring(rec.msg):find("still answering", 1, true) then said = rec end
        end
        assert.is_table(said, "the log line of the click")
        assert.are.equal("INFO", said.lvl)
        assert.is_truthy(said.msg:find("Buy Top clicked while the auction house was still answering (the last "
            .. "purchase): nothing sent", 1, true), said.msg)
        local t = hover(b)
        assert.are.equal("", red(t))
        assert.is_false(t.shown)                                   -- (no tooltip on Buy Top, SDD 145f)
        local it = hover(ns.UI.topItem)                            -- the gear above it: what the next click buys
        assert.are.equal("", red(it))
        assert.is_truthy(it.lines[1] and it.lines[1].text:find("Test Boots", 1, true), "the gear the next click buys")
        -- A Gear row's Buy: off, no tooltip at all (it had only the red reason).
        for _, row in ipairs(ns.UI.list.tableParts.rows) do
            if row:IsShown() and row.item and row.item.deal then
                assert.is_false(row.buy:IsEnabled())
                assert.is_truthy(rawget(row.buy, "reason"))
                local rt = hover(row.buy)
                assert.are.equal("", red(rt))
                assert.is_false(rt.shown)
            end
        end
        -- Gear Details' Buy.
        local d = ns.Scanner.deals[#ns.Scanner.deals]
        ns.GearWindow.Open(d)
        local gb
        local function walk(x)
            for _, c in ipairs(x._children or {}) do
                if c.kind == "Button" and tostring(c.text) == "Buy" or tostring(c.text) == "..." then gb = gb or c end
                walk(c)
            end
        end
        walk(_G.SalvagerGearFrame)
        assert.is_table(gb, "Gear Details' Buy")
        assert.is_false(gb:IsEnabled())
        assert.are.equal("", red(hover(gb)))
        _G.SalvagerGearFrame:Hide()
        env.ah.ready = true
        wow.fire(ns, "AUCTION_HOUSE_PURCHASE_COMPLETED", env.ah.bids[#env.ah.bids].id)
        wow.fire(ns, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
        wow.tick(ns, 0.3)
        ns.UI.Refresh()
    end)

    it("the Auction window's Buy cheapest N, while a purchase or a request is on its way", function()
        env.ah.commodities[VD] = { { unitPrice = 900, quantity = 5, numOwnerItems = 0 } }
        ns.Auction.Open(VD, "buy")
        local buy = _G.SalvagerBuyPanel
        env.ah.ready = false
        wow.tick(ns, 0.2)
        assert.is_false(buy.buy:IsEnabled())
        assert.is_truthy(rawget(buy.buy, "reason"))   -- (a purchase or a request on its way)
        assert.are.equal("", red(hover(buy.buy)))
        env.ah.ready = true
        wow.tick(ns, 0.2)
    end)

    it("keeps a reason that does not end by itself red: the auction house closed", function()
        wow.fire(ns, "AUCTION_HOUSE_CLOSED")
        ns.UI.Refresh()
        local t = hover(ns.UI.buyTop)
        assert.is_false(ns.UI.buyTop:IsEnabled())
        assert.is_truthy(red(t):find("auction house", 1, true), "the closed auction house's reason, in red")
    end)
end)
