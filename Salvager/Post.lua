-- Salvager: posting a material on the auction house from the Materials tab.
-- Post asks the auction house for the material's price right now, then opens the Sell tab of the Salvager Auction
-- window (AuctionWindow.lua, SDD 132; a window of its own until 0.4.1) with the price (1 copper under the lowest
-- listing), the quantity in your bags, your break-even and what the sale brings. Posting itself needs your click.
local _, ns = ...

local AH = C_AuctionHouse
local Ledger, Data, W = ns.Ledger, ns.Data, ns.Widgets

local Post = { loading = {} }
ns.Post = Post

local DURATION_LABELS = { "Short", "Medium", "Long" }
local PENDING_WAIT = 10   -- seconds a post may take before it is given up

-- A listing much cheaper than the market and too small to matter is not followed down:
-- under THIN_PRICE of the average of the cheapest N units, with fewer than THIN_SHARE of N units.
Post.THIN_PRICE = 0.7
Post.THIN_SHARE = 0.1

------------------------------------------------------------------ logic

--- How many of a material are in the bags (not the bank).
function Post.BagCount(itemID)
    local ok, n = pcall(ns.GetItemCount, itemID)
    return ok and n or 0
end

--- The first bag slot that holds the item, as an ItemLocation.
function Post.FindLocation(itemID)
    local last = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4
    for bag = 0, last do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            if C_Container.GetContainerItemID(bag, slot) == itemID then
                return ItemLocation:CreateFromBagAndSlot(bag, slot)
            end
        end
    end
end

