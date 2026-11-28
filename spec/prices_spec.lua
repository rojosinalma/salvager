local wow = require("spec.wow")
local helper = require("spec.helper")

-- Thin markets and TSM as a second source (SDD 3, 67b, 131). The numbers are the user's scans of 2026-11-28
-- (Large Glimmering Shard 11084, Small Radiant Shard 11177, Soul Dust 11083) and TSM's AppHelper data of that day.
describe("Material price sanity", function()
    local env, ns
    local DUST, LGS, SRS = 11083, 11084, 11177
    local GASTRAL, LASTRAL = 11082, 10998

    -- A fake TSM_API: values[source][itemString] = copper; `calls` counts the questions.
    local function fakeTsm(values)
        local api = { calls = 0 }
        function api.GetCustomPriceValue(source, itemString)
            api.calls = api.calls + 1
            if source == "Broken" then error("boom") end
            return values[source] and values[source][itemString]
        end
        return api
    end

    setup(function()
        env = wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    before_each(function()
        ns.Tsm.Clear()
        _G.TSM_API = nil
        for _, id in ipairs({ DUST, LGS, SRS, GASTRAL, LASTRAL }) do ns.db.prices[id] = nil end
    end)

    teardown(function() _G.TSM_API = nil end)

    describe("a thin scan", function()
        it("keeps the average when the cheapest 20 units lie close together (dust: unchanged)", function()
            -- Soul Dust's last scan: 20 units over 1 line at 4.81s; two lines 4.81s and 4.90s.
            assert.are.same({ 481, false }, { ns.Prices.PriceOfLines({ { 481, 20 } }) })
            assert.are.same({ 486, false }, { ns.Prices.PriceOfLines({ { 481, 10 }, { 490, 10 } }) })
            -- Up to 1.5x the cheapest: still the average.
            assert.are.same({ 475, false }, { ns.Prices.PriceOfLines({ { 400, 10 }, { 500, 5 }, { 600, 5 } }) })
        end)

        it("takes the units' median when the 20 units reach listings over 1.5x the cheapest", function()
            -- Small Radiant Shard with a few cheap ones and expensive ones behind: 4 at 72.36s, 4 at 80s, 12 at 2g.
            local p, thin = ns.Prices.PriceOfLines({ { 7236, 4 }, { 8000, 4 }, { 19999, 12 } })
            assert.is_true(thin)
            assert.are.equal(19999, p)   -- the 10th unit costs 2g: most of the 20 are there
            p = ns.Prices.PriceOfLines({ { 7236, 6 }, { 8000, 6 }, { 19999, 8 } })
            assert.are.equal(8000, p)    -- average 1g22s: the median 80s
            -- One cheap unit does not drag it down either: 1 at 10s, 19 at 80s.
            assert.are.equal(8000, (ns.Prices.PriceOfLines({ { 1000, 1 }, { 8000, 19 } })))
        end)

        it("reads the median from the auction house and logs it", function()
            env.ah.commodities[DUST] = { { unitPrice = 4000, quantity = 8 }, { unitPrice = 4500, quantity = 4 },
                { unitPrice = 19999, quantity = 8 }, { unitPrice = 30000, quantity = 50 } }
            local e = ns.Prices.ReadCommodity(DUST, 20)
            assert.are.same({ 4500, 20, 3, 4000, true }, { e.p, e.units, e.listings, e.lo, e.thin })
            assert.are.equal(math.floor((8 * 4000 + 4 * 4500 + 8 * 19999) / 20 + 0.5), e.avg)
            env.ah.commodities[DUST] = nil
        end)
    end)

    describe("the ceiling", function()
        it("is the 24 h median when fewer units than the price's units are listed (Small Radiant Shard)", function()
            local H = helper.load().History
            local h = {}
            -- The scans before the last one: 83.12s to 85.55s; the last found 8 units at 1g99s99c.
            for i, p in ipairs({ 8312, 8312, 8400, 8522, 8550, 8378, 8370, 8350, 8350, 8349 }) do
                H.Add(h, SRS, i * 600, p, p, 1000)
            end
            assert.are.equal(8360, H.Ceiling(h, SRS, 7000, 8, 20))     -- 8 < 20 units: the median
            assert.are.equal(10450, H.Ceiling(h, SRS, 7000, 20, 20))   -- 20 units: 1.25 x the median
            assert.are.equal(8360, H.Ceiling(h, SRS, 7000, 8))         -- THIN_UNITS is 20
            assert.are.equal(10450, H.Ceiling(h, SRS, 7000, 8, 5))     -- the price setting at 5 units
        end)
    end)

    describe("the TSM reader", function()
        local Tsm = helper.load().Tsm

        it("gives nothing without TSM's API", function()
            assert.is_nil(Tsm.Values(nil, LGS, 0))
            assert.is_nil(Tsm.Values({}, LGS, 0))
            assert.is_nil(Tsm.Fill(nil))
            assert.are.same({ 500, false }, { (Tsm.Guard(500, nil)), select(2, Tsm.Guard(500, nil)) })
        end)

        it("reads AuctionDB's sources by item string, caches them, and survives an error", function()
            local api = fakeTsm({ DBMinBuyout = { ["i:11084"] = 3797 }, DBMarket = { ["i:11084"] = 4008 },
                DBRegionMarketAvg = { ["i:11084"] = 5000 } })
            local v = Tsm.Values(api, LGS, 100)
            assert.are.same({ min = 3797, market = 4008, region = 5000 }, v)
            local calls = api.calls
            Tsm.Values(api, LGS, 200)
            assert.are.equal(calls, api.calls)                -- cached
            Tsm.Values(api, LGS, 100 + Tsm.CACHE_SECONDS)
            assert.are.equal(calls * 2, api.calls)            -- asked again
            local saved = Tsm.SOURCES
            Tsm.SOURCES = { min = "Broken" }
            Tsm.Clear()
            assert.are.same({}, Tsm.Values(api, LGS, 0))
            Tsm.SOURCES = saved
        end)

        it("guards with the realm's market value, else the region's, and fills with the lowest realm value", function()
            assert.are.same({ 4008, true, 4008, "realm" }, { Tsm.Guard(6239, { market = 4008, region = 5000 }) })
            assert.are.same({ 6000, false, 4008, "realm" }, { Tsm.Guard(6000, { market = 4008 }) })
            assert.are.same({ 5000, true, 5000, "region" }, { Tsm.Guard(9220, { region = 5000 }) })
            assert.are.equal(3797, Tsm.Fill({ min = 3797, recent = 3859, market = 4008, region = 5000 }))
            assert.are.equal(5000, Tsm.Fill({ region = 5000 }))
        end)
    end)

    describe("prices with TSM installed", function()
        it("uses TSM's market value when ours is over 1.5x it, marked ~ (Large Glimmering Shard)", function()
            -- The last scan: 92.20s over 20 units, the ceiling 62.39s; TSM's realm market value 40.08s.
            ns.db.prices[LGS] = { p = 9220, lo = 9220, units = 20, listings = 1, t = env.clock, cap = 6239 }
            assert.are.equal(6239, ns.PriceOf(LGS))           -- no TSM: the ceiling, as before
            _G.TSM_API = fakeTsm({ DBMarket = { ["i:11084"] = 4008 }, DBMinBuyout = { ["i:11084"] = 3797 } })
            local info = ns.PriceInfo(LGS)
            assert.are.same({ 4008, "guard", 6239, 4008, "realm" }, { info.p, info.src, info.ours, info.tsm, info.tsmKind })
            assert.are.equal(4008, ns.PriceOf(LGS))
            assert.are.equal("~", ns.PriceMark(info))
            assert.are.equal(string.format("TSM's market value %s, yours %s: the lower is used", ns.Money(4008), ns.Money(6239)),
                ns.PriceNote(info))
            ns.db.settings.tsmPrices = false
            assert.are.equal(6239, ns.PriceOf(LGS))           -- turned off
            ns.db.settings.tsmPrices = true
        end)

        it("leaves a price within 1.5x of TSM's alone (dust)", function()
            ns.db.prices[DUST] = { p = 481, units = 20, t = env.clock }
            _G.TSM_API = fakeTsm({ DBMarket = { ["i:11083"] = 425 } })
            local info = ns.PriceInfo(DUST)
            assert.are.same({ 481, "scan" }, { info.p, info.src })
            assert.is_nil(ns.PriceMark(info))
        end)

        it("fills a missing or day-old price with TSM's lowest realm value, marked TSM", function()
            _G.TSM_API = fakeTsm({ DBMinBuyout = { ["i:11177"] = 7236 }, DBRecent = { ["i:11177"] = 7266 },
                DBMarket = { ["i:11177"] = 7576 } })
            local info = ns.PriceInfo(SRS)
            assert.are.same({ 7236, "tsm" }, { info.p, info.src })
            assert.are.equal("TSM", ns.PriceMark(info))
            ns.db.prices[SRS] = { p = 8350, units = 20, t = env.clock - 25 * 3600 }
            ns.Tsm.Clear()
            assert.are.equal(7236, ns.PriceOf(SRS))           -- older than a day
            _G.TSM_API = nil
            ns.Tsm.Clear()
            assert.are.equal(8350, ns.PriceOf(SRS))           -- no TSM: the old price, as before
        end)

        it("fills an essence from its other form before TSM", function()
            ns.db.prices[GASTRAL] = { p = 1718, units = 20, t = env.clock }
            _G.TSM_API = fakeTsm({ DBMinBuyout = { ["i:10998"] = 700 } })
            local info = ns.PriceInfo(LASTRAL)
            assert.are.same({ 573, "pair", "~" }, { info.p, info.src, ns.PriceMark(info) })
        end)

        it("logs the guard at the scan", function()
            _G.TSM_API = fakeTsm({ DBMarket = { ["i:11084"] = 4008 } })
            env.ah.commodities[LGS] = { { unitPrice = 9220, quantity = 703 } }
            ns.Prices.Store(LGS)
            assert.are.equal(9220, ns.db.prices[LGS].p)
            assert.are.equal(4008, ns.PriceOf(LGS))
            local found
            for _, rec in ipairs(ns.LogBook.Records()) do
                if rec.msg:find("TSM's realm market value", 1, true) then found = rec end
            end
            assert.is_truthy(found)
            env.ah.commodities[LGS] = nil
        end)
    end)
end)
