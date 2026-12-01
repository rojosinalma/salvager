local wow = require("spec.wow")

-- The Sell tab of a material nobody else lists (the user, 2026-11-29: "I can't choose a price in the sell tab"):
-- the price boxes always take a price, a starting price from what is known, Break-even on with a break-even, Post on
-- with a quantity and a price (SDD 132k).
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end

describe("The Sell tab of a material nobody else lists (SDD 132k)", function()
    local env, ns, sell
    local DUST = 11083

    local function answer()
        for _ = 1, 10 do
            wow.tick(ns, 0.2)
            local c = ns.Queue.current
            if c and c.commodity then wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", c.commodity) end
        end
    end
    --- The tab of Soul Dust at the auction house, its search answered with no listing. `cost`: your cost each (a
    --- break-even), `stored`: a price Salvager had before.
    local function open(cost, stored)
        env = wow.install({ layout = true })
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        env.bags[DUST] = 5
        env.bagSlots = { [2] = DUST }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        if cost then ns.Ledger.SetStock(ns.db.ledger, DUST, 5, cost) end
        if stored then ns.db.prices[DUST] = { p = stored, lo = stored, t = env.clock - 2 * 3600 } end
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        env.ah.commodities[DUST] = {}
        ns.Auction.Open(DUST, "sell")
        answer()
        sell = _G.SalvagerPostFrame
        assert.is_true(sell:IsVisible())
        assert.is_nil(ns.Post.Suggest(DUST).lowest)
        for _, b in ipairs(sell.price.boxes) do assert.is_true(b:IsEnabled()) assert.is_true(b:IsVisible()) end
        assert.is_false(sell.toLowest:IsEnabled())
        assert.is_truthy(tostring(rawget(sell.toLowest, "reason")):find("nothing to undercut", 1, true))
        return plain(sell.lines[1]:GetText())
    end
    local function typePrice(gold)
        local box = sell.price.boxes[1]
        box:SetFocus()
        box:SetText(tostring(gold))
        box.scripts.OnTextChanged(box, true)
        box:ClearFocus()
        box.scripts.OnEditFocusLost(box)
    end

    it("with nothing known: the boxes empty, Post says 'Set a price', on once a price is typed", function()
        local line = open(nil, nil)
        for _, b in ipairs(sell.price.boxes) do assert.are.equal("", b:GetText()) end
        assert.is_truthy(line:find("No price known", 1, true), line)
        assert.is_false(sell.post:IsEnabled())
        assert.are.equal("Set a price.", rawget(sell.post, "reason"))
        assert.is_false(sell.toEven:IsEnabled())
        typePrice(2)
        assert.are.equal(20000, sell.price:Get())
        assert.is_true(sell.post:IsEnabled())
        sell.post:Click()
        assert.are.equal(1, #env.ah.posts)
        assert.are.equal(20000, env.ah.posts[1].unitPrice)
    end)

    it("with a break-even only: starts at the break-even + the cut, says so, Break-even on", function()
        local line = open(950, nil)                  -- (break-even 10s: 950 / 0.95)
        assert.are.equal(1050, sell.price:Get())
        assert.is_truthy(line:find("Starting price: your calculated break-even + 5 %", 1, true), line)
        assert.is_true(sell.post:IsEnabled())
        assert.is_true(sell.toEven:IsEnabled())
        sell.toEven:Click()
        assert.are.equal(1000, sell.price:Get())
        typePrice(3)
        assert.are.equal(31000, sell.price:Get())   -- (3 g typed over the 10 s)
        assert.is_true(sell.post:IsEnabled())
    end)

    it("with a stored price: starts at the last price seen, with its age, before the break-even", function()
        local line = open(950, 1832)
        assert.are.equal(1832, sell.price:Get())
        assert.is_truthy(line:find("Starting price: the last price seen, 2 h ago", 1, true), line)
        assert.is_true(sell.post:IsEnabled())
        assert.is_true(sell.toEven:IsEnabled())
    end)

    it("with a stored price and no break-even: the price, Break-even off with its reason, Post on", function()
        local line = open(nil, 1832)
        assert.are.equal(1832, sell.price:Get())
        assert.is_truthy(line:find("the last price seen", 1, true), line)
        assert.is_false(sell.toEven:IsEnabled())
        assert.is_true(sell.post:IsEnabled())
    end)
end)
