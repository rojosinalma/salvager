-- The Tracker window (SDD 150): the gold on its way in the mail, collapsed and expanded, its countdowns, the mail
-- arriving and taken; the mini panel's Tracker and Auctions buttons (Auctions: the Ledger's Open and sold).
local wow = require("spec.wow")
local check = require("spec.layoutcheck")

local DUST, VISION = 11083, 11137

local function plain(text) return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("Tracker window", function()
    local env, ns
    before_each(function()
        env = wow.install({ layout = true })
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
        env.items[VISION] = { name = "Vision Dust", quality = 1, ilvl = 1, classID = 7 }
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.tick(ns, 0.5)
    end)
    -- A sale seen on the auction house: booked at once (its money comes by mail at `due`).
    local function sold(id, count, each, due)
        local rec = ns.Ledger.SaleSeen(ns.db.ledger, id, count, each, 0.05, time() - 60)
        rec.due = due
        ns.Fire("SALVAGER_LEDGER")
        return rec
    end
    local function summary()
        local out = {}
        local l = ns.Tracker.summary
        for i = 1, l.count do
            local r = l.rows[i]
            if r and r:IsShown() then out[#out + 1] = plain(r.cells[1]:GetText()) .. " = " .. plain(r.cells[2]:GetText()) end
        end
        return out
    end
    local function amountTitle() return plain(ns.Tracker.summary.headers[2]:GetText()) end

    it("says no gold is on its way while nothing waits, and shows no table", function()
        ns.MiniPanel.buttons.Tracker:Click()
        local f = _G.SalvagerTrackerFrame
        assert.is_true(f:IsShown())
        assert.are.equal("Salvager Tracker", plain(f.titleText:GetText()):gsub(" %d.*$", ""))
        assert.are.equal("panel", rawget(f, "owner"))
        assert.is_true(ns.db.windows.tracker.open)
        local rows = ns.Tracker.SummaryRows(ns.Tracker.Data(), time())
        assert.are.equal(1, #rows)
        assert.is_truthy(rows[1].cells[1]:find("No gold is on its way", 1, true))
        assert.is_false(ns.Tracker.list:IsShown())
        ns.MiniPanel.buttons.Tracker:Click()
        assert.is_false(f:IsShown())
        assert.is_false(ns.db.windows.tracker.open)
    end)

    it("collapsed: the gold to collect (the Ledger's Waiting), the next and the last arrival; they count down", function()
        local now = time()
        sold(DUST, 4, 500, now + 600)      -- 4 x 5s: 19s net
        sold(VISION, 2, 900, now + 1800)   -- 2 x 9s: 17s 10c net
        ns.Tracker.Show()
        local waiting = ns.Ledger.Waiting(ns.db.ledger)
        assert.are.equal(1900 + 1710, waiting)
        assert.are.equal(ns.Money(waiting), amountTitle())
        assert.are.same({ "Next arrives in = 10:00", "Last arrives in = 30:00" }, summary())
        assert.is_false(ns.Tracker.IsOpen())                       -- closed at first: the title band alone
        assert.is_false(ns.Tracker.list.titleOpen)
        assert.are.equal(0, ns.Tracker.list.count)
        -- A second later the countdowns moved (their cells only).
        env.clock = env.clock + 5
        wow.tick(ns, 1.1)
        assert.are.same({ "Next arrives in = 9:55", "Last arrives in = 29:55" }, summary())
        -- The first money arrives: "in the mail" counts as ready to take.
        env.clock = now + 601
        wow.tick(ns, 1.1)
        assert.are.same({ "In the mail now = " .. ns.Money(1900), "Arrives in = 19:59" }, summary())
    end)

    it("expanded: the totals first, a heading per material with its units, gold and last arrival, its sales", function()
        local now = time()
        sold(VISION, 2, 900, now + 1800)
        sold(DUST, 4, 500, now - 30)        -- due: in the mail
        sold(DUST, 1, 500, now + 300)
        ns.Tracker.Show()
        ns.Tracker.list.titleToggle:Click()
        assert.is_true(ns.Tracker.IsOpen())
        assert.is_true(ns.db.groups["tracker.window"].open)        -- remembered
        local rows = ns.Tracker.Rows(ns.Tracker.Data(now), now)
        assert.are.same({ true, true, "under" }, { rows[1].bold, rows[1].pinned, rows[1].rule })
        assert.are.equal("Total  3 sales", plain(rows[1].cells[1]))
        assert.are.same({ "7", ns.Money(ns.Ledger.Waiting(ns.db.ledger)), "30:00" },
            { rows[1].cells[2], rows[1].cells[3], plain(rows[1].cells[4]) })
        -- Soul Dust before Vision Dust (the materials' order); its sales, the money in the mail first.
        assert.are.equal("Soul Dust  2 sales", plain(rows[2].cells[1]))
        assert.are.same({ true, true }, { rows[2].group, rows[2].open })
        assert.are.same({ "5", ns.Money(1900 + 475), "5:00" }, { rows[2].cells[2], rows[2].cells[3], plain(rows[2].cells[4]) })
        assert.are.same({ "4", ns.Money(1900), "in the mail" }, { rows[3].cells[2], rows[3].cells[3], rows[3].cells[4] })
        assert.are.equal(22, rows[3].indent)
        assert.is_truthy(rows[3].cells[1]:find("^%d%d%d%d%-%d%d%-%d%d"))
        assert.are.same({ "1", "5:00" }, { rows[4].cells[2], plain(rows[4].cells[4]) })
        assert.are.equal("Vision Dust  1 sale", plain(rows[5].cells[1]))
        assert.are.equal(6, #rows)
        -- The window's own list shows them; a heading closes, keeps its totals, and is remembered.
        assert.are.equal(6, ns.Tracker.list.count)
        rows[2].onClick()
        assert.is_true(ns.db.groups.tracker["i" .. DUST])
        local after = ns.Tracker.Rows(ns.Tracker.Data(now), now)
        assert.are.equal(4, #after)
        assert.are.same({ false, rows[2].cells[3] }, { after[2].open, after[2].cells[3] })
        -- Closed again: the title band alone, and the window is shorter.
        local tall = _G.SalvagerTrackerFrame:GetHeight()
        ns.Tracker.list.titleToggle:Click()
        assert.is_false(ns.Tracker.IsOpen())
        assert.is_true(_G.SalvagerTrackerFrame:GetHeight() < tall)
    end)

    it("follows the mail: a taken mail leaves the window, the last one empties it", function()
        local now = time()
        sold(DUST, 2, 500, now - 10)
        ns.Tracker.Show()
        ns.Tracker.SetOpen(true)
        assert.are.same({ "In the mail now = " .. ns.Money(950) }, summary())
        -- The "Auction successful" mail is taken: the sale is paid, nothing waits.
        ns.Ledger.SalePaid(ns.db.ledger, DUST, 2, 1000, 50, now)
        ns.Fire("SALVAGER_LEDGER")
        assert.are.equal("", amountTitle())
        assert.is_truthy(summary()[1]:find("No gold is on its way", 1, true))
        assert.is_false(ns.Tracker.list:IsShown())
    end)

    it("stays open across a reload when it was open", function()
        ns.Tracker.Show()
        local saved = ns.db
        _G.SalvagerDB = saved
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.tick(ns, 0.5)
        assert.is_falsy(_G.SalvagerTrackerFrame and ns.Tracker.Frame() and ns.Tracker.Frame():IsShown())
        ns.UI.RestoreWindows()
        assert.is_true(ns.Tracker.Frame():IsShown())
    end)

    it("Auctions: the Ledger on Open and sold; switches from another view; a second click closes it", function()
        local b = ns.MiniPanel.buttons.Auctions
        local L = ns.LedgerWindow
        b:Click()
        local f = _G.SalvagerLedgerFrame
        assert.is_true(f:IsShown())
        assert.are.equal("sales", L.view)
        assert.is_true(L.salesTabs.open.selected)
        assert.are.equal("panel", rawget(f, "owner"))
        b:Click()
        assert.is_false(f:IsShown())
        -- On another view (Purchases, or Sales' History): a click switches to Open and sold.
        L.ShowView("purchases")
        b:Click()
        assert.is_true(f:IsShown())
        assert.are.same({ "sales", true }, { L.view, L.salesTabs.open.selected })
        L.salesTabs.history:Click()
        assert.is_true(L.salesTabs.history.selected)
        b:Click()
        assert.is_true(f:IsShown())
        assert.is_true(L.salesTabs.open.selected)
        b:Click()
        assert.is_false(f:IsShown())
    end)

    it("Auctions: the Sales pop-out on Open and sold while that tab is popped out", function()
        local b = ns.MiniPanel.buttons.Auctions
        local L = ns.LedgerWindow
        L.Show()
        ns.db.windows.ledger.salesTab = "history"
        L.pops.PopOut("sales")
        local pop = _G.SalvagerLedgerSalesPopOut
        assert.is_true(pop:IsShown())
        b:Click()
        assert.is_true(pop:IsShown())
        assert.are.equal("open", ns.db.windows.ledger.salesTab)
        assert.is_true(L.pops.IsOut("sales"))
        b:Click()                                                    -- it shows Open and sold: closed (put back)
        assert.is_false(pop:IsShown())
        assert.is_false(L.pops.IsOut("sales"))
    end)

    it("has the Auctions and Tracker row above Disenchant, the other rows as they were", function()
        ns.MiniPanel.Show()
        local b = ns.MiniPanel.buttons
        local function top(n) return b[n]:GetTop() end
        local function left(n) return b[n]:GetLeft() end
        assert.is_true(math.abs(top("Auctions") - top("Tracker")) < 0.5)
        assert.is_true(left("Tracker") > left("Auctions"))
        assert.is_true(math.abs(left("Auctions") - left("Ledger")) < 0.5)
        assert.is_true(math.abs(left("Tracker") - left("Options")) < 0.5)
        assert.is_true(top("Auctions") < top("Ledger"))
        assert.is_true(top("Disenchant") < top("Auctions"))
        local bars = ns.MiniPanel.bars
        assert.are.equal(6, #bars)
    end)

    it("fits its content closed and open: no cut text, normal gaps, no wider than it needs", function()
        for _, m in ipairs(ns.Data.MATERIALS) do env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 } end
        local now = time()
        for i = 1, 5 do sold(ns.Data.MATERIALS[i * 4].id, i, 1234 * i, now + (i - 2) * 900) end
        ns.Tracker.Show()
        local win = _G.SalvagerTrackerFrame
        local found = {}
        for _, open in ipairs({ false, true }) do
            ns.Tracker.SetOpen(open)
            local where = "tracker " .. (open and "open" or "closed")
            check.problems(win, where, found, true, ns)
            local m = check.measure(win, ns)
            for _, b in ipairs((check.badGaps(m))) do found[#found + 1] = where .. ": gap " .. b end
            if m.slack > check.SLACK then found[#found + 1] = where .. string.format(": %.0f px too wide", m.slack) end
        end
        for _, line in ipairs(ns.db.log) do
            local text = ns.LogText(line)
            if text:find("layout: ", 1, true) then found[#found + 1] = text end
        end
        assert.are.equal("", table.concat(found, "\n"))
    end)
end)
