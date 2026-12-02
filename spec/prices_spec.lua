local wow = require("spec.wow")
local helper = require("spec.helper")

-- Thin markets (SDD 3, 67b, 134a-b, 166). Game facts only: the auction house's prices of 2026-11-28 (Large Glimmering
-- Shard 11084, Small Radiant Shard 11177, Soul Dust 11083: price each, units listed), in copper. The prices are
-- Salvager's own scans only: no other addon is read.
describe("Material price sanity", function()
    local env, ns
    local DUST, LGS, SRS = 11083, 11084, 11177
    local GASTRAL, LASTRAL = 11082, 10998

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
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id], ns.db.history[m.id] = nil, nil end
    end)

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

        it("Large Glimmering Shard: the jump to 98.33s is capped at the ceiling", function()
            history(LGS, { { 10204, 4800, 4800, 351 }, { 9601, 4799, 4795, 300 }, { 8948, 4800, 4800, 302 },
                { 8334, 4968, 4900, 200 }, { 7711, 4997, 4997, 286 }, { 7095, 4900, 4900, 310 },
                { 6476, 4899, 4899, 445 }, { 5855, 4958, 4900, 579 }, { 5244, 4998, 4998, 570 },
                { 4619, 4998, 4998, 532 }, { 4000, 4998, 4998, 501 }, { 3394, 4998, 4998, 462 },
                { 2781, 4999, 4999, 497 }, { 2156, 5045, 5000, 422 }, { 1754, 5400, 5400, 333 },
                { 1484, 5400, 5400, 305 }, { 691, 5400, 5400, 191 } })
            env.ah.commodities[LGS] = { { unitPrice = 9833, quantity = 308 } }
            ns.Prices.Store(LGS)
            assert.are.same({ 9833, 6248 }, { ns.db.prices[LGS].p, ns.db.prices[LGS].cap })
            local info = ns.PriceInfo(LGS)
            assert.are.same({ 6248, "scan", 9833 }, { info.p, info.src, info.raw })
            -- (Marked "^" since the values audit 21: held at its ceiling, the scan's price on the hover.)
            assert.are.equal("^", ns.PriceMark(info))
            assert.is_truthy(ns.PriceNote(info):find(ns.Money(9833, "raw"), 1, true))
            env.ah.commodities[LGS] = nil
        end)

        it("Soul Dust: 20 units at 4.37s stay 4.37s, unmarked", function()
            history(DUST, { { 2927, 403, 403, 2336 }, { 2281, 409, 409, 2082 }, { 1678, 408, 408, 2147 },
                { 1002, 410, 410, 1871 }, { 662, 429, 429, 1586 } })
            env.ah.commodities[DUST] = { { unitPrice = 437, quantity = 1388 } }
            ns.Prices.Store(DUST)
            assert.are.equal(437, ns.PriceOf(DUST))
            assert.is_nil(ns.db.prices[DUST].thin)
            local info = ns.PriceInfo(DUST)
            assert.are.same({ 437, "scan" }, { info.p, info.src })
            assert.is_nil(ns.PriceMark(info))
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

    describe("the price's source", function()
        it("fills an essence from its other form, marked ~", function()
            ns.db.prices[GASTRAL] = { p = 1718, units = 20, t = env.clock }
            local info = ns.PriceInfo(LASTRAL)
            assert.are.same({ 573, "pair", "~" }, { info.p, info.src, ns.PriceMark(info) })
            assert.truthy(ns.PriceNote(info):find("other essence form", 1, true))
        end)

        it("takes a fresh price before an old one: own, the other form, then own older than a day", function()
            ns.db.prices[LASTRAL] = { p = 600, units = 20, t = env.clock - 2 * 86400 }
            assert.are.same({ 600, "scan" }, { ns.PriceInfo(LASTRAL).p, ns.PriceInfo(LASTRAL).src })
            ns.db.prices[GASTRAL] = { p = 1718, units = 20, t = env.clock }
            assert.are.same({ 573, "pair" }, { ns.PriceInfo(LASTRAL).p, ns.PriceInfo(LASTRAL).src })
            ns.db.prices[LASTRAL].t = env.clock - 600
            assert.are.same({ 600, "scan" }, { ns.PriceInfo(LASTRAL).p, ns.PriceInfo(LASTRAL).src })
        end)

        it("shows the last price seen when the last scan found none, marked *; no price without a scan", function()
            ns.db.prices[DUST] = { last = 437, lastT = env.clock - 3600, t = env.clock - 3600 }
            local info = ns.PriceInfo(DUST)
            assert.are.same({ 437, "last", "*" }, { info.p, info.src, ns.PriceMark(info) })
            assert.is_nil(ns.PriceInfo(SRS))
            assert.is_nil(ns.PriceOf(SRS))
        end)
    end)

    -- No other addon's prices (SDD 166, the user 2026-12-01: "Remove all TSM integration and traces of it, we won't
    -- rely on it").
    describe("no second price source", function()
        it("asks another addon's price API nothing, whatever it holds", function()
            local calls = 0
            _G.TSM_API = setmetatable({}, { __index = function()
                calls = calls + 1
                return function() calls = calls + 1 return 1 end
            end })
            ns.db.prices[LGS] = { p = 9220, lo = 9220, units = 20, t = env.clock - 600, cap = 6239 }
            env.ah.commodities[SRS] = { { unitPrice = 8350, quantity = 40 } }
            ns.Prices.Store(SRS)
            assert.are.equal(6239, ns.PriceOf(LGS))
            assert.are.equal(8350, ns.PriceOf(SRS))
            assert.is_nil(ns.PriceInfo(DUST))
            assert.are.equal(0, calls)
            _G.TSM_API = nil
            env.ah.commodities[SRS] = nil
        end)

        it("drops the old settings of it from the saved settings", function()
            local s = { tsmData = "all", tsmPrices = false, tsmRealm = "alt", maxChecks = 7 }
            ns.MigrateSettings(s)
            assert.are.same({ 7 }, { s.maxChecks, s.tsmData, s.tsmPrices, s.tsmRealm })
        end)

        it("names it in no addon file but the one line that drops its old settings", function()
            local named = {}
            local files = { "Salvager.toc" }
            for line in io.lines("Salvager/Salvager.toc") do
                if line:match("^[%w_]+%.lua$") then files[#files + 1] = line end
            end
            for _, file in ipairs(files) do
                local n = 0
                for line in io.lines("Salvager/" .. file) do
                    n = n + 1
                    if line:find("TSM", 1, true) or line:find("[Tt]sm") or line:find("TradeSkillMaster", 1, true) then
                        named[#named + 1] = file .. ":" .. n
                    end
                end
            end
            assert.are.equal(1, #named, table.concat(named, ", "))
            assert.truthy(named[1]:find("^Core%.lua:"))
        end)
    end)
end)
