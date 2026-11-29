local wow = require("spec.wow")

-- The Sell tab's convert hint wraps in its box, never cut (the client's self-check of 2026-11-29 06:29:33, 0.4.15:
-- "auction/sell cut text: Better: combine 3 into 1 Greater Nether "). The client keeps a wrapping text with no height
-- of its own one line high; the stand-in here does the same for that line.
describe("The Sell tab's convert hint is not cut (the client's log of 2026-11-29)", function()
    it("a lesser essence whose greater form pays more: the hint wraps in the height of its lines", function()
        local env = wow.install({ layout = true })
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        local E = ns.Data.ESS
        local lesser, greater = E.lnether, E.gnether
        env.items[lesser] = { name = "Lesser Nether Essence", quality = 2, ilvl = 1, classID = 7, commodity = true }
        env.items[greater] = { name = "Greater Nether Essence", quality = 2, ilvl = 1, classID = 7, commodity = true }
        env.bags[lesser] = 7
        env.bagSlots = { [3] = lesser }
        ns.db.prices[lesser] = { p = 500, lo = 500, t = env.clock - 60 }
        ns.db.prices[greater] = { p = 1700, lo = 1700, t = env.clock - 60 }
        ns.db.lastScan = ns.db.lastScan or {}
        ns.db.lastScan[lesser] = { t = env.clock - 30, lines = { { p = 500, q = 20 } } }
        ns.db.lastScan[greater] = { t = env.clock - 30, lines = { { p = 1700, q = 20 } } }
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        env.ah.commodities[lesser] = { { unitPrice = 500, quantity = 20, numOwnerItems = 0 } }
        env.ah.commodities[greater] = { { unitPrice = 1700, quantity = 20, numOwnerItems = 0 } }
        -- The client: a font string with no height of its own is one line high.
        local d = _G.SalvagerPostFrame
        if not d then ns.Auction.Open(lesser, "sell") d = _G.SalvagerPostFrame end
        -- (The stand-in answers any unknown field with a function: the form's own fields that may be nil read nil.)
        local base = getmetatable(d).__index
        setmetatable(d, { __index = function(_, k)
            if k == "market" or k == "otherMarket" then return nil end
            return type(base) == "table" and base[k] or base(d, k)
        end })
        local fs = d.convert
        local own
        local setH = fs.SetHeight
        fs.SetHeight = function(self, h) own = h return setH(self, h) end
        fs.GetHeight = function() return own or 12 end
        ns.Auction.Open(lesser, "sell")
        for _ = 1, 10 do
            wow.tick(ns, 0.2)
            local task = ns.Queue.current
            if task and task.itemID then wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", task.itemID) end
        end
        ns.Auction.Select("sell")
        local text = fs:GetText() or ""
        assert.is_truthy(text:find("Better: combine 3 into 1 Greater Nether Essence", 1, true), "the hint: " .. text)
        assert.is_number(own, "the hint has no height of its own")
        assert.is_true(own >= fs:GetStringHeight(), string.format("%.0f px for %.0f", own, fs:GetStringHeight()))
        for _, t in ipairs(ns.Widgets.CutTexts(_G.SalvagerAuctionFrame)) do
            assert.is_nil(t:find("Better: combine", 1, true), "cut: " .. t)
        end
    end)
end)
