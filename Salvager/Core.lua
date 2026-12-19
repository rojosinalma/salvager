-- Salvager: namespace, saved data, settings, events, item helpers, slash commands.
local ADDON, ns = ...

local Util, Data, Model, Ledger = ns.Util, ns.Data, ns.Model, ns.Ledger

ns.NAME = ADDON
ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"

-- The Scan List highlights a deal whose average return is this or more (SDD 116, the user 2026-11-27: "show any
-- prices that are above 50% return or profit highlighted"): unusual, so check it before you buy.
local HIGH_RETURN = 0.5
ns.HIGH_RETURN = HIGH_RETURN

-- One gear type's filters, as a new player starts (Util.Defaults copies it into each type).
local TYPE_DEFAULTS = { on = true, qualities = { [2] = true, [3] = false, [4] = false }, levelBandsOff = {},
    ilvlMin = 0, ilvlMax = 0, minPrice = 0, maxPrice = 0, minProfit = 1000, minReturn = 0 }
ns.TYPE_DEFAULTS = TYPE_DEFAULTS

local DEFAULTS = {
    settings = {
        highlightReturn = HIGH_RETURN * 100,   -- percent: Scan List rows with this average return or more (0 = off)
        dealSort = "profit",       -- Gear tab order: "profit" | "return"
        -- The scan's filters per gear type, each set on its own (the main window's Armor and Weapons subtabs, SDD 163):
        -- on (scanned), qualities, levelBandsOff (bands NOT scanned: { [upper item level] = true }), ilvlMin/ilvlMax
        -- (an item level range, 0 = no limit), and what a deal must cost and make: minPrice and maxPrice (copper, 0 =
        -- none), minProfit (copper), minReturn (percent of the price, 0 = off).
        typeFilters = { armor = TYPE_DEFAULTS, weapons = TYPE_DEFAULTS },
        materialsDataOnly = false, -- the materials list shows only the materials you hold, list, sold or got
        minDisenchants = 0,        -- the Min disenchants filter: tables show only rows with at least this many (0 = all, SDD 171)
        maxLossRisk = 0,           -- percent: gear with a higher Estimated loss risk is hidden from the Scan List and
                                   -- never bought by Buy Top (0 or 100 = off; the Scan settings' "Max loss risk")
        cautious = false,          -- buy limits count every material at its lowest amount (1 dust, not 1.5), with the
                                   -- Salvager's average extra units while its box is checked
        -- salvagerBuy: the main window's "Arcane Salvager" box (true: buys are valued with the bonus); nil until the
        -- old `salvager` setting ("auto" | "on" | "off", the Options until 0.4.0) is settled (ns.SettleSalvager).
        salvagerChance = 0.5,      -- the prior of the Salvager shape: one extra dust or essence half of the time (SDD 118)
        cut = 0.05,                -- auction house cut on sales
        ahPricesOnly = false,      -- skip the personal sell price multiplier when valuing materials
        priceUnits = 20,           -- material price = average of the cheapest N units
        priceMaxAge = 6 * 3600,    -- seconds before a material price counts as old (when priceRescan is 0)
        priceRescan = 10,          -- minutes: Play scans the material prices again when they are older (0 = never)
        autoInterval = 20,         -- seconds between Play's full gear rounds (when the Live scan fell back, SDD 122)
        liveInterval = 8,          -- seconds Play's Live scan rests between rounds (SDD 122)
        findLife = 30,             -- seconds the deals of a Live round wait before the next look (SDD 137, 142d)
        maxChecks = 60,            -- item searches per gear scan (best candidates first)
        autoOpen = true,           -- open the window with the auction house
        restoreWindows = true,     -- and with it the Ledger, Log and Materials windows that were open last time
        minimap = { hide = false, angle = 215 },
        postDuration = 2,          -- auction length for Post: 1, 2 or 3 (the game's three choices)
        limitOverride = {},        -- ["<quality>:<a|w>:<band>"] = copper: buy limits set by hand
        timeZone = "clock",        -- "clock" (the game clock's settings) | "local" | "server": every shown time (SDD 110)
        timeClock = true,          -- the old default "local" became "clock" once (ns.MigrateSettings)
        -- The Disenchant panel's filter (Options, SDD 112b): which bought gear it offers. Item levels 0 = no limit.
        disenchantFilter = { qualities = { [2] = true, [3] = true, [4] = true },
            classes = { [2] = true, [4] = true }, minIlvl = 0, maxIlvl = 0 },
        disenchantAutoOpen = true, -- the Disenchant panel opens by itself when a batch arrives in the bags (SDD 130)
        disenchantSalvagerCheck = false, -- the panel's "Arcane Salvager Buff Protection": no Disenchant without the boost (SDD 144)
        logLines = 5000,           -- log records kept (Log.lua; 0 = unlimited), Options, Data (SDD 133)
        fullDays = 30,             -- days the records are kept in full before the roll-up (Ledger.Archive; 0 = never
                                   -- rolled up), Options, Data (SDD 133)
        tooltipInfo = true,        -- the addon's lines in the game's item tooltips (Tooltip.lua; Options, UI)
        tipPlace = "edge",         -- where the addon's tooltips show: "edge" | "free" (at tipSpot) | "mouse" (SDD 151)
    },
    prices = {},                   -- [matID] = { p = copper each, units, listings, t }
    history = {},                  -- [matID] = { { t, p, lo, n }, ... }: the price at each scan (History.lua)
    ledger = {},
    auraSeen = {},                 -- [spellID] = name, auras whose name mentions the Salvager
    auraSnapshots = {},            -- helpful auras at the first disenchants (to find the Salvager's ID)
    ilvl = {},                     -- [itemID] = item level, learned from the game (see Items.lua)
    quality = {},                  -- [itemID] = quality, learned with the item level
    log = {},                      -- what the addon did, newest last (written to disk on /reload or logout)
    window = {},
    windows = {},                  -- place and size of the Ledger and Log windows
    listings = {},                 -- your auctions as last read: { t, rows, lowest = { [itemID] = { lo, t } } }
    posted = {},                   -- posts made through Salvager: { auctionID, itemID, qty, each, t }
    money = {},                    -- the gold journal, every change of gold with its cause (Journal.lua)
    sessions = {},                 -- sessions from login to logout, and the stock's value at each (Statement.lua)
    groups = {},                   -- [table] = { [heading] = true }: group headings not in their first state (ns.GroupState)
    competition = {},              -- who undercuts you, and the profit lost to them (Competition.lua, SDD 109)
}

------------------------------------------------------------------ output

function ns.Print(fmt, ...)
    local msg = select("#", ...) > 0 and string.format(fmt, ...) or fmt
    DEFAULT_CHAT_FRAME:AddMessage("|cff9370dbSalvager|r: " .. msg)
end

-- (`kind`: what the amount is, UI.md Words 2: "raw", "average", "estimate", "calculated", or "column" (a table cell,
-- its column declares it). The text does not change with it; spec/valuekinds_spec.lua checks every call has one.)
function ns.Money(copper, kind) return Util.FormatMoney(copper, true) end   -- luacheck: no unused args
--- Money in a column of amounts (a statement): every unit under the largest one, two digits each.
function ns.MoneyColumn(copper, kind) return Util.FormatMoney(copper, true, true) end   -- luacheck: no unused args

------------------------------------------------------------------ times (SDD 110)

-- Every shown time goes through ns.Date: the computer's clock, or the realm's (Options, "Times shown in").
-- Saved times stay Unix time; only the text changes. The realm's offset from UTC is measured at login and every
-- hour (a daylight saving change of the realm shows within the hour).
local SERVER_CHECK = 3600   -- s between two readings of the realm's clock
local serverOffset          -- s: the realm's clock minus UTC (Util.ServerOffset); nil until read
local serverTried = false
local serverClockShown     -- (below)

-- The realm's clock now: the game's calendar time (with the date), else GetGameTime (hours and minutes).
local function serverClock()
    if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
        local ok, c = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and type(c) == "table" and type(c.year) == "number" and c.year >= 2000 then return c end
    end
    if GetGameTime then
        local ok, h, m = pcall(GetGameTime)
        if ok and type(h) == "number" and type(m) == "number" then return { hour = h, minute = m } end
    end
    return nil
end

--- Reads the realm's clock again. When its offset changed while times follow it, the windows draw again (not with
--- `quiet`: the first reading, made while a window draws).
--- @return number|nil the realm's offset from UTC in seconds
function ns.MeasureServerTime(quiet)
    serverTried = true
    local offset = Util.ServerOffset(time(), serverClock())
    if offset == nil or offset == serverOffset then return serverOffset end
    local was = serverOffset
    serverOffset = offset
    ns.Log("INFO", "session", "server time: " .. Util.OffsetName(offset) .. (was and (" (was " .. Util.OffsetName(was) .. ")")
        or ""), { offset = offset, was = was })
    if not quiet and serverClockShown() then ns.Fire("SALVAGER_SETTINGS") end
    return offset
end

-- "Follow clock settings" (timeZone "clock", the default, SDD 110): the game clock's own choices, the CVars its
-- Time Manager sets (wow-ui-source forever, Blizzard_TimeManager, GameTimeUtil): timeMgrUseLocalTime (local or
-- the realm's time) and timeMgrUseMilitaryTime (24 or 12 hours). Read each time a time is drawn.
local function cvarOn(name)
    local get = rawget(_G, "GetCVarBool")
    if type(get) ~= "function" then return false end
    return get(name) and true or false
end

--- Do the shown times follow the realm's clock now (Times option, or the game clock's own setting)?
function serverClockShown()
    local z = ns.db and ns.db.settings.timeZone
    if z == "clock" then return not cvarOn("timeMgrUseLocalTime") end
    return z == "server"
end

--- The offset ns.Date applies: nil = local time; else seconds from UTC (server time, once the realm's clock is known).
function ns.TimeOffset()
    if not serverClockShown() then return nil end
    if serverOffset == nil and not serverTried then ns.MeasureServerTime(true) end
    return serverOffset
end

--- 12-hour times: only where the times follow the game clock and it shows 12 hours.
function ns.Clock12()
    return ns.db ~= nil and ns.db.settings.timeZone == "clock" and not cvarOn("timeMgrUseMilitaryTime")
end
Util.ClockOffset = function() return ns.TimeOffset() end
Util.Clock12 = function() return ns.Clock12() end


--- A shown time (`date` formats) on the clock the Times option picks. `t` defaults to now. A date or a time of day
--- for the player: Util.FormatDate, ns.Clock (Util.FormatTime), Util.FormatDateTime.
function ns.Date(fmt, t) return Util.Date(fmt, t or time(), ns.TimeOffset()) end
--- "This session" in every time filter (the user, 2026-11-30: "since the client launched"): the time the game client
--- started. GetSessionTime() is the seconds since the client opened (GetTime() is the computer's uptime, not the
--- client's); a client without it: the start of the login session (Gold.Session), else now.
function ns.SessionStart()
    local up = GetSessionTime and tonumber((GetSessionTime()))
    if up and up >= 0 then return time() - math.floor(up) end
    local s = ns.Gold and ns.Gold.Session and ns.Gold.Session()
    return s and s.start or time()
end
ns.SESSION_HELP = "this session (since the game client started)"

--- "14:05" (or "2:05 PM" on a 12-hour game clock) of a time on that clock; `seconds`: "14:05:09".
function ns.Clock(t, seconds) return Util.FormatTime(t or time(), seconds) end
--- "server time" or "local time": the clock the shown times follow now.
function ns.TimesName() return ns.TimeOffset() ~= nil and "server time" or "local time" end
--- The sentence the help on time titles ends with.
function ns.TimesNote()
    local by = ns.db and ns.db.settings.timeZone == "clock" and " as the game clock shows" or ""
    if ns.TimeOffset() ~= nil then
        return "Times in server time (the realm's clock, " .. Util.OffsetName(serverOffset) .. ")" .. by
            .. ": Options, Times shown in."
    end
    return "Times in local time (your computer's clock)" .. by .. ": Options, Times shown in."
end
--- Help for a time column's title: `text`, then which clock (read when the help shows).
function ns.TimeHelp(title, text)
    return { title, function() return (text and (text .. " ") or "") .. ns.TimesNote() end }
end

local function measureEveryHour()
    ns.MeasureServerTime()
    C_Timer.After(SERVER_CHECK, measureEveryHour)
end

-- The activity log (ns.Log) is in Log.lua.

-- A bound dropped records (Util.Dropped): one Log line with the count. At most one line a minute per kind, so a
-- full list does not write a line per new record; the drops between are counted into the next line, or into one
-- at logout.
local DROP_LINE_EVERY = 60
local drops = {}
local function logDrops(what, d)
    -- (The log's own oldest records going is how it works: DEBUG. Any other bound: WARN.)
    local own = what == "log records"
    ns.Log(own and "DEBUG" or "WARN", own and "ui" or "ledger", string.format("bound: %d oldest %s dropped (%d kept)",
        d.n, what, d.max), { what = what, dropped = d.n, kept = d.max })
    d.n, d.at = 0, time()
end
function Util.OnDrop(what, n, max)
    local d = drops[what] or { n = 0, at = 0 }
    drops[what] = d
    d.n, d.max = d.n + n, max
    if time() - d.at >= DROP_LINE_EVERY then logDrops(what, d) end
end
local function flushDrops()
    for what, d in pairs(drops) do if d.n > 0 then logDrops(what, d) end end
end

------------------------------------------------------------------ events

local handlers = {}
local frame = CreateFrame("Frame")
ns.eventFrame = frame

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        if not event:match("^SALVAGER_") then pcall(frame.RegisterEvent, frame, event) end
    end
    table.insert(handlers[event], fn)
end

function ns.Fire(event, ...)
    local list = handlers[event]
    if not list then return end
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then
            ns.Print("error in %s: %s", event, tostring(err))
            ns.Log("ERROR", "ui", string.format("Lua error in %s: %s", event, tostring(err)), { event = event })
        end
    end
end

frame:SetScript("OnEvent", function(_, event, ...) ns.Fire(event, ...) end)

-- (Registered here, before the other files' logout handlers: the last drop counts are in the saved log.)
ns.On("PLAYER_LOGOUT", flushDrops)

-- The game clock set to local or server time, or to 12 or 24 hours (its Time Manager), while the times follow it:
-- the windows draw again, as on a change of the Times option.
local CLOCK_CVARS = { timeMgrUseLocalTime = true, timeMgrUseMilitaryTime = true }
ns.On("CVAR_UPDATE", function(name)
    if CLOCK_CVARS[name] and ns.db and ns.db.settings.timeZone == "clock" then ns.Fire("SALVAGER_SETTINGS") end
end)

-- The realm's clock (ns.Date): read at login (and at each loading screen), then every hour.
local measuring = false
ns.On("PLAYER_ENTERING_WORLD", function()
    if measuring then ns.MeasureServerTime() return end
    measuring = true
    measureEveryHour()
end)

-- One ticker for everything that works in small steps (10 times a second).
local ticks, tickSum = {}, 0
function ns.OnTick(fn) ticks[#ticks + 1] = fn end
frame:SetScript("OnUpdate", function(_, elapsed)
    tickSum = tickSum + elapsed
    if tickSum < 0.1 then return end
    tickSum = 0
    for _, fn in ipairs(ticks) do
        local ok, err = pcall(fn)
        if not ok then ns.Log("ERROR", "ui", "Lua error in the ticker: " .. tostring(err), { event = "ticker" }) end
    end
end)

-- The auction house has one error event for every kind of request (buy, post, cancel): it belongs to the
-- request sent last. Each module notes its request when it sends it and takes an error only when it is the owner.
local lastRequest
local REQUEST_ERROR_WINDOW = 10   -- seconds: an error later than this after the request is no answer to it

function ns.NoteRequest(kind) lastRequest = { kind = kind, t = GetTime() } end

function ns.ErrorIs(kind)
    return lastRequest ~= nil and lastRequest.kind == kind and GetTime() - lastRequest.t <= REQUEST_ERROR_WINDOW
end

-- A click that cannot run now runs by itself as soon as it can (docs/UI.md, Actions 1).
-- One waiting action per label; all are dropped when the auction house closes.
local deferred = {}

--- Runs fn when ready() is true. `what` names the action, `until_` what it waits for (both for the chat).
function ns.Defer(label, ready, fn, what, until_)
    deferred[label] = { ready = ready, fn = fn }
    ns.Print("%s starts by itself when %s", what, until_)
    ns.Log("INFO", "ui", string.format("%s waits until %s", what, until_), { action = label })
end

ns.OnTick(function()
    -- (An action may defer another one: none runs while the table is walked.)
    local due
    for label, d in pairs(deferred) do
        if d.ready() then
            due = due or {}
            due[#due + 1] = label
        end
    end
    for _, label in ipairs(due or {}) do
        local d = deferred[label]
        if d then
            deferred[label] = nil
            d.fn()
        end
    end
end)
ns.On("AUCTION_HOUSE_CLOSED", function() wipe(deferred) end)

------------------------------------------------------------------ item helpers

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
local GetItemCount = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
ns.GetItemInfo, ns.GetItemInfoInstant, ns.GetItemCount = GetItemInfo, GetItemInfoInstant, GetItemCount

--- How many of this item the player wears (the character's 19 equipment slots). The game's item count includes
--- them; gear you wear is not gear to disenchant.
function ns.EquippedCount(id)
    if type(GetInventoryItemID) ~= "function" then return 0 end
    local n = 0
    for slot = 1, 19 do
        local ok, worn = pcall(GetInventoryItemID, "player", slot)
        if ok and worn == id then n = n + 1 end
    end
    return n
end

--- Pieces of an item in the bags (and the bank with `bank`), not counting what the player wears. nil where the
--- game does not say.
function ns.HeldCount(id, bank)
    local ok, n = pcall(GetItemCount, id, bank)
    n = ok and tonumber(n) or nil
    if not n then return nil end
    return math.max(0, n - ns.EquippedCount(id))
end

function ns.ItemID(linkOrID)
    if type(linkOrID) == "number" then return linkOrID end
    if type(linkOrID) ~= "string" then return nil end
    return tonumber(linkOrID:match("item:(%d+)")) or tonumber(linkOrID)
end

function ns.ClassOf(linkOrID)
    local _, _, _, _, _, classID = GetItemInfoInstant(linkOrID)
    return classID
end

local LINK_COLOR_QUALITY = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5 }

--- The quality written in an item link: "|cnIQ2:" (Forever) or the quality color. nil when none.
function ns.LinkQuality(link)
    if type(link) ~= "string" then return nil end
    local q = link:match("|cnIQ(%d+):")
    if q then return tonumber(q) end
    local hex = link:match("|cff(%x%x%x%x%x%x)")
    return hex and LINK_COLOR_QUALITY[hex:lower()] or nil
end

function ns.QualityOf(linkOrID)
    local fromLink = ns.LinkQuality(linkOrID)
    if fromLink then return fromLink end
    if C_Item and C_Item.GetItemQualityByID then
        local ok, q = pcall(C_Item.GetItemQualityByID, linkOrID)
        if ok and q then return q end
    end
    local _, _, q = GetItemInfo(linkOrID)
    return q
end

function ns.ItemLevelOf(linkOrID)
    if type(linkOrID) == "string" and C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, lvl = pcall(C_Item.GetDetailedItemLevelInfo, linkOrID)
        if ok and lvl and lvl > 0 then return lvl end
    end
    local _, _, _, lvl = GetItemInfo(linkOrID)
    return lvl
end

--- The item level of a piece of gear in a record (a purchase, a disenchant, a listing): what was recorded with it,
--- else its link's, else the one learned for its item. nil: not known (a band is no item level).
function ns.GearLevel(x)
    if type(x) ~= "table" then return nil end
    local function known(lvl) return type(lvl) == "number" and lvl > 0 and lvl or nil end   -- (0: the game has none yet)
    return known(x.ilvl) or known(type(x.j) == "table" and x.j.ilvl) or known(x.link and ns.ItemLevelOf(x.link))
        or known(x.itemID and ns.db and ns.db.ilvl and ns.db.ilvl[x.itemID])
end
--- Its cell: the number, or a grey "-" when it is not known.
function ns.GearLevelText(x)
    local lvl = x
    if type(x) == "table" then lvl = ns.GearLevel(x) end
    return lvl and tostring(lvl) or "|cff808080-|r"
end

function ns.MaterialName(id)
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or GetItemInfo(id)
    if name then return name end
    local m = Data.MATERIAL_BY_ID[id] or Data.SALVAGER_ITEM_BY_ID[id]
    return m and m.name or ("item " .. id)
end

-- The colour codes of the item qualities, where the client has no ITEM_QUALITY_COLORS (Common white to Epic).
local QUALITY_HEX = { [0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00", [3] = "|cff0070dd", [4] = "|cffa335ee",
    [5] = "|cffff8000" }
--- A material's name in the colour of its item quality, as gear names are (the user, 2026-12-02: "Color the materials
--- with their rarities too"): for table rows, titles and lines that name it. The quality is the client's
--- (GetItemInfo), else the one of its kind (Data.MaterialQuality: the client's item table is partial); none: plain.
function ns.MaterialText(id)
    local name = ns.MaterialName(id)
    local q = select(3, GetItemInfo(id))
    if type(q) ~= "number" then q = Data.MaterialQuality(id) end
    local colors = _G.ITEM_QUALITY_COLORS
    local hex = q and ((colors and colors[q] and colors[q].hex) or QUALITY_HEX[q])
    if not hex then return name end
    return hex .. name .. "|r"
end

------------------------------------------------------------------ prices and value

-- The last price seen stays in use when a scan finds no listings, for a day at most. A price is never
-- higher than its ceiling (History.Ceiling, worked out when it was scanned).
local LAST_PRICE_MAX_AGE = 24 * 3600
local FRESH_AGE = 24 * 3600

-- Our own price: p, how ("scan" | "last"), its time, the price before the ceiling.
local function ownPrice(id)
    local e = ns.db and ns.db.prices[id]
    if not e then return nil end
    local p, how, t = e.p, "scan", e.t
    if not p and e.last and e.lastT and time() - e.lastT <= LAST_PRICE_MAX_AGE then p, how, t = e.last, "last", e.lastT end
    if not p then return nil end
    local raw = p
    if e.cap and p > e.cap then p = e.cap end
    return p, how, t, raw
end

--- Where a material's price comes from (SDD 3, 67b): { p, src, ours, raw, t, pair, capped, thin } or nil.
--- src: "scan" (a scan's), "last" (the last one seen, `*`), "pair" (the other essence form, `~`; `pair` = the other
--- form's info). capped: held at its ceiling (`raw` the price before it, `^`); thin: the scan's median of a thin
--- market, not the average of its cheapest units (`m`).
local function priceInfo(id, staleToo)
    local p, how, t, raw = ownPrice(id)
    if p and (staleToo or (t and time() - t <= FRESH_AGE)) then
        local e = ns.db.prices[id]
        local x = Data.SALVAGER_ITEM_BY_ID[id]
        return { p = p, src = how, ours = p, raw = raw, t = t, capped = raw > p or nil,
            thin = (how == "scan" and e.thin) and true or nil, units = how == "scan" and e.units or nil,
            one = not (Data.MATERIAL_BY_ID[id] or (x and x.commodity)) or nil }
    end
    return nil
end

local function pairInfo(id, staleToo)
    local pair = Data.ESSENCE_PAIR[id]
    local other = pair and priceInfo(pair.other, staleToo)
    if other then return { p = math.floor(other.p * pair.factor + 0.5), src = "pair", pair = other, t = other.t } end
    return nil
end

--- A price fresher than a day first (own, then the other essence form), then an older one.
function ns.PriceInfo(id)
    return priceInfo(id) or pairInfo(id) or priceInfo(id, true) or pairInfo(id, true)
end

--- Material price each (copper): ns.PriceInfo's.
function ns.PriceOf(id)
    local info = ns.PriceInfo(id)
    return info and info.p
end

--- The mark a table puts before a price (UI.md Tables 2): "*" the last one seen, "~" the other essence form, "^" held
--- at its ceiling, "m" a thin market's median. nil for a scan's own average (one mark: the first that applies).
function ns.PriceMark(info)
    if not info then return nil end
    if info.src == "last" then return "*" end
    if info.src == "pair" then return "~" end
    if info.capped then return "^" end
    if info.thin then return "m" end
    return nil
end

--- What a price mark means, for its tooltip; nil for a scan's own average.
function ns.PriceNote(info)
    if not info then return nil end
    if info.src == "last" then
        return "* The last price seen: the last scan found none listed"
    elseif info.src == "pair" then
        return "~ From the other essence form (3 lesser = 1 greater)"
    elseif info.capped then
        return "^ Held at its calculated ceiling: the scan's price " .. ns.Money(info.raw, "raw") .. " was far over "
            .. "its prices of the last 24 hours"
    elseif info.thin then
        return "m A thin market: the median of the cheapest units, not their average (they spread over "
            .. ns.Prices.THIN_SPAN .. " x the cheapest)"
    end
    return nil
end

--- Where the price shown comes from, in words, for a line that says it ("avg of the cheapest 20, scanned 5 min ago";
--- the last price seen, the other essence form, a ceiling or a median say so): nil without a price.
function ns.PriceSource(info)
    if not (info and info.p) then return nil end
    local what
    if info.src == "last" then what = "the last price seen"
    elseif info.src == "pair" then what = "from the other essence form"
    elseif info.capped then what = "held at its calculated ceiling"
    elseif info.thin then what = "the median of a thin market"
    elseif info.one then what = "the cheapest buyout"
    else what = info.units and string.format("avg of the cheapest %d", info.units) or "the scan's average" end
    return what .. (info.t and (", scanned " .. ns.LastScan.AgoText(math.max(0, time() - info.t))) or "")
end

function ns.PriceEntry(id) return ns.db.prices[id] end

function ns.Cut() return ns.db.settings.cut end

------------------------------------------------------------------ forecast (SDD 3, 96)

-- The sell price ratios and deposit rates, worked out when first asked for after the ledger or the prices changed.
local forecast

local function priceAt(id, t)
    return (Model.PairPrice(id, function(x) return ns.History.At(ns.db.history, x, t) end))
end

-- The material's value when a sale was posted: the post of that material at that price each made before the
-- sale (SalvagerDB.posted: its own `val`, else the price history then), else the value at the sale. Kept on the
-- sale (`val`), so it is looked up once.
local function valueAtPost(s)
    local each = s.each or (s.gross / s.count)
    local t = s.t or 0
    local posted = ns.db.posted or {}
    local v
    for i = #posted, 1, -1 do
        local p = posted[i]
        if p.itemID == s.id and p.each and math.abs(p.each - each) < 1 and (p.t or 0) <= t then
            v, t = p.val, p.t
            break
        end
    end
    v = v or priceAt(s.id, t)
    s.val = v
    return v
end

--- The deposit of one unit in one post: from your posts of it, else from the game (the post duration you use).
--- @return number|nil copper (may be a fraction)
function ns.UnitDeposit(id)
    local c, q = 0, 0
    for _, p in ipairs(ns.db.posted or {}) do
        if p.itemID == id and p.deposit and (p.qty or 0) > 0 then c, q = c + p.deposit, q + p.qty end
    end
    if q > 0 then return c / q end
    local AH = C_AuctionHouse
    if AH and AH.CalculateCommodityDeposit then
        local ok, d = pcall(AH.CalculateCommodityDeposit, id, ns.db.settings.postDuration, 1)
        if ok and tonumber(d) then return tonumber(d) end
    end
    return nil
end

local function forecastData()
    if not forecast then
        local deposits = {}
        local function unit(id)
            if deposits[id] == nil then deposits[id] = ns.UnitDeposit(id) or false end
            return deposits[id] or nil
        end
        forecast = {
            ratios = Ledger.SellRatios(ns.db.ledger, valueAtPost, time()),
            deposits = Ledger.DepositRates(ns.db.ledger, unit, time()),
            unit = unit,
            times = Ledger.TimesToSell(ns.db.ledger, ns.db.posted, time()),
            results = Ledger.Results(ns.db.ledger, time()),
            shapes = Ledger.Shapes(ns.db.ledger, time()),
            blended = {},
        }
    end
    return forecast
end

function ns.ForecastChanged() forecast = nil end
for _, event in ipairs({ "SALVAGER_LEDGER", "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS" }) do
    ns.On(event, ns.ForecastChanged)
end

--- The sell price ratio of a material: what one unit sells for against its value (SDD 3).
--- @return table { ratio, n (the weight of your sales of it by age, SDD 118), count (the sales), few (n under
---   Ledger.FORECAST_MIN_SALES) }
function ns.SellRatio(id)
    local r = forecastData().ratios
    return r[id] or { ratio = r.all.ratio, n = 0, count = 0, few = true }
end

--- Time to sell of a material (SDD 100): post to sale, the median of your sales, recent ones weighing more (SDD 118).
--- @return table { seconds (nil: no sale of any material), n (the weight of its sales), count (its sales), few }
function ns.TimeToSell(id)
    local t = forecastData().times
    return t[id] or { seconds = t.all.seconds, n = 0, count = 0, few = true }
end

local function timeOf(id)
    local x = ns.TimeToSell(id)
    return x.seconds, x.few
end

--- A time in seconds as text: "< 1 min", "12 min", "3 h 05 min", "2 d 4 h".
function ns.DurationText(seconds)
    if not seconds then return "-" end
    if seconds < 60 then return "< 1 min" end
    local m = math.floor(seconds / 60 + 0.5)
    if m < 60 then return m .. " min" end
    if m < 48 * 60 then return string.format("%d h %02d min", math.floor(m / 60), m % 60) end
    local h = math.floor(m / 60 + 0.5)
    return string.format("%d d %d h", math.floor(h / 24), h % 24)
end

-- (The forecast's "*": a value of few sales that leans on all your sales together, the Gear details' days to sell.)
ns.FEW_SALES_NOTE = "* few sales: weighing under 5, it leans on all your sales together."
-- (The Materials' "*": the material's own median of few sales, nothing blended in, SDD 183.)
ns.FEW_OWN_NOTE = "* few sales: your sales of it weigh under 5 (a sale counts 0.5^(its age in days / 30)), so its "
    .. "own median can still move a lot."

--- The material's own median sell price ratio and time to sell, as the Materials and its tooltip show them: its sales
--- only, never blended with all your sales (that blend is the forecast's, ns.SellRatio, ns.TimeToSell).
--- @return number|nil median (nil: no sale of it), table the forecast's entry (n, count, few)
function ns.OwnSellRatio(id)
    local r = ns.SellRatio(id)
    return (r.count or 0) > 0 and r.measured or nil, r
end
function ns.OwnTimeToSell(id)
    local x = ns.TimeToSell(id)
    return (x.count or 0) > 0 and x.measured or nil, x
end

--- The material's own median time to sell as text (ns.OwnTimeToSell), grey with "*" when its sales weigh under the
--- floor (UI.md Data 2; the column's help and the row's hover say what the "*" means, ns.FEW_OWN_NOTE); no sale of
--- it: a grey "-".
function ns.TimeToSellText(id)
    local seconds, x = ns.OwnTimeToSell(id)
    if not seconds then return "|cff808080-|r" end
    local text = ns.DurationText(seconds)
    if x.few then return "|cff808080" .. text .. "*|r" end
    return text
end

--- Days until the materials of one disenchant sell (Model.DaysToSell over its value parts), at least 1.
--- @return number|nil days, boolean few, number|nil seconds (before the 1 day floor)
function ns.DaysToSell(parts) return Model.DaysToSell(parts, timeOf) end

local function kindOf(id)
    local m = Data.MATERIAL_BY_ID[id]
    return m and m.kind
end

--- The learned Salvager shape of a result (SDD 118, Model.ShapeDist): its quantities with the Salvager, from your
--- results of its material kind in every band, the community rule (Options) as the prior.
--- @return table|nil { [quantity] = chance }, table|nil the shape (Model.LearnedShape: dist, n, top, few)
function ns.SalvagerShape(r)
    return Model.ShapeDist(r, forecastData().shapes.on, kindOf, ns.db.settings.salvagerChance)
end

--- The learned Salvager shape of one material kind, read at width m (the Odds' "?", the specs).
function ns.KindShape(kind, m, bonus)
    return Model.LearnedShape(forecastData().shapes.on[kind], m, bonus and ns.db.settings.salvagerChance or 0)
end

--- What one disenchant of this band gives, as the forecast counts it (SDD 99, 118): the table, with the Salvager its
--- quantities by the learned shape of each material kind, blended with your own results of the band with the same
--- Salvager state, each weighted by its age. `salvager` nil = as for buying.
--- @return table|nil outcomes (Model.Blended)
function ns.Outcomes(quality, classID, ilvl, salvager)
    local o = Model.Outcomes(quality, classID, ilvl)
    if not o then return nil end
    if salvager == nil then salvager = ns.SalvagerForBuy() end
    local f = forecastData()
    local key = Ledger.BandKey(quality, classID, o.band)
    local cacheKey = key .. (salvager and ":s" or "")
    if not f.blended[cacheKey] then
        local seen = f.results[key]
        f.blended[cacheKey] = Model.Blended(o, seen and seen[salvager and "on" or "off"],
            { salvager = salvager, salvagerChance = ns.db.settings.salvagerChance,
                shapeOf = function(r) return (ns.SalvagerShape(r)) end })
    end
    return f.blended[cacheKey]
end

--- Deposits lost per unit sold of a material, copper.
--- @return number copper, table|nil its rate (Ledger.DepositRates), number share of one post's deposit
function ns.DepositPerUnit(id)
    local f = forecastData()
    local rate = f.deposits[id]
    local k = rate and rate.k or f.deposits.all.k
    return k * (f.unit(id) or 0), rate, k
end

--- What one unit of a material is worth to the forecast: price × sell price ratio, after the cut, less the
--- deposits lost per unit sold (Model.UnitValue). The statement's stock and the Reports' Materials value use it.
function ns.UnitValue(id) return Model.UnitValue(id, ns.PriceOf, ns.ValueOptions()) end
--- One unit of stock: an essence at the better of its two forms (Model.StockUnitValue).
function ns.StockUnitValue(id) return Model.StockUnitValue(id, ns.PriceOf, ns.ValueOptions()) end

--- The material's own median sell price ratio as text (ns.OwnSellRatio): "99.8%", grey with "*" when its sales weigh
--- under the floor (UI.md Data 2); no sale of it: a grey "-".
function ns.SellRatioText(id)
    local ratio, r = ns.OwnSellRatio(id)
    if not ratio then return "|cff808080-|r" end
    local text = string.format("%.1f%%", ratio * 100)
    if r.few then return "|cff808080" .. text .. "*|r" end
    return text
end

local function ratioOf(id)
    if ns.db.settings.ahPricesOnly then return 1 end
    return ns.SellRatio(id).ratio
end
local function depositOf(id) return (ns.DepositPerUnit(id)) end

--- The options of the forecast (Model.Value, Model.LossChance): the Salvager bonus, the cut, the sell price
--- ratio and the deposits lost. `salvager` nil = as for buying.
function ns.ValueOptions(salvager)
    local s = ns.db.settings
    if salvager == nil then salvager = ns.SalvagerForBuy() end
    return { salvager = salvager, salvagerChance = s.salvagerChance, cut = s.cut, ratio = ratioOf, deposit = depositOf }
end

--- The Scan settings' "Max loss risk" in percent, or nil when it is off (empty, 0 or 100: every gear shows).
function ns.MaxLossRisk()
    local n = math.floor(tonumber(ns.db.settings.maxLossRisk) or 0)
    if n <= 0 or n >= 100 then return nil end
    return n
end

--- A loss risk (0 to 1) in whole percent, as every table shows it (ns.LoseText); nil when not known.
function ns.LosePercent(lose)
    if not lose then return nil end
    return math.floor(lose * 100 + 0.5)
end

--- Can the player use the Arcane Salvager now (recipe known or one in the bags)?
function ns.HasSalvager()
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, Data.SALVAGER_RECIPE_SPELL)
        if ok and known then return true end
    end
    local ok, n = pcall(GetItemCount, Data.SALVAGER_ITEM, true)
    return ok and (n or 0) > 0
end

--- Whether buy prices include the Salvager bonus: the main window's "Arcane Salvager" box. Until it is settled
--- (ns.SettleSalvager), the old setting's rule: "on", "off", or "auto" = the player can use it now.
function ns.SalvagerForBuy()
    local s = ns.db.settings
    if s.salvagerBuy ~= nil then return s.salvagerBuy and true or false end
    if s.salvager == "on" then return true end
    if s.salvager == "off" then return false end
    return ns.HasSalvager()
end

ns.SALVAGER_BOX_HELP = "Checked: the scan values the gear with the Arcane Salvager's bonus (one extra dust or "
    .. "essence some of the time, learned from your disenchants near it), so the buy limits are higher.\n\n"
    .. "Check it when you disenchant near the Arcane Salvager. Unchecked: valued without the bonus.\n\n"
    .. "Your disenchants are counted with or without the Salvager from its effect on you, whatever this box says."

--- The box's value from the old setting, once (0.4.0): "on" checked, "off" unchecked, "auto" checked when the player
--- can use the Salvager now (the recipe known or one in the bags). Called when the bags are known: the auction house
--- opens, or the main window shows. Then the box is the only source.
function ns.SettleSalvager()
    local s = ns.db.settings
    if s.salvagerBuy ~= nil then return end
    local old = s.salvager or "auto"
    s.salvagerBuy = ns.SalvagerForBuy()
    s.salvager = nil
    ns.Log("INFO", "options", string.format("Arcane Salvager box %s (from the old setting %s)",
        s.salvagerBuy and "checked" or "unchecked", old), { salvagerBuy = s.salvagerBuy, old = old })
end

--- The box clicked (or /salv salvager on|off).
function ns.SetSalvagerForBuy(on)
    ns.db.settings.salvagerBuy = on and true or false
    ns.db.settings.salvager = nil
    ns.Log("INFO", "options", "Arcane Salvager bonus in buy prices " .. (on and "on" or "off"),
        { salvagerBuy = on and true or false })
    ns.Fire("SALVAGER_SETTINGS")
end

--- Expected value of disenchanting one item.
--- @return table|nil value (Model.Value), outcomes
function ns.ItemValue(linkOrID, ilvl, quality, classID, salvager)
    if ns.NoDisenchant(ns.ItemID(linkOrID)) then return nil end
    classID = classID or ns.ClassOf(linkOrID)
    quality = quality or ns.QualityOf(linkOrID)
    ilvl = ilvl or ns.ItemLevelOf(linkOrID)
    if not (classID and quality and ilvl) then return nil end
    local opts = ns.ValueOptions(salvager)
    local outcomes = ns.Outcomes(quality, classID, ilvl, opts.salvager)
    if not outcomes then return nil end
    local v = Model.Value(outcomes, ns.PriceOf, opts)
    return v, outcomes
end

--- True when a material that makes up a big share of the value has no price.
function ns.MissingMajor(value, outcomes)
    if #value.missing == 0 then return false end
    for _, id in ipairs(value.missing) do
        for _, r in ipairs(outcomes.results) do
            if r.id == id and r.chance >= 0.15 then return true end
        end
    end
    return false
end

--- Seconds after which a material price shows as old.
function ns.PriceOldAfter()
    local every = ns.db.settings.priceRescan
    if every > 0 then return every * 60 * 2 end
    return ns.db.settings.priceMaxAge
end

-- The gear qualities, by the game's names and colors.
ns.QUALITY_NAME = { [2] = "Uncommon", [3] = "Rare", [4] = "Epic" }
ns.QUALITY_COLOR = { [2] = "|cff1eff00", [3] = "|cff0070dd", [4] = "|cffa335ee" }
-- The Arcane Salvager's own color (light blue, 12:1 on the dark panels): what comes with the Salvager's bonus. Not the
-- green of a gain, not a quality's blue (UI.md Controls 12).
ns.SALVAGER_COLOR = "|cff66e0ff"

--- "Uncommon armor, item level 26-30", with the game's quality color.
function ns.BandName(quality, classID, band)
    local names, colors = ns.QUALITY_NAME, ns.QUALITY_COLOR
    local list = quality == 2 and Data.GREEN or quality == 3 and Data.BLUE or quality == 4 and Data.PURPLE or {}
    local lo = 1
    for _, row in ipairs(list) do
        if row.up == band then break end
        lo = row.up + 1
    end
    return (colors[quality] or "") .. (names[quality] or "?") .. (classID == Data.CLASS_WEAPON and " Weapons" or " Armor")
        .. "|r|cffffd100, item level " .. lo .. ((band or 0) >= 999 and "+" or ("-" .. tostring(band))) .. "|r"
end

--- The short form for narrow columns: "Uncommon Armor 26-30".
function ns.BandShort(quality, classID, band)
    return (ns.BandName(quality, classID, band):gsub("|r|cffffd100, item level ", " |r|cffffd100"))
end

ns.CLASS_LABEL = { [Data.CLASS_ARMOR] = "Armor", [Data.CLASS_WEAPON] = "Weapons" }

--- A quality's name in its color: "Uncommon".
function ns.QualityText(quality)
    return (ns.QUALITY_COLOR[quality] or "") .. (ns.QUALITY_NAME[quality] or "?") .. "|r"
end

--- An item level band as its range only: "26-30", "61+".
function ns.BandRange(quality, band)
    return ns.BandName(quality, nil, band):match("item level (.-)|r$") or tostring(band)
end

--- Group headings that open and close (UI.md Tables 15), the one way for every table: the state of one table's
--- headings, kept in the saved data. SalvagerDB.groups[id] = { [key] = true } for each heading that is not in the
--- table's first state (closed where headings start open, open where they start closed).
function ns.GroupState(id)
    local all = ns.db.groups
    all[id] = all[id] or {}
    return all[id]
end

--- Collapse all / Expand all (SDD 149): `mode` "closed" or "open" for every heading of the table whose state this is.
--- Kept in the state under GROUP_ALL, { mode, done = { [key] = true } }: each heading takes the mode once, the first
--- time it is drawn after the click (ns.GroupOpen), so the headings under a closed one follow it when they show, and
--- a later click on one heading flips it as before and is kept.
local GROUP_ALL = "__all"
ns.GROUP_ALL = GROUP_ALL
function ns.GroupAll(state, mode)
    assert(mode == "open" or mode == "closed", "ns.GroupAll: mode open or closed")
    state[GROUP_ALL] = { mode = mode, done = {} }
end

--- Is the heading `key` of `state` open (`closedFirst`: it starts closed)? The one reader of a heading's state: it
--- applies a Collapse all / Expand all not yet applied to it first (ns.GroupAll).
function ns.GroupOpen(state, key, closedFirst)
    local all = state[GROUP_ALL]
    if type(all) == "table" and (all.mode == "open" or all.mode == "closed") and key ~= GROUP_ALL then
        if type(all.done) ~= "table" then all.done = {} end
        if not all.done[key] then
            all.done[key] = true
            -- (Flipped from the first state: open where it starts closed, closed where it starts open.)
            state[key] = ((all.mode == "open") == (closedFirst and true or false)) or nil
        end
    end
    local flipped = state[key] and true or false
    return (closedFirst and flipped) or (not closedFirst and not flipped)
end

--- Makes `row` a heading that opens and closes: `row.open` (its arrow: Widgets.GroupArrow) and `row.onClick` (a click
--- anywhere on the row flips it in `state`, then `changed()`). `closedFirst`: the heading starts closed.
--- @return boolean open
function ns.HeadingToggle(row, state, key, changed, closedFirst)
    local open = ns.GroupOpen(state, key, closedFirst)
    row.open = open
    row.onClick = function()
        state[key] = (not state[key]) or nil
        if changed then changed() end
    end
    return open
end

--- Lists of several gear types, qualities and bands are grouped one way everywhere (the user, 2026-11-26):
--- gear type (Armor, then Weapons), quality under it (Uncommon, Rare, Epic), then each band by its range only.
--- `entries` = { { quality, classID, band, ... } }. `row(e)` = the row of one entry (its first cell is set to
--- the range); `head(list, label, level)` = a heading row for a group (level 1 = gear type, 2 = quality),
--- or nil for a plain heading. Headings have `head = true`; every row has `section` (its quality group).
--- @return table rows
--- `opts.collapsed` = { [key] = true } closes a heading (key "<classID>" or "<classID>:<quality>"): its rows
--- are left out; with it the headings open and close (ns.HeadingToggle: `open`, `onClick`, then `opts.changed()`).
--- Pass ns.GroupState(<table>) so the state is remembered. `opts.children(e)`: rows under a band's row (key
--- "<classID>:<quality>:<band>").
function ns.GroupedRows(entries, row, head, indent, opts)
    indent = indent or 22
    opts = opts or {}
    local collapsed = opts.collapsed
    local function toggle(h, key)
        if collapsed then ns.HeadingToggle(h, collapsed, key, opts.changed) end
    end
    local rows, section = {}, 0
    for _, classID in ipairs({ Data.CLASS_ARMOR, Data.CLASS_WEAPON }) do
        local ofType = {}
        for _, e in ipairs(entries) do if e.classID == classID then ofType[#ofType + 1] = e end end
        if #ofType > 0 then
            section = section + 1
            local label = "|cffffd100" .. ns.CLASS_LABEL[classID] .. "|r"
            local h = head and head(ofType, label, 1) or { cells = { label } }
            h.head, h.section = true, section
            toggle(h, tostring(classID))
            rows[#rows + 1] = h
            for _, quality in ipairs((collapsed and collapsed[tostring(classID)]) and {} or { 2, 3, 4 }) do
                local of = {}
                for _, e in ipairs(ofType) do if e.quality == quality then of[#of + 1] = e end end
                if #of > 0 then
                    section = section + 1
                    table.sort(of, function(a, b) return (a.band or 0) < (b.band or 0) end)
                    local qLabel = ns.QualityText(quality)
                    local qh = head and head(of, qLabel, 2) or { cells = { qLabel } }
                    qh.head, qh.section, qh.indent = true, section, indent
                    local qKey = classID .. ":" .. quality
                    toggle(qh, qKey)
                    rows[#rows + 1] = qh
                    for _, e in ipairs((collapsed and collapsed[qKey]) and {} or of) do
                        local r = row(e)
                        r.cells[1] = ns.BandRange(e.quality, e.band)
                        -- (A click on a band's row shows its odds, ns.RowClick: every table of bands alike.)
                        r.bandRef = r.bandRef or { quality = e.quality, classID = e.classID, band = e.band }
                        r.indent, r.section = 2 * indent, section
                        rows[#rows + 1] = r
                        -- `opts.children(e)`: rows under the band (the Charts' gear in it). With some, the band is a
                        -- heading that sorts with the other bands (`group`, `item`) and opens and closes.
                        local kids = opts.children and opts.children(e)
                        if kids and #kids > 0 then
                            r.group, r.item = true, true
                            local open = true
                            if collapsed then open = ns.HeadingToggle(r, collapsed, qKey .. ":" .. tostring(e.band), opts.changed) end
                            if open then
                                for _, k in ipairs(kids) do
                                    k.indent, k.section = 3 * indent, section
                                    rows[#rows + 1] = k
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return rows
end

--- The item level bands, as the scan's level filter offers them: { { up, label }, ... }.
--- They are the bands of green gear: 1-15, 16-20, ... 61+.
--- (Made once: the table is fixed, and every filter reads it per row. Read only.)
local levelBands
function ns.LevelBands()
    if levelBands then return levelBands end
    local out, lo = {}, 1
    for _, row in ipairs(Data.GREEN) do
        out[#out + 1] = { up = row.up, label = lo .. (row.up >= 999 and "+" or ("-" .. row.up)) }
        lo = row.up + 1
    end
    levelBands = out
    return out
end

--- Does the scan look at this item level of this item class (Data.CLASS_ARMOR or CLASS_WEAPON)? Its band is ticked
--- for that gear type, and it is inside that type's item level range.
function ns.LevelAllowed(ilvl, classID)
    local s = ns.TypeFilter(classID)
    if s.ilvlMin > 0 and ilvl < s.ilvlMin then return false end
    if s.ilvlMax > 0 and ilvl > s.ilvlMax then return false end
    for _, row in ipairs(Data.GREEN) do
        if ilvl <= row.up then return not s.levelBandsOff[row.up] end
    end
    return true
end

--- Is any scan running?
function ns.Busy()
    return (ns.Prices and ns.Prices.scanning) or (ns.Scanner and ns.Scanner.state ~= "idle") or ns.scanBothPending or false
end

--- Material prices first, then the gear scan. `clear` = asked for by a click: the Scan List starts empty.
function ns.ScanBoth(clear)
    if not ns.Queue.open then ns.Print("open the auction house first") return end
    -- A click while a scan runs is taken, and said (UI.md Actions 1; BUG-11): it runs when that scan is done.
    if ns.scanBothPending then
        ns.Print("Scan both is running already")
        ns.Log("INFO", "ui", "Scan once: Both clicked while it runs: it goes on", { action = "both" })
        return
    end
    if ns.Busy() then
        ns.Defer("both", function() return not ns.Busy() end, function() ns.ScanBoth(clear) end, "Scan both",
            "the scan now running is done")
        return
    end
    if clear then ns.Scanner.ClearDeals() end
    ns.scanBothPending = true
    ns.Log("INFO", "scan", "scan both: materials, then gear")
    ns.Prices.Scan()
    ns.Fire("SALVAGER_SCAN")
end

--- The gear type of an item class: "weapons" for Data.CLASS_WEAPON, else "armor".
function ns.GearKind(classID)
    if classID == "weapons" or classID == "armor" then return classID end
    return classID == Data.CLASS_WEAPON and "weapons" or "armor"
end

--- The scan's filters of one gear type ("armor" | "weapons", or its item class), SDD 163.
function ns.TypeFilter(kind)
    return ns.db.settings.typeFilters[ns.GearKind(kind)]
end

--- Is this gear type ("weapons" or "armor") scanned?
function ns.GearTypeOn(kind) return ns.TypeFilter(kind).on and true or false end

--- Turns one gear type on or off. At least one stays on.
function ns.SetGearType(kind, on)
    local other = kind == "armor" and "weapons" or "armor"
    if not on and not ns.GearTypeOn(other) then
        ns.Print("at least one gear type must stay on")
    else
        ns.TypeFilter(kind).on = on and true or false
    end
    ns.Log("INFO", "options", string.format("%s scanned: %s", kind, ns.GearTypeOn(kind) and "on" or "off"),
        { kind = kind, on = ns.GearTypeOn(kind) })
    ns.Fire("SALVAGER_SETTINGS")
end

--- Which item classes the gear scan includes: { [2] = bool, [4] = bool }.
function ns.GearClasses()
    return { [Data.CLASS_WEAPON] = ns.GearTypeOn("weapons"), [Data.CLASS_ARMOR] = ns.GearTypeOn("armor") }
end

ns.On("SALVAGER_PRICES_DONE", function()
    if ns.scanBothPending then
        ns.scanBothPending = false
        ns.Scanner.Scan()
    end
end)
ns.On("AUCTION_HOUSE_CLOSED", function() ns.scanBothPending = false end)

ns.BandKey = Ledger.BandKey

--- The recommended buy limit: value after cut minus the minimum profit.
--- What a buy limit is measured from: the average value, or with cautious pricing the value with
--- every material at its lowest amount (with the Salvager's average extra units while its box is checked).
--- For a band whose rule is inferred (not measured on Forever, SDD 116) the pessimistic value, when lower: no unproven
--- upside in the limit. `outcomes` (ns.Outcomes) may be nil: the average alone.
--- @return number copper, boolean true when the pessimistic value set it
function ns.LimitBasis(v, outcomes)
    local basis = ns.db.settings.cautious and v.low or v.net
    if outcomes and Model.Evidence(outcomes) == "inferred" then
        local sp = ns.Spread(outcomes)
        if sp.low and sp.low.value < basis then return sp.low.value, true end
    end
    return basis, false
end

--- The range of one disenchant of a band at today's prices (Model.Spread, SDD 116), as buying counts it.
function ns.Spread(outcomes)
    return Model.Spread(outcomes, ns.PriceOf, ns.ValueOptions(outcomes.salvager))
end

--- The recommended limit of a piece worth `net`, by its gear type's Min profit and Min return (`classID`).
--- @return number limit, string rule ("profit" | "return")
function ns.RecommendedLimit(net, classID)
    local t = ns.TypeFilter(classID)
    return Model.MaxBuy(net, t.minProfit, t.minReturn)
end

--- The buy limit in use: the one set by hand for this band, else the recommended one.
--- @return number copper, boolean manual
--- A limit set by hand is never above the value: when material prices fall, it does not buy at a loss.
function ns.BuyLimit(quality, classID, band, net)
    local o = band and ns.db.settings.limitOverride[ns.BandKey(quality, classID, band)]
    if o then return (net and math.min(o, net) or o), true end
    return (ns.RecommendedLimit(net, classID)), false
end

------------------------------------------------------------------ whole-unit outcomes and the range (SDD 116)

local SIGN_GREEN, SIGN_RED, SIGN_GREY = "|cff40ff40", "|cffff4040", "|cff808080"

--- "2 Soul Dust": one outcome of a disenchant, in whole units.
function ns.OutcomeWhat(x) return x.qty .. " " .. ns.MaterialName(x.id) end

--- A profit with its sign, in full (gold, silver and copper), green when it gains, red when it loses.
function ns.SignedProfit(c)
    return (c >= 0 and SIGN_GREEN or SIGN_RED) .. Util.SignedMoney(c, true) .. "|r"
end

--- A range cell's lines (the user, 2026-11-30: "one value per line"): low, avg and high, one under the other, three
--- lines. Where the three texts are equal (one possible outcome: one material, one quantity) the value alone, on one
--- line (the user, 2026-11-30: "Items that can only give one material as a result of a disenchant don't need a
--- range"). The table makes the row as tall as its lines (Widgets.List, `col.stack`).
--- A part that is due and was not saved (`low` or `high` nil: a purchase from before 0.4.0 has no range) is a grey "-"
--- on its line: no estimate stands in, and the row keeps its three lines (the user, 2026-12-02; SDD 180).
ns.NO_PART = SIGN_GREY .. "-|r"
function ns.StackText(low, avg, high)
    if low ~= nil and low == avg and avg == high then return avg end
    return (low or ns.NO_PART) .. "\n" .. avg .. "\n" .. (high or ns.NO_PART)
end

--- The profit range cell (Scan list, Ledger Purchases, Bands Breakdown): pessimistic, average and optimistic profit on three
--- lines (ns.StackText), each green or red by its sign; a grey "?" after the optimistic one when it is not proven on
--- Forever. Where the three are equal: the average alone (with its "?"). Without a low and a high: the average alone
--- too, but with `due` (a range is due and was not saved: SDD 180) the average between two dashes, on three lines;
--- `avg` nil with `due`: three dashes.
function ns.RangeText(low, avg, high, unproven, due)
    local mark = unproven and (SIGN_GREY .. "?|r") or ""
    if not (low and high) then
        if not due then return ns.SignedProfit(avg) end
        return ns.StackText(nil, avg and ns.SignedProfit(avg) or ns.NO_PART, nil)
    end
    local lo, mid, hi = ns.SignedProfit(low), ns.SignedProfit(avg), ns.SignedProfit(high)
    if lo == mid and mid == hi then return mid .. mark end
    return ns.StackText(lo, mid, hi .. mark)
end

--- A weight of results or sales (SDD 118) as text: whole when it is about whole ("539"), else one decimal ("412.3").
function ns.WeightText(n)
    n = n or 0
    if math.abs(n - math.floor(n + 0.5)) < 0.05 then return tostring(math.floor(n + 0.5)) end
    return string.format("%.1f", n)
end

--- "N weighted results", grey "(few results)" after it under Model.FEW_RESULTS (UI.md Data 2).
function ns.WeightedResultsText(n, few)
    return ns.WeightText(n) .. " weighted " .. (math.abs((n or 0) - 1) < 0.05 and "result" or "results")
        .. (few and " |cff808080(few results)|r" or "")
end

-- How the forecast learns (SDD 118), in two lines: the Odds' "?" and the Options' help.
ns.LEARNING_LINES = {
    "Learning: your disenchants move the game's table per band (the table counts as 50), and the Salvager bonus is "
        .. "learned per material kind from all your bands (the 50% rule counts as 50 results).",
    "Recent results weigh more: each counts 0.5^(its age in days / 30), so today's count 1 and a month old 0.5; "
        .. "nothing is deleted.",
}

--- Where a band's rule comes from, in words (Model.Evidence).
ns.EVIDENCE_TEXT = {
    observed = "observed: rests on your own disenchants of this band",
    documented = "documented: the game's disenchant table (with the Salvager rule)",
    inferred = "inferred: not measured on Forever (Classic's rule)",
}
ns.NOT_PROVEN = "not proven on Forever"

--- A lose chance (0 to 1) as text: green under 30%, yellow 30% or more, red 60% or more.
function ns.LoseText(lose)
    if not lose then return "-" end
    local pct = ns.LosePercent(lose)
    local color = pct >= 60 and "|cffff4040" or pct >= 30 and "|cffffd100" or "|cff40ff40"
    return color .. pct .. "%|r"
end

function ns.SetLimitOverride(quality, classID, band, copper)
    local key = ns.BandKey(quality, classID, band)
    ns.db.settings.limitOverride[key] = copper
    ns.Log("INFO", "options", string.format("buy limit of %s set to %s", key, copper and ns.Money(copper, "raw") or "recommended"),
        { band = key, limit = copper })
    ns.Fire("SALVAGER_SETTINGS")
end

--- Buy limits per disenchant band, for the Limits window.
--- @return table  rows { quality, lo, up, armor = {value, recommended, limit, manual, missing}, weapon = {...} }
--- `all` = every quality, whatever the scan looks at (the Limits window); else a type's side is nil where that gear
--- type's scan skips the quality, and a row is left out where both do.
function ns.Limits(all)
    local rows = {}
    local qa, qw = ns.TypeFilter("armor").qualities, ns.TypeFilter("weapons").qualities
    local opts = ns.ValueOptions()
    local function one(quality, classID, ilvl)
        local o = ns.Outcomes(quality, classID, ilvl, opts.salvager)
        if not o then return nil end
        local v = Model.Value(o, ns.PriceOf, opts)
        local basis, fromLow = ns.LimitBasis(v, o)
        local limit, manual = ns.BuyLimit(quality, classID, o.band, basis)
        local recommended, rule = ns.RecommendedLimit(basis, classID)
        return { value = v.net, recommended = recommended, rule = rule, limit = limit, manual = manual, fromLow = fromLow,
            missing = #v.missing > 0, blocked = ns.MissingMajor(v, o), quality = quality, classID = classID,
            band = o.band }
    end
    for _, q in ipairs({ { 2, Data.GREEN }, { 3, Data.BLUE }, { 4, Data.PURPLE } }) do
        local armorOn, weaponOn = all or qa[q[1]], all or qw[q[1]]
        if armorOn or weaponOn then
            local lo = 1
            for _, row in ipairs(q[2]) do
                local ilvl = math.min(row.up, 70)
                rows[#rows + 1] = { quality = q[1], lo = lo, up = row.up,
                    armor = armorOn and one(q[1], Data.CLASS_ARMOR, ilvl) or nil,
                    weapon = weaponOn and one(q[1], Data.CLASS_WEAPON, ilvl) or nil }
                lo = row.up + 1
            end
        end
    end
    return rows
end

------------------------------------------------------------------ load

--- Rolls up the records older than the Options' "Days kept in full" (Ledger.Archive, SDD 126, 133): at load, every
--- hour and when that setting changes. One Log line when it did something.
function ns.RollUp()
    local days, maxFull = Ledger.FullBounds(ns.db.settings.fullDays)
    local r = Ledger.Archive(ns.db.ledger, time(), { posted = ns.db.posted, valueAt = valueAtPost, fullDays = days,
        maxFull = maxFull })
    if r.disenchants + r.sales + r.posts + r.merged == 0 then return r end
    ns.Log("INFO", "ledger", string.format("rolled up %d disenchants and %d sales from before %s into the archive, %d "
        .. "posts from then dropped%s%s (totals and learning kept)", r.disenchants, r.sales, Util.FormatDateTime(r.upTo),
        r.posts, r.early and string.format(" (past %d records of one kind)", maxFull or 0) or "",
        r.merged > 0 and string.format(", %d older days merged per 30 days", r.merged) or ""),
        { disenchants = r.disenchants, sales = r.sales, posts = r.posts, merged = r.merged, upTo = r.upTo,
            early = r.early or nil })
    if ns.ForecastChanged then ns.ForecastChanged() end
    return r
end

local ROLL_UP_EVERY = 3600
local function rollUpEveryHour()
    ns.RollUp()
    C_Timer.After(ROLL_UP_EVERY, rollUpEveryHour)
end
ns.On("SALVAGER_READY", function() C_Timer.After(ROLL_UP_EVERY, rollUpEveryHour) end)

-- Settings of a second price source that is gone (SDD 166): dropped from the saved settings.
local REMOVED_SETTINGS = { "tsmData", "tsmPrices", "tsmRealm" }

--- The settings of older versions, once, before the defaults fill the rest (the user, 2026-11-29):
---   the settings of the price source removed in 0.4.52 (SDD 166) go;
---   timeZone "local" (the old default) -> "clock" (Follow clock settings, the new default), once (timeClock);
---   the scan filters shared by both gear types up to 0.4.44 (qualities, levelBandsOff, ilvlMin, ilvlMax, minProfit,
---   minReturn, maxPrice; gearClasses "both" | "armor" | "weapons" as each type's on flag) -> a copy in each of
---   typeFilters.armor and typeFilters.weapons (SDD 163); then the old keys go. Min price is new: 0 (none).
--- @return table the lines to log: { { message, data }, ... }
function ns.MigrateSettings(s)
    local out = {}
    if type(s) ~= "table" then return out end
    for _, k in ipairs(REMOVED_SETTINGS) do s[k] = nil end
    -- The required-level filter left with it (the user, 2026-12-01: the main window's Scan tab sets what is scanned).
    if (tonumber(s.minLevel) or 0) > 0 or (tonumber(s.maxLevel) or 0) > 0 then
        out[#out + 1] = { string.format("required levels %s-%s: the filter is gone, the Scan tab's item levels and "
            .. "bands set what is scanned", tostring(s.minLevel or 0), tostring(s.maxLevel or 0)),
            { minLevel = s.minLevel, maxLevel = s.maxLevel } }
    end
    s.minLevel, s.maxLevel = nil, nil
    local OLD = { "qualities", "levelBandsOff", "ilvlMin", "ilvlMax", "minProfit", "minReturn", "maxPrice", "gearClasses" }
    local any = false
    for _, k in ipairs(OLD) do if s[k] ~= nil then any = true end end
    if any and type(s.typeFilters) ~= "table" then
        local function copy(v)
            if type(v) ~= "table" then return v end
            local t = {}
            for k, x in pairs(v) do t[k] = copy(x) end
            return t
        end
        local g = s.gearClasses
        s.typeFilters = {}
        for _, kind in ipairs({ "armor", "weapons" }) do
            s.typeFilters[kind] = { on = (g == nil or g == "both" or g == kind),
                qualities = type(s.qualities) == "table" and copy(s.qualities) or nil,
                levelBandsOff = type(s.levelBandsOff) == "table" and copy(s.levelBandsOff) or nil,
                ilvlMin = tonumber(s.ilvlMin), ilvlMax = tonumber(s.ilvlMax), minProfit = tonumber(s.minProfit),
                minReturn = tonumber(s.minReturn), maxPrice = tonumber(s.maxPrice), minPrice = 0 }
        end
        out[#out + 1] = { string.format("scan filters: the shared ones copied into Armor and Weapons (gear %s, min profit "
            .. "%s, min return %s%%, max price %s); each type is set on its own now", tostring(g or "both"),
            ns.Money(tonumber(s.minProfit) or 0, "raw"), tostring(s.minReturn or 0),
            ns.Money(tonumber(s.maxPrice) or 0, "raw")),
            { gearClasses = g, minProfit = s.minProfit, minReturn = s.minReturn, maxPrice = s.maxPrice,
                ilvlMin = s.ilvlMin, ilvlMax = s.ilvlMax } }
    end
    for _, k in ipairs(OLD) do s[k] = nil end
    if not s.timeClock then
        if s.timeZone == "local" or s.timeZone == nil then
            s.timeZone = "clock"
            out[#out + 1] = { "Times shown in: Follow clock settings (the new default; was local time)",
                { timeZone = "clock" } }
        end
        s.timeClock = true
    end
    return out
end

ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    SalvagerDB = SalvagerDB or {}
    local migrated = ns.MigrateSettings(SalvagerDB.settings)
    Util.Defaults(SalvagerDB, DEFAULTS)
    ns.db = SalvagerDB
    for _, m in ipairs(migrated) do ns.Log("INFO", "options", m[1], m[2]) end
    Ledger.Init(ns.db.ledger)
    ns.Competition.Init(ns.db.competition)
    local doubles = Ledger.DropDoubleSales(ns.db.ledger)
    if doubles > 0 then
        ns.Log("INFO", "ledger", string.format("removed %d sale(s) that an older version booked twice", doubles),
            { sales = doubles })
    end
    -- Conversions before the fix of 2026-12-02 booked units of the new form for old ones the ledger had no record of: those units
    -- leave the stock once, and the stock's snapshots since the first of them lose their value, so no session's
    -- change in the stock's value moves.
    local convFixed, convUnits, convFirst = Ledger.FixConversions(ns.db.ledger, ns.db.log)
    if convUnits > 0 then
        local value, parts = 0, {}
        for id, units in pairs(convFixed) do
            value = value + math.floor((ns.StockUnitValue(id) or 0) * units)
            parts[#parts + 1] = units .. "x " .. (ns.MaterialName(id) or tostring(id))
        end
        local snaps = type(ns.db.sessions) == "table" and ns.db.sessions.snaps or {}
        for _, s in ipairs(snaps) do
            if (s.t or 0) >= convFirst and s.v then s.v = s.v - value end
        end
        ns.Log("INFO", "ledger", string.format("conversions booked %s of no known cost out of essences the ledger had "
            .. "no record of: taken out of the stock (worth %s), no cost moved", table.concat(parts, ", "),
            ns.Money(value, "estimate")), { units = convUnits, value = value, since = convFirst })
    end
    if Ledger.NeedsRecost(ns.db.ledger) then
        ns.Backup.Save("before sharing the costs per band")
        local n, sold = Ledger.Recost(ns.db.ledger)
        ns.Log("INFO", "ledger", string.format("material costs shared per band once (%d disenchants, %d sales booked "
            .. "again)", n, sold), { disenchants = n, sales = sold })
        ns.db.recostFixed = true
    end
    -- The 0.3.120 replay booked the units no record explains without keeping the books (up to 0.4.0, SDD 125):
    -- repaired once from the backup made before it, while there is one.
    if not ns.db.recostFixed then
        ns.db.recostFixed = true
        local list = ns.Backup.List()
        for i = #list, 1, -1 do
            if list[i].ledger and Ledger.NeedsRecost(list[i].ledger) then
                local n, moved, missed = Ledger.FixRecost(ns.db.ledger, list[i].ledger)
                if n + missed > 0 then
                    ns.Log("INFO", "books", string.format("the cost sharing of 0.3.120 booked a total of %s %s on %d "
                        .. "sales of units no record explains: repaired from the backup of %s%s",
                        ns.Money(math.abs(moved), "calculated"),
                        moved < 0 and "too much" or "too little", n, Util.FormatDateTime(list[i].t),
                        missed > 0 and string.format(" (%d sales changed since: not repaired)", missed) or ""),
                        { sales = n, moved = moved, missed = missed, backup = list[i].t })
                end
                break
            end
        end
    end
    -- Purchases the old bound of 50 per item dropped (up to 0.4.0, SDD 124): rebuilt once from the auction house
    -- record, after a backup.
    if not ns.db.purchasesRestored then
        ns.db.purchasesRestored = true
        if #Ledger.DroppedPurchases(ns.db.ledger, time(), ns.NoDisenchant) > 0 then
            ns.Backup.Save("before restoring the purchases the old bound dropped")
            local r = Ledger.RestorePurchases(ns.db.ledger, time(), ns.NoDisenchant)
            local items = {}
            for _, it in ipairs(r.items) do
                items[#items + 1] = string.format("%s %d (%d disenchants paid, %d not disenchanted)",
                    it.link or ("item " .. it.itemID), it.restored, it.costed, it.back)
            end
            ns.Log("INFO", "ledger", string.format("%d purchases the old bound of 50 per item dropped restored from the "
                .. "auction house record: %s; a total of %s of cost moved onto %d disenchants of no known cost; every "
                .. "booked sale's cost booked again once (%d changed; units sold now of known cost %d, gone from stock "
                .. "%d): total profit %s -> %s", r.restored, table.concat(items, ", "), ns.Money(r.cost, "calculated"),
                r.costed, r.sales, r.shifted, r.gone,
                ns.Money(r.profitBefore, "calculated"), ns.Money(r.profitAfter, "calculated")), { restored = r.restored, cost = r.cost,
                costed = r.costed, sales = r.sales, shifted = r.shifted, gone = r.gone, profitBefore = r.profitBefore,
                profitAfter = r.profitAfter })
        end
    end
    -- Keep this flag outside the ledger so /salv restore survives a reload.
    if not ns.db.stackPricesChecked then
        local fixed, duplicates = Ledger.RepairStackPrices(ns.db.ledger, ns.Cut(), ns.Backup.Save)
        ns.db.stackPricesChecked = true
        if fixed + duplicates > 0 then
            ns.ForecastChanged()
            ns.Log("INFO", "ledger", "repaired old stack sales", { fixed = fixed, duplicates = duplicates })
            ns.Print("Corrected %d stack prices and removed %d duplicates. Use /salv restore to undo.", fixed, duplicates)
        end
    end
    -- The craft records from before 0.4.28 get the reagents' value at the craft, once (SDD 157).
    local valued = ns.Crafted.ValueOld(ns.db.ledger, function(id, t)
        return Model.UnitValue(id, function(x) return ns.History.At(ns.db.history, x, t) or ns.PriceOf(x) end,
            ns.ValueOptions())
    end)
    if valued and valued > 0 then
        ns.Log("INFO", "ledger", string.format("%d craft records valued at the price before each craft (Gold statement: "
            .. "materials reinvested at value = cost)", valued), { crafts = valued })
    end
    -- The books' check (SDD 125): opened once on an older ledger, with what it holds from before the records.
    local opened = Ledger.OpenBooks(ns.db.ledger)
    if opened and opened ~= 0 then
        ns.Log("INFO", "books", "a total of " .. ns.Money(opened, "calculated") .. " of cost on known units from "
            .. "before the records (opening stock, a cleared history) kept as carried in", { carriedIn = opened })
    end
    -- Old records that wait for a mail or a disenchant that will not come (Ledger.Expire), then the roll-up.
    local bought, purchases, sales, matched = Ledger.Expire(ns.db.ledger, time())
    if bought + purchases + sales + matched > 0 then
        ns.Log("WARN", "ledger", string.format("dropped after %d days: %d purchases with no mail, %d never "
            .. "disenchanted, %d records of auction-house purchases whose mail came; %d sales counted as paid",
            Ledger.EXPIRE_AFTER / 86400, bought, purchases, matched, sales), { days = Ledger.EXPIRE_AFTER / 86400,
            noMail = bought, notDisenchanted = purchases, matched = matched, salesPaid = sales })
    end
    ns.RollUp()
    local books = Ledger.Books(ns.db.ledger)
    if books.off ~= 0 then
        ns.Log("WARN", "books", string.format("off by a calculated difference of %s (total paid %s + materials "
            .. "bought %s + carried in %s, sales cost %s + stock %s)", ns.Money(books.off, "calculated"),
            ns.Money(books.paid, "calculated"), ns.Money(books.bought, "calculated"),
            ns.Money(books.other, "calculated"), ns.Money(books.sold, "calculated"),
            ns.Money(books.stock, "calculated")), { off = books.off, paid = books.paid, bought = books.bought,
            carriedIn = books.other, salesCost = books.sold, stock = books.stock })
    end
    -- Windows renamed in 0.3.4: keep their place and size.
    local w = ns.db.windows
    if w.results then w.ledger, w.results = w.ledger or w.results, nil end
    if w.activity then w.log, w.activity = w.log or w.activity, nil end
    -- Gear popped out in 0.4.12 or 0.4.13: back in the main window, its own tab now (SDD 138).
    ns.UI.pops.Settle()
    -- (A sentence in the player's words, UI.md Tables 18.)
    ns.Log("INFO", "session", string.format("Salvager %s loaded; buys count the Arcane Salvager: %s.", ns.VERSION,
        ns.SalvagerForBuy() and "yes" or "no"),
        { version = ns.VERSION, salvager = ns.SalvagerForBuy() })
    ns.Fire("SALVAGER_READY")
end)

------------------------------------------------------------------ slash commands

local function parseItem(arg)
    if not arg then return nil end
    return ns.ItemID(arg)
end

local HELP = {
    "/salv - open or close the window",
    "/salv minprofit [armor|weapons] 20s - lowest profit a deal must make (no type: both)",
    "/salv minreturn [armor|weapons] 15 - lowest return a deal must make as well, in percent of its price (0 = off)",
    "/salv minprice [armor|weapons] 10s - gear with a lower buyout is no deal (0 = none)",
    "/salv maxprice [armor|weapons] 5g - the most to pay for one piece (0 = no limit)",
    "/salv salvager on|off - Arcane Salvager bonus in buy prices (the main window's Arcane Salvager box)",
    "/salv quality [armor|weapons] uncommon|rare|epic|both|all - which gear qualities the scan looks at",
    "/salv gear weapons|armor|both - which gear types the scan looks at",
    "/salv ilvl [armor|weapons] 41 45 - item level range of the gear scan (0 0 = any)",
    "/salv config - the options panel",
    "/salv interval 20 - seconds between Play's full gear rounds (when the Live scan fell back)",
    "/salv rescan 10 - minutes after which Play scans the material prices again (0 = never)",
    "/salv stock <material> <quantity> <cost each> - opening stock, e.g. /salv stock 11137 40 6s",
    "/salv report - disenchant results by band",
    "/salv gold 24 - what happened to your gold in the last 24 hours (or any number of hours)",
    "/salv reports - the reports window (gold; sales and competition; purchases by band and piece by piece; "
        .. "breakdown: overview and odds)",
    "/salv auras - list your buffs (to find the Salvager's)",
    "/salv materials - the materials list in its own window (again: put it back)",
    "/salv popout <window> <tab> - a tab in its own window (again: back); main, ledger, reports, charts",
    "/salv ledger - the ledger window (sales, purchases)",
    "/salv charts - the charts window (profit, materials, gear, time of day); /salv market works too",
    "/salv limits - the buy limits window",
    "/salv tracker - the gold on its way in the mail (the Tracker window)",
    "/salv macros - create the Salvager Buy and Salvager DE macros again (a deleted one)",
    "/salv disenchant - the Disenchant panel: each click on its Disenchant button (or the key bound to it) is one cast",
    "/salv breakdown <material> - where a material came from, e.g. /salv breakdown 11083",
    "/salv gearbreakdown <gear> - what a gear gave you, by material and band",
    "/salv day [YYYY-MM-DD] - what sold on a day, by material and by gear (no day: the last one with a sale)",
    "/salv bandodds <quality> <band> [armor|weapons] - the disenchant odds of one band, e.g. /salv bandodds 2 30 armor",
    "/salv log - the log window; /salv log 20 prints the last 20 lines in chat; /salv log export writes the log as "
        .. "text to the saved data (on /reload)",
    "/salv reset ledger confirm - clear all purchases, stock and history (a backup is kept)",
    "/salv restore - put the last ledger backup back (it asks first)",
    "/salv windows reset - every Salvager window back on the screen, at its default place",
}

-- An optional gear type first ("armor" | "weapons"): the types it sets, and where the value starts.
local function typeArg(word)
    local w = (word or ""):lower()
    if w == "armor" or w == "weapons" then return { w }, 3 end
    return { "armor", "weapons" }, 2
end

SLASH_SALVAGER1, SLASH_SALVAGER2 = "/salv", "/salvager"
SlashCmdList.SALVAGER = function(msg)
    local s = ns.db.settings
    local args = {}
    for w in (msg or ""):gmatch("%S+") do args[#args + 1] = w end
    local cmd = (args[1] or ""):lower()
    if cmd == "" then
        if ns.UI then ns.UI.Toggle() end
    elseif cmd == "minprofit" or cmd == "minprice" or cmd == "maxprice" then
        local kinds, at = typeArg(args[2])
        local c = Util.ParseMoney(table.concat(args, "", at))
        local key = ({ minprofit = "minProfit", minprice = "minPrice", maxprice = "maxPrice" })[cmd]
        if not c then ns.Print("usage: /salv %s [armor|weapons] 20s", cmd) return end
        for _, k in ipairs(kinds) do ns.TypeFilter(k)[key] = c end
        ns.Print("%s of %s: %s", ({ minProfit = "minimum profit", minPrice = "minimum price", maxPrice = "maximum price" })[key],
            table.concat(kinds, " and "), (c > 0 or key == "minProfit") and ns.Money(c, "raw") or "none")
        ns.Fire("SALVAGER_SETTINGS")
    elseif cmd == "minreturn" then
        local kinds, at = typeArg(args[2])
        local n = tonumber((args[at] or ""):match("^(%d+)%%?$"))
        if not n then ns.Print("usage: /salv minreturn [armor|weapons] 15 (percent, 0 = off)") return end
        for _, k in ipairs(kinds) do ns.TypeFilter(k).minReturn = n end
        ns.Print("minimum return of %s: %s", table.concat(kinds, " and "), n > 0 and (n .. "%") or "off")
        ns.Fire("SALVAGER_SETTINGS")
    elseif cmd == "salvager" then
        local m = (args[2] or ""):lower()
        if m ~= "on" and m ~= "off" then ns.Print("usage: /salv salvager on|off (the main window's Arcane Salvager box)") return end
        ns.SetSalvagerForBuy(m == "on")
        ns.Print("Arcane Salvager bonus in buy prices: %s", m)
    elseif cmd == "quality" then
        local kinds, at = typeArg(args[2])
        local q = (args[at] or ""):lower()
        local set = ({ uncommon = { [2] = true, [3] = false, [4] = false }, rare = { [2] = false, [3] = true, [4] = false },
            epic = { [2] = false, [3] = false, [4] = true }, both = { [2] = true, [3] = true, [4] = false },
            all = { [2] = true, [3] = true, [4] = true } })[q]
        if not set then ns.Print("usage: /salv quality [armor|weapons] uncommon|rare|epic|both|all") return end
        for _, k in ipairs(kinds) do ns.TypeFilter(k).qualities = { [2] = set[2], [3] = set[3], [4] = set[4] } end
        ns.Print("gear scan quality of %s: %s", table.concat(kinds, " and "), q)
        ns.Fire("SALVAGER_SETTINGS")
    elseif cmd == "gear" then
        local g = (args[2] or ""):lower()
        if g ~= "weapons" and g ~= "armor" and g ~= "both" then ns.Print("usage: /salv gear weapons|armor|both") return end
        ns.TypeFilter("armor").on = g ~= "weapons"
        ns.TypeFilter("weapons").on = g ~= "armor"
        ns.Print("gear scan: %s", g)
        ns.Fire("SALVAGER_SETTINGS")
    elseif cmd == "ilvl" then
        local kinds, at = typeArg(args[2])
        local lo, hi = tonumber(args[at]), tonumber(args[at + 1])
        if not lo or not hi then ns.Print("usage: /salv ilvl [armor|weapons] 41 45 (0 0 = any)") return end
        for _, k in ipairs(kinds) do
            local t = ns.TypeFilter(k)
            t.ilvlMin, t.ilvlMax = math.max(0, math.floor(lo)), math.max(0, math.floor(hi))
        end
        ns.Print("item levels of %s: %s", table.concat(kinds, " and "), (lo == 0 and hi == 0) and "any" or (lo .. "-" .. hi))
        ns.Fire("SALVAGER_SETTINGS")
    elseif cmd == "config" or cmd == "options" then
        if ns.Options then ns.Options.Open() end
    elseif cmd == "interval" then
        local n = tonumber(args[2])
        if not n or n < 5 then ns.Print("usage: /salv interval 20 (5 or more)") return end
        s.autoInterval = n
        ns.Print("auto scan every %d s", n)
    elseif cmd == "rescan" then
        local n = tonumber(args[2])
        if not n or n < 0 then ns.Print("usage: /salv rescan 10 (minutes, 0 = never)") return end
        s.priceRescan = math.floor(n)
        ns.Print(n > 0 and "Play scans the material prices again when they are older than %d min"
            or "Play never scans the material prices again", n)
        ns.Fire("SALVAGER_SETTINGS")
    elseif cmd == "stock" then
        local id, qty, each = parseItem(args[2]), tonumber(args[3]), Util.ParseMoney(args[4])
        if not (id and qty and each) or not Data.MATERIAL_BY_ID[id] then
            ns.Print("usage: /salv stock <material id or link> <quantity> <cost each>, e.g. /salv stock 11137 40 6s")
            return
        end
        Ledger.SetStock(ns.db.ledger, id, qty, each)
        ns.Print("%s: %d at %s each", ns.MaterialName(id), qty, ns.Money(each, "raw"))
        ns.Fire("SALVAGER_LEDGER")
    elseif cmd == "gold" then
        local h = tonumber(args[2] or "24")
        if not h or h <= 0 then ns.Print("usage: /salv gold 24 (hours)") return end
        ns.Gold.Report(h)
    elseif cmd == "reports" then
        ns.Reports.Toggle()
    elseif cmd == "report" then
        if ns.Report then ns.Report.Print() end
    elseif cmd == "materials" then
        if ns.Materials.IsPoppedOut() then ns.Materials.PutBack() else ns.Materials.PopOut() end
    elseif cmd == "popout" then
        -- A tab in a window of its own, or back (SDD 138): /salv popout ledger sales.
        local pops = ({ main = ns.UI.pops, ledger = ns.LedgerWindow.pops, reports = ns.Reports.pops,
            charts = ns.Market.pops })[(args[2] or ""):lower()]
        local tab = (args[3] or ""):lower()
        if not (pops and pops.Title(tab)) then
            ns.Print("usage: /salv popout main|ledger|reports|charts <tab> (main: materials, salvager, limits)")
            return
        end
        local can, why = pops.CanPop(tab)
        if pops.IsOut(tab) then pops.PutBack(tab, true)
        elseif not can then ns.Print("%s", why)
        else pops.PopOut(tab) end
    elseif cmd == "breakdown" then
        local id = parseItem(args[2])
        if not (id and ns.Breakdown.Is(id)) then ns.Print("usage: /salv breakdown <material id or link>") return end
        ns.Breakdown.Open(id)
    elseif cmd == "gearbreakdown" then
        local id = parseItem(args[2])
        if not (id and ns.GearBreakdown.Is(id)) then ns.Print("usage: /salv gearbreakdown <gear id or link>") return end
        ns.GearBreakdown.Open(id)
    elseif cmd == "day" then
        local day = args[2] or ns.Day.Latest()
        if not (day and day:match("^%d%d%d%d%-%d%d%-%d%d$")) then ns.Print("usage: /salv day [YYYY-MM-DD]") return end
        ns.Day.Open(day)
    elseif cmd == "bandodds" then
        -- /salv bandodds <quality 2-4> <band's top item level> [armor|weapons]
        local kind = (args[4] or ""):lower()
        local ref = { quality = tonumber(args[2]), band = tonumber(args[3]),
            classID = (kind == "armor" and ns.Data.CLASS_ARMOR) or (kind == "weapons" and ns.Data.CLASS_WEAPON) or nil }
        if not ns.Odds.IsBand(ref) then ns.Print("usage: /salv bandodds <quality 2-4> <band's top item level> [armor|weapons]") return end
        ns.Odds.OpenBand(ref)
    elseif cmd == "disenchant" or cmd == "de" then
        ns.DisenchantPanel.Toggle()
    elseif cmd == "ledger" or cmd == "results" then
        ns.LedgerWindow.Toggle()
    elseif cmd == "charts" or cmd == "market" then
        ns.Market.Toggle()
    elseif cmd == "limits" then
        ns.UI.ShowView("limits")   -- (the main window on its Limits tab, or the Limits window to the front)
    elseif cmd == "tracker" then
        ns.Tracker.Toggle()
    elseif cmd == "macros" then
        ns.Macros.Create(true)
    elseif cmd == "log" and (args[2] or ""):lower() == "export" then
        ns.LogBook.SaveExport()
    elseif cmd == "log" and not tonumber(args[2]) or cmd == "activity" then
        ns.LogWindow.Toggle()
    elseif cmd == "log" then
        local n = tonumber(args[2])
        local log = ns.LogBook.Records()
        for i = math.max(1, #log - n + 1), #log do ns.Print(ns.LogText(log[i])) end
    elseif cmd == "auras" then
        if ns.Disenchant then ns.Disenchant.PrintAuras() end
    elseif cmd == "windows" and (args[2] or ""):lower() == "reset" then
        ns.Widgets.ResetWindows()
        ns.Print("every window is back on the screen, at its default place")
    elseif cmd == "restore" then
        ns.Backup.AskRestore()
    elseif cmd == "reset" and args[2] == "ledger" and args[3] == "confirm" then
        ns.Backup.Save("before /salv reset ledger")
        ns.db.ledger = Ledger.Reset(ns.db.ledger)
        ns.Competition.Clear(ns.db.competition)
        ns.Print("ledger cleared")
        ns.Fire("SALVAGER_LEDGER")
    else
        for _, line in ipairs(HELP) do ns.Print(line) end
    end
end
