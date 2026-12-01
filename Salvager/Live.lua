-- Salvager: the Live scan, what Play runs (SDD 122).
-- A round looks at a few targets (one browse each, sorted by price, page 1 and more only while it is under the buy
-- limit), searches only the gear that changed since its last search, makes the top deals current again, and rests,
-- so the auction house is free when the player clicks Buy. While deals it found wait in the list, no new look goes out
-- (the find life, SDD 137). Every message goes through the request gate (Queue.lua). If the auction house does not
-- return the looks in price order, the session falls back to the full rounds (Scanner.Scan).
local _, ns = ...

local AH = C_AuctionHouse
local Scanner = ns.Scanner

-- `seen`: per key, what its last search was made after (the look's price and quantity, the buy limit it used, its band);
-- `first`: the keys a settings change made worth a search, searched first in the next round (SDD 137);
-- `empty`: per target, its looks in a row with no listings; `skips`: its turns skipped since its last look;
-- `foundAt`: when a round last found new deals (they wait for the player for the find life).
-- `tsm`: TSM's hints for the order of work (TsmGear state, SDD 140), one per session.
local Live = { seen = {}, first = {}, empty = {}, skips = {}, rounds = 0, targets = 0, unsorted = false, split = {},
    cursor = 0, tsm = ns.TsmGear.New() }
ns.Live = Live

local LOOKS_PER_ROUND = 4     -- looks a round sends (round-robin over the targets): about 0.7 s of the lock each
local LOOK_PAGES = 3          -- most pages one look reads
-- Seconds a look (or its next page) gets for its answer, and the times it is asked again: a look with no page ends in
-- 2 x 2.5 s, then the gate's 1.5 s quiet, so its late page is not read as the next look's (SDD 137).
local LOOK_TIMEOUT = 2.5
local LOOK_RESENDS = 1
local EMPTY_RUN = 3           -- looks in a row with no listings after which a target is looked at less often
local EMPTY_EVERY = 4         -- such a target: looked at every this many of its turns (never dropped)
-- Seconds the deals a round found wait for the player before the next look (FFA's find life; the setting
-- `findLife`, SDD 137): no look goes out while they wait, so their searches stay current and a click buys at once.
local FIND_LIFE = 30
local REQ_BELOW = 8           -- a band's look asks for required levels from its lowest item level minus this
local REQ_TOP = 60            -- the highest required level: a band reaching it asks for no upper level
local ILVL_TOP = 100          -- (the item levels a band is looked at up to, for the open band 61+)
local NO_REQ_MAX = 1          -- the look for gear without a required level: required level up to this
local SORT_TOLERANCE = 0.01   -- share of a page's rows that may be out of price order
local SORT_MIN_BREAKS = 3     -- breaks a page may have whatever its size (a price can change between two pages)
local SEEN_MAX_AGE = 60       -- seconds after which a gear's deals are searched again, changed or not
local TOP_REFRESH = 3         -- top deals of the active sort made current after each round (Buy Top's next ones)
local ROUND_MAX = 40          -- seconds a round may take before it is ended (a safety net)
-- The rest after a round: the setting, and never less than this many times the round's length, so the auction house
-- is free about two thirds of the time whatever a round costs (2 / (1 + 2); the target is at least 60 %).
local REST_PER_ROUND = 2
Live.LOOKS_PER_ROUND, Live.TOP_REFRESH, Live.SEEN_MAX_AGE = LOOKS_PER_ROUND, TOP_REFRESH, SEEN_MAX_AGE

--- The find life in seconds (the setting `findLife`; 30 when not set).
local function findLife() return tonumber(ns.db.settings.findLife) or FIND_LIFE end

--- The deals waiting for the player: their number and the seconds they still wait, or nil. Deals a round found wait
--- the find life, while the Gear list shows any deal (the player buys them, or the time passes). Where the mouse is
--- plays no part (UI.md Actions 2).
function Live.Waiting()
    if not Live.foundAt or #Scanner.deals == 0 then return nil end
    local left = Live.foundAt + findLife() - GetTime()
    if left <= 0 then return nil end
    return #Scanner.deals, left
end

--- Seconds to rest before the next round: the setting, at least twice the last round, and while deals wait, until
--- their find life is over.
function Live.Rest()
    if Live.soon then   -- (the settings changed during the last round: the next one starts at once, SDD 137)
        Live.soon = nil
        return 0
    end
    local rest = math.max(ns.db.settings.liveInterval, (Live.last and (Live.last.busy or Live.last.seconds) or 0) * REST_PER_ROUND)
    local _, left = Live.Waiting()
    return math.max(rest, left or 0)
end


local SORTS = {
    { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false },
    { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false },
}

local round   -- the round in progress: { n, phase = "look"|"search", slice, index, look, ctx, sum, ... }

local function setState(s)
    Scanner.state = s
    ns.Fire("SALVAGER_SCAN")
end

--- Does Play run Live rounds this session? (No once a look came back out of price order.)
function Live.Usable() return not Live.unsorted end

--- Forgets what was searched: every gear is new to the next round (the Gear list was emptied).
function Live.Forget()
    wipe(Live.seen)
    wipe(Live.first)
    if Live.tsm then ns.TsmGear.Forget(Live.tsm) end
end

--- The filter changed (Scanner.Refilter, SDD 137). A key whose last search may have left out what the filter lets
--- through now (its buy limit is higher than that search's, or it has no shown deal while its cheapest listing is under
--- the limit), and the gear of the hidden deals the filter shows again whose search is stale (`stale`): searched
--- first in the next round, which starts at once. `f` = Scanner.FilterNow(); `changed` = the filter itself changed
--- (else only `stale` counts, and no round starts early). Returns the number of keys to search.
function Live.SettingsChanged(f, stale, changed)
    local shown = {}
    for _, d in ipairs(Scanner.deals) do shown[d.keyString] = true end
    local function want(k, key, quality, classID, ilvl, price, quantity)
        if not (key and f.classes[classID] and ilvl and ns.LevelAllowed(ilvl, classID)) then return nil end
        local band = Scanner.CurrentBand(quality, classID, ilvl, f.limits)
        if not band or price > band.limit or price < band.min then return nil end
        Live.first[k] = { key = key, keyString = k, net = band.net, limit = band.limit, min = band.min, ilvl = ilvl,
            quality = quality, classID = classID, margin = band.net - price, price = price, quantity = quantity or 0 }
        return band
    end
    local waiting = {}
    for _, c in pairs(Live.first) do waiting[#waiting + 1] = c end
    wipe(Live.first)
    for _, c in ipairs(waiting) do   -- (the ones still waiting take the new limits too)
        want(c.keyString, c.key, c.quality, c.classID, c.ilvl, c.price, c.quantity)
    end
    for k, s in pairs(changed and Live.seen or {}) do
        local band = s.key and Scanner.CurrentBand(s.quality, s.classID, s.ilvl, f.limits)
        if band and (band.limit > (s.limit or 0) or not shown[k])
            and want(k, s.key, s.quality, s.classID, s.ilvl, s.minPrice, s.quantity) then
            Live.seen[k] = nil
        end
    end
    for _, d in ipairs(stale or {}) do
        local c = Live.first[d.keyString]
        if not c or d.buyout < c.price then
            want(d.keyString, d.itemKey, d.quality, d.classID, d.ilvl, d.buyout, c and c.quantity)
            Live.seen[d.keyString] = nil
        end
    end
    local n = 0
    for _ in pairs(Live.first) do n = n + 1 end
    -- A round now, not after the rest: what the new filter lets through is searched at once.
    if changed and Scanner.LiveMode() and ns.Queue.open and not Scanner.paused then
        if round then
            Live.soon = true
        elseif Scanner.state == "idle" and not ns.Prices.scanning and not Live.afterPrices then
            Scanner.CancelNext()
            Scanner.StartCycle()
        end
    end
    return n
end

------------------------------------------------------------------ targets

--- The item levels of [lo, up] the level filter of the gear type `classID` lets through: the lowest and highest, or nil.
local function allowedRange(lo, up, classID)
    local a, b
    for ilvl = lo, math.min(up, ILVL_TOP) do
        if ns.LevelAllowed(ilvl, classID) then
            a = a or ilvl
            b = ilvl
        end
    end
    return a, b
end

--- The required levels a look asks for: `lo` = the lowest item level (nil: from 0, so gear without a required level is
--- in it), `hi` = the highest. The options' required-level filter narrows it. nil when nothing is left.
local function reqRange(lo, hi)
    local s = ns.db.settings
    local minL = lo and lo - REQ_BELOW > 1 and lo - REQ_BELOW or nil
    local maxL = hi and hi < REQ_TOP and hi or nil
    if s.minLevel > 0 then minL = math.max(minL or 0, s.minLevel) end
    if s.maxLevel > 0 then maxL = math.min(maxL or math.huge, s.maxLevel) end
    if minL and maxL and minL > maxL then return nil end
    return true, minL, maxL
end

--- Every target now: per quality and gear type one look over all its bands, or, once that needed a second page
--- (`Live.split`), one per band and one for gear without a required level.
local function buildTargets()
    local out = {}
    for _, pass in ipairs(Scanner.BuildPlan()) do
        local key = pass.quality .. ":" .. pass.classID
        local bands, top, lo, hi = {}, 0, nil, nil
        for _, b in ipairs(pass.bands) do
            local a, z = allowedRange(b.lo or 1, b.up, pass.classID)
            if a and not b.blocked and b.limit > 0 then
                bands[#bands + 1] = { band = b, lo = a, hi = z }
                top = math.max(top, b.limit)
                lo, hi = lo or a, z
            end
        end
        local function add(name, limit, minL, maxL)
            out[#out + 1] = { name = name, quality = pass.quality, classID = pass.classID, pass = pass,
                limit = limit, minLevel = minL, maxLevel = maxL, key = key }
        end
        if #bands > 0 and not Live.split[key] then
            local ok, minL, maxL = reqRange(nil, hi < ILVL_TOP and hi or nil)
            if ok then
                add(pass.name, top, minL, maxL)
                out[#out].merged = true
            end
        elseif #bands > 0 then

            for _, x in ipairs(bands) do
                local ok, minL, maxL = reqRange(x.lo, x.hi < ILVL_TOP and x.hi or nil)
                if ok then
                    add(string.format("%s %d-%s", pass.name, x.lo, x.hi < ILVL_TOP and tostring(x.hi) or "+"), x.band.limit,
                        minL, maxL)
                end
            end
            -- Gear with no required level (0 or 1) is in no band's look: one look for it, at the highest limit.
            local ok, minL, maxL = reqRange(nil, NO_REQ_MAX)
            if ok and ns.db.settings.minLevel <= NO_REQ_MAX then add(pass.name .. ", no level", top, minL, maxL) end
        end
    end
    return out
end
Live.BuildTargets = buildTargets

------------------------------------------------------------------ the round

-- The share of time the auction house was free for a click (ready, nothing of ours on its way), since the last round.
local clock = { total = 0, free = 0 }
local clockAt

local finishRound   -- (below)

--- The look ends. A look with no listings counts toward its target's run of empty looks (EMPTY_RUN).
local function endLook()
    local look = round.look
    if look then
        local name = look.target.name
        Live.empty[name] = look.got == 0 and (Live.empty[name] or 0) + 1 or nil
        -- TSM's hint (SDD 140c): the gear under its limit this look added.
        local added = {}
        for i = (look.candidatesFrom or 0) + 1, #round.ctx.candidates do added[#added + 1] = round.ctx.candidates[i] end
        ns.TsmGear.Looked(Live.tsm, look.target, round.n, added, round.valueOf)
    end
    round.look = nil
end

--- A look the auction house did not answer, after it was asked again: no listings, skipped this round. Said at DEBUG
--- (with what the client holds, to tell an empty browse from a lost one); the round's line counts it.
local function noPage(look)
    local t = look.target
    local held = AH.GetBrowseResults and AH.GetBrowseResults() or {}
    local full = AH.HasFullBrowseResults and AH.HasFullBrowseResults() or false
    ns.Log("DEBUG", "scan", string.format("live: the auction house did not answer the look at %s (asked again): no "
        .. "listings, skipped this round (in %.1fs; the client holds %d browse results, full %s, auction house %s)",
        t.name, GetTime() - look.startedAt, #held, tostring(full), Scanner.Ready() and "ready" or "busy"),
        { target = t.key, name = t.name, held = #held, full = full })
    round.skipped[#round.skipped + 1] = t.name
    endLook()
end

--- Sends the look (through the request gate) or, with `more`, asks for its next page.
local function sendLook(look, more)
    local t = look.target
    local mine = round
    local task = { kind = more and "more" or "browse", name = t.name, timeout = LOOK_TIMEOUT, retries = LOOK_RESENDS,
        onFail = function()
            if round ~= mine or round.look ~= look then return end
            if look.pages == 0 then return noPage(look) end
            ns.Log("DEBUG", "scan", string.format("live: no next page for the look at %s after page %d (asked again): "
                .. "the pages so far are used", t.name, look.pages), { target = t.key, pages = look.pages })
            endLook()
        end }
    if not more then
        local query = {
            searchString = "", sorts = SORTS,
            filters = { Scanner.QUALITY_FILTER[t.quality] },
            itemClassFilters = { { classID = t.classID } },
        }
        if t.minLevel then query.minLevel = t.minLevel end
        if t.maxLevel then query.maxLevel = t.maxLevel end
        look.query, task.query = query, query
    end
    look.task = task
    ns.Queue.Add(task)
end

--- The search phase: the gear under its limit that changed since its last search (new, cheaper, more of it, or its
--- deals older than SEEN_MAX_AGE); the best first, at most the setting's item checks.
local refreshTop   -- (below)
local function startSearches()
    round.phase = "search"
    setState("searching")
    local now = GetTime()
    local list, firsts = {}, {}
    for _, c in ipairs(round.ctx.candidates) do
        local s = Live.seen[c.keyString]
        if Live.first[c.keyString] then
            Live.first[c.keyString] = c   -- (this look's numbers are newer)
        elseif not s or c.price < s.minPrice or c.quantity > s.quantity or now - s.t >= SEEN_MAX_AGE then
            list[#list + 1] = c
        else
            round.unchanged = round.unchanged + 1
        end
    end
    for _, c in pairs(Live.first) do firsts[#firsts + 1] = c end
    local byReturn = ns.db.settings.dealSort == "return"
    local function better(a, b)
        if byReturn then return a.margin / math.max(1, a.price) > b.margin / math.max(1, b.price) end
        return a.margin > b.margin
    end
    table.sort(list, better)
    table.sort(firsts, better)
    -- The keys a settings change made worth a search go first (SDD 137); then the changed ones; at most the setting.
    for i = #firsts, 1, -1 do table.insert(list, 1, firsts[i]) end
    -- (TSM's hint, SDD 140b: gear TSM values far over its limit after the other gear, never left out for good.)
    local far, deferred
    list, far, deferred = ns.TsmGear.Searches(Live.tsm, list, ns.db.settings.maxChecks, round.valueOf, #firsts)
    round.tsmLast, round.tsmDeferred = far, deferred
    for _, c in ipairs(list) do Live.first[c.keyString] = nil end
    local mine = round
    local function done()
        if round ~= mine then return end
        mine.waiting = mine.waiting - 1
        ns.Fire("SALVAGER_DEALS")
        if mine.waiting <= 0 then
            if mine.phase == "search" then refreshTop() else finishRound() end
        end
    end
    round.searched = #list
    round.waiting = #list
    for _, c in ipairs(list) do
        round.searchedKeys[c.keyString] = true
        Scanner.CheckItem(c, c.key, function(task)
            Scanner.ReadAuctions(task)
            Live.seen[c.keyString] = { minPrice = c.price, quantity = c.quantity, t = GetTime(), limit = c.limit,
                key = c.key, net = c.net, ilvl = c.ilvl, quality = c.quality, classID = c.classID }
            done()
        end, done, false, true)
    end
    round.done = done
    if #list == 0 then refreshTop() end
end

--- After the searches: the top deals of the active sort whose search a look made stale are searched again, so Buy
--- Top's next ones buy with one click (SDD 105i, 122).
function refreshTop()
    round.phase = "refresh"
    Scanner.Sort()
    local keys, n = {}, 0
    for _, d in ipairs(Scanner.deals) do
        if n >= TOP_REFRESH then break end
        if not Scanner.InHand(d) and not keys[d.keyString] then
            keys[d.keyString] = true
            n = n + 1
            if not round.searchedKeys[d.keyString] and d.epoch and d.epoch < Scanner.browseEpoch then
                round.searchedKeys[d.keyString] = true
                round.waiting = round.waiting + 1
                local queued = Scanner.Recheck(d, false, { why = "one of the top " .. TOP_REFRESH .. " deals, a look came "
                    .. "after its search", onDone = round.done })
                if queued then round.refreshed = round.refreshed + 1 else round.waiting = round.waiting - 1 end
            end
        end
    end
    if round.waiting <= 0 then finishRound() end
end

--- Starts the next look of the round, or the searches after the last one.
-- Times a round searches Buy Top's gear again (a look made it stale, or the one before it was bought): one per look,
-- and a few more for the next ones after a purchase or a sold one.
local TOP_CHECKS = LOOKS_PER_ROUND + TOP_REFRESH

--- Buy Top's deal when a click on it could not buy at once: its search is stale (a look came after it, SDD 105a) and
--- the round will search it again (SDD 137k). nil otherwise.
local function staleTop()
    if not round or (round.topChecks or 0) >= TOP_CHECKS then return nil end
    local d = Scanner.BuyTopDeal()
    if not d or d.wait or d.buyNow or d.pending or not d.epoch or d.epoch >= Scanner.browseEpoch then return nil end
    return d
end

--- Is Buy Top's gear being made current by the round (Buy Top is off until then: its click would not buy)?
function Live.TopStale() return staleTop() ~= nil end

--- Between looks and in the searches: Buy Top's gear, stale, is searched again first, so a click on Buy Top in the
--- gate's click window buys at once (SDD 137k). True while that search is on its way (no next look meanwhile).
local function keepTopCurrent()
    if round.topWait then return true end
    if round.look then return false end   -- (no search between a look and its pages: a page would be dropped)
    local d = staleTop()
    if not d then return false end
    local mine = round
    round.topWait = true
    round.topChecks = (round.topChecks or 0) + 1
    local queued = Scanner.Recheck(d, false, { why = "Buy Top's gear, a look came after its search", urgent = true,
        onDone = function() if round == mine then round.topWait = nil end end })
    if not queued then
        round.topWait = nil
        return false
    end
    round.refreshed = round.refreshed + 1
    ns.Queue.Pump()   -- (sent now when the lock is open: no tick with a stale Buy Top lit)
    return true
end

local function nextLook()
    if keepTopCurrent() then return end
    round.index = round.index + 1
    local t = round.slice[round.index]
    if not t then return startSearches() end
    local pass = t.pass
    round.look = { target = t, got = 0, pages = 0, startedAt = GetTime(), candidatesFrom = #round.ctx.candidates,
        pass = { quality = t.quality, classID = t.classID, bands = pass.bands, top = pass.top, name = t.name, breaks = 0 } }
    round.looks = round.looks + 1
    sendLook(round.look)
    ns.Fire("SALVAGER_SCAN")
end

--- One Live round. `clear` = asked for by a click (Play): the Gear list starts empty.
function Live.Round(clear)
    if not ns.Queue.open or Scanner.state ~= "idle" or round then return end
    if not next(ns.db.prices) then ns.Print("scan material prices first") return end
    if clear then Scanner.ClearDeals() end
    local targets = buildTargets()
    Live.targets = #targets
    if #targets == 0 then
        ns.Log("WARN", "scan", "live: nothing to look at (no quality, gear type and level band with a buy limit above "
            .. "zero)")
        Scanner.ScheduleNext()
        return
    end
    -- TSM's hint (SDD 140c) orders the slice when a target is cold; else the round-robin, where a target whose last
    -- EMPTY_RUN looks had no listings takes every EMPTY_EVERY-th of its turns.
    local valueOf = ns.TsmGearValueOf()
    local slice = ns.TsmGear.Slice(Live.tsm, targets, LOOKS_PER_ROUND, Live.rounds + 1)
    if not slice then
        slice = {}
        local inSlice = {}
        for _ = 1, #targets * EMPTY_EVERY do
            if #slice >= LOOKS_PER_ROUND then break end
            Live.cursor = Live.cursor % #targets + 1
            local t = targets[Live.cursor]
            if inSlice[t.name] then break end   -- (round the list once: no target twice in a round)
            if (Live.empty[t.name] or 0) >= EMPTY_RUN and (Live.skips[t.name] or 0) < EMPTY_EVERY - 1 then
                Live.skips[t.name] = (Live.skips[t.name] or 0) + 1
            else
                Live.skips[t.name] = nil
                inSlice[t.name] = true
                slice[#slice + 1] = t
            end
        end
    end
    Scanner.NoteFilter()
    -- The gear in the list (and hidden by the filter), so a look that shows it dearer drops its rows that are sold.
    local dealKeys = {}
    for _, d in ipairs(Scanner.deals) do dealKeys[d.keyString] = true end
    for _, d in ipairs(Scanner.hidden) do dealKeys[d.keyString] = true end
    local before = {}   -- (the deals shown now: the ones the round adds are new, and wait for the player)
    for _, d in ipairs(Scanner.deals) do before[d.auctionID] = true end
    ns.Queue.TakeRound()
    round = { n = Live.rounds + 1, phase = "look", slice = slice, index = 0, startedAt = GetTime(),
        deadline = GetTime() + ROUND_MAX, ctx = { seen = {}, candidates = {} }, sum = Scanner.NewSum(), dealKeys = dealKeys,
        looks = 0, pages = 0, breaks = 0, rows = 0, searched = 0, unchanged = 0, refreshed = 0, sold = 0, waiting = 0,
        searchedKeys = {}, before = before, skipped = {}, valueOf = valueOf }
    Scanner.browsed = 0
    setState("looking")
    nextLook()
end

--- Rows of a gear whose cheapest auction now costs more than they do: those auctions are gone (sold).
local function dropSold(keyString, minPrice)
    for i = #Scanner.deals, 1, -1 do
        local d = Scanner.deals[i]
        if d.keyString == keyString and d.buyout < minPrice and not Scanner.InHand(d) then
            table.remove(Scanner.deals, i)
            round.sold = round.sold + 1
        end
    end
    Scanner.DropHidden(function(d) return d.keyString == keyString and d.buyout < minPrice end)
end

--- The looks came back out of price order: this session runs the full rounds (they read every page).
local function fallBack(look, breaks, rows, allowed)
    Live.unsorted = true
    ns.Log("WARN", "scan", string.format("live: browse not price-sorted (%s: %d breaks in %d rows, %d allowed): Play "
        .. "runs full rounds for the rest of this session", look.target.name, breaks, rows, allowed),
        { target = look.target.key, breaks = breaks, rows = rows, allowed = allowed })
    ns.Print("the auction house does not sort the listings by price: Play scans full rounds this session")
    round = nil
    setState("idle")
    if Scanner.auto then Scanner.Scan() end
end

--- One page of a look. `added` = the new rows (later pages); nil = read the list (first page).
local function onPage(added)
    local look = round and round.look
    -- (Only once its look or page went out: a late page of the look before is not this one's.)
    if not look or not (look.task and look.task.sentAt) then return end
    local list, from = added, 1
    if not list then
        list = AH.GetBrowseResults() or {}
        from = look.got + 1
        -- The same list again (the game repeats this event when item data arrives): nothing new.
        if #list < from and look.pages > 0 then return end
    end

    local pass, sum = look.pass, round.sum
    local before = pass.breaks
    for i = from, #list do
        local r = list[i]
        local ok, err = pcall(Scanner.Judge, r, pass, sum, round.ctx)
        if not ok then
            ns.Log("ERROR", "scan", string.format("Lua error judging listing %d of a look at %s: %s", i,
                look.target.name, tostring(err)), { target = look.target.key, listing = i })
        end
        if r.itemKey and r.minPrice and r.minPrice > 0 then
            local ks = ns.KeyString(r.itemKey)
            if round.dealKeys[ks] then dropSold(ks, r.minPrice) end
        end
    end
    local n = math.max(0, #list - from + 1)
    look.got, look.pages = look.got + n, look.pages + 1
    round.pages, round.rows = round.pages + 1, round.rows + n
    Scanner.browsed = sum.browsed
    local breaks = pass.breaks - before
    round.breaks = round.breaks + breaks
    -- The guard: a page out of price order (over a small tolerance) means the stop rule cannot hold.
    local allowed = math.max(SORT_MIN_BREAKS, math.floor(n * SORT_TOLERANCE))
    if breaks > allowed then return fallBack(look, breaks, n, allowed) end
    local last = list[#list]
    local lastPrice = last and last.minPrice
    if n == 0 or AH.HasFullBrowseResults() or not lastPrice or lastPrice > look.target.limit then
        endLook()
    elseif look.target.merged then
        -- One look for the whole quality and gear type is not enough: from the next round, one per band.
        Live.split[look.target.key] = true
        ns.Log("INFO", "scan", string.format("live: %s has more than a page under its buy limit: looked at per item "
            .. "level band from now on", look.target.name), { target = look.target.key })
        endLook()
    elseif look.pages >= LOOK_PAGES then
        ns.Log("DEBUG", "scan", string.format("live: %s still under its buy limit after %d pages: the rest waits for "
            .. "its next look", look.target.name, look.pages), { target = look.target.key, pages = look.pages })
        endLook()
    else
        sendLook(look, true)   -- (the next page, through the gate)
    end
    ns.Fire("SALVAGER_SCAN")
end

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() onPage(nil) end)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(added) onPage(type(added) == "table" and added or nil) end)

--- Another addon or window sent a browse: the looks' results are replaced; this round's looks end here.
function Live.ForeignBrowse()
    if not round or round.phase ~= "look" then return end
    ns.Log("WARN", "scan", "live round dropped: another addon or window started a browse")
    if round.look and round.look.task then ns.Queue.Cancel(round.look.task) end
    round = nil
    setState("idle")
    Scanner.ScheduleNext()
end

--- Ends the round in progress (Stop, the auction house closed). Its searches still answer; nothing waits for them.
function Live.Abort()
    round = nil
    Live.afterPrices = nil
end

-- A new session at the auction house: TSM's hints start again (SDD 140e).
ns.On("AUCTION_HOUSE_SHOW", function() Live.tsm = ns.TsmGear.New() end)

--- The material prices are old: scan them, then the Live round.
function Live.AfterPrices()
    Live.afterPrices = true
    ns.Prices.Scan()
end
ns.On("SALVAGER_PRICES_DONE", function()
    if not Live.afterPrices then return end
    Live.afterPrices = nil
    if Scanner.LiveMode() and Scanner.state == "idle" then Live.Round() end
end)

function finishRound(why)
    local r = round
    if not r then return end
    round = nil
    local now = GetTime()
    local secs = now - r.startedAt
    local held = 0
    for _, t in pairs(Scanner.holds) do held = held + t end
    wipe(Scanner.holds)
    Live.rounds = r.n
    -- (`busy`: the round less the player's click windows, for the rest after it: the auction house was free then.)
    Live.last = { seconds = secs, busy = secs - (r.gapS or 0), at = now }
    -- New deals (not shown when the round started) wait for the player: no look for the find life (SDD 137).
    local new = 0
    for _, d in ipairs(Scanner.deals) do if not r.before[d.auctionID] then new = new + 1 end end
    if new > 0 then Live.foundAt = now end
    local free = clock.total > 0 and math.floor(clock.free / clock.total * 100 + 0.5) or 100
    Scanner.CapTop()   -- (Show top: the list holds at most that many gear, BUG-02)
    local counts = ns.Queue.TakeRound()
    ns.Log("INFO", "scan", string.format("live round %d: %d looks of %d targets, %d pages, %d gear listings, %d breaks, "
        .. "%d under their limit, %d searched, %d unchanged (not searched), %d top deals searched again, %d sold rows "
        .. "gone, %d new deals, %d looks not answered, %.1fs%s; held for purchases total %.1fs; auction house free %d%% "
        .. "of the %.0fs since the last round (a calculated share); requests: %s%s", r.n, r.looks, Live.targets, r.pages, r.rows, r.breaks,
        #r.ctx.candidates, r.searched, r.unchanged, r.refreshed, r.sold, new, #r.skipped, secs,
        why and (" (" .. why .. ")") or "", held, free, clock.total, ns.Queue.CountText(counts) or "none",
        ((r.tsmLast or 0) + (r.tsmDeferred or 0)) > 0 and string.format("; %d put last on TSM's price, %d to come first "
            .. "next round", r.tsmLast or 0, r.tsmDeferred or 0) or ""),
        ns.Queue.CountFields(counts, { round = r.n, looks = r.looks, targets = Live.targets, pages = r.pages,
            rows = r.rows, breaks = r.breaks, candidates = #r.ctx.candidates, searched = r.searched,
            unchanged = r.unchanged, refreshed = r.refreshed, sold = r.sold, new = new, skipped = #r.skipped,
            seconds = math.floor(secs * 10 + 0.5) / 10, why = why, heldS = math.floor(held * 10 + 0.5) / 10,
            freePct = free, tsmLast = (r.tsmLast or 0) > 0 and r.tsmLast or nil,
            tsmDeferred = (r.tsmDeferred or 0) > 0 and r.tsmDeferred or nil }))
    if #r.skipped > 1 then
        ns.Log("INFO", "scan", string.format("live round %d: the auction house did not answer %d looks (asked again): "
            .. "no listings read for %s, they come again in a later round", r.n, #r.skipped,
            table.concat(r.skipped, ", ")), { round = r.n, skipped = #r.skipped })
    end
    clock.total, clock.free = 0, 0
    local sum = r.sum
    sum.seconds, sum.candidates, sum.live = secs, #r.ctx.candidates, true
    Scanner.summary = sum
    setState("idle")
    ns.Fire("SALVAGER_DEALS")
    Scanner.ScheduleNext()
end

--- The round's next step, each tick: the next look (the gate sends it), the safety net; and the clock of the time
--- the auction house was free. Deals that waited are bought (the list is empty): the next round comes sooner.
local function step()
    local now = GetTime()
    -- (The player's click window holds the round's messages: that time is the player's, SDD 137k.)
    if round and clockAt and ns.Queue.ClickGap() then
        round.deadline = round.deadline + (now - clockAt)
        round.gapS = (round.gapS or 0) + (now - clockAt)
    end
    if Scanner.auto then
        local dt = clockAt and now - clockAt or 0
        clock.total = clock.total + dt
        if Scanner.Ready() and ns.Queue.Pending() == 0 then clock.free = clock.free + dt end
    end
    clockAt = now
    if not round then
        if Live.foundAt and #Scanner.deals == 0 and Scanner.LiveMode() and Scanner.state == "idle" and Scanner.nextAt then
            Live.foundAt = nil   -- (nothing waits any more: the plain rest from now)
            Scanner.CancelNext()
            Scanner.ScheduleNext()
        end
        return
    end
    if Scanner.paused then
        round.deadline = now + ROUND_MAX
        return
    end
    if now > round.deadline then return finishRound("took over " .. ROUND_MAX .. "s, ended") end
    if keepTopCurrent() then return end
    if round.phase == "look" and not round.look then nextLook() end
end
ns.OnTick(step)

--- The status line of the Live scan: "Live: 20 targets, round 2.1 s, next in 6 s", "Live: 12 deals waiting, next look
--- in 24 s", or what the round does now. nil when Play is off.
function Live.Status()
    if not Scanner.auto then return nil end
    if Live.unsorted then return "Full rounds: browse not price-sorted" end
    local head = string.format("Live: %d target%s", Live.targets, Live.targets == 1 and "" or "s")
    if round then
        if round.phase == "look" then return string.format("%s, looking %d/%d", head, round.index, #round.slice) end
        return string.format("%s, searching %d", head, round.searched + round.refreshed)
    end
    local waiting = Live.Waiting()
    if waiting and Scanner.nextAt and Scanner.state == "idle" then
        return string.format("Live: %d deal%s waiting, next look in %d s", waiting, waiting == 1 and "" or "s",
            math.max(0, math.ceil(Scanner.nextAt - GetTime())))
    end
    local parts = { head }
    if Live.last then parts[#parts + 1] = string.format("round %.1f s", Live.last.seconds) end
    if Scanner.nextAt and Scanner.state == "idle" then
        parts[#parts + 1] = string.format("next in %d s", math.max(0, math.ceil(Scanner.nextAt - GetTime())))
    end
    return table.concat(parts, ", ")
end

--- (For the specs: the round in progress.)
function Live.Current() return round end
