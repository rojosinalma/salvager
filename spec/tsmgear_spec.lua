local wow = require("spec.wow")
local helper = require("spec.helper")

-- TSM's gear prices as a hint for the Live scan's order of work (SDD 140, `TsmGear.lua`, pure). Gear whose TSM market
-- value is far over its buy limit is searched after the rest; cut by the item checks it comes first in the next
-- round; a target whose last look showed only such gear is looked at later, at most COLD_DELAY rounds; without TSM
-- the order is the caller's.
describe("TSM's gear prices in the Live scan's order", function()
    local G, state

    -- A changed candidate as the look's judge makes it: gear `id` at `price`, buy limit `limit`, margin `margin`.
    local function cand(id, price, limit, margin)
        return { key = { itemID = id, itemLevel = 28, itemSuffix = 0 }, keyString = tostring(id), price = price,
            limit = limit, margin = margin, quantity = 1 }
    end
    local function ids(list)
        local out = {}
        for i, c in ipairs(list) do out[i] = c.key and c.key.itemID or c.name end
        return out
    end
    local function fakeTsm(market)
        return { GetCustomPriceValue = function(source, itemString)
            if source ~= "DBMarket" then return nil end
            return market[tonumber(itemString:match("^i:(%d+)$"))]
        end }
    end

    -- Five changed gear under a 20s limit, best margin first; 2 and 4 sell for over 3 x the limit at TSM.
    local function five()
        return { cand(1, 1000, 2000, 900), cand(2, 1100, 2000, 800), cand(3, 1200, 2000, 700),
            cand(4, 1300, 2000, 600), cand(5, 1400, 2000, 500) }
    end
    local MARKET = { [1] = 2500, [2] = 9000, [3] = 5900, [4] = 60000 }   -- 3 at 2.95 x: not far

    before_each(function()
        G = helper.load()
        state = G.TsmGear.New()
    end)

    describe("the searches", function()
        it("keeps the order given without TSM, and when TSM has no gear values; only the cut", function()
            assert.are.same({ 1, 2, 3, 4, 5 }, ids(G.TsmGear.Searches(state, five(), 10, nil)))
            assert.are.same({ 1, 2, 3 }, ids(G.TsmGear.Searches(state, five(), 3, nil)))
            assert.is_nil(G.TsmGear.ValueOf(nil, "realm", 0))
            assert.is_nil(G.TsmGear.ValueOf(false, "realm", 0))   -- TSM turned off
            local none = G.TsmGear.ValueOf(fakeTsm({}), "realm", 0)
            assert.are.same({ 1, 2, 3, 4, 5 }, ids(G.TsmGear.Searches(state, five(), 10, none)))
            assert.is_nil(next(state.deferred))
        end)

        it("searches gear far over its limit at TSM after the rest, in the same round when there is room", function()
            local list, far, cut = G.TsmGear.Searches(state, five(), 10, G.TsmGear.ValueOf(fakeTsm(MARKET), "realm", 0))
            assert.are.same({ 1, 3, 5, 2, 4 }, ids(list))
            assert.are.same({ 2, 0 }, { far, cut })
            assert.is_nil(next(state.deferred))               -- every one searched: nothing waits
        end)

        it("never skips a gear for ever: one cut by the item checks comes first in the next round", function()
            local valueOf = G.TsmGear.ValueOf(fakeTsm(MARKET), "realm", 0)
            local list, far, cut = G.TsmGear.Searches(state, five(), 3, valueOf)
            assert.are.same({ 1, 3, 5 }, ids(list))
            assert.are.same({ 2, 2 }, { far, cut })
            assert.are.same({ ["2"] = 1, ["4"] = 1 }, state.deferred)
            -- The next round (both still changed): 2 and 4 first, in the order given; then the others.
            assert.are.same({ 2, 4, 1 }, ids(G.TsmGear.Searches(state, five(), 3, valueOf)))
            assert.is_nil(next(state.deferred))
            G.TsmGear.Searches(state, five(), 3, valueOf)
            G.TsmGear.Forget(state)
            assert.is_nil(next(state.deferred))
        end)

        it("leaves the first `keep` in place (the keys a settings change made worth a search)", function()
            local valueOf = G.TsmGear.ValueOf(fakeTsm(MARKET), "realm", 0)
            local list = five()
            table.insert(list, 1, table.remove(list, 4))      -- 4 (far over) is a settings change's key
            assert.are.same({ 4, 1, 3, 5, 2 }, ids(G.TsmGear.Searches(state, list, 10, valueOf, 1)))
        end)

        it("puts a real deal first when TSM agrees with its price, whatever its margin", function()
            local valueOf = G.TsmGear.ValueOf(fakeTsm({ [5] = 1500, [1] = 80000 }), "realm", 0)
            assert.are.same({ 2, 3, 4, 5, 1 }, ids(G.TsmGear.Searches(state, five(), 10, valueOf)))
        end)

        it("reads the kind's market value, the region's when the kind has none; old TSM data gives no hint", function()
            local api = { GetCustomPriceValue = function(source, itemString)
                if itemString ~= "i:2" then return nil end
                return ({ DBMarket = 9000, DBRegionMarketAvg = 1000 })[source]
            end }
            assert.are.equal(9000, G.TsmGear.ValueOf(api, "realm", 0)(cand(2, 1, 1, 1)))
            G.Tsm.Clear()
            api.GetCustomPriceValue = function(source, itemString)
                if itemString ~= "i:2" then return nil end
                return ({ DBRegionMarketAvg = 1000 })[source]
            end
            G.Tsm.Clear()
            assert.are.equal(1000, G.TsmGear.ValueOf(api, "realm", 0)(cand(2, 1, 1, 1)))
            G.Tsm.loaded["AUCTIONDB_NON_COMMODITY_DATA|PvP-Horde"] = 1000
            assert.is_function(G.TsmGear.ValueOf(api, "realm", 1000 + G.TsmGear.MAX_AGE))
            assert.is_nil(G.TsmGear.ValueOf(api, "realm", 1001 + G.TsmGear.MAX_AGE))
        end)
    end)

    describe("the looks", function()
        local function targets(n)
            local out = {}
            for i = 1, n do out[i] = { name = "T" .. i, key = "2:4" } end
            return out
        end
        -- Plays `rounds` rounds of `per` looks; target T<i>'s look shows gear `far[i]` (true: only far-over gear).
        local function play(ts, per, rounds, far, valueOf)
            local seen, cursor = {}, 0
            for r = 1, rounds do
                local slice = G.TsmGear.Slice(state, ts, per, r)
                if not slice then
                    slice = {}
                    for _ = 1, math.min(per, #ts) do
                        cursor = cursor % #ts + 1
                        slice[#slice + 1] = ts[cursor]
                    end
                end
                for _, t in ipairs(slice) do
                    seen[#seen + 1] = { r, t.name }
                    local i = tonumber(t.name:sub(2))
                    G.TsmGear.Looked(state, t, r, { far[i] and cand(2, 1100, 2000, 800) or cand(1, 1000, 2000, 900) },
                        valueOf)
                end
            end
            return seen
        end

        it("leaves the caller's round-robin alone without TSM or with no cold target", function()
            local ts = targets(6)
            assert.is_nil(G.TsmGear.Slice(state, ts, 4, 1))
            play(ts, 4, 3, { true, true }, nil)                  -- no TSM: nothing is cold
            assert.is_nil(G.TsmGear.Slice(state, ts, 4, 4))
            play(ts, 4, 3, {}, G.TsmGear.ValueOf(fakeTsm(MARKET), "realm", 0))
            assert.is_nil(G.TsmGear.Slice(state, ts, 4, 7))
        end)

        it("looks at a target of only far-over gear later, but every target within its turn + COLD_DELAY rounds",
            function()
            local ts = targets(8)
            local valueOf = G.TsmGear.ValueOf(fakeTsm(MARKET), "realm", 0)
            local far = { true, true, true, true }            -- T1-T4 show only gear far over its limit at TSM
            local seen = play(ts, 4, 20, far, valueOf)
            local last, worst = {}, {}
            for _, s in ipairs(seen) do
                local r, name = s[1], s[2]
                worst[name] = math.max(worst[name] or 0, r - (last[name] or 0))
                last[name] = r
            end
            for i = 1, 8 do
                -- Plain round-robin: every 2 rounds (8 targets, 4 a round). Cold: at most COLD_DELAY more.
                assert.is_true(worst["T" .. i] <= 2 + G.TsmGear.COLD_DELAY, "T" .. i .. " waited " .. worst["T" .. i])
            end
            assert.is_true(worst.T5 <= worst.T1)
            -- Rounds 3 on: the warm targets are looked at more often than the cold ones.
            local count = {}
            for _, s in ipairs(seen) do if s[1] > 2 then count[s[2]] = (count[s[2]] or 0) + 1 end end
            assert.is_true(count.T5 > count.T1)
            G.TsmGear.Forget(state)
            assert.is_nil(G.TsmGear.Slice(state, ts, 4, 21))
        end)
    end)

    describe("the glue", function()
        local env, ns

        setup(function()
            env = wow.install()
            ns = wow.loadAddon()
            wow.fire(ns, "ADDON_LOADED", "Salvager")
        end)

        teardown(function() _G.TSM_API = nil end)

        it("gives the value function only with TSM installed and on", function()
            _G.TSM_API = nil
            assert.is_nil(ns.TsmGearValueOf())
            _G.TSM_API = fakeTsm(MARKET)
            ns.Tsm.Clear()
            ns.db.settings.tsmData = "missing"
            assert.are.equal(9000, ns.TsmGearValueOf()(cand(2, 1100, 2000, 800)))
            ns.db.settings.tsmData = "none"
            assert.is_nil(ns.TsmGearValueOf())
            ns.db.settings.tsmData = "missing"
            assert.is_truthy(env)
        end)
    end)
end)
