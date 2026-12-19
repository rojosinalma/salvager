-- Salvager: your own auctions (the "pending sales").
-- The list is read whenever the auction house reports your auctions (asked for by this addon or
-- by any other window), and kept in SalvagerDB.listings so the Ledger can show it with the
-- auction house closed, as it was at that time.
--   Check:  searches each listed material and remembers the lowest price that is not yours.
--   Cancel: cancels one undercut listing per click (the game wants a click for each).
local _, ns = ...

local AH = C_AuctionHouse
local Data = ns.Data

local Listings = { checking = nil, pending = nil }
ns.Listings = Listings

local CANCEL_WAIT = 8      -- seconds a cancel may take before it is given up (its answer is a read, see below)
local LOWEST_MAX_AGE = 120 -- seconds a checked lowest price counts: older, the listing counts as not checked
local MAIL_DELAY = 3600    -- a sold auction stays in the list (as sold) about this long, until its money is mailed

local function db()
    local l = ns.db.listings
    l.rows = l.rows or {}
    l.lowest = l.lowest or {}
    return l
end

local function isCommodity(itemID)
    if Data.MATERIAL_BY_ID[itemID] then return true end
    if AH.GetItemCommodityStatus and Enum.ItemCommodityStatus then
        local ok, status = pcall(AH.GetItemCommodityStatus, itemID)
        if ok then return status == Enum.ItemCommodityStatus.Commodity end
    end
    return false
end

--- A post made through Salvager: its price each is known for sure, and so is its deposit.
function Listings.NotePost(auctionID, itemID, quantity, each, deposit)
    local posted = ns.db.posted
    -- `val` = the material's value now: a sale of this post is measured against it (sell price ratio, SDD 3).
    posted[#posted + 1] = { auctionID = auctionID, itemID = itemID, qty = quantity, each = each, t = time(),
        deposit = deposit, val = ns.PriceOf(itemID) }
    -- (Kept 30 days, at most Ledger.MAX_FULL: Ledger.Archive takes them out, SDD 126.)
    -- Followed for who made you post it lower (SDD 109).
    ns.Competition.NotePost(ns.db.competition, { t = time(), id = itemID, auctionID = auctionID, qty = quantity,
        each = each, deposit = deposit })
    ns.ForecastChanged()
end

local function postedEntry(auctionID)
    for i = #ns.db.posted, 1, -1 do
        if ns.db.posted[i].auctionID == auctionID then return ns.db.posted[i] end
    end
end

local function postedPrice(auctionID)
    local p = postedEntry(auctionID)
    return p and p.each
end

--- The auction house keeps the deposit of an auction that expires or is cancelled: a loss in the ledger.
--- `qty` = the units that did not sell; the deposit counts in proportion. Booked once per auction.
--- `fallback` = what to book when the post was not made through Salvager (its deposit is not known).
local function depositLost(auctionID, itemID, qty, why, fallback)
    local p = postedEntry(auctionID)
    if p and p.lost then return end
    local amount = fallback
    if p and p.deposit then amount = math.floor(p.deposit * math.min(qty, p.qty) / math.max(1, p.qty) + 0.5) end
    if p then p.lost = why end
    if not amount or amount <= 0 or not Data.MATERIAL_BY_ID[itemID] then return end
    ns.Ledger.DepositLost(ns.db.ledger, itemID, qty, amount, why, time())
    ns.Log("INFO", "post", string.format("%dx %s %s, calculated deposit lost %s", qty, ns.MaterialName(itemID), why,
        ns.Money(amount, "calculated")), { item = itemID, qty = qty, why = why, deposit = amount })
    ns.Fire("SALVAGER_LEDGER")
    return amount
end

