-- The Reports of 2026-11-29, round 2 (SDD 152): the tabs Gold, Purchases, Sales, Accuracy, Odds; Competition a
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
    it("are Gold, Purchases, Sales, Accuracy, Odds; Gold has Statement, Sessions, All; Sales Materials, Competition", function()
        local _, ns = load({})
        ns.Reports.Show()
        assert.are.same({ "Gold", "Purchases", "Sales", "Accuracy", "Odds" }, texts(ns.Reports.bars.tabs))
        assert.are.same({ "Statement", "Sessions", "All" }, texts(ns.Reports.bars.gold))
        assert.are.same({ "Bands", "History" }, texts(ns.Reports.bars.gear))
        assert.are.same({ "Materials", "Competition" }, texts(ns.Reports.bars.sales))
        assert.is_nil(ns.Reports.tabs.competition)
        -- Competition: the Sales tab's second subtab, its three tables; Materials its first, the one table.
        ns.Reports.tabs.materials:Click()
        assert.is_true(ns.Reports.salesTabs.materials.selected)
        assert.is_true(ns.Reports.list:IsShown())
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
