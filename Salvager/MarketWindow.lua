-- Salvager: the Charts window ("Salvager Charts"; the Market window until 0.4.0: its code and saved keys keep the
-- name). Charts from the addon's own data, its tabs in this order (the user, 2026-11-28):
--   Profit           the profit of your sales, added up over time, and per day
--   Materials        the price of a material over time, its lowest listing, your break-even, units listed
--   Gear             what one disenchant of an item level band was worth over time, against its buy limit; by gear
--                    type, quality and band, the gear you disenchanted under its band (Bands until 0.4.81)
--   Time of day      the average price of a material per hour of the day
-- (The Essences tab, three lesser against one greater, left in 0.4.0; the Post window's convert advice has its own.)
local _, ns = ...

local History, Ledger, Model, Data, W = ns.History, ns.Ledger, ns.Model, ns.Data, ns.Widgets

local Market = { range = "24h", view = "material", pick = {}, sort = {} }
ns.Market = Market

local GREY, GOLD, GREEN, RED = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040"
local MIN, HOUR, DAY = 60, 3600, 86400
local RANGES = {
    { "1m", "1 minute", MIN }, { "5m", "5 minutes", 5 * MIN }, { "10m", "10 minutes", 10 * MIN },
    { "30m", "30 minutes", 30 * MIN }, { "1h", "1 hour", HOUR }, { "6h", "6 hours", 6 * HOUR },
    { "12h", "12 hours", 12 * HOUR }, { "24h", "24 hours", DAY }, { "3d", "3 days", 3 * DAY }, { "5d", "5 days", 5 * DAY },
    { "7d", "7 days", 7 * DAY }, { "10d", "10 days", 10 * DAY }, { "14d", "14 days", 14 * DAY },
    { "30d", "30 days", 30 * DAY }, { "60d", "60 days", 60 * DAY }, { "90d", "90 days", 90 * DAY },
}   -- (All time, "all", is the picker's first row; days, ranges and scans are on its calendar, SDD 154)
Market.TIME_W = 250   -- the Time field at most: a range ("2026-11-18 to 2026-11-26"), as the other two
local f, list, chart, title, facts, rangeDrop, tabs = nil, nil, nil, nil, nil, nil, {}
local searchBox, searchParts, timeLabel = nil, {}, nil   -- the filter row's search, and the Time label after it
local filterBar   -- the filter row
local minDe       -- the Min disenchants filter after the Time
local gearBar     -- the Gear tab's second filter row: Gear, Quality, Bands
local gearDrops   -- its dropdowns

-- The window and its pop-outs (SDD 138): each an instance of the widgets above (Widgets.Instances). `popTab`: the
-- tab of the pop-out whose widgets are loaded (nil: the window itself); `ownView`: the window's own tab meanwhile.
local popTab, ownView
local inst = W.Instances(function(t)
    t.f, t.list, t.chart, t.title, t.facts, t.rangeDrop, t.tabs = f, list, chart, title, facts, rangeDrop, tabs
    t.searchBox, t.searchParts, t.timeLabel, t.filterBar = searchBox, searchParts, timeLabel, filterBar
    t.minDe, t.gearBar, t.gearDrops = minDe, gearBar, gearDrops
    if not t.tab then ownView = Market.view end
end, function(t)
    f, list, chart, title, facts, rangeDrop, tabs = t.f, t.list, t.chart, t.title, t.facts, t.rangeDrop, t.tabs
    searchBox, searchParts, timeLabel, filterBar = t.searchBox, t.searchParts, t.timeLabel, t.filterBar
    minDe, gearBar, gearDrops = t.minDe, t.gearBar, t.gearDrops
    popTab = t.tab
    Market.view = t.tab or ownView or Market.view
end)
-- The window's saved data: the state every instance shares (its pop-outs keep only their place and size).
local function saved()
    ns.db.windows.market = ns.db.windows.market or {}
    return ns.db.windows.market
end

-- The scroll of each tab's table (UI.md Layout 2, SDD 138): one per tab, kept with the window, in the window and in
-- its pop-out. `keep()`: the table's scroll now, kept for the tab on show; `restore()`: a tab back on show gets it.
local function scrolls()
    local s = saved()
    s.scroll = type(s.scroll) == "table" and s.scroll or {}
    return s.scroll
end
local function keep() if list then scrolls()[Market.view] = list.offset end end
local function restore()
    if rawget(list, "shownView") ~= Market.view then
        list.offset, list.shownView = tonumber(scrolls()[Market.view]) or 0, Market.view
    end
end

--- The time picked: from (nil: all) and to (nil: now). A preset goes from then to now; a day, a range of days or
--- one scan ("scan:<from>:<to>") is only that time (SDD 154).
local function since()
    if Market.range == "session" then return ns.SessionStart(), nil end
    for _, r in ipairs(RANGES) do
        if r[1] == Market.range then return time() - r[3], nil end
    end
    local from, to = ns.Util.DaySpan(Market.range)
    if from then return from, to end
    local a, z = tostring(Market.range):match("^scan:(%d+):(%d+)$")
    if a then return tonumber(a), tonumber(z) end
    return nil, nil
end
Market.Span = since   -- (the specs read it)

--- The material scans that started from `from` to `to`, oldest first, as the Time's calendar shows them.
function Market.ScanEntries(from, to)
    local ids, out = {}, {}
    for _, m in ipairs(Data.MATERIALS) do ids[#ids + 1] = m.id end
    for _, sc in ipairs(History.Scans(ns.db.history, ids, from, to)) do
        out[#out + 1] = { key = "scan:" .. sc.from .. ":" .. sc.to, t = sc.from, text = ns.Clock(sc.from) .. " scan",
            note = GREY .. sc.n .. (sc.n == 1 and " material" or " materials") .. "|r" }
    end
    return out
end
local function scanStart(key) return tonumber(tostring(key):match("^scan:(%d+):%d+$")) end

local function percent(change)
    if not change then return GREY .. "-|r" end
    local pct = math.floor(change * 100 + 0.5)
    if pct == 0 then return "|cffffffff0%|r" end   -- (known: no move. Grey is for what is not known, UI.md Tables 7)
    return (pct > 0 and GREEN .. "+" or RED) .. pct .. "%|r"
end

--- A profit with its sign: "+" and green, "-" and red, 0 plain (UI.md Tables 7).
local function signed(c)
    c = math.floor((c or 0) + 0.5)
    if c == 0 then return "|cffffffff" .. ns.Money(0, "column") .. "|r" end
    return (c > 0 and (GREEN .. "+") or RED) .. ns.Money(c, "column") .. "|r"
end

local function hasHistory(id) return #(ns.db.history[id] or {}) > 0 end

-- The search of each view (UI.md Controls 6), remembered per view. Profit has none: its rows are days, and the Time
-- filter picks them.
Market.search = {}
local NO_SEARCH = { profit = true }
function Market.SearchText() return not NO_SEARCH[Market.view] and Market.search[Market.view] or "" end
local function matches(...)
    local text = Market.SearchText()
    if text == "" then return true end
    for i = 1, select("#", ...) do if W.Matches(select(i, ...), text) then return true end end
    return false
end

--- Gives a chart some width when everything in it is from one moment.
local function widen(data)
    if data.from and data.to and data.to - data.from < 30 then data.from = data.to - 60 end
    return data
end

--- The tabs that list materials share one picked material (the user, 2026-12-02: "if a material has been selected,
--- the same material selection should persist in other windows of the charts"): Materials and Time of day keep it
--- under "material"; every other tab its own.
local SHARED_PICK = { material = "material", hour = "material" }
local function pickSlot(view) return SHARED_PICK[view] or view end
Market.PickSlot = pickSlot

--- A row the player can pick; the picked one of the view shows with a band.
local function pickRow(key, cells, itemID)
    local view = Market.view   -- (the view of the instance that drew it: the window's or a pop-out's, SDD 138)
    return { itemID = itemID, picked = Market.pick[pickSlot(view)] == key, cells = cells,
        onClick = function() Market.Select(key, view) end }
end

------------------------------------------------------------------ Materials

-- Disenchanted (the user, 2026-12-02: "add a disenchanted column to all tables that refer to materials or gear, shows
-- total processed add it after the material or gear name column"): your disenchants, all time, as Min disenchants
-- counts them.
local DISENCHANTED_MAT = { "Disenchanted", 60, kind = "raw", help = { "Disenchanted", "Your disenchants that gave this "
    .. "material, all time (the count Min disenchants filters on)." } }
local Material = { title = "Materials", columns = { { "Material", 150, kind = "raw" }, DISENCHANTED_MAT,
    { "Average price now", 70, key = "Now", kind = "average", formula = "the stored price of the material: the "
        .. "average price each of its cheapest units at its last scan", help = { "Average price now", "The "
        .. "material's price now: the average of its cheapest units at its last scan.\n\nA mark before it (* the last "
        .. "price seen, ~ the other essence form, ^ held at its ceiling, m a thin market's median): hover the row." } },
    { "Calculated price change", 54, key = "Change", kind = "calculated", formula = "(the last average price in the "
        .. "time picked - the first one) / the first one", help = { "Calculated price change", "How much the "
        .. "average price moved over the time picked (Time)." } } } }

function Material.Rows()
    local rows, from, to = {}, since()
    -- Min disenchants (SDD 171): your disenchants that gave the material, all time (the list has no column of it).
    local min, gave, hidden = ns.MinDisenchants(), ns.DisenchantCounts().mats, 0
    for _, m in ipairs(Data.MATERIAL_ORDER) do   -- (the materials' order, UI.md Tables 16)
        local listed = hasHistory(m.id) and matches(ns.MaterialName(m.id))
        if listed and not ns.MinDe.Passes(gave[m.id] or 0, min) then listed, hidden = false, hidden + 1 end
        if listed then
            -- (The price's one mark before it, its meaning on the row's hover: UI.md Tables 2.)
            local info = ns.PriceInfo(m.id)
            local price = info and info.p
            rows[#rows + 1] = pickRow(m.id, { ns.MaterialText(m.id), tostring(gave[m.id] or 0),
                ns.Materials.PriceCell(info),
                percent((History.Change(History.Points(ns.db.history, m.id, from, to)))) }, m.id)
            rows[#rows].key, rows[#rows].notes = m.id, { ns.PriceNote(info) }
            -- (The rows come in the materials' order, Data.MATERIALS; a click on Material sorts by the name, the
            -- third click brings that order back: Widgets.SortClick.)
            rows[#rows].sort = { nil, gave[m.id] or 0, price or -1,
                (History.Change(History.Points(ns.db.history, m.id, from, to))) or -math.huge }
        end
    end
    ns.MinDe.SetHidden("market." .. Market.view, hidden)
    return rows
end

function Material.Chart(matID)
    local from, to = since()
    local points = History.Points(ns.db.history, matID, from, to)
    local price, lowest, units = {}, {}, {}
    for _, pt in ipairs(points) do
        price[#price + 1] = { pt.t, pt.p }
        lowest[#lowest + 1] = { pt.t, pt.lo }
        units[#units + 1] = { pt.t, pt.n }   -- (a point with no count stays without one: no "Units listed 0")
    end
    local data = widen({
        from = points[1] and (from and math.max(from, points[1].t) or points[1].t), to = to or time(),
        lines = { { points = lowest, color = { 0.6, 0.6, 0.6 }, label = "Lowest listing" },
            { points = price, color = { 1, 0.82, 0 }, label = "Avg price" } },
        levels = {}, bars = { points = units, label = "Units listed" },
        empty = "No price seen for this material in this time. Pick a longer time.",
    })
    local even = Ledger.BreakEven(ns.db.ledger, matID, ns.Cut())
    if even then data.levels[1] = { value = even, color = { 1, 0.3, 0.3 }, label = "Calculated break-even" } end
    return data, ns.MaterialName(matID), Market.Facts(points)
end

--- "Avg: now, from (net change), lowest, highest; Points" of a list of points with a price `p`.
function Market.Facts(points)
    local change, first, last = History.Change(points)
    if not change then return GREY .. "No price in this time.|r" end
    local lo, hi
    for _, pt in ipairs(points) do
        if pt.p then
            lo = (not lo or pt.p < lo) and pt.p or lo
            hi = (not hi or pt.p > hi) and pt.p or hi
        end
    end
    -- (One label for the four: each is an average price, UI.md Words 2; one line at the chart's least width.)
    return string.format("%sAvg:|r %snow|r %s   %sfrom|r %s (net %s)   %slowest|r %s   %shighest|r %s   %sPoints|r %d",
        GOLD, GOLD, ns.Money(last, "average"), GOLD, ns.Money(first, "average"), percent(change), GOLD,
        ns.Money(lo, "average"), GOLD, ns.Money(hi, "average"), GOLD, #points)
end

------------------------------------------------------------------ Disenchant value

-- The Gear tab (Bands until 0.4.81; the user, 2026-12-02: "Rename the bands tab to Gear. This tab groups by item
-- type, quality, band and the bands group the respective items. Add filters for item type, quality, bands. The
-- columns there should be the ones already there, plus what I mentioned, current value and avg value"). Its key stays
-- "value" (saved data). A band's row is a heading of the gear you disenchanted in it; a band without such gear is a
-- row that picks its chart. The band's values (EDV now, its change) are the same for every gear in it: on the band's
-- row only (UI.md Tables 3). Current value and avg value are the gear's own: what the materials your disenchants of
-- it gave are worth now, and were worth then (EMV), each per disenchant.
local Value = { title = "Gear", columns = { { "Gear", 190, kind = "raw", help = { "Gear", "Each item level band under "
        .. "its gear type and quality, and under a band each gear you disenchanted in it.", "A click on a gear (or on a "
        .. "band without gear) shows its band's chart; a click on a band with gear opens or closes it." } },
    W.ItemLevelColumn("The gear's item level, as it was when you last disenchanted it; none on a band's row (its range "
        .. "is in its name)."),
    { "Disenchanted", 60, kind = "raw", help = { "Disenchanted", "Your disenchants of this gear, all time; on a "
        .. "band's row, of every gear in the band (the count Min disenchants filters on)." } },
    { "Expected disenchant value now (EDV)", 76,
    key = "Avg value now", kind = "estimate", formula = "every outcome of one disenchant of the band: its chance x its "
        .. "avg units x the material's average price now x its median sell price ratio x 0.95 (the cut), less the "
        .. "deposits lost per unit sold, added up (an average over many pieces)",
    help = { "Expected disenchant value now (EDV)",
    "Expected disenchant value (EDV) now: what one disenchant of the band is worth on average over many pieces at today's prices, "
        .. "times the sell price ratio, after the cut, less the deposits lost. One "
        .. "disenchant gives one of its outcomes (the Scan List's profit shows them).", "On the band's row: it is the "
        .. "same for every gear in the band.\n\n? = a material has no price: left out of the sum. *, ~, ^ or m = a "
        .. "material's price has that mark: hover the row." } },
    { "Calculated value change", 54, key = "Change", kind = "calculated", formula = "(the last EDV in the time "
        .. "picked - the first one) / the first one", help = { "Calculated value change", "How much the Expected "
        .. "disenchant value (EDV) of one disenchant moved over the time picked (Time)." } },
    { "Average materials value now each", 76, key = "Value now each", kind = "average", formula = "the units of each "
        .. "material your disenchants of it gave x the material's average price now, added up, after the cut / "
        .. "Disenchanted (all time)", help = { "Average materials value now each", "Current value: what the materials "
        .. "your disenchants of this gear (a band: of every gear in it) gave are worth at today's prices, after the "
        .. "cut, per disenchant, on average.", "Grey \"-\": a material of them has no price now." } },
    { "Average expected materials value each (EMV)", 76, key = "EMV each", kind = "average", formula = "the expected "
        .. "materials value (EMV) of your disenchants of it, each at the prices when you disenchanted, after the cut, "
        .. "added up / Disenchanted (all time)", help = { "Average expected materials value each (EMV)", "Avg value: "
        .. "what the materials your disenchants of this gear (a band: of every gear in it) gave were worth at their "
        .. "prices then, after the cut, per disenchant, on average." } } } }

-- The Gear tab's filters (one saved set): gear types, qualities, item level bands (Data.GREEN's tops: every band of
-- every quality ends at one of them).
Market.gearFilter = { classes = { [Data.CLASS_ARMOR] = true, [Data.CLASS_WEAPON] = true },
    qualities = { [2] = true, [3] = true, [4] = true }, bandsOff = {} }
function Market.GearPasses(quality, classID, up)
    local x = Market.gearFilter
    return x.classes[classID] and x.qualities[quality] and not x.bandsOff[up] and true or false
end
--- Are the Gear tab's filters other than all?
function Market.GearFiltered()
    local x = Market.gearFilter
    for _, c in ipairs({ Data.CLASS_ARMOR, Data.CLASS_WEAPON }) do if not x.classes[c] then return true end end
    for _, q in ipairs({ 2, 3, 4 }) do if not x.qualities[q] then return true end end
    return next(x.bandsOff) ~= nil
end

local function valueOptions()
    return ns.ValueOptions()
end

--- What one disenchant of a band was worth at each moment a price of one of its materials was seen.
--- @return table  { { t = time, p = value }, ... }  (the shape of price points)
function Market.ValueSeries(quality, classID, up, from, to)
    local opts, out = valueOptions(), {}
    local outcomes = ns.Outcomes(quality, classID, up, opts.salvager)
    if not outcomes then return {} end
    local ids = {}
    for _, r in ipairs(outcomes.results) do ids[#ids + 1] = r.id end
    for _, t in ipairs(History.Times(ns.db.history, ids, from, to)) do
        local v = Model.Value(outcomes, function(id) return History.At(ns.db.history, id, t) end, opts)
        if #v.missing == 0 then out[#out + 1] = { t = t, p = v.net } end
    end
    return out
end

--- The one mark of an EDV now (UI.md Tables 2) and its row's notes: "?" when a material has no price (left out of the
--- sum: "N of M"), else the mark of the first of its materials whose price has one (ns.PriceMark), each named.
function Market.ValueMark(outcomes, v)
    local notes, mark, ids, seen = {}, nil, {}, {}
    for _, r in ipairs(outcomes and outcomes.results or {}) do
        if not seen[r.id] then seen[r.id], ids[#ids + 1] = true, r.id end
    end
    if #v.missing > 0 then
        mark = "?"
        notes[1] = string.format("? %d of %d materials have no price: left out of the sum", #v.missing, #ids)
    end
    for _, id in ipairs(ids) do
        local info = ns.PriceInfo(id)
        local m = ns.PriceMark(info)
        if m then
            mark = mark or m
            notes[#notes + 1] = ns.MaterialName(id) .. ": " .. ns.PriceNote(info)
        end
    end
    return mark, notes
end

--- A gear's name: its link, else the game's name, else its id.
local function gearName(g)
    return g.link or (g.itemID and ns.GetItemInfo(g.itemID)) or ("item " .. tostring(g.itemID))
end

--- Per disenchant: the materials of `sums` (Ledger.Counts: n, value, units) at the prices now, after the cut (nil
--- while a material has no price), and at their prices then (EMV).
local function perDisenchant(sums)
    if not sums or (sums.n or 0) <= 0 then return nil, nil end
    local now = 0
    for id, u in pairs(sums.units) do
        local p = ns.PriceOf(id)
        if not p then now = nil break end
        now = now + p * u
    end
    return now and now * (1 - (ns.Cut() or 0)) / sums.n, sums.value / sums.n
end
local function moneyOr(v) return v and ns.Money(math.floor(v + 0.5), "column") or (GREY .. "-|r") end

--- By gear type, quality under it, each band by its range (ns.GroupedRows), and under a band the gear disenchanted
--- in it.
function Value.Rows()
    local entries, from, to = {}, since()
    local opts = valueOptions()
    local counts, min = ns.DisenchantCounts(), ns.MinDisenchants()
    local hidden = 0
    for _, q in ipairs({ { 2, Data.GREEN }, { 3, Data.BLUE }, { 4, Data.PURPLE } }) do
        for _, classID in ipairs({ Data.CLASS_ARMOR, Data.CLASS_WEAPON }) do
            for _, band in ipairs(q[2]) do
                local key = Ledger.BandKey(q[1], classID, band.up)
                if Market.GearPasses(q[1], classID, band.up) then
                    -- The search: the band's name, or one of its gear's (then only the gear that matches).
                    local bandHit, gear = matches(ns.BandShort(q[1], classID, band.up)), {}
                    for _, g in pairs(counts.gear[key] or {}) do
                        if bandHit or matches(gearName(g)) then gear[#gear + 1] = g end
                    end
                    local series = (bandHit or #gear > 0) and Market.ValueSeries(q[1], classID, band.up, from, to) or {}
                    if #series > 0 or #gear > 0 then
                        -- Min disenchants (SDD 171): the band's disenchants, and each gear's own.
                        if not ns.MinDe.Passes(counts.bands[key] or 0, min) then
                            hidden = hidden + 1
                        else
                            local kept = {}
                            for _, g in ipairs(gear) do
                                if ns.MinDe.Passes(g.n, min) then kept[#kept + 1] = g else hidden = hidden + 1 end
                            end
                            table.sort(kept, function(a, b)
                                if a.n ~= b.n then return a.n > b.n end
                                return a.itemID < b.itemID
                            end)
                            local outcomes = ns.Outcomes(q[1], classID, band.up, opts.salvager)
                            local v = Model.Value(outcomes, ns.PriceOf, opts)
                            local mark, notes = Market.ValueMark(outcomes, v)
                            entries[#entries + 1] = { quality = q[1], classID = classID, band = band.up, key = key,
                                net = v.net, change = (History.Change(series)), gear = kept, mark = mark, notes = notes,
                                n = counts.bands[key] or 0, sums = counts.bandSums[key] }
                        end
                    end
                end
            end
        end
    end
    ns.MinDe.SetHidden("market.value", hidden)
    local blank = {}
    for i = 1, #Value.columns do blank[i] = "" end
    local function cells(t) for i = 1, #Value.columns do t[i] = t[i] or "" end return t end
    return ns.GroupedRows(entries, function(e)
        local now, emv = perDisenchant(e.sums)
        local r = pickRow(e.key, cells({ "", "", tostring(e.n), (e.mark or "") .. moneyOr(e.net), percent(e.change),
            moneyOr(now), moneyOr(emv) }))
        r.notes = e.notes
        r.sort = { e.band, nil, e.n, e.net or -math.huge, e.change or -math.huge, now or -math.huge, emv or -math.huge }
        -- (A band with gear is their heading, ns.GroupedRows: its click opens and closes it; it picks no chart.)
        if #e.gear > 0 then r.picked, r.onClick = nil, nil else r.key = e.key end
        return r
    end, function(_, label) local h = { cells = {} } for i, c in ipairs(blank) do h.cells[i] = c end h.cells[1] = label
        return h end, nil,
        { collapsed = ns.GroupState("market.value"), changed = function() Market.Refresh() end,
          children = function(e)
            local kids = {}
            for _, g in ipairs(e.gear) do
                local key = e.key .. "|" .. g.itemID
                local now, emv = perDisenchant(g)
                local r = pickRow(key, cells({ gearName(g), ns.GearLevelText(g), tostring(g.n), "", "", moneyOr(now),
                    moneyOr(emv) }), g.itemID)
                r.key, r.link = key, g.link
                r.sort = { ns.GearLevel(g) or -1, ns.GearLevel(g) or -1, g.n, nil, nil, now or -math.huge,
                    emv or -math.huge }
                kids[#kids + 1] = r
            end
            return kids
          end })
end

function Value.Chart(key)
    -- (A gear's row: "<band key>|<itemID>": its band's chart, under the gear's name.)
    local bandKey, itemID = tostring(key):match("^(.-)|(%d+)$")
    local quality, classID, up = Ledger.BandOf(bandKey or key)
    local from, to = since()
    local series = Market.ValueSeries(quality, classID, up, from, to)
    local line = {}
    for _, pt in ipairs(series) do line[#line + 1] = { pt.t, pt.p } end
    local opts = valueOptions()
    local outcomes = ns.Outcomes(quality, classID, up, opts.salvager)
    local v = Model.Value(outcomes, ns.PriceOf, opts)
    local limit = ns.BuyLimit(quality, classID, up, (ns.LimitBasis(v, outcomes)))
    return widen({
        from = series[1] and series[1].t, to = to or time(),
        lines = { { points = line, color = { 1, 0.82, 0 }, label = "Expected disenchant value (EDV, an average, after the cut)" } },
        levels = limit > 0 and { { value = limit, color = { 0.3, 1, 0.3 }, label = "Calculated buy limit now" } } or {},
        empty = "No value in this time: a material of this band has no price yet. Pick a longer time.",
    }), itemID and (ns.GetItemInfo(tonumber(itemID)) or ("item " .. itemID)) or ns.BandShort(quality, classID, up),
        Market.Facts(series)
end

------------------------------------------------------------------ Profit

local Profit = { title = "Profit", columns = { { "Day", 110, kind = "raw", help = ns.TimeHelp("Day", "The day of the "
    .. "sales. Click one: what sold on it, by material and by gear (Salvager Day Details).") },
    { "Sales", 50, kind = "raw", help = { "Sales", "The day's sales. A deposit lost is not a sale: it counts only "
        .. "as a loss in the profit." } }, { "Total actual profit", 90, key = "Profit", kind = "calculated", formula = "the "
        .. "day's sales added up: each sale's amount after the cut - its units' avg cost; deposits lost count as a loss",
        help = { "Total actual profit", "What the day's sales made: what you got after the cut minus what the "
        .. "materials cost you." } } } }

--- The sales with a known cost, and the deposits lost, from `from` on (up to `to`), oldest first: { t, profit,
--- n (the sales it holds: 1 for a sale, 0 for a deposit lost, a rolled-up day's count) }. A sale's profit counts only
--- its units with a known cost; a deposit lost counts only as a loss, never as a sale (the user, 2026-12-02).
local function sales(from, to)
    local out = {}
    for _, s in ipairs(ns.db.ledger.sales) do
        if (s.lost or (s.count - (s.untracked or 0)) > 0) and s.t and (not from or s.t >= from) and (not to or s.t <= to)
        then out[#out + 1] = { t = s.t, profit = s.profit, n = s.lost and 0 or 1, lost = s.lost and 1 or 0 } end
    end
    -- A rolled-up day of sales (Ledger.Archive): at its average time, `n` sales (or `n` deposits lost).
    for _, b in ipairs(ns.db.ledger.archive and ns.db.ledger.archive.s or {}) do
        local t = math.floor(b.ts / b.n)
        if (b.lost or b.count - b.untracked > 0) and (not from or t >= from) and (not to or t <= to) then
            out[#out + 1] = { t = t, profit = b.profit, n = b.lost and 0 or b.n, lost = b.lost and b.n or 0 }
        end
    end
    table.sort(out, function(a, b) return a.t < b.t end)
    return out
end

function Profit.Rows()
    local days, order = {}, {}
    for _, s in ipairs(sales(since())) do
        local day = ns.Util.FormatDate(s.t)
        if not days[day] then
            days[day] = { n = 0, profit = 0 }
            order[#order + 1] = day
        end
        days[day].n, days[day].profit = days[day].n + s.n, days[day].profit + s.profit
    end
    local rows = {}
    for i = #order, 1, -1 do
        local d = days[order[i]]
        local day = order[i]
        -- (A click opens the day's details; its row has the picked band while they show.)
        rows[#rows + 1] = { sort = { day, d.n, d.profit }, picked = ns.Day.Shown() == day,
            cells = { day, tostring(d.n), signed(d.profit) }, notes = { "Click: the details of this day." },
            onClick = function()
                ns.Day.Open(day)
                Market.Refresh()
            end }
    end
    return rows
end

function Profit.Chart()
    local from, to = since()
    local list_, line, total, n, lost = sales(from, to), {}, 0, 0, 0
    for _, s in ipairs(list_) do
        total, n, lost = total + s.profit, n + s.n, lost + s.lost
        line[#line + 1] = { s.t, total }
    end
    if list_[1] then table.insert(line, 1, { list_[1].t - 1, 0 }) end
    return widen({
        from = list_[1] and list_[1].t - 1, to = to or time(), negative = true,
        lines = { { points = line, color = total >= 0 and { 0.3, 1, 0.3 } or { 1, 0.3, 0.3 },
            label = "Total actual profit of your sales, added up over time" } },
        levels = { { value = 0, color = { 0.6, 0.6, 0.6 }, label = "Zero" } },
        empty = "No sale with a known cost in this time.",
    }), "Total actual profit of your sales", string.format(
        "%sSales|r %d    %sTotal actual profit|r %s\n%s(units with no recorded cost left out; %d %s lost "
        .. "count as a loss)|r", GOLD, n, GOLD, signed(total), GREY, lost, lost == 1 and "deposit" or "deposits")
end

------------------------------------------------------------------ By hour

local Hour = { title = "Time of day", columns = Material.columns }
Hour.Rows = Material.Rows

function Hour.Chart(matID)
    local hourText = ns.Util.FormatHour
    local points = History.Points(ns.db.history, matID, since())
    local byHour = History.ByHour(points, function(t) return tonumber(ns.Date("%H", t)) end)
    -- (Only an hour with History.HOUR_MIN_POINTS prices or more can be the lowest or the highest; each hour's count
    -- is a bar under the line, so the hover shows it.)
    local low, high, counted, counts = nil, nil, 0, {}
    for _, p in ipairs(byHour) do
        counts[#counts + 1] = { p[1], p[3] }
        if p[3] >= History.HOUR_MIN_POINTS then
            counted = counted + 1
            if not low or p[2] < low[2] then low = p end
            if not high or p[2] > high[2] then high = p end
        end
    end
    local function at(p) return string.format("%s (%s, %d prices)", hourText(p[1]), ns.Money(p[2], "average"), p[3]) end
    local hours = string.format("%sHours with a price|r %d of 24, %d with %d or more", GOLD, #byHour, counted,
        History.HOUR_MIN_POINTS)
    local text = #byHour < 2 and (GREY .. "Prices from one hour of the day only so far. This chart needs scans at "
        .. "different hours, best over several days.|r")
        or counted < 2 and string.format("%sLowest avg at|r %sfew data|r    %sHighest avg at|r %sfew data|r\n%s",
            GOLD, GREY, GOLD, GREY, hours)
        or string.format("%sLowest avg at|r %s    %sHighest avg at|r %s\n%s", GOLD, at(low), GOLD, at(high), hours)
    return {
        -- (The hours on the Times option's clock, as it shows them: "04:00", or "4 AM" on a 12-hour clock.)
        from = 0, to = 23, xFormat = hourText,
        -- A mark at every hour, labelled every 3 hours, so each point reads as a time of day.
        xTicks = (function()
            local ticks = {}
            for h = 0, 23 do ticks[#ticks + 1] = { h, h % 3 == 0 and hourText(h) or nil } end
            return ticks
        end)(),
        lines = { { points = byHour, color = { 1, 0.82, 0 }, label = "Average price at each hour of the day" } },
        bars = { points = counts, label = "Prices seen at this hour" },
        empty = "No price seen for this material in this time.",
    }, ns.MaterialName(matID) .. ": average price by time of day", text
end

------------------------------------------------------------------ the window

local MIN_W = 900      -- the width it opens with, before its content is measured (Widgets.FitTables sets it)
local CHART_MIN = 496  -- the chart's least width: it has no text of its own to measure; it takes what the list leaves

local VIEWS = { material = Material, value = Value, profit = Profit, hour = Hour }
local ORDER = { "profit", "material", "value", "hour" }
Market.VIEWS = VIEWS

-- A list of materials starts in the materials' order (the Materials window's, Data.SortMaterials); the bands start
-- by their change, the biggest rise first. (Profit keeps its days in order.)
local DEFAULT_SORT = { value = 3 }
local function sortOf(view, create)
    local sort = Market.sort[view]
    if not sort and (create or DEFAULT_SORT[view]) then
        sort = { col = DEFAULT_SORT[view], desc = true }
        Market.sort[view] = sort
    end
    -- (A click on a title saves the column's key, Widgets.SortClick: its index here.)
    if sort and sort.key ~= nil then
        for i, col in ipairs(VIEWS[view].columns) do if W.ColumnKey(col) == sort.key then sort.col = i end end
    end
    return sort
end

--- Picks a row of a view (the one on show by default): its chart shows, in every instance on that view.
function Market.Select(key, view)
    view = pickSlot(view or Market.view)
    Market.pick[view] = key
    local s = saved()
    s.pick = s.pick or {}
    s.pick[view] = key
    Market.Refresh()
end

--- The rows of the view, and the key of the picked row (the first one when the picked one is not there).
function Market.Rows()
    local view = VIEWS[Market.view]
    local rows = view.Rows()
    -- Sorted by the column whose title was clicked; without one, in the view's own order.
    local sort = sortOf(Market.view)
    -- (Widgets.SortRows, as every table: grouped rows inside their group, under its heading; row.sort's values.)
    if sort and sort.col and VIEWS[Market.view].columns[sort.col] then rows = W.SortRows(rows, sort.col, sort.desc) end
    local picked
    local slot = pickSlot(Market.view)
    for _, row in ipairs(rows) do
        if row.key ~= nil and row.key == Market.pick[slot] then picked = row.key end
    end
    if picked == nil then
        -- The first row that can be picked (headings cannot). A shared pick that this tab does not list (its search
        -- or Min disenchants hides it) stays the pick of the other tabs: only this tab shows its first row.
        for _, row in ipairs(rows) do
            if row.key ~= nil then
                picked = row.key
                if not SHARED_PICK[Market.view] or Market.pick[slot] == nil then Market.pick[slot] = picked end
                break
            end
        end
    end
    -- (The picked row has the band, `picked`: not `group`, which the sort keeps in place as a heading.)
    for _, row in ipairs(rows) do if row.key ~= nil then row.picked = row.key == picked end end
    if #rows == 0 then
        local n = #view.columns
        local search = Market.SearchText()
        local gone = Market.view ~= "profit" and ns.MinDe.Hidden("market." .. Market.view) > 0
        local cells = { GREY .. (gone and ns.MinDe.Empty(Market.view == "value" and "band" or "material",
            ns.MinDisenchants()) or search ~= "" and W.NoMatch(search) or Market.view == "profit" and "No sale with a known "
            .. "cost in this time." or "The addon has not seen a price for this yet.") .. "|r" }
        for i = 2, n do cells[i] = "" end
        rows[1] = { cells = cells, span = true }
    end
    return rows, picked
end

local draw
--- Draws the window and each of its pop-outs that shows.
function Market.Refresh() inst.Each(function() draw() end) end

-- Draws the instance whose widgets are loaded.
function draw()
    if not f or not f:IsShown() then return end
    -- A tab in its own window: the window shows the first tab still in it (not remembered), the tab dims.
    if not popTab then
        Market.view = Market.pops.FirstIn(Market.view)
        Market.pops.Dim(tabs)
    end
    restore()
    local view = VIEWS[Market.view]
    local rows, picked = Market.Rows()
    -- The sorted column shows an arrow in its title (Widgets.List); the rows come sorted (Market.Rows).
    list:SetColumns(view.columns, "market." .. Market.view)
    list:SetSource(#rows, function(i) return rows[i] end)
    list:SetGroupAll(list.marketAll, Market.view == "value" and { ns.GroupState("market.value") } or nil, Market.Refresh)
    list:Refresh()
    -- The picked row (the one the chart shows) is scrolled into view (a) when the window opens and (b) when the picked
    -- row of the tab on show changes (another row picked, or the first one taking over), so the chart never shows a
    -- row the player cannot see. Never on a tab change: the tab's kept scroll wins (UI.md Layout 2, BUG-07); never on
    -- a refresh of the same pick (UI.md Actions 4). Per instance (its list).
    local changed = rawget(list, "pickView") == Market.view and rawget(list, "pickKey") ~= picked
    list.pickView, list.pickKey = Market.view, picked
    if rawget(list, "reveal") or changed then
        list.reveal = nil
        local fit = math.max(1, math.floor(((tonumber((list:GetHeight())) or 0) - 24 + W.FIT_SLACK) / 22))
        for i, row in ipairs(rows) do
            if row.picked then
                if i <= list.offset or i > list.offset + fit then
                    list.offset = math.max(0, i - fit)
                    list:Refresh()
                end
                break
            end
        end
    end
    keep()
    -- The list is as wide as its columns need (all of them, the first in full), the chart at least CHART_MIN at its
    -- right; the window as wide as both, or its rows of controls, up to the screen (SDD 107, 120). The player may make
    -- it wider (the chart takes it, and that width stays); one that only came from another view shrinks back.
    local need = rawget(list, "neededWidth")
    local lw = type(need) == "number" and math.ceil(need) or list:GetWidth()
    lw = math.min(lw, math.floor(W.ScreenWidth()) - 24 - 10 - CHART_MIN)
    -- The Gear tab's filters on a row of their own under the first (as the Reports' Purchases): the list under it.
    local gearRow = Market.view == "value"
    gearBar:SetShown(gearRow)
    local listTop = filterBar.top + W.BAR_H.filters + 4
    if gearRow then
        gearBar:Place(filterBar.top + W.BAR_H.filters + 2, 12, 12)
        listTop = listTop + W.BAR_H.filters + 2
        for _, d in ipairs(gearDrops) do d:Update() end
    end
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -listTop)
    -- The search first, where the view has one; the Time filter first where it has none. (Before the room for
    -- the filters is measured: from Profit, which has none, the Time filter moves back right; monkey seed 505.)
    local searchable = not NO_SEARCH[Market.view]
    for _, x in ipairs(searchParts) do x:SetShown(searchable) end
    if searchable then searchBox:Update() end
    timeLabel:ClearAllPoints()
    if searchable then timeLabel:SetPoint("LEFT", searchBox, "RIGHT", 16, 0)
    else timeLabel:SetPoint("LEFT", filterBar, "LEFT", 2, 0) end
    -- (The list's Collapse all is its + / - in its title band: the filter row holds no button for it.)
    list.controlsWidth = nil
    -- Min disenchants: after the Time, over the chart, so the list is no wider than its columns need.
    minDe:SetShown(Market.view ~= "profit")
    minDe:Update()
    minDe.label:ClearAllPoints()
    minDe.label:SetPoint("LEFT", rangeDrop, "RIGHT", 16, 0)
    list.margin = 24 + 10 + CHART_MIN
    if math.abs((list:GetWidth() or 0) - lw) >= 1 then
        list:SetWidth(lw)
        list:Refresh()
    end
    -- (A list widened for its Collapse all keeps the chart its least width beside it.)
    W.FitTables(f, { list }, Market.view, list.controlsWidth and (lw + list.margin) or nil)
    rangeDrop:Update()
    for key, b in pairs(tabs) do b:SetSelected(key == Market.view) end
    if picked ~= nil or Market.view == "profit" then
        local data, name, text = view.Chart(picked)
        title:SetText(name or "")
        facts:SetText(text or "")
        chart:SetData(data)
    else
        title:SetText("")
        facts:SetText("")
        chart:SetData({ empty = "The addon has not seen a price for this yet." })
    end
    -- The chart starts under the facts, which take as many lines as they need.
    -- (Its box as high as its lines, set: a wrapped line left to the text's own size was cut, as in GearWindow.)
    local lines = math.max(12, math.ceil(tonumber((facts:GetStringHeight())) or 12))
    facts:SetHeight(lines)
    chart:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, -(26 + lines + 8))
    chart:Refresh()
    -- The self-check after the chart is drawn (its labels are texts of the window too).
    W.CheckLayout(f, { list }, Market.view)
end

-- The state every instance shares, from the saved data, once (the window or a pop-out may be built first).
local stateLoaded = false
local function loadState()
    if stateLoaded then return end
    stateLoaded = true
    local s = saved()
    -- (The Essences tab left in 0.4.0: a saved view of it opens Materials.)
    if s.view == "essence" then s.view = "material" end
    if VIEWS[s.view] then Market.view, ownView = s.view, s.view end
    -- (Until 0.4.70 Materials and Time of day kept a pick each: Materials' wins, else Time of day's.)
    if type(s.pick) == "table" and s.pick.material == nil and s.pick.hour ~= nil then s.pick.material = s.pick.hour end
    if type(s.pick) == "table" then s.pick.hour = nil end
    for key, value in pairs(s.pick or {}) do Market.pick[key] = value end
    for _, r in ipairs(RANGES) do if r[1] == s.range then Market.range = r[1] end end
    if s.range == "all" or s.range == "session" or ns.Util.DaySpan(s.range) or scanStart(s.range) then Market.range = s.range end
    -- 0.3.145: the lists of materials start in the materials' order once (a sort picked before is dropped).
    if not s.materialOrder then
        s.materialOrder = true
        if type(s.sort) == "table" then
            s.sort.material, s.sort.hour, s.sort.essence = nil, nil, nil
        end
    end
    for key, value in pairs(s.sort or {}) do Market.sort[key] = value end
    if type(s.search) == "table" then Market.search = s.search end
    -- The Gear tab's filters (after 0.4.81), each set with at least one ticked.
    local g = type(s.gearFilter) == "table" and s.gearFilter or nil
    if g and type(g.classes) == "table" and type(g.qualities) == "table" and type(g.bandsOff) == "table"
        and next(g.classes) and next(g.qualities) then
        Market.gearFilter = g
    end
    s.search = Market.search
end

-- Builds the window (host nil) or the pop-out of one tab (host: Widgets.PopOuts), with fresh widgets.
local function build(host)
    loadState()
    tabs, searchParts = {}, {}
    popTab = host and host.tab or nil
    local me = inst.Current()
    local function on(fn) return inst.On(me, fn) end
    -- (Its frame and saved key keep the old name "Market": the place and size saved stay.)
    if host then
        f = W.Window(host.global, host.title, host.key, MIN_W, 480, MIN_W, 320)
        f.layoutName = host.key
        Market.pops.TitleButton(f, host.tab)
    else
        f = W.Window("SalvagerMarketFrame", "Salvager Charts", "market", MIN_W, 480, MIN_W, 320)
        f.layoutName = "market"
        Market.pops.TitleButton(f)
    end
    f.checkLater = true   -- (Market.Refresh runs the self-check once the chart is drawn)
    -- The chart takes the width the list leaves: the player may make the window wider, and that width stays.
    f.fitGrows = true
    -- (0.4.0: a width saved before the windows were tight came from a list sized for extremes: dropped once.)
    if not f.saved.tightW then f.saved.tightW, f.saved.w = true, nil end
    if (tonumber(f.saved.w) or 0) > MIN_W then f.userW = f.saved.w end
    -- From the top: the tabs, the filter row (Time), then the list and the chart (UI.md Controls 1); a pop-out has no
    -- tabs: its filter row is right under the title bar.
    local tabBar = W.Bar(f, "tabs"):Place(24, 12, 12)
    local top = host and 28 or 58
    local filters = W.Bar(f, "filters"):Place(top, 12, 12)
    filterBar = filters
    if host then tabBar:Hide() else Market.bars, Market.tabs = { tabs = tabBar, filters = filters }, tabs end   -- (specs)
    local help = {
        material = "The average price of one material over time, its lowest listing, your calculated break-even, and "
            .. "how many units were listed.",
        value = "The Expected disenchant value (EDV) of an item level band over time, against its calculated buy limit: "
            .. "is gear worth buying now? By gear type, quality and band; under each band the gear you disenchanted in "
            .. "it, with what its materials are worth.",
        profit = "The total actual profit of your sales (units with a known cost, less deposits lost), added up over time, and per day.",
        hour = "The average price of a material at each time of day, over the time picked: when to post, and when to buy.",
    }
    for _, key in ipairs(ORDER) do
        local b = W.Tab(tabBar, VIEWS[key].title, on(function()
            keep()
            Market.view = key
            saved().view = key
            Market.Refresh()
        end), help[key])
        tabBar:Add(b, key == "hour" and 110 or 90)
        tabs[key] = b
    end
    -- The search first (UI.md Controls 6), then the time the charts cover.
    local SEARCH_HELP = "Shows the rows whose name has this text, in any case: the material's (Materials, Time of day), "
        .. "the band's or the gear's (Gear, \"Uncommon Armor 26-30\"). Each view keeps its own."
    searchBox = W.Search(filters, 110, on(function() return Market.SearchText() end), on(function(text)
        if NO_SEARCH[Market.view] then return end
        Market.search[Market.view] = text ~= "" and text or nil
        list.offset = 0
        Market.Refresh()
    end), SEARCH_HELP)
    local searchLabel, searchArea = filters:AddFilter("Search", searchBox, 110, SEARCH_HELP)
    searchParts = { searchLabel, searchArea, searchBox }
    if not host then Market.searchBox = searchBox end   -- (the specs type in it)
    -- The time the charts cover: one choice, or a day, a range of days or one scan on the calendar (SDD 154).
    local TIME_HELP = "The time the charts and the change columns cover: all time, " .. ns.SESSION_HELP
        .. ", from a preset's time ago to now, "
        .. "or on the calendar only a day, one material scan or a range of days."
    local options = {}
    for _, r in ipairs(RANGES) do options[#options + 1] = { r[1], r[2] } end
    rangeDrop = W.DatePicker(filters, Market.TIME_W, { title = "Time", tooltip = TIME_HELP, presets = options,
        columns = 3, noun = "scans", get = function() return Market.range end,
        set = on(function(key)
            Market.range = key
            saved().range = key
            Market.Refresh()
        end), entries = Market.ScanEntries, entryTime = scanStart,
        entryName = function(key) local t = scanStart(key) return t and ns.Util.FormatDateTime(t) or nil end })
    timeLabel = filters:AddFilter("Time", rangeDrop, Market.TIME_W, TIME_HELP)
    -- Min disenchants (SDD 171), after the Time: the lists of materials and of bands; Profit's days have none.
    minDe = ns.MinDeBox(filters, { view = function() return "market." .. Market.view end, count = function()
        return Market.view == "value" and "your disenchants of the band, and of each gear under it, all time (the "
            .. "Disenchanted column)." or "your disenchants that gave the material, all time (the Disenchanted column)."
    end })
    -- The Gear tab's filters (UI.md Controls 2: a dropdown of check boxes each; at least one stays ticked).
    gearBar = W.Bar(f, "filters")
    gearBar:Place(top + W.BAR_H.filters + 2, 12, 12)
    gearBar:Hide()
    if not host then Market.gearBar = gearBar end   -- (the specs)
    local gearChanged = on(function()
        saved().gearFilter = Market.gearFilter
        list.offset = 0
        Market.Refresh()
    end)
    local function setOf(name, invert, all)
        return function(key)
            local tbl = Market.gearFilter[name]
            if invert then return not tbl[key] end
            return tbl[key] and true or false
        end, function(key, ticked)
            local tbl = Market.gearFilter[name]
            if invert then tbl[key] = (not ticked) or nil else tbl[key] = ticked or nil end
            local any = false
            for _, k in ipairs(all) do if (invert and not tbl[k]) or (not invert and tbl[k]) then any = true end end
            if not any then
                if invert then tbl[key] = nil else tbl[key] = true end
                ns.Print("at least one must stay ticked")
            end
            gearChanged()
        end
    end
    local function allOr(names, total) return #names == total and "All" or table.concat(names, ", ") end
    gearDrops = {}
    local function addGear(label, drop, tip)
        gearBar:AddFilter(label, drop, drop.maxWidth, tip)
        gearDrops[#gearDrops + 1] = drop
    end
    local cGet, cSet = setOf("classes", false, { Data.CLASS_ARMOR, Data.CLASS_WEAPON })
    -- ("Item type": the user's word, 2026-12-02; the Reports' and the Ledger's same filter is "Gear".)
    addGear("Item type", W.Dropdown(gearBar, 100, { { Data.CLASS_ARMOR, "Armor" }, { Data.CLASS_WEAPON, "Weapons" } },
        cGet, cSet, "Which item types show: armor, weapons, or both.", "Item type", allOr),
        "Item types: armor, weapons, or both.")
    local qGet, qSet = setOf("qualities", false, { 2, 3, 4 })
    addGear("Quality", W.Dropdown(gearBar, 140, { { 2, ns.QualityText(2) }, { 3, ns.QualityText(3) },
        { 4, ns.QualityText(4) } }, qGet, qSet, "Which qualities show.", "Quality", allOr), "Uncommon, Rare, Epic.")
    local bandOptions, bandKeys = {}, {}
    for _, b in ipairs(ns.LevelBands()) do
        bandOptions[#bandOptions + 1] = { b.up, b.label }
        bandKeys[#bandKeys + 1] = b.up
    end
    local bGet, bSet = setOf("bandsOff", true, bandKeys)
    addGear("Bands", W.Dropdown(gearBar, 120, bandOptions, bGet, bSet, "Which item level bands show.", "Bands",
        function(names, total)
            if #names == total then return "All" end
            if #names > 2 then return #names .. " bands" end
            return table.concat(names, ", ")
        end), "Item level bands: a band is a range of item levels that disenchants into the same materials.")
    list = W.List(f, { rowHeight = 22 })
    if not host then Market.list = list end   -- (the specs scroll it)
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(top + 30))
    list:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 14)
    list:SetWidth(370)   -- (until the first fit: Market.Refresh sets it from the columns)
    -- The table's Collapse all / Expand all: its + / - in the table's title band (SDD 149).
    list.marketAll = W.GroupAllButton(list)
    -- A click on a column title sorts by it (Widgets.SortClick); a second click turns the order around.
    list.sortState, list.presorted = on(function(create) return sortOf(Market.view, create) end), true
    list.onSortChanged = function()
        saved().sort = Market.sort
        Market.Refresh()
    end
    title = W.Label(f, "", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", list, "TOPRIGHT", 12, -2)
    facts = W.Label(f, "", "GameFontHighlightSmall")
    facts:SetPoint("TOPLEFT", list, "TOPRIGHT", 12, -26)
    facts:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    facts:SetJustifyH("LEFT")
    -- The facts wrap and push the chart down (UI.md Layout 6): see placeChart.
    chart = W.Chart(f)
    chart:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)
    f.onResize = on(function() draw() end)
    f:HookScript("OnShow", on(function()
        list.reveal = true
        Market.Refresh()
    end))
    f:HookScript("OnHide", on(keep))
end

local function ensure()
    if not inst.main then inst.New({}, function() build(nil) end, true) end
end

-- Every tab pops out into a window of its own (SDD 138).
Market.pops = W.PopOuts({ name = "Charts", key = "market",
    tabs = (function()
        local t = {}
        for _, key in ipairs(ORDER) do t[#t + 1] = { key, VIEWS[key].title } end
        return t
    end)(),
    build = function(h) return inst.New({ tab = h.tab }, function() build(h) end).f end,
    show = function(tab) Market.ShowView(tab) end,
    current = function() return inst.main and inst.With(inst.main, function() return Market.view end) or nil end,
    refresh = function() Market.Refresh() end })

function Market.Toggle()
    ensure()
    f.UserToggle()
end

--- Shows the window on a tab; a tab in its own window comes to the front there.
function Market.ShowView(key)
    if not VIEWS[key] then return end
    if Market.pops.IsOut(key) then Market.pops.frames[key]:Raise() return end
    ensure()
    Market.view = key
    saved().view = key
    if f:IsShown() then Market.Refresh() else f.UserShow() end
end

--- Opens the window again if it was open the last time (the auction house opened).
function Market.Restore()
    local s = ns.db.windows.market
    if not (s and s.open) then return end
    ensure()
    f:Show()
end

for _, e in ipairs({ "SALVAGER_PRICES_DONE", "SALVAGER_LEDGER", "SALVAGER_SETTINGS" }) do
    ns.On(e, function() Market.Refresh() end)
end