--- Auctions of ours that ended unsold between two reads: the previous read showed them for sale, and
--- now no row for sale is left, past their end time, and not all of it shows as sold. Only judged when
--- the reads are less than MAIL_DELAY apart: a part sold since then would still show as sold.
local function findExpired(prev, prevT, rows, now)
    if not prevT or now - prevT >= MAIL_DELAY then return end
    local open, soldNow, soldBefore = {}, {}, {}
    for _, r in ipairs(rows) do
        if r.sold then soldNow[r.auctionID] = (soldNow[r.auctionID] or 0) + r.qty else open[r.auctionID] = true end
    end
    for _, r in ipairs(prev) do
        if r.sold then soldBefore[r.auctionID] = (soldBefore[r.auctionID] or 0) + r.qty end
    end
    for _, r in ipairs(prev) do
        if not r.sold and not open[r.auctionID] and r.left and now >= prevT + r.left - 60 then
            local unsold = r.qty - math.max(0, (soldNow[r.auctionID] or 0) - (soldBefore[r.auctionID] or 0))
            if unsold > 0 then depositLost(r.auctionID, r.itemID, unsold, "expired") end
        end
    end
end

local findCancelled

--- Reads your auctions from the game into the saved list.
function Listings.Read()
    local l = db()
    local rows = {}
    local prev, prevT = l.rows, l.t
    for i = 1, (AH.GetNumOwnedAuctions() or 0) do
        local info = AH.GetOwnedAuctionInfo(i)
        if info and info.itemKey and (info.quantity or 1) > 0 then
            local qty = info.quantity or 1
            local price = (info.buyoutAmount or 0) > 0 and info.buyoutAmount or info.bidAmount or 0
            local sold = info.status == Enum.AuctionStatus.Sold
            local commodity = isCommodity(info.itemKey.itemID)
            -- Forever reports the total for a sold portion of a commodity auction, even if
            -- the active listing showed a unit price. A Salvager post already has the unit price.
            local known = postedPrice(info.auctionID)
            if not sold and commodity and known and qty > 1 and price > 0 then
                if price == known * qty then l.openPriceIsTotal = true
                elseif price == known then l.openPriceIsTotal = false end
            end
            local total = commodity and (sold or l.openPriceIsTotal)
            local each = known or (total and price / qty) or price
            rows[#rows + 1] = {
                auctionID = info.auctionID, itemID = info.itemKey.itemID, link = info.itemLink, qty = qty, each = each,
                sold = sold, left = info.timeLeftSeconds, band = info.timeLeft, commodity = commodity,
            }
        end
    end
    l.rows, l.t = rows, time()
    findCancelled(prev, rows)
    findExpired(prev, prevT, rows, l.t)
    -- A sale is known as soon as its listing shows as sold: book it now, not when the mail is taken.
    local sold = {}
    for _, r in ipairs(rows) do
        if r.sold and r.each > 0 and Data.MATERIAL_BY_ID[r.itemID] then
            sold[#sold + 1] = { auctionID = r.auctionID, qty = r.qty, due = l.t + (r.left or ns.Ledger.MAIL_DELAY), itemID = r.itemID,
                each = r.each, left = r.left }
        end
    end
    local booked = false
    for _, r in ipairs(ns.Ledger.NewSold(ns.db.ledger, sold, l.t)) do
        local rec = ns.Ledger.SaleSeen(ns.db.ledger, r.itemID, r.qty, r.each, ns.Cut(), l.t)
        rec.auctionID = r.auctionID   -- distinguishes normalized sales from legacy rows during repair
        ns.Competition.NoteSale(ns.db.competition, r.auctionID, r.qty, r.each, l.t)
        rec.due = r.due   -- when its money arrives, for the countdown in the Ledger
        rec.c = ns.Gold.Char(true)   -- whose mailbox its money goes to (the mailbox check, SDD 146)
        local post = postedEntry(r.auctionID)
        rec.val = post and post.val or nil   -- the value when it was posted (sell price ratio, SDD 3)
        rec.postedAt = post and post.t or nil   -- when it was posted (time to sell, SDD 100)
        -- Sold before this session started (not seen since then, its money due an hour after the sale): a sale
        -- made while you were away.
        local start = ns.Gold.SessionStart()
        if start and (not prevT or prevT < start) and r.due - ns.Gold.MAIL_DELAY < start then rec.away = true end
        booked = true
        ns.Log("INFO", "sale", string.format("sold %dx %s at %s each: net %s after cut, calculated profit %s (money in "
            .. "%d min)", r.qty, ns.MaterialName(r.itemID), ns.Money(r.each, "raw"), ns.Money(rec.net, "calculated"),
            ns.Money(rec.profit, "calculated"),
            math.floor((r.left or 0) / 60 + 0.5)), { item = r.itemID, qty = r.qty, each = r.each, net = rec.net,
            profit = rec.profit, auction = r.auctionID, mailIn = r.left and math.floor(r.left) or nil })
        ns.Print("sold %dx %s: net %s after cut, calculated profit %s%s. The money comes by mail in about %d min.",
            r.qty, ns.MaterialName(r.itemID), ns.Money(rec.net, "calculated"), ns.Money(rec.profit, "calculated"),
            rec.untracked > 0 and string.format(" (%d had no recorded cost)", rec.untracked) or "",
            math.floor((r.left or 0) / 60 + 0.5))
    end
    if booked then ns.Fire("SALVAGER_LEDGER") end
    ns.Fire("SALVAGER_LISTINGS")
    -- Someone waits for this read (the queue answers before this list is read).
    local after = Listings.afterRead
    Listings.afterRead = nil
    if after then after(true) end
