-- The "Min disenchants" filter (the user, 2026-12-01, SDD 171): "We need a filter to show only data with more than X
-- amount of disenchants anywhere we display data about items or materials." One saved number; a row stays with at
-- least that many disenchants (the raw count it shows); totals and headings sum only the rows shown.
local helper = require("spec.helper")
local wow = require("spec.wow")

local DUST, LMAGIC = 11083, 10938

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("MinDe (the rules, MinDe.lua)", function()
    local MinDe
    setup(function()
        local ns = {}
        assert(loadfile("Salvager/MinDe.lua"))("Salvager", ns)
        MinDe = ns.MinDe
    end)

    it("reads a minimum: a whole number from 0 (off) to 9999", function()
        assert.are.same({ 0, 0, 0, 0, 20, 20, 7, 9999 }, { MinDe.Parse(nil), MinDe.Parse(""), MinDe.Parse("x"),
            MinDe.Parse(-3), MinDe.Parse("20"), MinDe.Parse(20.9), MinDe.Parse("007"), MinDe.Parse(123456) })
        assert.is_false(MinDe.On(0))
        assert.is_true(MinDe.On("5"))
    end)

    it("keeps the rows with at least the minimum, in their order, and counts the rest", function()
        local rows = { { n = 3 }, { n = 20 }, { n = 19 }, { n = 45 }, {} }
        local function n(r) return r.n end
        local all, none = MinDe.Keep(rows, 0, n)
        assert.are.equal(rows, all)                              -- off: the same list, nothing hidden
        assert.are.equal(0, none)
        local kept, hidden = MinDe.Keep(rows, 20, n)
        assert.are.same({ { n = 20 }, { n = 45 } }, kept)        -- "at least": 20 stays, 19 goes
        assert.are.equal(3, hidden)
        assert.is_true(MinDe.Passes(20, 20))
        assert.is_false(MinDe.Passes(19, 20))
        assert.is_true(MinDe.Passes(0, 0))
        assert.is_false(MinDe.Passes(nil, 1))
    end)

    it("says its state next to the box: All while off, N hidden while it hides rows", function()
        assert.are.same({ "All", "off" }, { MinDe.State(0, 0) })
        assert.are.same({ "2 hidden", "hidden" }, { MinDe.State(20, 2) })
        assert.are.same({ "", "none" }, { MinDe.State(20, 0) })
        MinDe.SetHidden("a.view", 4)
        assert.are.same({ 4, 0 }, { MinDe.Hidden("a.view"), MinDe.Hidden("another") })
    end)

    it("says why a table is empty, and that totals sum only the rows shown", function()
        assert.are.equal("No gear with at least 20 disenchants. Clear \"Min disenchants\" to see all.",
            MinDe.Empty("gear", 20))
        assert.is_nil(MinDe.TotalNote(0, 3))
        assert.are.equal("Min disenchants 20 is on: this sums only the rows shown (3 hidden). Clear it to count "
            .. "every row.", MinDe.TotalNote(20, 3))
        assert.are.same({ "Total", "Total shown", "All bands shown" },
            { MinDe.TotalLabel(0), MinDe.TotalLabel(5), MinDe.TotalLabel(5, "All bands") })
        local row = MinDe.NoteRow({ cells = {} }, "|cffffd100Armor|r", 20, 1)
        assert.are.equal("Armor", row.tip[1])
        assert.is_truthy(row.tip[2]:find("only the rows shown", 1, true))
        local own = MinDe.NoteRow({ tip = { "Pieces that lost", "x" } }, "Total", 20, 0)
        assert.are.same({ "Pieces that lost", "x" }, { own.tip[1], own.tip[2] })
        assert.are.equal(3, #own.tip)
        assert.is_nil(MinDe.NoteRow({}, "Total", 0, 0).tip)      -- off: the row as it was
    end)

    it("marks a value in grey where rows are not hidden", function()
        assert.are.equal("", MinDe.Mark(5, 0))
        assert.are.equal("", MinDe.Mark(20, 20))
        assert.are.equal(" (<20)", plain(MinDe.Mark(6, 20)))
        assert.are.equal("|cff808080", MinDe.Mark(6, 20):sub(1, 10))
        assert.is_nil(MinDe.MarkNote(20, 20, "of this band"))
        assert.are.equal("6 disenchants of this band: under your Min disenchants (20).",
            MinDe.MarkNote(6, 20, "of this band"))
        assert.are.equal("1 disenchant gave this material: under your Min disenchants (20).",
            MinDe.MarkNote(1, 20, "gave this material"))
    end)

    it("says in its help which count the view filters on, and that it is the raw one", function()
        local help = table.concat(MinDe.Help("the gear row's Disenchanted."), " ")
        for _, part in ipairs({ "at least", "the gear row's Disenchanted.", "raw count, not the weighted",
            "only the rows shown", "One value for every Salvager window", "Empty or 0: all rows" }) do
            assert.is_truthy(help:find(part, 1, true), part)
        end
    end)
end)

describe("Ledger.Counts", function()
    it("counts the disenchants per band, gear and material, the rolled-up days too, in a period", function()
        local ns = helper.load()
        local Ledger = ns.Ledger
        local function rec(t, itemID, got, extra)
            local r = { t = t, itemID = itemID, quality = 2, classID = 4, band = 30, got = got }
            for k, v in pairs(extra or {}) do r[k] = v end
            return r
        end
        local state = Ledger.Init({ disenchants = { rec(100, 1, { [DUST] = 2 }), rec(200, 1, { [DUST] = 1, [LMAGIC] = 1 }),
            rec(300, 2, { [LMAGIC] = 2 }, { band = 35 }) } })
        state.archive = Ledger.NewArchive()
        state.archive.d = { { itemID = 1, quality = 2, classID = 4, band = 30, n = 5, known = 5, paid = 0, ts = 5 * 50,
            mats = { [DUST] = { u = 9, h = 4 } } } }
        local c = Ledger.Counts(state)
        assert.are.same({ 7, 1 }, { c.items[1], c.items[2] })
        assert.are.same({ 7, 1 }, { c.bands[Ledger.BandKey(2, 4, 30)], c.bands[Ledger.BandKey(2, 4, 35)] })
        assert.are.same({ 6, 2 }, { c.mats[DUST], c.mats[LMAGIC] })     -- the disenchants that gave it, not its units
        local part = Ledger.Counts(state, 150, 250)
        assert.are.same({ 1, nil, 1, 1 }, { part.items[1], part.items[2], part.mats[DUST], part.mats[LMAGIC] })
    end)
end)

describe("The Min disenchants filter in the windows", function()
    local ns
    local function load(min)
        wow.install()
        local now = time()
        local function d(dt, id, cost, got, extra)
            local vals = {}
            for mat, qty in pairs(got) do vals[mat] = 300 * qty end
            local r = { t = now - dt, itemID = id, link = "[Gear " .. id .. "]", ilvl = 30, quality = 2, classID = 4,
                band = 30, cost = cost, costKnown = true, got = got, vals = vals, value = 300 }
            for k, v in pairs(extra or {}) do r[k] = v end
            return r
        end
        _G.SalvagerDB = { ledger = { disenchants = {
            d(3600, 1, 100, { [DUST] = 1 }), d(3500, 1, 100, { [DUST] = 2 }), d(3400, 1, 100, { [DUST] = 1 }),
            d(3300, 2, 100, { [DUST] = 1 }),
            d(3200, 3, 300, { [LMAGIC] = 1 }, { quality = 3 }),
            d(3100, 4, 100, { [DUST] = 1 }, { classID = 2 }),
        }, sales = { { t = now - 60, id = DUST, count = 5, net = 1000, untracked = 0 } } },
            settings = { minDisenchants = min },
            windows = { reports = { view = "gear", gearTab = "history", range = "all" } } }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.Reports.Show()
        ns.Reports.range = "all"
        return ns.Reports
    end
    local function names(rows)
        local out = {}
        for _, r in ipairs(rows) do out[#out + 1] = plain(r.cells[1]) end
        return out
    end
    local function has(list, text)
        for _, x in ipairs(list) do if tostring(x):find(text, 1, true) then return true end end
        return false
    end

    it("is off by default: every row, the totals as before, \"All\" next to the box", function()
        local R = load(nil)
        assert.are.equal(0, ns.MinDisenchants())
        -- (Gear 3 and 4: no unit sold, no actual value yet: last, SDD NEXT.)
        assert.are.same({ "Total", "[Gear 1]", "[Gear 2]", "[Gear 3]", "[Gear 4]" }, names(R.ItemRows()))
        assert.is_nil(R.ItemRows()[1].tip)
        assert.are.equal("All", R.bars.minDeGear.state:GetText())
        assert.are.equal("", R.bars.minDeGear.edit:GetText())
    end)

    it("hides the gear under the minimum, sums only the rows shown and says so (Purchases > History)", function()
        local R = load(3)
        local rows = R.ItemRows()
        assert.are.same({ "Total shown", "[Gear 1]" }, names(rows))
        assert.are.equal("3", plain(rows[1].cells[3]))                       -- Disenchanted: the row shown alone
        assert.is_truthy(rows[1].tip[#rows[1].tip]:find("sums only the rows shown (3 hidden)", 1, true))
        assert.are.equal(3, ns.MinDe.Hidden("reports.gear.history"))
        ns.Reports.Refresh()
        assert.are.equal("3 hidden", R.bars.minDeGear.state:GetText())
        assert.are.equal("3", R.bars.minDeGear.edit:GetText())
        ns.SetMinDisenchants(50)
        assert.are.same({ "No gear with at least 50 disenchants. Clear \"Min disenchants\" to see all." },
            names(R.ItemRows()))
    end)

    it("hides bands and keeps a heading while one band under it stays (Purchases > Bands, Breakdown)", function()
        local R = load(2)
        local rows = R.ProfitRows()
        -- Uncommon Armor 26-30 has 4; the Rare band and the weapons' band have 1 each.
        assert.are.equal(3 + 1, #rows)
        assert.are.same({ "Total shown", "Armor", "Uncommon" }, { names(rows)[1], names(rows)[2], names(rows)[3] })
        assert.are.equal("4", plain(rows[1].cells[2]))
        assert.are.equal("4", plain(rows[2].cells[2]))                       -- the heading: the bands shown
        assert.is_truthy(rows[2].tip[#rows[2].tip]:find("only the rows shown", 1, true))
        assert.are.equal(2, ns.MinDe.Hidden("reports.gear.bands"))
        local acc = R.AccuracyRows()
        assert.are.same({ "All bands shown", "Armor", "Uncommon" }, { names(acc)[1], names(acc)[2], names(acc)[3] })
        assert.are.equal(4, #acc)
        assert.are.equal("4", plain(acc[1].cells[3]))
        ns.SetMinDisenchants(0)
        assert.are.equal("6", plain(R.ProfitRows()[1].cells[2]))
        assert.are.equal("Total", names(R.ProfitRows())[1])
    end)

    it("filters Sales > Gear by the row's Disenchanted and Sales > Materials by the disenchants that gave it", function()
        local R = load(2)
        local gear = R.GearSalesRows()
        assert.are.same({ "Total shown", "Armor", "Uncommon", "[Gear 1]" }, names(gear))
        assert.are.equal("3", plain(gear[1].cells[3]))
        -- Dust came from 5 disenchants, the essence from 1; the table gets no column for it.
        local mats = R.MaterialRows()
        assert.are.same({ "Total shown", ns.MaterialName(DUST) }, names(mats))
        assert.are.equal(1, ns.MinDe.Hidden("reports.sales.materials"))
        local titles = {}
        for _, c in ipairs(R.COLUMNS.materials) do titles[#titles + 1] = c[1] end
        assert.is_false(has(titles, "Disenchants"))
    end)

    it("filters the Charts' lists and the Disenchant Odds' cards", function()
        load(2)
        local cards, headings = 0, 0
        for _, c in ipairs(ns.Odds.Cards()) do
            if c.heading then
                headings = headings + 1
                assert.is_truthy(c.help[#c.help]:find("only the rows shown", 1, true))
            elseif c.band then
                cards = cards + 1
                assert.is_true(c.band.dWithout + c.band.dWith >= 2)
            end
        end
        assert.are.same({ 1, 2 }, { cards, headings })                       -- Armor > Uncommon > its one band
        ns.SetMinDisenchants(99)
        assert.are.equal("No band with at least 99 disenchants. Clear \"Min disenchants\" to see all.",
            plain(ns.Odds.Cards()[1].title))
    end)

    it("filters the breakdown windows' By gear, By item level band and By material tables", function()
        load(2)
        ns.Breakdown.Open(DUST)
        local byGear = ns.Breakdown.stack.lists[1]
        local shown = {}
        for i = 1, byGear.rawCount do shown[#shown + 1] = plain(byGear.rawGet(i).cells[1]) end
        assert.are.same({ "[Gear 1]" }, shown)                               -- gear 2 and 4: one disenchant each
        assert.are.equal("3 hidden", ns.Breakdown.minDe.state:GetText())     -- two gear, one band
        local bands = ns.Breakdown.BandRows(DUST)
        assert.are.same({ "Armor", "Uncommon" }, { names(bands)[1], names(bands)[2] })
        assert.are.equal(3, #bands)
        local b = ns.Ledger.GearBreakdown(ns.db.ledger, 1)
        assert.are.same({ ns.MaterialName(DUST) }, names(ns.GearBreakdown.MaterialRows(b)))
        ns.SetMinDisenchants(4)
        assert.are.same({ "No material with at least 4 disenchants. Clear \"Min disenchants\" to see all." },
            names(ns.GearBreakdown.MaterialRows(b)))
        assert.are.same({ "No band with at least 4 disenchants. Clear \"Min disenchants\" to see all." },
            names(ns.GearBreakdown.BandRows(b)))
    end)

    it("only marks in grey where rows are one gear's facts (Gear Details)", function()
        load(5)
        local rows = ns.GearWindow.HistoryRows({ itemID = 1, quality = 2, classID = 4, ilvl = 30, buyout = 100 })
        assert.are.equal(2, #rows)
        assert.are.equal("3 (<5)", plain(rows[1].cells[3]))
        assert.is_truthy(rows[1].notes[1]:find("under your Min disenchants (5)", 1, true))
        ns.SetMinDisenchants(0)
        assert.are.equal("3", plain(ns.GearWindow.HistoryRows({ itemID = 1, quality = 2, classID = 4, ilvl = 30,
            buyout = 100 })[1].cells[3]))
    end)

    it("takes the actual values of Purchases and Gear Details only from the pieces sold in full (SDD NEXT)", function()
        local R = load(nil)
        local GREY = "|cff808080"
        -- 5 dust sold, first in, first out: gear 1's 3 pieces and gear 2's; gear 4's dust and gear 3's essence not.
        local total = R.ProfitRows()[1]
        assert.are.equal("6", plain(total.cells[2]))
        assert.are.equal(ns.MoneyColumn(800), total.cells[4])            -- Total PP: all 6
        assert.are.equal(GREY .. ns.MoneyColumn(1000) .. "*|r", total.cells[6])   -- ADV: the 4 sold, 5 x 200
        assert.are.equal(GREY .. "+" .. ns.MoneyColumn(600) .. "*|r", total.cells[7])   -- AP: against their 400
        assert.are.equal(GREY .. "+150%*|r", total.cells[8])
        assert.are.equal(GREY .. "+" .. ns.MoneyColumn(150) .. "*|r", total.cells[9])   -- AP each: over the 4
        assert.is_truthy(total.hover:find("4 of 6 pieces had every unit", 1, true))
        local items = R.ItemRows()
        assert.are.equal(GREY .. ns.MoneyColumn(250) .. "*|r", items[1].cells[5])   -- ADV each: 1000 / 4
        local four
        for _, r in ipairs(items) do if r.itemID == 4 then four = r end end
        assert.are.same({ GREY .. "-|r", GREY .. "-|r", GREY .. "-|r" }, { four.cells[5], four.cells[6], four.cells[7] })
        assert.is_truthy(four.hover:find("0 of 1 piece had every unit", 1, true))
        local hist = ns.GearWindow.HistoryRows({ itemID = 4, quality = 2, classID = 2, ilvl = 30, buyout = 100 })
        assert.are.same({ GREY .. "-|r", GREY .. "-|r", GREY .. "-|r" }, { hist[1].cells[5], hist[1].cells[6],
            hist[1].cells[7] })
        assert.is_truthy(table.concat(hist[1].notes, " "):find("0 of 1 piece had every unit", 1, true))
        hist = ns.GearWindow.HistoryRows({ itemID = 1, quality = 2, classID = 4, ilvl = 30, buyout = 100 })
        assert.are.equal(GREY .. ns.MoneyColumn(800) .. "*|r", hist[1].cells[5])   -- gear 1: 4 dust, 200 each
    end)

    it("is one value for every window: typed in one box, shown in the others; the X and Escape clear it", function()
        local R = load(nil)
        -- (The other box: the Disenchant Odds pop-out's; until 2026-12-02 the Materials pop-out's, the main window has
        -- none now.)
        ns.Odds.PopOut()
        local box, other = R.bars.minDeGear, nil
        local function find(fr)
            if rawget(fr, "isMinDe") then other = { edit = fr } end
            for _, c in ipairs(fr._children or {}) do find(c) end
        end
        find(ns.Reports.pops.frames.odds)
        assert.is_truthy(other)
        local function type_(edit, text)
            edit:SetText(text)
            edit.scripts.OnTextChanged(edit, true)
        end
        type_(box.edit, "3")
        assert.are.equal(3, ns.db.settings.minDisenchants)
        assert.are.equal("3", other.edit:GetText())
        assert.are.same({ "Total shown", "[Gear 1]" }, names(R.ItemRows()))
        other.edit.clear:Click()
        assert.are.equal(0, ns.MinDisenchants())
        assert.are.equal("", box.edit:GetText())
        assert.are.equal("All", box.state:GetText())
        type_(box.edit, "4")
        assert.are.equal(4, ns.MinDisenchants())
        box.edit.scripts.OnEscapePressed(box.edit)
        assert.are.equal(0, ns.MinDisenchants())
    end)

    it("is not in the main window: no box on any tab or its pop-outs, no row hidden, no mark (the user, 2026-12-02)",
        function()
        load(3)
        ns.UI.Show()
        local boxes = 0
        local function walk(fr)
            if rawget(fr, "isMinDe") then boxes = boxes + 1 end
            for _, c in ipairs(fr._children or {}) do walk(c) end
        end
        for _, view in ipairs({ "deals", "materials", "limits" }) do
            ns.UI.view = view
            ns.UI.Refresh()
        end
        walk(_G.SalvagerFrame)
        ns.Materials.PopOut()
        walk(_G.SalvagerMaterialsFrame)
        assert.are.equal(0, boxes)
        -- The Materials list keeps the materials under the minimum (Lesser Magic: 1 disenchant, Dust: 5).
        ns.db.settings.materialsDataOnly = true
        local mats = {}
        for _, r in ipairs(ns.Materials.Rows()) do mats[r.itemID] = true end
        assert.is_true(mats[DUST] and mats[LMAGIC])
        for _, r in ipairs(ns.LimitsWindow.Rows()) do
            if not r.head then
                assert.is_nil(plain(r.cells[2]):find("(<", 1, true))
                assert.is_nil(plain(r.cells[4]):find("(<", 1, true))
            end
        end
    end)
end)
