-- The Reports' Accuracy tab (SDD 147, the user's brief of 2026-11-29): per item level band, the values when bought
-- against what the disenchants really made, every value the average of one piece; no pricing fault apart; and the
-- Reports' tables with their totals in the title rows or first.
local wow = require("spec.wow")
local helper = require("spec.helper")

local DUST = 11083

local function load(db)
    local env = wow.install()
    env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
    _G.SalvagerDB = db
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return env, ns
end

-- A disenchant of Uncommon Armor 26-30 bought for `cost`, valued at `ev` (`lo`, `hi`) when bought, whose Soul Dust
-- was worth `value` at the disenchant.
local function rec(t, cost, ev, value, extra)
    local r = { t = t, itemID = 10033, link = "|cff1eff00|Hitem:10033::::::::28:::::|h[Boots]|h|r", quality = 2,
        classID = 4, band = 30, ilvl = 28, costKnown = true, cost = cost, evAtBuy = ev, boughtAt = t - 60,
        value = value, got = { [DUST] = 2 }, vals = { [DUST] = value } }
    for k, v in pairs(extra or {}) do r[k] = v end
    return r
end

-- The sales of every piece's 2 Soul Dust, each right after its disenchant at its value then (first in, first out,
-- Ledger.Trace: each sale takes its piece's units), so every piece is sold in full (SDD NEXT).
local function salesOf(list)
    local out = {}
    for _, r in ipairs(list) do out[#out + 1] = { t = r.t + 1, id = DUST, count = 2, net = r.value, untracked = 0 } end
    return out
end

local function titles(cols)
    local out = {}
    for i, c in ipairs(cols) do out[i] = c[1] end
    return out
end

local function plain(text) return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("Ledger.Accuracy's averages, range and loss (pure)", function()
    local Ledger
    setup(function() Ledger = helper.load().Ledger end)

    it("keeps sums of the pieces, the range of the pieces that have one, the loss and the expected loss", function()
        local state = Ledger.Init({})
        state.disenchants = {
            rec(100, 1000, 1500, 1800, { judged = { q = 2, cls = 4, band = 30, lo = 900, hi = 2400 } }),
            rec(200, 1000, 1500, 700),                                   -- no range kept: it is in no range sum
        }
        state.sales = salesOf(state.disenchants)
        local seen = {}
        local acc = Ledger.Accuracy(state, nil, { lossOf = function(r, paid, ev)
            seen[#seen + 1] = { r.t, paid, ev }
            return 50
        end })
        local b = acc.bands[1]
        assert.are.same({ 2, 2000, 3000, 900, 2400 }, { b.n, b.paid, b.promised, b.lo, b.hi })
        -- The range: of 1 of the 2 pieces, which cost 1000 and was worth 1500; no stand-in for the other (SDD NEXT).
        assert.are.same({ 1, 0, 1000, 1500 }, { b.rangeN, b.rangeOne, b.rangePaid, b.rangeEv })
        assert.are.same({ 1, 0, 1000, 900, 2400 }, { acc.total.rangeN, acc.total.rangeOne, acc.total.rangePaid,
            acc.total.lo, acc.total.hi })
        assert.are.same({ 2, 2000, 3000, 2500 }, { b.an, b.apaid, b.aev, b.adv })   -- both sold in full
        assert.are.same({ 300, 1 }, { b.loss, b.losers })                -- 1000 - 700: one piece lost
        assert.are.equal(100, b.el)                                       -- 50 a piece
        assert.are.same({ { 100, 1000, 1500 }, { 200, 1000, 1500 } }, seen)
        assert.are.same({ b.n, b.loss, b.el }, { acc.total.n, acc.total.loss, acc.total.el })
        -- The returns per piece: (1500 - 1000) / 1000 twice; (1800 - 1500) / 1000 + (700 - 1500) / 1000.
        assert.are.same({ 2, 1, -0.5 }, { b.rn, b.er, b.rd })
        assert.are.same({ b.rn, b.er, b.rd }, { acc.total.rn, acc.total.er, acc.total.rd })
        assert.are.same({ 2, 1 }, { b.arn, b.aer })
    end)

    it("leaves a piece not sold in full out of every actual value, with no stand-in (SDD NEXT)", function()
        local state = Ledger.Init({})
        state.disenchants = { rec(100, 1000, 1500, 1800), rec(200, 1000, 1500, 700) }
        -- 3 dust sold: the first piece's 2 and 1 of the second's (first in, first out).
        state.sales = { { t = 300, id = DUST, count = 3, net = 3000, untracked = 0 } }
        local b = Ledger.Accuracy(state, nil, { lossOf = function() return 50 end }).bands[1]
        assert.are.same({ 2, 3000, 100 }, { b.n, b.promised, b.el })     -- the expected values: of both
        assert.are.same({ 1, 1000, 1500, 2000, 50 }, { b.an, b.apaid, b.aev, b.adv, b.ael })
        assert.are.same({ 0, 0 }, { b.loss, b.losers })
        assert.are.same({ 4, 3 }, { b.units, b.soldUnits })
        assert.are.same({ 2, 1, 0.5, 0.5 }, { b.rn, b.arn, b.aer, b.rd })   -- (2000 - 1500) / 1000
    end)

    it("keeps one entry per gear in each band, the rolled-up pieces without a name last, and the loss risk", function()
        local state = Ledger.Init({})
        state.disenchants = {
            rec(100, 1000, 1500, 1800),
            rec(200, 1000, 1500, 700),
            rec(300, 2000, 2500, 2600, { itemID = 10034, link = "|cff1eff00|Hitem:10034::::::::29:::::|h[Belt]|h|r",
                ilvl = 29 }),
        }
        state.sales = salesOf(state.disenchants)
        table.insert(state.sales, 1, { t = 51, id = DUST, count = 4, net = 2600, untracked = 0 })   -- the rolled-up 2
        -- A period rolled up past the days kept per item: its band, no item (Ledger.lua newD's merge).
        state.archive = { d = { { k = "p1", quality = 2, classID = 4, band = 30, salvager = false, n = 2, ts = 100,
            known = 2, paid = 2000, promised = 3000, kvalue = 2600, value = 2600, planned = 3000,
            mats = { [DUST] = { u = 4, h = 2, ku = 4, kv = 2600, nq = {}, eq = {} } } } } }
        local acc = Ledger.Accuracy(state, nil, { lossOf = function(_, paid) return 10, paid >= 2000 and 0.5 or 0.25 end })
        local b = acc.bands[1]
        assert.are.equal(5, b.n)
        local ids, ns = {}, {}
        for i, it in ipairs(b.items) do ids[i], ns[i] = it.itemID, it.n end
        assert.are.same({ 10033, 10034, 0 }, ids)                         -- the most pieces first, the unnamed last
        assert.are.same({ 2, 1, 2 }, ns)
        local boots = b.items[1]
        assert.are.same({ 2000, 2500, 300, 1, 28 }, { boots.paid, boots.adv, boots.loss, boots.losers, boots.ilvl })
        assert.is_truthy(boots.link:find("[Boots]", 1, true))
        assert.are.equal(29, b.items[2].ilvl)
        -- The risk: the second value of lossOf, per piece: 0.25 twice, 0.5 once, 0.5 for the 2 rolled up (1000 each).
        assert.are.same({ 0.5, 0.5, 0.5 }, { b.items[1].risk, b.items[2].risk, b.items[3].risk })
        assert.are.same({ 1.5, 1.5 }, { b.risk, acc.total.risk })
        -- Every item's sums add up to its band's.
        local sum = 0
        for _, it in ipairs(b.items) do sum = sum + it.paid end
        assert.are.equal(b.paid, sum)
    end)

    it("takes the value of gear with one possible outcome as its range; the Salvager adds to dust, not to shards",
        function()
        -- (Rare gear: one shard. Uncommon gear: dust, essence or a shard in several quantities.)
        assert.is_true(Ledger.OneOutcome(3, 4, 50))
        assert.is_true(Ledger.OneOutcome(3, 2, 50, true))
        assert.is_false(Ledger.OneOutcome(2, 4, 30))
        assert.is_false(Ledger.OneOutcome(2, 4, nil))
        local state = Ledger.Init({})
        state.disenchants = {
            rec(100, 20000, 22000, 21000, { quality = 3, band = 50 }),                       -- Rare, no range saved
            rec(200, 20000, 23000, 21000, { quality = 3, band = 50, judged = { lo = 23000, hi = 23000 } }),
        }
        local b = Ledger.Accuracy(state).bands[1]
        assert.are.same({ 2, 2, 1, 40000, 45000, 45000 }, { b.n, b.rangeN, b.rangeOne, b.rangePaid, b.lo, b.hi })
        -- (Each gear of the band has the same sums: its row shows its own range.)
        assert.are.same({ 2, 2, 1 }, { b.items[1].n, b.items[1].rangeN, b.items[1].rangeOne })
    end)

    it("counts the records an older version marked under a pricing fault like every other one", function()
        local state = Ledger.Init({})
        state.disenchants = { rec(100, 1000, 3000, 900, { pricingFault = true, judged = { q = 3, cls = 4, band = 30 } }),
            rec(200, 1000, 1500, 1600) }
        local acc = Ledger.Accuracy(state)
        assert.are.same({ 2, 4500 }, { acc.total.n, acc.total.promised })
        assert.are.equal(0, acc.total.el)                                 -- no lossOf: 0
    end)
end)

describe("The Reports' Accuracy tab", function()
    local ns
    before_each(function()
        ns = select(2, load())
        ns.Reports.range = "all"
    end)

    it("has the columns of the brief in order, each with its help", function()
        local cols = ns.Reports.COLUMNS.accuracy
        assert.are.same({ "Band", "Item level", "Disenchanted", "Average purchase price (APP)",
            "Average expected disenchant value (EDV)",
            "Average actual disenchant value (ADV)", "Average disenchant value deviation (EDV/ADV %)", "Average expected loss (EL)",
            "Average actual loss (AL)", "Average loss deviation (EL/AL %)", "Average expected return (ER %)",
            "Average actual return (AR %)", "Average return deviation (ER/AR %)", "Average expected profit (EP)",
            "Average actual profit (AP)", "Average profit deviation (EP/AP %)", "Total actual profit (TAP)" }, titles(cols))
        for i = 2, #cols do
            assert.is_table(cols[i].help, tostring(cols[i][1]))
            assert.are.equal("CENTER", ns.Widgets.ColumnJustify(i, cols), cols[i][1])   -- the one rule (SDD 153)
        end
        -- The ranges: the title, its parts on a second line (SDD 153).
        assert.are.same({ "low - avg - high", "low - avg - high" }, { cols[5].sub, cols[14].sub })
        assert.is_truthy(cols[9].help[2]:find("under its price", 1, true))   -- the loss, defined
        -- The returns, each help with its formula (UI.md Words 2).
        assert.are.same({ "EP / PP:", "AP / PP:", "AR - ER:" }, { cols[11].help[2]:match("^%S+ / %S+:"),
            cols[12].help[2]:match("^%S+ / %S+:"), cols[13].help[2]:match("^%S+ %- %S+:") })
    end)

    it("shows the average of one piece, not the sum of the band's pieces (the 88g 57s of 2026-11-29)", function()
        local t = time()
        ns.db.ledger.disenchants = {}
        for i = 1, 25 do
            ns.db.ledger.disenchants[i] = rec(t - i * 60, 1000, 1500, i <= 5 and 600 or 1700,
                { judged = { q = 2, cls = 4, band = 30, lo = 900, hi = 2400 } })
        end
        ns.db.ledger.sales = salesOf(ns.db.ledger.disenchants)
        local rows = ns.Reports.AccuracyRows()
        -- The totals first, pinned under the titles; then Armor, Uncommon, the band.
        assert.are.same({ "All bands", "under", true, true }, { rows[1].cells[1], rows[1].rule, rows[1].pinned,
            rows[1].bold })
        assert.is_truthy(rows[2].cells[1]:find("Armor", 1, true))
        assert.is_truthy(rows[3].cells[1]:find("Uncommon", 1, true))
        assert.are.equal("26-30", rows[4].cells[1])
        for _, r in ipairs({ rows[1], rows[2], rows[3], rows[4] }) do
            local c = r.cells
            assert.are.equal("", c[2])                                    -- no item level on a band or a heading
            assert.are.equal("25", plain(c[3]))
            assert.are.equal(ns.MoneyColumn(1000), c[4])                 -- APP: one piece's, not 25 x
            local lo, avg, hi = plain(c[5]):match("^([^\n]*)\n([^\n]*)\n([^\n]*)$")   -- one value per line
            assert.are.same({ ns.Money(900), ns.Money(1500), ns.Money(2400) }, { lo, avg, hi })
            local dv = (5 * 600 + 20 * 1700) / 25                          -- 1480
            assert.are.equal(ns.MoneyColumn(dv), c[6])
            -- (1480 - 1500) / 1500: red, worse than expected (25 pieces, every unit sold: not grey).
            assert.are.equal("|cffff4040-1%|r", c[7])
            -- Avg AL: 5 lost 400, over all 25; under it the share of the pieces that lost, 5 of 25, green.
            assert.are.equal("|cffffffff" .. ns.MoneyColumn(5 * 400 / 25) .. "|r\n|cff40ff40(20%)|r", c[9])
            assert.are.equal("|cff40ff40+50%|r", c[11])                   -- Avg ER: (1500 - 1000) / 1000
            assert.are.equal("|cff40ff40+48%|r", c[12])                   -- AR: (1480 - 1000) / 1000
            -- Avg RD: (5 x (600 - 1500) + 20 x (1700 - 1500)) / 1000 / 25 = -2 points.
            assert.are.equal("|cffff4040-2%|r", c[13])
            assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(dv - 1000) .. "|r", c[15])   -- Avg AP
            assert.are.equal("|cffff4040-4%|r", c[16])                    -- (480 - 500) / 500
            -- TAP: the actual profit of all 25 pieces, (1480 - 1000) x 25.
            assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(25 * (dv - 1000)) .. "|r", c[17])
            assert.are.equal(25 * (dv - 1000), r.sort[17])
            assert.is_truthy(r.tip[2]:find("25 of 25 pieces had every unit", 1, true))
            assert.is_truthy(r.tip[3]:find("5 of the 25 pieces with an actual value lost", 1, true))
        end
        assert.is_true(rows[2].group and rows[2].open)
        -- A heading closes and keeps its averages.
        rows[2].onClick()
        local closed = ns.Reports.AccuracyRows()
        assert.are.equal(2, #closed)
        assert.are.equal(ns.MoneyColumn(1000), closed[2].cells[4])
    end)

    it("makes each band a group of its gear, closed at first, one row per gear, each level one step in", function()
        local t = time()
        ns.db.ledger.disenchants = {}
        for i = 1, 4 do ns.db.ledger.disenchants[i] = rec(t - i * 60, 1000, 1500, i == 1 and 600 or 1700) end
        ns.db.ledger.disenchants[5] = rec(t - 400, 2000, 2500, 2600, { itemID = 10034,
            link = "|cff1eff00|Hitem:10034::::::::29:::::|h[Belt]|h|r", ilvl = 29 })
        ns.db.ledger.archive = { d = { { k = "p1", quality = 2, classID = 4, band = 30, salvager = false, n = 1,
            ts = t - 500, known = 1, paid = 1000, promised = 1500, kvalue = 1200, value = 1200, planned = 1500,
            mats = { [DUST] = { u = 2, h = 1, ku = 2, kv = 1200, nq = {}, eq = {} } } } } }
        ns.db.ledger.sales = salesOf(ns.db.ledger.disenchants)
        table.insert(ns.db.ledger.sales, { t = t - 499, id = DUST, count = 2, net = 1200, untracked = 0 })   -- rolled up
        local rows = ns.Reports.AccuracyRows()
        -- Closed at first: the totals, Armor, Uncommon, the band; the band keeps its numbers.
        assert.are.equal(4, #rows)
        local band = rows[4]
        assert.are.same({ "26-30", false, "6" }, { band.cells[1], band.open, plain(band.cells[3]) })
        assert.is_nil(band.group)                                         -- a row of numbers, not a dark heading
        -- Each level one step right of its parent (the user, 2026-12-02): gear type, quality, band, gear.
        assert.are.same({ 0, 1, 2 }, { rows[2].depth or 0, rows[3].depth, band.depth })
        assert.are.same({ 22, 44 }, { rows[3].indent, band.indent })
        -- Its "?" opens the band's odds window.
        local opened
        local real = ns.Odds.OpenBand
        ns.Odds.OpenBand = function(ref) opened = ref end
        band.ask.onClick()
        ns.Odds.OpenBand = real
        assert.are.same({ quality = 2, classID = 4, band = 30 }, opened)
        assert.is_truthy(band.ask.tip[2]:find("Salvager Disenchant Odds", 1, true))
        -- A click on the band opens it: one row per gear, the most pieces first, the rolled-up pieces last.
        band.onClick()
        rows = ns.Reports.AccuracyRows()
        assert.are.equal(7, #rows)
        local boots, belt, older = rows[5], rows[6], rows[7]
        assert.is_true(rows[4].open)
        assert.are.same({ 10033, "4", "28", 3, 66 }, { boots.itemID, plain(boots.cells[3]), boots.cells[2], boots.depth,
            boots.indent })
        assert.is_truthy(boots.cells[1]:find("[Boots]", 1, true))
        assert.are.same({ 10034, "1", "29" }, { belt.itemID, plain(belt.cells[3]), belt.cells[2] })
        assert.are.same({ "older gear, not kept by name", "1", 3 }, { plain(older.cells[1]), plain(older.cells[3]),
            older.depth })
        assert.is_nil(older.itemID)
        -- A gear's click: its Gear Breakdown (ns.RowClick); the band's own click stays the toggle.
        assert.are.equal("gear", ns.RowKind(boots))
        assert.is_nil(boots.onClick)
        -- The boots: 1 of 4 lost (AL share 25%); TAP (600 + 3 x 1700) - 4 x 1000. Grey with "*": 4 pieces, too few.
        assert.are.equal("|cff808080(25%)*|r", boots.cells[9]:match("\n(.*)$"))
        assert.are.equal("|cff808080+" .. ns.MoneyColumn(1700) .. "*|r", boots.cells[17])
        -- The band's totals stay the sum of its gear.
        assert.are.equal("|cff808080+" .. ns.MoneyColumn(1700 + 600 + 200) .. "*|r", rows[4].cells[17])
        -- It closes again, and the state is kept.
        rows[4].onClick()
        assert.are.equal(4, #ns.Reports.AccuracyRows())
    end)

    it("draws the loss risk under EL and AL in parentheses, in the loss-risk colours", function()
        local r = ns.Reports.RiskLine
        assert.are.same({ "|cff40ff40(0%)|r", "|cff40ff40(29%)|r", "|cffffd100(30%)|r", "|cffff4040(60%)|r",
            "|cffff4040(100%)|r" }, { r(0), r(0.29), r(0.3), r(0.6), r(1) })
        -- EL's line: the chances of the outcomes under the price, per piece; bought for nothing of value: 100%.
        local t = time()
        ns.db.ledger.disenchants = { rec(t - 60, 1000, 0, 1000) }
        ns.db.ledger.sales = salesOf(ns.db.ledger.disenchants)
        local c = ns.Reports.AccuracyRows()[1].cells
        assert.are.equal("|cffff4040(100%)|r", c[8]:match("\n(.*)$"))
        assert.are.equal("|cff808080(0%)*|r", c[9]:match("\n(.*)$"))   -- AL: it did not lose (1 piece: grey, *)
    end)

    it("shows a band of one outcome (low = avg = high) as one value on one line, its row one line high", function()
        local t = time()
        ns.db.ledger.disenchants = {}
        for i = 1, 3 do
            ns.db.ledger.disenchants[i] = rec(t - i * 60, 100, 249, 249,
                { judged = { q = 2, cls = 4, band = 30, lo = 249, hi = 249 } })
        end
        local rows = ns.Reports.AccuracyRows()
        local band = rows[4]
        assert.are.equal("26-30", band.cells[1])
        assert.are.equal("|cffffffff" .. ns.Money(249) .. "|r", band.cells[5])     -- EDV: 2 49 once, not three times
        assert.are.equal(ns.SignedProfit(149), band.cells[14])                       -- EP
        -- (Two lines high: the loss risks under EL and AL, the user 2026-12-02; not the three of a range.)
        assert.are.equal(22 + math.ceil(ns.Widgets.LineHeight()), ns.Widgets.RowHeightOf(band, 22))
        assert.are.same({ 249, 149 }, { band.sort[5], band.sort[14] })               -- sorts by its value
    end)

    it("shows dashes for the low and high no piece has, on three lines, and makes a range only from saved ranges "
        .. "(the user, 2026-12-02)", function()
        local t = time()
        local GREY = "|cff808080-|r"
        local function lines(cell) return select(2, cell:gsub("\n", "")) + 1 end
        -- No piece of the band has a range: "-", the average of all, "-"; the row keeps its three lines.
        ns.db.ledger.disenchants = { rec(t - 60, 1000, 1500, 1700), rec(t - 120, 1000, 1700, 1700) }
        local band = ns.Reports.AccuracyRows()[4]
        assert.are.equal("26-30", band.cells[1])
        assert.are.equal(GREY .. "\n|cffffffff" .. ns.Money(1600) .. "|r\n" .. GREY, band.cells[5])
        assert.are.equal(GREY .. "\n" .. ns.SignedProfit(600) .. "\n" .. GREY, band.cells[14])
        assert.are.same({ 3, 3 }, { lines(band.cells[5]), lines(band.cells[14]) })
        assert.are.equal(ns.Widgets.RowHeightOf({ cells = { "a\nb\nc" } }, 22), ns.Widgets.RowHeightOf(band, 22))
        assert.are.same({ 1600, 600 }, { band.sort[5], band.sort[14] })   -- sorted by the average, as every range
        assert.is_truthy(band.tip[3]:find("0 of 2 pieces had a saved range", 1, true))
        assert.is_truthy(band.tip[3]:find("no estimate", 1, true))
        -- One of three has a range: low and high are that piece's (its own price for the profit), the average of all.
        ns.db.ledger.disenchants[3] = rec(t - 180, 2000, 2400, 1700,
            { judged = { q = 2, cls = 4, band = 30, lo = 900, hi = 5000 } })
        band = ns.Reports.AccuracyRows()[4]
        local lo, avg, hi = plain(band.cells[5]):match("^([^\n]*)\n([^\n]*)\n([^\n]*)$")
        assert.are.same({ ns.Money(900), ns.Money((1500 + 1700 + 2400) / 3), ns.Money(5000) }, { lo, avg, hi })
        assert.are.equal(ns.RangeText(900 - 2000, math.floor((5600 - 4000) / 3 + 0.5), 5000 - 2000), band.cells[14])
        assert.is_truthy(band.tip[3]:find("1 of 3 pieces had a saved range", 1, true))
        assert.is_truthy(band.tip[3]:find("the average of those 1, whose own average value is " .. ns.Money(2400,
            "average") .. "; the average in the middle is of all 3", 1, true))
        -- Its gear's row, under the band: the same range, and the note on its hover (its name has the item's tooltip).
        band.onClick()
        local gear = ns.Reports.AccuracyRows()[5]
        assert.are.equal(band.cells[5], gear.cells[5])
        assert.is_nil(gear.tip)
        assert.is_truthy(gear.hover:find("1 of 3 pieces had a saved range", 1, true))
        ns.Reports.AccuracyRows()[4].onClick()
        -- Pieces of one possible outcome do not speak for the others: a total of Rare and Uncommon gear without a
        -- saved range keeps its dashes (it would read low and high over its average).
        ns.db.ledger.disenchants = { rec(t - 60, 1000, 1500, 1700), rec(t - 120, 20000, 22000, 21000,
            { quality = 3, band = 50 }) }
        local total = ns.Reports.AccuracyRows()[1]
        assert.are.equal(GREY .. "\n|cffffffff" .. ns.Money(11750) .. "|r\n" .. GREY, total.cells[5])
        assert.is_truthy(total.tip[3]:find("0 of 2 pieces had a saved range; 1 more has one possible outcome", 1, true))
        assert.is_truthy(total.tip[3]:find("No range for the row", 1, true))
        -- Rare gear (one shard) without a saved range: one value on one line, as with one (UI.md Tables 1).
        ns.db.ledger.disenchants = { rec(t - 60, 20000, 22000, 21000, { quality = 3, band = 50 }) }
        local rare = ns.Reports.AccuracyRows()[4]
        assert.are.equal("|cffffffff" .. ns.Money(22000) .. "|r", rare.cells[5])
        assert.are.equal(ns.SignedProfit(2000), rare.cells[14])
        assert.are.same({ 1, 1 }, { lines(rare.cells[5]), lines(rare.cells[14]) })   -- (no range: no three lines)
        assert.is_truthy(rare.tip[3]:find("0 of 1 piece had a saved range; 1 more has one possible outcome", 1, true))
    end)

    it("averages the expected return, the actual return and their deviation per piece: ER + deviation = AR", function()
        local t = time()
        ns.db.ledger.disenchants = {
            rec(t - 60, 1000, 1500, 1700),     -- ER +50%, AR +70%: RD +20 points
            rec(t - 120, 3000, 3300, 3180),    -- ER +10%, AR +6%: RD -4 points
            rec(t - 180, 0, 500, 400),         -- bought for nothing: no return of its own, left out of both averages
        }
        ns.db.ledger.sales = salesOf(ns.db.ledger.disenchants)
        local rows = ns.Reports.AccuracyRows()
        for _, r in ipairs({ rows[1], rows[4] }) do   -- the totals and the band: computed the same way
            local c = r.cells
            assert.are.equal("+30%", plain(c[11]))   -- (50 + 10) / 2 over the two with a price, not EP / APP
            -- (70 + 6) / 2 = 30 + 8, not AP / APP (+32%: weighed by price); grey with "*": 3 pieces.
            assert.are.equal("|cff808080+38%*|r", c[12])
            assert.are.equal("|cff808080+8%*|r", c[13])   -- (20 - 4) / 2; grey with "*": 3 pieces
        end
        -- Sorted by their values, not their texts.
        for i, want in pairs({ [11] = 0.3, [12] = 0.38, [13] = 0.08 }) do
            assert.is_true(math.abs(rows[4].sort[i] - want) < 1e-9, i .. ": " .. tostring(rows[4].sort[i]))
        end
        -- Nothing with a price: no expected return, no deviation.
        ns.db.ledger.disenchants = { rec(t - 180, 0, 500, 400) }
        local c = ns.Reports.AccuracyRows()[1].cells
        assert.are.same({ "-", "-", "-" }, { plain(c[11]), plain(c[12]), plain(c[13]) })
    end)

    it("shows a grey - in every actual value of a row with no piece sold in full, its hover says how many, and "
        .. "marks the values of too few with a grey * (SDD NEXT)", function()
        local t = time()
        local L = ns.db.ledger
        L.disenchants = { rec(t - 60, 1000, 1500, 1700), rec(t - 120, 1000, 1500, 1700) }
        L.sales = {}                                                     -- nothing sold
        local band = ns.Reports.AccuracyRows()[4]
        local D = "|cff808080-|r"
        for _, i in ipairs({ 6, 7, 10, 12, 13, 15, 16, 17 }) do assert.are.equal(D, band.cells[i], "column " .. i) end
        assert.are.equal(D .. "\n" .. D, band.cells[9])                    -- AL keeps its two lines
        assert.are.equal(ns.MoneyColumn(1000), band.cells[4])            -- the price and the expected values stay
        assert.is_truthy(plain(band.cells[11]):find("+50%", 1, true))
        assert.is_truthy(band.tip[2]:find("0 of 2 pieces had every unit", 1, true))
        assert.is_truthy(band.tip[2]:find("0 of 4 units sold", 1, true))
        assert.is_truthy(band.tip[2]:find("no estimate", 1, true))
        -- One sold in full: its values alone, grey with "*" (1 piece, half the units).
        L.sales = { { t = t - 30, id = DUST, count = 2, net = 1800, untracked = 0 } }
        band = ns.Reports.AccuracyRows()[4]
        assert.are.equal("|cff808080" .. ns.MoneyColumn(1800) .. "*|r", band.cells[6])
        assert.are.equal("|cff808080+" .. ns.MoneyColumn(800) .. "*|r", band.cells[15])
        assert.are.equal("|cff808080+80%*|r", band.cells[12])
        assert.is_truthy(band.tip[2]:find("1 of 2 pieces had every unit", 1, true))
        assert.is_truthy(band.tip[2]:find("2 of 4 units sold", 1, true))
        band.onClick()
        local gear = ns.Reports.AccuracyRows()[5]
        assert.is_truthy(gear.hover:find("1 of 2 pieces had every unit", 1, true))
    end)

    it("leaves a piece with no value saved when bought out of the expected values, no value of its disenchant "
        .. "standing in (SDD NEXT)", function()
        local t = time()
        local D = "|cff808080-|r"
        local L = ns.db.ledger
        L.disenchants = { rec(t - 60, 1000, 1500, 1700), rec(t - 120, 1000, nil, 1700, { planned = 1900 }) }
        L.sales = salesOf(L.disenchants)
        local band = ns.Reports.AccuracyRows()[4]
        -- EDV and EP: of the one saved (1500), not (1500 + 1900) / 2; the dashes of its range on their lines.
        assert.are.equal(D .. "\n|cffffffff" .. ns.Money(1500) .. "|r\n" .. D, band.cells[5])
        assert.are.equal(D .. "\n" .. ns.SignedProfit(500) .. "\n" .. D, band.cells[14])
        assert.are.equal("+50%", plain(band.cells[11]))                    -- ER: the one piece
        -- ADV and AR: both pieces (sold in full); the deviation: the one with both, (1700 - 1500) / 1500.
        assert.are.equal("|cff808080" .. ns.MoneyColumn(1700) .. "*|r", band.cells[6])
        assert.are.equal("|cff808080+70%*|r", band.cells[12])
        assert.are.equal("|cff808080+13%*|r", band.cells[7])
        assert.is_truthy(table.concat(band.tip, " "):find("1 of 2 pieces had a saved value when bought", 1, true))
        -- None saved: the expected values are dashes, their row keeps its lines.
        L.disenchants = { rec(t - 120, 1000, nil, 1700, { planned = 1900 }) }
        L.sales = salesOf(L.disenchants)
        band = ns.Reports.AccuracyRows()[4]
        assert.are.equal(D .. "\n" .. D .. "\n" .. D, band.cells[5])
        assert.are.equal(D .. "\n" .. D .. "\n" .. D, band.cells[14])
        assert.are.equal(D .. "\n" .. D, band.cells[8])
        assert.are.same({ D, D, D, D }, { band.cells[7], band.cells[10], band.cells[11], band.cells[16] })
        assert.are.equal("|cff808080" .. ns.MoneyColumn(1700) .. "*|r", band.cells[6])   -- the ADV stays
    end)

    it("draws the deviation in points, green over 0, red under", function()
        local p = ns.Reports.Points
        assert.are.same({ "|cff40ff40+5%|r", "|cffff4040-5%|r", "|cffffffff0%|r", "|cff808080+5%*|r", "|cff808080-|r" },
            { p(0.05), p(-0.05), p(0.001), p(0.05, true), p(nil) })
    end)

    it("leaves out the disenchants with the Arcane Salvager when its check box is off", function()
        local t = time()
        ns.db.ledger.disenchants = { rec(t - 60, 1000, 1500, 1600), rec(t - 120, 3000, 3500, 4000, { salvager = true }) }
        ns.Reports.Show()
        ns.Reports.ShowView("accuracy")
        local box = ns.Reports.accCheck
        assert.is_true(box:IsShown() and box:GetChecked())
        assert.are.equal(ns.MoneyColumn(2000), ns.Reports.AccuracyRows()[1].cells[4])   -- both: (1000 + 3000) / 2
        box:SetChecked(false)
        box:Click()
        assert.is_false(ns.Reports.filter.accSalvager)
        assert.are.equal(ns.MoneyColumn(1000), ns.Reports.AccuracyRows()[1].cells[4])   -- without it
        assert.are.equal("1", plain(ns.Reports.AccuracyRows()[1].cells[3]))
        -- Only Salvager disenchants: nothing left, the table says why.
        ns.db.ledger.disenchants = { rec(t - 120, 3000, 3500, 4000, { salvager = true }) }
        local note = ns.Reports.AccuracyRows()
        assert.are.equal(1, #note)
        assert.is_truthy(note[1].cells[1]:find("without the Arcane Salvager", 1, true))
        box:SetChecked(true)
        box:Click()
        assert.is_nil(ns.Reports.filter.accSalvager)
    end)

    it("expects a loss from the band's outcomes scaled to the value when bought", function()
        local t = time()
        ns.db.ledger.disenchants = { rec(t - 60, 1000, 1000, 1000) }
        for _, mat in ipairs(ns.Data.MATERIALS) do ns.db.prices[mat.id] = { p = 500, t = t } end
        local el = plain(ns.Reports.AccuracyRows()[1].cells[8]:match("^[^\n]*"))
        -- Paid as much as the average: some outcomes are under it, so some loss is expected, less than the price.
        assert.are_not.equal(plain(ns.MoneyColumn(0)), el)
        assert.are_not.equal(plain(ns.MoneyColumn(1000)), el)
    end)

    it("colours each difference by whether it is good: more loss than expected is red", function()
        local d = ns.Reports.DiffPct
        assert.are.equal("|cff40ff40+10%|r", d(110, 100, true))
        assert.are.equal("|cffff4040+10%|r", d(110, 100, false))       -- a loss 10% over the one expected
        assert.are.equal("|cff40ff40-10%|r", d(90, 100, false))
        assert.are.equal("|cff808080+10%*|r", d(110, 100, true, true))  -- few data
        assert.are.equal("|cff808080-|r", d(110, 0, true))              -- nothing expected
        assert.are.equal("|cff40ff40+50%|r", d(-50, -100, true))         -- a profit of -50 against -100: better
    end)

    it("is no longer a tab of the Ledger, and an old saved view of it opens on Sales", function()
        local _, ns2 = load({ windows = { ledger = { view = "accuracy" } } })
        ns2.LedgerWindow.Show()
        assert.are.equal("sales", ns2.LedgerWindow.view)
        assert.is_nil(ns2.LedgerWindow.tabs.accuracy)
    end)
end)

describe("Old saved data with pricing faults", function()
    it("loads and draws every Reports view without an error", function()
        local t = 1700000000
        local env, ns = load({ ledger = { disenchants = {
            rec(t, 9125, 22328, 8000, { pricingFault = true }),
            rec(t + 60, 9125, 22328, 8000, { judged = { q = 3, cls = 4, band = 30 } }),
        } }, windows = { reports = { view = "camp" }, ledger = { accuracyFilter = { collapsed = { fault = true } } } } })
        ns.Reports.Show()
        assert.are.equal("gold", ns.Reports.view)                         -- the Camp tab is gone: the first tab
        ns.Reports.range = "all"
        for _, v in ipairs({ "gold", "gear", "materials", "competition", "accuracy", "odds" }) do ns.Reports.ShowView(v) end
        local rows = ns.Reports.AccuracyRows()
        assert.are.equal("2", plain(rows[1].cells[3]))                    -- both counted, no section apart
        for _, r in ipairs(rows) do assert.is_nil(plain(r.cells[1]):find("fault", 1, true)) end
        for _, m in ipairs(env.chat) do assert.is_nil(m:find("error", 1, true), m) end
    end)
end)

describe("The Reports' gold changes by year, month and day", function()
    it("groups them under headings with their sums, newest first, each opening and closing", function()
        local env, ns = load()
        ns.Reports.range = "all"
        local c = ns.Gold.Char(true)
        local function at(y, m, d, h) return os.time({ year = y, month = m, day = d, hour = h }) end
        env.clock = at(2026, 12, 1, 0)
        local e = ns.db.money.entries
        for _, x in ipairs({ { at(2025, 12, 31, 10), 500 }, { at(2026, 11, 28, 9), -200 }, { at(2026, 11, 29, 9), 300 },
            { at(2026, 11, 29, 11), 100 } }) do
            e[#e + 1] = { c = c, t = x[1], d = x[2], b = 10000, k = "sale", r = "a sale" }
        end
        local rows = ns.Reports.ChangeRows()
        local heads = {}
        for _, r in ipairs(rows) do if r.group then heads[#heads + 1] = plain(r.cells[1]) .. " " .. plain(r.cells[3]) end end
        local function m(x) return plain((x > 0 and "+" or "") .. ns.MoneyColumn(x)) end
        -- Each heading only its own part of the date (the user, 2026-11-30), its hover the full date.
        assert.are.same({ "2026 " .. m(200), "Nov " .. m(200), "29 " .. m(400), "28 " .. m(-200),
            "2025 " .. m(500), "Dec " .. m(500), "31 " .. m(500) }, heads)
        assert.are.same({ "2026", "2026-11", "2026-11-29" }, { rows[1].tip[1], rows[2].tip[1], rows[3].tip[1] })
        assert.are.equal(11, #rows)                                       -- 7 headings, 4 changes
        assert.are.equal(3 * 22, rows[4].indent)                          -- a change under its day
        -- Each level one step right of its parent: year, month, day, its changes.
        assert.are.same({ 0, 1, 2, 3 }, { rows[1].depth or 0, rows[2].depth, rows[3].depth, rows[4].depth })
        assert.are.equal(ns.Clock(at(2026, 11, 29, 11)), rows[4].cells[2])   -- newest first, its time of day
        -- The month closes: its days go, its sum stays.
        rows[2].onClick()
        rows = ns.Reports.ChangeRows()
        assert.are.equal(6, #rows)
        assert.is_false(rows[2].open)
        rows[2].onClick()
        assert.are.equal(11, #ns.Reports.ChangeRows())
    end)
end)
