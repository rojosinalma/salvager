-- The camp planner (item 9 of 2026-11-28, SDD 135): Camp.lua (pure) and the Reports' Camp tab (CampView.lua).
local wow = require("spec.wow")
local helper = require("spec.helper")

describe("The camp plan (Camp, pure)", function()
    local Camp
    setup(function()
        local ns = helper.load()
        assert(loadfile("Salvager/Camp.lua"))("Salvager", ns)
        Camp = ns.Camp
    end)

    local function offer(q, band, buyout, profit) return { quality = q, classID = 4, band = band, buyout = buyout, profit = profit } end
    local OFFERS = { offer(2, 30, 1000, 300), offer(2, 30, 1100, 200), offer(2, 35, 2000, 900), offer(2, 35, 2500, 100),
        offer(3, 30, 5000, -50) }

    it("takes the best Avg profit first, one bag slot a piece, and orders the bands by Avg profit per bag slot", function()
        local p = Camp.Plan({ offers = OFFERS, free = 3, gold = 1e6, salvagers = 1, pace = 4 })
        assert.are.equal(3, p.total.take)
        assert.are.equal("slots", p.limit)
        -- 35: 900 and 100 (avg 500); 30: 300 and 200 (avg 250); Rare 30 makes a loss: on offer, never taken.
        assert.are.same({ 35, 30, 30 }, { p.bands[1].band, p.bands[2].band, p.bands[3].band })
        assert.are.same({ 500, 250, -50 }, { p.bands[1].avg, p.bands[2].avg, p.bands[3].avg })
        assert.are.same({ 1, 2, 0 }, { p.bands[1].take, p.bands[2].take, p.bands[3].take })
        assert.are.same({ 2000, 2100 }, { p.bands[1].gold, p.bands[2].gold })
        assert.are.equal(1400, p.total.profit)
        assert.are.equal(5, p.total.offered)
        assert.are.equal(1e6 - 4100, p.goldLeft)
    end)

    it("says what limits the camp: Salvagers, slots after the mail, time, gold, the listings", function()
        assert.are.equal("salvagers", Camp.Plan({ offers = OFFERS, free = 50, gold = 1e6, salvagers = 0 }).limit)
        local mail = Camp.Plan({ offers = OFFERS, free = 4, mail = 3, gold = 1e6, salvagers = 1, pace = 4 })
        assert.are.same({ 1, 1, "slots", 4 }, { mail.slots, mail.total.take, mail.limit, mail.pieces })
        -- 15 minutes at 300 s a disenchant: 3 pieces, 2 of them in the bags already.
        local time = Camp.Plan({ offers = OFFERS, free = 50, held = 2, gold = 1e6, salvagers = 2, pace = 300 })
        assert.are.same({ 3, 1, 1, "time" }, { time.capacity, time.time, time.total.take, time.limit })
        -- 2500 copper: the 900 (2000) fits; the 300 (1000) does not; nor the rest but the cheapest left.
        local gold = Camp.Plan({ offers = OFFERS, free = 50, gold = 2500, salvagers = 1, pace = 4 })
        assert.are.same({ 1, "gold", 3 }, { gold.total.take, gold.limit, gold.short })
        local all = Camp.Plan({ offers = OFFERS, free = 50, gold = 1e6, salvagers = 1, pace = 4 })
        assert.are.same({ 4, "listings" }, { all.total.take, all.limit })
        local none = Camp.Plan({ offers = {}, free = 50, gold = 1e6, salvagers = 1, pace = 4 })
        assert.are.same({ 0, "listings", nil }, { #none.bands, none.limit, none.total.avg })
    end)

    it("learns the pace from your disenchants with the Salvager, else the first camp's", function()
        local list = {}
        for i = 1, 12 do list[#list + 1] = { t = 1000 + i * 5, salvager = true } end
        list[#list + 1] = { t = 5000, salvager = true }                  -- a new sitting: no gap
        list[#list + 1] = { t = 5003 }                                   -- without the Salvager: no gap
        local pace, n = Camp.Pace(list)
        assert.are.same({ 5, 11 }, { pace, n })
        local first, none = Camp.Pace({ { t = 1, salvager = true }, { t = 5, salvager = true } })
        assert.are.same({ 150 / 36, 0 }, { first, none })
    end)
end)

describe("The Reports' Camp tab", function()
    local env, ns
    setup(function()
        env = wow.install()
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        env.money = 50000
    end)

    it("is the sixth tab, with no filter row; an empty table says why", function()
        ns.Reports.ShowView("camp")
        assert.are.equal("camp", ns.Reports.view)
        assert.is_false(ns.Reports.bars.filters:IsShown())
        assert.is_true(ns.Reports.camp.bands:IsShown())
        local n = 0
        for _ in pairs(ns.Reports.tabs) do n = n + 1 end
        assert.are.equal(6, n)
        local rows = ns.CampView.BandRows()
        assert.are.equal(1, #rows)
        assert.is_true(rows[1].span)
        assert.is_truthy(rows[1].cells[1]:find("Run a gear scan", 1, true))
        local summary = ns.CampView.SummaryRows()
        local text = {}
        for _, r in ipairs(summary) do text[#text + 1] = r.cells[1] .. "=" .. r.cells[2] end
        text = table.concat(text, "\n")
        assert.is_truthy(text:find("Arcane Salvagers in your bags=|cffff80000|r", 1, true))
        assert.is_truthy(text:find("Gold at hand=", 1, true))
        assert.is_truthy(text:find("What limits the camp=|cffff8000Arcane Salvagers|r", 1, true))
    end)

    it("plans the deals on offer by band, the best Avg profit per bag slot first, with the camp's totals", function()
        env.bags[279985] = 2                                               -- (Data.SALVAGER_ITEM)
        local deals = ns.Scanner.deals
        local function deal(ilvl, buyout, profit)
            deals[#deals + 1] = { quality = 2, classID = 4, ilvl = ilvl, buyout = buyout, profit = profit }
        end
        deal(28, 1000, 300) deal(28, 1100, 200) deal(33, 2000, 900)
        deals[#deals + 1] = { quality = 2, classID = 4, ilvl = 33, buyout = 900, profit = 950, pending = true }   -- being bought
        local rows = ns.CampView.BandRows()
        assert.are.equal(3, #rows)
        assert.is_truthy(rows[1].cells[1]:find("Armor 31-35", 1, true))
        assert.are.same({ "1", "1" }, { rows[1].cells[2], rows[1].cells[4] })
        assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(900) .. "|r", rows[1].cells[3])
        assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(250) .. "|r", rows[2].cells[3])
        local total = rows[3]
        assert.are.same({ true, "total", "Next camp", "3" }, { total.bold, total.rule, total.cells[1], total.cells[2] })
        for i, c in ipairs(ns.CampView.COLUMNS.bands) do
            if i > 1 then assert.is_table(c.help, c[1]) end
            if c[1]:find("profit", 1, true) then assert.is_truthy(c[1]:find("^Avg"), c[1]) end   -- every average says so
        end
        ns.Reports.Refresh()
        assert.are.equal(3, ns.Reports.camp.bands.count or #rows)
        for _, m in ipairs(env.chat) do assert.is_nil(m:find("error", 1, true), m) end
        for i = #deals, 1, -1 do deals[i] = nil end
    end)
end)

describe("The Camp tab's Next camp total (the picture of 2026-11-28)", function()
    local env, ns
    setup(function()
        env = wow.install()
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    local EPIC, UNCOMMON = 287400, 407   -- 28g 74s and 4s 07c of Avg profit a piece (the sim showed "28 74", "4 07")

    local function offers()
        local deals = ns.Scanner.deals
        for i = #deals, 1, -1 do deals[i] = nil end
        for _ = 1, 2 do deals[#deals + 1] = { quality = 4, classID = 4, ilvl = 65, buyout = 500000, profit = EPIC } end
        for _ = 1, 4 do deals[#deals + 1] = { quality = 2, classID = 4, ilvl = 28, buyout = 1000, profit = UNCOMMON } end
    end

    it("is the average over every piece on offer, and says so, also when the camp takes none", function()
        offers()
        env.money, env.bags[279985] = 0, nil                                 -- no gold, no Salvager: takes none
        local rows = ns.CampView.BandRows()
        assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(EPIC) .. "|r", rows[1].cells[3])
        assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(UNCOMMON) .. "|r", rows[2].cells[3])
        local total = rows[3]
        local avg = math.floor((2 * EPIC + 4 * UNCOMMON) / 6 + 0.5)          -- 9g 60s 71c: "9 61" in the sim
        assert.are.equal(96071, avg)
        assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(avg) .. "|r", total.cells[3])
        assert.are.same({ "0", ns.MoneyColumn(0), ns.MoneyColumn(0) }, { total.cells[4], total.cells[5], total.cells[6] })
        assert.is_truthy(total.tip[2]:find("average over all 6 pieces on offer", 1, true))
        assert.is_truthy(total.tip[3]:find("the 0 pieces the camp takes", 1, true))
        assert.is_truthy(ns.CampView.COLUMNS.bands[3].help[4]:find("average over every piece on offer", 1, true))
    end)

    it("keeps that average with pieces bought, and sums the Avg profit of the pieces taken", function()
        offers()
        env.money, env.bags[279985] = 2000000, 1
        env.bagFree = { [0] = 3 }
        env.bagSize = { [0] = 16 }
        local rows = ns.CampView.BandRows()
        local total = rows[3]
        assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(96071) .. "|r", total.cells[3])
        assert.are.equal("3", total.cells[4])                                -- 3 free slots: both Epic, one Uncommon
        assert.are.same({ "2", "1" }, { rows[1].cells[4], rows[2].cells[4] })
        assert.are.equal(ns.MoneyColumn(1001000), total.cells[5])
        assert.are.equal("|cff40ff40+" .. ns.MoneyColumn(2 * EPIC + UNCOMMON) .. "|r", total.cells[6])
        assert.is_truthy(total.tip[3]:find("the 3 pieces the camp takes", 1, true))
        for i = #ns.Scanner.deals, 1, -1 do ns.Scanner.deals[i] = nil end
    end)
end)