--- The first listing with real volume: listings far under the average of the cheapest N units, with
--- only a few units, are skipped (one cheap unit should not pull the price down).
--- @param rows table  Post.Market(...).rows, cheapest first
--- @return table|nil the listing to undercut, table the listings skipped
function Post.Floor(rows, n)
    n = n or ns.db.settings.priceUnits or 20
    local units, sum = 0, 0
    for _, r in ipairs(rows) do
        local take = math.min(r.qty, n - units)
        units, sum = units + take, sum + take * r.price
        if units >= n then break end
    end
    if units == 0 then return nil, {} end
    local avg, skipped = sum / units, {}
    for _, r in ipairs(rows) do
        if r.price >= Post.THIN_PRICE * avg or r.qty >= Post.THIN_SHARE * n then return r, skipped end
        skipped[#skipped + 1] = r
    end
    return nil, skipped
end

--- The price Post suggests for one unit, and what it rests on.
--- @return table { price, lowest, breakEven, below, skipped, start }
---   lowest = the cheapest listing that is not yours with real volume (nil when none is known)
---   skipped = the cheaper listings left out (Post.Floor), when the client holds the search
---   below = the suggested price is under your break-even
---   start = where the price comes from when nobody else lists it (Post.Start's text); price 0 = none known
function Post.Suggest(itemID)
    local e = ns.db.prices[itemID]
    local lowest = e and e.lo
    local skipped
    -- When the client holds the search the lowest price came from, its thin outliers are skipped.
    local rows = Post.Market(itemID).rows
    if lowest and rows[1] and rows[1].price == lowest then
        local floor, left = Post.Floor(rows)
        if floor and #left > 0 then lowest, skipped = floor.price, left end
    end
    local breakEven = Ledger.BreakEven(ns.db.ledger, itemID, ns.Cut())
    local price, start
    if lowest then
        price = math.max(1, lowest - 1)
    else
        price, start = Post.Start(itemID, breakEven)
    end
    return { price = price, lowest = lowest, breakEven = breakEven, below = breakEven ~= nil and price < breakEven,
        skipped = skipped, start = start }
end

--- The starting price of an item nobody else lists (the user, 2026-11-29): the first known of the last scan's
--- cheapest line, Salvager's price of it (the Materials window's Price, with its age), the break-even + the cut.
--- @return number price (0: none known), string|nil where it comes from ("your break-even + 5 %")
function Post.Start(itemID, breakEven)
    local scan = ns.LastScan.Get(itemID)
    local cheapest
    for _, l in ipairs(scan and scan.lines or {}) do
        if (l.q or 0) > 0 and (l.p or 0) > 0 and (not cheapest or l.p < cheapest) then cheapest = l.p end
    end
    if cheapest then
        return cheapest, "the last scan's cheapest, " .. ns.LastScan.AgoText(ns.LastScan.Age(itemID) or 0)
    end
    local info = ns.PriceInfo(itemID)
    if info and info.p and info.p > 0 then
        local age = info.t and ns.LastScan.AgoText(math.max(0, time() - info.t))
        local what = info.src == "tsm" and "TSM's market value" or info.src == "last" and "the last price seen"
            or "Salvager's price"
        return math.floor(info.p + 0.5), what .. (age and (", " .. age) or "")
    end
    if breakEven then
        local cut = ns.Cut()
        return math.ceil(breakEven * (1 + cut)), string.format("your calculated break-even + %d %%", math.floor(cut * 100 + 0.5))
    end
    return 0, nil
end

--- The other sellers' listings of a material, as the client holds them now (after a search), cheapest
--- first. The game shows the auctions of one price as one line, so a "listing" here is a price line.
--- @return table { rows = { { price, qty, mine (your own units at that price) }, ... }, units, listings,
---                 partial (the game holds only the first results) }
function Post.Market(itemID)
    local out = { rows = {}, units = 0, listings = 0, partial = false }
    for i = 1, (AH.GetNumCommoditySearchResults(itemID) or 0) do
        local r = AH.GetCommoditySearchResultInfo(itemID, i)
        if r and r.unitPrice and r.unitPrice > 0 then
            local mine = r.numOwnerItems or 0
            local qty = (r.quantity or 0) - mine
            if qty > 0 then
                out.rows[#out.rows + 1] = { price = r.unitPrice, qty = qty, mine = mine }
                out.units = out.units + qty
                out.listings = out.listings + 1
            end
        end
    end
    table.sort(out.rows, function(a, b) return a.price < b.price end)
    if AH.HasFullCommoditySearchResults then
        local ok, full = pcall(AH.HasFullCommoditySearchResults, itemID)
        out.partial = ok and full == false
    end
    return out
end

--- The market against a price and a break-even: what is ahead of you, and what is under your cost.
--- @return table rows for the list (with a line for your price and one for your break-even), table counts
---   counts = { ahead, aheadListings (units and listings at or under your price: they sell before you),
---              under, underListings (units and listings under your break-even) }
function Post.MarketRows(market, price, breakEven)
    local rows, c = {}, { ahead = 0, aheadListings = 0, under = 0, underListings = 0 }
    -- (Every cell its own colour code: a reused font string keeps no colour of the text it drew before, SDD 132h.)
    local GREY, GOLD, RED, WHITE = "|cff808080", "|cffffd100", "|cffff6060", "|cffffffff"
    local total, didPrice, didEven = 0, false, false
    local function evenMark(nextPrice)
        if breakEven and not didEven and (not nextPrice or nextPrice >= breakEven) then
            didEven = true
            -- (The price under Price each, its name after it, as a listing at that price carries it: UI.md Tables 5.)
            rows[#rows + 1] = { group = true, pick = breakEven,
                cells = { WHITE .. ns.Money(breakEven, "calculated") .. "|r" .. GOLD .. "  Your calculated break-even|r", "", "" } }
        end
    end
    local function priceMark(nextPrice)
        if price > 0 and not didPrice and (not nextPrice or nextPrice > price) then
            didPrice = true
            rows[#rows + 1] = { group = true,
                cells = { WHITE .. ns.Money(price, "raw") .. "|r" .. GOLD .. "  Your price|r", "", "" } }
        end
    end
    -- The two lines go in before the first listing that is dearer, the lower of the two first.
    local function marks(nextPrice)
        if breakEven and breakEven <= price then
            evenMark(nextPrice)
            priceMark(nextPrice)
        else
            priceMark(nextPrice)
            evenMark(nextPrice)
        end
    end
    for _, r in ipairs(market.rows) do
        -- A listing at exactly your price or your break-even carries that mark itself, on its own line.
        local tag = ""
        if price > 0 and r.price == price then didPrice, tag = true, tag .. GOLD .. "  Your price|r" end
        if breakEven and r.price == breakEven then didEven, tag = true, tag .. GOLD .. "  Your calculated break-even|r" end
        marks(r.price)
        total = total + r.qty
        local ahead = price > 0 and r.price <= price
        local under = breakEven ~= nil and r.price < breakEven
        if ahead then c.ahead, c.aheadListings = c.ahead + r.qty, c.aheadListings + 1 end
        if under then c.under, c.underListings = c.under + r.qty, c.underListings + 1 end
        local color = under and RED or (ahead and WHITE or GREY)
        -- (pick = the price a click on the line sets: exactly the line's price.)
        rows[#rows + 1] = { pick = r.price, group = tag ~= "", cells = {
            color .. ns.Money(r.price, "column") .. "|r" .. tag,
            color .. r.qty .. "|r" .. (r.mine > 0 and (GREY .. " +" .. r.mine .. " yours|r") or ""),
            color .. total .. "|r" } }
    end
    marks(nil)
    if #market.rows == 0 then
        rows[#rows + 1] = { cells = { GREY .. (market.note or "Nobody else lists it.") .. "|r", "", "" }, span = true }
    end
    return rows, c
end

--- How many units the other sellers list close to the lowest price (within 10% of it): what a new
--- post at the lowest price competes with.
function Post.Near(market)
    local rows = market and market.rows or {}
    if #rows == 0 then return 0 end
    local n, limit = 0, rows[1].price * 1.1
    for _, r in ipairs(rows) do
        if r.price <= limit then n = n + r.qty end
    end
    return n
end

Post.CONVERT_MIN_GAIN = 0.03    -- a smaller gain is not worth the clicks
Post.CONVERT_SURE_GAIN = 0.20   -- from this gain up, a crowded market does not hold the advice back
Post.CONVERT_ROOM = 60          -- a market with fewer units than this near its lowest price (counted as
                                -- lesser essences) is never "crowded"

--- An essence has two forms: three lesser combine into one greater, and one greater splits into three
--- lesser (a right-click in the bags, free). Which form is the better one to sell now?
--- It looks at the price in each form (1 copper under the lowest listing) and at how much is listed
--- close to that price in each form. Combining needs three in the bags.
--- @param bags number  how many of this form are in the bags
--- @param market table|nil, otherMarket table|nil  Post.Market of this form and of the other one
--- @return table|nil {
---   other (item ID of the other form), lesser (this one is the lesser form), mine (price each of this
---   form), same (what one of these sells for in the other form), gain (same - mine), pct (gain as a share),
---   near, otherNear (units listed close to the lowest price, in each form),
---   verdict = "convert" | "crowded" (the other form pays more, but far more is listed there) | "keep" }
---   nil when it does not apply: not an essence, a price is missing, or fewer than three to combine.
function Post.Convert(itemID, bags, market, otherMarket)
    local pair = Data.ESSENCE_PAIR[itemID]
    if not pair then return nil end
    local lesser = pair.factor < 1
    if lesser and (bags or 0) < 3 then return nil end
    local mine, other = Post.Suggest(itemID).price, Post.Suggest(pair.other).price
    if not (ns.db.prices[itemID] and ns.db.prices[pair.other]) or mine <= 0 or other <= 0 then return nil end
    local same = other * pair.factor
    local c = { other = pair.other, lesser = lesser, mine = mine, same = same, gain = same - mine,
        pct = (same - mine) / mine, near = Post.Near(market), otherNear = Post.Near(otherMarket) }
    -- Both markets counted in lesser essences, so they compare.
    local nearEq, otherEq = c.near * (lesser and 1 or 3), c.otherNear * (lesser and 3 or 1)
    if c.pct < Post.CONVERT_MIN_GAIN then
        c.verdict = "keep"
    elseif c.pct < Post.CONVERT_SURE_GAIN and otherEq > math.max(2 * nearEq, Post.CONVERT_ROOM) then
        c.verdict = "crowded"
    else
        c.verdict = "convert"
    end
    return c
end

--- The line of the Post window that says it.
function Post.ConvertText(itemID, bags, market, otherMarket)
    local c = Post.Convert(itemID, bags, market, otherMarket)
    if not c then return "" end
    local otherName = ns.MaterialName(c.other)
    local pct = math.floor(c.pct * 100 + 0.5)
    -- One line each: the verdict, the prices, how much is listed.
    local listed = string.format("\nTotal listed near the lowest price: %d there, %d here.", c.otherNear, c.near)
    if c.verdict == "keep" then
        return "|cff808080" .. otherName .. " does not pay more now: keep this form.|r"
    elseif c.verdict == "crowded" then
        return string.format("|cffffd100Keep this form.|r Far more is listed in the other one.\n%s pays a calculated +%d%%: a "
            .. "calculated %s against %s here.%s", otherName, pct, ns.Money(c.same * (c.lesser and 3 or 1), "calculated"),
            ns.Money(c.mine * (c.lesser and 3 or 1), "calculated"), listed)
    elseif c.lesser then
        return string.format("|cff40ff40Better: combine 3 into 1 %s (calculated gain +%d%%).|r Your %d make %d.\nOne sells for a "
            .. "calculated %s, three of these for a total of %s.%s", otherName, pct, bags, math.floor(bags / 3),
            ns.Money(c.same * 3, "calculated"), ns.Money(c.mine * 3, "calculated"), listed)
    end
    return string.format("|cff40ff40Better: split each into 3 %s (calculated gain +%d%%).|r\nThree sell for a total of %s, one of "
        .. "these for a calculated %s.%s", otherName, pct, ns.Money(c.same, "calculated"), ns.Money(c.mine, "calculated"),
        listed)
end

--- What a post brings: after the cut, and against your cost.
--- @return table { gross, net, cost (nil when unknown), profit (nil when unknown), deposit }
function Post.Outcome(itemID, quantity, unitPrice, duration)
    local gross = quantity * unitPrice
    local net = math.floor(gross * (1 - ns.Cut()) + 0.5)
    local avg = Ledger.AvgCost(ns.db.ledger, itemID)
    local cost = avg and math.floor(avg * quantity + 0.5) or nil
    local deposit
    if AH.CalculateCommodityDeposit then
        local ok, d = pcall(AH.CalculateCommodityDeposit, itemID, duration, quantity)
        if ok then deposit = d end
    end
    return { gross = gross, net = net, cost = cost, profit = cost and (net - cost) or nil, deposit = deposit }
end

--- The post on its way, or nil. One older than PENDING_WAIT got no answer and is dropped.
function Post.Pending()
    local p = Post.pending
    if p and GetTime() - p.t > PENDING_WAIT then
        Post.pending = nil
        ns.Log("WARN", "post", string.format("no answer for %dx %s", p.quantity, ns.MaterialName(p.itemID)),
            { item = p.itemID, qty = p.quantity, seconds = PENDING_WAIT })
        return nil
    end
    return p
end

--- Why the Post button cannot post now, or nil. (PostCommodity needs the click itself, so a post
--- cannot wait for a purchase and go out later: the button is off while one is on its way.)
function Post.Blocked()
    if not ns.Queue.open then return "The auction house is closed." end
    if ns.Scanner.Buying() then return "A purchase is on its way: Post comes back as soon as it is done." end
    if Post.Pending() then return "Your post is on its way." end
    return nil
end

--- Sends the post. Must run from a click. Returns true when the auction house took it,
--- "confirm" when it wants a second click (its low-price warning), or false and why.
function Post.Send(itemID, quantity, unitPrice, duration, confirmed)
    local blocked = Post.Blocked()
    if blocked then return false, blocked end
    if quantity < 1 or unitPrice < 1 then return false, "quantity and price must be at least 1" end
    local loc = Post.FindLocation(itemID)
    if not loc then return false, "none in your bags" end
    ns.NoteRequest("post")
    local ok, sent, needsConfirm = pcall(ns.Queue.PostCommodity, ns.MaterialName(itemID), confirmed, loc, duration,
        quantity, unitPrice)
    if ok and not sent then return false, needsConfirm end   -- (the auction house is busy: nothing sent)
    if not ok then
        needsConfirm = sent
        ns.Log("ERROR", "post", string.format("Lua error posting %s: %s", ns.MaterialName(itemID),
            tostring(needsConfirm)), { item = itemID, qty = quantity, each = unitPrice })
        return false, tostring(needsConfirm)
    end
    -- The low-price warning: nothing was posted, the game waits for the second click.
    if not confirmed and needsConfirm then
        ns.Log("INFO", "post", string.format("the auction house asks to confirm %dx %s at %s each", quantity,
            ns.MaterialName(itemID), ns.Money(unitPrice, "raw")), { item = itemID, qty = quantity, each = unitPrice })
        return "confirm"
    end
    local deposit = Post.Outcome(itemID, quantity, unitPrice, duration).deposit
    Post.pending = { itemID = itemID, quantity = quantity, unitPrice = unitPrice, t = GetTime(), deposit = deposit }
    ns.Gold.Expect("deposit", deposit and -deposit or nil, ns.MaterialName(itemID), 15, -1)
    if ns.Convert then ns.Convert.Busy() end
    ns.Log("INFO", "post", string.format("sent: %dx %s at %s each, duration %d%s", quantity, ns.MaterialName(itemID),
        ns.Money(unitPrice, "raw"), duration, confirmed and " (confirmed)" or ""), { item = itemID, qty = quantity,
        each = unitPrice, duration = duration, deposit = deposit, confirmed = confirmed and true or nil })
    return true
end

local d    -- the Sell tab's panel (in the Salvager Auction window), built with the window
local win  -- that window

--- Is the Sell tab on show?
function Post.Showing() return d ~= nil and ns.Auction.Shown("sell") end

ns.On("AUCTION_HOUSE_AUCTION_CREATED", function(auctionID)
    local p = Post.Pending()
    if not p then return end
    Post.pending = nil
    if auctionID then ns.Listings.NotePost(auctionID, p.itemID, p.quantity, p.unitPrice, p.deposit) end
    ns.Listings.Refresh(false, nil, true)   -- (one read after the post: the list has it now)
    ns.Print("posted %dx %s at %s each", p.quantity, ns.MaterialName(p.itemID), ns.Money(p.unitPrice, "raw"))
    ns.Log("INFO", "post", string.format("posted %dx %s at %s each%s", p.quantity, ns.MaterialName(p.itemID),
        ns.Money(p.unitPrice, "raw"), p.deposit and (", deposit " .. ns.Money(p.deposit, "raw")) or ""), { item = p.itemID,
        qty = p.quantity, each = p.unitPrice, deposit = p.deposit, auction = auctionID })
    if Post.Showing() and d.itemID == p.itemID then win:Hide() end
    ns.Fire("SALVAGER_LEDGER")
end)

local function postFailed(why)
    local p = Post.Pending()
    if not p then return end
    Post.pending = nil
    ns.Print("could not post %s (%s)", ns.MaterialName(p.itemID), why)
    ns.Log("ERROR", "post", string.format("failed: %s (%s)", ns.MaterialName(p.itemID), why), { item = p.itemID,
        qty = p.quantity, each = p.unitPrice })
end
ns.On("AUCTION_HOUSE_POST_ERROR", function() postFailed("the auction house refused it") end)
-- The auction house's one error event: ours only when the last request was a post.
ns.On("AUCTION_HOUSE_SHOW_ERROR", function(err)
    if ns.ErrorIs("post") then postFailed("auction house error " .. tostring(err)) end
end)

------------------------------------------------------------------ the window

local function durationLabels()
    return {
        _G.AUCTION_DURATION_ONE or DURATION_LABELS[1], _G.AUCTION_DURATION_TWO or DURATION_LABELS[2],
        _G.AUCTION_DURATION_THREE or DURATION_LABELS[3],
    }
end

local function quantityOf()
    return math.floor(tonumber(d.qty:GetText()) or 0)
end

--- The listings the Sell tab shows: the client's search when it holds one; else, not searched now (`stale`), the last
--- scan's lines (LastScan) with their age (`scanAge`); else none, with the note that says why (`note`). UI.md Data 1.
function Post.ShownMarket(itemID, live, stale)
    live = live or { rows = {}, units = 0, listings = 0 }
    if live.listings > 0 or not stale then return live end
    local e = ns.LastScan.Get(itemID)
    if not e then
        return { rows = {}, units = 0, listings = 0,
            note = "Not searched: open the auction house." }
    end
    local out = { rows = {}, units = 0, listings = 0, scanAge = ns.LastScan.Age(itemID) or 0, partial = e.partial }
    for _, l in ipairs(e.lines) do
        if (l.q or 0) > 0 then
            out.rows[#out.rows + 1] = { price = l.p, qty = l.q, mine = l.mine or 0 }
            out.units, out.listings = out.units + l.q, out.listings + 1
        end
    end
    if out.listings == 0 then out.note = "Nobody else listed it at the last scan." end
    return out
end

--- Fills the lines under the inputs from what is typed now.
local function recalc()
    if not d or not d.itemID or not Post.Showing() then return end
    local id, bags = d.itemID, Post.BagCount(d.itemID)
    local qty, price = quantityOf(), d.price:Get()
    local s = Post.Suggest(id)
    local o = Post.Outcome(id, qty, price, ns.db.settings.postDuration)
    d.bags:SetText("of " .. bags .. " in your bags")
    local skipped = 0
    for _, r in ipairs(s.skipped or {}) do skipped = skipped + r.qty end
    -- Now, or the last price known with its age (not searched now: the auction house is closed, nothing to post).
    -- (The listings on show and this line come from one search: the stored price, or the last scan when it is newer.)
    local market = Post.ShownMarket(id, d.market, d.stale)
    local age, lowest = ns.Prices.Age(id), s.lowest
    if market.scanAge and (not age or market.scanAge < age) then
        age, lowest = market.scanAge, market.rows[1] and market.rows[1].price or nil
    end
    d.lowest = lowest or false
    local lowLabel = d.stale and ("Lowest listing at the last scan" .. (age and (", " .. ns.LastScan.AgoText(age))
        or "") .. ": ") or "Lowest listing now: "
    -- Nobody else lists it: where the starting price comes from, or that none is known (the boxes are empty).
    local start = ""
    if not lowest then
        start = s.start and (". Starting price: " .. s.start .. ".") or ". No price known: type one."
    end
    d.lines[1]:SetText(lowLabel .. (lowest and ns.Money(lowest, "raw") or (d.stale and "none known" or "none listed"))
        .. start .. (skipped > 0 and string.format("  |cff808080(%d cheaper left out: too few)|r", skipped) or ""))
    d.lines[2]:SetText("Your calculated break-even: " .. (s.breakEven and ns.Money(s.breakEven, "calculated")
        or "|cff808080cost not known|r"))
    d.lines[3]:SetText(string.format("Net you get after the %d%% cut: ", math.floor(ns.Cut() * 100 + 0.5))
        .. ns.Money(o.net, "calculated"))
    if o.profit then
        d.lines[4]:SetText("Calculated profit: " .. (o.profit >= 0 and "|cff40ff40" or "|cffff4040")
            .. ns.Money(o.profit, "calculated") .. "|r")
    else
        d.lines[4]:SetText("Calculated profit: |cff808080cost not known|r")
    end
    d.lines[5]:SetText("Deposit: " .. (o.deposit and ns.Money(o.deposit, "raw") or "-") .. " (returned when it sells)")
    d.convert:SetText(Post.ConvertText(id, bags, d.market, d.otherMarket))
    if s.breakEven and price < s.breakEven then
        d.warn:SetText("|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:16|t Below your calculated break-even: a "
            .. "calculated loss of " .. ns.Money(s.breakEven - price, "calculated") .. " on each one.")
    else
        d.warn:SetText("")
    end
    -- The other sellers: how much is listed, how much of it sells before you, how much is under your cost.
    local rows, c = Post.MarketRows(market, price, s.breakEven)
    local function lines(n) return n == 1 and "1 price line" or (n .. " price lines") end
    -- (One fact a line, each no wider than the table under them: a long line made the window wider than its table,
    -- the sim's gate, 0.4.10. UI.md Tables 2.)
    local facts = {}
    if market.scanAge then
        facts[#facts + 1] = string.format("|cffffd100Others listed|r %d units in %s", market.units, lines(market.listings))
        facts[#facts + 1] = "|cff808080At the last scan, " .. ns.LastScan.AgoText(market.scanAge) .. "|r"
    elseif market.note then
        facts[#facts + 1] = "|cffffd100Others list|r |cff808080not known: not searched|r"
    else
        facts[#facts + 1] = string.format("|cffffd100Others list|r %d units in %s", market.units, lines(market.listings))
    end
    if market.partial then facts[#facts + 1] = "|cff808080The first results only.|r" end
    facts[#facts + 1] = string.format("|cffffd100Ahead of your price:|r %d units in %s", c.ahead, lines(c.aheadListings))
    if s.breakEven then
        facts[#facts + 1] = string.format("|cffffd100Under your calculated break-even:|r %d units in %s", c.under,
            lines(c.underListings))
    end
    for i, l in ipairs(d.marketLines) do l:SetText(facts[i] or "") end
    -- The table right under the facts on show (at least three lines' room, so it does not jump with each fact).
    local listTop = 22 + 16 * math.max(3, #facts) + 16
    d.list:SetPoint("TOPLEFT", d, "TOPLEFT", 382, -listTop)
    -- A click on a line sets the price to exactly that line's price (Undercut lowest is a button).
    for _, row in ipairs(rows) do
        if row.pick then
            row.onClick = function()
                d.price:Set(row.pick)
                d.confirm = false
                recalc()
            end
        end
    end
    d.list:SetSource(#rows, function(i) return rows[i] end)
    d.list:Refresh()
    -- The form at the left (its prose wraps in LEFT_W), the listings' table at the right as wide as its columns (SDD 120).
    -- (The self-check after the height fit below, not in FitTables: before it, a convert hint that wrapped to more
    -- lines lay under the window's old bottom and read as cut, seed 202 of the monkey.)
    win.checkLater = true
    W.FitTables(win, { d.list }, "sell")
    win.checkLater = nil
    -- (A line that grows past its width wraps: as tall as its lines, so the client never keeps it one line high and
    -- cuts it, and the ones under it move down: "Better: combine 3 into 1 Greater Nether " was cut, the client's
    -- self-check of 2026-11-29 06:29. As the Buy tab's form, UI.md Tables 2.)
    for _, l in ipairs({ d.lines[1], d.lines[2], d.lines[3], d.lines[4], d.lines[5], d.convert, d.warn }) do
        local h = (l:GetText() or "") == "" and 1 or math.ceil(tonumber((l:GetStringHeight())) or 12)
        if math.abs((tonumber((l:GetHeight())) or 0) - h) >= 1 then l:SetHeight(h) end
    end
    -- As tall as the form or the listings need (UI.md Tables 2: no spare room).
    local last = (d.warn:GetText() or "") ~= "" and d.warn or ((d.convert:GetText() or "") ~= "" and d.convert
        or d.lines[5])
    ns.Auction.FitHeight(d, last, #rows, listTop)
    W.CheckLayout(win, { d.list }, "sell")
    local evenWhy = s.breakEven == nil and "Your cost of it is not known: there is no break-even to set." or nil
    local lowWhy = not lowest and "No other seller's listing is known: there is nothing to undercut." or nil
    d.toEven.reason, d.toLowest.reason = evenWhy, lowWhy
    d.toEven:SetEnabled(evenWhy == nil)
    d.toLowest:SetEnabled(lowWhy == nil)
    local blocked = Post.Blocked()
    if not ns.Auction.CanSell(id) then
        blocked = "Post lists items sold by the unit (materials, the Arcane Salvager): this one is sold as single auctions."
    elseif not blocked and bags < 1 then
        blocked = "None in your bags."
    end
    -- The Duration is off where Post is, with its reason; not for a quantity or a price being typed.
    d.duration:SetEnabled(not blocked, blocked)
    if not blocked then
        if qty < 1 or qty > bags then blocked = string.format("Type a quantity from 1 to %d (in your bags).", bags)
        elseif price < 1 then blocked = "Set a price." end
    end
    d.post.reason = blocked
    d.post:SetEnabled(not blocked)
    d.post:SetText(d.confirm and "Confirm" or "Post")
end

--- Builds the Sell tab into the Salvager Auction window `w`, `top` px under its top (its tabs' row). @return table
--- { frame, footer, list, extraNeed, refresh, setItem } (AuctionWindow.lua)
function Post.BuildPanel(w, top)
    win = w
    -- (Its global name stays the old window's: the specs and the layout dump find it.)
    d = CreateFrame("Frame", "SalvagerPostFrame", w)
    d:SetPoint("TOPLEFT", w, "TOPLEFT", 0, -top)
    d:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 0, 0)
    d.itemID, d.stale, d.confirm, d.lowest = false, false, false, false   -- (nothing shown yet)

    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(28, 28)
    d.icon:SetPoint("TOPLEFT", d, "TOPLEFT", 16, -34)
    d.name = W.Label(d, "", "GameFontNormalLarge")
    d.name:SetPoint("LEFT", d.icon, "RIGHT", 8, 0)

    local qLabel = W.Label(d, "Quantity")
    qLabel:SetPoint("TOPLEFT", d, "TOPLEFT", 16, -76)
    d.qty = W.Edit(d, 56, true)
    d.qty:SetJustifyH("RIGHT")
    d.qty:SetTextInsets(2, 4, 0, 0)
    d.qty:SetPoint("LEFT", qLabel, "LEFT", 80, 0)
    d.qty:SetScript("OnTextChanged", function(_, user) if user then d.confirm = false recalc() end end)
    d.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    d.bags = W.Label(d, "", "GameFontHighlightSmall")
    d.bags:SetPoint("LEFT", d.qty, "RIGHT", 10, 0)

    local pLabel = W.Label(d, "Price each")
    pLabel:SetPoint("TOPLEFT", qLabel, "BOTTOMLEFT", 0, -16)
    d.price = W.Money(d, function() recalc() end)
    d.price:SetPoint("LEFT", pLabel, "LEFT", 74, 0)
    d.price.onTyping = function() d.confirm = false recalc() end

    local dLabel = W.Label(d, "Duration")
    dLabel:SetPoint("TOPLEFT", pLabel, "BOTTOMLEFT", 0, -16)
    local labels = durationLabels()
    -- (One of three: a row of radio buttons, as in the game's auction house, the user 2026-11-29; until 0.4.13 a
    -- one-choice dropdown, until 0.4.0 three check boxes.)
    d.duration = W.Radio(d, { { 1, labels[1] }, { 2, labels[2] }, { 3, labels[3] } },
        function() return ns.db.settings.postDuration end,
        function(v)
            ns.db.settings.postDuration = v
            d.confirm = false
            recalc()
        end, "How long the auction lasts: a longer one costs a larger deposit.", "Duration")
    d.duration:SetPoint("LEFT", dLabel, "LEFT", 76, 0)

    d.lines = {}
    -- Each line under the one before, as wide as the left column: a long line wraps and pushes the rest
    -- down, and never runs into the list on the right.
    for i = 1, 5 do
        local l = W.Label(d, "", "GameFontHighlightSmall")
        if i == 1 then
            l:SetPoint("TOPLEFT", dLabel, "BOTTOMLEFT", 0, -14)
        else
            l:SetPoint("TOPLEFT", d.lines[i - 1], "BOTTOMLEFT", 0, -4)
        end
        l:SetWidth(350)
        l:SetJustifyH("LEFT")
        d.lines[i] = l
    end
    -- An essence: is its other form (three lesser = one greater) worth more?
    d.convert = W.Label(d, "", "GameFontHighlightSmall")
    d.convert:SetPoint("TOPLEFT", d.lines[5], "BOTTOMLEFT", 0, -8)
    d.convert:SetWidth(350)
    d.convert:SetJustifyH("LEFT")
    d.warn = W.Label(d, "", "GameFontHighlightSmall")
    d.warn:SetPoint("TOPLEFT", d.convert, "BOTTOMLEFT", 0, -8)   -- (part of the form: the window fits its height)
    d.warn:SetTextColor(1, 0.3, 0.3)
    d.warn:SetWidth(350)
    d.warn:SetJustifyH("LEFT")

    -- On the right: the other sellers' listings, cheapest first, with your price and your break-even
    -- in their place among them.
    d.marketLines = {}
    for i = 1, 5 do
        local l = W.Label(d, "", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", d, "TOPLEFT", 384, -16 - i * 16)
        l:SetPoint("RIGHT", d, "RIGHT", -14, 0)
        l:SetJustifyH("LEFT")
        l:SetWordWrap(false)
        d.marketLines[i] = l
    end
    -- (Not sorted by a click: its order is the market's, cheapest first, "Units up to here" adds up in it and your
    -- price sits among them, UI.md Tables 10.)
    d.list = W.List(d, { rowHeight = 20, sort = false })
    d.list:SetColumns({
        { "Price each", 190, kind = "raw", help = { "Price each", "The other sellers' listings, cheapest first. The "
            .. "game shows the auctions of one price as one line. Red = under your calculated break-even. Grey = dearer "
            .. "than your price.\n\nClick a line to set your price to exactly that price." } },
        { "Units", 84, kind = "raw" },
        { "Total units up to here", 96, key = "Units up to here", kind = "calculated",
            formula = "the Units of this line and of every cheaper line, added up",
            help = { "Total units up to here", "How many units are listed at this price or "
            .. "cheaper. The number on the last line above \"Your price\" is what must sell before yours does." } },
    }, "post.market")
    d.list:SetPoint("TOPLEFT", d, "TOPLEFT", 382, -86)
    d.list.margin = 382 + 14   -- (the form at its left: 350 px of prose that wraps, a layout constant)
    local extraNeed = function()
        local most = 0
        for _, l in ipairs(d.marketLines) do most = math.max(most, tonumber((l:GetStringWidth())) or 0) end
        return math.ceil(384 + most + 14)
    end
    d.list:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -14, 44)
    -- The footer: at the left the two buttons that set the price, under the price; at the right end the main
    -- action, Post, then Close, the last one (UI.md Actions 5, Controls 7). A footer of the window itself (its width
    -- counts there, Widgets.ControlsWidth), shown with this tab.
    local footer = W.Bar(w, "footer"):PlaceBottom(8, 14, 14)
    d.footer = footer
    d.toLowest = W.Button(footer, "Undercut lowest", 120, function()
        -- (The lowest listing the Sell tab shows: its line and its table, Post.ShownMarket.)
        if d.lowest then d.price:Set(math.max(1, d.lowest - 1)) d.confirm = false recalc() end
    end, "Sets the price to 1 copper under the cheapest listing: yours sells first.")
    footer:Add(d.toLowest, 120)
    d.toEven = W.Button(footer, "Break-even", 100, function()
        local s = Post.Suggest(d.itemID)
        if s.breakEven then d.price:Set(s.breakEven) d.confirm = false recalc() end
    end, "Sets the price to your calculated break-even (your avg cost each / (1 - the cut)): no loss, but "
        .. "everything cheaper sells before yours.")
    footer:Add(d.toEven, 100, 6)
    W.ReasonTip(d.toLowest)
    W.ReasonTip(d.toEven)

    d.post = W.Button(footer, "Post", 100, function()
        local result, why = Post.Send(d.itemID, quantityOf(), d.price:Get(), ns.db.settings.postDuration, d.confirm)
        if result == "confirm" then
            d.confirm = true
            ns.Print("the auction house asks you to confirm this price: click Confirm")
            recalc()
        elseif result then
            -- The window closes when the auction house says the auction is created.
            recalc()
        else
            ns.Print("could not post: %s", tostring(why))
        end
    end)
    local close = W.Button(footer, "Close", 90, function() w:Hide() end)
    footer:AddRight(close, 90)
    footer:AddRight(d.post, 100)
    -- A switched-off Post button says why.
    d.post:SetMotionScriptsWhileDisabled(true)
    d.post:SetScript("OnEnter", function(self)
        if not self.reason then return end
        W.TipOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Post", 1, 1, 1)
        GameTooltip:AddLine(self.reason, 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    d.post:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- (A post not answered yet is no longer followed once the window is gone: AuctionWindow.lua.)
    d:Hide()
    footer:Hide()
    -- (The window shows another item: the tab takes it, with the last price, until its search comes.)
    local function setItem(itemID) if d.itemID ~= itemID then Post.Prepare(itemID, true) end end
    return { frame = d, footer = footer, list = d.list, extraNeed = extraNeed, refresh = recalc, setItem = setItem }
end

-- The Post button follows a purchase on its way, and a post that got no answer.
local lastBlocked
ns.OnTick(function()
    if not Post.Showing() then return end
    local blocked = Post.Blocked()
    if blocked ~= lastBlocked then
        lastBlocked = blocked
        recalc()
    end
end)

--- Fills the Sell tab for an item: the suggested price, the bags' count (`stale`: the price was not searched now).
function Post.Prepare(itemID, stale)
    ns.Auction.Frame()
    local s = Post.Suggest(itemID)
    d.itemID, d.stale, d.confirm = itemID, stale and true or false, false
    d.market, d.otherMarket = Post.Market(itemID), nil
    d.icon:SetTexture(W.IconOf(itemID))
    d.name:SetText(ns.MaterialName(itemID))
    d.qty:SetText(tostring(Post.BagCount(itemID)))
    d.price:Set(s.price)
    -- None known: the boxes empty (not 0 0 0), for the player to type it.
    if s.price < 1 then for _, b in ipairs(d.price.boxes) do b:SetText("") end end
    d.duration:Update()
end

local function show(itemID, stale)
    Post.Prepare(itemID, stale)
    ns.Auction.ShowTab(itemID, "sell")
    recalc()
end

--- The Post button of a material: gets its price now, then opens the Sell tab. Away from the auction house, or with
--- none in the bags, the tab opens at once with the last price, its Post button off with the reason.
function Post.Open(itemID)
    if not ns.Auction.Is(itemID) then return end
    if not (ns.Auction.CanSell(itemID) and ns.Queue.open and Post.BagCount(itemID) > 0) then show(itemID, true) return end
    if Post.loading[itemID] then return end
    Post.loading[itemID] = true
    ns.Log("DEBUG", "post", "getting the price of " .. ns.MaterialName(itemID), { item = itemID })
    ns.Fire("SALVAGER_LEDGER")
    ns.Prices.Refresh(itemID, function(ok)
        Post.loading[itemID] = nil
        if not ok then
            ns.Log("WARN", "post", string.format("no fresh price for %s, using the last one", ns.MaterialName(itemID)),
                { item = itemID })
        end
        show(itemID, not ok)
        ns.Fire("SALVAGER_LEDGER")
        -- An essence: get the price of its other form too, for the "combine or split" line.
        local pair = Data.ESSENCE_PAIR[itemID]
        if pair then
            ns.Prices.Refresh(pair.other, function(got)
                if Post.Showing() and d.itemID == itemID then
                    d.otherMarket = got and Post.Market(pair.other) or nil
                    recalc()
                end
            end)
        end
    end)
end

-- The tab stays open away from the auction house (its Post button off, with the reason).
ns.On("AUCTION_HOUSE_CLOSED", function()
    wipe(Post.loading)
    recalc()
end)
