local wow = require("spec.wow")

-- The Auction window after the picture review (review-pictures.md findings 1, 5, 13-17, 28-30; SDD 132i).
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end

describe("The Auction window after the picture review (SDD 132i)", function()
    local env, ns, sell, buy
    local DUST = 11083

    setup(function()
        env = wow.install({ layout = true })
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        env.bags[DUST] = 5
        env.bagSlots = { [2] = DUST }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        -- A price stored by an older scan (as the user's data has), no search of the client at hand.
        ns.db.prices[DUST] = { p = 1832, lo = 1832, units = 20, t = env.clock - 2 * 3600 }
        ns.Auction.Open(DUST, "sell")           -- (the auction house is closed)
        sell = _G.SalvagerPostFrame
        buy = _G.SalvagerBuyPanel
    end)

    it("1: says the lowest listing is the last scan's, with its age, and never 'Nobody else lists it' without a search",
        function()
        local line = plain(sell.lines[1]:GetText())
        assert.is_truthy(line:find("Lowest listing at the last scan, 2 h ago:", 1, true), line)
        local note = sell.list.getRow(sell.list.count).cells[1]
        assert.is_truthy(plain(note):find("Not searched: open the auction house.", 1, true), plain(note))
        assert.is_truthy(plain(sell.marketLines[1]:GetText()):find("not known", 1, true))
        -- With the last scan's lines kept: they show, with their age.
        ns.LastScan.Put(DUST, { { p = 1832, q = 12, mine = 0, who = { "" } }, { p = 1900, q = 4, mine = 0, who = {} } },
            env.clock - 600)
        ns.Auction.Refresh()
        assert.are.equal("Others listed 16 units in 2 price lines", plain(sell.marketLines[1]:GetText()))
        assert.are.equal("At the last scan, 10 min ago", plain(sell.marketLines[2]:GetText()))
        local prices = {}
        for r = 1, sell.list.count do
            local row = sell.list.getRow(r)
            if row.pick and not row.group then prices[#prices + 1] = row.pick end
        end
        assert.are.same({ 1832, 1900 }, prices)
        -- A last scan newer than the stored price: the line and Undercut lowest follow the scan on show.
        ns.LastScan.Put(DUST, { { p = 1500, q = 3, mine = 0, who = { "" } } }, env.clock - 300)
        ns.Auction.Refresh()
        line = plain(sell.lines[1]:GetText())
        assert.is_truthy(line:find("Lowest listing at the last scan, 5 min ago: 15", 1, true), line)
        sell.toLowest:Click()
        assert.are.equal(1499, sell.price:Get())
    end)

    it("13: puts the price of the Your price and Your break-even lines under Price each, their names after it", function()
        local rows = ns.Post.MarketRows({ rows = { { price = 400, qty = 3, mine = 0 } }, units = 3, listings = 1 }, 500, 450)
        for _, row in ipairs(rows) do
            local first = plain(row.cells[1])
            if first:find("Your") then
                assert.is_truthy(first:find("^%d"), first)        -- the price first, under Price each
                assert.are.equal("", row.cells[2])                -- nothing under Units
            end
        end
    end)

    it("13: gives every listing cell of the Sell table its own colour code (a reused font string keeps none)", function()
        local market = { rows = { { price = 400, qty = 3, mine = 2 }, { price = 900, qty = 5, mine = 0 } }, units = 8,
            listings = 2 }
        for _, row in ipairs(ns.Post.MarketRows(market, 500, 300)) do
            for i, cell in ipairs(row.cells) do
                if cell ~= "" then assert.is_truthy(cell:find("^|c%x%x%x%x%x%x%x%x"), i .. ": " .. cell) end
            end
        end
    end)

    it("14, 29: names the counts of the Sell tab in full, 'price lines' as the Buy tab does", function()
        local ahead
        for _, l in ipairs(sell.marketLines) do
            if plain(l:GetText()):find("^Ahead") then ahead = plain(l:GetText()) end
        end
        assert.is_truthy(ahead and ahead:find("^Ahead of your price: %d+ units in %d+ price lines?$"), tostring(ahead))
        assert.is_nil(plain(sell.marketLines[1]:GetText()):find("listings", 1, true))
    end)

    it("15: switches Undercut lowest and Break-even off with the reason when there is nothing to set", function()
        ns.db.prices[DUST] = { p = nil, units = 0, listings = 0, t = env.clock - 60 }
        ns.db.lastScan[DUST] = nil
        ns.Auction.Refresh()
        assert.is_false(sell.toLowest:IsEnabled())
        assert.is_truthy(tostring(rawget(sell.toLowest, "reason")):find("nothing to undercut", 1, true))
        assert.is_false(sell.toEven:IsEnabled())
        assert.is_truthy(tostring(rawget(sell.toEven, "reason")):find("no break-even", 1, true))
        ns.db.prices[DUST] = { p = 1832, lo = 1832, units = 20, t = env.clock - 2 * 3600 }
    end)

    it("16: fills the Sell tab when it is picked after Buy (no empty form): its heading, the reason Post is off", function()
        ns.Auction.Open(DUST, "buy")
        ns.Auction.Select("sell")
        assert.are.equal("Soul Dust", sell.name:GetText())
        assert.is_false(sell.post:IsEnabled())
        assert.is_truthy(tostring(rawget(sell.post, "reason")):find("closed", 1, true))
        assert.is_true((sell.list.count or 0) >= 1)
    end)

    it("5, 17, 28: names the Buy tab's two averages apart, yours in a column, the explanation behind the ?", function()
        ns.LastScan.Put(DUST, { { p = 1500, q = 24, mine = 5, who = { "Thrallbank" }, n = 2 },
            { p = 1600, q = 30, mine = 0, who = { "" }, n = 1 } }, env.clock - 600)
        ns.Auction.Open(DUST, "buy")
        assert.are.equal("1", buy.qty:GetText())                -- (it opens with 1, 0.4.14)
        assert.is_truthy(plain(buy.lines[2]:GetText()):find("Avg price each of these 1:", 1, true))
        -- The stored price stays the market's average of the cheapest 20 (the units its scan took), and says so.
        assert.is_truthy(plain(buy.lines[3]:GetText()):find("avg of the cheapest 20", 1, true), plain(buy.lines[3]:GetText()))
        buy.qty:SetText("20")
        buy.qty.scripts.OnTextChanged(buy.qty, true)
        assert.is_truthy(plain(buy.lines[2]:GetText()):find("Avg price each of these 20:", 1, true))
        assert.is_truthy(plain(buy.lines[3]:GetText()):find("scanned 2 h ago", 1, true), plain(buy.lines[3]:GetText()))
        local titles = {}
        for i, c in ipairs(buy.list.columns) do titles[i] = c[1] end
        assert.are.same({ "Price each", "Yours", "Units", "Total units up to here" }, titles)   -- (no Seller, 0.4.14)
        local row = buy.list.getRow(1)
        assert.are.same({ plain(ns.Money(1500)), "5", "24" }, { plain(row.cells[1]), plain(row.cells[2]), plain(row.cells[3]) })
        assert.are.equal("LEFT", ns.Widgets.ColumnJustify(1, buy.list.columns))   -- (the first column, SDD 153)
        for r = 1, buy.list.count do
            assert.is_nil(plain(buy.list.getRow(r).cells[3]):find("yours", 1, true))
            for _, c in ipairs(buy.list.getRow(r).cells) do
                assert.is_nil(plain(c):find("Thrallbank", 1, true))
                assert.is_nil(plain(c):find("seller", 1, true))
            end
        end
        -- No static paragraph on the form; it is behind the "?".
        for _, l in ipairs(buy.lines) do assert.is_nil(plain(l:GetText()):find("at most", 1, true)) end
        assert.is_nil(plain(buy.warn:GetText()):find("at most", 1, true))
        assert.is_table(buy.help)
        assert.is_truthy(table.concat(ns.Auction.BuyHelp(), " "):find("at most 5% over the total", 1, true))
        assert.is_truthy(plain(buy.marketLines[2]:GetText()):find("in 2 price lines", 1, true))
    end)

    it("30: keeps the Sell tab's facts no wider than its table, scanned and closed (the sim's gate, 0.4.10)", function()
        local lines = {}
        for i = 1, 30 do lines[i] = { p = 1500 + i * 13, q = i * 4, mine = i % 6 == 0 and 5 or 0, who = { "" } } end
        ns.LastScan.Put(DUST, lines, env.clock - 2 * 3600)
        ns.Auction.Open(DUST, "sell")
        local list = sell.list
        local tableW = rawget(list, "neededWidth")
        assert.is_number(tableW)
        for i, l in ipairs(sell.marketLines) do
            local w = l:GetStringWidth()
            assert.is_true(w <= tableW, string.format("fact %d (%s) %.0f px, the table %.0f", i, plain(l:GetText()), w,
                tableW))
        end
        -- And the window no wider than its table needs (+ the slack).
        local f = _G.SalvagerAuctionFrame
        assert.is_true(f:GetWidth() <= tableW + list.margin + 8, string.format("%.0f wide", f:GetWidth()))
    end)

    it("30: is as tall as its form or its table needs, no taller; a long table grows it, up to its scroll", function()
        local f = _G.SalvagerAuctionFrame
        ns.LastScan.Put(DUST, { { p = 1500, q = 24, mine = 0, who = { "" } }, { p = 1600, q = 30, mine = 0, who = {} } },
            env.clock - 600)
        ns.Auction.Open(DUST, "buy")
        local short = f:GetHeight()
        assert.is_true(short < 430, "height " .. short)      -- (0.4.7: 430 whatever it showed)
        local lines = {}
        for i = 1, 30 do lines[i] = { p = 1500 + i, q = 2, mine = 0, who = { "" } } end
        ns.LastScan.Put(DUST, lines, env.clock - 60)
        ns.Auction.Refresh()
        local tall = f:GetHeight()
        assert.is_true(tall > short)
        ns.Auction.Refresh()
        assert.are.equal(tall, f:GetHeight())                -- (stays put over refreshes)
        assert.is_true(tall <= ns.Auction.TOP + ns.Auction.LIST_TOP + 20 * (ns.Auction.ROWS_MAX + 1) + 6
            + ns.Auction.BOTTOM + 1)
    end)
end)
