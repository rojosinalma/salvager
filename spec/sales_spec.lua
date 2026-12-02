-- The Ledger's Sales of 2026-11-29 (SDD 146): Waiting in the footer, "collected" in Time left, never a "?", the
-- mailbox check that closes sales whose mail was taken unseen, Group by (item | date) for the Sold table and the
-- History with the totals first, and the Competition lists without the Unknown seller.
local wow = require("spec.wow")
local helper = require("spec.helper")

local DUST, VISION = 11083, 11137

describe("Sales: the money due and the mailbox check (pure)", function()
    local L, Ledger
    before_each(function()
        Ledger = helper.load().Ledger
        L = Ledger.Init({})
    end)

    it("knows when every sale's money comes: its due time, else its booking time + MAIL_DELAY", function()
        assert.are.equal(5000, Ledger.MoneyDue({ due = 5000, t = 1000 }))
        assert.are.equal(1000 + Ledger.MAIL_DELAY, Ledger.MoneyDue({ t = 1000 }))   -- booked before 0.3.66
        assert.is_nil(Ledger.MoneyDue({}))
    end)

    it("sums the money waiting: the unpaid units' share of the net, no deposit lost", function()
        L.sales = { { id = DUST, count = 4, net = 400, unpaid = 2, t = 1 }, { id = DUST, count = 1, net = 50, unpaid = 0 },
            { id = DUST, qty = 5, count = 0, lost = "expired", net = -10, unpaid = 5 } }
        assert.are.same({ 200, 1 }, { Ledger.Waiting(L) })
    end)

    it("marks the sales whose mail is gone: due long enough, no mail of theirs, this character's or no one's", function()
        local now = 100000
        L.sales = {
            { id = DUST, count = 2, unpaid = 2, t = 1000 },                                  -- no due (old), long due
            { id = DUST, count = 2, unpaid = 2, t = now - 3600, due = now - 60, c = "Me" },  -- due a minute ago: late
            { id = VISION, count = 1, unpaid = 1, t = 2000, due = 5600, c = "Me" },          -- its mail is there
            { id = DUST, count = 1, unpaid = 1, t = 3000, due = 6600, c = "Alt" },           -- another character's
            { id = DUST, count = 3, unpaid = 3, t = 4000, due = 7600, c = "Me" },
        }
        local marked = Ledger.MarkGoneFromMail(L, { [VISION] = true }, now, "Me")
        assert.are.equal(2, #marked)
        assert.are.same({ 0, now }, { L.sales[1].unpaid, L.sales[1].goneAt })
        assert.are.same({ 0, now }, { L.sales[5].unpaid, L.sales[5].goneAt })
        assert.are.same({ 2, 1, 1 }, { L.sales[2].unpaid, L.sales[3].unpaid, L.sales[4].unpaid })
        assert.is_nil(L.sales[1].paidAt)                      -- (no take was seen: no time of it)
    end)
end)

describe("Sales in a simulated client", function()
    local env, ns
    local function load()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
        env.items[VISION] = { name = "Vision Dust", quality = 1, ilvl = 1, classID = 7 }
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.tick(ns, 0.5)
    end
    local function sale(id, count, each, t, extra)
        local s = { id = id, count = count, gross = count * each, net = math.floor(count * each * 0.95), cost = count * 100,
            untracked = 0, profit = math.floor(count * each * 0.95) - count * 100, each = each, t = t }
        for k, v in pairs(extra or {}) do s[k] = v end
        return s
    end
    before_each(load)

    it("shows a real value in every Time left: countdown, in the mail, collected, collected unseen; never a ?", function()
        local now = time()
        ns.db.ledger.sales = {
            sale(DUST, 2, 500, now - 5 * 86400, { unpaid = 2 }),                       -- before 0.3.66: no due
            sale(DUST, 3, 500, now - 600, { unpaid = 3, due = now + 3000 }),           -- on its way
            sale(DUST, 4, 500, now - 7200, { unpaid = 0, paidAt = now - 60 }),         -- collected a minute ago
            sale(VISION, 1, 900, now - 9000, { unpaid = 0, goneAt = now - 30 }),       -- its mail was gone
            sale(VISION, 5, 900, now - 4000, { unpaid = 5, due = now - 400 }),         -- due: in the mailbox
        }
        local seen = {}
        for _, r in ipairs(helper.saleRows(ns, false)) do
            assert.is_nil(r.cells[3]:find("?", 1, true), r.cells[3])
            seen[#seen + 1] = r.cells[3]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        end
        table.sort(seen)
        assert.are.same({ "50:00", "collected", "collected unseen", "in the mail", "in the mail" }, seen)
        -- History: the gone one says so.
        local gone
        for _, r in ipairs(helper.saleRows(ns, true)) do if r.itemID == VISION then gone = r end end
        assert.is_truthy(gone.cells[3]:find("collected unseen", 1, true))
        -- An open auction the game gives no seconds for: its band, in words.
        ns.db.listings = { t = now, rows = { { itemID = DUST, qty = 5, each = 500, band = 2 } }, lowest = {} }
        assert.is_truthy(ns.LedgerWindow.ListingRows()[1].cells[3]:find("2 h - 12 h", 1, true))
        ns.db.listings.rows[1].band = nil
        assert.is_truthy(ns.LedgerWindow.ListingRows()[1].cells[3]:find("no time given", 1, true))
    end)

    it("marks a sale collected when its mail is gone from the mailbox, after the mailbox has shown its mail", function()
        local now = time()
        ns.db.ledger.sales = { sale(DUST, 2, 500, now - 3 * 86400, { unpaid = 2 }),
            sale(VISION, 1, 900, now - 3 * 86400, { unpaid = 1, due = now - 2 * 86400 }) }
        -- Vision Dust's mail is still there: that one waits; Soul Dust's is gone.
        env.inbox = { { sender = "Auction House", subject = "Auction successful: Vision Dust", money = 855,
            invoice = { "seller", "Vision Dust", "Buyer", 900, 900, 45, 45, 0, 0, 0, 1 } } }
        wow.fire(ns, "MAIL_SHOW")
        wow.fire(ns, "MAIL_INBOX_UPDATE")                    -- at once: the list may not be in yet
        assert.are.equal(2, ns.db.ledger.sales[1].unpaid)
        wow.tick(ns, 3.5)                                     -- the check after the mailbox settled
        assert.are.same({ 0, now }, { ns.db.ledger.sales[1].unpaid, ns.db.ledger.sales[1].goneAt })
        assert.are.equal(1, ns.db.ledger.sales[2].unpaid)
        local said = false
        for _, m in ipairs(env.chat) do if m:find("marked collected", 1, true) then said = true end end
        assert.is_true(said)
        wow.fire(ns, "MAIL_CLOSED")
    end)

    it("says in the footer what is waiting: sold and not collected", function()
        local now = time()
        ns.db.ledger.sales = { sale(DUST, 2, 500, now - 600, { unpaid = 2, due = now + 3000 }) }
        ns.LedgerWindow.ShowView("sales")
        local short, lines = ns.LedgerWindow.Summary()
        assert.is_truthy(short:find("Net waiting|r " .. ns.Money(950), 1, true))
        assert.is_truthy(table.concat(lines, "\n"):find("Net waiting|r " .. ns.Money(950), 1, true))
        ns.LedgerWindow.ShowView("purchases")
        assert.is_nil((ns.LedgerWindow.Summary()):find("Net waiting", 1, true))
    end)

    it("groups by item (the default) or by date: year, month, day, the time of day; the totals first", function()
        local now = time()
        ns.db.ledger.sales = {
            sale(DUST, 2, 500, now - 40 * 86400, { unpaid = 0, paidAt = now - 39 * 86400 }),
            sale(VISION, 1, 900, now - 86400, { unpaid = 0, paidAt = now - 80000 }),
            sale(DUST, 3, 500, now - 3600, { unpaid = 0, paidAt = now - 3000 }),
        }
        assert.are.equal("item", ns.LedgerWindow.SalesGroup(true))
        local rows = ns.LedgerWindow.SoldRows(true)
        assert.are.same({ true, true, "under" }, { rows[1].bold, rows[1].pinned, rows[1].rule })
        assert.is_truthy(rows[1].cells[1]:find("3 sales", 1, true))
        -- By item: the materials in their order (Soul Dust before Vision Dust), closed in the History.
        assert.is_truthy(rows[2].cells[1]:find("Soul Dust", 1, true))
        assert.are.same({ true, true, false }, { rows[2].group, rows[2].item, rows[2].open })
        assert.is_truthy(rows[3].cells[1]:find("Vision Dust", 1, true))
        assert.are.equal(3, #rows)
        -- By date: the dropdown in the History's filter row.
        ns.LedgerWindow.ShowView("sales")
        ns.db.windows.ledger.salesTab = "history"
        ns.LedgerWindow.Refresh()
        assert.is_true(ns.LedgerWindow.bars.historyFilters:IsShown())
        assert.is_false(ns.LedgerWindow.bars.soldFilters:IsShown())
        ns.LedgerWindow.SetSalesGroup(true, "date")
        rows = helper.saleRows(ns, true)
        assert.are.equal(3, #rows)
        for _, r in ipairs(rows) do assert.is_truthy(r.cells[2]:find("^%d%d:%d%d$"), r.cells[2]) end   -- time of day
        local all = ns.LedgerWindow.SoldRows(true)
        local heads = {}
        for _, r in ipairs(all) do if r.group then heads[#heads + 1] = (r.cells[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end end
        local y, m, d = ns.Date("%Y", now - 3600), ns.Date("%Y-%m", now - 3600), ns.Date("%Y-%m-%d", now - 3600)
        -- Each heading only its own part of the date ("2026", "Nov", "30"), its hover the full one; each level one
        -- step right of its parent (`depth`), the sales under a day one more.
        local MON = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
        assert.are.equal(y .. "  ", heads[1]:sub(1, #y + 2))
        assert.are.equal(MON[tonumber(m:sub(6, 7))] .. "  ", heads[2]:sub(1, 5))
        assert.are.equal(tostring(tonumber(d:sub(9, 10))) .. "  ", heads[3]:sub(1, #tostring(tonumber(d:sub(9, 10))) + 2))
        local depths, tips = {}, {}
        for _, r in ipairs(all) do
            if r.group then depths[#depths + 1] = r.depth or 0 tips[#tips + 1] = r.tip[1] end
        end
        assert.are.same({ 0, 1, 2 }, { depths[1], depths[2], depths[3] })
        assert.are.same({ y, m, d }, { tips[1], tips[2], tips[3] })
        -- A heading closes and keeps its totals; its rows go.
        local month
        for _, r in ipairs(all) do if r.group and r.tip and r.tip[1] == m then month = r break end end
        month.onClick()
        local after = ns.LedgerWindow.SoldRows(true)
        local monthAfter
        for _, r in ipairs(after) do if r.group and r.tip and r.tip[1] == m then monthAfter = r break end end
        assert.is_false(monthAfter.open)
        assert.are.equal(month.cells[7], monthAfter.cells[7])
        assert.is_true(#after < #all)
        -- The Sold table: its own choice, item by default, with its own filter row.
        ns.db.windows.ledger.salesTab = nil
        ns.LedgerWindow.Refresh()
        assert.is_true(ns.LedgerWindow.bars.soldFilters:IsShown())
        assert.are.equal("item", ns.LedgerWindow.SalesGroup(false))
        ns.LedgerWindow.SetSalesGroup(true, "item")
    end)

    it("narrows the History by search, Show and Period; the groups and the totals follow", function()
        local now = time()
        ns.db.ledger.sales = {
            sale(DUST, 2, 500, now - 40 * 86400, { unpaid = 0, paidAt = now - 39 * 86400 }),
            sale(VISION, 1, 900, now - 86400 - 60, { unpaid = 0, paidAt = now - 80000 }),
            sale(DUST, 3, 500, now - 3600, { unpaid = 0, paidAt = now - 3000 }),
            { id = DUST, qty = 4, count = 0, lost = "expired", net = -20, profit = -20, t = now - 7200, paidAt = now - 7200 },
        }
        local x = ns.LedgerWindow.HistoryFilter()
        assert.are.same({ "all", "all" }, { x.kind, x.period })
        x.search = "VISION"                                   -- any case
        local rows = ns.LedgerWindow.SoldRows(true)
        assert.is_truthy(rows[1].cells[1]:find("1 sale", 1, true))
        assert.are.equal(2, #rows)
        x.search = "nothing like it"
        assert.is_truthy(ns.LedgerWindow.SoldRows(true)[1].cells[1]:find("Nothing matches", 1, true))
        x.search = nil
        x.kind = "lost"
        rows = helper.saleRows(ns, true)
        assert.are.equal(1, #rows)
        assert.is_truthy(rows[1].cells[3]:find("expired", 1, true))
        x.kind, x.period = "sold", "week"
        rows = ns.LedgerWindow.SoldRows(true)
        assert.is_truthy(rows[1].cells[1]:find("2 sales", 1, true))   -- the 40-day-old one is out of the totals
        x.period = "day"
        rows = ns.LedgerWindow.SoldRows(true)
        assert.is_truthy(rows[1].cells[1]:find("1 sale", 1, true))
        x.kind, x.period = "all", "all"
        -- The filter row: Search, Show, Period, then Group by.
        ns.LedgerWindow.ShowView("sales")
        ns.db.windows.ledger.salesTab = "history"
        ns.LedgerWindow.Refresh()
        assert.are.equal(3, #ns.LedgerWindow.bars.historyControls)
        ns.db.windows.ledger.salesTab = nil
    end)
end)

describe("Competition without the Unknown seller, the totals first", function()
    local ns
    setup(function()
        wow.install()
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        local C = ns.Competition
        local mine = { { each = 500, qty = 20 } }
        local function line(each, qty, owners)
            return { each = each, qty = qty, ownQty = 0, owners = owners, total = #owners }
        end
        C.Observe(ns.db.competition, DUST, { line(430, 50, { "Bob", "" }) }, mine, time() - 60)
    end)

    it("lists the named sellers only, in the Ledger and the Reports", function()
        local rows = ns.LedgerWindow.CompetitionRows()
        assert.are.same({ "Total", "1" }, { rows[1].cells[1], rows[1].cells[2] })
        assert.are.equal("Bob", rows[2].cells[1])
        for _, r in ipairs(rows) do assert.are_not.equal(ns.Competition.UNKNOWN, r.cells[1]) end
        ns.Reports.Show()
        ns.Reports.range = "all"
        local comp = ns.Reports.CompetitorRows()
        assert.are.same({ "Total, named sellers", true }, { comp[1].cells[1], comp[1].pinned })
        for _, r in ipairs(comp) do assert.are_not.equal(ns.Competition.UNKNOWN, r.cells[1]) end
    end)

    it("lets the Reports' Competition summary be resized by its bar, and back with a right-click", function()
        ns.Reports.Show()
        ns.Reports.tabs.materials:Click()
        ns.Reports.salesTabs.competition:Click()
        local comp = ns.Reports.comp
        assert.is_table(comp.sumBar)
        -- (The stand-in's frames have no geometry of their own: the height the layout sets is read.)
        local set
        local orig = comp.summary.SetHeight
        comp.summary.SetHeight = function(self, h) set = h return orig(self, h) end
        ns.Reports.Refresh()
        local before = set
        ns.db.windows.reports.compSumSplit = 0.1
        ns.Reports.Refresh()
        local small = set
        ns.db.windows.reports.compSumSplit = 0.4
        ns.Reports.Refresh()
        assert.is_true(set > small, set .. " > " .. small)
        ns.db.windows.reports.compSumSplit = nil
        ns.Reports.Refresh()
        assert.are.equal(before, set)
        comp.summary.SetHeight = orig
    end)
end)
