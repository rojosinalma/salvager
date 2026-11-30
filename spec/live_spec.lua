local wow = require("spec.wow")

-- The Live scan (SDD 122) against a small auction house that behaves as measured (FFA's numbers): the lock shuts for
-- 0.7 s after every request, an answer comes 0.2 s after it, a browse comes in pages of PAGE rows sorted by price then
-- name (or, for the fallback, in no order), and a purchase is answered after 0.3 s.
describe("The Live scan", function()
    local env, ns
    local PAGE, LOCK, ANSWER = 20, 0.7, 0.2
    local house, queue, served, bidsSeen, lockUntil, cursor, sorted, silent
    -- `muted(query)` true: that browse gets no page at all; `muteShuts`: and the lock stays shut until the next request.
    -- `dropEvery` n: every n-th request is dropped (THROTTLED_MESSAGE_DROPPED, no answer); `shutSends`: requests that
    -- arrived while the lock was shut.
    local muted, muteShuts, dropEvery, shutSends

    local function link(r) return string.format("|cnIQ%d:|Hitem:%d::::::::30:::::|h[%s]|h|r", r.quality, r.id, r.name) end
    local function key(r) return { itemID = r.id, itemLevel = r.ilvl, itemSuffix = 0 } end
    local function byID(id) for _, r in ipairs(house) do if r.id == id then return r end end end

    -- One gear in the house: `qty` auctions, the cheapest at `price`.
    local function add(id, ilvl, price, qty, classID)
        local r = { id = id, name = "Gear " .. id, quality = 2, classID = classID or 4, ilvl = ilvl,
            req = math.min(60, ilvl - 5), price = price, qty = qty or 1 }
        house[#house + 1] = r
        env.items[id] = { name = r.name, quality = 2, ilvl = ilvl, req = r.req, classID = r.classID }
        return r
    end

    local function matches(r, q)
        local quality = q.filters and q.filters[1] and q.filters[1] - 6
        local class = q.itemClassFilters and q.itemClassFilters[1] and q.itemClassFilters[1].classID
        return r.qty > 0 and (not quality or r.quality == quality) and (not class or r.classID == class)
            and r.req >= (q.minLevel or 0) and r.req <= (q.maxLevel or 999)
    end
    local function results(q)
        local list = {}
        for _, r in ipairs(house) do if matches(r, q) then list[#list + 1] = r end end
        if sorted then
            table.sort(list, function(a, b)
                if a.price ~= b.price then return a.price < b.price end
                return a.name < b.name
            end)
        else
            table.sort(list, function(a, b) return (a.id * 7919) % 101 < (b.id * 7919) % 101 end)   -- a fixed shuffle
        end
        return list
    end
    local function page()
        local out = {}
        for i = cursor.pos + 1, math.min(cursor.pos + PAGE, #cursor.list) do
            local r = cursor.list[i]
            out[#out + 1] = { itemKey = key(r), minPrice = r.price, totalQuantity = r.qty }
        end
        cursor.pos = cursor.pos + #out
        for _, x in ipairs(out) do cursor.shown[#cursor.shown + 1] = x end
        env.ah.browse = cursor.shown
        env.ah.fullBrowse = cursor.pos >= #cursor.list
        return out
    end
    local function answerSearch(k)
        local r = byID(k.itemID)
        local list = {}
        for j = 1, r and r.qty or 0 do
            list[j] = { auctionID = r.id * 10 + j, buyoutAmount = r.price + j - 1, itemLink = link(r) }
        end
        env.ah.itemResults[k.itemID] = list
        wow.fire(ns, "ITEM_SEARCH_RESULTS_UPDATED", k)
    end
    local function later(dt, fn) queue[#queue + 1] = { at = env.now + dt - 1e-6, fn = fn } end

    -- The auction house's side, after each tick: new requests shut the lock and get their answers later.
    local function serve()
        for i = served + 1, #env.ah.sent do
            local s = env.ah.sent[i]
            s.at = s.at or env.now
            if dropEvery and i % dropEvery == 0 then
                later(0.05, function() wow.fire(ns, "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") end)
            elseif s.kind == "browse" and muted and muted(s.query) then
                if muteShuts then lockUntil = math.huge end
            elseif s.kind == "browse" then
                local q = s.query
                later(ANSWER, function()
                    cursor = { list = results(q), pos = 0, shown = {} }
                    page()
                    wow.fire(ns, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
                end)
            elseif s.kind == "more" then
                later(ANSWER, function() wow.fire(ns, "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", page()) end)
            elseif s.kind == "search" or s.kind == "refreshI" then
                local k = s.key
                if not silent[k.itemID] then later(ANSWER, function() answerSearch(k) end) end
            end
        end
        served = #env.ah.sent
        for i = bidsSeen + 1, #env.ah.bids do
            local b = env.ah.bids[i]
            b.at = env.now
            env.ah.ready, lockUntil = false, env.now + LOCK
            later(0.3, function()
                local r = byID(math.floor(b.id / 10))
                if r then r.qty = r.qty - 1 end
                wow.fire(ns, "AUCTION_HOUSE_PURCHASE_COMPLETED", b.id)
            end)
        end
        bidsSeen = #env.ah.bids
        local due = {}
        for i = #queue, 1, -1 do
            if queue[i].at <= env.now then table.insert(due, 1, table.remove(queue, i)) end
        end
        for _, d in ipairs(due) do d.fn() end
        if not env.ah.ready and env.now >= lockUntil - 1e-6 then
            env.ah.ready = true
            wow.fire(ns, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
        end
    end
    local function run(seconds, each)
        for _ = 1, math.floor(seconds * 10 + 0.5) do
            wow.tick(ns, 0.1)
            serve()
            if each then each() end
        end
    end
    local function untilRound(n)
        for _ = 1, 3000 do
            if ns.Live.rounds >= n then return end
            run(0.1)
        end
        error("round " .. n .. " never ended")
    end
    local function sentSince(from, kind)
        local out = {}
        for i = from + 1, #env.ah.sent do
            local s = env.ah.sent[i]
            if not kind or s.kind == kind then out[#out + 1] = s end
        end
        return out
    end
    local function searches(from)
        local out = {}
        for _, s in ipairs(sentSince(from)) do
            if s.kind == "search" or s.kind == "refreshI" then out[#out + 1] = s end
        end
        return out
    end
    local function logged(text, from)
        for i = (from or 0) + 1, #ns.db.log do if ns.LogText(ns.db.log[i]):find(text, 1, true) then return ns.LogText(ns.db.log[i]) end end
    end
    local function roundLine(n) return logged("live round " .. n .. ":") end
    local function dealsOf(id)
        local n = 0
        for _, d in ipairs(ns.Scanner.deals) do if d.itemID == id then n = n + 1 end end
        return n
    end

    -- A new client and addon: Uncommon gear of the bands in `bands` (their upper item levels), armor unless `classes`.
    local function fresh(bands, classes)
        env = wow.install()
        house, queue, served, bidsSeen, lockUntil, cursor, sorted, silent = {}, {}, 0, 0, 0, nil, true, {}
        muted, muteShuts, dropEvery, shutSends = nil, nil, nil, 0
        -- The lock shuts the moment a message is sent (and a message sent while it is shut is counted).
        for _, name in ipairs({ "SendBrowseQuery", "RequestMoreBrowseResults", "SendSearchQuery", "RefreshItemSearchResults",
            "RefreshCommoditySearchResults", "QueryOwnedAuctions" }) do
            local api = _G.C_AuctionHouse
            local real = api[name]
            api[name] = function(...)
                if not env.ah.ready then shutSends = shutSends + 1 end
                real(...)
                env.ah.sent[#env.ah.sent].at = env.now
                env.ah.ready, lockUntil = false, env.now + LOCK
            end
        end
        ns = wow.loadAddon()
        for _, m in ipairs(ns.Data.MATERIALS) do env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 } end
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        local s = ns.db.settings
        s.priceRescan = 0
        local on, off = {}, {}
        for _, up in ipairs(bands) do on[up] = true end
        for _, b in ipairs(ns.LevelBands()) do off[b.up] = not on[b.up] or nil end
        wow.filters(ns, { gear = classes or "armor", minProfit = 0, minReturn = 0, levelBandsOff = off,
            qualities = { [2] = true, [3] = false, [4] = false } })
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = { p = 2000, units = 20, t = env.clock } end
        ns.db.buyResendBlocked = true   -- the game refuses a purchase without a click (SDD 74c)
    end
    -- The buy limit of Uncommon gear of the band that ends at `up`.
    local function limit(up, classID)
        for _, row in ipairs(ns.Limits()) do
            if row.quality == 2 and row.up == up then return (classID == 2 and row.weapon or row.armor).limit end
        end
    end

    after_each(function() if ns then ns.Scanner.Stop() end end)

    it("sends one look per target, sorted by price then name, reads on only while under the limit, stops at it", function()
        fresh({ 30 })
        local L = limit(30)
        assert.is_true(L > 100)
        for i = 1, 22 do add(500000 + i, 26 + i % 5, math.floor(L / 2) + i) end    -- 22 under the limit
        for i = 1, 8 do add(500100 + i, 26 + i % 5, L * 3 + i) end                 -- 8 over it
        ns.Scanner.Play()
        assert.are.equal("looking", ns.Scanner.state)
        untilRound(1)
        -- Round 1: one look over the whole quality and gear type; its first page is all under the limit, so it is
        -- looked at per band from now on.
        assert.are.equal(1, #sentSince(0, "browse"))
        assert.are.equal(0, #sentSince(0, "more"))
        assert.is_truthy(logged("looked at per item level band from now on"))
        local first = sentSince(0, "browse")[1].query
        assert.are.same({ 0, 1 }, { first.sorts[1].sortOrder, first.sorts[2].sortOrder })   -- Price, then Name
        assert.is_false(first.sorts[1].reverseSort)
        local from = #env.ah.sent
        untilRound(2)
        -- Round 2: the band's look and the look for gear without a required level: one each.
        local looks = sentSince(from, "browse")
        assert.are.equal(2, #looks)
        table.sort(looks, function(x, y) return x.query.maxLevel > y.query.maxLevel end)
        assert.are.equal(18, looks[1].query.minLevel)                -- item level 26 - 8
        assert.are.equal(30, looks[1].query.maxLevel)
        assert.are.equal(1, looks[2].query.maxLevel)                 -- no required level
        assert.is_nil(looks[2].query.minLevel)
        -- Page 1 of the band ends under the limit: page 2 is asked for; it ends over the limit: no page 3.
        assert.are.equal(1, #sentSince(from, "more"))
        assert.is_truthy(roundLine(2):find("2 looks of 2 targets, 3 pages, 30 gear listings, 0 breaks", 1, true))
        assert.are.equal("idle", ns.Scanner.state)
        -- (Its deals wait for the player: no look for the find life, SDD 137.)
        assert.is_truthy(ns.Live.Status():find("^Live: %d+ deals waiting, next look in %d+ s$"), ns.Live.Status())
    end)

    it("searches only the gear that is new, cheaper or more since its search; the rows of the others stay", function()
        fresh({ 30 })
        local L = limit(30)
        local a = add(500001, 28, math.floor(L / 2))
        local b = add(500002, 28, math.floor(L / 2) + 10)
        for i = 3, 5 do add(500000 + i, 28, math.floor(L / 2) + 20 * i) end
        for i = 1, 5 do add(500100 + i, 28, L * 2 + i) end
        ns.Scanner.Play()
        untilRound(1)
        assert.is_truthy(roundLine(1):find("5 under their limit, 5 searched, 0 unchanged", 1, true))
        assert.are.equal(5, #ns.Scanner.deals)
        local from = #env.ah.sent
        untilRound(2)
        assert.is_truthy(roundLine(2):find("5 under their limit, 0 searched, 5 unchanged", 1, true))
        -- (Only the top 3 deals are searched again, to be current for Buy Top: the other two are not.)
        assert.are.equal(3, #searches(from))
        assert.are.equal(5, #ns.Scanner.deals)                       -- every row stays
        a.price = a.price - 1                                        -- cheaper
        b.qty = 2                                                    -- more of it
        from = #env.ah.sent
        untilRound(3)
        assert.is_truthy(roundLine(3):find("2 searched, 3 unchanged", 1, true))
        local ids = {}
        for _, s in ipairs(searches(from)) do ids[s.key.itemID] = true end
        assert.is_true(ids[a.id] and ids[b.id])
        assert.are.equal(2, dealsOf(b.id))                           -- its second auction is listed now
        assert.are.equal(6, #ns.Scanner.deals)
    end)

    it("falls back to the full rounds, with a log line, when a look comes back out of price order", function()
        fresh({ 30 })
        sorted = false
        local L = limit(30)
        for i = 1, 30 do add(500000 + i, 28, L + 1000 * ((i * 37) % 30)) end
        ns.Scanner.Play()
        run(2)
        local line = logged("live: browse not price-sorted (Uncommon Armor: ")
        assert.is_truthy(line)
        assert.is_truthy(line:find("breaks in 20 rows, 3 allowed): Play runs full rounds for the rest of this session", 1,
            true))
        assert.is_false(ns.Live.Usable())
        assert.are_not.equal("idle", ns.Scanner.state)               -- the full round started at once
        local looks = sentSince(0, "browse")
        assert.are.equal(1, #looks[#looks].query.sorts)               -- its browse: by price only, every page
        assert.is_nil(looks[#looks].query.minLevel)
        assert.are.equal("Full rounds: browse not price-sorted", ns.Live.Status())
        for _ = 1, 600 do
            if ns.Scanner.state == "idle" then break end
            run(0.1)
        end
        assert.are.equal(1, #sentSince(0, "more"))                   -- every page, whatever the prices
        assert.are.equal(0, ns.Live.rounds)
    end)

    it("sends its searches one at a time, each the moment the lock opens after the answer before (SDD 137)", function()
        fresh({ 30 })
        local L = limit(30)
        for i = 1, 5 do add(500000 + i, 28, math.floor(L / 2) + i) end
        ns.Scanner.Play()
        for _ = 1, 100 do
            if ns.Scanner.state == "searching" then break end
            run(0.1)
        end
        assert.are.equal("searching", ns.Scanner.state)
        local from, most = #env.ah.sent, 0
        -- (While a deal can be bought, each waits the click window after the lock opens too, SDD 137k.)
        local gap = ns.Queue.CLICK_GAP
        run(4 + 4 * gap, function() most = math.max(most, #ns.Queue.flying) end)
        run(0.1)                                                     -- (the last one sent is served)
        assert.are.equal(1, most)                                    -- never two in flight
        local list = searches(from)
        assert.are.equal(5, #list)                                   -- all five: about one per opening of the lock
        for i = 2, #list do
            local dt = list[i].at - list[i - 1].at
            assert.is_true(dt >= LOCK - 1e-6)
            assert.is_true(dt <= LOCK + gap + 0.2 + 1e-6, "a search waited " .. dt .. " s")
        end
        untilRound(1)
        assert.are.equal(5, #ns.Scanner.deals)
    end)

    it("takes a search as answered when its results are there without its event, after 1 s, and uses a late one", function()
        fresh({ 30 })
        local L = limit(30)
        for i = 1, 3 do
            add(500000 + i, 28, math.floor(L / 2) + i)
            silent[500000 + i] = true                                -- no answer event for now
        end
        ns.Scanner.Play()
        for _ = 1, 100 do
            if #searches(0) >= 1 then break end
            run(0.1)
        end
        local first = searches(0)[1].key
        local r = byID(first.itemID)
        env.ah.itemResults[r.id] = { { auctionID = r.id * 10 + 1, buyoutAmount = r.price, itemLink = link(r) } }
        env.ah.hasResults[r.id] = true                               -- the results came, the event did not
        run(1.1)
        assert.are.equal(1, dealsOf(first.itemID))                   -- used after 1 s, not 3
        assert.is_truthy(logged("was answered without its event, using the results"))
        run(3.5)                                                     -- the second one's clock ran out: sent again
        local second = searches(0)[2].key
        silent = {}
        answerSearch(second)                                         -- its answer comes now, late
        assert.are.equal(1, dealsOf(second.itemID))                  -- used
        untilRound(1)
        assert.are.equal(3, #ns.Scanner.deals)
    end)

    it("leaves the auction house free at least 60 % of a simulated minute with typical data", function()
        fresh({ 30, 35, 40, 45, 50, 55, 60, 999 }, "both")
        local id = 600000
        for _, classID in ipairs({ 4, 2 }) do
            for _, up in ipairs({ 30, 35, 40, 45, 50, 55, 60, 999 }) do
                local L = limit(up, classID)
                local lo = up == 999 and 61 or up - 4
                for k = 1, 12 do
                    id = id + 1
                    add(id, lo + k % 5, k == 1 and math.floor(L * 0.6) or math.floor(L * (1.5 + k / 4)), 1, classID)
                end
            end
            for k = 1, 30 do id = id + 1 add(id, 18 + k % 7, 50 + k, 1, classID) end   -- cheap gear of the bands off
        end
        ns.Scanner.Play()
        local free, total = 0, 0
        run(60, function()
            total = total + 1
            if env.ah.ready and #queue == 0 then free = free + 1 end
        end)
        assert.is_true(free / total >= 0.6, string.format("free %.0f%%", free / total * 100))
        assert.is_true(ns.Live.rounds >= 3)
        assert.are.equal(18, ns.Live.targets)                        -- 8 bands and the no-level look, per gear type
        assert.is_truthy(logged("auction house free "))
    end)

    it("sends a Buy click during the rest at once, and no look for 3 s after it", function()
        fresh({ 30 })
        local L = limit(30)
        add(500001, 28, math.floor(L / 2))
        add(500002, 28, math.floor(L / 2) + 5)
        ns.Scanner.Play()
        untilRound(1)
        run(1)
        local deal = ns.Scanner.deals[1]
        assert.is_true(deal.epoch >= ns.Scanner.browseEpoch)          -- its search is current
        assert.is_true(env.ah.ready)
        -- Just before the next round would start.
        for _ = 1, 300 do
            if ns.Scanner.nextAt - env.now <= 0.3 then break end
            run(0.1)
        end
        local bids, from = #env.ah.bids, #env.ah.sent
        ns.Scanner.Buy(deal)
        assert.are.equal(bids + 1, #env.ah.bids)                     -- sent in the click
        local clickAt = env.now
        run(2.9)
        assert.are.equal(0, #sentSince(from, "browse"))              -- no look while the buying may go on
        local line = logged("; answered ")
        assert.is_truthy(line and line:find("s after the click, its search was current", 1, true))
        run(3)
        local looks = sentSince(from, "browse")
        assert.is_true(#looks >= 1)
        assert.is_true(looks[1].at - clickAt >= 3)
    end)

    it("searches the top 3 deals of the active sort again after a round, so Buy Top's next ones are current", function()
        fresh({ 30 })
        local L = limit(30)
        for i = 1, 5 do add(500000 + i, 28, math.floor(L / 2) + 10 * i) end
        ns.Scanner.Play()
        untilRound(1)
        local from = #env.ah.sent
        untilRound(2)
        local ids = {}
        for _, s in ipairs(searches(from)) do ids[#ids + 1] = s.key.itemID end
        table.sort(ids)
        assert.are.same({ 500001, 500002, 500003 }, ids)            -- the best three (cheapest of one band)
        assert.is_truthy(roundLine(2):find("3 top deals searched again", 1, true))
        assert.is_truthy(logged("again: one of the top 3 deals, a look came after its search"))
        for _, d in ipairs(ns.Scanner.deals) do
            local current = d.epoch >= ns.Scanner.browseEpoch
            assert.are.equal(d.itemID <= 500003, current)
        end
    end)

    it("leaves Scan once: Gear as it was: one browse by price, every page read", function()
        fresh({ 30 })
        local L = limit(30)
        for i = 1, 30 do add(500000 + i, 28, L * 2 + i) end         -- all over the limit
        ns.Scanner.Scan(true)
        assert.are.equal("browsing", ns.Scanner.state)
        for _ = 1, 600 do
            if ns.Scanner.state == "idle" then break end
            run(0.1)
        end
        local looks = sentSince(0, "browse")
        assert.are.equal(1, #looks)
        assert.are.equal(1, #looks[1].query.sorts)
        assert.is_nil(looks[1].query.minLevel)
        assert.are.equal(1, #sentSince(0, "more"))                   -- page 2 too, though page 1 was over the limit
        assert.are.equal(0, ns.Live.rounds)
    end)
    -- The user's report of 2026-11-28 (SDD 137): min return 0 %, then 20 % (the 16-17 % deals went), then 15 %: they
    -- did not come back.
    local function returnPrice(L0, pct) return math.floor(L0 / (1 + pct / 100)) end
    local function setReturn(pct)
        wow.filters(ns, { minReturn = pct })
        ns.Fire("SALVAGER_SETTINGS")
    end

    it("hides the deals a tighter filter leaves out and shows them again at once with a looser one, no request sent",
        function()
        fresh({ 30 })
        local L0 = limit(30)                                         -- min return 0 %: the limit is the value
        local a = add(500001, 28, returnPrice(L0, 16.5))             -- a return of 16.5 %
        local b = add(500002, 28, returnPrice(L0, 30))
        ns.Scanner.Play()
        untilRound(1)
        ns.Scanner.Stop()                                            -- (no round, so the searches stay current)
        assert.are.equal(1, dealsOf(a.id))
        assert.are.equal(1, dealsOf(b.id))
        local from = #env.ah.sent
        setReturn(20)
        assert.are.equal(0, dealsOf(a.id))                           -- hidden, not shown
        assert.are.equal(1, #ns.Scanner.hidden)
        assert.is_truthy(logged("settings changed: 1 deals hidden (over their buy limit now, kept), 0 shown again"))
        setReturn(15)
        assert.are.equal(1, dealsOf(a.id))                           -- back at once
        assert.are.equal(0, #ns.Scanner.hidden)
        assert.is_nil(ns.Scanner.deals[1].hidden)
        assert.are.equal(0, #sentSince(from))                        -- without a browse or a search
        assert.is_truthy(logged("0 deals hidden (over their buy limit now, kept), 1 shown again"))
    end)

    it("searches first, in a round that starts at once, the gear a looser filter lets through whose search is stale",
        function()
        fresh({ 30 })
        local L0 = limit(30)
        local a = add(500001, 28, returnPrice(L0, 16.5))
        add(500002, 28, returnPrice(L0, 30))
        for i = 3, 8 do add(500000 + i, 28, returnPrice(L0, 40) + i) end
        ns.Scanner.Play()
        untilRound(1)
        setReturn(20)
        assert.are.equal(0, dealsOf(a.id))
        run(0.2)
        assert.are.equal("looking", ns.Scanner.state)                -- a round at once, not after the rest
        untilRound(2)
        assert.is_true(ns.Scanner.hidden[1].epoch < ns.Scanner.browseEpoch)   -- a look came after its search
        local from = #env.ah.sent
        setReturn(15)
        assert.are.equal(0, dealsOf(a.id))                           -- stale: not shown before it is searched
        assert.is_truthy(logged("1 gear to search first"))
        run(0.2)
        assert.are.equal("looking", ns.Scanner.state)
        local logFrom = #ns.db.log
        untilRound(3)
        -- (Buy Top's gear, made stale by the look, goes before it: buying first, SDD 137k.)
        local top = {}
        for i = logFrom + 1, #ns.db.log do
            local r = ns.db.log[i]
            if r.msg:find("Buy Top's gear", 1, true) and r.kv and r.kv.key then top[r.kv.key] = true end
        end
        local list = {}
        for _, x in ipairs(searches(from)) do
            if not top[ns.KeyString(x.key)] then list[#list + 1] = x end
        end
        assert.are.equal(a.id, list[1].key.itemID)                   -- searched first
        assert.are.equal(1, dealsOf(a.id))                           -- and shown
        for _, d in ipairs(ns.Scanner.deals) do
            if d.itemID == a.id then assert.are.equal(ns.Scanner.browseEpoch, d.epoch) end   -- its search is current
        end
    end)

    it("never buys a deal the filter hides, from any button", function()
        fresh({ 30 })
        local L0 = limit(30)
        local a = add(500001, 28, returnPrice(L0, 16.5))
        ns.Scanner.Play()
        untilRound(1)
        ns.Scanner.Stop()
        run(4)
        local d = ns.Scanner.deals[1]
        assert.are.equal(a.id, d.itemID)
        setReturn(20)
        assert.is_true(d.hidden)
        local bids = #env.ah.bids
        ns.Scanner.Buy(d)                                            -- (a row or Buy Top that still points at it)
        ns.Scanner.Buy(d, true)
        assert.are.equal(bids, #env.ah.bids)
        assert.is_nil(ns.Scanner.Cheapest({ d }))
        assert.is_truthy(logged("the filter hides it now, nothing sent"))
        setReturn(15)
        ns.Scanner.Buy(d)                                            -- shown again: Buy buys
        assert.are.equal(bids + 1, #env.ah.bids)
    end)

    -- The request gate (SDD 137): one message at a time, only with the lock open; drops sent again without a word.
    local function warned(from)
        for i = (from or 0) + 1, #ns.db.log do
            local r = ns.db.log[i]
            if r.lvl == "WARN" or r.lvl == "ERROR" then return ns.LogText(r) end
        end
    end

    it("never sends a message while the lock is shut, sends the dropped ones again without a word, and ends its round",
        function()
        fresh({ 30 })
        local L = limit(30)
        for i = 1, 6 do add(500000 + i, 28, math.floor(L / 2) + i) end
        dropEvery = 4                                                -- every 4th request thrown away
        local chat = #env.chat
        ns.Scanner.Play()
        untilRound(1)
        assert.are.equal(0, shutSends)                               -- nothing ever went into a shut lock
        assert.are.equal(6, #ns.Scanner.deals)                       -- every deal found all the same
        assert.is_nil(warned())                                      -- no WARN for a request asked again
        assert.are.equal(chat, #env.chat)                            -- and nothing in the chat
        local line = roundLine(1)
        assert.is_truthy(line:find("; requests: browse ", 1, true), line)
        assert.is_truthy(line:find(" dropped", 1, true), line)        -- counted in the round's line
        for i = 2, #env.ah.sent do                                   -- one at a time: never two in one opening
            assert.is_true(env.ah.sent[i].at - env.ah.sent[i - 1].at >= LOCK - 1e-6)
        end
    end)

    it("sends no look while the deals a round found wait, says it in the status, and looks again after their time",
        function()
        fresh({ 30 })
        local L = limit(30)
        add(500001, 28, math.floor(L / 2))
        add(500002, 28, math.floor(L / 2) + 5)
        ns.db.settings.liveInterval = 3
        ns.Scanner.Play()
        untilRound(1)
        local endAt, from = env.now, #env.ah.sent
        run(20)
        assert.are.equal(0, #sentSince(from))                        -- no look, no search: the deals stay current
        assert.is_truthy(ns.Live.Status():find("^Live: 2 deals waiting, next look in %d+ s$"), ns.Live.Status())
        for _ = 1, 200 do
            if #sentSince(from, "browse") > 0 then break end
            run(0.1)
        end
        local look = sentSince(from, "browse")[1]
        assert.is_truthy(look)
        assert.is_true(look.at - endAt >= 30 - 0.2, tostring(look.at - endAt))   -- the find life (30 s)
        assert.is_true(look.at - endAt <= 31, tostring(look.at - endAt))
    end)

    it("looks again soon once the waiting deals are bought; a click while they wait buys at once", function()
        fresh({ 30 })
        local L = limit(30)
        add(500001, 28, math.floor(L / 2))
        ns.db.settings.liveInterval = 3
        ns.Scanner.Play()
        untilRound(1)
        run(2)
        local deal = ns.Scanner.deals[1]
        assert.is_true(deal.epoch >= ns.Scanner.browseEpoch)         -- no look since its search
        local bids, from = #env.ah.bids, #env.ah.sent
        ns.Scanner.Buy(deal)
        assert.are.equal(bids + 1, #env.ah.bids)                     -- one click: sent in the click
        local boughtAt = env.now
        for _ = 1, 150 do
            if #sentSince(from, "browse") > 0 then break end
            run(0.1)
        end
        local look = sentSince(from, "browse")[1]
        assert.is_truthy(look)
        assert.is_true(look.at - boughtAt < 8, tostring(look.at - boughtAt))   -- the rest, not the find life
    end)

    it("ends a look the auction house does not answer within two timeouts, quietly, and goes on to the next target",
        function()
        fresh({ 30 }, "both")
        local L = limit(30, 2)
        add(500001, 28, math.floor(L / 2), 1, 2)                     -- a weapon
        muted = function(q) return q.itemClassFilters[1].classID == 4 end   -- the armor look: no page at all
        ns.Scanner.Play()
        untilRound(1)
        local armor, weapons = {}, nil
        for _, x in ipairs(sentSince(0, "browse")) do
            if x.query.itemClassFilters[1].classID == 4 then armor[#armor + 1] = x.at else weapons = weapons or x.at end
        end
        assert.are.equal(2, #armor)                                  -- sent, then asked again once
        assert.is_true(weapons - armor[1] <= 7, tostring(weapons - armor[1]))   -- the next look within 7 s
        local said = logged("did not answer the look at Uncommon Armor (asked again): no listings, skipped this round")
        assert.is_truthy(said and said:find("DEBUG", 1, true), said)
        assert.is_nil(warned())
        assert.is_truthy(roundLine(1):find("2 looks of 2 targets", 1, true))
        assert.is_truthy(roundLine(1):find("1 looks not answered", 1, true))
        assert.are.equal(1, dealsOf(500001))
        assert.are.equal(1, ns.Live.empty["Uncommon Armor"])
    end)

    it("sends a look anyway when the lock stays shut 1.2 s, and says once a round when looks were not answered",
        function()
        fresh({ 30 }, "both")
        muted = function() return true end                           -- no look is answered
        muteShuts = true                                             -- and the lock stays shut after each
        ns.Scanner.Play()
        local t0 = env.now
        untilRound(1)
        assert.is_true(env.now - t0 < 20, tostring(env.now - t0))    -- never the 40 s guard
        assert.is_nil(roundLine(1):find("took over", 1, true))
        assert.is_truthy(logged("the auction house did not answer 2 looks (asked again): no listings read for"))
        assert.is_truthy(roundLine(1):find("sent with the lock shut", 1, true))
        assert.is_nil(warned())
    end)

    it("looks less often at a target whose looks found nothing three times in a row, never dropped", function()
        fresh({ 30 }, "both")
        local L = limit(30, 2)
        add(500001, 28, math.floor(L / 2), 1, 2)
        ns.db.settings.liveInterval = 1
        ns.db.settings.findLife = 1
        muted = function(q) return q.itemClassFilters[1].classID == 4 end
        ns.Scanner.Play()
        local function armorSends()
            local n = 0
            for _, x in ipairs(sentSince(0, "browse")) do
                if x.query.itemClassFilters[1].classID == 4 then n = n + 1 end
            end
            return n
        end
        untilRound(3)
        assert.are.equal(6, armorSends())                            -- one look a round, each sent twice
        assert.are.equal(3, ns.Live.empty["Uncommon Armor"])
        untilRound(11)
        local looks = (armorSends() - 6) / 2
        assert.is_true(looks >= 1 and looks <= 4, tostring(looks))  -- in 8 rounds: a few looks, not 8
    end)

    -- TSM's gear prices order the round's searches (SDD 140): far over the limit at TSM after the rest; without TSM
    -- the order is the Live scan's own.
    local function firstRoundSearches(withTsm)
        fresh({ 30 })
        local L = limit(30)
        for i = 1, 4 do add(500000 + i, 28, math.floor(L / 2) + i) end   -- best margin first: 1, 2, 3, 4
        ns.db.settings.maxChecks = 2
        ns.db.settings.tsmData = "missing"
        _G.TSM_API = withTsm and { GetCustomPriceValue = function(source, itemString)
            local id = tonumber(itemString:match("^i:(%d+)$"))
            if source == "DBMarket" and (id == 500001 or id == 500002) then return L * 10 end
        end } or nil
        ns.Scanner.Play()
        untilRound(1)
        _G.TSM_API = nil
        local ids = {}
        for _, x in ipairs(searches(0)) do ids[#ids + 1] = x.key.itemID end
        return ids
    end

    it("searches gear that TSM values far over its buy limit after the rest, and keeps the order without TSM",
        function()
        assert.are.same({ 500001, 500002 }, firstRoundSearches(false))   -- the item checks: the best two
        assert.is_nil(roundLine(1):find("TSM", 1, true))
        assert.are.same({ 500003, 500004 }, firstRoundSearches(true))    -- the two far over at TSM wait
        assert.is_truthy(roundLine(1):find("; 2 put last on TSM's price, 2 to come first next round", 1, true),
            roundLine(1))
        assert.is_true(ns.Live.tsm.deferred["500001:28:0"] ~= nil)       -- never left out: first in the next round
    end)
end)
