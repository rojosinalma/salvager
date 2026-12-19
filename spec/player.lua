-- A player at the keyboard, for spec/scenario_spec.lua and spec/monkey_spec.lua: a seeded world (an auction house with
-- a few hundred listings over the bands and qualities, the material market, mail, bags), the auction house's side of
-- every request (the lock, browse pages sorted by price then name, item and commodity searches, purchases, posts),
-- the clicks a player makes on what he sees (buttons, tabs, subtabs, column titles, dropdown rows, check boxes, rows,
-- edit boxes), /reload, and the invariants checked after each step. Everything runs on spec/wow.lua in layout mode.
local wow = require("spec.wow")
local layoutcheck = require("spec.layoutcheck")

local P = {}

------------------------------------------------------------------ a seeded random source (the same on every Lua)

function P.rng(seed)
    local s = (seed or 1) % 2147483647
    if s <= 0 then s = s + 2147483646 end
    local r = {}
    function r.next()
        s = (s * 16807) % 2147483647
        return s
    end
    --- r.int(a, b): a..b; r.int(n): 1..n
    function r.int(a, b)
        if not b then a, b = 1, a end
        return a + r.next() % (b - a + 1)
    end
    function r.float() return r.next() / 2147483647 end
    function r.pick(list) return list[r.int(#list)] end
    function r.chance(p) return r.float() < p end
    return r
end

------------------------------------------------------------------ the world

local World = {}
World.__index = World

local NOUNS = { "Boots", "Gloves", "Helm", "Belt", "Bracers", "Cloak", "Legguards", "Shoulders", "Robe", "Ring" }
local WEAPONS = { "Sword", "Axe", "Mace", "Dagger", "Staff", "Bow", "Wand", "Spear", "Hammer", "Blade" }
local SUFFIX = { "of the Bear", "of the Eagle", "of the Monkey", "of the Owl", "of the Tiger", "of Stamina",
    "of the Whale", "of Power", "" }
local QCOLOR = { [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" }

P.LOCK, P.ANSWER, P.PAGE = 0.7, 0.2, 50

--- The link of item `id` as the game writes it.
function World:link(id)
    local it = self.env.items[id]
    return string.format("|c%s|Hitem:%d::::::::60:::::|h[%s]|h|r", QCOLOR[it.quality] or "ffffffff", id, it.name)
end

-- Fields of the client's state that a /reload keeps (the world), and those it makes new.
local NEW_ON_RELOAD = { frames = true, timers = true, chat = true, tooltipCalls = true, popup = true }

--- A new world. opts: seed, fresh (a brand-new SalvagerDB: no prices, no history, no ledger), listings (how many gear
--- listings; 220), atAH (the auction house open at the start; true), noBuyoutEvery (one listing in N has no buyout).
function P.world(opts)
    opts = opts or {}
    local w = setmetatable({ opts = opts, rand = P.rng(opts.seed or 1), house = {}, byAuction = {}, queue = {},
        served = 0, bidsSeen = 0, postsSeen = 0, cancelsSeen = 0, buysSeen = 0, lockUntil = 0, nextAuction = 900000,
        mailQueue = {}, failBids = {}, sellOut = {}, closedByPlayer = {}, actions = {}, problems = {}, soft = {},
        counts = {}, nextID = 70001 }, World)
    w:boot(nil)
    w:seedMarket()
    if not opts.fresh then w:seed() end
    w:openAH(opts.atAH ~= false)
    return w
end

-- Every global the addon made: gone on a /reload, as in the client.
local function wipeGlobals()
    for k in pairs(_G) do
        if type(k) == "string" and k ~= "SalvagerDB" and k ~= "SalvagerBackup" and (k:find("^Salvager") or k:find("^SLASH_SALVAGER")) then
            _G[k] = nil
        end
    end
end

--- Starts the client and loads the addon on `db` (nil: a new SalvagerDB). The world (items, bags, mail, the auction
--- house's listings, gold) is kept from the client before.
function World:boot(db)
    local old = self.env
    wipeGlobals()
    local backup = _G.SalvagerBackup
    wow.closer = true   -- (stand-in gaps filled for these specs only: spec/wow.lua, at its end)
    local env = wow.install({ layout = true })
    wow.closer = nil
    _G.SalvagerBackup = old and backup or nil
    if old then
        for k, v in pairs(old) do if not NEW_ON_RELOAD[k] and k ~= "ah" then env[k] = v end end
        -- (The new client's C_AuctionHouse holds its own `ah`: the auction house's state goes into it.)
        for k, v in pairs(old.ah) do
            if not (k == "sent" or k == "bids" or k == "posts" or k == "cancels" or k == "commodityBuys") then env.ah[k] = v end
        end
        env.ah.ready = true
        self.served, self.bidsSeen, self.postsSeen, self.cancelsSeen, self.buysSeen = 0, 0, 0, 0, 0
        self.queue = {}
    else
        env.bagSize = { [0] = 16, [1] = 20, [2] = 20, [3] = 20, [4] = 20 }
        env.bagItems, env.bagLinks = {}, {}
        env.money = 50000000   -- 5000g
        env.cvars.autoLootDefault = true
    end
    self.env = env
    -- The lock shuts at the request, as in the client (not when the auction house's side reads it).
    for _, name in ipairs({ "SendSearchQuery", "SendBrowseQuery", "RequestMoreBrowseResults", "PlaceBid", "PostCommodity",
        "ConfirmPostCommodity", "RefreshCommoditySearchResults", "RefreshItemSearchResults", "QueryOwnedAuctions",
        "CancelAuction", "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase" }) do
        local fn = _G.C_AuctionHouse[name]
        _G.C_AuctionHouse[name] = function(...)
            if self.atAH then self:shut() end
            return fn(...)
        end
    end
    _G.SalvagerDB = db
    self.ns = wow.loadAddon()
    self.chatSeen = #env.chat
    self:fire("ADDON_LOADED", "Salvager")
    self:fire("PLAYER_ENTERING_WORLD", old == nil, old ~= nil)
    self:bagsChanged()
    if not old then
        for _, m in ipairs(self.ns.Data.MATERIALS) do
            env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7, commodity = true }
        end
    end
    self.atAH = false
    self:run(0.5)
end

function World:fire(event, ...)
    wow.fire(self.ns, event, ...)
end

--- Fills the world: material prices and history, the market, the auction house's gear, a ledger with purchases,
--- disenchants, posts and sales, mail and bags.
function World:seed()
    local ns, env = self.ns, self.env
    local s = ns.db.settings
    s.priceRescan = 0
    wow.filters(ns, { gear = "both", minProfit = 0, minReturn = 0, qualities = { [2] = true, [3] = true, [4] = true } })
    ns.db.buyResendBlocked = true   -- (the game refuses a purchase without a click, SDD 74c)
    for _, m in ipairs(ns.Data.MATERIALS) do
        local p = self.market[m.id]
        ns.db.prices[m.id] = { p = p, lo = math.floor(p * 0.9), units = 20, t = env.clock }
        -- (Five days of prices, each at another hour of the day: the Time of day chart has a line.)
        for d = 1, 5 do ns.History.Add(ns.db.history, m.id, env.clock - d * 79200, p + d * 7, p - d * 3, 100 + d) end
    end
    ns.Fire("SALVAGER_PRICES_DONE")
    self:makeHouse(self.opts.listings or 220)
    -- Some materials in the bags (to post).
    for i = 1, 6 do self:putInBags(ns.Data.MATERIALS[i].id, 10 + i) end
end

--- The material market (the auction house's commodities): every material at a price of its own.
function World:seedMarket()
    self.market = {}
    for i, m in ipairs(self.ns.Data.MATERIALS) do
        local p = 300 + (i * 977) % 40000
        self.market[m.id] = p
        self.env.ah.commodities[m.id] = { { unitPrice = p, quantity = 20 + i, numOwnerItems = 0 },
            { unitPrice = p + 50, quantity = 200, numOwnerItems = 0 } }
    end
end

--- The buy limit of gear of `quality`, `classID` and item level `ilvl` now (nil: no band).
function World:limit(quality, classID, ilvl)
    for _, row in ipairs(self.ns.Limits()) do
        if row.quality == quality and ilvl >= row.lo and ilvl <= row.up then
            local x = classID == self.ns.Data.CLASS_WEAPON and row.weapon or row.armor
            return x and not x.blocked and x.limit or nil
        end
    end
end

--- One piece of gear on the auction house: `n` auctions of it. Returns its entry.
function World:addGear(quality, classID, ilvl, price, n, opts)
    opts = opts or {}
    local r = self.rand
    local id = self.nextID
    self.nextID = id + 1
    local weapon = classID == self.ns.Data.CLASS_WEAPON
    local name = opts.name or ((weapon and WEAPONS or NOUNS)[r.int(10)] .. " " .. SUFFIX[r.int(#SUFFIX)] .. " " .. id)
    name = name:gsub("  ", " ")
    local req = opts.req or math.max(0, math.min(60, ilvl - 5))
    self.env.items[id] = { name = name, quality = quality, ilvl = opts.unknownLevel and nil or ilvl, req = req,
        classID = classID }
    local g = { id = id, name = name, quality = quality, classID = classID, ilvl = ilvl, req = req, auctions = {} }
    for j = 1, n do
        local a = { auctionID = self.nextAuction, buyout = (not opts.noBuyout) and (price + (j - 1) * 13) or nil,
            bid = math.floor(price * 0.8), gear = g }
        self.nextAuction = self.nextAuction + 1
        g.auctions[#g.auctions + 1] = a
        self.byAuction[a.auctionID] = a
    end
    self.house[#self.house + 1] = g
    return g
end

--- `n` gear listings over every quality, gear type and band: about a third under their limit, the rest over it.
function World:makeHouse(n)
    local r, D = self.rand, self.ns.Data
    local made, tries = 0, 0
    while made < n and tries < 50 * n do
        tries = tries + 1
        local quality = r.pick({ 2, 2, 2, 2, 3, 3, 4 })
        local classID = r.chance(0.5) and D.CLASS_ARMOR or D.CLASS_WEAPON
        local ilvl = r.int(6, 63)
        local lim = self:limit(quality, classID, ilvl)
        if lim and lim > 50 then
            local f = r.pick({ 0.3, 0.5, 0.7, 0.9, 1.2, 1.6, 2.5, 4 })
            local count = r.pick({ 1, 1, 1, 2, 3 })
            local noBuyout = self.opts.noBuyoutEvery and made % self.opts.noBuyoutEvery == 0
            self:addGear(quality, classID, ilvl, math.max(1, math.floor(lim * f)), count, { noBuyout = noBuyout })
            made = made + count
        end
    end
end

------------------------------------------------------------------ bags

local function slots(env)
    local out = {}
    for b = 0, 4 do for s = 1, env.bagSize[b] or 0 do out[#out + 1] = { b, s } end end
    return out
end

--- Recounts the free slots and the counts per item from the bag slots.
function World:recount()
    local env = self.env
    local free, counts = {}, {}
    for b = 0, 4 do free[b] = env.bagSize[b] or 0 end
    for key, id in pairs(env.bagItems) do
        local b = tonumber(key:match("^(%d+):"))
        free[b] = free[b] - 1
        counts[id] = (counts[id] or 0) + (self.stack and self.stack[key] or 1)
    end
    env.bagFree = free
    env.bags = counts
end

function World:bagsChanged()
    self:recount()
    self:fire("BAG_UPDATE_DELAYED")
end

--- Puts `qty` of item `id` in the bags (materials stack in one slot). False when no slot is free.
function World:putInBags(id, qty)
    local env = self.env
    self.stack = self.stack or {}
    local material = self.ns.Data.MATERIAL_BY_ID[id]
    if material then
        for key, x in pairs(env.bagItems) do
            if x == id then self.stack[key] = (self.stack[key] or 1) + (qty or 1) self:bagsChanged() return true end
        end
    end
    for _, sl in ipairs(slots(env)) do
        local key = sl[1] .. ":" .. sl[2]
        if not env.bagItems[key] then
            env.bagItems[key] = id
            env.bagLinks[key] = env.items[id] and self:link(id) or nil
            self.stack[key] = material and (qty or 1) or nil
            if not material and (qty or 1) > 1 then self:recount() return self:putInBags(id, qty - 1) end
            self:bagsChanged()
            return true
        end
    end
    return false
end

--- Takes `qty` of item `id` from the bags (a slot of gear, or units of a material).
function World:takeFromBags(id, qty, key)
    local env = self.env
    qty = qty or 1
    for k, x in pairs(env.bagItems) do
        if x == id and (not key or k == key) then
            local have = self.stack and self.stack[k] or 1
            if have > qty then self.stack[k] = have - qty
            else env.bagItems[k], env.bagLinks[k] = nil, nil if self.stack then self.stack[k] = nil end end
            self:bagsChanged()
            return true
        end
    end
    return false
end

--- Fills every free slot with a junk item (0 free bag slots).
function World:fillBags()
    local env = self.env
    env.items[99001] = { name = "Linen Scrap", quality = 1, ilvl = 1, classID = 15 }
    for _, sl in ipairs(slots(env)) do
        local key = sl[1] .. ":" .. sl[2]
        if not env.bagItems[key] then env.bagItems[key] = 99001 end
    end
    self:bagsChanged()
end

function World:emptyJunk()
    for k, x in pairs(self.env.bagItems) do if x == 99001 then self.env.bagItems[k] = nil end end
    self:bagsChanged()
end

------------------------------------------------------------------ the auction house's side

function World:openAH(on)
    if on == false then return end
    self.atAH = true
    self:fire("AUCTION_HOUSE_SHOW")
    self:run(0.3)
end

function World:closeAH()
    self.atAH = false
    self:fire("AUCTION_HOUSE_CLOSED")
    self:run(0.2)
end

local function later(w, dt, fn) w.queue[#w.queue + 1] = { at = w.env.now + dt - 1e-6, fn = fn } end

function World.matches(_, g, q)
    local quality = q.filters and q.filters[1] and q.filters[1] - 6
    local class = q.itemClassFilters and q.itemClassFilters[1] and q.itemClassFilters[1].classID
    if #g.auctions == 0 then return false end
    return (not quality or g.quality == quality) and (not class or g.classID == class)
        and g.req >= (q.minLevel or 0) and g.req <= (q.maxLevel or 999)
end

local function minPrice(g)
    local lo
    for _, a in ipairs(g.auctions) do
        local p = a.buyout or a.bid
        if not lo or p < lo then lo = p end
    end
    return lo
end

function World:page()
    local c = self.cursor
    local out = {}
    for i = c.pos + 1, math.min(c.pos + P.PAGE, #c.list) do
        local g = c.list[i]
        out[#out + 1] = { itemKey = { itemID = g.id, itemLevel = g.ilvl, itemSuffix = 0 }, minPrice = minPrice(g),
            totalQuantity = #g.auctions }
    end
    c.pos = c.pos + #out
    for _, x in ipairs(out) do c.shown[#c.shown + 1] = x end
    self.env.ah.browse = c.shown
    self.env.ah.fullBrowse = c.pos >= #c.list
    self.env.ah.query = nil   -- (the rows are this browse's already)
    return out
end

local function gearOf(w, id) for _, g in ipairs(w.house) do if g.id == id then return g end end end

function World:answerSearch(key)
    local env = self.env
    if self.ns.Data.MATERIAL_BY_ID[key.itemID] then
        self:fire("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID)
        return
    end
    local g = gearOf(self, key.itemID)
    local list = {}
    for _, a in ipairs(g and g.auctions or {}) do
        list[#list + 1] = { auctionID = a.auctionID, buyoutAmount = a.buyout, bidAmount = a.bid, itemLink = self:link(g.id),
            containsOwnerItem = false, quantity = 1 }
    end
    env.ah.itemResults[key.itemID] = list
    self:fire("ITEM_SEARCH_RESULTS_UPDATED", key)
end

--- The mail for a won auction comes `delay` seconds later (nil: when World:deliver() runs).
function World:won(a, paid)
    local g = a.gear
    self.mailQueue[#self.mailQueue + 1] = { sender = "Auction House", subject = "Auction won: " .. g.name,
        link = self:link(g.id), invoice = { "buyer", g.name, "Seller", paid, paid, 0, 0, 0, 0, 0, 1 } }
end

function World:shut() self.env.ah.ready, self.lockUntil = false, self.env.now + P.LOCK end

--- One pass of the auction house: answers what was sent since the last pass, opens the lock when its time is up.
function World:serve()
    local env, ah = self.env, self.env.ah
    if not self.atAH then
        self.served, self.bidsSeen, self.postsSeen = #ah.sent, #ah.bids, #ah.posts
        return
    end
    for i = self.served + 1, #ah.sent do
        local s = ah.sent[i]
        self:shut()
        if s.kind == "browse" then
            local q = s.query
            later(self, P.ANSWER, function()
                local list = {}
                for _, g in ipairs(self.house) do if self:matches(g, q) then list[#list + 1] = g end end
                table.sort(list, function(a, b)
                    local pa, pb = minPrice(a), minPrice(b)
                    if pa ~= pb then return pa < pb end
                    return a.name < b.name
                end)
                self.cursor = { list = list, pos = 0, shown = {} }
                self:page()
                self:fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
            end)
        elseif s.kind == "more" then
            later(self, P.ANSWER, function()
                if self.cursor then self:fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", self:page()) end
            end)
        elseif s.kind == "search" or s.kind == "refreshI" then
            local k = s.key
            if not self.silent then later(self, P.ANSWER, function() self:answerSearch(k) end) end
        elseif s.kind == "refreshC" then
            local id = s.id
            later(self, P.ANSWER, function() self:fire("COMMODITY_SEARCH_RESULTS_UPDATED", id) end)
        end
    end
    self.served = #ah.sent
    for i = self.bidsSeen + 1, #ah.bids do
        local b = ah.bids[i]
        self:shut()
        later(self, 0.3, function()
            local a = self.byAuction[b.id]
            if a and not self.failBids[b.id] and env.money >= b.amount then
                for k, x in ipairs(a.gear.auctions) do if x == a then table.remove(a.gear.auctions, k) break end end
                self.byAuction[b.id] = nil
                env.money = env.money - b.amount
                self:won(a, b.amount)
                self:fire("AUCTION_HOUSE_PURCHASE_COMPLETED", b.id)
                self:fire("PLAYER_MONEY")
            else
                self:fire("AUCTION_HOUSE_SHOW_ERROR", 2)
            end
        end)
    end
    self.bidsSeen = #ah.bids
    for i = self.postsSeen + 1, #ah.posts do
        local p = ah.posts[i]
        self:shut()
        if not (ah.needsConfirm and not p.confirmed) then
            later(self, 0.2, function()
                local key = p.loc and (p.loc.bag .. ":" .. p.loc.slot)
                local id = key and env.bagItems[key]
                if not id then self:fire("AUCTION_HOUSE_POST_ERROR") return end
                self:takeFromBags(id, p.quantity, key)
                local aid = self.nextAuction
                self.nextAuction = aid + 1
                env.money = env.money - (p.quantity * 3)
                ah.owned[#ah.owned + 1] = { auctionID = aid, itemKey = { itemID = id }, quantity = p.quantity,
                    status = 0, timeLeftSeconds = 172800, buyoutAmount = p.unitPrice }
                self:fire("AUCTION_HOUSE_AUCTION_CREATED", aid)
                self:fire("PLAYER_MONEY")
            end)
        end
    end
    self.postsSeen = #ah.posts
    local due = {}
    for i = #self.queue, 1, -1 do
        if self.queue[i].at <= env.now then table.insert(due, 1, table.remove(self.queue, i)) end
    end
    for _, d in ipairs(due) do d.fn() end
    if not ah.ready and env.now >= self.lockUntil - 1e-6 and not self.busy then
        ah.ready = true
        self:fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    end
end

--- The client's layout at the end of a frame: every frame whose size changed since the last one (its anchors moved,
--- its parent was sized) gets its OnSizeChanged, as in the client. (The stand-in runs it only for a size set.)
function World:layoutPass()
    local env = self.env
    if self.sizedFrames ~= env.frames or self.sizedCount ~= #env.frames then
        self.sizedFrames, self.sizedCount, self.watched = env.frames, #env.frames, {}
        for _, f in ipairs(env.frames) do if f.scripts.OnSizeChanged then self.watched[#self.watched + 1] = f end end
    end
    for _ = 1, 3 do
        local any = false
        for _, f in ipairs(self.watched) do
            if f:IsVisible() then
                local w, h = tonumber((f:GetWidth())) or 0, tonumber((f:GetHeight())) or 0
                local was = rawget(f, "_sizeSeen") or { 0, 0 }
                if math.abs(was[1] - w) >= 0.5 or math.abs(was[2] - h) >= 0.5 then
                    rawset(f, "_sizeSeen", { w, h })
                    f.scripts.OnSizeChanged(f, w, h)
                    any = true
                end
            end
        end
        if not any then return end
    end
end

--- Time passes: `seconds` in steps of 0.1 s, the auction house answering after each.
function World:run(seconds)
    for _ = 1, math.max(1, math.floor(seconds * 10 + 0.5)) do
        wow.tick(self.ns, 0.1)
        self:serve()
    end
    self:layoutPass()
end

--- Time passes until no scan, search or purchase is on its way (at most `limit` seconds).
function World:settle(limit)
    local ns = self.ns
    local function busy()
        return ns.Scanner.state ~= "idle" or ns.Queue.current or ns.Prices.scanning or #self.queue > 0
            or ns.scanBothPending or (self.atAH and not self.env.ah.ready and not self.busy)
    end
    for _ = 1, math.floor((limit or 120) * 10) do
        self:run(0.1)
        -- (Then the windows catch up: one tick. Still idle after it: work that waited for the one before, a gear
        -- scan after a material scan, has not started in that tick either.)
        if not busy() then
            self:run(0.3)
            if not busy() then return true end
        end
    end
    return false
end

--- Play's rounds: until `n` more rounds have ended (Live or full), or `limit` seconds.
function World:rounds(n, limit)
    local ns = self.ns
    local start = (ns.Live.rounds or 0) + (self.fullRounds or 0)
    local wasBusy = ns.Scanner.state ~= "idle"
    for _ = 1, math.floor((limit or 120) * 10) do
        self:run(0.1)
        local busy = ns.Scanner.state ~= "idle"
        if wasBusy and not busy and not ns.Live.Usable() then self.fullRounds = (self.fullRounds or 0) + 1 end
        wasBusy = busy
        if (ns.Live.rounds or 0) + (self.fullRounds or 0) >= start + n and not busy then return true end
    end
    return false
end

------------------------------------------------------------------ mail, disenchants, sales

--- The mail that came for the purchases (and the sales) arrives in the inbox.
function World:deliver()
    for _, m in ipairs(self.mailQueue) do self.env.inbox[#self.env.inbox + 1] = m end
    self.mailQueue = {}
    self:fire("MAIL_INBOX_UPDATE")
end

--- The player takes mail `i` (its item or its money), as the game's mail frame does.
function World:takeMail(i)
    local env = self.env
    local m = env.inbox[i]
    if not m then return false end
    if m.link then
        local id = tonumber(m.link:match("item:(%d+)"))
        local free = 0
        for _, n in pairs(env.bagFree) do free = free + n end
        if free <= 0 then return false end   -- (the game says the bags are full)
        _G.TakeInboxItem(i, 1)
        table.remove(env.inbox, i)
        self:putInBags(id, 1)
    else
        _G.TakeInboxMoney(i)
        env.money = env.money + (m.money or 0)
        table.remove(env.inbox, i)
        self:fire("PLAYER_MONEY")
    end
    self:fire("MAIL_INBOX_UPDATE")
    self:run(0.2)
    return true
end

function World:takeAllMail()
    local guard = 0
    while #self.env.inbox > 0 and guard < 2000 do
        guard = guard + 1
        if not self:takeMail(1) then break end
    end
end

--- The cast the Disenchant button sent: the game locks the piece, the loot comes, the piece leaves the bags.
function World:castDone()
    local env, ns = self.env, self.ns
    for i = (self.castsSeen or 0) + 1, #env.casts do
        local c = env.casts[i]
        local key = c.bag and c.slot and (c.bag .. ":" .. c.slot)
        local id = key and env.bagItems[key]
        local it = id and env.items[id]
        if it and (it.classID == 2 or it.classID == 4) then
            self:fire("UNIT_SPELLCAST_SENT", "player", nil, "cast-" .. i, ns.Data.DISENCHANT_SPELL)
            self:fire("UNIT_SPELLCAST_START", "player", "cast-" .. i, ns.Data.DISENCHANT_SPELL)
            self:fire("ITEM_LOCK_CHANGED", c.bag, c.slot)
            self:run(1.5)
            local o = ns.Model.Outcomes(it.quality, it.classID, it.ilvl or 30)
            local res = o and o.results[1]
            env.loot = res and { { id = res.id, qty = res.min or 1 } } or {}
            self:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-" .. i, ns.Data.DISENCHANT_SPELL)
            self:fire("LOOT_READY")
            self:fire("LOOT_OPENED")
            env.bagItems[key], env.bagLinks[key] = nil, nil
            if res then self:putInBags(res.id, res.min or 1) end
            env.loot = {}
            self:fire("LOOT_CLOSED")
            self:bagsChanged()
            self:run(0.3)
        end
    end
    self.castsSeen = #env.casts
end

--- `n` of the player's auctions sell: each is a mail with its money.
function World:sell(n)
    local env = self.env
    local sold = 0
    for _, a in ipairs(env.ah.owned) do
        if sold >= n then break end
        if a.status == 0 then
            a.status = 1
            sold = sold + 1
            local name = env.items[a.itemKey.itemID] and env.items[a.itemKey.itemID].name or "?"
            local total = a.buyoutAmount * a.quantity
            a.buyoutAmount = total   -- sold rows report the total for this portion
            local cut = math.floor(total * 0.05)
            env.inbox[#env.inbox + 1] = { sender = "Auction House",
                subject = "Auction successful: " .. name .. " (" .. a.quantity .. ")", money = total - cut,
                invoice = { "seller", name, "Buyer", total, total, 0, cut, 0, 0, 0, a.quantity } }
        end
    end
    self:fire("OWNED_AUCTIONS_UPDATED")
    self:fire("MAIL_INBOX_UPDATE")
    return sold
end

--- The main window's Gear rows on screen with an enabled Buy: { row, ... }.
function World:buyRows()
    local function scan()
        local out = {}
        for _, row in ipairs(self.ns.UI.rows) do
            if row:IsVisible() and row.buy:IsVisible() and row.buy:IsEnabled() and row.item and row.item.deal then
                out[#out + 1] = row
            end
        end
        return out
    end
    local out = scan()
    -- (None on screen: the player scrolls down to the first one. Rows of a range are three lines tall, so fewer fit.)
    local UI = self.ns.UI
    while #out == 0 and UI.offset < (UI.maxOffset or 0) do
        UI.offset = UI.offset + 1
        UI.Refresh()
        out = scan()
    end
    return out
end

--- Scan once: Gear (the main window's button), until it ends. True when it ended.
function World:scanOnce(limit)
    local ns = self.ns
    if not (rawget(_G, "SalvagerFrame") and _G.SalvagerFrame:IsShown()) then ns.UI.Show() end
    local tab = self:find("SalvagerFrame", "tab", "Scan")
    if tab and ns.UI.view ~= "deals" then self:click(tab) end
    local b = self:find("SalvagerFrame", "button", "Gear")
    if not b then return false, "no Scan once: Gear button" end
    if not b:IsEnabled() then return false, "Scan once: Gear is off: " .. tostring(rawget(b, "reason")) end
    self:click(b)
    if not self:settle(limit or 200) then return false, "the gear scan did not end: " .. tostring(ns.Scanner.state) end
    return true
end

--- A few days of trading before the journeys start, played through the addon as the player would (Scan once, Buy,
--- the mail, the Disenchant button, a post, a sale): the ledger holds purchases, disenchants, posts and sales of
--- `days` days, some pieces still in the mail and some in the bags. The clock (time()) moves a day per day.
function World:history(days)
    local ns, env = self.ns, self.env
    local checks = ns.db.settings.maxChecks
    ns.db.settings.maxChecks = 12
    for day = 1, days or 3 do
        if day > 1 then env.clock = env.clock + 86400 end
        self:scanOnce(120)
        for _ = 1, 3 do
            local row = self:buyRows()[1]
            if row then self:click(row.buy) self:settle(10) end
        end
        self:deliver()
        self:takeAllMail()
        -- Disenchant all but one piece (one stays in the bags for the Disenchant panel).
        local pieces = ns.DisenchantPanel.Pieces()
        for _ = 1, #pieces - 1 do
            ns.DisenchantPanel.Refresh()
            local button = rawget(_G, "SalvagerDisenchantButton")
            if button and button:IsEnabled() then self:click(button) end
        end
        -- Post one material of the stock, and sell what was posted the day before.
        for id, st in pairs(ns.db.ledger.stock) do
            if (st.qty or 0) > 0 and (env.bags[id] or 0) > 0 then
                if ns.Post.Send(id, 1, math.max(1, self.market[id] or 500), 1) then self:run(0.5) break end
            end
        end
        if day > 1 then self:sell(1) self:takeAllMail() end
        self:settle(10)
    end
    ns.db.settings.maxChecks = checks
    -- (One purchase whose mail has not come: Pending shows it.)
    local row = self:buyRows()[1]
    if row then self:click(row.buy) self:settle(10) end
    for name, f in pairs(self:shown()) do
        if name ~= "SalvagerFrame" and name ~= "SalvagerMiniFrame" then f:Hide() end
    end
    self:run(0.3)
end

------------------------------------------------------------------ /reload

--- /reload: the game logs out (PLAYER_LOGOUT), keeps SalvagerDB, starts the client and the addon again. The auction
--- house is closed after it, as in the game.
function World:reload()
    self:fire("PLAYER_LOGOUT")
    local db = _G.SalvagerDB
    self.reloads = (self.reloads or 0) + 1
    self:boot(db)
end

------------------------------------------------------------------ what the player sees and clicks

P.WINDOWS = { "SalvagerFrame", "SalvagerMiniFrame", "SalvagerLedgerFrame", "SalvagerOddsFrame", "SalvagerMaterialsFrame",
    "SalvagerMarketFrame", "SalvagerReportsFrame", "SalvagerLogFrame", "SalvagerLimitsFrame", "SalvagerOptionsFrame",
    "SalvagerPostFrame", "SalvagerGearFrame", "SalvagerBreakdownFrame", "SalvagerGearBreakdownFrame", "SalvagerBandOddsFrame",
    "SalvagerDayFrame", "SalvagerStandFrame", "SalvagerDisenchantFrame",
    "SalvagerTrackerFrame" }

--- The Salvager windows on screen, by global name.
function World.shown(_)
    local out = {}
    for _, name in ipairs(P.WINDOWS) do
        local f = rawget(_G, name)
        if type(f) == "table" and f.IsShown and f:IsShown() then out[name] = f end
    end
    return out
end

function World.win(_, name) return rawget(_G, name) end

--- Every visible region under `root` for which keep(region) holds, depth first.
function World:walk(root, keep, out)
    out = out or {}
    if not root:IsShown() then return out end
    if keep(root) then out[#out + 1] = root end
    for _, c in ipairs(root._children) do self:walk(c, keep, out) end
    return out
end

-- The menus that hang on UIParent (the column choosers'), shown.
function World:menus()
    local out = {}
    for _, f in ipairs(self.env.frames) do
        if rawget(f, "parent") == _G.UIParent and rawget(f, "_strata") == "DIALOG" and f:IsShown() and not f._name then
            out[#out + 1] = f
        end
    end
    return out
end

local CLICKABLE = { button = true, tab = true, subtab = true, dropdown = true, option = true, day = true, nav = true,
    check = true, radio = true, clear = true,
    minimize = true, titlebutton = true, close = true }

--- What the player can act on now: { kind, region, window, label }. kind = "click" (a button of any look, a row),
--- "title" (a column title that sorts), "edit" (a text box).
function World:targets()
    local out = {}
    local roots = {}
    for name, f in pairs(self:shown()) do roots[#roots + 1] = { f, name } end
    for _, m in ipairs(self:menus()) do roots[#roots + 1] = { m, "menu" } end
    table.sort(roots, function(a, b) return a[2] < b[2] end)
    for _, r in ipairs(roots) do
        self:walk(r[1], function(x)
            if not x:IsVisible() then return false end
            local k = rawget(x, "uiKind")
            if x.kind == "EditBox" then
                out[#out + 1] = { kind = "edit", region = x, window = r[2] }
            elseif (x.kind == "Button" or x.kind == "CheckButton") and (CLICKABLE[k or ""] or rawget(x, "data")
                or rawget(x, "item") or x == rawget(r[1], "CloseButton")) and x.scripts.OnClick or (x.secure) then
                if x:IsEnabled() then out[#out + 1] = { kind = "click", region = x, window = r[2] } end
            elseif x.kind == "Frame" and x.scripts.OnMouseUp and not rawget(x, "uiKind") then
                out[#out + 1] = { kind = "title", region = x, window = r[2] }
            end
            return false
        end)
    end
    return out
end

--- A short name of a region, for the repro.
function P.label(x)
    local t = rawget(x, "text")
    if (t == nil or t == "") and rawget(x, "label") then t = rawget(x.label, "text") end
    if (t == nil or t == "") and rawget(x, "data") and x.data.cells then t = x.data.cells[1] end
    if (t == nil or t == "") and rawget(x, "item") and x.item.cells then t = x.item.cells[1] end
    t = tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|H.-|h", ""):gsub("|h", "")
    -- (An icon button: its icon's file.)
    local icon = rawget(x, "icon")
    if t == "" and type(icon) == "table" and rawget(icon, "texture") then t = "icon " .. tostring(icon.texture):match("[^\\]*$") end
    if t == "" and rawget(x, "menu") and rawget(x, "checks") then t = "column chooser" end
    return (rawget(x, "uiKind") or x.kind) .. (t ~= "" and (" \"" .. t:sub(1, 40) .. "\"") or "")
end

--- A click as the client makes it: a check box changes its state first; a disabled control does nothing.
function World:click(x, button)
    if not x:IsEnabled() then return false end
    if x.kind == "CheckButton" then x:SetChecked(not x:GetChecked()) end
    x:Click(button or "LeftButton")
    if x.secure or rawget(x, "secure") then self:castDone() end
    return true
end

--- The player points at `x` for `dwell` seconds (its hover: the tooltip, the search of the deal under the mouse),
--- then clicks it.
function World:hoverClick(x, dwell)
    rawset(x, "mouseOver", true)
    if x.scripts.OnEnter then x.scripts.OnEnter(x) end
    self:run(dwell or 0.4)
    local done = self:click(x)
    rawset(x, "mouseOver", false)
    if x.scripts.OnLeave then x.scripts.OnLeave(x) end
    return done
end

--- The player points at `x` and clicks the moment it is lit (at most `limit` seconds). Returns true when clicked.
function World:clickWhenOn(x, limit)
    rawset(x, "mouseOver", true)
    if x.scripts.OnEnter then x.scripts.OnEnter(x) end
    local done = false
    for _ = 1, math.floor((limit or 3) * 10) do
        self:run(0.1)
        if x:IsVisible() and x:IsEnabled() then done = self:click(x) break end
    end
    rawset(x, "mouseOver", false)
    if x.scripts.OnLeave then x.scripts.OnLeave(x) end
    return done
end

--- A click on a column title (its help area): sorts by it.
function World.clickTitle(_, area)
    area.scripts.OnMouseUp(area, "LeftButton")
end

--- Typing `text` into an edit box, then Enter (the client: the text as the box takes it, then the focus leaves).
function World.type(_, e, text)
    text = tostring(text)
    if rawget(e, "numeric") then text = text:gsub("[^%d]", "") end
    local max = rawget(e, "maxLetters")
    if max and max > 0 then text = text:sub(1, max) end
    e:SetText(text)
    if e.scripts.OnTextChanged then e.scripts.OnTextChanged(e, true) end
    if e.scripts.OnEnterPressed then e.scripts.OnEnterPressed(e) end
    if e.scripts.OnEditFocusLost then e.scripts.OnEditFocusLost(e) end
end

--- Escape: the client hides every shown frame of UISpecialFrames.
function World.escape(_)
    for _, name in ipairs(_G.UISpecialFrames) do
        local f = rawget(_G, name)
        if type(f) == "table" and f:IsShown() then f:Hide() end
    end
end

--- The close button (X) of window `f`.
function World.closeX(_, f)
    local x = rawget(f, "CloseButton")
    if x then x:Click() else f:Hide() end
end

--- Finds a visible control: in window `win` (a global name or a frame), of uiKind `kind`, whose text or label starts
--- with `text` (plain, any case). Returns the first.
function World:find(win, kind, text)
    local f = type(win) == "string" and rawget(_G, win) or (type(win) == "table" and win or nil)
    assert(f, "no window " .. tostring(win))
    local want = text and text:lower()
    local found = self:walk(f, function(x)
        if not x:IsVisible() then return false end
        if kind and rawget(x, "uiKind") ~= kind then return false end
        if not want then return true end
        local l = P.label(x):lower()
        local body = l:match('"(.*)"') or ""
        return body:sub(1, #want) == want
    end)
    return found[1], found
end

--- The rows of the main window as the player sees them: { auctionIDs of each row's deal }.
function World:gearList()
    local out = {}
    for _, d in ipairs(self.ns.Scanner.deals) do out[#out + 1] = d.auctionID end
    table.sort(out)
    return out
end

------------------------------------------------------------------ tables

local function shortText(t) return tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "") end

--- Every view of window `win` (a global name): no tabs, each tab, each tab's subtabs, clicked in turn; fn(label)
--- runs on each.
function World:eachView(win, fn)
    local f = rawget(_G, win)
    local function visible(kind) return self:walk(f, function(r) return rawget(r, "uiKind") == kind and r:IsVisible() end) end
    local tabs = visible("tab")
    if #tabs == 0 then fn("-") return end
    for _, t in ipairs(tabs) do
        if t:IsVisible() then
            self:click(t)
            local name = P.label(t)
            -- (A tab with subtabs is its subtabs' views: the tab alone shows one of them.)
            local subs = visible("subtab")
            if #subs == 0 then fn(name) end
            for _, st in ipairs(subs) do
                self:click(st)
                fn(name .. " / " .. P.label(st))
            end
        end
    end
end

--- The tables on show in window `f`: { kind = "list" | "main", obj }. (Widgets.List, and the main window's own.)
function World:tables(f)
    local out = {}
    self:walk(f, function(x)
        if layoutcheck.isList(x) and x:IsVisible() and rawget(x, "getRow") and x.headers[1]:IsShown() then
            out[#out + 1] = { kind = "list", obj = x }
        end
        return false
    end)
    local ui = self.ns.UI
    if f == rawget(_G, "SalvagerFrame") and ui.list and ui.list:IsVisible() then out[#out + 1] = { kind = "main", obj = ui.list } end
    return out
end

--- A table's rows in the order drawn (the main window's Gear auctions under their gear: indent 1).
function World:rowsOf(t)
    local out = {}
    if t.kind == "main" then
        for _, r in ipairs(self.ns.UI.Rows(self.ns.UI.view)) do
            out[#out + 1] = setmetatable({ indent = r.child and 1 or 0, main = true }, { __index = r })
        end
        return out
    end
    local get, n = rawget(t.obj, "getRow"), rawget(t.obj, "count") or 0
    for r = 1, math.min(n, 400) do out[#out + 1] = get(r) end
    return out
end

--- The titles of a table that sort: { { area, col, title } }.
function World:sortTitles(t)
    local out = {}
    if t.kind == "main" then
        for _, c in ipairs(t.obj._children) do
            local col = rawget(c, "sortCol")
            if col and c:IsShown() then out[#out + 1] = { area = c, col = col, title = tostring(rawget(c, "title") or col) } end
        end
        table.sort(out, function(a, b) return a.col < b.col end)
        return out
    end
    for i, area in ipairs(t.obj.helps) do
        if area:IsShown() and t.obj.columns[i] and t.obj:Sortable(i) then
            out[#out + 1] = { area = area, col = i, title = tostring(self.ns.Widgets.ColumnKey(t.obj.columns[i])) }
        end
    end
    return out
end

--- The column a table is sorted by now and its direction (nil when none).
function World:sortedBy(t)
    if t.kind == "main" then return self.ns.UI.SortOf(self.ns.UI.view) end
    return rawget(t.obj, "sortedBy"), rawget(t.obj, "sortDesc")
end

--- The sort arrows on show over a table's titles: { column index }.
function World:arrows(t)
    local heads = t.kind == "main" and self.ns.UI.headers or t.obj.headers
    local out = {}
    for i, h in ipairs(heads) do
        local text = rawget(h, "text") or ""
        if h:IsShown() and (text:find("Arrow-Down-Up", 1, true) or text:find("Arrow-Up-Up", 1, true)) then out[#out + 1] = i end
    end
    return out
end

--- What is wrong with the order of `rows` sorted by column i (desc: highest first), or nil: every run of rows of one
--- level between fixed ones (headings, totals, notes) is in order, unknown values last both ways (UI.md Tables 10).
function P.orderProblem(ns, rows, i, desc)
    local vals, numeric = {}, false
    for r, d in ipairs(rows) do
        local v = type(d.sort) == "table" and d.sort[i] or nil
        local kind
        if v ~= nil then kind = type(v) == "number" and "number" or "text"
        else v, kind = ns.Util.SortValue(d.cells and d.cells[i]) end
        vals[r] = { v = v, kind = kind }
        if kind == "number" then numeric = true end
    end
    for r = 1, #rows do
        local x = vals[r]
        if numeric and x.kind ~= "number" then x.v = nil end
        if not numeric and x.v ~= nil then x.v = tostring(x.v) end
    end
    local prev = {}
    for r, d in ipairs(rows) do
        local ind = d.indent or 0
        for k in pairs(prev) do if k > ind then prev[k] = nil end end
        if not rawget(d, "main") and ns.Widgets.FixedRow(d) then
            prev[ind] = nil
        else
            local p, v = prev[ind], vals[r].v
            if p then
                local bad = (p.v == nil and v ~= nil) or (p.v ~= nil and v ~= nil and ((desc and v > p.v) or (not desc and v < p.v)))
                if bad then
                    return string.format("row %d (%s) after row %d (%s), sorted %s", r, tostring(v), p.r, tostring(p.v),
                        desc and "high to low" or "low to high")
                end
            end
            prev[ind] = { v = v, r = r }
        end
    end
end

--- A table's order as text, to compare before and after (its first cells, at most `n`).
function World:orderText(t, n)
    local out = {}
    for k, d in ipairs(self:rowsOf(t)) do
        if k > (n or 60) then break end
        out[#out + 1] = shortText(d.cells and d.cells[1]):sub(1, 30)
    end
    return table.concat(out, " | ")
end

------------------------------------------------------------------ invariants


--- The record counts that may only grow (unless a logged bound or roll-up says why).
function World:recordCounts()
    local L = self.ns.db.ledger
    -- (A purchase record leaves when its piece is disenchanted: not counted. The auction house's purchases are.)
    return { disenchants = #(L.disenchants or {}), sales = #(L.sales or {}), bought = #(L.bought or {}) }
end

--- The problems after a step (empty: all holds). opts.layout: also the layout check of every window on show (slow).
function World:check(opts)
    opts = opts or {}
    local ns, env = self.ns, self.env
    local out = {}
    -- a. No Lua error: none in chat, none logged.
    for i = self.chatSeen + 1, #env.chat do
        local line = env.chat[i]
        if line:find("error in ", 1, true) or line:find("Lua error", 1, true) or line:find("mail error", 1, true) then
            out[#out + 1] = "chat: " .. shortText(line):sub(1, 300)
        end
    end
    self.chatSeen = #env.chat
    local log = ns.db.log or {}
    self.logSeen = math.min(self.logSeen or 0, #log)
    local bounded = false
    for i = (self.logSeen or 0) + 1, #log do
        local r = log[i]
        if type(r) == "table" then
            local msg = tostring(r.msg or "")
            if r.lvl == "ERROR" and msg:find("Lua error", 1, true) then out[#out + 1] = "log: " .. msg:sub(1, 300) end
            -- b. The layout self-check: silent.
            if r.cat == "layout" then out[#out + 1] = "layout self-check: " .. msg:sub(1, 300) end
            if msg:find("^bound:") or msg:find("rolled up", 1, true) or msg:find("cleared", 1, true)
                or msg:find("restored", 1, true) or msg:find("dropped after", 1, true) then bounded = true end
        end
    end
    self.logSeen = #log
    -- c. The books balance; no stock below zero; no record count shrinks without a word.
    local okB, books = pcall(ns.Ledger.Books, ns.db.ledger)
    if not okB then out[#out + 1] = "books: " .. tostring(books)
    elseif books.off ~= 0 then
        out[#out + 1] = string.format("books off by %d (paid %d, bought %d, other %d, sold %d, stock %d)", books.off,
            books.paid or 0, books.bought or 0, books.other or 0, books.sold or 0, books.stock or 0)
    end
    for id, st in pairs(ns.db.ledger.stock or {}) do
        if (st.qty or 0) < 0 then out[#out + 1] = string.format("stock of %s is %s", tostring(id), tostring(st.qty)) end
    end
    local counts = self:recordCounts()
    for k, v in pairs(counts) do
        local before = self.counts[k]
        if before and v < before and not bounded and not self.allowShrink then
            out[#out + 1] = string.format("%s went from %d to %d with no bound logged", k, before, v)
        end
    end
    self.counts = counts
    self.allowShrink = nil
    -- f. The main window is as wide as its view.
    local main = rawget(_G, "SalvagerFrame")
    if main and main:IsShown() then
        local want = rawget(main, "minWidth")
        if want and math.abs(main:GetWidth() - want) > 1 then
            out[#out + 1] = string.format("main window %.0f wide, its view %.0f", main:GetWidth(), want)
        end
    end
    -- e. Sort arrows: at most one per table; totals rows last.
    for name, f in pairs(self:shown()) do
        self:walk(f, function(x)
            if layoutcheck.isList(x) and x:IsVisible() and not x.columns.statement then
                local arrows = 0
                for _, h in ipairs(x.headers) do
                    local t = rawget(h, "text") or ""
                    if h:IsShown() and (t:find("Arrow-Down-Up", 1, true) or t:find("Arrow-Up-Up", 1, true)) then
                        arrows = arrows + 1
                    end
                end
                if arrows > 1 then
                    out[#out + 1] = string.format("%s: table %s shows %d sort arrows", name,
                        tostring(x.columns[1] and x.columns[1][1]), arrows)
                end
                local getRow, count = rawget(x, "getRow"), rawget(x, "count") or 0
                if getRow and count > 1 then
                    local final
                    for i = 1, math.min(count, 400) do
                        local d = getRow(i)
                        if d and d.rule == "final" then final = i end
                    end
                    if final and final < math.min(count, 400) then
                        local tail = getRow(final + 1)
                        if tail and not tail.span and not tail.rule and not tail.bold and not tail.head then
                            out[#out + 1] = string.format("%s: table %s has rows after its final total", name,
                                tostring(x.columns[1] and x.columns[1][1]))
                        end
                    end
                end
            end
            return false
        end)
    end
    -- d. A disabled control says why (UI.md Actions 3).
    if opts.reasons ~= false then
        for name, f in pairs(self:shown()) do
            self:walk(f, function(x)
                local k = rawget(x, "uiKind")
                if (k == "button" or k == "dropdown" or k == "check") and x:IsVisible() and not x:IsEnabled()
                    and not rawget(x, "reason") and (rawget(x, "text") or "") ~= "" then
                    self.soft[name .. ": " .. P.label(x) .. " disabled with no reason"] = true
                end
                return false
            end)
        end
    end
    if opts.layout then
        for name, f in pairs(self:shown()) do
            local found = {}
            layoutcheck.problems(f, name, found, false, ns)
            for _, p in ipairs(found) do out[#out + 1] = "layout: " .. p end
        end
    end
    return out
end

--- Notes an action for the repro (the last 15 are printed with a failure).
local TRACE = os.getenv("MONKEY_TRACE")
function World:note(text)
    self.actions[#self.actions + 1] = string.format("%.1fs %s", self.env.now - 1000, text)
    if TRACE then io.stderr:write(os.clock(), " ", self.actions[#self.actions], "\n") end
end

function World:repro(n)
    local out = {}
    for i = math.max(1, #self.actions - (n or 15) + 1), #self.actions do out[#out + 1] = "  " .. self.actions[i] end
    return table.concat(out, "\n")
end

--- Runs `fn` as one step: a Lua error in it is a problem too.
function World:step(text, fn)
    if text then self:note(text) end
    local ok, err = xpcall(fn, debug.traceback)
    self:layoutPass()
    local out = self:check()
    if not ok then table.insert(out, 1, "Lua error: " .. tostring(err):sub(1, 600)) end
    return out
end

P.World = World
return P
