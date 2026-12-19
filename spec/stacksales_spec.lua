local wow = require("spec.wow")

local DUST = 11083

local function load(db, backups)
    local env = wow.install()
    _G.SalvagerDB, _G.SalvagerBackup = db, backups
    env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    ns.db.prices[DUST] = { p = 500, t = time() }
    ns.History.Add(ns.db.history, DUST, time(), 500, 500, 20)
    return env, ns, ns.db.ledger
end

local function auction(id, status, qty, amount)
    return { auctionID = id, itemKey = { itemID = DUST }, status = status, quantity = qty,
        timeLeftSeconds = 3000, buyoutAmount = amount }
end

describe("Sold commodity prices on Forever", function()
    it("books the total once for a stack posted outside Salvager and matches the invoice", function()
        local env, ns, ledger = load()
        ns.Ledger.AddStock(ledger, DUST, 4, 1200)
        env.ah.owned = { auction(1, 1, 4, 2000), auction(2, 0, 10, 500) }
        wow.fire(ns, "OWNED_AUCTIONS_UPDATED")
        wow.fire(ns, "OWNED_AUCTIONS_UPDATED")
        assert.are.equal(1, #ledger.sales)
        local s = ledger.sales[1]
        assert.are.same({ 500, 2000, 100, 1900, 700 }, { s.each, s.gross, s.cut, s.net, s.profit })
        assert.are.equal(500, ns.db.listings.rows[2].each)
        assert.are.equal(1, ns.OwnSellRatio(DUST))
        assert.are.equal(1, ns.SellRatio(DUST).ratio)

        env.inbox[1] = { sender = "Auction House", subject = "Auction successful: Soul Dust (4)", money = 1900,
            invoice = { "seller", "Soul Dust", "Buyer", 2000, 2000, 0, 100, 0, 0, 0, 4 } }
        TakeInboxMoney(1)
        table.remove(env.inbox, 1)
        wow.fire(ns, "MAIL_INBOX_UPDATE")
        assert.are.same({ 1, 0, 700 }, { #ledger.sales, s.unpaid, s.profit })
        assert.is_number(s.paidAt)
    end)

    it("uses each sold portion's quantity and matches a combined payment", function()
        local env, ns, ledger = load()
        env.ah.owned = { auction(1, 1, 2, 1000), auction(1, 1, 3, 1500), auction(1, 0, 5, 500) }
        wow.fire(ns, "OWNED_AUCTIONS_UPDATED")
        assert.are.equal(2, #ledger.sales)
        for _, r in ipairs(ns.db.listings.rows) do assert.are.equal(500, r.each) end
        local extra, matched = ns.Ledger.SalePaid(ledger, DUST, 5, 2500, 125, time())
        assert.is_nil(extra)
        assert.are.equal(5, matched)
        assert.are.equal(0, ns.Ledger.Waiting(ledger))
    end)

    it("preserves known post prices, single units and active listings after a stack sells", function()
        local env, ns, ledger = load()
        ns.Listings.NotePost(1, DUST, 4, 500, 0)
        env.ah.owned = { auction(1, 1, 4, 2000), auction(2, 1, 1, 490), auction(3, 0, 8, 480) }
        wow.fire(ns, "OWNED_AUCTIONS_UPDATED")
        assert.are.equal(500, ledger.sales[1].each)
        assert.are.equal(490, ledger.sales[2].each)
        assert.are.equal(480, ns.db.listings.rows[3].each)
    end)

    it("can ignore personal ratios in forecasts without changing the observed median", function()
        local _, ns, ledger = load()
        for _ = 1, 6 do
            local s = ns.Ledger.SalePaid(ledger, DUST, 4, 2500, 125, time())
            s.val = 500
        end
        ns.Fire("SALVAGER_LEDGER")
        assert.are.equal(1.25, ns.ValueOptions(false).ratio(DUST))
        ns.Options.Open("scanning")
        local win = ns.Options.Frames()
        local box
        for _, row in ipairs(win.pages.scanning.items) do
            if row.label and row.label.text == "Use AH prices only" then box = row.control end
        end
        box:SetChecked(true) box:Click()
        assert.are.equal(1, ns.ValueOptions(false).ratio(DUST))
        assert.are.equal(1.25, ns.OwnSellRatio(DUST))
        assert.are.equal(475, ns.UnitValue(DUST))
        box:SetChecked(false) box:Click()
        assert.are.equal(1.25, ns.ValueOptions(false).ratio(DUST))
    end)
end)

describe("Legacy stack sales", function()
    local function oldAddon()
        local _, ns, ledger = load()
        ns.db.stackPricesChecked = nil
        ns.Ledger.AddStock(ledger, DUST, 4, 1200)
        local s = ns.Ledger.SaleSeen(ledger, DUST, 4, 2000, 0.05, time())
        s.due, s.val = time() + 3000, 500
        return ns
    end

    it("backs up and corrects old sales on first load, keeping costs and matching the payment", function()
        local old = oldAddon()
        local before = old.Util.Copy(old.db.ledger)
        local _, ns, ledger = load(old.db)
        local backup = ns.Backup.Last()
        assert.are.same(before, backup.ledger)
        local s = ledger.sales[1]
        assert.are.same({ 500, 2000, 100, 1900, 700, 1200 }, { s.each, s.gross, s.cut, s.net, s.profit, s.cost })
        assert.are.equal(1, ns.OwnSellRatio(DUST))
        local _, again = load(ns.db, SalvagerBackup)
        assert.are.equal(backup, again.Backup.Last())
        assert.are.equal(1, #again.Backup.List())
        local extra, n = again.Ledger.SalePaid(again.db.ledger, DUST, 4, 2000, 100, time() + 3600)
        assert.is_nil(extra)
        assert.are.equal(4, n)
    end)

    it("respects a restore on the next login", function()
        local _, ns = load(oldAddon().db)
        assert.is_true(ns.Backup.Restore())
        local backup = ns.Backup.Last()
        local _, again, ledger = load(ns.db, SalvagerBackup)
        assert.are.equal(2000, ledger.sales[1].each)
        assert.are.equal(4, again.OwnSellRatio(DUST))
        assert.are.equal(backup, again.Backup.Last())
    end)

    it("finishes without a backup when there is nothing to repair", function()
        local _, ns = load()
        assert.is_true(ns.db.stackPricesChecked)
        assert.is_nil(ns.Backup.Last())
    end)

    it("retires only untracked duplicates covered by the same payment", function()
        local _, ns, ledger = load()
        for _, n in ipairs({ 2, 3 }) do
            local s = ns.Ledger.SaleSeen(ledger, DUST, n, n * 500, 0.05, time() - 4000)
            s.due, s.goneAt, s.unpaid = time() - 900, time() + 1, 0
        end
        local mail = ns.Ledger.SalePaid(ledger, DUST, 5, 2500, 125, time())
        local other = ns.Ledger.SaleSeen(ledger, DUST, 2, 1000, 0.05, time() - 4000)
        other.due, other.goneAt, other.unpaid = time() - 900, time() + 60, 0
        local fixed, removed = ns.Ledger.RepairStackPrices(ledger, 0.05, ns.Backup.Save)
        assert.are.same({ 0, 2 }, { fixed, removed })
        assert.are.same({ mail, other }, ledger.sales)
    end)

    it("skips uncertain prices, known posts, partial payments and new rows", function()
        local _, ns, ledger = load()
        for _, fields in ipairs({ {}, { val = 1800 }, { val = 500, postedAt = time() - 50 },
            { val = 500, unpaid = 2, paidCut = 50 }, { val = 500, auctionID = 17 } }) do
            local s = ns.Ledger.SaleSeen(ledger, DUST, 4, 2000, 0.05, time())
            s.due = time() + 3000
            for k, v in pairs(fields) do s[k] = v end
        end
        local before = ns.Util.Copy(ledger)
        local fixed, removed = ns.Ledger.RepairStackPrices(ledger, 0.05, error)
        assert.are.same({ 0, 0 }, { fixed, removed })
        assert.are.same(before, ledger)
    end)
end)
