local wow = require("spec.wow")
local helper = require("spec.helper")

-- Thin markets and TSM as a second source (SDD 3, 67b, 134). Game facts only: the auction house's prices of
-- 2026-11-28 (Large Glimmering Shard 11084, Small Radiant Shard 11177, Soul Dust 11083: price each, units listed) and
-- TSM's AppHelper values of that day (Normal-Horde, PvP-Horde, region Forever-US), in copper.
describe("Material price sanity", function()
    local env, ns
    local DUST, LGS, SRS = 11083, 11084, 11177
    local GASTRAL, LASTRAL = 11082, 10998
    -- TSM's values (AppData.lua of 2026-11-28): minimum buyout, recent value, market value; region market value.
    local NORMAL = { [LGS] = { 3197, 3797, 3998 }, [SRS] = { 7235, 7235, 7570 }, [DUST] = { 426, 426, 425 } }
    local PVP = { [LGS] = { 5000, 5366, 5659 }, [SRS] = { 8699, 8699, 8712 }, [DUST] = { 409, 409, 460 } }
    local REGION = { [LGS] = 5792, [SRS] = 11556, [DUST] = 455 }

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

    -- TSM's API with `realm` as its realm, `alt` as its alt realm and the region's values (each optional).
    local function tsmWith(realm, alt, region)
        local v = { DBMinBuyout = {}, DBRecent = {}, DBMarket = {}, DBAltMinBuyout = {}, DBAltRecent = {},
            DBAltMarket = {}, DBRegionMarketAvg = {} }
        for id, x in pairs(realm or {}) do
            v.DBMinBuyout["i:" .. id], v.DBRecent["i:" .. id], v.DBMarket["i:" .. id] = x[1], x[2], x[3]
        end
        for id, x in pairs(alt or {}) do
            v.DBAltMinBuyout["i:" .. id], v.DBAltRecent["i:" .. id], v.DBAltMarket["i:" .. id] = x[1], x[2], x[3]
        end
        for id, x in pairs(region or {}) do v.DBRegionMarketAvg["i:" .. id] = x end
        return fakeTsm(v)
    end

    -- The scans before one, as price history: { seconds before it, price each, lowest, units listed }.
    local function history(id, points)
        ns.db.history[id] = {}
        for _, pt in ipairs(points) do ns.History.Add(ns.db.history, id, env.clock - pt[1], pt[2], pt[3], pt[4]) end
    end

    local function logged(text)
        for _, rec in ipairs(ns.LogBook.Records()) do
            if rec.msg:find(text, 1, true) then return rec end
        end
        return nil
    end

    setup(function()
        env = wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    before_each(function()
        ns.Tsm.Clear()
        _G.TSM_API = nil
        ns.db.settings.tsmPrices, ns.db.settings.tsmRealm = true, "auto"
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id], ns.db.history[m.id] = nil, nil end
    end)

    teardown(function() _G.TSM_API = nil end)

    describe("a thin scan", function()
        it("keeps the average when the cheapest 20 units lie close together (dust: unchanged)", function()
            -- Soul Dust's scans: 20 units in one line at 4.37s; or two lines 4.03s and 4.10s.
            assert.are.same({ 437, false }, { ns.Prices.PriceOfLines({ { 437, 20 } }) })
            assert.are.same({ 407, false }, { ns.Prices.PriceOfLines({ { 403, 10 }, { 410, 10 } }) })
            -- Up to 1.5x the cheapest: still the average (Small Radiant Shard 77.08s to 85.50s).
            assert.are.same({ 8129, false }, { ns.Prices.PriceOfLines({ { 7708, 10 }, { 8550, 10 } }) })
        end)

        it("takes the units' median when the 20 units reach listings over 1.5x the cheapest", function()
            -- 6 at 72.35s, 6 at 80s, 8 at 1g99s99c: average 1g22s, the median 80s.
            local p, thin = ns.Prices.PriceOfLines({ { 7235, 6 }, { 8000, 6 }, { 19999, 8 } })
            assert.are.same({ 8000, true }, { p, thin })
            -- One cheap unit does not drag it down either: 1 at 10s, 19 at 80s.
            assert.are.equal(8000, (ns.Prices.PriceOfLines({ { 1000, 1 }, { 8000, 19 } })))
        end)

        it("reads the median from the auction house and logs it with the average it replaced", function()
            env.ah.commodities[SRS] = { { unitPrice = 7235, quantity = 6 }, { unitPrice = 8000, quantity = 6 },
                { unitPrice = 19999, quantity = 8 }, { unitPrice = 30000, quantity = 50 } }
            local e = ns.Prices.ReadCommodity(SRS, 20)
            assert.are.same({ 8000, 20, 3, 7235, true }, { e.p, e.units, e.listings, e.lo, e.thin })
            assert.are.equal(math.floor((6 * 7235 + 6 * 8000 + 8 * 19999) / 20 + 0.5), e.avg)
            ns.Prices.Store(SRS)
            local rec = logged("not their average")
            assert.is_truthy(rec)
            assert.are.equal(e.avg, rec.kv.average)
            env.ah.commodities[SRS] = nil
        end)
    end)

    describe("the scans of 2026-11-28", function()
        it("Small Radiant Shard: 8 units listed at 1g99s99c are valued at the 24 h median, not 1.25x it", function()
            history(SRS, { { 10483, 8538, 8537, 1387 }, { 9859, 8553, 8550, 736 }, { 9243, 8555, 8555, 660 },
                { 8624, 8550, 8550, 830 }, { 8004, 8550, 8550, 1123 }, { 7393, 8043, 7708, 1123 },
                { 6768, 8378, 8378, 1218 }, { 6149, 8376, 8376, 1082 }, { 5543, 8370, 8370, 1418 },
                { 4930, 8370, 8370, 1120 }, { 4307, 8350, 8350, 1346 }, { 3635, 8340, 8340, 1370 },
                { 2843, 8350, 8350, 1181 }, { 2149, 8350, 8350, 852 }, { 1528, 8350, 8350, 453 }, { 66, 8349, 8349, 296 } })
            env.ah.commodities[SRS] = { { unitPrice = 19999, quantity = 8 } }
            ns.Prices.Store(SRS)
            assert.are.same({ 19999, 8, 8370 }, { ns.db.prices[SRS].p, ns.db.prices[SRS].units, ns.db.prices[SRS].cap })
            assert.are.equal(8370, ns.PriceOf(SRS))   -- was 1g04s63c (1.25 x the median) with under 5 units the rule
            env.ah.commodities[SRS] = nil
        end)

        it("Large Glimmering Shard: the jump to 98.33s is capped; TSM's Normal-Horde value guards it, PvP-Horde's not",
            function()
            history(LGS, { { 10204, 4800, 4800, 351 }, { 9601, 4799, 4795, 300 }, { 8948, 4800, 4800, 302 },
                { 8334, 4968, 4900, 200 }, { 7711, 4997, 4997, 286 }, { 7095, 4900, 4900, 310 },
                { 6476, 4899, 4899, 445 }, { 5855, 4958, 4900, 579 }, { 5244, 4998, 4998, 570 },
                { 4619, 4998, 4998, 532 }, { 4000, 4998, 4998, 501 }, { 3394, 4998, 4998, 462 },
                { 2781, 4999, 4999, 497 }, { 2156, 5045, 5000, 422 }, { 1754, 5400, 5400, 333 },
                { 1484, 5400, 5400, 305 }, { 691, 5400, 5400, 191 } })
            env.ah.commodities[LGS] = { { unitPrice = 9833, quantity = 308 } }
            ns.Prices.Store(LGS)
            assert.are.same({ 9833, 6248 }, { ns.db.prices[LGS].p, ns.db.prices[LGS].cap })
            assert.are.equal(6248, ns.PriceOf(LGS))   -- no TSM: the ceiling, as before
            _G.TSM_API = tsmWith(NORMAL)
            local info = ns.PriceInfo(LGS)
            assert.are.same({ 3998, "guard", 6248, "~" }, { info.p, info.src, info.ours, ns.PriceMark(info) })
            ns.Tsm.Clear()
            _G.TSM_API = tsmWith(PVP)
            assert.are.same({ 6248, "scan" }, { ns.PriceInfo(LGS).p, ns.PriceInfo(LGS).src })   -- 6248 < 1.5 x 5659
            env.ah.commodities[LGS] = nil
        end)

        it("Soul Dust: 20 units at 4.37s stay 4.37s, with or without TSM", function()
            history(DUST, { { 2927, 403, 403, 2336 }, { 2281, 409, 409, 2082 }, { 1678, 408, 408, 2147 },
                { 1002, 410, 410, 1871 }, { 662, 429, 429, 1586 } })
            env.ah.commodities[DUST] = { { unitPrice = 437, quantity = 1388 } }
            ns.Prices.Store(DUST)
            assert.are.equal(437, ns.PriceOf(DUST))
            assert.is_nil(ns.db.prices[DUST].thin)
            for _, realm in ipairs({ NORMAL, PVP }) do
                ns.Tsm.Clear()
                _G.TSM_API = tsmWith(realm, nil, REGION)
                local info = ns.PriceInfo(DUST)
                assert.are.same({ 437, "scan" }, { info.p, info.src })
                assert.is_nil(ns.PriceMark(info))
            end
            env.ah.commodities[DUST] = nil
        end)
    end)

    describe("the ceiling", function()
        it("is the 24 h median when fewer units than the price's units are listed", function()
            local H = helper.load().History
            local h = {}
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
        local Tsm

        before_each(function()
            Tsm = helper.load().Tsm
        end)

        it("gives nothing without TSM's API", function()
            assert.is_nil(Tsm.Values(nil, LGS, 0))
            assert.is_nil(Tsm.Values({}, LGS, 0))
            assert.is_nil(Tsm.Fill(nil))
            assert.are.same({ 500, false }, { (Tsm.Guard(500, nil)), select(2, Tsm.Guard(500, nil)) })
        end)

        it("reads AuctionDB's sources by item string, caches them, asks again soon when empty, survives an error",
            function()
            local api = fakeTsm({ DBMinBuyout = { ["i:11084"] = 3197 }, DBMarket = { ["i:11084"] = 3998 },
                DBRegionMarketAvg = { ["i:11084"] = 5792 }, DBAltMarket = { ["i:11084"] = 5659 } })
            assert.are.same({ min = 3197, market = 3998, region = 5792, altMarket = 5659 }, Tsm.Values(api, LGS, 100))
            local calls = api.calls
            Tsm.Values(api, LGS, 200)
            assert.are.equal(calls, api.calls)                -- cached
            Tsm.Values(api, LGS, 100 + Tsm.CACHE_SECONDS)
            assert.are.equal(calls * 2, api.calls)            -- asked again
            -- Nothing yet (TSM not loaded its data): asked again after EMPTY_SECONDS, not CACHE_SECONDS.
            assert.are.same({}, Tsm.Values(api, SRS, 100))
            calls = api.calls
            Tsm.Values(api, SRS, 100 + Tsm.EMPTY_SECONDS - 1)
            assert.are.equal(calls, api.calls)
            Tsm.Values(api, SRS, 100 + Tsm.EMPTY_SECONDS)
            assert.is_true(api.calls > calls)
            Tsm.SOURCES = { min = "Broken" }
            Tsm.Clear()
            assert.are.same({}, Tsm.Values(api, LGS, 0))
        end)

        it("guards with the kind's market value, else the region's, and fills with the kind's lowest value", function()
            local v = { min = 3197, recent = 3797, market = 3998, altMin = 5000, altRecent = 5366, altMarket = 5659,
                region = 5792 }
            assert.are.same({ 3998, true, 3998, "realm" }, { Tsm.Guard(6248, v, "realm") })
            assert.are.same({ 6248, false, 5659, "alt" }, { Tsm.Guard(6248, v, "alt") })
            assert.are.same({ 5792, true, 5792, "region" }, { Tsm.Guard(9833, { region = 5792 }, "realm") })
            assert.are.same({ 3197, "realm" }, { Tsm.Fill(v, "realm") })
            assert.are.same({ 5000, "alt" }, { Tsm.Fill(v, "alt") })
            assert.are.same({ 5792, "region" }, { Tsm.Fill(v, "region") })
            assert.are.same({ 5792, "region" }, { Tsm.Fill({ region = 5792 }, "realm") })
        end)

        it("chooses your realm when TSM has it, else the source closest to your last scans; a setting is kept",
            function()
            local function sample(realm, alt, region)
                local out = {}
                for id, ours in pairs({ [DUST] = 437, [LGS] = 4900, [SRS] = 8699 }) do
                    local v = {}
                    if realm then v.min, v.recent, v.market = realm[id][1], realm[id][2], realm[id][3] end
                    if alt then v.altMin, v.altRecent, v.altMarket = alt[id][1], alt[id][2], alt[id][3] end
                    if region then v.region = region[id] end
                    out[#out + 1] = { ours = ours, v = v }
                end
                return out
            end
            assert.are.equal("realm", (Tsm.Choose("auto", sample(PVP, NORMAL, REGION))))
            -- No realm data: Normal-Horde as the alt realm lies 15 % off (median), the region 18 %.
            local kind, why = Tsm.Choose("auto", sample(nil, NORMAL, REGION))
            assert.are.equal("alt", kind)
            assert.truthy(why:find("15%", 1, true))
            assert.are.equal("region", (Tsm.Choose("auto", sample(nil, nil, REGION))))
            assert.are.equal("region", (Tsm.Choose("region", sample(PVP, NORMAL, REGION))))
            assert.is_nil((Tsm.Choose("auto", {})))
        end)

        it("notes the age of TSM's data from the AppHelper's calls, and TSM still gets each call", function()
            local got = {}
            local G = { TSM_APPHELPER_LOAD_DATA = function(tag, where, data) got[#got + 1] = { tag, where, data } end }
            assert.is_true(Tsm.Hook(G))
            assert.is_false(Tsm.Hook(G))                      -- once
            G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_NON_COMMODITY_DATA", "Normal-Horde",
                "return {downloadTime=1795886783,fields={\"itemString\"},data={}}")
            G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_NON_COMMODITY_DATA", "PvP-Horde", "return {downloadTime=1795886782}")
            G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_REGION_STAT", "Forever-US", "return {downloadTime=1795853485}")
            G.TSM_APPHELPER_LOAD_DATA("APP_INFO", "Global", "return {version=1}")
            G.TSM_APPHELPER_LOAD_DATA(nil, nil, nil)          -- TSM's own check answers that one
            assert.are.equal(5, #got)
            assert.are.equal("PvP-Horde", got[2][2])
            assert.are.equal(1.4 * 3600, Tsm.Age("realm", 1795886783 + 1.4 * 3600))
            assert.are.equal(3600, Tsm.Age("region", 1795853485 + 3600))
            assert.is_nil(helper.load().Tsm.Age("realm", 0))  -- nothing noted
            assert.is_false(helper.load().Tsm.Hook({}))       -- no TSM
        end)
    end)

    describe("prices with TSM installed", function()
        it("uses TSM's market value when ours is over 1.5x it, marked ~ with a note; off turns it off", function()
            ns.db.prices[LGS] = { p = 9220, lo = 9220, units = 20, listings = 1, t = env.clock, cap = 6239 }
            _G.TSM_API = tsmWith(NORMAL)
            local info = ns.PriceInfo(LGS)
            assert.are.same({ 3998, "guard", 6239, 3998, "realm" }, { info.p, info.src, info.ours, info.tsm, info.tsmKind })
            assert.are.equal(string.format("TSM's market value %s, yours %s: the lower is used", ns.Money(3998),
                ns.Money(6239)), ns.PriceNote(info))
            ns.db.settings.tsmPrices = false
            assert.are.equal(6239, ns.PriceOf(LGS))
        end)

        it("fills a missing or day-old price with TSM's lowest value, marked TSM with its age", function()
            _G.TSM_API = tsmWith(NORMAL)
            local info = ns.PriceInfo(SRS)
            assert.are.same({ 7235, "tsm", "TSM" }, { info.p, info.src, ns.PriceMark(info) })
            assert.are.equal("TSM", ns.PriceAgeText(info))    -- the age not known (no AppHelper call seen)
            ns.Tsm.loaded["AUCTIONDB_NON_COMMODITY_DATA|Normal-Horde"] = env.clock - 3 * 3600 - 100
            info = ns.PriceInfo(SRS)
            assert.are.equal("TSM, 3 h old", ns.PriceAgeText(info))
            assert.truthy(ns.PriceNote(info):find("^TSM, 3 h old: TSM's lowest value"))
            ns.db.prices[SRS] = { p = 8350, units = 20, t = env.clock - 25 * 3600 }
            assert.are.equal(7235, ns.PriceOf(SRS))           -- older than a day
            _G.TSM_API = nil
            assert.are.equal(8350, ns.PriceOf(SRS))           -- no TSM: the old price, as before
            ns.Tsm.loaded = {}
        end)

        it("fills an essence from its other form before TSM", function()
            ns.db.prices[GASTRAL] = { p = 1718, units = 20, t = env.clock }
            _G.TSM_API = fakeTsm({ DBMinBuyout = { ["i:10998"] = 700 } })
            local info = ns.PriceInfo(LASTRAL)
            assert.are.same({ 573, "pair", "~" }, { info.p, info.src, ns.PriceMark(info) })
        end)

        it("takes the values the tsmRealm setting names, and logs the source chosen", function()
            ns.db.prices[LGS] = { p = 6248, units = 20, t = env.clock }
            _G.TSM_API = tsmWith(PVP, NORMAL, REGION)
            assert.are.equal(6248, ns.PriceOf(LGS))           -- auto: your realm (PvP-Horde 56.59s)
            assert.truthy(logged("TSM prices: your realm's values"))
            ns.db.settings.tsmRealm = "alt"
            assert.are.equal(3998, ns.PriceOf(LGS))           -- Normal-Horde as TSM's other realm
            assert.are.equal("alt", ns.PriceInfo(LGS).tsmKind)
            assert.truthy(ns.PriceNote(ns.PriceInfo(LGS)):find("TSM's other realm's market value", 1, true))
            ns.db.settings.tsmRealm = "region"
            assert.are.equal(6248, ns.PriceOf(LGS))           -- 1.5 x 57.92s is over it
        end)

        it("logs the guard at the scan", function()
            _G.TSM_API = tsmWith(NORMAL)
            env.ah.commodities[LGS] = { { unitPrice = 9220, quantity = 703 } }
            ns.Prices.Store(LGS)
            assert.are.equal(9220, ns.db.prices[LGS].p)
            assert.are.equal(3998, ns.PriceOf(LGS))
            assert.truthy(logged("is over 1.5× TSM's market value"))
            env.ah.commodities[LGS] = nil
        end)
    end)
end)
