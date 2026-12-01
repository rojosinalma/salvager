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

local function titles(cols)
    local out = {}
    for i, c in ipairs(cols) do out[i] = c[1] end
    return out
end

local function plain(text) return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("Ledger.Accuracy's averages, range and loss (pure)", function()
    local Ledger
    setup(function() Ledger = helper.load().Ledger end)

    it("keeps sums of the pieces, the range when bought (the average where none), the loss and the expected loss", function()
        local state = Ledger.Init({})
        state.disenchants = {
            rec(100, 1000, 1500, 1800, { judged = { q = 2, cls = 4, band = 30, lo = 900, hi = 2400 } }),
            rec(200, 1000, 1500, 700),                                   -- no range kept: the average for both ends
        }
        local seen = {}
        local acc = Ledger.Accuracy(state, nil, { lossOf = function(r, paid, ev)
            seen[#seen + 1] = { r.t, paid, ev }
            return 50
        end })
        local b = acc.bands[1]
        assert.are.same({ 2, 2000, 3000, 900 + 1500, 2400 + 1500 }, { b.n, b.paid, b.promised, b.lo, b.hi })
        assert.are.equal(2500, b.sold)                                    -- none sold yet: the disenchant values
        assert.are.same({ 300, 1 }, { b.loss, b.losers })                -- 1000 - 700: one piece lost
        assert.are.equal(100, b.el)                                       -- 50 a piece
        assert.are.same({ { 100, 1000, 1500 }, { 200, 1000, 1500 } }, seen)
        assert.are.same({ b.n, b.loss, b.el }, { acc.total.n, acc.total.loss, acc.total.el })
        -- The returns per piece: (1500 - 1000) / 1000 twice; (1800 - 1500) / 1000 + (700 - 1500) / 1000.
        assert.are.same({ 2, 1, -0.5 }, { b.rn, b.er, b.rd })
        assert.are.same({ b.rn, b.er, b.rd }, { acc.total.rn, acc.total.er, acc.total.rd })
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
        assert.are.same({ "Band", "Disenchanted", "Average purchase price (APP)", "Average expected disenchant value (EDV)",
            "Average actual disenchant value (ADV)", "Average disenchant value deviation (EDV/ADV %)", "Average expected loss (EL)",
            "Average actual loss (AL)", "Average loss deviation (EL/AL %)", "Average expected return (ER %)",
            "Calculated actual return (AR %)", "Average return deviation (ER/AR %)", "Average expected profit (EP)",
            "Average actual profit (AP)", "Average profit deviation (EP/AP %)" }, titles(cols))
        for i = 2, #cols do
            assert.is_table(cols[i].help, cols[i][1])
            assert.are.equal("CENTER", ns.Widgets.ColumnJustify(i, cols), cols[i][1])   -- the one rule (SDD 153)
        end
        -- The ranges: the title, its parts on a second line (SDD 153).
        assert.are.same({ "low - avg - high", "low - avg - high" }, { cols[4].sub, cols[13].sub })
        assert.is_truthy(cols[8].help[2]:find("under its price", 1, true))   -- the loss, defined
        -- The returns, each help with its formula (UI.md Words 2).
        assert.are.same({ "EP / PP:", "AP / APP:", "AR - ER:" }, { cols[10].help[2]:match("^%S+ / %S+:"),
            cols[11].help[2]:match("^%S+ / %S+:"), cols[12].help[2]:match("^%S+ %- %S+:") })
    end)

    it("shows the average of one piece, not the sum of the band's pieces (the 88g 57s of 2026-11-29)", function()
        local t = time()
        ns.db.ledger.disenchants = {}
        for i = 1, 25 do
            ns.db.ledger.disenchants[i] = rec(t - i * 60, 1000, 1500, i <= 5 and 600 or 1700,
                { judged = { q = 2, cls = 4, band = 30, lo = 900, hi = 2400 } })
        end
        local rows = ns.Reports.AccuracyRows()
        -- The totals first, pinned under the titles; then Armor, Uncommon, the band.
        assert.are.same({ "All bands", "under", true, true }, { rows[1].cells[1], rows[1].rule, rows[1].pinned,
            rows[1].bold })
        assert.is_truthy(rows[2].cells[1]:find("Armor", 1, true))
        assert.is_truthy(rows[3].cells[1]:find("Uncommon", 1, true))
        assert.are.equal("26-30", rows[4].cells[1])
        for _, r in ipairs({ rows[1], rows[2], rows[3], rows[4] }) do
            local c = r.cells
            assert.are.equal("25", plain(c[2]))
            assert.are.equal(ns.MoneyColumn(1000), c[3])                 -- APP: one piece's, not 25 x
            local lo, avg, hi = plain(c[4]):match("^([^\n]*)\n([^\n]*)\n([^\n]*)$")   -- one value per line
            assert.are.same({ ns.Money(900), ns.Money(1500), ns.Money(2400) }, { lo, avg, hi })
            local dv = (5 * 600 + 20 * 1700) / 25                          -- 1480
            assert.are.equal(ns.MoneyColumn(dv), c[5])
            -- (1480 - 1500) / 1500; grey with "*": no Soul Dust sold yet, so the DV is the value at the disenchant.
            assert.are.equal("|cff808080-1%*|r", c[6])
            assert.are.equal(ns.MoneyColumn(5 * 400 / 25), c[8])          -- Avg AL: 5 lost 400, over all 25
            assert.are.equal("|cff40ff40+50%|r", c[10])                   -- Avg ER: (1500 - 1000) / 1000
            assert.are.equal("|cff40ff40+48%|r", c[11])                   -- AR: (1480 - 1000) / 1000
            -- Avg RD: (5 x (600 - 1500) + 20 x (1700 - 1500)) / 1000 / 25 = -2 points, grey: nothing sold yet.
            assert.are.equal("|cff808080-2%*|r", c[12])
            assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(dv - 1000) .. "|r", c[14])   -- Avg AP
            assert.are.equal("|cff808080-4%*|r", c[15])                   -- (480 - 500) / 500, grey likewise
            assert.is_truthy(r.tip[2]:find("5 of 25 pieces lost", 1, true))
        end
        assert.is_true(rows[2].group and rows[2].open)
        -- A heading closes and keeps its averages.
        rows[2].onClick()
        local closed = ns.Reports.AccuracyRows()
        assert.are.equal(2, #closed)
        assert.are.equal(ns.MoneyColumn(1000), closed[2].cells[3])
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
        assert.are.equal("|cffffffff" .. ns.Money(249) .. "|r", band.cells[4])     -- EDV: 2 49 once, not three times
        assert.are.equal(ns.SignedProfit(149), band.cells[13])                       -- EP
        assert.are.equal(22, ns.Widgets.RowHeightOf(band, 22))
        assert.are.same({ 249, 149 }, { band.sort[4], band.sort[13] })               -- sorts by its value
    end)

    it("averages the expected return and its deviation per piece; the actual return is AP / APP", function()
        local t = time()
        ns.db.ledger.disenchants = {
            rec(t - 60, 1000, 1500, 1700),     -- ER +50%, AR +70%: RD +20 points
            rec(t - 120, 3000, 3300, 3180),    -- ER +10%, AR +6%: RD -4 points
            rec(t - 180, 0, 500, 400),         -- bought for nothing: no return of its own, left out of both averages
        }
        local rows = ns.Reports.AccuracyRows()
        for _, r in ipairs({ rows[1], rows[4] }) do   -- the totals and the band: computed the same way
            local c = r.cells
            assert.are.equal("+30%", plain(c[10]))   -- (50 + 10) / 2 over the two with a price, not EP / APP
            assert.are.equal("+32%", plain(c[11]))   -- (1700 + 3180 + 400 - 4000) / 4000
            assert.are.equal("|cff808080+8%*|r", c[12])   -- (20 - 4) / 2; grey with "*": 3 pieces
        end
        -- Sorted by their values, not their texts.
        for i, want in pairs({ [10] = 0.3, [11] = 0.32, [12] = 0.08 }) do
            assert.is_true(math.abs(rows[4].sort[i] - want) < 1e-9, i .. ": " .. tostring(rows[4].sort[i]))
        end
        -- Nothing with a price: no expected return, no deviation.
        ns.db.ledger.disenchants = { rec(t - 180, 0, 500, 400) }
        local c = ns.Reports.AccuracyRows()[1].cells
        assert.are.same({ "-", "-", "-" }, { plain(c[10]), plain(c[11]), plain(c[12]) })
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
        assert.are.equal(ns.MoneyColumn(2000), ns.Reports.AccuracyRows()[1].cells[3])   -- both: (1000 + 3000) / 2
        box:SetChecked(false)
        box:Click()
        assert.is_false(ns.Reports.filter.accSalvager)
        assert.are.equal(ns.MoneyColumn(1000), ns.Reports.AccuracyRows()[1].cells[3])   -- without it
        assert.are.equal("1", plain(ns.Reports.AccuracyRows()[1].cells[2]))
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
        local el = plain(ns.Reports.AccuracyRows()[1].cells[7])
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
        assert.are.equal("2", plain(rows[1].cells[2]))                    -- both counted, no section apart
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
