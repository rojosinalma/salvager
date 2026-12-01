local wow = require("spec.wow")

-- Cancel selected (SDD 155): the player selects his open auctions in the Ledger's Open auctions and cancels them, one
-- per click, undercut or not; booked as the cancels of Cancel undercut, never as lost to competitors.
describe("Cancel selected", function()
    local env, ns
    local DUST, VISION = 11083, 11137
    local function owned(id, item, qty, each, status)
        return { auctionID = id, itemKey = { itemID = item }, status = status or 0, quantity = qty,
            timeLeftSeconds = 40000, buyoutAmount = each }
    end
    local function answer()
        for _ = 1, 20 do
            wow.tick(ns, 0.2)
            local c = ns.Queue.current
            if c and c.commodity then wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", c.commodity) end
        end
    end
    local function W() return ns.LedgerWindow end
    local function button() return W().cancelSelButton end
    local function tip(b)
        b.scripts.OnEnter(b)
        local parts = {}
        for _, l in ipairs(rawget(_G.GameTooltip, "lines") or {}) do parts[#parts + 1] = tostring(l) end
        local text = table.concat(parts, "\n")
        b.scripts.OnLeave(b)
        return text
    end
    -- The open auctions' rows as the table shows them, by auction ID.
    local function rowOf(id)
        for _, r in ipairs(W().ListingRows()) do if r.auctionID == id then return r end end
    end
    local function click(id, mod)
        env.shift, env.ctrl = mod == "shift", mod == "ctrl"
        rowOf(id).onClick(rowOf(id))
        env.shift, env.ctrl = false, false
    end
    local function gone(id)
        for i = #env.ah.owned, 1, -1 do if env.ah.owned[i].auctionID == id then table.remove(env.ah.owned, i) end end
    end
    local function selected()
        local ids = {}
        for _, r in ipairs(ns.Listings.Selected()) do ids[#ids + 1] = r.auctionID end
        return ids
    end

    before_each(function()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
        env.items[VISION] = { name = "Vision Dust", quality = 1, ilvl = 1, classID = 7 }
        env.ah.owned = { owned(1, DUST, 20, 500), owned(2, DUST, 10, 520), owned(3, VISION, 5, 900),
            owned(4, DUST, 4, 480, 1) }
        -- Someone under your Soul Dust: a cancel of it would be an undercut cancel if Cancel undercut made it.
        env.ah.commodities[DUST] = { { unitPrice = 430, quantity = 50, numOwnerItems = 0, owners = { "Bob" },
            totalNumberOfOwners = 1 } }
        env.ah.commodities[VISION] = { { unitPrice = 900, quantity = 5, numOwnerItems = 5 } }
        _G.GameTooltip.SetText = function(self, t) rawset(self, "lines", { t }) end
        _G.GameTooltip.AddLine = function(self, t)
            rawset(self, "lines", rawget(self, "lines") or {})
            table.insert(self.lines, t)
        end
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.Listings.NotePost(1, DUST, 20, 500, 60)
        ns.Listings.NotePost(2, DUST, 10, 520, 30)
        ns.Listings.NotePost(3, VISION, 5, 900, 45)
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        wow.tick(ns, 0.5)
        W().Show()
        W().tabs.sales:Click()
        W().salesTabs.open:Click()
    end)

    it("selects open auctions by click, Ctrl-click and Shift-click; never a sold one", function()
        assert.are.equal(3, #ns.db.listings.rows - 1)              -- three open, one sold
        assert.is_nil(rowOf(4))                                    -- the sold one is not in Open auctions
        ns.Listings.Select(4, "toggle")
        assert.are.same({}, selected())
        click(1)
        assert.are.same({ 1 }, selected())
        assert.is_true(rowOf(1).picked)                            -- the picked band
        assert.is_nil(rowOf(2).picked)
        click(3, "shift")                                          -- from the last one clicked (1) to 3
        assert.are.same({ 1, 2, 3 }, selected())
        click(3, "ctrl")                                           -- Ctrl-click: out
        assert.are.same({ 1, 2 }, selected())
        click(3, "ctrl")                                           -- and in again
        assert.are.same({ 1, 2, 3 }, selected())
        click(2)                                                   -- a plain click: it alone
        assert.are.same({ 2 }, selected())
        click(2)                                                   -- the only one selected: none
        assert.are.same({}, selected())
        -- The count in the title of Open auctions.
        click(1) click(2, "ctrl")
        W().Refresh()
        local title = W().salesParts[1]:GetText()
        assert.is_truthy(title:find("2 selected", 1, true), title)
        -- The auction house closing clears it.
        wow.fire(ns, "AUCTION_HOUSE_CLOSED")
        assert.are.same({}, selected())
    end)

    it("is off with its reason: auction house closed, nothing selected, buying, a cancel on its way", function()
        local b = button()
        assert.are.equal("Cancel selected", b:GetText())
        assert.is_false(b:IsEnabled())
        assert.is_truthy(rawget(b, "reason"):find("Nothing selected", 1, true))
        click(1)
        W().Refresh()
        assert.is_true(b:IsEnabled())
        assert.is_nil(rawget(b, "reason"))
        -- Its tooltip: what it costs and how it is booked.
        click(2, "ctrl")
        local text = tip(b)
        assert.is_truthy(text:find("2 selected", 1, true), text)
        assert.is_truthy(text:find("Total deposits lost: " .. ns.Money(60 + 30, "calculated"), 1, true), text)
        assert.is_truthy(text:find("Not counted as lost to competitors", 1, true), text)
        -- A purchase on its way.
        local done = wow.buying(ns)
        W().Refresh()
        assert.is_false(b:IsEnabled())
        assert.is_truthy(rawget(b, "reason"):find("purchase", 1, true))
        assert.is_false(ns.Listings.CancelSelected())
        assert.are.equal(0, #env.ah.cancels)
        done()
        wow.tick(ns, 1.2)
        W().Refresh()
        assert.is_true(b:IsEnabled())
        -- A cancel on its way: this button says so, Cancel undercut is off with the reason.
        b.scripts.OnClick(b)
        W().Refresh()
        assert.are.equal("Cancelling...", b:GetText())
        assert.is_false(b:IsEnabled())
        assert.are.equal("Cancel undercut", W().cancelButton:GetText())
        assert.is_truthy(rawget(W().cancelButton, "reason"):find("A cancel is on its way", 1, true))
        -- The auction house closed.
        wow.fire(ns, "AUCTION_HOUSE_CLOSED")
        W().Refresh()
        assert.is_false(b:IsEnabled())
        assert.are.equal(W().cancelSelButton, b)
        assert.is_truthy(rawget(b, "reason"):find("Open the auction house", 1, true))
    end)

    it("cancels two selected auctions, one per click, books them as cancelled, none lost to competitors", function()
        ns.Listings.Check()                                        -- Bob is under your Soul Dust
        answer()
        assert.is_true(ns.Listings.CountUndercut() >= 1)
        click(1) click(3, "ctrl")
        local b = button()
        W().Refresh()
        b.scripts.OnClick(b)
        assert.are.same({ 1 }, env.ah.cancels)
        assert.is_false(ns.Listings.CancelSelected())              -- one on its way: nothing more
        assert.are.equal(1, #env.ah.cancels)
        gone(1)
        wow.tick(ns, 2)                                            -- the read that shows it gone
        assert.is_false(ns.Listings.Cancelling())
        assert.are.same({ 3 }, selected())                         -- one left
        W().Refresh()
        assert.are.equal("Cancel selected", b:GetText())
        b.scripts.OnClick(b)
        assert.are.same({ 1, 3 }, env.ah.cancels)
        gone(3)
        wow.tick(ns, 2)
        assert.are.same({}, selected())
        -- The books: both deposits lost, as Cancel undercut's cancels.
        local lost = {}
        for _, s in ipairs(ns.db.ledger.sales) do if s.lost == "cancelled" then lost[s.id] = s.profit end end
        assert.are.same({ [DUST] = -60, [VISION] = -45 }, lost)
        -- Not the competitors' doing: no cancel loss, no undercut cancel.
        local comp = ns.Competition.Lost(ns.db.competition)
        assert.are.equal(0, comp.cancel)
        assert.are.equal(0, #ns.db.competition.cancels)
        assert.is_nil(ns.db.competition.posts[1])                  -- its post is no longer followed
        W().Refresh()
        assert.is_false(b:IsEnabled())
    end)

    it("cancels the selected auction by its ID when the list of your auctions shifts, and never a changed one", function()
        click(2) click(3, "ctrl")
        -- Auction 1 sold out, a new one came first: the list reads in another order.
        env.ah.owned = { owned(5, VISION, 7, 880), owned(3, VISION, 5, 900), owned(4, DUST, 4, 480, 1),
            owned(2, DUST, 10, 520) }
        wow.fire(ns, "OWNED_AUCTIONS_UPDATED")
        assert.are.same({ 3, 2 }, selected())                      -- in the list's new order
        assert.is_true(ns.Listings.CancelSelected())
        assert.are.same({ 3 }, env.ah.cancels)
        gone(3)
        wow.tick(ns, 2)
        -- Auction 2 had a part sold since it was selected: it leaves the selection, nothing is cancelled.
        env.ah.owned = { owned(5, VISION, 7, 880), owned(2, DUST, 6, 520), owned(2, DUST, 4, 520, 1) }
        wow.fire(ns, "OWNED_AUCTIONS_UPDATED")
        assert.are.same({}, selected())
        assert.is_false(ns.Listings.CancelSelected())
        assert.are.same({ 3 }, env.ah.cancels)
    end)

    it("leaves a Cancel undercut cancel counted as the competitors' doing", function()
        ns.Listings.Check()
        answer()
        assert.is_true(ns.Listings.CancelNext())
        gone(env.ah.cancels[1])
        wow.tick(ns, 2)
        assert.is_true(ns.Competition.Lost(ns.db.competition).cancel > 0)
    end)
end)