end

--- Asks the auction house for your auctions. `now` = ahead of everything else (the player asked).
--- `after(ok)` runs once the answer has been read into the list (ok = false: no answer, the last list stays).
--- `fresh`: the list changed after a read on its way was sent (a post created, a cancel asked): one more read goes
--- after it; else the read on its way answers this one too (Queue.Add: one read of your auctions at a time, SDD 137).
function Listings.Refresh(now, after, fresh)
    if not ns.Queue.open then return false end
    if after then Listings.afterRead = after end
    Listings.soonAt = nil   -- (this read answers a "soon" one too)
    ns.Queue.Add({ owned = true, once = true, fresh = fresh and true or nil, onResult = function() end,
        onFail = function()
            ns.Log("WARN", "post", "the auction house did not send your auctions")
            local cb = Listings.afterRead
            Listings.afterRead = nil
            if cb then cb(false) end
        end }, now)
    return true
end

--- Seconds left for a row now (it was read some time ago). nil when the game gave none.
function Listings.TimeLeft(row)
    if not row.left then return nil end
    return math.max(0, row.left - (time() - (db().t or time())))
end

local function freshLowest(itemID)
    local low = db().lowest[itemID]
    if not low or not low.t or time() - low.t > LOWEST_MAX_AGE then return nil end
    return low
end

--- The deposit recorded at the post of a row, for its units (nil: not posted through Salvager).
local function rowDeposit(row)
    local p = postedEntry(row.auctionID)
    return p and p.deposit and math.floor(p.deposit * row.qty / math.max(1, p.qty) + 0.5)
end

--- The cancel cost the game names for an auction (nil: none given).
local function cancelCost(auctionID)
    if not AH.GetCancelCost then return nil end
    local ok, c = pcall(AH.GetCancelCost, auctionID)
    return ok and tonumber(c) or nil
end

--- What a cancel and a new post of a row cost: the deposit the auction house keeps (the cancel cost the
--- game names, else the deposit recorded at the post) and the deposit of the new post. Also both parts (nil: not
--- known; the sum counts a part not known as 0).
function Listings.RepostCost(row)
    local lost = cancelCost(row.auctionID) or rowDeposit(row)
    local again
    if AH.CalculateCommodityDeposit then
        local ok, d = pcall(AH.CalculateCommodityDeposit, row.itemID, ns.db.settings.postDuration, row.qty)
        if ok then again = tonumber(d) end
    end
    return (lost or 0) + (again or 0), lost, again
end

--- How far a row is undercut: copper each below your price, or nil (not undercut, not checked in the last
--- LOWEST_MAX_AGE seconds, or undercut by less in all than a cancel and a new post would cost in deposits).
function Listings.Undercut(row)
    if row.sold or not row.commodity then return nil end
    local low = freshLowest(row.itemID)
    if not (low and low.lo) or low.lo >= row.each then return nil end
    local gap = row.each - low.lo
    if gap * row.qty < Listings.RepostCost(row) then return nil end
    return gap
