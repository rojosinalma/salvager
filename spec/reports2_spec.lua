-- The Reports of 2026-11-29, round 2 (SDD 152): the tabs (since 2026-12-02 Gold, Sales, Purchases, Breakdown with
-- the subtabs Overview and Odds); Competition a
-- subtab of Sales; Sessions a subtab of Gold; the saved tabs of before keep working; the Purchases tab as wide as
-- its tables; the Odds' Disenchants as total / without / with.
local wow = require("spec.wow")

local function load(db)
    local env = wow.install()
    _G.SalvagerDB = db
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return env, ns
end

local function texts(bar)
    local out = {}
    for _, b in ipairs(bar.items) do out[#out + 1] = b:GetText() end
    return out
end

describe("The Reports' tabs and subtabs (SDD 152)", function()
    it("are Gold, Sales, Purchases, Breakdown; Gold has Statement, Sessions, All; Sales Gear, Materials, Auctions, "
        .. "Competition; Breakdown Overview, Odds", function()
        local _, ns = load({})
        ns.Reports.Show()
        assert.are.same({ "Gold", "Sales", "Purchases", "Breakdown" }, texts(ns.Reports.bars.tabs))
        assert.are.same({ "Overview", "Odds" }, texts(ns.Reports.bars.breakdown))
        assert.are.same({ "Statement", "Sessions", "All" }, texts(ns.Reports.bars.gold))
        assert.are.same({ "Gear", "Bands" }, texts(ns.Reports.bars.gear))   -- (History before)
        -- (The user, 2026-12-01: "the subtab order: Gear, Materials, Competition. Add a subtab called Auctions before
        -- Competition".)
        assert.are.same({ "Gear", "Materials", "Auctions", "Competition" }, texts(ns.Reports.bars.sales))
        assert.is_nil(ns.Reports.tabs.competition)
        -- Competition: the Sales tab's last subtab, its three tables; Gear its first, the one table.
        ns.Reports.tabs.materials:Click()
        assert.is_true(ns.Reports.salesTabs.gear.selected)
        assert.is_true(ns.Reports.list:IsShown())
        ns.Reports.salesTabs.materials:Click()
        assert.is_true(ns.Reports.salesTabs.materials.selected)
        assert.are.equal("reports.materials", rawget(ns.Reports.list, "columnSet"))
        ns.Reports.salesTabs.competition:Click()
        assert.is_true(ns.Reports.OnCompetition())
        assert.is_false(ns.Reports.list:IsShown())
        assert.is_true(ns.Reports.comp.summary:IsShown())
        assert.are.equal("competition", ns.db.windows.reports.salesTab)     -- remembered with the window
        assert.are.equal("competition", ns.Reports.SearchKey())             -- its search of before
        -- No title rows: the summary starts with its first section.
        local first = ns.Reports.CompetitionSummaryRows()[1]
        assert.is_true(first.group)
        assert.are.equal("|cffffd100Undercuts|r", first.cells[1])
        -- The Gold view's Sessions: its own table.
        ns.Reports.tabs.gold:Click()
        ns.Reports.bars.gold.items[2]:Click()
        assert.are.equal("sessions", ns.Reports.goldTab)
        assert.are.equal("reports.sessions", rawget(ns.Reports.list, "columnSet"))
        assert.is_nil(ns.Reports.SearchKey())                                -- a time has no search
    end)

    it("keep the tabs saved before: Competition opens Sales, Competition; a saved Sessions subtab opens it", function()
        local _, ns = load({ windows = { reports = { view = "competition", goldTab = "sessions" } } })
        ns.Reports.Show()
        assert.are.same({ "materials", "competition" }, { ns.Reports.view, ns.Reports.salesTab })
        assert.are.equal("sessions", ns.Reports.goldTab)
        local _, ns2 = load({ windows = { reports = { view = "gold", goldTab = "changes" } } })
        ns2.Reports.Show()
        assert.are.equal("changes", ns2.Reports.goldTab)                     -- "All", its key of before
        -- A call with the old key still finds it.
        ns2.Reports.ShowView("competition")
        assert.are.same({ "materials", "competition" }, { ns2.Reports.view, ns2.Reports.salesTab })
    end)

    it("put the Purchases filters on a second filter row, so the window is as wide as its tables", function()
        local _, ns = load({})
        ns.Reports.Show()
        ns.Reports.ShowView("gear")
        local bars = ns.Reports.bars
        assert.is_true(bars.gearFilters:IsShown())
        assert.is_true(bars.gearFilters.top > bars.filters.top)
        -- The filters row 1: Search and Period only; row 2: Gear, Quality, Bands, Salvager.
        assert.is_true(bars.filters.used < bars.gearFilters.used)
        ns.Reports.ShowView("accuracy")
        assert.is_false(bars.gearFilters:IsShown())
    end)
end)

describe("The Breakdown tab (Accuracy, then Bands Breakdown; the user, 2026-12-02)", function()
    it("holds Overview (\"accuracy\") and Odds (\"odds\", the Disenchant Odds tab before); saved views open them",
        function()
        local _, ns = load({ windows = { reports = { view = "accuracy" } } })
        ns.Reports.Show()
        assert.are.equal("accuracy", ns.Reports.view)
        assert.are.equal("Breakdown", ns.Reports.tabs.accuracy:GetText())
        assert.is_true(ns.Reports.tabs.accuracy.selected)
        assert.is_true(ns.Reports.breakdownTabs.accuracy.selected)
        assert.is_true(ns.Reports.list:IsShown())
        assert.is_nil(ns.Reports.tabs.odds)                                  -- no tab of its own
        -- The Odds subtab: the odds' cards and filters, under the Breakdown's subtabs.
        ns.Reports.breakdownTabs.odds:Click()
        assert.are.equal("odds", ns.Reports.view)
        assert.is_true(ns.Reports.tabs.accuracy.selected)
        assert.is_true(ns.Reports.breakdownTabs.odds.selected)
        assert.is_true(ns.Reports.oddsView.stack:IsShown())
        assert.is_false(ns.Reports.list:IsShown())
        assert.is_true(ns.Reports.oddsView.bar.top > ns.Reports.bars.breakdown.top)
        -- Away and back by the tab: the subtab of the last time.
        ns.Reports.tabs.gold:Click()
        ns.Reports.tabs.accuracy:Click()
        assert.are.equal("odds", ns.Reports.view)
        assert.are.equal("odds", ns.db.windows.reports.breakdownTab)
        -- A view saved as "odds" (the Disenchant Odds tab before) opens the Breakdown on Odds.
        local _, ns2 = load({ windows = { reports = { view = "odds" } } })
        ns2.Reports.Show()
        assert.are.equal("odds", ns2.Reports.view)
        assert.is_true(ns2.Reports.tabs.accuracy.selected and ns2.Reports.breakdownTabs.odds.selected)
    end)

    it("pops each subtab out on its own, with the names and places of before", function()
        local env, ns = load({})
        ns.Reports.Show()
        ns.Reports.ShowView("accuracy")
        ns.Reports.pops.buttons.main:Click()
        local pop = _G.SalvagerReportsAccuracyPopOut
        assert.are.equal(pop, ns.Reports.pops.frames.accuracy)
        assert.are.equal("Salvager Reports – Breakdown Overview", pop.titleText:GetText())
        -- The window shows the other subtab meanwhile; the popped one dims, the tab stays lit.
        assert.are.equal("odds", ns.Reports.view)
        assert.is_true(rawget(ns.Reports.breakdownTabs.accuracy, "poppedOut"))
        assert.is_nil(rawget(ns.Reports.tabs.accuracy, "poppedOut"))
        -- The Odds too: its window of before (key and frame); now the Breakdown tab dims.
        ns.Reports.pops.buttons.main:Click()
        assert.is_true(ns.Odds.PoppedOut())
        assert.are.equal("odds", ns.Reports.pops.Host("odds").key)
        assert.are.equal(_G.SalvagerOddsFrame, ns.Reports.pops.frames.odds)
        assert.are.equal("Salvager Reports – Breakdown Odds", _G.SalvagerOddsFrame.titleText:GetText())
        assert.is_true(rawget(ns.Reports.tabs.accuracy, "poppedOut"))
        -- A click on the dimmed Breakdown tab puts the subtab of the last time back (Overview, picked last).
        ns.Reports.tabs.accuracy:Click()
        assert.is_false(ns.Reports.pops.IsOut("accuracy"))
        assert.are.equal("accuracy", ns.Reports.view)
        ns.Reports.pops.PutBack("odds")
        assert.are.equal("odds", ns.Reports.view)
        -- The slash help names it, in the tabs' order.
        env.chat = {}
        _G.SlashCmdList.SALVAGER("help")
        local line
        for _, m in ipairs(env.chat) do if m:find("/salv reports", 1, true) then line = m end end
        assert.is_truthy(line and line:find("gold; sales and competition; purchases by band and piece by piece; "
            .. "breakdown: overview and odds", 1, true), tostring(line))
    end)

    it("leaves no old tab name in a user-facing text", function()
        for _, file in ipairs({ "Backup", "Core", "MiniPanel", "UI", "ReportsWindow", "OddsWindow" }) do
            local fh = assert(io.open("Salvager/" .. file .. ".lua"))
            for line in fh:lines() do
                local code = line:gsub("^%s*%-%-.*", "")
                for text in code:gmatch('"([^"]*)"') do
                    assert.is_nil(text:find("Bands Breakdown", 1, true), file .. ": " .. text)
                    -- ("Disenchant Odds" only as the band window's name, "Salvager Disenchant Odds".)
                    assert.is_nil(text:gsub("Salvager Disenchant Odds", ""):find("Disenchant Odds", 1, true),
                        file .. ": " .. text)
                end
            end
            fh:close()
        end
    end)
end)

describe("The Odds' Disenchants (SDD 152)", function()
    it("shows total / without / with the Salvager, the last in the Salvager's colour", function()
        local _, ns = load({})
        local t = ns.Odds.DisenchantsText(112, 759)
        assert.is_truthy(t:find("|cffffffff871|r", 1, true))
        assert.is_truthy(t:find("/|r|cffffffff112|r", 1, true))
        assert.is_truthy(t:find(ns.SALVAGER_COLOR .. "759|r", 1, true))
        assert.is_truthy(table.concat(ns.Odds.HELP.disenchants, " "):find("total / without / with", 1, true))
    end)
end)

describe("The Reports' Gold > Sessions (values audit 11)", function()
    it("shows each session's sums as its statement does: from the records, no sum kept from before", function()
        local DUST = 11083
        local env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "PLAYER_ENTERING_WORLD", true, false)
        wow.tick(ns, 5)
        local char, now = ns.Gold.Char(true), time()
        -- A closed session saved by an older version with its sum then: a trading profit of 1s 00c, gone stale.
        local s = { c = char, start = now - 7200, last = now - 3600, stop = now - 3600, sum = { trading = 100, total = 100 } }
        table.insert(ns.db.sessions.list, s)
        table.insert(ns.db.ledger.sales, { id = DUST, count = 1, gross = 500, net = 475, cost = 100, untracked = 0,
            profit = 375, each = 500, t = now - 5000, unpaid = 0, paidAt = now - 4900 })
        ns.Statement.Init(ns.db.sessions)                                  -- (as at load)
        assert.is_nil(s.sum)                                               -- the old saved sum is dropped
        ns.Reports.range = "all"
        ns.GroupAll(ns.GroupState("reports.sessions.date"), "open")       -- (the days start closed)
        local rows = ns.Reports.SessionRows()
        local st = ns.Gold.Statement(s.start, s.stop)
        assert.are.equal(375, st.trading)
        local row
        for _, r in ipairs(rows) do if r.sort and r.sort[1] == s.start then row = r end end
        assert.are.same({ st.trading, st.total }, { row.sort[2], row.sort[3] })
    end)
end)

describe("The Reports' Gold > Sessions grouped by date (the user, 2026-12-02)", function()
    local DUST, DAY = 11083, 86400
    local ns, char, now
    before_each(function()
        local env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "PLAYER_ENTERING_WORLD", true, false)
        wow.tick(ns, 5)
        char, now = ns.Gold.Char(true), time()
        -- Four closed sessions: two on one day, one two days before, one 40 days before (another month), each with a
        -- sale of its own.
        for i, ago in ipairs({ 3 * DAY, 3 * DAY + 7200, 5 * DAY, 40 * DAY }) do
            local start = ns.Util.DayStart(ns.Util.FormatDate(now - ago)) + 3600 * (i + 1)
            table.insert(ns.db.sessions.list, 1, { c = char, start = start, last = start + 1800, stop = start + 1800 })
            table.insert(ns.db.ledger.sales, { id = DUST, count = 1, gross = 500, net = 100 * i, cost = 10 * i,
                untracked = 0, profit = 90 * i, each = 500, t = start + 60, unpaid = 0, paidAt = start + 120 })
        end
        table.sort(ns.db.sessions.list, function(a, b) return a.start < b.start end)
        ns.Reports.range = "all"
    end)
    local function money(cell) return (ns.Util.SortValue(cell)) end

    it("heads each year, month and day with the sums of its sessions; the totals row sums them all", function()
        ns.GroupAll(ns.GroupState("reports.sessions.date"), "open")
        local rows = ns.Reports.SessionRows()
        assert.are.equal("Total", rows[1].cells[1])
        local all = ns.Statement.Sessions(ns.db.sessions, char)
        local t, x = 0, 0
        for _, s in ipairs(all) do
            local st = ns.Gold.Statement(s.start, s.stop)
            t, x = t + st.trading, x + st.total
        end
        assert.are.same({ t, x }, { money(rows[1].cells[2]), money(rows[1].cells[3]) })
        -- Each heading: the sum of the session rows under it (deeper rows, until the next heading of its level or
        -- higher); a session row: its own statement's (values audit 11).
        local heads, sessionsSeen = 0, 0
        for i = 2, #rows do
            local r = rows[i]
            if r.group then
                heads = heads + 1
                local level = (r.depth or 0)
                local a, b = 0, 0
                for j = i + 1, #rows do
                    local k = rows[j]
                    if k.group and (k.depth or 0) <= level then break end
                    if k.showsView then a, b = a + k.sort[2], b + k.sort[3] end
                end
                assert.are.same({ a, b }, { money(r.cells[2]), money(r.cells[3]) }, r.cells[1])
            elseif r.showsView then
                sessionsSeen = sessionsSeen + 1
                local st = ns.Gold.Statement(r.sort[1], r.sort[1] + 1800)
                assert.are.same({ st.trading, st.total }, { r.sort[2], r.sort[3] })
                assert.are.same({ st.trading, st.total }, { money(r.cells[2]), money(r.cells[3]) })
                assert.are.equal(3, r.depth)                                -- one step right of its day
            end
        end
        assert.are.equal(#all, sessionsSeen)
        assert.is_true(heads >= 3 + 2)                                      -- a year, two months or more, three days
    end)

    it("opens and closes the headings, remembered; the days start closed; a session row still opens its statement",
        function()
        local rows = ns.Reports.SessionRows()
        local days, shown = 0, 0
        for _, r in ipairs(rows) do
            if r.group and r.depth == 2 then days = days + 1 assert.is_false(r.open) end
            if r.showsView then shown = shown + 1 end
        end
        assert.are.equal(4, days)                                           -- (today's: the session on now)
        assert.are.equal(0, shown)                                          -- closed days keep their sums only
        -- Open the second newest day: its sessions show; the state is in the saved group state.
        local list = {}
        for _, r in ipairs(rows) do if r.group and r.depth == 2 then list[#list + 1] = r end end
        list[2].onClick()
        rows = ns.Reports.SessionRows()
        shown = 0
        for _, r in ipairs(rows) do if r.showsView then shown = shown + 1 end end
        assert.are.equal(2, shown)                                          -- the day with two sessions
        assert.is_truthy(next(ns.db.groups["reports.sessions.date"]))
        -- Close the year: nothing under it.
        rows[2].onClick()
        rows = ns.Reports.SessionRows()
        assert.are.equal(2, #rows)
        assert.is_false(rows[2].open)
        rows[2].onClick()
        rows = ns.Reports.SessionRows()
        local s
        for _, r in ipairs(rows) do if r.showsView then s = r break end end
        s.onClick()
        assert.are.equal("statement", ns.Reports.goldTab)
        assert.is_truthy(tostring(ns.Reports.range):match("^s:%d+$"))
    end)
end)
