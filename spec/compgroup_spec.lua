-- The Ledger's Competition grouped (the user, 2026-11-30): by competitor (the default, the look before), by
-- material or by date (year, month, day), each heading with its group's numbers, the totals first.
local wow = require("spec.wow")

local DUST, VISION = 11083, 11137

local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("Competition: Group by competitor, material or date", function()
    local ns, LW
    local day0, day2
    setup(function()
        wow.install()
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        LW = ns.LedgerWindow
        local C = ns.Competition
        local function line(each, qty, owners)
            return { each = each, qty = qty, ownQty = 0, owners = owners, total = #owners }
        end
        local now = time()
        day0, day2 = now - 60, now - 2 * 86400
        -- Two days ago: Bob under your Soul Dust. Today: Bob and Ann under your Vision Dust, Ann under Soul Dust,
        -- and a seller with no name (left out everywhere).
        C.Observe(ns.db.competition, DUST, { line(430, 50, { "Bob" }) }, { { each = 500, qty = 20 } }, day2)
        C.Observe(ns.db.competition, VISION, { line(900, 5, { "Bob", "Ann" }) }, { { each = 1000, qty = 5 } }, day0 - 30)
        C.Observe(ns.db.competition, DUST, { line(450, 10, { "Ann", "" }) }, { { each = 500, qty = 20 } }, day0)
    end)
    after_each(function()
        LW.SetCompetitionGroup(nil)
        LW.SetCompetitionPeriod("all")
    end)

    local function heads(rows)
        local out = {}
        for _, r in ipairs(rows) do if r.group then out[#out + 1] = r end end
        return out
    end

    it("keeps the look before as the default: a heading per competitor, the totals first", function()
        assert.are.equal("name", LW.CompetitionGroup())
        local rows = LW.CompetitionRows()
        assert.are.same({ "Total", "4", true }, { rows[1].cells[1], rows[1].cells[2], rows[1].pinned })
        local names = {}
        for _, h in ipairs(heads(rows)) do names[#names + 1] = h.cells[1] end
        assert.are.same({ "Ann", "Bob" }, (function() table.sort(names) return names end)())
    end)

    it("by material: a heading per material with its numbers, its sellers under it, saved for the subtab", function()
        LW.SetCompetitionGroup("material")
        assert.are.equal("material", ns.db.windows.ledger.competitionGroup)
        local rows = LW.CompetitionRows()
        assert.are.same({ "Total", "4" }, { rows[1].cells[1], rows[1].cells[2] })
        local h = heads(rows)
        assert.are.equal(2, #h)
        for _, x in ipairs(h) do
            assert.is_true(x.item)
            assert.is_false(x.open)                 -- closed at first, as the History's materials
        end
        -- Open each: its sellers under it, one step in, the most seen first; their counts add up to the heading's.
        for _, x in ipairs(h) do x.onClick() end
        rows = LW.CompetitionRows()
        local current, sum = nil, {}
        for i = 2, #rows do
            local r = rows[i]
            if r.group then
                current = r
                sum[r] = 0
                assert.are.equal(0, r.indent)
            else
                assert.are.equal(22, r.indent)
                assert.are_not.equal(ns.Competition.UNKNOWN, r.cells[1])
                sum[current] = sum[current] + tonumber(r.cells[2])
            end
        end
        for head, n in pairs(sum) do assert.are.equal(tonumber(head.cells[2]), n, plain(head.cells[1])) end
        local dust
        for head in pairs(sum) do if head.itemID == DUST then dust = head end end
        assert.are.equal("2 sellers", plain(dust.cells[1]):match("(%d+ sellers?)$"))
        for _, x in ipairs(heads(rows)) do x.onClick() end
    end)

    it("by date: year, month, day headings with their own part of the date, each level one step in", function()
        LW.SetCompetitionGroup("date")
        local rows = LW.CompetitionRows()
        local h = heads(rows)
        -- The years and months open, the days closed: year, month, then the days newest first.
        local today, before = ns.Util.FormatDate(day0), ns.Util.FormatDate(day2)
        assert.are.equal(today:sub(1, 4), h[1].tip[1])
        assert.are.equal(today:sub(1, 7), h[2].tip[1])
        assert.are.equal(today, h[3].tip[1])
        assert.are.equal(ns.Util.DateHeading(today, 3), plain(h[3].cells[1]):match("^(%S+)"))
        assert.are.equal(ns.Util.DateHeading(today, 2), plain(h[2].cells[1]):match("^(%S+)"))
        assert.are.same({ 0, 1, 2 }, { h[1].depth or 0, h[2].depth, h[3].depth })
        assert.is_false(h[3].open)
        -- Today: 3 named undercuts by 2 sellers.
        assert.are.same({ "3", "2 sellers" }, { h[3].cells[2], plain(h[3].cells[1]):match("(%d+ sellers?)$") })
        local found
        for _, x in ipairs(h) do if x.tip[1] == before then found = x end end
        assert.is_table(found)
        assert.are.equal("1", found.cells[2])
        -- A day opened: its sellers, the latest first, Last seen their latest time that day, three steps in.
        h[3].onClick()
        rows = LW.CompetitionRows()
        local under = {}
        for i, r in ipairs(rows) do
            if r.group and r.tip[1] == today then
                for j = i + 1, #rows do
                    if rows[j].group then break end
                    under[#under + 1] = rows[j]
                end
            end
        end
        assert.are.equal(2, #under)
        assert.are.same({ "Ann", ns.Clock(day0), 3 }, { under[1].cells[1], under[1].cells[3], under[1].depth })
        assert.are.same({ "Bob", ns.Clock(day0 - 30) }, { under[2].cells[1], under[2].cells[3] })
        h[3].onClick()
    end)

    it("narrows to the Period picked (the shared date picker): rows, headings and totals, saved for the subtab", function()
        assert.are.equal("all", LW.CompetitionPeriod())
        LW.SetCompetitionPeriod("day")   -- the last 24 hours: today's 3 named undercuts, not the one 2 days ago
        assert.are.equal("day", ns.db.windows.ledger.compPeriod)
        local rows = LW.CompetitionRows()
        assert.are.same({ "Total", "3" }, { rows[1].cells[1], rows[1].cells[2] })
        local bob
        for _, h in ipairs(heads(rows)) do if h.cells[1] == "Bob" then bob = h end end
        assert.are.equal("1", bob.cells[2])
        LW.SetCompetitionGroup("material")
        local sum = 0
        for _, h in ipairs(heads(LW.CompetitionRows())) do sum = sum + tonumber(h.cells[2]) end
        assert.are.equal(3, sum)
        LW.SetCompetitionGroup("date")
        for _, h in ipairs(heads(LW.CompetitionRows())) do
            assert.are_not.equal(ns.Util.FormatDate(day2), h.tip[1])
        end
        -- A day with none: the note says how to see every one.
        LW.SetCompetitionPeriod("day:2001-01-01")
        rows = LW.CompetitionRows()
        assert.are.equal(1, #rows)
        assert.is_truthy(rows[1].cells[1]:find("Pick All time", 1, true))
        -- A value it does not know falls back to All time.
        ns.db.windows.ledger.compPeriod = "nonsense"
        assert.are.equal("all", LW.CompetitionPeriod())
    end)

    it("shows a grey - for the coin gap and the lowest price of a row over more than one material (audit 18c, d)",
        function()
        local GREY_DASH = "|cff808080-|r"
        -- By name: Bob and Ann each undercut Soul Dust and Vision Dust.
        for _, h in ipairs(heads(LW.CompetitionRows())) do
            assert.are.same({ GREY_DASH, GREY_DASH }, { h.cells[5], h.cells[7] }, h.cells[1])
            assert.is_truthy(plain(h.cells[6]):find("%d%%$"))                    -- the % stays
        end
        -- By date: the year over both materials; the day two days ago has Soul Dust alone and keeps its coins.
        LW.SetCompetitionGroup("date")
        local h = heads(LW.CompetitionRows())
        assert.are.same({ GREY_DASH, GREY_DASH }, { h[1].cells[5], h[1].cells[7] })
        local before
        for _, x in ipairs(h) do if x.tip[1] == ns.Util.FormatDate(day2) then before = x end end
        assert.are.equal("-" .. ns.Money(70, "column"), plain(before.cells[5]))
        assert.are.equal(ns.Money(430, "column"), plain(before.cells[7]))
        -- By material: one material each, its coins stay.
        LW.SetCompetitionGroup("material")
        for _, x in ipairs(heads(LW.CompetitionRows())) do assert.are_not.equal(GREY_DASH, x.cells[5]) end
        LW.SetCompetitionGroup(nil)
        -- A gap under 0.05%: "0.0%", never "-0.0%".
        assert.are.same({ "0.0%", "0.0%" }, { LW.GapPct(0.01), LW.GapPct(-0.01) })
        assert.are.equal("-1.0%", plain(LW.GapPct(1)))
    end)

    it("shows the Group by row on the Competition subtab", function()
        LW.ShowView("sales")
        ns.db.windows.ledger.salesTab = "competition"
        LW.Refresh()
        assert.is_true(LW.bars.compFilters:IsShown())
        assert.is_true(LW.bars.compPeriod:IsShown())
        assert.is_true(LW.bars.compPeriod.uiPicker)
        assert.is_nil(LW.bars.groupFilters)   -- (Pending has no row of its own: its + / - is in its table)
        LW.SetCompetitionGroup("date")
        assert.are.equal("date", LW.CompetitionGroup())
        ns.db.windows.ledger.salesTab = nil
        LW.Refresh()
        assert.is_false(LW.bars.compFilters:IsShown())
    end)
end)
