local helper = require("spec.helper")

describe("Model", function()
    local ns, Model, Data, price
    before_each(function()
        ns = helper.load()
        Model, Data = ns.Model, ns.Data
        price = helper.sheetPrices(ns)
    end)

    local function sheetValue(ilvl)
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, ilvl)
        return Model.Value(o, price, { salvager = true, salvagerChance = 0.5 }).net
    end

    -- Expected values after AH cut from the community spreadsheet (silver).
    it("reproduces the spreadsheet for uncommon armor with the Salvager", function()
        assert.are.equal(1563, sheetValue(28))   -- ilvl 26-30: 15.63s
        assert.are.equal(2137, sheetValue(38))   -- ilvl 36-40: 21.37s
        assert.are.equal(12328, sheetValue(48))  -- ilvl 46-50: 123.28s
        assert.are.equal(25616, sheetValue(63))  -- ilvl 61-65: 256.16s
    end)

    it("is lower without the Salvager", function()
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, 28)
        local without = Model.Value(o, price, { salvager = false }).net
        assert.is_true(without < 1563)
        -- 0.75*1.5*433 + 0.2*1.5*1766 + 0.05*5780 = 1305.925c, x0.95
        assert.are.equal(math.floor(1305.925 * 0.95 + 0.5), without)
    end)

    it("swaps dust and essence chances for weapons", function()
        local o = Model.Outcomes(2, Data.CLASS_WEAPON, 38)
        assert.are.equal(Data.DUST.vision, o.results[1].id)
        assert.are.equal(0.20, o.results[1].chance)
        assert.are.equal(0.75, o.results[2].chance)
    end)

    it("gives Greater Magic Essence for weapons of item level 21-30", function()
        local o = Model.Outcomes(2, Data.CLASS_WEAPON, 24)
        assert.are.equal(Data.ESS.gmagic, o.results[2].id)
        local a = Model.Outcomes(2, Data.CLASS_ARMOR, 24)
        assert.are.equal(Data.ESS.lastral, a.results[2].id)
    end)

    it("gives no shard at item level 15 and below", function()
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, 12)
        assert.are.equal(2, #o.results)
    end)

    it("gives one shard for rare items and no Salvager bonus", function()
        local o = Model.Outcomes(3, Data.CLASS_ARMOR, 48)
        assert.are.equal(Data.SHARD.lrad, o.results[1].id)
        local v1 = Model.Value(o, price, { salvager = true }).net
        local v2 = Model.Value(o, price, { salvager = false }).net
        assert.are.equal(v1, v2)
    end)

    it("knows gear the game will not disenchant", function()
        assert.is_true(ns.NoDisenchant(11287))   -- Lesser Magic Wand
        assert.is_false(ns.NoDisenchant(6423))
    end)

    it("works out the chance that one disenchant is worth less than the price", function()
        -- An item level 29 hood at 11s 46c: dust 4s 30c, essence 16s 88c, shard 66s 60c.
        local p = { [Data.DUST.soul] = 430, [Data.ESS.gastral] = 1688, [Data.SHARD.lglim] = 6660 }
        local priceOf = function(id) return p[id] end
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, 29)
        assert.is_true(math.abs(Model.LossChance(o, priceOf, {}, 1146) - 0.75) < 1e-9)   -- every dust result loses
        assert.is_true(math.abs(Model.LossChance(o, priceOf, {}, 500) - 0.375) < 1e-9)   -- only a single dust loses
        assert.are.equal(0, Model.LossChance(o, priceOf, {}, 100))
        -- With the Salvager, one dust becomes two half of the time.
        local with = Model.LossChance(o, priceOf, { salvager = true, salvagerChance = 0.5 }, 500)
        assert.is_true(math.abs(with - 0.1875) < 1e-9)
    end)

    it("counts a loss on the outcome's value in whole copper, as the odds show it", function()
        -- One outcome: 1 essence at 22s 37c, after the 5% cut 21s 25.15c: shown as 21s 25c.
        local o = { results = { { id = Data.ESS.gastral, chance = 1, min = 1, max = 1 } } }
        local priceOf = function() return 2237 end
        local shown = Model.Results(o, priceOf, {})[1].value
        assert.are.equal(2125, shown)
        assert.are.equal(0, Model.LossChance(o, priceOf, {}, shown))    -- a limit equal to the value: no loss
        assert.are.equal(1, Model.LossChance(o, priceOf, {}, shown + 1))
    end)

    it("also gives the value with every material at its lowest amount", function()
        local p = { [Data.DUST.soul] = 400, [Data.ESS.gastral] = 1600, [Data.SHARD.lglim] = 6000 }
        local priceOf = function(id) return p[id] end
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, 29)
        local v = Model.Value(o, priceOf, { salvager = true, salvagerChance = 0.5 })
        -- With the Salvager (the box beside Cautious decides it, the user 2026-12-01): the lowest amounts plus its
        -- average extra unit on dust and essence: 0.75 x 1.5 x 4s + 0.2 x 1.5 x 16s + 0.05 x 60s = 12s 30c, x 0.95
        assert.are.equal(math.floor(1230 * 0.95 + 0.5), v.low)
        assert.is_true(v.low < v.net)
        -- Without it: the lowest amounts alone: 0.75 x 1 x 4s + 0.2 x 1 x 16s + 0.05 x 60s = 9s 20c, x 0.95
        local off = Model.Value(o, priceOf, {})
        assert.are.equal(math.floor(920 * 0.95 + 0.5), off.low)
        assert.is_true(off.low < off.net)
    end)

    it("counts the learned Salvager shape's average extra units in the lowest amounts of blended outcomes", function()
        local p = { [Data.DUST.soul] = 400, [Data.ESS.gastral] = 1600, [Data.SHARD.lglim] = 6000 }
        local priceOf = function(id) return p[id] end
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, 29)
        -- The Salvager always gives one more dust, never one more essence (a shape of your results).
        local shapeOf = function(r)
            if r.id == Data.DUST.soul then return { [2] = 0.5, [3] = 0.5 } end
            return Model.TableDist(r, 0)
        end
        local on = Model.Blended(o, nil, { salvager = true, salvagerChance = 0.5, shapeOf = shapeOf })
        local v = Model.Value(on, priceOf, { salvager = true, salvagerChance = 0.5 })
        -- 0.75 x (1 + 1) x 4s + 0.2 x 1 x 16s + 0.05 x 60s = 12s 20c, x 0.95
        assert.are.equal(math.floor(1220 * 0.95 + 0.5), v.low)
        local off = Model.Blended(o, nil, { salvager = false, shapeOf = shapeOf })
        assert.are.equal(math.floor(920 * 0.95 + 0.5), Model.Value(off, priceOf, {}).low)
    end)

    it("refuses non-gear and common items", function()
        assert.is_nil(Model.Outcomes(2, 15, 30))
        assert.is_nil(Model.Outcomes(1, Data.CLASS_ARMOR, 30))
    end)

    it("reports materials without a price", function()
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, 33)  -- lesser mystic: not in sheet
        local v = Model.Value(o, price, {})
        assert.are.same({ Data.ESS.lmystic }, v.missing)
    end)

    it("fills a missing essence price from the other form", function()
        local raw = function(id) if id == Data.ESS.gmystic then return 2100 end end
        local p, derived = Model.PairPrice(Data.ESS.lmystic, raw)
        assert.are.equal(700, p)
        assert.is_true(derived)
    end)
    it("builds the Expected value from one part per result, the parts adding up to it", function()
        local opts = { salvager = true, salvagerChance = 0.5, cut = 0.05, ratio = function() return 0.9 end,
            deposit = function() return 7 end }
        for _, o in ipairs({ Model.Outcomes(2, Data.CLASS_ARMOR, 28), Model.Outcomes(2, Data.CLASS_WEAPON, 48),
            Model.Blended(Model.Outcomes(2, Data.CLASS_ARMOR, 28), { n = 10, mats = {
                [Data.DUST.strange] = { hits = 8, qty = { [2] = 5, [3] = 3 } } } }, opts) }) do
            local b = Model.ValueBuild(o, price, opts)
            assert.are.equal(#o.results, #b.rows)
            local sum = 0
            for i, r in ipairs(b.rows) do
                assert.are.equal(o.results[i].id, r.id)
                if r.part then
                    assert.is_true(math.abs(r.part - r.chance * r.qty * r.unit) < 1e-6)
                    sum = sum + r.part
                end
            end
            assert.is_true(math.abs(sum - b.total) < 1e-6)
            assert.are.equal(Model.Value(o, price, opts).net, math.floor(b.total + 0.5))
        end
        -- A result without a price has no unit value and no part.
        local o = Model.Outcomes(2, Data.CLASS_ARMOR, 33)
        local b = Model.ValueBuild(o, price, {})
        local missing = 0
        for _, r in ipairs(b.rows) do if not r.unit then missing = missing + 1 assert.is_nil(r.part) end end
        assert.are.equal(1, missing)
    end)
end)
