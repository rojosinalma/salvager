local wow = require("spec.wow")

describe("The last scan of each material (LastScan, SDD 132)", function()
    local env, ns
    local VD, BLUEPRINT = 11137, 273103

    local function answer(times)
        for _ = 1, times or 20 do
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
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
    end)

    it("keeps the cheapest 30 price lines of a commodity search, with yours and the sellers, and its time", function()
        local lines = {}
        for i = 40, 1, -1 do
            lines[#lines + 1] = { unitPrice = 700 + i * 10, quantity = 5, numOwnerItems = i == 2 and 3 or 0,
                owners = i == 1 and { "Thrallbank", "player" } or { "" }, totalNumberOfOwners = i == 1 and 2 or 1 }
        end
        env.ah.commodities[VD] = lines
        assert.is_nil(ns.LastScan.Get(VD))
        local done
        ns.Prices.Refresh(VD, function(ok) done = ok end)
        answer()
        assert.is_true(done)
        local e = ns.LastScan.Get(VD)
        assert.are.equal(env.clock, e.t)
        assert.are.equal(30, #e.lines)
        assert.are.equal(710, e.lines[1].p)
        assert.are.same({ "Thrallbank" }, e.lines[1].who)       -- (you are not a seller name)
        assert.are.equal(2, e.lines[2].q)                        -- others' units
        assert.are.equal(3, e.lines[2].mine)                     -- yours at that price
        assert.are.equal(1000, e.lines[30].p)
        assert.is_true(e.partial)                                -- (lines left out: the table says so)
        -- Kept in the saved data, not in the ledger (a backup copies the ledger only).
        assert.are.equal(e, ns.db.lastScan[VD])
        assert.is_nil(ns.db.ledger.lastScan)
    end)

    it("adds up the units a buyer can take at or under each price, and the cost of the cheapest N", function()
        local ladder = ns.LastScan.Ladder(VD)
        assert.are.equal(5, ladder[1].upTo)
        assert.are.equal(7, ladder[2].upTo)
        local c = ns.LastScan.Cost(VD, 8)
        assert.are.equal(8, c.qty)
        assert.are.equal(5 * 710 + 2 * 720 + 1 * 730, c.total)
        assert.are.equal(730, c.top)
        assert.is_false(c.short)
        assert.is_true(ns.LastScan.Cost(VD, 10000).short)
    end)

    it("is replaced by the next search, and says how old it is", function()
        env.ah.commodities[VD] = { { unitPrice = 650, quantity = 9, numOwnerItems = 0 } }
        env.clock = env.clock + 180
        wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", VD)
        local e = ns.LastScan.Get(VD)
        assert.are.equal(1, #e.lines)
        assert.is_nil(e.partial)
        env.clock = env.clock + 180
        assert.are.equal("3 min ago", ns.LastScan.AgoText(ns.LastScan.Age(VD)))
        assert.are.equal("now", ns.LastScan.AgoText(10))
        assert.are.equal("2 h ago", ns.LastScan.AgoText(7300))
        assert.are.equal("1 day ago", ns.LastScan.AgoText(90000))
        assert.are.equal("never", ns.LastScan.AgoText(nil))
    end)

    it("keeps an item search of the Blueprint as one line per auction; gear searches are not kept", function()
        env.ah.itemResults[BLUEPRINT] = { { auctionID = 1, buyoutAmount = 52000, quantity = 1 },
            { auctionID = 2, buyoutAmount = 48000, quantity = 1, containsOwnerItem = true } }
        wow.fire(ns, "ITEM_SEARCH_RESULTS_UPDATED", { itemID = BLUEPRINT, itemLevel = 0, itemSuffix = 0 })
        local e = ns.LastScan.Get(BLUEPRINT)
        assert.are.equal(2, #e.lines)
        assert.are.equal(48000, e.lines[1].p)
        assert.are.equal(1, e.lines[1].mine)
        assert.are.equal(0, e.lines[1].q)
        env.ah.itemResults[7001] = { { auctionID = 3, buyoutAmount = 900 } }
        wow.fire(ns, "ITEM_SEARCH_RESULTS_UPDATED", { itemID = 7001, itemLevel = 0, itemSuffix = 0 })
        assert.is_nil(ns.LastScan.Get(7001))
    end)
end)