end

--- "checked" state of a row: nil = not checked (or too long ago), false = nobody else lists it, number = lowest
--- other price.
function Listings.Lowest(row)
    local low = freshLowest(row.itemID)
    if not low then return nil end
    return low.lo or false
end

--- How many listings are still for sale (not sold).
function Listings.CountUnsold()
    local n = 0
    for _, row in ipairs(db().rows) do if not row.sold and row.commodity then n = n + 1 end end
    return n
end

function Listings.CountUndercut()
    local n = 0
    for _, row in ipairs(db().rows) do if Listings.Undercut(row) then n = n + 1 end end
    return n
end

--- A material search is in (an undercut check, the Post window's search, a material scan): its price lines against
--- your live auctions of it, for who undercuts you (SDD 109). The client gives the owners' names of each line
--- (`owners`, "player" for you, "" until it knows a name; `totalNumberOfOwners` can be more than the names).
function Listings.Observe(itemID)
    local mine = {}
    for _, row in ipairs(db().rows) do
        if row.itemID == itemID and not row.sold then mine[#mine + 1] = { each = row.each, qty = row.qty } end
    end
    local lines = {}
    for i = 1, (AH.GetNumCommoditySearchResults(itemID) or 0) do
        local r = AH.GetCommoditySearchResultInfo(itemID, i)
        if r and r.unitPrice then
            lines[#lines + 1] = { each = r.unitPrice, qty = r.quantity or 0, ownQty = r.numOwnerItems or 0,
                owners = type(r.owners) == "table" and r.owners or {}, total = r.totalNumberOfOwners or 0,
                own = r.containsOwnerItem and true or false }
        end
    end
    local added = ns.Competition.Observe(ns.db.competition, itemID, lines, mine, time(), UnitName("player"))
    if #added > 0 then
        ns.Log("INFO", "competition", string.format("%d undercut(s) of your %s seen (%s)", #added,
            ns.MaterialName(itemID), added[1].o), { item = itemID, undercuts = #added, seller = added[1].o })
        ns.Fire("SALVAGER_COMPETITION")
    end
end

--- Searches every listed commodity for its lowest price that is not yours. Your auctions are read
--- first; the searches go out once that answer is in.
function Listings.Check()
    if not ns.Queue.open then ns.Print("open the auction house first") return end
    if Listings.checking then return end
    if ns.Prices.scanning then
        ns.Defer("check", function() return not ns.Prices.scanning end, Listings.Check, "The undercut check",
            "the material scan is done")
        return
    end
    local check = { done = 0, total = 0, quiet = Listings.quiet }
    Listings.quiet = nil
    Listings.checking = check
    ns.Fire("SALVAGER_LISTINGS")
    Listings.Refresh(true, function() Listings.CheckRows(check) end)
end

--- The searches of a check, from the rows just read.
function Listings.CheckRows(check)
    if Listings.checking ~= check then return end   -- stopped meanwhile
    local ids, seen = {}, {}
    for _, row in ipairs(db().rows) do
        if not row.sold and row.commodity and not seen[row.itemID] then
            seen[row.itemID] = true
            ids[#ids + 1] = row.itemID
        end
    end
    if #ids == 0 then
        Listings.checking = nil
        if not check.quiet then ns.Print("nothing listed to check") end
        ns.Fire("SALVAGER_LISTINGS")
        return
    end
    check.total = #ids
    ns.Log("DEBUG", "post", string.format("checking %d listed materials for undercuts", #ids), { materials = #ids })
    local function step()
        local c = Listings.checking
        if c ~= check then return end
        c.done = c.done + 1
        if c.done >= c.total then
            Listings.checking = nil
            local n = Listings.CountUndercut()
            ns.Log("INFO", "post", string.format("undercut check done, %d undercut", n), { undercut = n })
            -- A repeated check speaks only when the count changed since the last one.
            if not c.quiet or n ~= Listings.lastCount then
                ns.Print(n > 0 and "%d of your listings are undercut" or "none of your listings is undercut", n)
            end
            Listings.lastCount = n
        end
        ns.Fire("SALVAGER_LISTINGS")
    end
    for _, itemID in ipairs(ids) do
        ns.Queue.Add({
            commodity = itemID,
            onResult = function()
                local e = ns.Prices.ReadCommodity(itemID, 1)
                db().lowest[itemID] = { lo = e and e.lo or nil, t = time() }
                if Data.MATERIAL_BY_ID[itemID] then ns.Prices.Store(itemID) end
                step()
            end,
            onFail = step,
        })
    end
    ns.Fire("SALVAGER_LISTINGS")
end

--- Is a cancel on its way? (Searches wait for it.)
function Listings.Cancelling()
    local p = Listings.pending
    if not p then return false end
    if GetTime() - p.t < CANCEL_WAIT then return true end
    Listings.pending = nil
    ns.Log("WARN", "post", string.format("the cancel of %s got no answer", ns.MaterialName(p.row.itemID)),
        { item = p.row.itemID, auction = p.row.auctionID })
    return false
end

--- Sends the cancel of one row (CancelAuction: in the click, SDD 155). `chosen`: picked by the player (Cancel
--- selected), not counted as caused by a competitor. Returns true when it was sent.
local chosenCancel = {}   -- [auctionID] = true: a cancel the player chose (Cancel selected)
local function sendCancel(row, chosen)
    local cost = cancelCost(row.auctionID)
    ns.NoteRequest("cancel")
    local sent, busy = ns.Queue.CancelAuction(ns.MaterialName(row.itemID), row.auctionID)
    if not sent then
        ns.Print("%s", busy)
        return false
    end
    Listings.pending = { row = row, t = GetTime(), cost = cost, chosen = chosen or nil }
    chosenCancel[row.auctionID] = chosen or nil
    if cost and cost > 0 then ns.Gold.Expect("cancel", -cost, ns.MaterialName(row.itemID), 15) end
    ns.Log("INFO", "post", string.format("cancelling %dx %s at %s each%s%s", row.qty,
        ns.MaterialName(row.itemID), ns.Money(row.each, "raw"), cost and (", cost " .. ns.Money(cost, "raw")) or "",
        chosen and " (selected)" or ""),
        { item = row.itemID, auction = row.auctionID, qty = row.qty, each = row.each, cost = cost,
            selected = chosen or nil })
    ns.Fire("SALVAGER_LISTINGS")
    return true
end

local function canCancel(row)
    local ok, can = pcall(AH.CanCancelAuction, row.auctionID)
    return ok and can
end

--- Cancels the next undercut listing. Must run from a click. Returns true when one was sent.
function Listings.CancelNext()
    if not ns.Queue.open then ns.Print("open the auction house first") return false end
    if Listings.Cancelling() then return false end
    -- (The button is off while a purchase is on its way: CancelAuction needs the click, it cannot wait.)
    if ns.Scanner.Buying() then return false end
    for _, row in ipairs(db().rows) do
        if Listings.Undercut(row) and canCancel(row) then return sendCancel(row) end
    end
    ns.Print("no undercut listing that can be cancelled")
    return false
end

------------------------------------------------------------------ the selection (Cancel selected, SDD 155)

-- The open auctions the player selected in the Ledger's Open auctions: [auctionID] = { itemID, qty, each } as they
-- were when picked. Only for this visit: a read drops what is gone or changed, the auction house closing clears it.
Listings.selected = {}
Listings.anchor = nil   -- the auction a Shift-click's range starts from (the last one clicked)

local function openRow(auctionID)
    for _, r in ipairs(db().rows) do
        if r.auctionID == auctionID and not r.sold then return r end
    end
end

--- Is this auction selected?
function Listings.IsSelected(auctionID) return Listings.selected[auctionID] ~= nil end

--- Selects by a click on an open auction. `how`: "only" (a plain click: it alone; the only one selected: none),
--- "toggle" (Ctrl-click: in or out), "range" (Shift-click: every auction of `order`, the IDs as the table shows
--- them, from the last one clicked to this one, added). Sold rows and rows not in the list are never selected.
function Listings.Select(auctionID, how, order)
    local sel = Listings.selected
    local row = openRow(auctionID)
    if not row then return end
    local function add(r) sel[r.auctionID] = { itemID = r.itemID, qty = r.qty, each = r.each } end
    if how == "toggle" then
        if sel[auctionID] then sel[auctionID] = nil else add(row) end
    elseif how == "range" and Listings.anchor and order then
        local from, to
        for i, id in ipairs(order) do
            if id == Listings.anchor then from = i end
            if id == auctionID then to = i end
        end
        if from and to then
            for i = math.min(from, to), math.max(from, to) do
                local r = openRow(order[i])
                if r then add(r) end
            end
        else
            add(row)
        end
    else
        local alone = sel[auctionID] and next(sel, nil) and not next(sel, next(sel, nil))
        for k in pairs(sel) do sel[k] = nil end
        if not alone then add(row) end
    end
    if how ~= "range" then Listings.anchor = auctionID end
    ns.Fire("SALVAGER_LISTINGS")
end

--- Clears the selection.
function Listings.ClearSelection()
    for k in pairs(Listings.selected) do Listings.selected[k] = nil end
    Listings.anchor = nil
end

--- The selected auctions still for sale as they were picked (item, units and price each), in the list's order.
--- One that sold, ended or changed since (a part sold) leaves the selection: a cancel never takes another auction.
function Listings.Selected()
    local out, keep = {}, {}
    for _, r in ipairs(db().rows) do
        local s = Listings.selected[r.auctionID]
        if s and not r.sold and r.itemID == s.itemID and r.qty == s.qty and r.each == s.each then
            out[#out + 1] = r
            keep[r.auctionID] = true
        end
    end
    for id in pairs(Listings.selected) do
        if not keep[id] then Listings.selected[id] = nil end
    end
    return out
end

function Listings.CountSelected() return #Listings.Selected() end

--- What cancelling these rows costs: the deposits the auction house keeps (recorded at the post), the cancel fees
--- the game names, and how many rows have no recorded deposit.
function Listings.CancelCosts(rows)
    local deposit, fee, unknown = 0, 0, 0
    for _, r in ipairs(rows) do
        local d = rowDeposit(r)
        if d then deposit = deposit + d else unknown = unknown + 1 end
        fee = fee + (cancelCost(r.auctionID) or 0)
    end
    return deposit, fee, unknown
end

--- Is the cancel on its way one of Cancel selected?
function Listings.CancellingSelected()
    return Listings.Cancelling() and Listings.pending ~= nil and Listings.pending.chosen == true
end

--- Cancels the next selected auction (one per click: CancelAuction needs a hardware event). Returns true when one
--- was sent.
function Listings.CancelSelected()
    if not ns.Queue.open then ns.Print("open the auction house first") return false end
    if Listings.Cancelling() then return false end
    if ns.Scanner.Buying() then return false end
    local rows = Listings.Selected()
    if #rows == 0 then
        ns.Print("nothing selected: click one of your open auctions in the Ledger first")
        return false
    end
    for _, row in ipairs(rows) do
        if canCancel(row) then return sendCancel(row, true) end
    end
    ns.Print("none of the selected auctions can be cancelled")
    return false
end

-- This client sends AUCTION_CANCELED when an auction sells, and nothing when it is cancelled (measured
-- 2026-11-26: every sale came as a cancel; the cancels at 03:15 and 06:28 got no event). So a cancel is known
-- from the list of your auctions: an auction a cancel was asked for (by this addon or any window) that is
-- gone from it, unsold. AUCTION_CANCELED for such an auction counts too, in case a client sends it.
local askedCancel = {}   -- [auctionID] = time a cancel was asked
local CANCEL_ANSWER = 60
ns.Queue.OnCancelAuction(function(auctionID)
    if not auctionID then return end
    askedCancel[auctionID] = GetTime()
    -- The answer is the next read of your auctions.
    C_Timer.After(1, function() Listings.Refresh(true, nil, true) end)
end)

--- An auction a cancel was asked for is gone: book its deposit as lost. `rows` = the list it was in.
local function cancelDone(auctionID, rows)
    local asked = askedCancel[auctionID]
    askedCancel[auctionID] = nil
    if not (asked and GetTime() - asked <= CANCEL_ANSWER) then return false end
    local p = Listings.pending
    local mine = p and p.row.auctionID == auctionID
    local chosen = chosenCancel[auctionID]
    chosenCancel[auctionID] = nil
    Listings.selected[auctionID] = nil
    for _, r in ipairs(rows) do
        if r.auctionID == auctionID and not r.sold then
            -- The fee is the cancel cost the game named (a cancel of ours); the deposit the one recorded at the post.
            local known = postedEntry(auctionID)
            local fee = mine and p.cost or 0
            local deposit = depositLost(auctionID, r.itemID, r.qty, "cancelled", mine and p.cost or nil)
            if not (known and known.deposit) then deposit = 0 end
            -- Undercut when it was cancelled: what it cost goes to the competitors under it (SDD 109). A cancel the
            -- player chose (Cancel selected) is his, not theirs (SDD 155).
            if ns.Competition.NoteCancel(ns.db.competition, { t = time(), id = r.itemID, auctionID = auctionID,
                qty = r.qty, each = r.each, fee = fee, deposit = deposit or 0, chosen = chosen }) then
                ns.Log("INFO", "competition", string.format("%dx %s cancelled while undercut", r.qty,
                    ns.MaterialName(r.itemID)), { item = r.itemID, auction = auctionID, qty = r.qty })
            end
        end
    end
    if mine then
        Listings.pending = nil
        ns.Print("cancelled %dx %s (it comes back by mail)%s", p.row.qty, ns.MaterialName(p.row.itemID),
            (p.cost and p.cost > 0) and (", cost " .. ns.Money(p.cost, "raw")) or "")
        ns.Log("INFO", "post", string.format("cancelled %dx %s", p.row.qty, ns.MaterialName(p.row.itemID)),
            { item = p.row.itemID, auction = p.row.auctionID, qty = p.row.qty, cost = p.cost })
    end
    return true
end

--- After a read: the auctions a cancel was asked for that are no longer for sale.
function findCancelled(prev, rows)
    local open = {}
    for _, r in ipairs(rows) do if not r.sold then open[r.auctionID] = true end end
    for auctionID in pairs(askedCancel) do
        if not open[auctionID] then cancelDone(auctionID, prev) end
    end
end

ns.On("AUCTION_CANCELED", function(auctionID)
    local rows = db().rows
    if cancelDone(auctionID, rows) then
        for i = #rows, 1, -1 do if rows[i].auctionID == auctionID and not rows[i].sold then table.remove(rows, i) end end
        ns.Fire("SALVAGER_LISTINGS")
    else
        -- Sold, or gone for another reason: the next read of your auctions says which. Not a read for each: sales
        -- come in bursts (37 in 8 minutes while posting, 2026-11-29: one read each, 6 dropped, 26 sent with the lock
        -- shut). One read SOON seconds after the last of them, unless another read comes first.
        Listings.Soon()
    end
end)

Listings.SOON = 10   -- seconds after the last sale event before its read of your auctions (none if one came)

--- A read of your auctions SOON seconds from now, unless one is read before (any read, whoever asked). Each call
--- moves it on: a burst of events is one read.
function Listings.Soon()
    if not ns.Queue.open then return end
    Listings.soonAt = GetTime() + Listings.SOON
end
ns.OnTick(function()
    if Listings.soonAt and GetTime() >= Listings.soonAt then
        Listings.soonAt = nil
        Listings.Refresh()
    end
end)

-- An auction that ran out while the auction house is open.
ns.On("AUCTION_HOUSE_AUCTIONS_EXPIRED", function(auctionID)
    for _, r in ipairs(db().rows) do
        if r.auctionID == auctionID and not r.sold then depositLost(auctionID, r.itemID, r.qty, "expired") end
    end
end)

-- The auction house's one error event: ours only when the last request was a cancel.
ns.On("AUCTION_HOUSE_SHOW_ERROR", function()
    local p = Listings.pending
    if not p or not ns.ErrorIs("cancel") then return end
    Listings.pending = nil
    chosenCancel[p.row.auctionID] = nil   -- (still for sale, still selected: the next click tries it again)
    ns.Print("could not cancel %s", ns.MaterialName(p.row.itemID))
    ns.Log("ERROR", "post", string.format("could not cancel %s", ns.MaterialName(p.row.itemID)),
        { item = p.row.itemID, auction = p.row.auctionID })
    ns.Fire("SALVAGER_LISTINGS")
end)

-- Your auctions, whoever asked for them.
ns.On("OWNED_AUCTIONS_UPDATED", function()
    Listings.soonAt = nil   -- (read now: the one waiting for a burst of sales is not needed)
    local ok, err = pcall(Listings.Read)
    if not ok then ns.Log("ERROR", "post", "Lua error reading your auctions: " .. tostring(err)) end
end)

ns.On("AUCTION_HOUSE_SHOW", function() Listings.Refresh() end)
ns.On("AUCTION_HOUSE_CLOSED", function()
    Listings.checking, Listings.pending, Listings.afterRead, Listings.soonAt = nil, nil, nil, nil
    Listings.ClearSelection()   -- (the list stays as it was read; a selection is for one visit, SDD 155)
    -- The repeated check is off when the auction house closes; the next visit starts with it off (SDD 108).
    if Listings.auto then ns.Log("INFO", "post", "repeated undercut check off (auction house closed)") end
    Listings.auto, Listings.autoNext = false, nil
end)

------------------------------------------------------------------ the repeated check (Play in the Sales footer)

Listings.AUTO_INTERVAL = 60   -- seconds from the end of one check to the start of the next, while it is on

--- Turns the repeated undercut check on (a check now, then one every AUTO_INTERVAL seconds while the auction house is
--- open) or off. Cancel undercut stays a click: the game wants one per cancel.
function Listings.SetAuto(on)
    if on and not ns.Queue.open then return end
    Listings.auto = on and true or false
    Listings.autoNext = on and 0 or nil   -- (0: the first check as soon as it can run)
    ns.Log("INFO", "post", "repeated undercut check " .. (on and "on" or "off"))
    ns.Fire("SALVAGER_LISTINGS")
end

--- Can a repeated check start now? Never while a purchase is on its way or aimed at (`Scanner.Buying`), nor during a
--- material scan (it would wait for it, SDD 71), nor while a check or a cancel runs.
local function autoReady()
    return ns.Queue.open and not Listings.checking and not Listings.Cancelling() and not ns.Prices.scanning
        and not ns.Scanner.Buying()
end

ns.OnTick(function()
    if not Listings.auto then return end
    if Listings.checking then Listings.autoNext = nil return end   -- running: the wait starts when it is done
    if not Listings.autoNext then Listings.autoNext = GetTime() + Listings.AUTO_INTERVAL end
    if GetTime() >= Listings.autoNext and autoReady() then
        Listings.autoNext = nil
        Listings.quiet = true   -- (a repeated check speaks only when the undercut count changes)
        Listings.Check()
    end
end)

-- 0.3.79 to 0.3.83 booked every sale as a cancel first (see AUCTION_CANCELED above): those "deposit lost"
-- records go, once. (No real cancel was made with those versions.)
ns.On("SALVAGER_READY", function()
    if ns.db.falseCancelsDropped then return end
    ns.db.falseCancelsDropped = true
    local sales, n = ns.db.ledger.sales, 0
    for i = #sales, 1, -1 do
        if sales[i].lost == "cancelled" then
            table.remove(sales, i)
            n = n + 1
        end
    end
    for _, p in ipairs(ns.db.posted or {}) do
        if p.lost == "cancelled" then p.lost = nil end
    end
    if n > 0 then
        ns.Log("INFO", "ledger", string.format("removed %d lost deposits that were sales, not cancels", n),
            { deposits = n })
    end
end)
