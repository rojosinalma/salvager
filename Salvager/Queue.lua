-- Salvager: the request gate (SDD 137). The scans' auction house messages go through here, one at a time: item and
-- commodity searches, your auctions, the browses (the Live looks, the full scan's passes) and their next pages.
-- 1. One message in flight. The next one goes when the answer to the one before came (or its own clock ran out) and
--    the lock is open (IsThrottledMessageSystemReady). A lock shut for 1.2 s lets one message go anyway, then 2 s,
--    then 4 s, until it is seen open again (ForeverForge Auction's rule).
-- 2. Each message is complete on its answer event or on its own timeout; a late answer is still used; per kind a
--    number of tries. A refresh answered under 0.1 s is the client's cache, not an answer. An item the client holds
--    results for is refreshed, never searched again (a second SendSearchQuery never answers).
-- 3. In order: what the player clicked (a Post price, the search a Buy click needs), the scan's searches, then the
--    looks and browses.
-- 4. What the player clicks (a purchase, a commodity purchase's steps, a post, a cancel) is sent in the click, as the
--    game needs, by the gate's own functions (`Queue.PlaceBid`, ...), only with the lock open; the gate counts it and
--    holds the scan's messages until its answer or its clock.
-- 5. Counted per kind, per Live round and per session: sent, answered, timed out, asked again, dropped, given up.
--    A retry is never said to the player, and logged at DEBUG; a message given up for good is said once.
-- 6. The player's click window: while Buy Top's deal can be bought at once, the scan's messages wait CLICK_GAP after
--    the lock opens, so a Buy lights and one click buys (SDD 137k).
local _, ns = ...

local AH = C_AuctionHouse
-- `items`: waiting, in order; `flying`: the message sent and not answered yet (one at most); `current`: that one.
-- `clicks`: the player's messages sent and not answered yet (Queue.PlaceBid, ...).
local Queue = { items = {}, flying = {}, clicks = {}, current = nil, open = false, lost = 0, late = 0, session = {},
    round = {} }
ns.Queue = Queue

-- Seconds a search waits for its answer (one normally comes in about 0.3 s; while purchases are answered it can take
-- over 2 s: measured 2026-11-27 04:00-04:16, 14 of 20 searches sent again after 2 s were answered within 1 s of that).
local REPLY_TIMEOUT = 3
local MAX_TRIES = 2         -- times a search is sent again after no answer
local CACHE_GAP = 0.1       -- an answer this soon after a refresh is the client's cache
-- Messages out at once. The Live searches went 3 at a time until 0.4.3; the log of 2026-11-28 19:04-21:01 (about
-- 800 gear searches): 12 dropped by the auction house and 20 answered without their event. The lock reopens about
-- 0.7 s after a message and an answer comes in about 0.25 s, so one at a time costs next to nothing. (Only the search
-- a Buy click waits for may go past one in flight.)
local MAX_IN_FLIGHT = 1
Queue.MAX_IN_FLIGHT = MAX_IN_FLIGHT
local LOCK_FORCE = { 1.2, 2, 4 }   -- seconds of a shut lock before one message goes anyway: then backing off
-- Seconds after which a search whose results the client holds is taken as answered, its event or not (was 3 s).
local RESULTS_SEEN = 1
local DROP_WINDOW = 2       -- a "message dropped" this soon after ours is about ours
local DROP_RESENDS = 2      -- times a dropped message is sent again
local BROWSE_QUIET = 1.5    -- after a browse given up: no browse for this long, so its late page is not the next one's
-- The player's click window (SDD 137k): while the Gear list shows a deal that can be bought, the scan's messages wait
-- this long after the lock opens, so every Buy is lit for a moment and one click buys. The lock reopens 0.69-0.74 s
-- after a message; a click on a button that just lit takes a person about 0.25 s: twice that, so a click is not cut
-- off. (Sent at once in the event that opened the lock, nothing was ever clickable during a round: BUG-12, BUG-04.)
local CLICK_GAP = 0.5
Queue.CLICK_GAP = CLICK_GAP
local PRIO_CLICK, PRIO_SCAN, PRIO_BROWSE = 1, 2, 3

local COMMODITY_SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
local ITEM_SORTS = {
    { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false },
    { sortOrder = Enum.AuctionHouseSortOrder.Bid, reverseSort = false },
}

------------------------------------------------------------------ counts

local COUNTS = { "sent", "answered", "timedOut", "retried", "dropped", "givenUp", "late", "forced" }

--- Counts one event of a message kind ("browse", "more", "search", "owned", "buy"), for the round and the session.
function Queue.Count(kind, what)
    for _, s in ipairs({ Queue.session, Queue.round }) do
        local k = s[kind]
        if not k then
            k = {}
            for _, c in ipairs(COUNTS) do k[c] = 0 end
            s[kind] = k
        end
        k[what] = k[what] + 1
    end
end

local KIND_NAME = { more = "next page", buy = "purchase", commodity = "commodity price", confirm = "commodity purchase",
    cancelBuy = "commodity purchase cancelled", post = "post", cancel = "cancel" }

--- "browse 4 sent, 4 answered; search 10 sent, 9 answered, 1 timed out, 1 asked again" (nil: none).
function Queue.CountText(s)
    local parts = {}
    for _, kind in ipairs({ "browse", "more", "search", "owned", "buy", "commodity", "confirm", "cancelBuy", "post",
        "cancel" }) do
        local k = s[kind]
        if k and k.sent > 0 then
            local p = { string.format("%s %d sent, %d answered", KIND_NAME[kind] or kind, k.sent,
                k.answered) }
            for _, x in ipairs({ { "timedOut", "timed out" }, { "retried", "asked again" }, { "dropped", "dropped" },
                { "givenUp", "given up" }, { "late", "late" }, { "forced", "sent with the lock shut" } }) do
                if k[x[1]] > 0 then p[#p + 1] = k[x[1]] .. " " .. x[2] end
            end
            parts[#parts + 1] = table.concat(p, ", ")
        end
    end
    return #parts > 0 and table.concat(parts, "; ") or nil
end

--- The same as flat log fields: { searchSent = 10, searchAnswered = 9, ... } (only the counts above zero).
function Queue.CountFields(s, kv)
    kv = kv or {}
    for kind, k in pairs(s) do
        for _, c in ipairs(COUNTS) do
            if k[c] > 0 then kv[kind .. c:sub(1, 1):upper() .. c:sub(2)] = k[c] end
        end
    end
    return kv
end

--- The counts of the round so far, and a new round starts.
function Queue.TakeRound()
    local r = Queue.round
    Queue.round = {}
    return r
end

------------------------------------------------------------------ the lock

local shutSince, forced = nil, 0

--- Watches the lock while a message waits to go: since when it is shut.
local function watchLock()
    if not AH.IsThrottledMessageSystemReady or AH.IsThrottledMessageSystemReady() then
        shutSince, forced = nil, 0
        return true
    end
    shutSince = shutSince or GetTime()
    return false
end

--- May a message go now? The lock is open, or it was shut for the next step of LOCK_FORCE (one goes anyway).
local function lockOpen()
    if watchLock() then return true end
    local wait = LOCK_FORCE[math.min(forced + 1, #LOCK_FORCE)]
    if GetTime() - shutSince >= wait then
        forced = forced + 1
        shutSince = GetTime()
        return true, true
    end
    return false
end

------------------------------------------------------------------ the list

local function setCurrent() Queue.current = Queue.flying[#Queue.flying] end

--- The message is no longer in flight.
local function land(task)
    for i = #Queue.flying, 1, -1 do
        if Queue.flying[i] == task then table.remove(Queue.flying, i) end
    end
    setCurrent()
end

function ns.KeyString(key)
    return string.format("%d:%d:%d", key.itemID or 0, key.itemLevel or 0, key.itemSuffix or 0)
end

local function prio(t)
    if t.urgent or t.forBuy then return PRIO_CLICK end
    return (t.kind == "browse" or t.kind == "more") and PRIO_BROWSE or PRIO_SCAN
end

--- Puts a task in line: at the front of its priority (`front`), else after the others of its priority.
local function insert(task, front)
    local p = prio(task)
    local at = #Queue.items + 1
    for i, t in ipairs(Queue.items) do
        local q = prio(t)
        if q > p or (front and q == p) then
            at = i
            break
        end
    end
    table.insert(Queue.items, at, task)
end

local pump   -- (below)

------------------------------------------------------------------ the player's clicks

-- Seconds a clicked message holds the scan's messages without its answer (then it is let go, said at DEBUG). A
-- message with none here has no answer to wait for.
-- (A cancel has none: this client sends no event for it, and Listings holds the scan for it, SDD 77a.)
local CLICK_TIMEOUT = { buy = 3, commodity = 2, confirm = 3, post = 3 }
-- The events that answer each kind (the oldest one of that kind in flight).
local CLICK_ANSWERS = {
    AUCTION_HOUSE_PURCHASE_COMPLETED = { "buy" }, COMMODITY_PRICE_UPDATED = { "commodity" },
    COMMODITY_PRICE_UNAVAILABLE = { "commodity" }, COMMODITY_PURCHASE_SUCCEEDED = { "confirm" },
    COMMODITY_PURCHASE_FAILED = { "confirm" }, AUCTION_HOUSE_AUCTION_CREATED = { "post" },
    AUCTION_HOUSE_SHOW_ERROR = { "buy", "commodity", "confirm", "post" },
}

--- Notes a message the player clicked as sent: counted, and the scan's messages wait for its answer or its clock.
local function clicked(kind, name)
    Queue.Count(kind, "sent")
    if CLICK_TIMEOUT[kind] then
        Queue.clicks[#Queue.clicks + 1] = { kind = kind, name = name, sentAt = GetTime(), timeout = CLICK_TIMEOUT[kind] }
    end
end

local function lockReady() return not AH.IsThrottledMessageSystemReady or AH.IsThrottledMessageSystemReady() end
-- The click window: when the lock was last seen opening, and whether it was seen shut since.
local openAt, seenShut = nil, false
Queue.gapHolds, Queue.gapSeconds = 0, 0   -- times a message waited for the window, and the seconds it held
local gapCounted   -- (the opening whose hold is counted already)

local function watchOpen()
    if lockReady() then
        if seenShut then openAt, seenShut = GetTime(), false end
    else
        seenShut = true
    end
end

--- Can a click on Buy Top buy now: the deal it is for is shown, within the player's gold, and its search is current
--- (no browse since: a click on a stale one searches it first, SDD 105d)?
local function buyableShown()
    local S = ns.Scanner
    local d = S and S.BuyTopDeal and S.BuyTopDeal()
    if not d then return false end
    return d.epoch == nil or d.epoch >= (S.browseEpoch or 0)
end

--- Seconds the scan's messages still wait for the player's click window, or nil (SDD 137k).
function Queue.ClickGap()
    if not openAt or not lockReady() then return nil end
    local left = openAt + CLICK_GAP - GetTime()
    if left <= 0 or not buyableShown() then return nil end
    return left
end

local BUSY = "The auction house is answering a request: this is on again the moment it is ready."
Queue.BUSY = BUSY

-- The player's messages. Each is sent now, in the click (the game needs its hardware event, so none is ever held for
-- a later tick), and only with the lock open; else it is refused: false and BUSY (every Buy, Post and Cancel follows
-- the lock, UI.md Actions 2). `force`: the old automatic resend of a purchase (SDD 65), sent whatever the lock says.
-- `name` is for the log. Errors of the game's call go to the caller.

--- A purchase of one auction. Returns true, or false and why.
function Queue.PlaceBid(name, auctionID, amount, force)
    if not force and not lockReady() then return false, BUSY end
    clicked("buy", name)
    AH.PlaceBid(auctionID, amount)
    return true
end

--- A commodity purchase, step 1: asks for its price (COMMODITY_PRICE_UPDATED). Returns true, or false and why.
function Queue.StartCommoditiesPurchase(name, itemID, qty)
    if not lockReady() then return false, BUSY end
    clicked("commodity", name)
    AH.StartCommoditiesPurchase(itemID, qty)
    return true
end

--- A commodity purchase, step 2: confirms the price that came (in its event, not a click: never refused).
function Queue.ConfirmCommoditiesPurchase(name, itemID, qty)
    clicked("confirm", name)
    AH.ConfirmCommoditiesPurchase(itemID, qty)
    return true
end

--- Drops a commodity purchase that waits for its confirmation (no answer comes; never refused). pcall's results.
function Queue.CancelCommoditiesPurchase(name)
    clicked("cancelBuy", name)
    return pcall(AH.CancelCommoditiesPurchase)
end

--- Posts a commodity (`confirmed`: the second click after the low-price warning). Returns true and what the game's
--- call returned (true: it wants the second click), or false and why.
function Queue.PostCommodity(name, confirmed, loc, duration, quantity, unitPrice)
    if not lockReady() then return false, BUSY end
    clicked("post", name)
    if confirmed then return true, AH.ConfirmPostCommodity(loc, duration, quantity, unitPrice) end
    return true, AH.PostCommodity(loc, duration, quantity, unitPrice)
end

--- Cancels one of your auctions. Returns true, or false and why.
function Queue.CancelAuction(name, auctionID)
    if not lockReady() then return false, BUSY end
    clicked("cancel", name)
    AH.CancelAuction(auctionID)
    return true
end

--- Runs `fn(auctionID)` after every CancelAuction, the game's own windows' too (Listings: a cancel from elsewhere).
function Queue.OnCancelAuction(fn)
    if hooksecurefunc and AH and AH.CancelAuction then hooksecurefunc(AH, "CancelAuction", fn) end
end

local function clickAnswered(kinds)
    for i, c in ipairs(Queue.clicks) do
        for _, k in ipairs(kinds) do
            if c.kind == k then
                table.remove(Queue.clicks, i)
                Queue.Count(c.kind, "answered")
                return
            end
        end
    end
end
for event, kinds in pairs(CLICK_ANSWERS) do ns.On(event, function() clickAnswered(kinds) end) end

local function expireClicks(now)
    for i = #Queue.clicks, 1, -1 do
        local c = Queue.clicks[i]
        if now - c.sentAt >= c.timeout then
            table.remove(Queue.clicks, i)
            Queue.Count(c.kind, "timedOut")
            ns.Log("DEBUG", "search", string.format("no answer for the %s of %s in %ds: the scan goes on (the click's "
                .. "own rules say what became of it)", KIND_NAME[c.kind] or c.kind, tostring(c.name), c.timeout),
                { kind = c.kind, seconds = c.timeout })
        end
    end
end

--- Adds a message. A search: { commodity = itemID } or { itemKey = key } or { owned = true }; a browse:
--- { kind = "browse", query = ..., timeout = s, retries = n }; the next page: { kind = "more", timeout, retries }.
--- Plus onResult(task) and onFail(task). A search for the same thing as a queued one is not sent twice: the two become
--- one search, and both get its answer. (The same for one in flight that was sent after the last browse: a second
--- search of it would never answer.) With `urgent`, the task goes first and is sent even while the queue is paused
--- (something the player just clicked). A browse or a page goes out at once when the gate is free.
function Queue.Add(task, urgent)
    task.kind = task.kind or (task.owned and "owned") or "search"
    if task.kind == "search" and task.itemKey then
        local ks = ns.KeyString(task.itemKey)
        local browseAt = ns.Scanner and ns.Scanner.browseAt or -math.huge
        for _, t in ipairs(Queue.flying) do
            if t.itemKey and ns.KeyString(t.itemKey) == ks and (t.sentAt or 0) > browseAt then
                t.others = t.others or {}
                t.others[#t.others + 1] = task
                return
            end
        end
    end
    -- One read of your auctions at a time: a second one joins the read on its way (its answer is the list now),
    -- unless the list changed after that one was sent (`fresh`: a post created, a cancel asked); then it waits in
    -- line, where every later one joins it (SDD 137: 51 reads for 8 posts in 8 minutes, 2026-11-29).
    if task.owned and not task.fresh then
        for _, t in ipairs(Queue.flying) do
            if t.owned then
                t.others = t.others or {}
                t.others[#t.others + 1] = task
                return
            end
        end
    end
    if task.kind == "search" or task.kind == "owned" then
        for i, t in ipairs(Queue.items) do
            if (task.owned and t.owned) or (task.commodity and t.commodity == task.commodity)
                or (task.itemKey and t.itemKey and ns.KeyString(t.itemKey) == ns.KeyString(task.itemKey)) then
                if not urgent then
                    t.others = t.others or {}
                    t.others[#t.others + 1] = task
                    return
                end
                -- The urgent one takes the queued one's place at the front, and answers for it too.
                table.remove(Queue.items, i)
                task.others = t.others or {}
                t.others = nil
                table.insert(task.others, 1, t)
                break
            end
        end
    end
    if urgent then
        task.urgent = true
        table.insert(Queue.items, 1, task)
    else
        insert(task)
    end
    if task.kind == "browse" or task.kind == "more" then pump() end
end

--- Takes a message out of line (or out of flight: its answer is then not waited for). Its callbacks are not called.
function Queue.Cancel(task)
    for i = #Queue.items, 1, -1 do
        if Queue.items[i] == task then table.remove(Queue.items, i) end
    end
    land(task)
end

--- Drops the messages. With `keepUrgent`, the ones the player just clicked (a Post price) stay.
function Queue.Clear(keepUrgent)
    Queue.quietUntil = nil
    if not keepUrgent then wipe(Queue.clicks) end
    if not keepUrgent then
        wipe(Queue.items)
        wipe(Queue.flying)
        Queue.current = nil
        return
    end
    for i = #Queue.items, 1, -1 do
        if not Queue.items[i].urgent then table.remove(Queue.items, i) end
    end
    for i = #Queue.flying, 1, -1 do
        if not Queue.flying[i].urgent then table.remove(Queue.flying, i) end
    end
    setCurrent()
end

--- Holds the queue: nothing new goes out until resumed. An answer already on its way still counts.
function Queue.SetPaused(on)
    Queue.paused = on and true or false
    for _, t in ipairs(Queue.flying) do t.sentAt = GetTime() end
end

function Queue.Pending()
    return #Queue.items + #Queue.flying
end

local function describe(task)
    if task.owned then return "your auctions" end
    if task.kind == "browse" then return "browse " .. (task.name or "") end
    if task.kind == "more" then return "next page of " .. (task.name or "the browse") end
    return task.commodity and ("commodity " .. task.commodity) or ("item " .. ns.KeyString(task.itemKey))
end

Queue.Describe = describe

-- A message for a Log line (names, not IDs) and its fields.
local function named(task)
    if task.owned then return "your auctions" end
    if task.kind == "browse" then return "the look at " .. (task.name or "the gear") end
    if task.kind == "more" then return "the next page of " .. (task.name or "the browse") end
    if task.commodity then return ns.MaterialName(task.commodity) end
    return ns.LogItem(task.itemKey and task.itemKey.itemID)
end
local function fields(task, more)
    local kv = more or {}
    kv.kind = task.kind
    if task.commodity then kv.item = task.commodity
    elseif task.itemKey then kv.item, kv.key = task.itemKey.itemID, ns.KeyString(task.itemKey)
    elseif task.name then kv.target = task.name end
    return kv
end

local function send(task)
    task.sentAt = GetTime()
    task.refreshed = false
    if task.kind == "browse" then
        -- (Marked as ours: a browse of another addon or window ends the scan's looks, SDD 105a.)
        local ok, err = ns.Scanner.OurBrowse(function() AH.SendBrowseQuery(task.query) end)
        if not ok then error(err, 0) end
    elseif task.kind == "more" then
        task.rows = #(AH.GetBrowseResults() or {})
        AH.RequestMoreBrowseResults()
    elseif task.owned then
        AH.QueryOwnedAuctions({})
    elseif task.commodity then
        local key = AH.MakeItemKey(task.commodity, 0, 0, 0)
        if AH.HasSearchResults(key) then
            task.refreshed = true
            AH.RefreshCommoditySearchResults(task.commodity)
        else
            AH.SendSearchQuery(key, COMMODITY_SORTS, true)
        end
    else
        if AH.HasSearchResults(task.itemKey) then
            task.refreshed = true
            AH.RefreshItemSearchResults(task.itemKey)
        else
            AH.SendSearchQuery(task.itemKey, ITEM_SORTS, true)
        end
    end
end

local function triesOf(task)
    if task.once then return 0 end
    return task.retries or MAX_TRIES
end

local function finish(task, ok)
    if not task then return end
    land(task)
    if ok then
        Queue.Count(task.kind, "answered")
    else
        Queue.lost = Queue.lost + 1
        Queue.Count(task.kind, "timedOut")
        local waited = GetTime() - task.sentAt
        if (task.tries or 0) < triesOf(task) then
            task.tries = (task.tries or 0) + 1
            task.lateSince = task.sentAt   -- (its answer may still come before it is sent again: then it is used)
            Queue.Count(task.kind, "retried")
            ns.Log("DEBUG", "search", string.format("the auction house did not answer %s in %.1fs: asked again (%d of "
                .. "%d)", named(task), waited, task.tries, triesOf(task)), fields(task, {
                seconds = math.floor(waited * 10 + 0.5) / 10, try = task.tries }))
            -- Next in line: the item stays in its place among the best candidates.
            insert(task, true)
            return
        end
        Queue.Count(task.kind, "givenUp")
        if task.kind == "browse" or task.kind == "more" then
            Queue.quietUntil = GetTime() + BROWSE_QUIET
            -- (The look or the scan says it: one line per round, SDD 137.)
        else
            ns.Log("INFO", "search", string.format("the auction house did not answer %s (asked %d times): given up%s",
                named(task), (task.tries or 0) + 1, task.once and "" or ", the next round asks again"),
                fields(task, { tries = (task.tries or 0) + 1 }))
        end
    end
    -- The task, then the searches for the same thing that were merged into it.
    local all = { task }
    for _, other in ipairs(task.others or {}) do all[#all + 1] = other end
    for _, t in ipairs(all) do
        local fn
        if ok then fn = t.onResult else fn = t.onFail end
        if fn then
            local good, err = pcall(fn, t)
            if not good then
                ns.Print("search result error: %s", tostring(err))
                ns.Log("ERROR", "search", string.format("Lua error reading the answer for %s: %s", named(task),
                    tostring(err)), fields(task))
            end
        end
    end
end

--- Does the client hold results for this search now?
local function hasResults(task)
    if task.owned or task.kind ~= "search" then return false end
    if task.commodity then return (AH.GetNumCommoditySearchResults(task.commodity) or 0) > 0 end
    return AH.HasSearchResults(task.itemKey) and true or false
end

--- A message whose own clock ran out (or a search whose results are there without its event).
local function expire(task)
    if task.refreshed then
        -- A refresh that only gave the cached answer: use what the client has.
        Queue.late = Queue.late + 1
        ns.Log("DEBUG", "search", string.format("the refresh of %s got no new answer in %.0fs, using what the game "
            .. "holds", named(task), REPLY_TIMEOUT), fields(task, { seconds = REPLY_TIMEOUT }))
        finish(task, true)
    elseif hasResults(task) then
        -- The answer came, but not the event that announces it.
        Queue.late = Queue.late + 1
        ns.Log("DEBUG", "search", string.format("%s was answered without its event, using the results", named(task)),
            fields(task))
        finish(task, true)
    else
        finish(task, false)
    end
end

--- May this message go now (the gate free, the lock aside)?
local function allowed(t, gap)
    if Queue.paused and not t.urgent then return false end
    -- A search sent while the gear browse loads its pages makes the auction house drop a page: searches wait for the
    -- browse (and for the Live scan's looks), except one the player just asked for.
    local state = ns.Scanner and ns.Scanner.state
    if (t.kind == "search" or t.kind == "owned") and (state == "browsing" or state == "looking") and not t.urgent then
        return false
    end
    -- Buying first: while a purchase is on its way, waits or is offered, or Buy was clicked a moment ago, messages
    -- wait. Not the search a Buy click waits for (SDD 105).
    if ns.Scanner and ns.Scanner.Buying() and not t.forBuy then return false end
    -- (Not the read of your auctions: it is how a cancel is known, SDD 77a.)
    if ns.Listings and ns.Listings.Cancelling() and not t.owned then return false end
    -- A message the player clicked waits for its answer: only what the player asked for goes meanwhile.
    if #Queue.clicks > 0 and not (t.urgent or t.forBuy or t.owned) then return false end
    if (t.kind == "browse" or t.kind == "more") and GetTime() < (Queue.quietUntil or 0) then return false end
    -- The player's click window (SDD 137k): only what the player asked for goes in it.
    if gap and not (t.urgent or t.forBuy) then return false, true end
    return true
end

function pump()
    if not Queue.open then return end
    local now = GetTime()
    expireClicks(now)
    -- The message in flight on its own clock.
    for i = #Queue.flying, 1, -1 do
        local t = Queue.flying[i]
        local age = now - t.sentAt
        if age >= (t.timeout or REPLY_TIMEOUT) then
            expire(t)
        elseif not t.refreshed and age >= RESULTS_SEEN and hasResults(t) then
            expire(t)
        end
    end
    -- (The search a Buy click waits for goes past one message in flight: buying first, UI.md Actions 2.)
    watchOpen()
    local gap = Queue.ClickGap()
    local at, held
    for i, t in ipairs(Queue.items) do
        if #Queue.flying < MAX_IN_FLIGHT + (t.forBuy and 1 or 0) then
            local ok, byGap = allowed(t, gap)
            if ok then
                at = i
                break
            end
            held = held or byGap
        end
    end
    if held and not at and gapCounted ~= openAt then   -- (counted once per opening: the time it holds)
        gapCounted = openAt
        Queue.gapHolds = Queue.gapHolds + 1
        Queue.gapSeconds = Queue.gapSeconds + gap
    end
    if not at then   -- (nothing waits to go: the lock's shut time counts from when something does)
        shutSince = nil
        return
    end
    local open, force = lockOpen()
    if not open then return end
    local task = table.remove(Queue.items, at)
    task.lateSince = nil
    Queue.flying[#Queue.flying + 1] = task
    setCurrent()
    Queue.Count(task.kind, "sent")
    if force then
        Queue.Count(task.kind, "forced")
        ns.Log("DEBUG", "search", string.format("the lock stayed shut: %s sent anyway", named(task)), fields(task))
    end
    local ok, err = pcall(send, task)
    if not ok then
        ns.Print("search failed: %s", tostring(err))
        ns.Log("ERROR", "search", string.format("the request %s failed: %s", named(task), tostring(err)),
            fields(task))
        task.once = true
        finish(task, false)
    end
end
Queue.Pump = pump

local function answered(match)
    -- In flight: the one it answers.
    for _, t in ipairs(Queue.flying) do
        if match(t) then
            if t.refreshed and GetTime() - t.sentAt < CACHE_GAP then return end
            finish(t, true)
            return
        end
    end
    -- The late answer of a message that waits to be sent again: use it, and do not send it again.
    for i, t in ipairs(Queue.items) do
        if t.lateSince and match(t) then
            table.remove(Queue.items, i)
            local late = GetTime() - t.lateSince
            ns.Log("DEBUG", "search", string.format("the answer for %s came late (%.1fs), not sent again", named(t),
                late), fields(t, { seconds = math.floor(late * 10 + 0.5) / 10 }))
            Queue.late = Queue.late + 1
            Queue.Count(t.kind, "late")
            finish(t, true)
            return
        end
    end
end

local function commodityAnswer(itemID)
    answered(function(t) return t.commodity == itemID end)
end
local function itemAnswer(key)
    -- The answer must be for this very item key (item, level, suffix): "of the Bear" and "of the Eagle"
    -- share an item ID, and the answer for one is not the answer for the other. (An answer whose event
    -- does not match is still found by its results, a moment later.)
    answered(function(t)
        return t.itemKey and type(key) == "table" and t.itemKey.itemID == key.itemID
            and ((key.itemSuffix or 0) == (t.itemKey.itemSuffix or 0))
    end)
end
-- A browse page answers the browse; the next page answers "more" (ADDED, or the list grew). The game repeats
-- RESULTS_UPDATED when item data arrives: that is no answer to a next page.
local function browseAnswer(added)
    answered(function(t)
        if t.kind == "browse" then return true end
        return t.kind == "more" and (added or #(AH.GetBrowseResults() or {}) > (t.rows or 0))
    end)
end
ns.On("OWNED_AUCTIONS_UPDATED", function() answered(function(t) return t.owned end) end)
ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", commodityAnswer)
ns.On("COMMODITY_SEARCH_RESULTS_ADDED", commodityAnswer)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", itemAnswer)
ns.On("ITEM_SEARCH_RESULTS_ADDED", itemAnswer)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() browseAnswer(false) end)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function() browseAnswer(true) end)
ns.On("AUCTION_HOUSE_BROWSE_FAILURE", function()
    local t = Queue.current
    if t and (t.kind == "browse" or t.kind == "more") then
        t.once = true
        finish(t, false)
    end
end)
-- The auction house takes one message at a time from all addons together. When two arrive close to each other it
-- throws one away and says so, without saying which. If ours went out a moment ago, it is sent again as soon as the
-- lock opens (at most DROP_RESENDS times), instead of waiting for an answer that will not come; not a search when a
-- browse went out after it (then the drop may be the browse's).
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function()
    local task = Queue.current
    if not task or GetTime() - task.sentAt > DROP_WINDOW or (task.resends or 0) >= DROP_RESENDS then return end
    -- With a purchase on its way the dropped request may be the purchase: do not push more at it.
    if ns.Scanner and ns.Scanner.Buying() then return end
    if task.kind == "search" and ns.Scanner and ns.Scanner.browseAt and ns.Scanner.browseAt > task.sentAt then return end
    task.resends = (task.resends or 0) + 1
    Queue.dropped = (Queue.dropped or 0) + 1
    Queue.Count(task.kind, "dropped")
    ns.Log("DEBUG", "search", string.format("the auction house dropped %s (busy with another request): asked again "
        .. "(%d of %d)", named(task), task.resends, DROP_RESENDS), fields(task, { resend = task.resends }))
    land(task)
    insert(task, true)
end)
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() pump() end)

ns.On("AUCTION_HOUSE_SHOW", function()
    Queue.open = true
    ns.Log("INFO", "session", "auction house opened")
end)
ns.On("AUCTION_HOUSE_CLOSED", function()
    local text = Queue.CountText(Queue.session)
    if text then
        ns.Log("INFO", "search", "requests while the auction house was open: " .. text, Queue.CountFields(Queue.session))
    end
    Queue.session, Queue.round = {}, {}
    Queue.open = false
    Queue.paused = false
    Queue.Clear()
end)

ns.OnTick(pump)
