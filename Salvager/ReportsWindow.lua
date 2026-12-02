-- Salvager: the Reports window. What the trading made, for a period you pick (this session, a past one, the last
-- hours or days, or all time):
--   Gold       Statement: the trading profit, what the records explain, other sources, the total, the check against
--              your gold; Sessions: each session of the period; All: every change of your gold, newest first
--   Purchases  (key "gear") Gear (key "history", History before): every piece of gear you bought and
--              disenchanted, best first; Bands: the profit by gear type, quality and item level band
--   Sales      (key "materials") Gear: what each gear's materials really sold for against its price
--              (Ledger.GearSales); Materials: what each material gave, sold for and cost, and what is left; Auctions:
--              your auctions, for sale and ended; Competition: who undercut you, what it cost you and how you answered
--   Breakdown  Overview (key "accuracy"): per item level band and its gear, the values when bought against what the
--              disenchants really made (SDD 147); Odds (key "odds"): per band, the game's disenchant table against your
--              disenchants (OddsWindow.lua). Each subtab pops out on its own (the saved places of before).
local _, ns = ...

local Ledger, W = ns.Ledger, ns.Widgets

-- auctionsRange: the Sales > Auctions subtab's own Period (the user, 2026-12-02: "default is this session").
local Reports = { view = "gold", range = "24h", auctionsRange = "session", goldTab = "statement", gearTab = "history", salesTab = "gear",
    -- The Gear view's filters (kept in the window's saved data).
    filter = { classes = { [4] = true, [2] = true }, qualities = { [2] = true, [3] = true, [4] = true }, bandsOff = {},
        salvager = "all" } }
ns.Reports = Reports

local GREY, GOLD, GREEN, RED, WARN = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040", "|cffff8000"
local INDENT = 22
local FEW = 20   -- fewer disenchants than this: the numbers rest on few samples (grey)

-- All time first, then the presets; a day, a past session or a range of days is picked on the calendar (SDD 154).
local RANGES = {
    { "all", "All time", nil },
    { "session", "This session" },
    { "24h", "Last 24 hours", 86400 },
    { "7d", "Last 7 days", 7 * 86400 },
    { "30d", "Last 30 days", 30 * 86400 },
}
Reports.PERIOD_W = 250   -- the Period field at most: a session on a 12-hour clock ("2026-11-26 10:49 PM, 12 h 10 min")
-- The tabs (SDD 152; the order and the name the user's of 2026-11-30): Gold, Sales, Purchases, Breakdown. The keys
-- stay those of before (the saved tab, the pop-outs' names and places): "gear" is Purchases, "materials" Sales,
-- "accuracy" the Breakdown's Overview (Accuracy, then Bands Breakdown), "odds" its Odds (Disenchant Odds, a tab until
-- the user's of 2026-12-02: "Move the disenchant odds as a subtab of Bands Breakdown. Rename bands breakdown to just
-- Breakdown, the first subtab called Overview, the second subtab called Odds").
local ORDER = { "gold", "materials", "gear", "accuracy" }
local BREAKDOWN = { accuracy = true, odds = true }   -- the views of the Breakdown tab (its subtabs)
-- The views: a tab's title, or the Breakdown's subtab's (its pop-out says "Breakdown Odds").
local TITLES = { gold = "Gold", gear = "Purchases", materials = "Sales", accuracy = "Breakdown", odds = "Odds" }
local POP_TITLES = { accuracy = "Breakdown Overview", odds = "Breakdown Odds" }
local HELP = {
    gold = "What the trading made, what the records explain, other sources and the total, checked against your gold; "
        .. "each session; every change of your gold.",
    gear = "What the gear you bought and disenchanted made: gear by gear, and by band.",
    materials = "Each gear: what its materials really sold for against its price; each material: how many you got "
        .. "and sold, what they sold for and cost, and what is left; your auctions, for sale and ended; who "
        .. "undercut your auctions, what it cost you and how you answered.",
    odds = "Every item level band of every quality and gear type: how often each material comes and how many, by the "
        .. "game's table, against your own disenchants (with and without the Arcane Salvager), and the chance to lose "
        .. "at the buy limit. All your disenchants count: the period does not apply. Point at a column title for more.",
    accuracy = "How good the values shown when you bought were: per item level band and the gear in it, the average "
        .. "price paid, the disenchant value, loss and profit expected when you bought, against what the disenchants "
        .. "really made, each averaged per piece of gear.",
}
-- The Breakdown tab: what both subtabs hold.
local BREAKDOWN_HELP = "Overview: how good the values shown when you bought were, per item level band and its gear. "
    .. "Odds: how often each material comes in every band, by the game's table and by your own disenchants."
-- The views before 0.3.129: the Gear tab ("profit") and the Items tab are the Gear view's two subtabs now. Before
-- 0.4.22 Competition was a tab: it is the Sales tab's second subtab now.
local OLD_VIEW = { profit = { "gear", "bands" }, items = { "gear", "history" }, competition = { "materials", "competition" } }

-- Money in a column: every coin under the largest one with two digits, so the coins line up (UI.md Tables 9).
local function money(c) return c and ns.MoneyColumn(c, "column") or "-" end
local function signed(c)
    c = math.floor((c or 0) + 0.5)
    if c == 0 then return ns.MoneyColumn(0, "column") end
    return (c > 0 and (GREEN .. "+") or RED) .. ns.MoneyColumn(c, "column") .. "|r"
end
local function pct(part, whole)
    if not whole or whole == 0 then return GREY .. "-|r" end
    local p = math.floor(part / whole * 100 + 0.5)
    if p == 0 then return "|cffffffff0%|r" end   -- (no gain, no loss: plain, UI.md Tables 7)
    return (p > 0 and (GREEN .. "+") or RED) .. p .. "%|r"
end
Reports.Pct = pct   -- (the specs read it)
local function note(text) return { cells = { GREY .. text .. "|r" }, span = true } end
local function count(n) return (n < FEW and GREY or "") .. n .. (n < FEW and "|r" or "") end

-- The actual values (SDD NEXT): made from the actual disenchant value (ADV) of the pieces whose every unit a sale or a
-- craft took (Ledger.Trace). Nil (no such piece) is a grey "-"; `few` (Reports.ActualFew) is grey with "*".
local DASH = GREY .. "-|r"
local function actualMoney(c, few)
    if c == nil then return DASH end
    if few then return GREY .. ns.MoneyColumn(math.floor(c + 0.5), "column") .. "*|r" end
    return money(math.floor(c + 0.5))
end
local function actualSigned(c, few)
    if c == nil then return DASH end
    if not few then return signed(c) end
    c = math.floor(c + 0.5)
    return GREY .. (c > 0 and "+" or "") .. ns.MoneyColumn(c, "column") .. "*|r"
end
local function actualPct(part, whole, few)
    if not whole or whole == 0 then return DASH end
    if not few then return pct(part, whole) end
    local p = math.floor(part / whole * 100 + 0.5)
    return GREY .. (p > 0 and "+" or "") .. p .. "%*|r"
end

--- Too few to judge the actual values of a row (SDD NEXT): fewer than 20 pieces with an actual value (`an`), or less
--- than half of the row's units sold or used in crafts (`soldUnits` of `units`, Ledger.Trace).
function Reports.ActualFew(x)
    return (x.an or 0) < FEW or ((x.units or 0) > 0 and (x.soldUnits or 0) < x.units / 2)
end

--- What a row's hover says of its actual values (SDD NEXT): how many of its `n` pieces have one (`an`: every unit of
--- their materials sold or used in a craft), and how many of its units sold (`soldUnits` of `units`, lesser units).
function Reports.SoldNote(x)
    local n, an = x.n or 0, x.an or 0
    local text = string.format("Actual values: %d of %d %s had every unit of their materials sold or used in a craft "
        .. "(first in, first out); %d of %d units sold (a greater essence as three lesser).", an, n,
        n == 1 and "piece" or "pieces", math.floor((x.soldUnits or 0) + 0.5), math.floor((x.units or 0) + 0.5))
    if an == n then return text end
    if an == 0 then return text .. " No actual value yet: \"-\" until the materials sell; no estimate stands in." end
    return text .. string.format(" The actual values are of those %d; the other %d are left out until their materials "
        .. "sell (a unit not sold has no actual value).", an, n - an)
end
local function lostCol(c)   -- money lost: red with its "-" (UI.md Tables 7)
    c = math.floor((c or 0) + 0.5)
    return c > 0 and (RED .. "-" .. ns.MoneyColumn(c, "column") .. "|r") or ns.MoneyColumn(0, "column")
end
local function gapCol(g) return g and (RED .. "-" .. ns.MoneyColumn(math.floor(g + 0.5), "column") .. "|r") or "-" end
local function gapPctCol(p)
    if not p then return "-" end
    local t = string.format("%.1f", p)
    if tonumber(t) == 0 then return "0.0%" end   -- (a gap under 0.05%: no sign, no "-0.0%")
    return RED .. "-" .. t .. "%|r"
end

local function sessions() return ns.db.sessions end

--- Does the view on show keep its own Period? Sales > Auctions (the user, 2026-12-02), This session at first.
function Reports.OwnPeriod() return Reports.view == "materials" and Reports.salesTab == "auctions" end
--- The Period value of the view on show.
function Reports.Range() return Reports.OwnPeriod() and Reports.auctionsRange or Reports.range end

--- A past session picked in the Period menu (range "s:<start>"), or nil.
local function picked(key)
    local start = tonumber(tostring(key or Reports.range):match("^s:(%d+)$"))
    return start and ns.Statement.Find(sessions(), ns.Gold.Char(true), start) or nil
end

--- "45 min", "2 h 05 min", "3 d 4 h".
function Reports.Length(sec)
    sec = math.max(0, math.floor(sec or 0))
    local m = math.floor(sec / 60)
    if m < 60 then return m .. " min" end
    local h = math.floor(m / 60)
    if h < 24 then return string.format("%d h %02d min", h, m % 60) end
    return string.format("%d d %d h", math.floor(h / 24), h % 24)
end
local function when(t) return ns.Util.FormatDateTime(t) end

--- A session's name: its start and its length ("11-26 18:49, 1 h 10 min").
function Reports.SessionName(s)
    return when(s.start) .. ", " .. Reports.Length((s.stop or time()) - s.start)
end

--- The sessions of this character that started from `from` to `to`, oldest first, as the Period's calendar shows
--- them (SDD 154): { key ("s:<start>", the one on now too), t, text ("18:49, 1 h 10 min"), note ("Total +5g": its Total) }.
function Reports.SessionEntries(from, to)
    local out = {}
    for _, s in ipairs(ns.Statement.Sessions(sessions(), ns.Gold.Char(true))) do
        if s.start >= from and s.start <= to then
            local total = ns.Gold.SessionSums(s).total
            local c = math.floor((total or 0) + 0.5)
            table.insert(out, 1, { key = "s:" .. s.start, t = s.start,
                text = ns.Clock(s.start) .. ", " .. Reports.Length((s.stop or time()) - s.start) .. (s.stop and "" or " (now)"),
                note = "Total " .. (c > 0 and (GREEN .. "+") or c < 0 and RED or "") .. ns.MoneyColumn(c, "calculated")
                    .. (c ~= 0 and "|r" or "") })
        end
    end
    return out
end

--- The start of the session a Period value picks (this session, "s:<start>"), or nil.
function Reports.SessionTime(key)
    if key == "session" then return ns.SessionStart() end
    return tonumber(tostring(key):match("^s:(%d+)$"))
end

--- The time picked: its start (nil = all), its name, and its end (nil = now). `key`: a Period value (default the
--- shared one, Reports.range).
function Reports.From(key)
    key = key or Reports.range
    if key == "session" then return ns.SessionStart(), "This session", nil end
    local s = picked(key)
    if s then return s.start, "Session " .. Reports.SessionName(s), s.stop end
    -- A day or a range of days (SDD 154): from its first 00:00 to its last second (now, while that is to come).
    local dFrom, dTo, dText = ns.Util.DaySpan(key)
    if dFrom then return dFrom, dText, (dTo < time()) and dTo or nil end
    for _, r in ipairs(RANGES) do
        if r[1] == key then return r[3] and (time() - r[3]) or nil, r[2], nil end
    end
    return nil, "All time", nil
end

--- The rows of the Period filter's list: all time, this session, the last 24 hours, 7 days, 30 days. Days, past
--- sessions and ranges are on its calendar (Widgets.DatePicker, SDD 154).
function Reports.PeriodOptions()
    local out = {}
    for _, r in ipairs(RANGES) do out[#out + 1] = { r[1], r[2] } end
    return out
end

-- The help line of every actual value (SDD NEXT): which pieces have one.
local ACTUAL_ONLY = "Only the pieces sold in full count: every unit of their materials sold or went into a craft. A "
    .. "unit not sold yet has no actual value, so its piece is left out until it sells (the row's hover says how many; "
    .. "\"-\": none). Grey with * = fewer than 20 pieces sold in full, or less than half of the row's units sold."

local COLUMNS = {
    -- A statement: the labels take the free width, the amounts end at the right edge (UI.md Tables 8). Each line's
    -- label says what its amount is (a total, an estimate, a difference), so the column itself is raw.
    statement = { { "What", 260, kind = "raw" }, { "Amount", 90, kind = "label", help = { "Amount", "Gold, silver and copper; + came in, "
            .. "- went out. Green and red only for gold you really gained or lost; grey for values at today's prices.",
            "Each line's label says what its amount is: a total, a net, an estimate or a difference." } },
        statement = true },
    goldLog = { { "What", 200, kind = "raw" }, { "Time", 90, kind = "raw", help = ns.TimeHelp("Time", "When your gold changed.") },
        { "Change", 90, kind = "raw" },
        { "Kind", 140, kind = "raw", help = { "Kind", "What the change was: told by what the addon did (a purchase, a "
            .. "deposit, a mail taken), else by the window open then (vendor, mailbox, trade)." } },
        { "Gold after", 90, kind = "raw" } },
    -- The Sessions subtab (SDD 152): one row per session.
    sessions = { { "Session", 200, kind = "raw", help = ns.TimeHelp("Session", "Its start and its length, from login to logout. "
            .. "Click one: its statement.") },
        { "Net trading profit", 90, key = "Trading profit", kind = "calculated",
            formula = "Total sales after the cut - Total cost of what you sold - Total deposits lost - Total cancel fees",
            help = { "Net trading profit", "What the session's sales brought, minus what "
            .. "the things sold cost you, the deposits lost and the cancel fees (the statement's Net trading profit)." } },
        { "Total", 90, kind = "calculated", formula = "Net trading profit + Net from sales while you were away + Estimated "
            .. "change in your stock's value",
            help = { "Total", "How much richer the session made you: its trading profit, plus what "
            .. "sold while you were away, plus the change in your stock's value (the statement's Total)." } } },
    profit = { { "Band", 190, kind = "raw" }, { "Disenchanted", 70, kind = "raw", help = { "Disenchanted", "Disenchants of gear whose "
            .. "price is known. Grey: fewer than 20, too few to trust." } },
        { "With Salvager", 60, kind = "raw", help = { "With Salvager", "How many of them had the Arcane Salvager's bonus." } },
        { "Total purchase price (PP)", 80, key = "Paid", kind = "calculated",
            formula = "the sum of the purchase prices of the row's disenchanted pieces",
            help = { "Total purchase price (PP)", "What you paid for the gear, all its pieces together." } },
        { "Expected materials value (EMV)", 90, key = "Disenchant value", kind = "estimate",
            formula = "the sum over the row's disenchants of each one's materials at their prices then, after the cut",
            help = { "Expected materials value (EMV)",
            "What the materials were worth when you disenchanted, after the cut." } },
        { "Calculated actual disenchant value (ADV)", 90, key = "Sold value", kind = "calculated",
            formula = "the sum over the units of the pieces sold in full of the net of the sale that took each (first "
                .. "in, first out) - its part of the deposits lost",
            help = { "Calculated actual disenchant value (ADV)", "What the materials of the pieces sold in full really "
            .. "brought, after the cut: each unit at the net of the sale that took it (first in, first out: an "
            .. "estimate), less its part of the deposits lost.",
            "Units you crafted Arcane Salvagers with count at that material's average sale: reinvested, not lost.",
            ACTUAL_ONLY } },
        { "Calculated actual profit (AP)", 80, key = "Profit", kind = "calculated",
            formula = "ADV - the PP of the pieces sold in full",
            help = { "Calculated actual profit (AP)", "ADV - PP: the actual "
            .. "disenchant value minus what the pieces sold in full cost (not the Total purchase price of all)." } },
        { "Actual Return (AR %)", 50, key = "Return", kind = "calculated",
            formula = "AP / the PP of the pieces sold in full x 100",
            help = { "Actual Return (AR %)", "AP / PP: the actual "
            .. "profit as a share of what the pieces sold in full cost." } },
        { "Average actual profit each", 70, key = "Profit each", kind = "average",
            formula = "AP / the pieces sold in full",
            help = { "Average actual profit each", "The actual profit (AP) "
            .. "divided by the pieces sold in full." } } },
    materials = { { "Material", 170, kind = "raw" },
        { "Got", 44, kind = "raw", help = { "Got", "Units your disenchants gave in this time." } },
        { "Sold", 44, kind = "raw" },
        { "Net you got", 80, key = "Sold for", kind = "calculated",
            formula = "the sum of the material's sales in this time, each after the auction house cut, of the units "
                .. "with a known cost",
            help = { "Net you got", "What the sales of the units with a known cost brought, after the cut.",
                "A unit sold with no known cost has no profit: its net is on the row's hover, in no column. \"-\": "
                    .. "no unit sold had a known cost." } },
        { "Cost total", 80, key = "Cost of sold", kind = "calculated",
            formula = "the sum over the units sold of each unit's share of the purchase price of the gear it came from",
            help = { "Cost total", "The part of what you paid for the gear that went to "
            .. "the units sold." } },
        { "Deposits lost total", 70, key = "Deposits lost", kind = "calculated",
            formula = "the sum of the deposits of the material's auctions that were cancelled or ran out",
            help = { "Deposits lost total", "Deposits of auctions that were cancelled or ran out." } },
        { "Actual profit total", 80, key = "Profit", kind = "calculated",
            formula = "Net you got - Cost total - Deposits lost total",
            help = { "Actual profit total", "What the units with a known cost brought, minus their cost, minus the "
                .. "deposits lost." } },
        { "Held", 44, kind = "raw", help = { "Held", "Units in your bags and your bank now.",
            "A material's hover says how many you used in Arcane Salvager crafts." } },
        { "Listed", 44, kind = "raw", help = { "Listed", "Units on the auction house now, not sold yet (as of the last "
            .. "time the addon read your auctions)." } },
        { "Expected value", 80, key = "Value", kind = "estimate",
            formula = "(Held + Listed) x the price now x the sell price ratio x 0.95 (the cut) - the deposits lost per unit "
                .. "sold; an essence at the better of its two forms (1 greater = 3 lesser)",
            help = { "Expected value", "Held and listed units at what one unit is expected to "
            .. "be worth now: the price times "
            .. "its sell price ratio, after the cut, less the deposits lost per unit sold (as in the statement's stock).",
            "An essence counts at the better of its two forms (1 greater = 3 lesser, free both ways), so a conversion "
                .. "does not change it." } } },
    -- Competition (SDD 109): the summary is a statement; then one table per competitor, one per material.
    compNames = { { "Name", 140, kind = "raw", help = { "Name", "The seller whose listing was under the price of one of your "
            .. "auctions, as the auction house names them (a seller with no name given is left out). Click to "
            .. "open it: per material." } },
        { "Undercuts", 54, kind = "raw", help = { "Undercuts", "Price lines of theirs seen under one of your auctions in "
            .. "this period: once per line, not again while the line stays the same." } },
        { "Share", 44, kind = "calculated", formula = "their undercuts / all undercuts in this period x 100",
            help = { "Share", "Their part of all undercuts in this period. Empty on a material row under a seller "
                .. "(its count is in Undercuts)." } },
        { "Materials", 120, kind = "raw", help = { "Materials", "Which of your materials they undercut, the most often first." } },
        { "Median gap", 70, key = "Typical gap", kind = "average",
            formula = "the median of (your price each - their price each) over their undercuts",
            help = { "Median gap", "How far under your price each: the median, in coins.", "- on a seller of more "
                .. "than one material: coins of different materials do not compare (Median gap % does)." } },
        { "Median gap %", 50, key = "Typical gap %", kind = "average",
            formula = "the median of (your price each - their price each) / your price each x 100 over their undercuts",
            help = { "Median gap %", "The same in percent of your price each." } },
        { "Lowest price each", 70, key = "Lowest price", kind = "raw",
            help = { "Lowest price each", "Their lowest price each seen under yours.", "- on a seller of more than one "
                .. "material: prices of different materials do not compare (the row's tooltip names it)." } },
        { "First seen", 76, kind = "raw", help = ns.TimeHelp("First seen", "Their first undercut in this period.") },
        { "Last seen", 76, kind = "raw", help = ns.TimeHelp("Last seen", "Their last undercut in this period.") },
        { "Active hours (total)", 70, key = "Active hours", kind = "calculated",
            formula = "their undercuts counted per hour of the day; the two hours with the highest total",
            help = ns.TimeHelp("Active hours (total)", "The hours of the day they undercut you most (from that "
            .. "hour to the next).") },
        { "Trend difference", 44, key = "Trend", kind = "calculated",
            formula = "their undercuts in this period - their undercuts in the period before, of the same length",
            help = { "Trend difference", "Undercuts against the period before, of the same length: green "
            .. "when fewer (+ more, - fewer). \"-\" for All time." } },
        { "Total profit lost to them", 84, key = "Profit lost to them", kind = "calculated",
            formula = "cancel fees and deposits of undercut auctions you cancelled + deposits of the reposts + (your "
                .. "first price - the price sold at) x units of reposted units; split evenly between the sellers under you",
            help = { "Total profit lost to them", "Cancel fees and deposits of your "
            .. "undercut auctions you cancelled, the deposits of the reposts, and the lower price your reposted units "
            .. "sold at against your first price. Split evenly when several were under you. The parts are in the "
            .. "row's tooltip." } } },
    compMats = { { "Material", 150, kind = "raw" },
        { "Undercuts", 54, kind = "raw" },
        { "Competitors", 64, kind = "raw", help = { "Competitors", "How many sellers, by name, undercut you on it." } },
        { "Main competitor", 110, kind = "raw", help = { "Main competitor", "The one seen under you most often on it." } },
        { "Median gap", 70, key = "Typical gap", kind = "average",
            formula = "the median of (your price each - their price each) over the undercuts of this material",
            help = { "Median gap", "How far under your price each: the median, in coins." } },
        { "Median gap %", 50, key = "Typical gap %", kind = "average",
            formula = "the median of (your price each - their price each) / your price each x 100 over the undercuts "
                .. "of this material",
            help = { "Median gap %", "The same in percent of your price each." } } },
    items = { { "Gear", 220, kind = "raw" },
        W.ItemLevelColumn("The gear's item level, as it was when you disenchanted it."),
        { "Disenchanted", 70, kind = "raw", help = { "Disenchanted", "Pieces of this gear you "
            .. "bought and disenchanted, with a known price. Grey: fewer than 20, too few to trust." } },
        { "Average purchase price each (PP)", 70, key = "Paid each", kind = "average",
            formula = "the sum of the purchase prices / Disenchanted",
            help = { "Average purchase price each (PP)", "What you paid for one piece, on average." } },
        { "Average actual disenchant value each (ADV)", 80, key = "Sold value each", kind = "average",
            formula = "the actual disenchant value of the pieces sold in full / those pieces",
            help = { "Average actual disenchant value each (ADV)",
            "What one piece's materials really brought, after the cut: each unit at the net of the sale that took it "
                .. "(first in, first out: an estimate), less its part of the deposits lost; units used in Arcane "
                .. "Salvager crafts at that material's average sale.", ACTUAL_ONLY } },
        { "Calculated actual profit (AP)", 80, key = "Profit", kind = "calculated",
            formula = "the sum over the pieces sold in full of (ADV - PP)", help = { "Calculated actual profit (AP)",
            "ADV - PP, over the pieces sold in full: their actual value minus what they cost.", ACTUAL_ONLY } },
        { "Actual Return (AR %)", 50, key = "Return", kind = "calculated",
            formula = "AP / the PP of the pieces sold in full x 100",
            help = { "Actual Return (AR %)", "AP / PP: the actual "
            .. "profit as a share of what the pieces sold in full cost.", ACTUAL_ONLY } } },
    -- Sales > Gear: each gear, what its materials really sold for, traced from the sales (Ledger.GearSales).
    gearSales = { { "Gear", 220, kind = "raw" },
        W.ItemLevelColumn("The gear's item level, as it was when you disenchanted it."),
        { "Disenchanted", 70, kind = "raw", help = { "Disenchanted", "Pieces of this gear you bought and disenchanted in this "
            .. "period, with a known price. Grey: fewer than 20, too few to trust: one lucky shard moves the averages "
            .. "a lot." } },
        { "Sold share", 50, kind = "calculated",
            formula = "(units sold + units used in crafts) / all the units of the materials x 100, a greater essence "
                .. "as three lesser; units matched to sales first in, first out",
            help = { "Sold share", "The share of the materials' units that sold (or went into "
            .. "Arcane Salvager crafts), a greater essence counting as three lesser.", "Which sale took which unit: "
            .. "each material's sales take the units of your disenchants in their order, first in, first out. The "
            .. "game does not tell the units apart, so this is an estimate." } },
        { "Total units not sold", 50, key = "Units not sold", kind = "calculated",
            formula = "the units of these pieces' materials - the units sales or crafts took (first in, first out)",
            help = { "Total units not sold", "Materials of these pieces no sale took yet: in your "
            .. "bags, the bank, or on the auction house. They have no actual value yet: their pieces are left out of "
            .. "the ADV, AP and AR until they sell." } },
        { "Average purchase price (APP)", 70, kind = "average", formula = "the sum of the purchase prices / Disenchanted",
            help = { "Average purchase price (APP)",
            "What you paid for one piece, on average: each piece at its own price, not its band's share." } },
        { "Average actual disenchant value (ADV)", 70, kind = "average",
            formula = "the sum over every unit of the pieces sold in full of the net of the sale that took it (first "
                .. "in, first out) - its part of the deposits lost, / those pieces",
            help = { "Average actual disenchant value (ADV)",
            "What one piece's materials brought, on average: each unit at the net (after the cut) of the sale that "
                .. "took it, less its part of the deposits lost (that material's lost deposits per unit sold).",
            "Which sale took which unit is an estimate: each material's sales take the units of your disenchants in "
                .. "their order, first in, first out (the game does not tell the units apart).",
            "Units used in Arcane Salvager crafts count at that material's average sale: reinvested, not lost.",
            ACTUAL_ONLY } },
        { "Average actual profit (AP)", 70, kind = "average",
            formula = "the sum over the pieces sold in full of (ADV - PP) / those pieces",
            help = { "Average actual profit (AP)", "ADV - PP: what one piece "
            .. "really made, on average, over the pieces sold in full (their own price, not the APP of all). The best "
            .. "payers first.", ACTUAL_ONLY } },
        { "Actual Return (AR %)", 50, key = "Actual return (AR %)", kind = "calculated",
            formula = "AP x the pieces sold in full / what they cost x 100",
            help = { "Actual Return (AR %)", "AP / PP: the actual profit of the pieces sold in full as a share "
            .. "of the price paid for them.", ACTUAL_ONLY } } },
    -- Sales > Auctions (the user, 2026-12-01): your auctions, one row each, for sale first.
    auctions = { { "Auction", 170, kind = "raw", help = { "Auction", "What the auction sells. The auctions still for "
            .. "sale first, then the sold ones, then the ones that expired or were cancelled; in each the newest first." } },
        { "Units", 44, kind = "raw", help = { "Units", "The units of the auction, as posted (an auction read from the "
            .. "auction house that was not posted through Salvager: the units it has now)." } },
        { "Status", 110, kind = "raw", help = { "Status", "For sale: \"listed\", \"lowest\", \"only yours\" or "
            .. "\"undercut\" as of the last undercut check, with the units left when a part sold.",
            "\"sold\"; \"expired\" or \"cancelled\" (its deposit lost).",
            "\"ended\": no longer listed, and the addon saw neither its sale nor its end: sold, or expired while "
                .. "the addon did not look." } },
        { "Posted", 110, kind = "raw", help = ns.TimeHelp("Posted", "When you posted it through Salvager. \"-\": "
            .. "posted another way, its time is not known.") },
        { "Ends", 110, kind = "raw", help = ns.TimeHelp("Ends", "An auction still for sale: when it ends, as the "
            .. "auction house said the last time the addon read your auctions. Where the game gave no seconds: its "
            .. "band (\"2 h - 12 h\").") },
        { "Price each", 64, kind = "raw", help = { "Price each", "The price of one unit, before the auction house cut: "
            .. "the price it was posted at." } },
        { "Price total", 76, kind = "calculated", formula = "Price each x Units; on the totals the sum of its rows.",
            help = { "Price total", "Price each times the units, before the cut: what the buyers pay." } },
        { "Net you get", 76, kind = "calculated", formula = "A sold auction: the sum of the net of the sales booked "
                .. "from it. For sale: those, plus the units left x Price each x (1 - the auction house cut). On the totals "
                .. "the sum of its rows.",
            help = { "Net you get", "The money after the auction house cut: of a sold auction what its booked sales "
                .. "brought; of one for sale, also what the units left bring when they sell (grey, expected).",
                "\"-\": expired, cancelled, \"ended\", or sold with no sale booked: not known." } },
        { "Deposit", 70, kind = "raw", help = { "Deposit", "The deposit you paid at the post: it comes back with a "
            .. "sale, and the auction house keeps it when the auction expires or is cancelled (red, with its \"-\").",
            "\"not known\": posted another way." } },
        { "Cost total", 84, kind = "calculated",
            formula = "A sold auction: the sum of the cost booked on its sales. For sale: those, plus the units left x "
                .. "the material's average cost now (what its known-cost units cost you / those units). On the totals "
                .. "the sum of its rows.",
            help = { "Cost total", "What the units cost you: their share of what you paid for the gear they came "
                .. "from, as booked on the sales; the units still for sale at the material's average cost now.",
                "\"not known\": no unit of it has a recorded cost. \"-\": no net either." } },
        { "Calculated profit total", 84, kind = "calculated",
            formula = "The sum of the profit booked on its sales (their net of the units with a known cost - their "
                .. "cost), plus for the units left: their net - their cost; an auction that expired or was cancelled: - "
                .. "its deposit; on the totals the sum of its rows.",
            help = { "Calculated profit total", "What the auction made: the actual profit of its booked sales, and "
                .. "for an auction not sold yet what the units left are expected to make (grey).",
                "A unit with no known cost has no profit: its net is on the row's hover.",
                "\"-\": not known (no sale booked, or no cost known)." } } },
    -- Accuracy (SDD 147): every value is the average of one piece of gear of the row; the comparisons at their right.
    -- (The user, 2026-12-02: a band is a group of the gear seen in it, one row per gear; the Item level after the name,
    -- UI.md Tables 30; the loss risk under EL and AL; the total actual profit the last column.)
    accuracy = { { "Band", 150, kind = "raw", gear = true, help = { "Band", "Gear type, quality, item level band, then "
            .. "the gear you disenchanted in the band, one row per gear. Gear rolled up after "
            .. Ledger.DAY_DAYS .. " days keeps no name: one row \"older gear, not kept by name\".",
            "Click a heading or a band: it opens or closes (a band starts closed). The \"?\" after a band: the "
            .. "disenchant odds of that band. Click a gear: its Salvager Gear Breakdown." } },
        W.ItemLevelColumn("The gear's item level, as recorded with its disenchants. Empty on a band or a heading."),
        { "Disenchanted", 70, kind = "raw", help = { "Disenchanted", "Pieces of gear you bought and disenchanted in the "
            .. "row (with a recorded price). Grey: fewer than 20, too few to judge: one lucky shard moves the averages "
            .. "a lot.", "On a heading and the totals: the pieces of its section; every value there is the average of "
            .. "one piece of that section." } },
        { "Average purchase price (APP)", 70, kind = "average", formula = "the sum of the purchase prices / Disenchanted",
            help = { "Average purchase price (APP)", "What you paid for one piece, on average." } },
        { "Average expected disenchant value (EDV)", 120, sub = "low - avg - high", stack = true, kind = "average",
            formula = "the average: the sum of the pieces' EDV saved when bought / those pieces; low and high: the sums of "
                .. "the pessimistic and the optimistic EDV of the pieces with a saved range / those pieces",
            help = { "Average expected disenchant value (EDV)",
            "What one piece's materials were worth at the material prices when you bought it, after the auction house "
                .. "cut, the sell price ratio and the deposits lost (the Scan tab's value). The materials were not known "
                .. "then, so it is a range: pessimistic (9 in 10 disenchants give this or more), the average over many "
                .. "pieces, optimistic (1 in 10 gives this or more).",
            "The average is of the pieces of the row that had a value saved when you bought them (the value at the "
                .. "disenchant does not stand in; the row's hover says how many, \"-\" where none). Low and high are of "
                .. "the pieces that had a range saved "
                .. "when you bought them (since 0.4.0; gear with one possible outcome needs none: its value is its "
                .. "range); the row's hover says how many. Where none had one they show \"-\": no estimate stands in.",
            "Sorted by the average." } },
        { "Average actual disenchant value (ADV)", 70, key = "Average disenchant value (DV)", kind = "average",
            formula = "the sum over the pieces sold in full of (each unit at the net of the sale that took it, first in, "
                .. "first out - its part of the deposits lost) / those pieces",
            help = { "Average actual disenchant value (ADV)", "What one piece's materials really brought: each unit at "
            .. "the net (after the cut) of the sale that took it, less its part of the deposits lost. Which sale took "
            .. "which unit is an estimate: each material's sales take the units of your disenchants in their order, "
            .. "first in, first out.",
            "Only the pieces whose every unit sold count (sold in full); a unit not sold yet has no actual value, so "
                .. "its piece is left out until it sells. The row's hover says how many. \"-\": none sold in full.",
            "Units used in Arcane Salvager crafts count at that material's average sale: reinvested, not lost. Grey "
                .. "with * = fewer than 20 pieces sold in full, or less than half of the row's units sold." } },
        { "Average disenchant value deviation (EDV/ADV %)", 50, key = "EDV/DV %", kind = "average",
            formula = "(Average ADV - their Average EDV) / their Average EDV x 100, over the pieces sold in full with "
                .. "a saved EDV",
            help = { "Average disenchant value deviation (EDV/ADV %)",
            "(ADV - EDV) / EDV: the difference between the average actual disenchant value (ADV) and "
            .. "the average expected disenchant value (EDV) of the same pieces, the ones sold in full, in percent of "
            .. "their EDV. + = the materials sold for more than the value shown when you bought.", "Grey with * = fewer "
            .. "than 20 pieces sold in full, or less than half of the row's units sold: too few to judge." } },
        { "Average expected loss (EL)", 70, kind = "average", stack = true, lines = 2,
            formula = "EL = the sum over the pieces with a saved EDV of (each outcome's shortfall under the price x its "
                .. "chance) / those pieces. Risk = the sum over them of (the chances of its outcomes under its price) / "
                .. "those pieces x 100",
            help = { "Average expected loss (EL)", "What one piece was expected to lose when you "
            .. "bought it: every outcome of its disenchant that is worth less than its price, its shortfall (price "
            .. "minus value) times its chance, added up. Outcomes and chances: the band's disenchants as the forecast "
            .. "counts them now (with the Salvager where the piece had it), their values scaled to the piece's "
            .. "expected disenchant value (EDV) when bought. Averaged over the pieces with a value saved when bought "
            .. "(\"-\" where none had one).",
            "Second line, in parentheses: the average expected loss risk. The chance that one piece of the row would "
                .. "be worth less than its price, from the same outcomes (green under 30%, yellow from 30%, red from "
                .. "60%)." } },
        { "Average actual loss (AL)", 70, kind = "average", stack = true, lines = 2,
            formula = "AL = the sum over the pieces sold in full of max(0, price - ADV) / those pieces. Share = those "
                .. "with ADV under their price / those pieces x 100",
            help = { "Average actual loss (AL)", "What the pieces really lost: for each piece whose "
            .. "actual disenchant value (ADV) is under its price, the price minus the ADV; 0 for every other piece. Averaged "
            .. "over the pieces sold in full (as the ADV), so it compares with their expected loss.",
            "Second line, in parentheses: the actual loss share. How many of those pieces were worth less than "
                .. "their price (green under 30%, yellow from 30%, red from 60%).",
            "\"-\": no piece sold in full. A day rolled up after the days kept in full counts by its sums." } },
        { "Average loss deviation (EL/AL %)", 50, key = "EL/AL %", kind = "average",
            formula = "(AL - their EL) / their EL x 100, over the pieces sold in full with a saved EDV",
            help = { "Average loss deviation (EL/AL %)", "(AL - EL) / EL: "
            .. "the difference between the "
            .. "average actual loss (AL) and the average expected loss (EL) of the same pieces, the ones sold in full, in "
            .. "percent of their EL. + (red) = more lost than expected; - (green) = less.", "Grey with * = fewer than 20 "
            .. "pieces sold in full, or less than half of the row's units sold: too few to judge." } },
        { "Average expected return (ER %)", 50, kind = "average",
            formula = "the sum over the pieces with a saved EDV of EP / PP x 100 / those pieces with a price",
            help = { "Average expected return (ER %)", "EP / PP: the expected "
            .. "profit when you bought as a share of the purchase price, for each piece, averaged over the pieces with a "
            .. "value saved when bought.", "A piece bought for nothing has no return and is left out. A day rolled up "
            .. "after the days kept in full counts as its average piece." } },
        -- (Per piece, as the ER % and the deviation next to it, so ER + deviation = AR: the user, 2026-12-02. Until
        -- then it was (Average ADV - APP) / APP, which weighs each piece by its price.)
        { "Average actual return (AR %)", 50, key = "Actual return (AR %)", kind = "average",
            formula = "the sum over the pieces sold in full of AP / PP x 100 / those pieces with a price",
            help = { "Average actual return (AR %)", "AP / PP: the actual profit as a share of the purchase price, "
            .. "for each piece, averaged over the pieces sold in full (as the ADV). Where they all had a value saved "
            .. "when bought, their expected return + Average return deviation = this.",
            "A cheap piece counts as much as a costly one. All the pieces' profit over all they cost is another "
            .. "number: Actual Return in Purchases, Bands (the Total actual profit here over what the pieces cost).",
            "A piece bought for nothing has no return and is left out. Grey with * = fewer than 20 pieces sold in "
            .. "full, or less than half of the row's units sold." } },
        { "Average return deviation (ER/AR %)", 50, kind = "average",
            formula = "the sum over the pieces sold in full with a saved EDV of (AR - ER) / those pieces with a price",
            help = { "Average return deviation (ER/AR %)", "AR - ER: the "
            .. "actual return of each piece minus its expected return, in percentage points, averaged over the pieces "
            .. "sold in full that had a value saved when bought. + = the gear returned more than the Scan tab said when "
            .. "you bought it.",
            "Grey with * = fewer than 20 pieces sold in full, or less than half of the row's units sold." } },
        { "Average expected profit (EP)", 120, sub = "low - avg - high", stack = true, kind = "average",
            formula = "the average: the sum over the pieces with a saved EDV of (EDV - PP) / those pieces; low and "
                .. "high: the sums of (pessimistic or optimistic EDV - "
                .. "price) of the pieces with a saved range / those pieces",
            help = { "Average expected profit (EP)", "The average expected "
            .. "disenchant value minus the price, part by part: pessimistic, average, optimistic, as the Scan tab "
            .. "showed it when you bought. The average is of the pieces with a saved value, as the EDV.",
            "Low and high are of the pieces that had a range saved when you bought them, as in the EDV; \"-\" where "
            .. "none had one.", "Sorted by the average." } },
        { "Average actual profit (AP)", 70, kind = "average",
            formula = "the sum over the pieces sold in full of (ADV - PP) / those pieces",
            help = { "Average actual profit (AP)", "The actual disenchant value (ADV) minus the purchase price, "
            .. "averaged over the pieces sold in full (as the ADV): what one piece really made. Their price, not the "
            .. "APP of all the row's pieces.", "Grey with * = fewer than 20 pieces sold in full, or less than half of "
            .. "the row's units sold." } },
        { "Average profit deviation (EP/AP %)", 50, key = "EP/AP %", kind = "average",
            formula = "(Average AP - their Average EP) / |their Average EP| x 100, over the pieces sold in full with a "
                .. "saved EDV",
            help = { "Average profit deviation (EP/AP %)", "(AP - EP) / "
            .. "|EP|: the difference between the "
            .. "average actual profit (AP) and the average expected profit (EP, its average) of the same pieces, the "
            .. "ones sold in full, in percent of the EP's size. + = the gear "
            .. "made more than the Scan tab said when you bought it. - = no average expected profit to compare with.",
            "Grey with * = fewer than 20 pieces sold in full, or less than half of the row's units sold." } },
        { "Total actual profit (TAP)", 84, kind = "calculated",
            formula = "the sum over the pieces sold in full of (ADV - PP)",
            help = { "Total actual profit (TAP)", "What the pieces of the row sold in full really made together: "
            .. "what their materials sold for, minus what those pieces cost. The pieces not sold in full are left out "
            .. "(the row's hover says how many).", "A heading and the totals: the sum of their rows." } } },
}

Reports.COLUMNS = COLUMNS   -- (the specs read the titles)

-- The search of each view (UI.md Controls 6), remembered per view: its key is the view and its subtab
-- ("gear.bands"; the Sales tab's two keep their keys of before: "materials", "competition"). The Gold statement and
-- the sessions have none (a statement reads as a whole; a session is a time).
Reports.search = {}
local NO_SEARCH = { ["gold.statement"] = true, ["gold.sessions"] = true, odds = true, accuracy = true }

--- Is the Sales tab's Competition subtab on show?
local function onCompetition() return Reports.view == "materials" and Reports.salesTab == "competition" end
Reports.OnCompetition = onCompetition

--- The key of the view shown, for its search: "gold.changes", "gear.bands", "gear.history", "materials",
--- "competition"; nil where the view has no search.
function Reports.SearchKey()
    local key = Reports.view
    if key == "gold" then key = "gold." .. Reports.goldTab end
    if key == "gear" then key = "gear." .. Reports.gearTab end
    if onCompetition() then key = "competition" end
    if key == "materials" and Reports.salesTab == "gear" then key = "sales.gear" end
    if key == "materials" and Reports.salesTab == "auctions" then key = "sales.auctions" end
    if NO_SEARCH[key] then return nil end
    return key
end

--- The text searched in the view shown ("" = none).
function Reports.SearchText()
    local key = Reports.SearchKey()
    return key and Reports.search[key] or ""
end

local function matches(name) return W.Matches(name, Reports.SearchText()) end

-- The Min disenchants filter (SDD 171): the rows of `list` with at least that many disenchants (`countOf(row)`, the
-- raw count the row shows); how many went is kept under the view's key for its control. `total(row)` / `heading(row,
-- label)`: a totals row or a group heading says on its hover that it sums only the rows shown.
local MinDe = ns.MinDe
local function atLeast(view, list, countOf)
    local kept, hidden = MinDe.Keep(list, ns.MinDisenchants(), countOf)
    MinDe.SetHidden(view, hidden)
    return kept, hidden
end
local function shownOnly(row, label, view)
    local had = row.tip
    row = MinDe.NoteRow(row, label, ns.MinDisenchants(), MinDe.Hidden(view))
    -- (A row's own lines stay in the help that takes the place of its hover.)
    if row.tip and not had and row.hover then table.insert(row.tip, 2, row.hover) end
    return row
end
local function totalLabel(label) return MinDe.TotalLabel(ns.MinDisenchants(), label) end

-- The views the filter narrows, and the count each filters on (its control's help).
local MINDE_COUNT = {
    ["reports.gear.bands"] = "the band row's Disenchanted, in the Period and the filters of this view.",
    ["reports.gear.history"] = "the gear row's Disenchanted, in the Period and the filters of this view.",
    ["reports.accuracy"] = "the band row's Disenchanted, in the Period (with or without the Salvager as its box says).",
    ["reports.sales.gear"] = "the gear row's Disenchanted, in the Period and the filters of this view.",
    ["reports.sales.materials"] = "your disenchants in the Period that gave the material (the table has no column of it).",
}
--- The key of the view on show for the Min disenchants filter; nil where the view has none (Gold, Competition, Odds:
--- the Odds view has its own control).
function Reports.MinDeView()
    local key
    if Reports.view == "gear" then key = "reports.gear." .. (Reports.gearTab == "history" and "history" or "bands") end
    if Reports.view == "accuracy" then key = "reports.accuracy" end
    if Reports.view == "materials" then
        key = Reports.salesTab == "gear" and "reports.sales.gear" or (Reports.salesTab == "materials"
            and "reports.sales.materials" or nil)
    end
    return MINDE_COUNT[key] and key or nil
end
local function minDeCount() return MINDE_COUNT[Reports.MinDeView() or ""] or "" end

--- Does a disenchant pass the filters? (Gear type, quality, item level band, with or without the Salvager.)
function Reports.Keep(r)
    local x = Reports.filter
    if not x.classes[r.classID] or not x.qualities[r.quality] then return false end
    if x.salvager == "with" and not r.salvager then return false end
    if x.salvager == "without" and r.salvager then return false end
    local ilvl = r.ilvl or r.band or 0
    for _, b in ipairs(ns.LevelBands()) do
        if ilvl <= b.up then
            if x.bandsOff[b.up] then return false end
            break
        end
    end
    -- The search: the gear's name.
    return matches(r.link or (r.itemID and ns.GetItemInfo(r.itemID)) or "")
end

------------------------------------------------------------------ rows

-- Group by (the user, 2026-12-01: "materials and gear subtabs should have the option to group by date or item";
-- "Make the gear subtab groupable by item or date"): the Sales tab's Gear and Materials and the Purchases tab's Gear
-- group by item (the table as it was: a row per gear or material) or by date (a heading per year, month and day,
-- newest first, each with its sums; under a day a row per gear or material with that day's numbers). The key of a
-- view is its search key; the choice is kept per view with the window.
local GROUPED = { materials = "reports.materials.date", ["sales.gear"] = "reports.gearSales.date",
    ["gear.history"] = "reports.items.date" }
--- The key of the view on show where it can be grouped by item or date, else nil.
function Reports.GroupKey()
    local key = Reports.view == "gear" and ("gear." .. Reports.gearTab)
        or (Reports.view == "materials" and ({ gear = "sales.gear", materials = "materials" })[Reports.salesTab]) or nil
    return key and GROUPED[key] and key or nil
end
--- "item" or "date": how view `key` (default: the one on show) groups.
function Reports.Group(key)
    key = key or Reports.GroupKey()
    local g = ns.db.windows.reports and ns.db.windows.reports.group
    return (key and type(g) == "table" and g[key] == "date") and "date" or "item"
end
function Reports.SetGroup(v)
    local key = Reports.GroupKey()
    if not key then return end
    ns.db.windows.reports = ns.db.windows.reports or {}
    local w = ns.db.windows.reports
    w.group = type(w.group) == "table" and w.group or {}
    w.group[key] = (v == "date") and "date" or nil
    Reports.Refresh()
end
--- The day of a time, as the date headings name it (the Times option's clock).
local function dayOf(t) return ns.Util.FormatDate(t or 0) end

local DATE_PART = { 4, 7, 10 }   -- the year, the month, the day of "YYYY-MM-DD"
--- Adds `entries` (each with `day`, "YYYY-MM-DD") to `rows` under a heading per year, month and day, newest first,
--- as the Ledger's tables grouped by date (UI.md Tables 27): each level one step right of its parent, its label only
--- its own part of the date, the full date on its hover. `headRow(list, label)`: the heading's row, with the sums of
--- its entries; `entryRow(e)`: an entry's row. The years and months start open, the days closed (their sums);
--- remembered in ns.GroupState(stateId). The entries keep their order under their day.
local function dateRows(rows, entries, stateId, headRow, entryRow)
    local state, changed = ns.GroupState(stateId), function() Reports.Refresh() end
    local groups, order = {}, {}
    for _, e in ipairs(entries) do
        local parent
        for level = 1, 3 do
            local key = e.day:sub(1, DATE_PART[level])
            local g = groups[key]
            if not g then
                g = { key = key, level = level, kids = {}, all = {}, own = {} }
                groups[key] = g
                local into = parent and parent.kids or order
                into[#into + 1] = g
            end
            g.all[#g.all + 1] = e
            parent = g
        end
        parent.own[#parent.own + 1] = e
    end
    local function newest(a, b) return a.key > b.key end
    local function emit(g)
        local h = headRow(g.all, GOLD .. ns.Util.DateHeading(g.key, g.level) .. "|r")
        h.group, h.indent, h.depth = true, (g.level - 1) * INDENT, g.level > 1 and g.level - 1 or nil
        h.tip = { g.key, "Click to open or close. Days in " .. ns.TimesName() .. "." }
        rows[#rows + 1] = h
        if ns.HeadingToggle(h, state, "d" .. g.key, changed, g.level == 3) then
            table.sort(g.kids, newest)
            for _, kid in ipairs(g.kids) do emit(kid) end
            for _, e in ipairs(g.own) do
                local r = entryRow(e)
                r.indent, r.depth = 3 * INDENT, 3
                rows[#rows + 1] = r
            end
        end
    end
    table.sort(order, newest)
    for _, g in ipairs(order) do emit(g) end
end

-- Amounts. flow: + or - and the coins, no color. real: the same in green (gain) or red (loss), for real gold.
-- est: values at today's prices, green or red like gold (UI.md Tables 7).
local function flow(c)
    c = math.floor((c or 0) + 0.5)
    return (c > 0 and "+" or "") .. ns.MoneyColumn(c, "column")
end
local function real(c)
    c = math.floor((c or 0) + 0.5)
    return (c > 0 and GREEN or c < 0 and RED or "") .. flow(c) .. ((c ~= 0) and "|r" or "")
end
local function est(c) return real(c) end   -- a value at today's prices: green or red like gold (UI.md Tables 7)

-- A statement's lines (UI.md Statements): a section is a heading row with its total in it (bold, the section's
-- sum, the user 2026-11-29: "totals in the title rows, not a separate row"), its lines one step in under it; the
-- heading opens and closes (UI.md Tables 15, `ns.GroupState(<statement>)`), a closed one keeps its total.
-- Every amount has its sign: + came in, - went out.
local SUB = INDENT + 14   -- the lines under a heading: past its arrow, one step in
local function line(label, amount, tip, extra)
    local r = { cells = { label, amount }, tip = tip, indent = SUB }
    for k, v in pairs(extra or {}) do r[k] = v end
    return r
end
local GAP_ROW = { cells = { "", "" } }

--- Adds a section to `rows`: its heading (`label`, its total `amount` or nil, `tip`), then its `lines` while it is
--- open. `state`: the statement's closed headings (ns.GroupState), `key` the heading's.
local function section(rows, state, key, label, amount, tip, lines)
    local h = { cells = { GOLD .. label .. "|r", amount or "" }, tip = tip, group = true, bold = amount ~= nil }
    rows[#rows + 1] = h
    if ns.HeadingToggle(h, state, key, function() Reports.Refresh() end) then
        for _, l in ipairs(lines) do rows[#rows + 1] = l end
    end
    return h
end

--- The sessions of this character in a period longer than a session (from .. to, nil = all, now), newest first.
local function sessionsIn(from, to)
    local out = {}
    for _, s in ipairs(ns.Statement.Sessions(sessions(), ns.Gold.Char(true))) do
        if (s.stop or time()) >= (from or 0) and s.start <= (to or time()) then out[#out + 1] = s end
    end
    return out
end

--- For whom and for which time a report is: "<character>, <period name>: <from> to <to> (<length>), times in <clock>".
function Reports.SpanText(from, name, to)
    local span = from and (when(from) .. " to " .. (to and when(to) or "now") .. " ("
        .. Reports.Length((to or time()) - from + ((to and ns.Util.DaySpan(Reports.range)) and 1 or 0))   -- (a whole day)
        .. "), times in " .. ns.TimesName()) or "every record kept"
    return ns.Gold.Char(true) .. ", " .. name .. ": " .. span .. "."
end

--- The Sessions subtab (SDD 152): one row per session of the period, newest first, with its trading profit and its
--- Total (how much richer it made you), under a heading per year, month and day of its start, each with the sums of
--- its sessions (UI.md Tables 27; always on, as Gold > All); the totals first (UI.md Tables 13). A click on a session
--- shows its statement.
function Reports.SessionRows()
    local from, _, to = Reports.From()
    local list = sessionsIn(from, to)
    if #list == 0 then
        return { note("No session recorded in this time: a session runs from login to logout.") }
    end
    local entries, trading, total = {}, 0, 0
    for _, s in ipairs(list) do
        local sum = ns.Gold.SessionSums(s)
        trading, total = trading + sum.trading, total + sum.total
        entries[#entries + 1] = { s = s, sum = sum, day = dayOf(s.start) }
    end
    local rows = { { rule = "under", bold = true, pinned = true, cells = { "Total", real(trading), real(total) },
        tip = { "Total", string.format("The %d sessions of this period.", #list) } } }
    dateRows(rows, entries, "reports.sessions.date", function(of, label)
        local t, x = 0, 0
        for _, e in ipairs(of) do t, x = t + e.sum.trading, x + e.sum.total end
        return { cells = { label, real(t), real(x) } }
    end, function(e)
        local s, sum = e.s, e.sum
        local open = not s.stop
        local name = Reports.SessionName(s)
        -- (Under its day: the time of day and the length; the full name on hover.)
        local short = ns.Clock(s.start) .. ", " .. Reports.Length((s.stop or time()) - s.start)
        return { cells = { short .. (open and (GREY .. " (now)|r") or ""), real(sum.trading), real(sum.total) },
            sort = { s.start, sum.trading, sum.total }, showsView = true,
            tip = { name, "Net trading profit: " .. real(sum.trading), "Total: " .. real(sum.total),
                "Click: show its statement." },
            onClick = function()
                Reports.range = "s:" .. s.start
                Reports.goldTab = "statement"
                Reports.Save()
                Reports.Refresh()
            end }
    end)
    return rows
end

--- The Statement: one table that reads top to bottom, for the period picked. Each section's total is in its
--- heading: the sum of the lines under it.
function Reports.StatementRows()
    local from, name, to = Reports.From()
    local st = ns.Gold.Statement(from or 0, to)
    local state = ns.GroupState("reports.statement")
    local rows, lines = {}
    -- (No title rows, the user 2026-11-29: for whom and for which time is on the first heading's hover.)
    -- What the trading made.
    section(rows, state, "trading", "Net trading profit", real(st.trading), { "Net trading profit", "What your sales "
        .. "brought, minus what the things sold cost you: the sales, minus the cost of what you sold, minus the "
        .. "deposits lost, minus the cancel fees.", Reports.SpanText(from, name, to) }, {
        line("Total sales of units with a known cost, after the cut", flow(st.sales), {
            "Total sales of units with a known cost, after the cut",
            string.format("What your materials with a known cost sold for in this time, after the auction house cut: "
                .. "%d sales, each counted when it showed as sold (or when its mail was taken, if the addon did not see "
                .. "it sold).", st.salesN),
            "A unit sold with no known cost has no profit: its net is in the Total below, on its own line." }),
        line("Total cost of what you sold", flow(-st.cost), { "Total cost of what you sold", "What the sold units cost "
            .. "you: their part of what you paid for the gear they came from (shared per band by value). Units with no "
            .. "recorded cost count at no cost." }),
        line("Total deposits lost (expired or cancelled)", flow(-st.depositsLost), { "Total deposits lost",
            "The deposits of your auctions that ran out or that you cancelled: the auction house keeps them." }),
        line("Total cancel fees", flow(st.cancel), { "Total cancel fees", "What cancelling auctions cost on top of "
            .. "the deposit, from the record of your gold." }) })
    -- What the records explain of the change of gold and mail (a part of the check below; with no gold recorded in
    -- this time, nothing to explain).
    local c = st.check
    -- (When this time starts before the first record of your gold, the check starts at that record: values audit 12.)
    local SINCE = c.since and ("From " .. when(c.since) .. ", when your gold was first recorded: before it there is no "
        .. "gold to check against.") or nil
    if c.g0 then
        rows[#rows + 1] = GAP_ROW
        local parts = {
            { c.since and ("Total sales, after the cut, since " .. when(c.since)) or "Total sales, after the cut", c.sales,
                "Every sale in this time (also those made while you were away): its money went into your gold or your "
                    .. "mail." },
            { "Total deposits given back with sales", c.back, "The deposit the auction house gave back in the mail of a sale." },
            { "Total gear bought", c.buy, "What you paid for gear, from the record of your gold." },
            { "Total deposits paid", c.deposit, "Deposits paid when you posted, from the record of your gold." },
            { "Total cancel fees", c.cancel, "What cancelling auctions cost, from the record of your gold." },
            { "Total other auction house", c.auction, "Changes of gold at the auction house that the addon did not make (an "
                .. "other addon's purchase, for example)." },
            { "Total other sources", c.other, "The Total other sources section below." },
        }
        lines = {}
        for i, x in ipairs(parts) do
            if x[2] ~= 0 or i == 1 or i == 3 or i == 7 then
                lines[#lines + 1] = line(x[1], flow(x[2]), { x[1], x[3], SINCE })
            end
        end
        section(rows, state, "explained", c.since and ("Summary total since " .. when(c.since)) or "Summary total",
            flow(c.explained), { "Summary total", "Each change of gold and mail that has its record: sales, purchases, "
                .. "deposits, fees and other sources. The sum of the lines under it.", SINCE }, lines)
    end
    -- Other sources: gold not from trading.
    rows[#rows + 1] = GAP_ROW
    lines = {}
    for _, o in ipairs(st.other) do
        lines[#lines + 1] = line(o.name .. ", total", flow(o.amount), { o.name .. ", total",
            string.format("The sum of %d changes of your gold.", o.n) })
    end
    if #st.other == 0 then lines[1] = line(GREY .. "None in this time|r", "") end
    section(rows, state, "other", "Total other sources", real(st.otherSum), { "Total other sources", "Gold that came or went for "
        .. "other reasons than trading, by kind, from the record of every change of your gold: the sum of the lines "
        .. "under it. Not in the Total." }, lines)
    -- The Total: the trading profit carried down, with what is not this time's trading.
    rows[#rows + 1] = GAP_ROW
    lines = { line("Net trading profit, from above", flow(st.trading), { "Net trading profit", "The total of the "
        .. "Net trading profit section above." }) }
    if st.away.n > 0 then
        lines[#lines + 1] = line("Net from sales while you were away, less their cost", flow(st.away.profit), {
            "Net from sales while you were away", string.format("%d sales made before this session started and found "
                .. "now (their mail, or your auctions): total %s after the cut, minus their total cost %s. Not counted "
                .. "as this session's trading.", st.away.n, ns.Money(st.away.net, "calculated"),
                ns.Money(st.away.cost, "calculated")),
            st.away.netUntracked > 0 and string.format("Less their net of units with no known cost, %s: on its own "
                .. "line.", ns.Money(st.away.netUntracked, "calculated")) or nil })
    end
    if st.noCost.units > 0 then
        lines[#lines + 1] = line("Net of units sold with no known cost", flow(st.noCost.net), {
            "Net of units sold with no known cost", string.format("%d units sold in this time had no recorded cost "
                .. "(not bought through the addon, or more than its records hold): their total net after the cut. "
                .. "Without a cost they have no profit, so they are not in the Net trading profit; their gold is "
                .. "yours, so it is in the Total.", st.noCost.units) })
    end
    local sk = st.stock
    if sk then
        local tip = { "Estimated change in your stock's value", "Your unsold materials and the gear you have not "
            .. "disenchanted yet: what they are worth minus what they cost, at the end, minus the same at the start.",
            string.format("At the end: estimated worth %s, total cost %s. At the start: estimated worth %s, total "
                .. "cost %s.", ns.Money(sk.v1, "estimate"), ns.Money(sk.c1, "calculated"), ns.Money(sk.v0, "estimate"),
                ns.Money(sk.c0, "calculated")),
            "Materials at their price now times their sell price ratio, after the cut, less the deposits lost per unit "
                .. "sold (an essence at the better of its two forms, so converting one changes nothing); gear at its "
                .. "expected disenchant value (when bought, over many pieces). Grey: it rests on prices, not on "
                    .. "gold you have." }
        local label = "Estimated change in your stock's value, at today's prices"
        if not sk.known then
            label = "Estimated change in your stock's value since " .. when(sk.since) .. ", at today's prices"
            tip[#tip + 1] = "The stock's value at the start of this time is not known: it is counted from " .. when(sk.since)
                .. ", the first record of it."
        end
        tip[#tip + 1] = "The Vision Dust and Lesser Nether Essence your Arcane Salvager crafts used count at what they "
            .. "cost: reinvested, not lost. Crafts older than the newest " .. ns.Crafted.MAX .. " kept are not known: "
            .. "for them the stock's value drops by their materials' worth over their cost."
        -- (Where the cost stands in for a value not known, the label says so: never a stand-in without a word.)
        if (sk.atCost or 0) > 0 then
            label = label .. string.format(" (%d at cost: no price)", sk.atCost)
            tip[#tip + 1] = string.format("At cost: %d of the materials and pieces of gear in your stock have no price "
                .. "or expected value now; they count at what they cost (no gain, no loss).", sk.atCost)
        end
        lines[#lines + 1] = line(label, est(sk.change), tip)
        local r = st.reinvest
        if r then
            local text = string.format("Reinvested in %d Arcane Salvager craft%s: estimated worth %s%s, total cost %s",
                r.n, r.n == 1 and "" or "s", ns.Money(r.value, "estimate"),
                (r.atCost or 0) > 0 and string.format(" (%d at cost)", r.atCost) or "", ns.Money(r.cost, "calculated"))
            lines[#lines + 1] = line(GREY .. text .. "|r", "", { "Reinvested in Arcane Salvager crafts",
                "The materials your crafts used in this time: what they were worth at each craft (as the stock counts "
                    .. "them) and what they cost. They left your stock at their cost, so the change above does not drop "
                    .. "for them. Not added to the Total." })
        end
    else
        lines[#lines + 1] = line("Estimated change in your stock's value: not known yet", GREY .. "-|r", {
            "Estimated change in your stock's value", "Not known yet: the addon records what your stock is worth at each login "
                .. "and logout." })
    end
    section(rows, state, "richer", "Total", real(st.total), { "Total", "How much richer your trading made you: "
        .. "Net trading profit" .. (st.away.n > 0 and ", plus Net from sales while you were away" or "")
        .. (st.noCost.units > 0 and ", plus the net of units sold with no known cost" or "")
        .. ", plus the change in your stock's value. Other sources are not in it." }, lines)
    -- The check against the gold: what the gold and the mail did, against what the records explain, and the gap.
    rows[#rows + 1] = GAP_ROW
    if not c.g0 then
        section(rows, state, "check", "Check against your gold", nil, { "Check against your gold", "Your gold and the "
            .. "money in your mail must change by what the records explain." },
            { line(GREY .. "No gold recorded in this time|r", "") })
    else
        local live = to == nil
        local MAIL = "Money from sales that waits in your mail (sold, not collected yet)."
        lines = {}
        for _, x in ipairs({
            { live and "Gold now" or "Gold at the end", c.g1, "Your gold at the end of this time." },
            { live and "Total money in the mail now" or "Total money in the mail at the end", c.m1, MAIL },
            { c.since and ("Less gold at its first record, " .. when(c.since)) or "Less gold at the start", -c.g0,
                c.since and "Your gold when it was first recorded, taken off." or "Your gold when this time started, taken off." },
            { c.since and ("Less total money in the mail at " .. when(c.since)) or "Less total money in the mail at the start",
                -c.m0, MAIL .. (c.since and " When your gold was first recorded, taken off." or " At the start of this time, taken off.") },
        }) do
            lines[#lines + 1] = line(x[1], flow(x[2]), { x[1], x[3] })
        end
        section(rows, state, "check", "Check against your gold: net change in gold and mail", real(c.change), {
            "Check against your gold", "Your gold and the money in your mail must change by what the records explain. "
                .. "This total: gold and mail at the end, minus gold and mail at the start.", SINCE }, lines)
        rows[#rows + 1] = GAP_ROW
        lines = {
            line("Net change in gold and mail, from above", flow(c.change), { "Net change in gold and mail",
                "The total of the check against your gold." }),
            line("Less the Summary total", flow(-c.explained), { "Summary total",
                "The Summary total, near the top, taken off." }) }
        if c.ok then
            section(rows, state, "missing", "Not explained (difference): none", GREY .. flow(c.missing) .. "|r", {
                "Not explained (difference)", "Net change in gold and mail, minus the Summary total. Near 0 (1s 00c "
                    .. "or less): every change of your gold has its record.", SINCE }, lines)
        else
            section(rows, state, "missing", WARN .. "Not explained (difference): a record is missing|r",
                WARN .. flow(c.missing) .. " !|r", { "Not explained (difference)", string.format("Net change in gold and "
                    .. "mail, minus the Summary total, is %s: a record is probably missing. A sale or a purchase the "
                    .. "addon did not see (another addon, another character), or money taken from the mail that was "
                    .. "not booked.", flow(c.missing)), SINCE }, lines)
        end
    end
    -- The books' check (SDD 125): over every record, whatever the time picked.
    local b = ns.Ledger.Books(ns.db.ledger)
    rows[#rows + 1] = GAP_ROW
    lines = {
        line("Total paid for the gear disenchanted", flow(b.paid), { "Total paid for the gear disenchanted",
            "What every disenchant with a known cost was paid, the rolled-up ones too." }),
        line("Total materials bought", flow(b.bought), { "Total materials bought",
            "What the materials you bought at the auction house cost: they went into your stock at that cost." }),
        line("Net carried in from outside the records", flow(b.other), { "Net carried in from outside the records",
            "The cost of units with a known cost that no disenchant record explains: opening stock (/salv stock), stock "
                .. "kept when the history was cleared, from before the records; less the cost of units gone with no "
                .. "record." }),
        line("Less the total cost of your sales", flow(-b.sold), { "Total cost of your sales",
            "The cost booked on every sale, the rolled-up ones too." }),
        line("Less the total cost of your crafts' materials", flow(-(b.crafted or 0)), { "Total cost of your crafts' materials",
            "What the Vision Dust and Lesser Nether Essence your Arcane Salvager crafts used up cost: they left your "
                .. "stock at that cost." }),
        line("Less the total cost of your stock", flow(-b.stock), { "Total cost of your stock", "What your unsold materials cost." }) }
    local BOOKS = "What you paid for the gear you disenchanted, plus the cost carried in from outside the records, is "
        .. "what your sales cost plus what your stock costs, to the copper. Over every record, whatever the time picked."
    if b.off == 0 then
        section(rows, state, "books", "Books check difference, every record: in balance", GREY .. flow(0) .. "|r", {
            "Books check difference",
            BOOKS, "In balance: every copper paid is in a sale or in the stock." }, lines)
    else
        section(rows, state, "books", WARN .. "Books check difference, every record: off|r", WARN .. flow(b.off) .. " !|r", {
            "Books check difference", BOOKS, "Off: a cost no record explains: the Log says when it was seen first (\"books: off "
                .. "by\")." }, lines)
    end
    -- (The sessions of the period are the Sessions subtab's, SDD 152.)
    return rows
end

--- Every change of gold in the time picked, newest first, under a heading per year, month and day (each with the
--- sum of its changes, opening and closing: UI.md Tables 15).
function Reports.ChangeRows()
    local from, _, to = Reports.From()
    local s = ns.Journal.Summary(ns.db.money, ns.Gold.Char(true), from or 0, to or time())
    local state = ns.GroupState("reports.goldLog")
    local changed = function() Reports.Refresh() end
    -- The changes shown, newest first, in their year, month and day (each a list in that order).
    local years, last = {}, {}
    for i = #s.entries, 1, -1 do
        local e = s.entries[i]
        if e.k ~= "start" and matches(e.r) then
            local d = ns.Util.FormatDate(e.t)
            local y, m = d:sub(1, 4), d:sub(1, 7)
            if last.y ~= y then last.y, last.m = y, nil years[#years + 1] = { key = y, sum = 0, n = 0, kids = {} } end
            local year = years[#years]
            if last.m ~= m then last.m, last.d = m, nil year.kids[#year.kids + 1] = { key = m, sum = 0, n = 0, kids = {} } end
            local month = year.kids[#year.kids]
            if last.d ~= d then last.d = d month.kids[#month.kids + 1] = { key = d, sum = 0, n = 0, kids = {} } end
            local day = month.kids[#month.kids]
            day.kids[#day.kids + 1] = e
            for _, g in ipairs({ year, month, day }) do g.sum, g.n = g.sum + (e.d or 0), g.n + 1 end
        end
    end
    local log = {}
    local function head(g, level)
        local h = { group = true, bold = true, indent = (level - 1) * INDENT, depth = level > 1 and level - 1 or nil,
            cells = { GOLD .. ns.Util.DateHeading(g.key, level) .. "|r", "",
            real(g.sum), GREY .. g.n .. (g.n == 1 and " change" or " changes") .. "|r", "" },
            tip = { g.key, string.format("%d changes of your gold, net total %s.", g.n, ns.Money(g.sum, "calculated")) } }
        log[#log + 1] = h
        return ns.HeadingToggle(h, state, g.key, changed)
    end
    for _, year in ipairs(years) do
        if head(year, 1) then
            for _, month in ipairs(year.kids) do
                if head(month, 2) then
                    for _, day in ipairs(month.kids) do
                        if head(day, 3) then
                            for _, e in ipairs(day.kids) do
                                log[#log + 1] = { indent = 3 * INDENT, depth = 3, cells = { e.r or GREY .. "-|r", ns.Clock(e.t),
                                    real(e.d), ns.Journal.KIND_NAME[e.k] or e.k, ns.MoneyColumn(e.b, "column") },
                                    link = e.r and e.r:match("|Hitem:[^|]+|h") and e.r }
                            end
                        end
                    end
                end
            end
        end
    end
    if #log == 0 and Reports.SearchText() ~= "" then log[1] = note(W.NoMatch(Reports.SearchText())) end
    if #log == 0 then log[1] = note("No change of gold in this time: every change of your gold is recorded.") end
    return log
end

-- (The actual values, SDD NEXT: of the `an` pieces sold in full, against what those cost; "-" where none.)
local function profitCells(x, name)
    local few, an = Reports.ActualFew(x), x.an or 0
    local profit = an > 0 and (math.floor(x.sold + 0.5) - x.apaid) or nil
    return { name, count(x.n), tostring(x.salvager), money(x.paid), money(x.value),
        actualMoney(an > 0 and x.sold or nil, few), actualSigned(profit, few), actualPct(profit or 0, an > 0 and x.apaid,
        few), actualSigned(profit and profit / an, few) }
end
local function profitRow(x, name)
    return { cells = profitCells(x, name), hover = x.n > 0 and Reports.SoldNote(x) or nil }
end

--- By gear type (a heading with its totals), by quality under it (with its totals), and by item level band
--- under each quality (the range only).
function Reports.ProfitRows()
    local from, _, to = Reports.From()
    local p = Ledger.Profits(ns.db.ledger, from, Reports.Keep, to)
    if p.total.n == 0 then
        MinDe.SetHidden("reports.gear.bands", 0)
        if Reports.SearchText() ~= "" then return { note(W.NoMatch(Reports.SearchText())) } end
        return { note("No disenchant of gear with a known price in this time and these filters. Buy from the "
            .. "main window's Scan tab, then disenchant.") }
    end
    local rows = {}
    local bands = {}
    for _, g in ipairs(p.groups) do for _, b in ipairs(g.bands) do bands[#bands + 1] = b end end
    bands = atLeast("reports.gear.bands", bands, function(b) return b.n end)
    if #bands == 0 then return { note(MinDe.Empty("band", ns.MinDisenchants())) } end
    local function sum(of)
        local t = { n = 0, paid = 0, value = 0, sold = 0, salvager = 0, units = 0, soldUnits = 0, an = 0, apaid = 0 }
        for _, b in ipairs(of) do for k in pairs(t) do t[k] = t[k] + b[k] end end
        return t
    end
    -- The totals row is the first one, under the titles, with a line under it (UI.md Tables 13): the bands shown.
    local total = ns.MinDisenchants() > 0 and sum(bands) or p.total
    local first = profitRow(total, totalLabel())
    first.rule, first.bold, first.pinned = "under", true, true
    rows[1] = shownOnly(first, "Total", "reports.gear.bands")
    for _, r in ipairs(ns.GroupedRows(bands, function(b) return profitRow(b, "") end,
        function(of, label)
            local h = profitRow(sum(of), label)
            h.group = true
            return shownOnly(h, label, "reports.gear.bands")
        end, INDENT,
        { collapsed = ns.GroupState("reports.bands"), changed = function() Reports.Refresh() end })) do
        rows[#rows + 1] = r
    end
    return rows
end

--- Each material: what it gave in this time, and what is left now.
--- Units of a material in the bags and the bank, and on the auction house (not sold yet).
local function heldAndListed(id)
    local ok, n = pcall(ns.GetItemCount, id, true)
    local listed = 0
    for _, r in ipairs(ns.db.listings and ns.db.listings.rows or {}) do
        if r.itemID == id and not r.sold then listed = listed + (r.qty or 0) end
    end
    return ok and tonumber(n) or 0, listed
end
Reports.HeldAndListed = heldAndListed

-- Audit finding 7 (SDD 5): a unit sold with no known cost has no profit. Net you got, Cost total, Deposits lost
-- total and Actual profit total of a material's sales: Net is of the units with a known cost, so Net - Cost - Deposits
-- = Profit; with no such unit sold, "-" (the profit too, unless deposits were lost).
local function salesCells(m)
    local known = (m.sold or 0) - (m.untracked or 0)
    local none = m.sold > 0 and known <= 0
    return { none and (GREY .. "-|r") or money(m.net - (m.netUntracked or 0)), none and (GREY .. "-|r") or money(m.cost),
        m.depositsLost > 0 and signed(-m.depositsLost) or "-",
        (none and m.depositsLost <= 0) and (GREY .. "-|r") or signed(m.profit) }
end
-- The units sold with no known cost, for the hover: their net is in no column.
local function noCostLine(m)
    if (m.untracked or 0) <= 0 then return nil end
    return string.format("%d unit%s sold with no known cost: net %s, not in Net you got and in no profit.", m.untracked,
        m.untracked == 1 and "" or "s", ns.Money(m.netUntracked or 0, "calculated"))
end

function Reports.MaterialRows()
    local from, _, to = Reports.From()
    local p = Ledger.Profits(ns.db.ledger, from, nil, to)
    local seen, list = {}, {}
    for _, m in ipairs(p.mats) do
        seen[m.id] = true
        if matches(ns.MaterialName(m.id)) then list[#list + 1] = m end
    end
    for _, mat in ipairs(ns.Data.MATERIALS) do
        local held, listed = heldAndListed(mat.id)
        if not seen[mat.id] and held + listed > 0 and matches(ns.MaterialName(mat.id)) then
            list[#list + 1] = { id = mat.id, got = 0, sold = 0, net = 0, cost = 0, profit = 0, untracked = 0,
                netUntracked = 0, depositsLost = 0 }
        end
    end
    if #list == 0 then MinDe.SetHidden("reports.sales.materials", 0) end
    if #list == 0 and Reports.SearchText() ~= "" then return { note(W.NoMatch(Reports.SearchText())) } end
    if #list == 0 then return { note("No material got, sold, held or listed in this time.") } end
    -- (Min disenchants: the disenchants of this time that gave the material; the table has no column of it.)
    local gave = Ledger.Counts(ns.db.ledger, from, to).mats
    list = atLeast("reports.sales.materials", list, function(m) return gave[m.id] or 0 end)
    if #list == 0 then return { note(MinDe.Empty("material", ns.MinDisenchants())) } end
    ns.Data.SortMaterials(list, function(m) return m.id end)   -- (the materials' order, as every material list)
    local rows = { false }   -- (the totals first, filled in below)
    local crafted = ns.Crafted.UnitsUsed(ns.db.ledger, from, to)   -- (SDD 157: on the material's hover, no column)
    local total = { got = 0, sold = 0, net = 0, cost = 0, profit = 0, untracked = 0, netUntracked = 0, depositsLost = 0,
        held = 0, listed = 0, value = 0 }
    local priced, unpriced = 0, 0   -- (the materials held or listed, with and without a price: the total's hover)
    for _, m in ipairs(list) do
        local held, listed = heldAndListed(m.id)
        -- (No price: no Expected value, a grey "-", never 0c; the total leaves it out and says so.)
        local unit = ns.StockUnitValue(m.id)
        local value = unit and math.floor(unit * (held + listed)) or (held + listed == 0 and 0) or nil
        if held + listed > 0 then
            if value then priced = priced + 1 else unpriced = unpriced + 1 end
        end
        for k, v in pairs({ got = m.got, sold = m.sold, net = m.net, cost = m.cost, profit = m.profit,
            untracked = m.untracked, netUntracked = m.netUntracked, depositsLost = m.depositsLost, held = held,
            listed = listed, value = value or 0 }) do total[k] = total[k] + v end
        local lines = {}
        if (crafted[m.id] or 0) > 0 then
            lines[#lines + 1] = string.format("%d used in Arcane Salvager crafts%s: reinvested, not lost.", crafted[m.id],
                from and " in this time" or "")
        end
        lines[#lines + 1] = noCostLine(m)
        local c = salesCells(m)
        rows[#rows + 1] = { itemID = m.id, cells = { ns.MaterialName(m.id) or tostring(m.id), tostring(m.got),
            tostring(m.sold), c[1], c[2], c[3], c[4], tostring(held), tostring(listed),
            value and money(value) or (GREY .. "-|r") },
            hover = #lines > 0 and table.concat(lines, "\n") or nil }
    end
    -- The totals row is the first one, under the titles, with a line under it (UI.md Tables 13).
    local tc = salesCells(total)
    -- (The total's hover: the units with no known cost (values audit 7), and the materials with no price, left out.)
    local totalTip = { "Total" }
    totalTip[#totalTip + 1] = noCostLine(total)
    if unpriced > 0 then
        totalTip[#totalTip + 1] = string.format("Expected value: %d of %d materials you hold or list have a price; "
            .. "the others are left out.", priced, priced + unpriced)
    end
    rows[1] = shownOnly({ rule = "under", bold = true, pinned = true, cells = { totalLabel(), tostring(total.got),
        tostring(total.sold), tc[1], tc[2], tc[3], tc[4], tostring(total.held), tostring(total.listed), money(total.value) },
        tip = #totalTip > 1 and totalTip or nil }, "Total", "reports.sales.materials")
    if Reports.Group("materials") ~= "date" then return rows end
    -- By date: the same totals; under them each day's materials, got at the day of their disenchant, sold at the day
    -- of the sale. Held, Listed and Expected value are of now, so only the totals have them. Only the materials the
    -- table by item shows (the search, Min disenchants over the whole period).
    local days, shown = {}, {}
    for _, m in ipairs(list) do shown[m.id] = true end
    for _, m in ipairs(Ledger.Profits(ns.db.ledger, from, nil, to, dayOf).mats) do
        if shown[m.id] then days[#days + 1] = m end
    end
    ns.Data.SortMaterials(days, function(m) return m.id end)
    local function cells(name, m)
        local c = salesCells(m)
        return { name, tostring(m.got), tostring(m.sold), c[1], c[2], c[3], c[4], "", "", "" }
    end
    rows = { rows[1] }
    dateRows(rows, days, GROUPED.materials, function(of, label)
        local t = { got = 0, sold = 0, net = 0, cost = 0, profit = 0, untracked = 0, netUntracked = 0, depositsLost = 0 }
        for _, m in ipairs(of) do for k in pairs(t) do t[k] = t[k] + m[k] end end
        return { cells = cells(label, t) }
    end, function(m)
        return { itemID = m.id, cells = cells(ns.MaterialName(m.id) or tostring(m.id), m), hover = noCostLine(m) }
    end)
    if #rows == 1 then rows[2] = note("Nothing got or sold in this time: only what you hold or have listed now.") end
    return rows
end

--- Each piece of gear, the best first (the Gear view's History).
function Reports.ItemRows()
    local from, _, to = Reports.From()
    local byDate = Reports.Group("gear.history") == "date"
    local p = Ledger.Profits(ns.db.ledger, from, Reports.Keep, to)
    if #p.items == 0 then MinDe.SetHidden("reports.gear.history", 0) end
    if #p.items == 0 and Reports.SearchText() ~= "" then return { note(W.NoMatch(Reports.SearchText())) } end
    if #p.items == 0 then return { note("No disenchant of gear with a known price in this time and these filters.") } end
    local items = atLeast("reports.gear.history", p.items, function(it) return it.n end)
    if #items == 0 then return { note(MinDe.Empty("gear", ns.MinDisenchants())) } end
    -- The totals row first, under the titles (UI.md Tables 13): every piece shown, "each" its average. The actual
    -- values are of the pieces sold in full (SDD NEXT): their ADV each, and their profit against what they cost.
    local SUMS = { "n", "paid", "sold", "an", "apaid", "units", "soldUnits" }
    local function sumOf(of)
        local t = {}
        for _, k in ipairs(SUMS) do t[k] = 0 end
        for _, it in ipairs(of) do for _, k in ipairs(SUMS) do t[k] = t[k] + it[k] end end
        return t
    end
    local function cells(name, ilvlText, x)
        local few, an = Reports.ActualFew(x), x.an
        local profit = an > 0 and (math.floor(x.sold + 0.5) - x.apaid) or nil
        return { name, ilvlText, count(x.n), money(x.paid / x.n), actualMoney(an > 0 and x.sold / an or nil, few),
            actualSigned(profit, few), actualPct(profit or 0, an > 0 and x.apaid, few) }
    end
    local t = sumOf(items)
    local rows = { shownOnly({ rule = "under", bold = true, pinned = true, cells = cells(totalLabel(), "", t),
        hover = Reports.SoldNote(t) }, "Total", "reports.gear.history") }
    local function row(it)
        -- The item level: the disenchant's record, else the link's, else the one the Scan learned (as the Ledger's).
        local ilvl = it.ilvl or (it.link and ns.ItemLevelOf(it.link)) or (it.itemID and ns.db.ilvl[it.itemID])
        return { itemID = it.itemID, link = it.link, cells = cells(it.link or tostring(it.itemID),
            ilvl and tostring(ilvl) or (GREY .. "-|r"), it), hover = Reports.SoldNote(it) }
    end
    if byDate then
        -- By date (the day of the disenchant, as the Period counts): each heading the sums of its pieces. Only the
        -- gear the table by item shows (Min disenchants counts a gear's disenchants over the whole period).
        local days, shown = {}, {}
        for _, it in ipairs(items) do shown[it.itemID or 0] = true end
        for _, it in ipairs(Ledger.Profits(ns.db.ledger, from, Reports.Keep, to, dayOf).items) do
            if shown[it.itemID or 0] then days[#days + 1] = it end
        end
        dateRows(rows, days, GROUPED["gear.history"], function(of, label)
            local h = sumOf(of)
            return { cells = cells(label, "", h), hover = Reports.SoldNote(h) }
        end, row)
        return rows
    end
    for _, it in ipairs(items) do rows[#rows + 1] = row(it) end
    return rows
end

--- Sales > Gear: each gear, what its materials really brought (Ledger.GearSales), under gear type and quality
--- headings (each with the sums of its section), the best average actual profit first; the totals first. The
--- Purchases filters (gear type, quality, bands, Salvager) and the search apply (Reports.Keep).
-- (The actual values, SDD NEXT: of the `an` pieces sold in full, their ADV against their own price; "-" where none.)
local function gearSalesRow(x, name, ilvl)
    local n, an = x.n, x.an or 0
    local app = x.paid / n
    local adv = an > 0 and x.adv / an or nil
    local ap = adv and adv - x.apaid / an
    local share = x.units > 0 and (x.sold + x.used) / x.units or 0
    local few = Reports.ActualFew({ an = an, units = x.units, soldUnits = x.sold + x.used })
    local left = math.floor((x.leftQty or 0) + 0.5)
    return { cells = { name, ilvl and tostring(ilvl) or "", count(n), math.floor(share * 100 + 0.5) .. "%",
        tostring(left), money(math.floor(app + 0.5)), actualMoney(adv, few), actualSigned(ap, few),
        actualPct(ap and ap * an or 0, an > 0 and x.apaid, few) },
        sort = { [2] = ilvl, [4] = share, [5] = left, [6] = app, [7] = adv, [8] = ap,
            [9] = an > 0 and x.apaid > 0 and ap * an / x.apaid or nil },
        hover = Reports.SoldNote({ n = n, an = an, units = x.units, soldUnits = x.sold + x.used }) }
end

function Reports.GearSalesRows()
    local from, _, to = Reports.From()
    local byDate = Reports.Group("sales.gear") == "date"
    local list = Ledger.GearSales(ns.db.ledger, from, to, Reports.Keep)
    if #list == 0 then MinDe.SetHidden("reports.sales.gear", 0) end
    if #list == 0 and Reports.SearchText() ~= "" then return { note(W.NoMatch(Reports.SearchText())) } end
    if #list == 0 then
        return { note("No disenchant of gear with a known price in this time and these filters. Buy from the main "
            .. "window's Scan tab, disenchant, then sell the materials.") }
    end
    list = atLeast("reports.sales.gear", list, function(x) return x.n end)
    if #list == 0 then return { note(MinDe.Empty("gear", ns.MinDisenchants())) } end
    local FIELDS = { "n", "paid", "units", "sold", "used", "leftQty", "an", "apaid", "adv" }
    local function sum(of)
        local t = {}
        for _, k in ipairs(FIELDS) do t[k] = 0 end
        for _, x in ipairs(of) do for _, k in ipairs(FIELDS) do t[k] = t[k] + (x[k] or 0) end end
        return t
    end
    -- (The best average actual profit first; the gear with none yet last.)
    local function ap(x) return x.an > 0 and (x.adv - x.apaid) / x.an or -math.huge end
    local state, changed = ns.GroupState("reports.gearSales"), function() Reports.Refresh() end
    local total = shownOnly(gearSalesRow(sum(list), totalLabel()), "Total", "reports.sales.gear")
    total.rule, total.bold, total.pinned = "under", true, true
    local rows, sec = { total }, 0
    if byDate then
        -- By date (the day of the disenchant, as the Period counts): the best average actual profit first in a day.
        -- Only the gear the table by item shows (Min disenchants counts a gear's disenchants over the whole period).
        local days, shown = {}, {}
        for _, x in ipairs(list) do shown[x.itemID or 0] = true end
        for _, x in ipairs(Ledger.GearSales(ns.db.ledger, from, to, Reports.Keep, dayOf)) do
            if shown[x.itemID or 0] then days[#days + 1] = x end
        end
        table.sort(days, function(a, b) return ap(a) > ap(b) end)
        dateRows(rows, days, GROUPED["sales.gear"], function(of, label) return gearSalesRow(sum(of), label) end,
            function(x)
                local ilvl = x.ilvl or (x.link and ns.ItemLevelOf(x.link)) or (x.itemID and ns.db.ilvl[x.itemID])
                local r = gearSalesRow(x, x.link or tostring(x.itemID), ilvl)
                r.itemID, r.link = x.itemID, x.link
                return r
            end)
        return rows
    end
    for _, classID in ipairs({ ns.Data.CLASS_ARMOR, ns.Data.CLASS_WEAPON }) do
        local ofType = {}
        for _, x in ipairs(list) do if x.classID == classID then ofType[#ofType + 1] = x end end
        if #ofType > 0 then
            sec = sec + 1
            local h = shownOnly(gearSalesRow(sum(ofType), GOLD .. ns.CLASS_LABEL[classID] .. "|r"),
                ns.CLASS_LABEL[classID], "reports.sales.gear")
            h.group, h.head, h.section = true, true, sec
            rows[#rows + 1] = h
            if ns.HeadingToggle(h, state, tostring(classID), changed) then
                for _, quality in ipairs({ 2, 3, 4 }) do
                    local of = {}
                    for _, x in ipairs(ofType) do if x.quality == quality then of[#of + 1] = x end end
                    if #of > 0 then
                        sec = sec + 1
                        local qh = shownOnly(gearSalesRow(sum(of), ns.QualityText(quality)),
                            ns.QualityText(quality), "reports.sales.gear")
                        qh.group, qh.head, qh.section, qh.indent = true, true, sec, INDENT
                        rows[#rows + 1] = qh
                        if ns.HeadingToggle(qh, state, classID .. ":" .. quality, changed) then
                            table.sort(of, function(a, b) return ap(a) > ap(b) end)
                            for _, x in ipairs(of) do
                                local ilvl = x.ilvl or (x.link and ns.ItemLevelOf(x.link)) or (x.itemID and ns.db.ilvl[x.itemID])
                                local r = gearSalesRow(x, x.link or tostring(x.itemID), ilvl)
                                r.itemID, r.link, r.indent, r.section = x.itemID, x.link, 2 * INDENT, sec
                                rows[#rows + 1] = r
                            end
                        end
                    end
                end
            end
        end
    end
    return rows
end

------------------------------------------------------------------ auctions

-- The game's time-left bands of an auction where it gives no seconds (as the Ledger names them).
local BAND_TEXT = { [0] = "under 30 min", [1] = "30 min - 2 h", [2] = "2 h - 12 h", [3] = "over 12 h" }

--- Sales > Auctions (the user, 2026-12-01: "should list our auctions and their relevant info"): one row per auction
--- of yours. The posts made through Salvager in the period (SalvagerDB.posted, kept 30 days), each with what became
--- of it: still for sale (as your auctions were last read), sold (its listing shows as sold, or sales of that post
--- were booked), expired or cancelled (its deposit lost), else "ended". While the period runs to now, also every
--- auction still for sale posted before the period, and the listed ones posted another way (no post time, no
--- deposit). For sale first (UI.md Tables 4), then sold, then lost; the newest first; the totals first. The money of
--- an auction not sold yet is expected: grey (UI.md Words 2). Net, cost and profit of a sold one are those booked on
--- its sales; with none booked, and for one ended, expired or cancelled: "-" (profit: the deposit lost).
function Reports.AuctionRows()
    local from, _, to = Reports.From(Reports.auctionsRange)
    local l = ns.db.listings or {}
    local open, soldNow = {}, {}
    for _, r in ipairs(l.rows or {}) do
        if r.sold then soldNow[r.auctionID] = (soldNow[r.auctionID] or 0) + (r.qty or 0)
        elseif not open[r.auctionID] then open[r.auctionID] = r end
    end
    -- The booked sales of each post (a sale keeps its post's time): units, net, and the cost and profit of the units
    -- with a known cost (a unit with no known cost has no profit, SDD 5).
    local booked = {}
    for _, s in ipairs(ns.db.ledger.sales or {}) do
        if s.postedAt and not s.lost and (s.count or 0) > 0 then
            local key = s.id .. ":" .. s.postedAt
            local b = booked[key] or { n = 0, net = 0, cost = 0, profit = 0, tracked = 0, netUntracked = 0 }
            booked[key] = b
            b.n, b.net, b.cost, b.profit = b.n + s.count, b.net + (s.net or 0), b.cost + (s.cost or 0), b.profit + (s.profit or 0)
            b.tracked = b.tracked + s.count - (s.untracked or 0)
            b.netUntracked = b.netUntracked + (s.netUntracked or 0)
        end
    end
    local function grey(t) return GREY .. tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r" end
    local function forSale(r, units)
        local under, lowest = ns.Listings.Undercut(r), ns.Listings.Lowest(r)
        local left = (units and r.qty < units) and (", " .. r.qty .. " left") or ""
        if under then return RED .. "undercut" .. left .. "|r" end
        if lowest == false then return GREEN .. "only yours" .. left .. "|r" end
        if lowest then return GREEN .. "lowest" .. left .. "|r" end
        return "listed" .. left
    end
    local function ends(r)
        if r.left and l.t then return when(l.t + r.left), l.t + r.left end
        return GREY .. (BAND_TEXT[r.band] or "no time given") .. "|r", nil
    end
    local list, seen = {}, {}
    local total = { n = 0, units = 0, gross = 0, net = 0, deposit = 0, cost = 0, profit = 0, nNet = 0, nCost = 0,
        nProfit = 0 }
    local NONE = GREY .. "-|r"
    -- One auction: rank 1 for sale, 2 sold, 3 lost. `x.sold`: its booked sales; `x.left`: its units still for sale.
    -- Net, cost and profit: the booked sales (actual) plus the units still for sale (expected, at the average cost
    -- now); nil where neither is there (an auction "ended", expired or cancelled, or sold with no sale booked).
    local function add(x)
        local name = (x.link and x.link:match("%[(.-)%]")) or ns.MaterialName(x.itemID)
        if not matches(name) then return end
        local gross = x.qty * x.each
        local lost, pending, b = x.rank == 3, x.rank == 1, x.sold
        local net, cost, profit
        local function plus(a, v) return v and ((a or 0) + v) or a end
        local tips = {}
        if b then
            net = b.net
            if b.tracked > 0 then cost, profit = b.cost, b.profit end
            tips[#tips + 1] = string.format("Sold: %d of %d units booked, net %s, cost %s, actual profit %s.", b.n, x.qty,
                ns.Money(b.net, "calculated"), b.tracked > 0 and ns.Money(b.cost, "calculated") or "not known",
                b.tracked > 0 and ns.Money(b.profit, "calculated") or "not known")
            if b.tracked < b.n then
                tips[#tips + 1] = string.format("%d units with no known cost: net %s, in no profit.", b.n - b.tracked,
                    ns.Money(b.netUntracked, "calculated"))
            end
        end
        if pending and (x.left or 0) > 0 then
            local expNet = math.floor(x.left * x.each * (1 - ns.Cut()) + 0.5)
            local avg = Ledger.AvgCost(ns.db.ledger, x.itemID)
            local expCost = avg and math.floor(avg * x.left + 0.5) or nil
            net, cost = plus(net, expNet), plus(cost, expCost)
            if expCost then profit = plus(profit, expNet - expCost) end
            tips[#tips + 1] = string.format("Not sold yet: %d units, expected net %s, cost %s at the average cost now. "
                .. "Its money values (grey) are expected.", x.left, ns.Money(expNet, "estimate"),
                expCost and ns.Money(expCost, "calculated") or "not known")
        end
        if lost and x.deposit then profit = plus(profit, -x.deposit) end
        if x.rank == 2 and not b then
            tips[#tips + 1] = x.hover or "Sold, but no sale of it is booked: its net, cost and profit are not known."
        elseif x.hover then tips[#tips + 1] = x.hover end
        local function shown(text) return pending and grey(text) or text end
        total.n, total.units, total.gross = total.n + 1, total.units + x.qty, total.gross + gross
        total.deposit = total.deposit + (x.deposit or 0)
        if net then total.net, total.nNet = total.net + net, total.nNet + 1 end
        if cost then total.cost, total.nCost = total.cost + cost, total.nCost + 1 end
        if profit then total.profit, total.nProfit = total.profit + profit, total.nProfit + 1 end
        -- No cost: "not known" where the auction has units to cost, else (nothing sold or for sale) "-".
        local costText = cost and shown(money(cost)) or ((net and (GREY .. "not known|r")) or NONE)
        list[#list + 1] = { rank = x.rank, t = x.t or 0, row = { itemID = x.itemID, link = x.link,
            hover = #tips > 0 and table.concat(tips, "\n") or nil,
            sort = { [2] = x.qty, [4] = x.t, [5] = x.endsAt, [9] = x.deposit },
            cells = { name, tostring(x.qty), x.status, x.t and when(x.t) or NONE, x.ends or NONE,
                money(x.each), shown(money(gross)), net and shown(money(net)) or NONE,
                x.deposit and (lost and lostCol(x.deposit) or money(x.deposit)) or (GREY .. "not known|r"),
                costText, profit and shown(signed(profit)) or NONE } } }
    end
    for _, p in ipairs(ns.db.posted or {}) do
        local r = open[p.auctionID]
        seen[p.auctionID] = true
        local t = p.t or 0
        if (t >= (from or 0) and (not to or t <= to)) or (r and not to) then
            local x = { itemID = p.itemID, link = r and r.link, qty = p.qty or 0, each = p.each or 0, t = p.t,
                deposit = p.deposit, sold = booked[p.itemID .. ":" .. t] }
            if p.lost then
                x.rank, x.status = 3, GREY .. (p.lost == "cancelled" and "cancelled" or "expired") .. "|r"
            elseif r then
                x.rank, x.status, x.left = 1, forSale(r, x.qty), r.qty or 0
                x.ends, x.endsAt = ends(r)
            elseif (soldNow[p.auctionID] or 0) > 0 or x.sold then
                x.rank, x.status = 2, "sold"
            else
                x.rank, x.status = 2, GREY .. "ended|r"
                x.hover = "No longer listed, and the addon saw neither its sale nor its end: sold, or expired while "
                    .. "the addon did not look."
            end
            add(x)
        end
    end
    -- The auctions the auction house lists that were not posted through Salvager: only as they are now.
    if not to then
        for _, r in ipairs(l.rows or {}) do
            if not seen[r.auctionID] then
                local x = { itemID = r.itemID, link = r.link, qty = r.qty or 0, each = r.each or 0 }
                if r.sold then x.rank, x.status = 2, "sold"
                else
                    x.rank, x.status, x.left = 1, forSale(r), r.qty or 0
                    x.ends, x.endsAt = ends(r)
                end
                add(x)
            end
        end
    end
    if #list == 0 and Reports.SearchText() ~= "" then return { note(W.NoMatch(Reports.SearchText())) } end
    if #list == 0 then
        return { note("No auction of yours in this time. An auction posted through Salvager shows here from its post; "
            .. "one posted another way while it is listed, once the addon has read your auctions at the auction house.") }
    end
    for i, x in ipairs(list) do x.index = i end
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.t ~= b.t then return a.t > b.t end
        return a.index < b.index
    end)
    local function of(n) return string.format("%d of %d auctions", n, total.n) end
    local rows = { { rule = "under", bold = true, pinned = true,
        cells = { "Total" .. GREY .. "  " .. total.n .. (total.n == 1 and " auction" or " auctions") .. "|r",
            tostring(total.units), "", "", "", "", money(total.gross),
            total.nNet > 0 and money(total.net) or NONE, money(total.deposit),
            total.nCost > 0 and money(total.cost) or NONE, total.nProfit > 0 and signed(total.profit) or NONE },
        tip = { "Total", "Each column is the sum of the rows that have a value in it (\"-\" and \"not known\" left out).",
            "Net you get: " .. of(total.nNet) .. ": the sales booked of the sold ones (actual) and the units still for "
                .. "sale (expected).",
            "Cost total: " .. of(total.nCost) .. ", the same units where their cost is known.",
            "Calculated profit total: " .. of(total.nProfit) .. ": the units with a known cost, less the deposits of "
                .. "the auctions that expired or were cancelled." } } }
    for _, x in ipairs(list) do rows[#rows + 1] = x.row end
    return rows
end

------------------------------------------------------------------ accuracy (SDD 147)

--- The difference of an actual value from the value expected, in percent of the expected one's size: "+12%" green
--- where it is good (`upGood`: more is good; else less is good), red where bad, plain "0%"; grey with "*" where `few`;
--- grey "-" with nothing expected.
local function diffPct(actual, expected, upGood, few)
    if not expected or math.abs(expected) < 0.5 then return GREY .. "-|r" end
    local p = math.floor((actual - expected) / math.abs(expected) * 100 + 0.5)
    local text = (p > 0 and "+" or "") .. p .. "%"
    if few then return GREY .. text .. "*|r" end
    if p == 0 then return "|cffffffff0%|r" end
    return ((p > 0) == upGood and GREEN or RED) .. text .. "|r"
end
Reports.DiffPct = diffPct   -- (the specs read it)

-- A range of values (no sign: a value, not a gain), "low - avg - high", in full as the Gear list's range. A part
-- not known (nil: no piece of the row had a range saved) is a grey "-" on its line (ns.StackText, SDD NEXT).
local function valueRange(lo, avg, hi)
    local function v(c) return c and ("|cffffffff" .. ns.Money(c, "column") .. "|r") or nil end
    return ns.StackText(v(lo), v(avg), v(hi))
end

--- The expected loss of one piece (SDD 147d): the band's outcomes as the forecast counts them now (ns.Outcomes, with
--- the Salvager where the piece had it), their values scaled so their average is the piece's average value when
--- bought; then each outcome worth less than the price: its shortfall times its chance. Cached per band and Salvager.
--- Its second value: the expected loss risk of the piece, the chances of those outcomes added up (the user,
--- 2026-12-02: the percentage of the estimated loss risk under EL).
local function lossFunction()
    local spreads = {}
    return function(r, paid, ev)
        if not (ev and ev > 0) then return paid, paid > 0 and 1 or 0 end
        local key = tostring(r.quality) .. ":" .. tostring(r.classID) .. ":" .. tostring(r.band) .. ":"
            .. tostring(r.salvager and true or false)
        local sp = spreads[key]
        if sp == nil then
            local o = ns.Outcomes(r.quality, r.classID, r.band, r.salvager and true or false)
            sp = o and ns.Spread(o) or false
            spreads[key] = sp
        end
        if not (sp and sp.average and sp.average > 0) then return math.max(0, paid - ev), paid > ev and 1 or 0 end
        local scale, lose, risk = ev / sp.average, 0, 0
        for _, x in ipairs(sp.list) do
            local short = paid - x.value * scale
            if short > 0 then lose, risk = lose + x.chance * short, risk + x.chance end
        end
        return lose, risk
    end
end

--- Does a disenchant (or a rolled-up day of them) count in the Accuracy view? The period (by its time, a day by its
--- pieces' average time) and the Salvager check box.
local function accuracyKeep()
    local from, _, to = Reports.From()
    local salvager = Reports.filter.accSalvager ~= false
    return function(r)
        if not salvager and r.salvager then return false end
        local t = (r.k and r.n and r.n > 0) and (r.ts / r.n) or (r.t or 0)
        return t >= (from or 0) and (not to or t <= to)
    end
end

--- A difference of returns (a share, 0.05 = 5 percentage points) as "+5%": green over 0, red under, plain "0%";
--- grey with "*" where `few`; grey "-" without one.
local function points(share, few)
    if not share then return GREY .. "-|r" end
    local p = math.floor(share * 100 + 0.5)
    local text = (p > 0 and "+" or "") .. p .. "%"
    if few then return GREY .. text .. "*|r" end
    if p == 0 then return "|cffffffff0%|r" end
    return (p > 0 and GREEN or RED) .. text .. "|r"
end
Reports.Points = points   -- (the specs read it)

--- A loss risk (0 to 1) as the line under a loss, "(NN%)", in the loss-risk colours (ns.LoseText).
local function riskLine(share)
    local text = ns.LoseText(share or 0)
    return text:sub(1, 10) .. "(" .. ns.LosePercent(share or 0) .. "%)|r"
end
Reports.RiskLine = riskLine   -- (the specs read it)

--- Does a row show a low and a high (SDD NEXT)? When every piece of it has a range, or some had one saved; the
--- pieces of one possible outcome alone do not speak for the others.
function Reports.HasRange(b)
    local ranged = b.rangeN or 0
    return ranged > 0 and (ranged == (b.en or b.n) or ranged > (b.rangeOne or 0))
end

--- What a row's hover says about its ranges (SDD NEXT): how many of its `n` pieces had a range saved when bought
--- (`ranged` have one in all, `one` of them by their one possible outcome); `own`: the average value of those pieces
--- (copper), said where the row's low and high are theirs and not of all its pieces.
function Reports.RangeNote(ranged, one, n, own, valued)
    valued = valued or n
    local saved = ranged - one
    local text = string.format("Low and high of the expected value and profit: %d of %d %s had a saved range", saved, n,
        n == 1 and "piece" or "pieces")
    if one > 0 then
        text = text .. string.format("; %d more %s", one, one == 1 and "has one possible outcome, so its value is "
            .. "its range" or "have one possible outcome, so their value is their range")
    end
    if ranged == valued then return text .. "." end
    if saved == 0 then
        return text .. ". No range for the row: low and high show \"-\" (a range is saved with a purchase since 0.4.0; "
            .. "no estimate stands in)."
    end
    return text .. string.format(". Low and high are the average of those %d, whose own average value is %s; the "
        .. "average in the middle is of %s.", ranged, ns.Money(math.floor((own or 0) + 0.5), "average"),
        valued == n and ("all " .. n) or ("the " .. valued .. " with a saved value"))
end

--- What a row's hover says of its expected values (SDD NEXT), where not all its `n` pieces had a value saved when
--- bought (`en` had); nil where all had one.
function Reports.SavedNote(en, n)
    if en >= n then return nil end
    local text = string.format("Expected values (EDV, EL, ER, EP and the deviations): %d of %d %s had a saved value "
        .. "when bought; the others are left out (the value at the disenchant does not stand in).", en, n,
        n == 1 and "piece" or "pieces")
    if en == 0 then text = text .. " None had one: \"-\"." end
    return text
end

-- The cells of one row: every value the average of one piece (SDD 147b), and its sort values. `ilvl`: the gear's
-- item level (a gear's row), nil on a band or a heading.
local function accuracyRow(b, name, ilvl)
    local n = b.n
    local paid = n > 0 and b.paid / n or 0
    -- The expected values (SDD NEXT): of the `en` pieces with a value saved when bought, against what those cost; nil
    -- (a grey "-") where none had one: the value at the disenchant does not stand in.
    local en = b.en or 0
    local function eavg(x) return en > 0 and x / en or nil end
    local ev, epaid, el, risk = eavg(b.promised), eavg(b.epaid), eavg(b.el), eavg(b.risk or 0)
    -- The actual values (SDD NEXT): of the `an` pieces whose every unit sold or went into a craft; nil where none;
    -- grey with "*" where too few. The deviations compare the `aen` pieces that have both, with their own values.
    local an, arn, aen = b.an or 0, b.arn or 0, b.aen or 0
    local few = Reports.ActualFew(b)
    local dv, apaid, al = an > 0 and b.adv / an or nil, an > 0 and b.apaid / an or nil, an > 0 and b.loss / an or nil
    local ap = dv and dv - apaid
    local function both(x) return aen > 0 and x / aen or nil end
    local bdv, bev, bpaid, bel, bal = both(b.aeadv), both(b.aev), both(b.aepaid), both(b.ael), both(b.aeloss)
    local soldNote = n > 0 and Reports.SoldNote(b) or nil
    local savedNote = n > 0 and Reports.SavedNote(en, n) or nil
    -- The range (SDD NEXT): its low and high are the averages of the pieces that have a range (`rangeN` of them:
    -- saved when bought, or one possible outcome), their profit against what those pieces cost. No piece had one
    -- saved (Reports.HasRange): no value, a dash on its line. The average is of the pieces with a saved value.
    local rangeN = b.rangeN or 0
    local lo, hi, loEP, hiEP
    if Reports.HasRange(b) then
        lo, hi = b.lo / rangeN, b.hi / rangeN
        loEP, hiEP = math.floor(lo - b.rangePaid / rangeN + 0.5), math.floor(hi - b.rangePaid / rangeN + 0.5)
    end
    local rangeNote = n > 0 and Reports.RangeNote(rangeN, b.rangeOne or 0, n, rangeN > 0 and (b.rangeEv or 0) / rangeN
        or nil, en) or nil
    -- (Each line its own colour: a white one around both kept the risk white in the sim, 0.4.72.)
    local function lossLines(c, share)
        return "|cffffffff" .. money(math.floor(c + 0.5)) .. "|r\n" .. riskLine(share)
    end
    -- (EL and AL keep their two lines: a dash on each where no piece has the value, so the row keeps its height.)
    local elText = el and lossLines(el, risk) or (DASH .. "\n" .. DASH)
    local alText = DASH .. "\n" .. DASH
    if al then
        alText = few and (actualMoney(al, true) .. "\n" .. GREY .. "(" .. math.floor(b.losers / an * 100 + 0.5) .. "%)*|r")
            or lossLines(al, b.losers / an)
    end
    local lost = an > 0 and string.format("%d of the %d pieces with an actual value lost: their actual disenchant value "
        .. "(ADV) was under their price. Average actual loss (AL) is what they lost, spread over all %d.", b.losers, an,
        an) or nil
    local edvText = ev and valueRange(lo, ev, hi) or ns.StackText(nil, DASH, nil)
    local tip
    if n > 0 then
        tip = { "Actual values" }
        for _, text in ipairs({ soldNote, lost or false, savedNote or false, rangeNote }) do
            if text then tip[#tip + 1] = text end
        end
    end
    return { cells = { name, ilvl and tostring(ilvl) or "", count(n), money(math.floor(paid + 0.5)), edvText,
        actualMoney(dv, few), bdv and diffPct(bdv, bev, true, few) or DASH,
        elText, alText, bal and diffPct(bal, bel, false, few) or DASH,
        pct(b.rn > 0 and b.er or 0, b.rn), actualPct(arn > 0 and b.aar or 0, arn, few),
        points((b.aern or 0) > 0 and b.rd / b.aern or nil, few),
        ns.RangeText(loEP, ev and math.floor(ev - epaid + 0.5), hiEP, nil, true),
        actualSigned(ap, few), bdv and diffPct(bdv - bpaid, bev - bpaid, true, few) or DASH,
        actualSigned(dv and (b.adv - b.apaid), few) },
        sort = { [2] = ilvl, [5] = ev, [6] = dv, [8] = el, [9] = al, [11] = b.rn > 0 and b.er / b.rn or nil,
            [12] = arn > 0 and b.aar / arn or nil, [13] = (b.aern or 0) > 0 and b.rd / b.aern or nil,
            [14] = ev and ev - epaid, [15] = ap, [17] = dv and (b.adv - b.apaid) },
        tip = tip, rangeNote = rangeNote, soldNote = soldNote, savedNote = savedNote }
end

--- The Accuracy view (SDD 147): its totals first (UI.md Tables 13), then gear type, quality and item level band
--- (ns.GroupedRows), each heading with the averages of its section, opening and closing. A band opens and closes
--- too, closed at first, over one row per gear seen in it (the user, 2026-12-02: "Start collapsed by default, when
--- expanded they show the item breakdowns of that band, without repeating the item, just one row per item"); its
--- "?" opens its odds (ns.Odds.OpenBand). Each level one step right of its parent ("Expanded items should always be
--- indented from their parent header": gear type, quality, band, gear; `depth`).
function Reports.AccuracyRows()
    local acc = Ledger.Accuracy(ns.db.ledger, accuracyKeep(), { lossOf = lossFunction() })
    if acc.total.n == 0 then
        MinDe.SetHidden("reports.accuracy", 0)
        return { note("Nothing to compare in this period: it needs gear you bought and then disenchanted"
            .. (Reports.filter.accSalvager == false and ", without the Arcane Salvager." or ".")) }
    end
    local FIELDS = { "n", "paid", "promised", "lo", "hi", "units", "soldUnits", "el", "loss", "losers", "rn",
        "er", "rd", "risk", "rangeN", "rangeOne", "rangePaid", "rangeEv", "an", "apaid", "aev", "adv", "ael", "arn", "aer",
        "en", "epaid", "aen", "aepaid", "aeadv", "aeloss", "aern", "aar" }
    local function sum(of)
        local t = {}
        for _, k in ipairs(FIELDS) do t[k] = 0 end
        for _, b in ipairs(of) do for _, k in ipairs(FIELDS) do t[k] = t[k] + (b[k] or 0) end end
        return t
    end
    local bands = atLeast("reports.accuracy", acc.bands, function(b) return b.n end)
    if #bands == 0 then return { note(MinDe.Empty("band", ns.MinDisenchants())) } end
    local total = shownOnly(accuracyRow(ns.MinDisenchants() > 0 and sum(bands) or acc.total, totalLabel("All bands")),
        "All bands", "reports.accuracy")
    total.bold, total.rule, total.pinned = true, "under", true
    local rows = { total }
    local state = ns.GroupState("reports.accuracy")
    local function changed() Reports.Refresh() end
    for _, r in ipairs(ns.GroupedRows(bands, function(b)
            local row = accuracyRow(b, "")
            row.entry = b
            return row
        end,
        function(of, label)
            local h = shownOnly(accuracyRow(sum(of), label), label, "reports.accuracy")
            h.group = true
            return h
        end, INDENT, { collapsed = state, changed = changed })) do
        rows[#rows + 1] = r
        if r.head then
            r.depth = r.indent and 1 or nil
        else
            local b = r.entry
            r.entry, r.depth = nil, 2
            local ref = r.bandRef
            -- (The band's key apart from the headings' "<classID>" and "<classID>:<quality>": it starts closed.)
            local open = ns.HeadingToggle(r, state, "band:" .. Ledger.BandKey(b.quality, b.classID, b.band), changed, true)
            r.ask = { tip = { "Disenchant odds of " .. ns.QualityText(b.quality) .. " " .. ns.CLASS_LABEL[b.classID]
                .. " " .. ns.BandRange(b.quality, b.band), "Opens the Salvager Disenchant Odds window of this band: "
                .. "how often each material comes, by the game's table and by your disenchants." },
                onClick = function() ns.Odds.OpenBand(ref) end }
            for _, it in ipairs(open and b.items or {}) do
                local row
                if it.itemID == 0 then
                    row = accuracyRow(it, GREY .. "older gear, not kept by name|r")
                    row.tip = { "Older gear, not kept by name", "The pieces of this band rolled up after "
                        .. Ledger.DAY_DAYS .. " days: their records keep the band, not the gear.", row.soldNote }
                    for _, text in ipairs({ row.savedNote or false, row.rangeNote }) do
                        if text then row.tip[#row.tip + 1] = text end
                    end
                else
                    local gname, glink = ns.GetItemInfo(it.itemID)
                    local name = it.link or glink or gname or ("gear " .. it.itemID)
                    local ilvl = ns.GearLevel(it)
                    row = accuracyRow(it, name, ilvl)
                    if not ilvl then row.cells[2] = GREY .. "-|r" end   -- (not known: UI.md Tables 30)
                    -- (A click: its Gear Breakdown, ns.RowClick; the item's tooltip on its name.)
                    row.itemID, row.link, row.tip = it.itemID, it.link, nil
                    -- (How many of its pieces have an actual value, and had a saved range: SDD NEXT.)
                    row.hover = row.soldNote .. (row.savedNote and ("\n" .. row.savedNote) or "") .. "\n" .. row.rangeNote
                end
                row.indent, row.depth, row.section = 3 * INDENT, 3, r.section
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

------------------------------------------------------------------ competition (SDD 109)

--- The material picked in the Material filter (nil = all).
local function compMaterial() return tonumber(Reports.compMaterial) end

local function hoursText(order)
    local out = {}
    for i = 1, math.min(2, #order) do out[#out + 1] = ns.Util.FormatHour(order[i].h) end
    return table.concat(out, ", ")
end

local function matNames(order)
    local out = {}
    for i, m in ipairs(order) do
        if i > 3 then out[#out] = out[#out] .. ", ..." break end
        out[#out + 1] = ns.MaterialName(m.id) or tostring(m.id)
    end
    return table.concat(out, ", ")
end

local function share(n, total)
    if not total or total == 0 then return GREY .. "-|r" end
    return math.floor(n / total * 100 + 0.5) .. "%"
end

--- The period before this one, of the same length (nil for All time).
local function previous(from, to)
    if not from then return nil end
    local stop = to or time()
    return from - (stop - from), from - 1
end

--- The summary, a statement (UI.md Statements): what the undercuts were, what they cost, what is at stake now, and
--- how you answered.
function Reports.CompetitionSummaryRows()
    local from, name, to = Reports.From()
    local state, id = ns.db.competition, compMaterial()
    local list, total = ns.Competition.Competitors(state, from, to, id)
    local mats = ns.Competition.Materials(state, from, to, id)
    local lost = ns.Competition.Lost(state, from, to, id)
    local answers = ns.Competition.Answers(state, from, to, id)
    local live = {}
    for _, r in ipairs(ns.db.listings.rows or {}) do
        if not r.sold and (not id or r.itemID == id) then
            live[#live + 1] = { auctionID = r.auctionID, id = r.itemID, qty = r.qty, each = r.each }
        end
    end
    local stake, undercut, lowered, unknown = ns.Competition.AtStake(state, live, time())
    -- (An auction with no search of its material in the last 30 minutes is not known: never 0c, "N of M" on hover.)
    local unknownNote = unknown > 0 and string.format("%d of your %d auctions have no search of their material in the "
        .. "last 30 minutes: not known, left out.", unknown, #live) or nil
    -- (No title rows, the user 2026-11-29: for whom and for which time is on the first heading's hover.)
    local rows = {}
    local heads = ns.GroupState("reports.compSummary")
    local named = 0
    for _, g in ipairs(list) do if g.key ~= ns.Competition.UNKNOWN then named = named + 1 end end
    local top = mats[1]
    section(rows, heads, "undercuts", "Undercuts", nil, { "Undercuts", "Price lines of others seen under one of your "
        .. "auctions: once per line and owner, not again while the line stays the same. Every material search counts: "
        .. "Check undercuts, the Post window, a material scan.", Reports.SpanText(from, name, to)
        .. (id and (" Material: " .. (ns.MaterialName(id) or "?") .. ".") or "") }, {
        line("Undercuts seen", tostring(total), { "Undercuts seen", "Every one in this period." }),
        line("Competitors", tostring(named), { "Competitors", "Sellers seen under you, by name (a seller the client "
            .. "gave no name for is left out of the lists below)." }),
        line("Material most undercut", top and string.format("%s (%d)", ns.MaterialName(top.key) or "?", top.n) or "-",
            { "Material most undercut", "The material with the most undercuts, and how many." }) })
    rows[#rows + 1] = GAP_ROW
    section(rows, heads, "lost", "Total profit lost to competitors", real(-lost.total), { "Total profit lost to competitors",
        "What their undercuts cost you in this period: the sum of the three lines under it. Units not sold yet are "
            .. "not in it: they are at stake (below)." }, {
        line("Total cancel fees and deposits of undercut auctions you cancelled", flow(-lost.cancel), {
            "Total cancel fees and deposits", "Each cancel of an auction of yours while it was undercut: the fee and the "
                .. "deposit the auction house kept." }),
        line("Total deposits of the reposts", flow(-lost.repost), { "Total deposits of the reposts", "The deposit of each post "
            .. "that replaced an undercut auction you cancelled (within an hour)." }),
        line("Total lost to lower sale prices of reposted units", flow(-lost.price), { "Total lost to lower sale prices",
            "Units that sold after you lowered your price because of an undercut: your first price minus the price "
                .. "they sold at, times the units (first in, first out, along cancel and repost)." }) })
    rows[#rows + 1] = GAP_ROW
    section(rows, heads, "stake", "Estimated gold at stake now (not sold yet)", real(-stake), { "Estimated gold at stake now", "Not lost "
        .. "yet: what your auctions on the auction house now stand to lose to the listings under them: the sum of the "
        .. "two lines under it." }, {
        line("Undercut auctions, estimated: your units × the gap", (unknown > 0 and unknown == #live)
            and (GREY .. "not known|r") or flow(-undercut), { "Undercut auctions, estimated",
            "Your auctions with a cheaper listing of others in the last search of their material (30 minutes at "
                .. "most): units times the gap to the cheapest.", unknownNote }),
        line("Reposted units under their first price, estimated", flow(-lowered), { "Reposted units, estimated",
            "Units you reposted lower after an undercut: units times your first price minus the price now." }) })
    rows[#rows + 1] = GAP_ROW
    section(rows, heads, "answered", "How you answered", nil, { "How you answered", "What you did about the "
        .. "undercuts." }, {
        line("Undercut auctions you cancelled", tostring(answers.cancels), { "Cancelled",
            "Cancels of your auctions while they were undercut." }),
        line("Reposted after an undercut", string.format("%d of %d", answers.reposts, answers.cancels), {
            "Reposted", "Posts that replaced an undercut auction you cancelled, of all such cancels." }),
        line("Median time from the undercut to the repost", answers.delay and Reports.Length(answers.delay) or "-",
            { "Median time to repost", "The median time from the first undercut seen of the auction to the post that "
                .. "replaced it." }) })
    return rows
end

--- One heading row per competitor (the most undercuts first) that opens to its materials; the totals last.
function Reports.CompetitorRows()
    local from, _, to = Reports.From()
    local state, id = ns.db.competition, compMaterial()
    local list, total = ns.Competition.Competitors(state, from, to, id)
    if #list == 0 then
        return { note("No undercut in this period. Check undercuts, the Post window's search and a material scan "
            .. "record who lists under your price.") }
    end
    local lost = ns.Competition.Lost(state, from, to, id)
    local pf, pt = previous(from, to)
    local before = pf and ns.Competition.Counts(state, pf, pt, id)
    -- The totals first (2026-11-29), fixed under the titles; their numbers are known after the rows.
    local groups, rows = ns.GroupState("reports.competitors"), { {} }
    local shownN, shownLost = 0, 0   -- (the totals of the rows shown: the search narrows them)
    -- (No Unknown seller, the user 2026-11-29: a seller the client gave no name for is no one to watch.)
    for _, g in ipairs(list) do if g.key ~= ns.Competition.UNKNOWN and matches(g.key) then
        local by = lost.by[g.key] or { total = 0, cancel = 0, repost = 0, price = 0, mats = {} }
        shownN, shownLost = shownN + g.n, shownLost + by.total
        local trend = GREY .. "-|r"
        if before then
            local d = g.n - (before[g.key] or 0)
            trend = d == 0 and "0" or ((d < 0 and GREEN or RED) .. (d > 0 and "+" or "") .. d .. "|r")
        end
        -- (Over more than one material the coins do not compare: a grey "-", the % stays; audit 18c.)
        local one, mixed = #g.matOrder <= 1, GREY .. "-|r"
        local head = { group = true, item = true, cells = { g.key, tostring(g.n), share(g.n, total), matNames(g.matOrder),
            one and gapCol(g.gap) or mixed, gapPctCol(g.pct), one and money(g.lowest) or mixed, when(g.first),
            when(g.last), hoursText(g.hourOrder), trend, lostCol(by.total) },
            tip = { g.key, "Total profit lost to them: cancel fees and deposits " .. lostCol(by.cancel) .. ", deposits of the "
                .. "reposts " .. lostCol(by.repost) .. ", lower sale prices " .. lostCol(by.price) .. ".",
                string.format("Lowest price: %s each, on %s.", ns.Money(g.lowest, "raw"), ns.MaterialName(g.lowestId) or "?"),
                "Click: open or close, per material." } }
        rows[#rows + 1] = head
        if ns.HeadingToggle(head, groups, g.key, function() Reports.Refresh() end, true) then
            local order = {}
            for i, m in ipairs(g.matOrder) do order[i] = m end
            for _, m in ipairs(ns.Data.SortMaterials(order, function(x) return x.id end)) do
                local x = g.byMat[m.id]
                rows[#rows + 1] = { indent = INDENT, itemID = m.id, cells = { ns.MaterialName(m.id) or tostring(m.id),
                    tostring(x.n), "", "", gapCol(x.gap), gapPctCol(x.pct), money(x.lowest), when(x.first),
                    when(x.last), hoursText(x.hourOrder), "", lostCol(by.mats[m.id]) } }
            end
        end
    end end
    if #rows == 1 then
        return { note(Reports.SearchText() ~= "" and W.NoMatch(Reports.SearchText())
            or "No named seller under you in this period.") }
    end
    -- The Total sums the named sellers' rows shown; the hover gives the part of the sellers with no name, which the
    -- summary's Total profit lost to competitors counts (audit 18a).
    local unknownN = 0
    for _, g in ipairs(list) do if g.key == ns.Competition.UNKNOWN then unknownN = g.n end end
    local unknownLost = (lost.by[ns.Competition.UNKNOWN] or { total = 0 }).total
    rows[1] = { rule = "under", bold = true, pinned = true, cells = { "Total, named sellers", tostring(shownN),
        share(shownN, total), "", "", "", "", "", "", "", "", lostCol(shownLost) },
        tip = { "Total, named sellers", "The sum of the named sellers' rows shown: their undercuts, their share of all "
            .. "undercuts, and the profit lost to them.", string.format("Left out: sellers the client gave no name for, "
            .. "%d undercuts, %s lost. The summary's Total profit lost to competitors counts them.", unknownN,
            lostCol(unknownLost)) } }
    return rows
end

--- One heading row per material (in the materials' order) that opens to its competitors.
function Reports.CompetitionMaterialRows()
    local from, _, to = Reports.From()
    local list = ns.Competition.Materials(ns.db.competition, from, to, compMaterial())
    if #list == 0 then return { note("No undercut in this period.") } end
    ns.Data.SortMaterials(list, function(g) return g.key end)
    local groups, rows = ns.GroupState("reports.compMaterials"), {}
    for _, g in ipairs(list) do if matches(ns.MaterialName(g.key)) then
        local named = {}
        for _, o in ipairs(g.nameOrder) do if o.name ~= ns.Competition.UNKNOWN then named[#named + 1] = o end end
        local main = named[1]
        local head = { group = true, item = true, itemID = g.key, cells = { ns.MaterialName(g.key) or tostring(g.key), tostring(g.n),
            tostring(#named), main and main.name or "-", gapCol(g.gap), gapPctCol(g.pct) } }
        rows[#rows + 1] = head
        if ns.HeadingToggle(head, groups, tostring(g.key), function() Reports.Refresh() end, true) then
            for _, o in ipairs(g.nameOrder) do if o.name ~= ns.Competition.UNKNOWN then
                local x = g.byName[o.name]
                rows[#rows + 1] = { indent = INDENT, cells = { o.name, tostring(x.n), "", "", gapCol(x.gap), gapPctCol(x.pct) } }
            end end
        end
    end end
    if #rows == 0 then return { note(W.NoMatch(Reports.SearchText())) } end
    return rows
end

--- The Material filter's choices: All, then every material seen undercut (by name).
function Reports.MaterialOptions()
    local out, seen = { { "all", "All" } }, {}
    for _, e in ipairs(ns.db.competition.events or {}) do seen[e.id] = true end
    for _, m in ipairs(ns.Data.MATERIALS) do
        if seen[m.id] then out[#out + 1] = { tostring(m.id), m.name } end
    end
    return out
end

------------------------------------------------------------------ window

local f, list, filterRow, rangeDrop, oddsView
local ODDS_TWO_ROWS = true    -- the Odds view's checks on a second filter row (one row needs 1065 of 1050)
local searchBox, searchParts, periodLabel = nil, {}, nil   -- the filter row's search, and the Period label after it
local SEARCH_W = 110
local tabs, filters, goldTabs, gearTabs, salesTabs, breakdownTabs = {}, {}, {}, {}, {}, {}
local comp = {}   -- the Competition view: its Material filter (label, help, dropdown), titles and its three tables
local accCheck    -- the Accuracy view's Salvager check box
-- (SDD 152: Sessions left the statement for a subtab of its own; "All gold changes" is "All", its key "changes".)
local GOLD_TABS = {
    { "statement", "Statement", "What the trading made, what the records explain, other sources and the Total, then "
        .. "the check against your gold." },
    { "sessions", "Sessions", "Each session of the period, from login to logout, newest first, with its trading profit "
        .. "and its Total: how much richer it made you; under a heading per year, month and day with their sums. Click "
        .. "one: its statement." },
    { "changes", "All", "Every change of your gold, newest first, with its kind." },
}
-- The Sales view's subtabs (the user, 2026-12-01): Gear, Materials, Auctions, Competition (a tab of its own before
-- SDD 152).
local SALES_TABS = {
    { "gear", "Gear", "Each gear you disenchanted: what its materials really sold for against what you paid, the best "
        .. "profit per piece first. Which sale took which unit is an estimate (first in, first out)." },
    { "materials", "Materials", "Each material: how many you got and sold, what they sold for and cost, and what is "
        .. "left." },
    { "auctions", "Auctions", "Your auctions, one row each: the ones for sale first, then the sold ones and the ones "
        .. "that expired or were cancelled, with their units, prices, deposit, cost and profit." },
    { "competition", "Competition", "Who undercut your auctions in this period, what it cost you, and how you answered: "
        .. "per competitor and per material. The Ledger's Sales, Competition subtab is the live list." },
}
-- The Purchases view's subtabs (the user, 2026-12-01: "rename history to gear and move it to be the first subtab,
-- bands second"): Gear (its key stays "history": the saved subtab, its search), then Bands.
local GEAR_TABS = {
    { "history", "Gear", "Every piece of gear you bought and disenchanted, the best first; grouped by item or by "
        .. "date." },
    { "bands", "Bands", "The profit by gear type, quality and item level band. A heading opens and closes." },
}
-- The rows from the top (UI.md Controls 1): the tabs, the subtabs (Gold, Purchases, Sales), the filter row (two on
-- Purchases), the content.
local TABS_TOP = 24
local bars = {}   -- tabs, gold, gear and sales (the views' subtabs), filters, gearFilters

-- The window and its pop-outs (SDD 138): each an instance of the widgets above (Widgets.Instances). `popTab`: the
-- tab of the pop-out whose widgets are loaded (nil: the window itself); `ownView`: the window's own tab meanwhile.
local popTab, ownView
local inst = W.Instances(function(t)
    t.f, t.list, t.filterRow, t.rangeDrop, t.oddsView = f, list, filterRow, rangeDrop, oddsView
    t.searchBox, t.searchParts, t.periodLabel, t.tabs, t.filters = searchBox, searchParts, periodLabel, tabs, filters
    t.goldTabs, t.gearTabs, t.salesTabs, t.comp, t.accCheck, t.bars = goldTabs, gearTabs, salesTabs, comp, accCheck, bars
    t.breakdownTabs = breakdownTabs
    if not t.tab then ownView = Reports.view end
end, function(t)
    f, list, filterRow, rangeDrop, oddsView = t.f, t.list, t.filterRow, t.rangeDrop, t.oddsView
    searchBox, searchParts, periodLabel, tabs, filters = t.searchBox, t.searchParts, t.periodLabel, t.tabs, t.filters
    goldTabs, gearTabs, salesTabs, comp, accCheck, bars = t.goldTabs, t.gearTabs, t.salesTabs, t.comp, t.accCheck, t.bars
    breakdownTabs = t.breakdownTabs
    popTab = t.tab
    Reports.view = t.tab or ownView or Reports.view
end)
-- Where the view starts: under the tabs, or right under the title bar in a pop-out (it has no tabs).
local function top0() return popTab and 28 or (TABS_TOP + W.BAR_H.tabs + 4) end
-- The window's saved data: the state every instance shares (the pop-outs keep only their place and size).
local function saved()
    ns.db.windows.reports = ns.db.windows.reports or {}
    return ns.db.windows.reports
end


-- The scroll of each tab's table (UI.md Layout 2, SDD 138): one per tab, kept with the window, in the window and in
-- its pop-out. `keep()`: the table's scroll now, kept for the tab on show; `restore()`: a tab back on show gets it.
local function scrolls()
    local s = saved()
    s.scroll = type(s.scroll) == "table" and s.scroll or {}
    return s.scroll
end
local function keep() if list then scrolls()[Reports.FitKey()] = list.offset end end
local function restore()
    if not list then return end
    if rawget(list, "shownView") ~= Reports.FitKey() then
        list.offset, list.shownView = tonumber(scrolls()[Reports.FitKey()]) or 0, Reports.FitKey()
    end
end

--- Keeps the time and the subtabs with the window.
function Reports.Save()
    local s = saved()
    s.range, s.goldTab, s.gearTab, s.salesTab = Reports.range, Reports.goldTab, Reports.gearTab, Reports.salesTab
    s.auctionsRange = Reports.auctionsRange ~= "session" and Reports.auctionsRange or nil
    s.compMaterial, s.breakdownTab = Reports.compMaterial, Reports.breakdownTab
end
local FILTERED = { gear = true }
--- Does the view on show have the Purchases filters (gear type, quality, bands, Salvager)? Purchases, and the Sales
--- tab's Gear subtab.
local function gearFiltered()
    return FILTERED[Reports.view] or (Reports.view == "materials" and Reports.salesTab == "gear") or false
end
Reports.GearFiltered = gearFiltered
local MIN_W = 1050   -- the width it opens with, before its content is measured (Widgets.FitTables sets it)
local COMP_ROOM = 14 + 2 * 20 + 6 + 4   -- under the tables (14), two titles, the gaps
-- The least height (SDD 113): the Competition view's three tables of TABLE_MIN each under the tabs, the Sales
-- tab's subtabs and the filter row.
local MIN_H = TABS_TOP + W.BAR_H.tabs + 4 + W.BAR_H.subtabs + 4 + W.BAR_H.filters + 4 + 3 * W.TABLE_MIN + COMP_ROOM

local function show(l, cols, rows, setId)
    l:SetColumns(cols, setId)
    l:SetSource(#rows, function(i) return rows[i] end)
    l:Refresh()
end

--- The Competition view, from `top` down: the summary (a statement, as tall as its rows up to 45% of the room), then
--- the table per competitor and the table per material, each with its title, sharing the rest (60/40 at first; the
--- bar between them moves it, SDD 113). Each table keeps TABLE_MIN.
local function compRest(top)
    return math.max(0, (tonumber((f:GetHeight())) or 0) - top - COMP_ROOM)
end
function Reports.LayoutCompetition(top)
    local summary, names, mats = Reports.CompetitionSummaryRows(), Reports.CompetitorRows(), Reports.CompetitionMaterialRows()
    local ROW, TITLE = 22, 20
    local room = compRest(top)
    -- The summary's height: as tall as its rows up to 45% of the room, or where its bar was dragged (2026-11-29: "its
    -- first table can be resized vertically like the other tables"); the two tables under it keep TABLE_MIN each.
    local part = saved().compSumSplit
    local hSum = part and math.floor(room * math.max(W.SPLIT_LO, math.min(W.SPLIT_HI, part)))
        or math.min(math.floor(room * 0.45), (#summary + 1) * ROW + 4)
    hSum = math.max(W.TABLE_MIN, math.min(hSum, room - 2 * W.TABLE_MIN))
    comp.room = function() return compRest(top) end
    comp.rest = function() return compRest(top) - hSum end
    local hNames = W.SplitHeight(room - hSum, saved().compSplit or 0.6)
    comp.summary:ClearAllPoints()
    comp.summary:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -top)
    comp.summary:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -top)
    comp.summary:SetHeight(hSum)
    comp.namesTitle:ClearAllPoints()
    comp.namesTitle:SetPoint("TOPLEFT", comp.summary, "BOTTOMLEFT", 2, -6)
    comp.names:ClearAllPoints()
    comp.names:SetPoint("TOPLEFT", comp.summary, "BOTTOMLEFT", 0, -6 - TITLE)
    comp.names:SetPoint("TOPRIGHT", comp.summary, "BOTTOMRIGHT", 0, -6 - TITLE)
    comp.names:SetHeight(hNames)
    comp.matsTitle:ClearAllPoints()
    comp.matsTitle:SetPoint("TOPLEFT", comp.names, "BOTTOMLEFT", 2, -4)
    comp.mats:ClearAllPoints()
    comp.mats:SetPoint("TOPLEFT", comp.names, "BOTTOMLEFT", 0, -4 - TITLE)
    comp.mats:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)
    comp.summary:SetGroupAll(bars.groupAll, { ns.GroupState("reports.compSummary") }, Reports.Refresh)
    comp.names:SetGroupAll(comp.namesAll, { ns.GroupState("reports.competitors") }, Reports.Refresh)
    comp.mats:SetGroupAll(comp.matsAll, { ns.GroupState("reports.compMaterials") }, Reports.Refresh)
    show(comp.summary, COLUMNS.statement, summary, "reports.compSummary")
    show(comp.names, COLUMNS.compNames, names, "reports.compNames")
    show(comp.mats, COLUMNS.compMats, mats, "reports.compMats")
end

--- The view's key for the window's width (SDD 113): a new one gives the window that view's width.
function Reports.FitKey() return Reports.SearchKey() or Reports.view .. "." .. Reports.goldTab end

--- A size change. On the Odds tab only the cards are laid out again in the new width (0.3.151: each step of a drag
--- built every card again, from every disenchant, and the cards chose one or two per row from the width before).
local draw
function Reports.Resized()
    if not f or not f:IsShown() then return end
    if Reports.view ~= "odds" then return draw() end
    oddsView.stack:Refresh()
    W.FitTables(f, { oddsView.stack }, Reports.FitKey())
end

--- Draws the window and each of its pop-outs that shows.
function Reports.Refresh() inst.Each(function() draw() end) end

-- Draws the instance whose widgets are loaded.
function draw()
    if not f or not f:IsShown() then return end
    -- (The Competition tab of before 0.4.22 is the Sales tab's Competition subtab.)
    if Reports.view == "competition" then Reports.view, Reports.salesTab = "materials", "competition" end
    -- A tab in its own window: the window shows the first tab still in it (not remembered), the tab dims.
    if not popTab then
        Reports.view = Reports.FirstIn(Reports.view)
        Reports.DimTabs()
    end
    restore()
    local odds = Reports.view == "odds"
    local gold, gear, sales = Reports.view == "gold", Reports.view == "gear", Reports.view == "materials"
    -- (The Breakdown's subtabs in the window; a pop-out holds one of them, Overview or Odds, without the others.)
    local breakdown = BREAKDOWN[Reports.view] and not popTab
    -- The filter row: under the view's subtabs (Gold, Purchases, Sales, Breakdown), else right under the tabs; the
    -- content under it.
    local top = top0()
    bars.gold:SetShown(gold)
    bars.gear:SetShown(gear)
    bars.sales:SetShown(sales)
    bars.breakdown:SetShown(breakdown and true or false)
    if gold or gear or sales or breakdown then top = top + W.BAR_H.subtabs + 4 end
    local accuracy = Reports.view == "accuracy"
    local competition = onCompetition()
    filterRow:Place(top, 12, 12)
    filterRow:SetShown(not odds)
    -- Purchases: its own filters on a second filter row (SDD 152: on one row they made the window wider than its
    -- tables, the first column took the rest).
    local gearRow = gearFiltered()
    bars.gearFilters:SetShown(gearRow)
    if gearRow then
        top = top + W.BAR_H.filters + 2
        bars.gearFilters:Place(top, 12, 12)
    end
    -- The Odds view has filter rows of its own (no search, no period: every disenchant counts).
    oddsView:SetShown(odds)
    if odds then
        oddsView.bar:Place(top, 12, 12)
        if oddsView.checkBar then
            top = top + W.BAR_H.filters + 2
            oddsView.checkBar:Place(top, 12, 12)
        end
    end
    local contentTop = top + W.BAR_H.filters + 4
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -contentTop)
    list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)
    list:SetShown(not competition and not odds)
    accCheck:SetShown(accuracy)
    accCheck.label:SetShown(accuracy)   -- (its own flag too: the filter row measures what shows)
    accCheck:SetChecked(Reports.filter.accSalvager ~= false)
    oddsView.stack:ClearAllPoints()
    oddsView.stack:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -contentTop)
    oddsView.stack:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)
    for _, x in ipairs(comp.controls) do x:SetShown(competition) end
    for _, x in ipairs(comp.parts) do x:SetShown(competition) end
    -- The search first, where the view has one; the Period comes first where it has none.
    local searchable = Reports.SearchKey() ~= nil
    for _, x in ipairs(searchParts) do x:SetShown(searchable) end
    if searchable then searchBox:Update() end
    periodLabel:ClearAllPoints()
    if searchable then periodLabel:SetPoint("LEFT", searchBox, "RIGHT", 16, 0)
    else periodLabel:SetPoint("LEFT", filterRow, "LEFT", 2, 0) end
    -- The Gear and Items views have their own filters after the period.
    local filtered = gearFiltered()
    for _, x in ipairs(filters) do
        x:SetShown(filtered)
        if x.Update then x:Update() end
    end
    for key, b in pairs(goldTabs) do b:SetSelected(key == Reports.goldTab) end
    for key, b in pairs(gearTabs) do b:SetSelected(key == Reports.gearTab) end
    -- Collapse all / Expand all (SDD 149): the + / - in the title band of the table with headings that open and close.
    local function groups(id) return id and { ns.GroupState(id) } or nil end
    local groupKey = Reports.GroupKey()
    local byDate = groupKey and Reports.Group(groupKey) == "date"
    for _, x in ipairs(bars.groupControls) do x:SetShown(groupKey ~= nil) end
    if groupKey then bars.groupDrop:Update() end
    local groupId = (byDate and GROUPED[groupKey])
        or (gold and ({ changes = "reports.goldLog", statement = "reports.statement",
            sessions = "reports.sessions.date" })[Reports.goldTab])
        or (gear and Reports.gearTab ~= "history" and "reports.bands") or (accuracy and "reports.accuracy")
        or (sales and Reports.salesTab == "gear" and "reports.gearSales") or nil
    if not competition and not odds then list:SetGroupAll(bars.groupAll, groups(groupId), Reports.Refresh) end
    for key, b in pairs(salesTabs) do b:SetSelected(key == Reports.salesTab) end
    if gold then
        if Reports.goldTab == "changes" then
            show(list, COLUMNS.goldLog, Reports.ChangeRows(), "reports.goldLog")
        elseif Reports.goldTab == "sessions" then
            show(list, COLUMNS.sessions, Reports.SessionRows(), "reports.sessions")
        else
            show(list, COLUMNS.statement, Reports.StatementRows(), "reports.statement")
        end
    elseif gear then
        -- (The column sets keep their names from before 0.3.129: the columns hidden with the chooser stay hidden.)
        if Reports.gearTab == "history" then
            show(list, COLUMNS.items, Reports.ItemRows(), "reports.items")
        else
            show(list, COLUMNS.profit, Reports.ProfitRows(), "reports.profit")
        end
    elseif competition then
        Reports.LayoutCompetition(contentTop)
    elseif odds then
        oddsView:Refresh()
    elseif accuracy then
        show(list, COLUMNS.accuracy, Reports.AccuracyRows(), "reports.accuracy")
    elseif Reports.salesTab == "gear" then
        show(list, COLUMNS.gearSales, Reports.GearSalesRows(), "reports.gearSales")
    elseif Reports.salesTab == "auctions" then
        show(list, COLUMNS.auctions, Reports.AuctionRows(), "reports.auctions")
    else
        show(list, COLUMNS.materials, Reports.MaterialRows(), "reports.materials")
    end
    -- Min disenchants: with the Purchases filters where the view has them, else on the first filter row.
    local minDeOn = Reports.MinDeView() ~= nil and not gearRow
    bars.minDe:SetShown(minDeOn)
    if minDeOn then
        bars.minDe.label:ClearAllPoints()
        -- (After the Group by where the view has one.)
        bars.minDe.label:SetPoint("LEFT", (accuracy and accCheck.label) or (Reports.GroupKey() and bars.groupDrop)
            or rangeDrop, "RIGHT", 16, 0)
    end
    bars.minDe:Update()
    bars.minDeGear:Update()
    -- As wide as the table's columns need, up to the screen (SDD 107).
    local shown = (competition and { comp.summary, comp.names, comp.mats }) or (odds and { oddsView.stack })
        or { list }
    W.FitTables(f, shown, Reports.FitKey())
    keep()
    if competition then comp.drop:Update() end
    for key, b in pairs(tabs) do b:SetSelected(key == Reports.view or (key == "accuracy" and BREAKDOWN[Reports.view])) end
    for key, b in pairs(breakdownTabs) do b:SetSelected(key == Reports.view) end
    if popTab then ns.Odds.out = popTab == "odds" and oddsView or ns.Odds.out end
    rangeDrop:Update()
end

-- The state every instance shares, from the saved data, once (the window or a pop-out may be built first).
local stateLoaded = false
local function loadState()
    if stateLoaded then return end
    stateLoaded = true
    local s = saved()
    local old = OLD_VIEW[s.view]
    if old and old[1] == "gear" then s.view, s.gearTab = old[1], old[2] end
    if old and old[1] == "materials" then s.view, s.salesTab = old[1], old[2] end
    if TITLES[s.view] then Reports.view, ownView = s.view, s.view end
    if BREAKDOWN[s.breakdownTab] then Reports.breakdownTab = s.breakdownTab end
    if BREAKDOWN[Reports.view] then Reports.breakdownTab = Reports.view end
    for _, t in ipairs(GEAR_TABS) do if t[1] == s.gearTab then Reports.gearTab = t[1] end end
    for _, t in ipairs(SALES_TABS) do if t[1] == s.salesTab then Reports.salesTab = t[1] end end
    for _, r in ipairs(RANGES) do if r[1] == s.range then Reports.range = r[1] end end
    if tostring(s.range):match("^s:%d+$") or ns.Util.DaySpan(s.range) then Reports.range = s.range end
    for _, r in ipairs(RANGES) do if r[1] == s.auctionsRange then Reports.auctionsRange = r[1] end end
    if tostring(s.auctionsRange):match("^s:%d+$") or ns.Util.DaySpan(s.auctionsRange) then
        Reports.auctionsRange = s.auctionsRange
    end
    for _, t in ipairs(GOLD_TABS) do if t[1] == s.goldTab then Reports.goldTab = t[1] end end
    if type(s.search) == "table" then Reports.search = s.search end
    s.search = Reports.search
    local x0 = s.filter
    if type(x0) == "table" then
        for _, k in ipairs({ "classes", "qualities", "bandsOff" }) do
            if type(x0[k]) == "table" then Reports.filter[k] = x0[k] end
        end
        if x0.salvager then Reports.filter.salvager = x0.salvager end
        if x0.accSalvager == false then Reports.filter.accSalvager = false end
    end
    s.filter = Reports.filter
    if s.compMaterial then Reports.compMaterial = s.compMaterial end
end

-- Builds the window (host nil) or the pop-out of one tab (host: Widgets.PopOuts), with fresh widgets.
local function build(host)
    loadState()
    tabs, filters, goldTabs, gearTabs, salesTabs, comp, bars, searchParts = {}, {}, {}, {}, {}, {}, {}, {}
    breakdownTabs = {}
    popTab = host and host.tab or nil
    local me = inst.Current()
    local function on(fn) return inst.On(me, fn) end
    -- (The width follows the view; only the height can be dragged: the user, 0.4.0.)
    if host then
        f = W.Window(host.global, host.title, host.key, MIN_W, 480, MIN_W, MIN_H, "vertical")
        f.layoutName = host.key
        Reports.pops.TitleButton(f, host.tab)
    else
        f = W.Window("SalvagerReportsFrame", "Salvager Reports", "reports", MIN_W, 480, MIN_W, MIN_H, "vertical")
        f.layoutName = "reports"
        Reports.pops.TitleButton(f)
        bars.tabs = W.Bar(f, "tabs"):Place(TABS_TOP, 12, 12)
        for _, key in ipairs(ORDER) do
            local b = W.Tab(bars.tabs, TITLES[key], on(function()
                keep()
                local view = key
                -- (The Breakdown: its subtab of the last time; both popped out, a click puts that one back.)
                if key == "accuracy" then
                    view = Reports.breakdownTab or "accuracy"
                    if Reports.pops.IsOut("accuracy") and Reports.pops.IsOut("odds") then
                        Reports.pops.PutBack(view)
                        return
                    end
                end
                Reports.view = view
                saved().view = view
                oddsView.stack.offset = 0
                Reports.Refresh()
            end), key == "accuracy" and BREAKDOWN_HELP or HELP[key])
            bars.tabs:Add(b, 90)
            tabs[key] = b
        end
    end
    -- The filter row: the search (UI.md Controls 6; not on the Gold statement), the period for every view, then the
    -- Gear view's own filters.
    filterRow = W.Bar(f, "filters")
    bars.filters = filterRow
    -- The table's Collapse all / Expand all (SDD 149): the + / - in its title band (list:SetGroupAll).
    bars.groupAll = W.GroupAllButton(f)
    local SEARCH_HELP = "Shows the rows whose name has this text, in any case: the gear's name (Purchases; Sales, "
        .. "Gear), the material's (Sales, Materials and Auctions), the competitor's and the material's (Sales, "
        .. "Competition), what changed your "
        .. "gold (Gold, All). Each view keeps its own."
    searchBox = W.Search(filterRow, SEARCH_W, on(function() return Reports.SearchText() end), on(function(text)
        local key = Reports.SearchKey()
        if not key then return end
        Reports.search[key] = text ~= "" and text or nil
        list.offset = 0
        Reports.Refresh()
    end), SEARCH_HELP)
    local searchLabel, searchArea = filterRow:AddFilter("Search", searchBox, SEARCH_W, SEARCH_HELP)
    searchParts = { searchLabel, searchArea, searchBox }
    if not host then Reports.searchBox = searchBox end   -- (the specs type in it)
    local presets = Reports.PeriodOptions()
    table.remove(presets, 1)   -- (All time: the picker's first row)
    rangeDrop = W.DatePicker(filterRow, Reports.PERIOD_W, { title = "Period", presets = presets, noun = "sessions",
        tooltip = "The period every report covers: all time, " .. ns.SESSION_HELP .. ", the last 24 hours, 7 or 30 "
            .. "days, or on the calendar a day, one past session or a range of days. Sales, Auctions keeps its own "
            .. "(This session until you pick another).",
        get = function() return Reports.Range() end,
        set = on(function(key)
            if Reports.OwnPeriod() then Reports.auctionsRange = key else Reports.range = key end
            Reports.Save()
            list.offset = 0
            Reports.Refresh()
        end), entries = Reports.SessionEntries, entryTime = Reports.SessionTime,
        entryName = function(key)
            local start = tonumber(tostring(key):match("^s:(%d+)$"))
            local s = start and ns.Statement.Find(sessions(), ns.Gold.Char(true), start)
            return s and Reports.SessionName(s) or nil
        end })
    periodLabel = filterRow:AddFilter("Period", rangeDrop, Reports.PERIOD_W, "The time the reports cover.")
    if not host then Reports.periodDrop = rangeDrop end   -- (the specs pick in it)
    local flt = Reports.filter
    local changed = on(function()
        list.offset = 0
        Reports.Refresh()
    end)
    -- A set where at least one stays ticked.
    local function setOf(tbl, invert, all)
        return function(key) if invert then return not tbl[key] end return tbl[key] and true or false end,
            function(key, ticked)
                if invert then tbl[key] = (not ticked) or nil else tbl[key] = ticked or nil end
                local any = false
                for _, k in ipairs(all) do if (invert and not tbl[k]) or (not invert and tbl[k]) then any = true end end
                if not any then
                    if invert then tbl[key] = nil else tbl[key] = true end
                    ns.Print("at least one must stay ticked")
                end
                changed()
            end
    end
    local function allOr(names, total) return #names == total and "All" or table.concat(names, ", ") end
    -- (The Purchases view's filters: on a filter row of their own, under the search and the period, SDD 152.)
    local gearRow = W.Bar(f, "filters")
    bars.gearFilters = gearRow
    gearRow:Hide()
    local function add(label, drop, help)
        local l, area = gearRow:AddFilter(label, drop, drop.maxWidth, help)
        -- (The help area hides with its label, so it never covers another view's content.)
        filters[#filters + 1] = l
        filters[#filters + 1] = area
        filters[#filters + 1] = drop
    end
    local gearGet, gearSet = setOf(flt.classes, false, { 4, 2 })
    add("Gear", W.Dropdown(gearRow, 100, { { 4, "Armor" }, { 2, "Weapons" } }, gearGet, gearSet,
        "Which gear types count.", "Gear", allOr), "Armor, weapons, or both.")
    local qGet, qSet = setOf(flt.qualities, false, { 2, 3, 4 })
    add("Quality", W.Dropdown(gearRow, 140, { { 2, "|cff1eff00Uncommon|r" }, { 3, "|cff0070ddRare|r" },
        { 4, "|cffa335eeEpic|r" } }, qGet, qSet, "Which qualities count.", "Quality", allOr), "Uncommon, Rare, Epic.")
    local bandOptions, bandKeys = {}, {}
    for _, b in ipairs(ns.LevelBands()) do
        bandOptions[#bandOptions + 1] = { b.up, b.label }
        bandKeys[#bandKeys + 1] = b.up
    end
    local bGet, bSet = setOf(flt.bandsOff, true, bandKeys)
    add("Bands", W.Dropdown(gearRow, 120, bandOptions, bGet, bSet, "Which item level bands count.", "Bands",
        function(names, total)
            if #names == total then return "All" end
            if #names > 2 then return #names .. " bands" end   -- (three names did not fit, 0.3.151)
            return table.concat(names, ", ")
        end), "Item level bands: a band is a range of item levels that disenchants into the same materials.")
    local salvDrop
    salvDrop = W.Dropdown(gearRow, 100, { { "all", "All" }, { "with", "With it" }, { "without", "Without it" } },
        function(key) return flt.salvager == key end,
        function(key)
            flt.salvager = key
            salvDrop:Close()
            changed()
                end, "Disenchants with the Arcane Salvager's bonus, without it, or all.", "Salvager", nil, true)
    add("Salvager", salvDrop, "Disenchants with the Arcane Salvager's bonus, without it, or all.")
    -- Min disenchants (SDD 171): the last filter of the Purchases filters' row; on the first row for the views
    -- without them (Bands Breakdown after its Salvager box, Sales > Materials after the Period).
    bars.minDeGear = ns.MinDeBox(gearRow, { view = Reports.MinDeView, count = minDeCount })
    for _, x in ipairs(bars.minDeGear.parts) do filters[#filters + 1] = x end
    -- The Competition view's filter after the period: one material, or all.
    local MAT_HELP = "One material's undercuts, or all."
    comp.drop = W.Dropdown(filterRow, 200, Reports.MaterialOptions(),
        function(key) return key == (Reports.compMaterial or "all") end,
        on(function(key)
            Reports.compMaterial = key ~= "all" and key or nil
            Reports.Save()
            comp.drop:Close()
            changed()
        end), MAT_HELP, "Material",
                function(names) return names[1] or "All" end, true)
    -- (Its options follow the materials seen: filled again at each refresh.)
    local oldUpdate = comp.drop.Update
    function comp.drop.Update(self)
        self:SetOptions(Reports.MaterialOptions(), 150)
        oldUpdate(self)
    end
    -- (Right after the period, as the Accuracy view's check box: only one of them shows.)
    local matLabel = W.Label(filterRow, "Material:", "GameFontHighlightSmall")
    matLabel:SetPoint("LEFT", rangeDrop, "RIGHT", 16, 0)
    comp.drop:ClearAllPoints()
    comp.drop:SetPoint("LEFT", matLabel, "RIGHT", 6, 0)
    local matArea = W.HelpArea(filterRow, matLabel, "Material", MAT_HELP)
    comp.controls = { matLabel, matArea, comp.drop }
    filterRow:Track(matLabel, "L")
    filterRow:Track(comp.drop, "L")
    -- Group by (Sales: Gear, Materials; Purchases: Gear), in the same place: one choice, Item or Date.
    local GROUP_HELP = "How the table groups: by item (a row per gear or material) or by date (a heading per year, "
        .. "month and day, newest first, each with its sums; under a day its gear or materials with that day's "
        .. "numbers). Gear counts at the day of its disenchant; a material's units got at the day of their disenchant, "
        .. "its sales at the day of the sale."
    local groupDrop
    groupDrop = W.Dropdown(filterRow, 80, { { "item", "Item" }, { "date", "Date" } },
        function(key) return Reports.Group() == key end,
        on(function(key)
            groupDrop:Close()
            list.offset = 0
            Reports.SetGroup(key)
        end), GROUP_HELP, "Group by", nil, true)
    local groupLabel = W.Label(filterRow, "Group by:", "GameFontHighlightSmall")
    groupLabel:SetPoint("LEFT", rangeDrop, "RIGHT", 16, 0)
    groupDrop:ClearAllPoints()
    groupDrop:SetPoint("LEFT", groupLabel, "RIGHT", 6, 0)
    local groupArea = W.HelpArea(filterRow, groupLabel, "Group by", GROUP_HELP)
    bars.groupControls, bars.groupDrop = { groupLabel, groupArea, groupDrop }, groupDrop
    filterRow:Track(groupLabel, "L")
    filterRow:Track(groupDrop, "L")
    -- The Accuracy view's check box after the period (UI.md Controls 2: a lone on/off setting): with it, the
    -- disenchants with the Arcane Salvager's bonus count too; without it, only those without (SDD 147e).
    accCheck = W.Check(filterRow, "Salvager", "Ticked: the disenchants with the Arcane Salvager's bonus count too. "
        .. "Unticked: only the disenchants without it, so the values involving the Salvager are left out.",
        on(function(ticked)
            if ticked then Reports.filter.accSalvager = nil else Reports.filter.accSalvager = false end
            changed()
        end))
    accCheck:SetPoint("LEFT", rangeDrop, "RIGHT", 16, 0)
    filterRow:Track(accCheck, "L")
    filterRow:Track(accCheck.label, "L")
    accCheck:Hide()
    accCheck.label:Hide()
    if not host then Reports.accCheck = accCheck end   -- (the specs click it)
    bars.minDe = ns.MinDeBox(filterRow, { view = Reports.MinDeView, count = minDeCount })
    -- The Gold view's subtabs, on the row under the tabs (subtabs only).
    bars.gold = W.Bar(f, "subtabs"):Place(top0(), 12, 12)
    for _, t in ipairs(GOLD_TABS) do
        local b = W.Subtab(bars.gold, t[2], on(function()
            keep()
            Reports.goldTab = t[1]
            Reports.Save()
            Reports.Refresh()
        end), t[3])
        bars.gold:Add(b, 70)
        goldTabs[t[1]] = b
    end
    -- The Purchases view's subtabs: Gear, then Bands.
    bars.gear = W.Bar(f, "subtabs"):Place(top0(), 12, 12)
    for _, t in ipairs(GEAR_TABS) do
        local b = W.Subtab(bars.gear, t[2], on(function()
            keep()
            Reports.gearTab = t[1]
            Reports.Save()
            Reports.Refresh()
        end), t[3])
        bars.gear:Add(b, 70)
        gearTabs[t[1]] = b
    end
    -- The Sales view's subtabs: Gear, Materials, Auctions, Competition.
    bars.sales = W.Bar(f, "subtabs"):Place(top0(), 12, 12)
    for _, t in ipairs(SALES_TABS) do
        local b = W.Subtab(bars.sales, t[2], on(function()
            keep()
            Reports.salesTab = t[1]
            Reports.Save()
            Reports.Refresh()
        end), t[3])
        bars.sales:Add(b, t[1] == "competition" and 84 or 70)
        salesTabs[t[1]] = b
    end
    -- The Breakdown view's subtabs: Overview, then Odds (the user, 2026-12-02).
    bars.breakdown = W.Bar(f, "subtabs"):Place(top0(), 12, 12)
    for _, t in ipairs({ { "accuracy", "Overview" }, { "odds", "Odds" } }) do
        local b = W.Subtab(bars.breakdown, t[2], on(function()
            keep()
            Reports.view, Reports.breakdownTab = t[1], t[1]
            saved().view = t[1]
            Reports.Save()
            oddsView.stack.offset = 0
            Reports.Refresh()
        end), HELP[t[1]])
        bars.breakdown:Add(b, 70)
        breakdownTabs[t[1]] = b
    end
    -- (The specs read them.)
    if not host then
        Reports.bars, Reports.tabs, Reports.gearTabs, Reports.salesTabs = bars, tabs, gearTabs, salesTabs
        Reports.breakdownTabs = breakdownTabs
        -- (The button of each pop-out, by its key: the tabs, and the Breakdown's subtabs for its two.)
        Reports.popTabs = { gold = tabs.gold, materials = tabs.materials, gear = tabs.gear,
            accuracy = breakdownTabs.accuracy, odds = breakdownTabs.odds }
    end
    -- The Odds view (OddsWindow.lua): its filter row in the place of the others, its stack of cards.
    oddsView = ns.Odds.NewView(f, W.Bar(f, "filters"), ODDS_TWO_ROWS and W.Bar(f, "filters") or nil)
    oddsView:SetShown(false)
    local frame = f
    oddsView.stack.widthOf = function() return (tonumber((frame:GetWidth())) or 0) - 24 end   -- (12 px each side)
    list = W.List(f, { rowHeight = 22 })
    if not host then Reports.oddsView, Reports.list = oddsView, list end
    -- A sort click or a column chosen: the window fits again (the sort arrow widens its title, BUG-06).
    list.onColumnsChanged = function() Reports.Refresh() end
    -- The Competition view's three tables (UI.md Tables 3: one inset per section), the last two with a title.
    comp.summary = W.List(f, { rowHeight = 22 })
    comp.namesTitle = W.Label(f, GOLD .. "Per competitor|r" .. GREY .. "  the most undercuts first; click one for its "
        .. "materials|r", "GameFontNormal")
    comp.names = W.List(f, { rowHeight = 22 })
    comp.matsTitle = W.Label(f, GOLD .. "Per material|r" .. GREY .. "  in the materials' order; click one for its "
        .. "competitors|r", "GameFontNormal")
    comp.mats = W.List(f, { rowHeight = 22 })
    -- The bar between the tables per competitor and per material (SDD 113).
    comp.bar = W.SplitBar(f, comp.names, on(function() return comp.rest and comp.rest() or 0 end), function(part)
        saved().compSplit = part
        Reports.Refresh()
    end)
    -- The bar under the summary: its height against the two tables under it.
    comp.sumBar = W.SplitBar(f, comp.summary, on(function() return comp.room and comp.room() or 0 end), function(part)
        saved().compSumSplit = part
        Reports.Refresh()
    end)
    -- Each table's Collapse all / Expand all (SDD 149): the + / - in its title band (list:SetGroupAll).
    comp.namesAll = W.GroupAllButton(comp.names)
    comp.matsAll = W.GroupAllButton(comp.mats)
    comp.parts = { comp.summary, comp.namesTitle, comp.names, comp.matsTitle, comp.mats, comp.bar, comp.sumBar }
    -- The Competition view's two titles are content too: the window is at least as wide as they are.
    f.extraNeed = on(function()
        if not onCompetition() then return 0 end
        local w = 0
        for _, t in ipairs({ comp.namesTitle, comp.matsTitle }) do w = math.max(w, tonumber((t:GetStringWidth())) or 0) end
        return math.ceil(w) + 2 + 24
    end)
    if not host then Reports.comp = comp end   -- (the specs read it)
    for _, l in ipairs({ comp.summary, comp.names, comp.mats }) do
        l.onColumnsChanged = function() Reports.Refresh() end
        l:Hide()
    end
    f.onResize = on(Reports.Resized)
    f:HookScript("OnShow", Reports.Refresh)
    f:HookScript("OnHide", on(keep))
end

local function ensure()
    if not inst.main then inst.New({}, function() build(nil) end, true) end
end

-- Every tab pops out into a window of its own (SDD 138); the Breakdown's two subtabs each on its own (Overview and
-- Odds: the tabs they were, with their saved places), the Odds' with the name and place it had.
Reports.pops = W.PopOuts({ name = "Reports", key = "reports", keys = { odds = "odds" },
    globals = { odds = "SalvagerOddsFrame" },
    tabs = (function()
        local t = {}
        for _, key in ipairs(ORDER) do t[#t + 1] = { key, POP_TITLES[key] or TITLES[key] } end
        t[#t + 1] = { "odds", POP_TITLES.odds }
        return t
    end)(),
    build = function(h) return inst.New({ tab = h.tab }, function() build(h) end).f end,
    show = function(tab) Reports.ShowView(tab) end,
    current = function() return inst.main and inst.With(inst.main, function() return Reports.view end) or nil end,
    refresh = function() Reports.Refresh() end })

function Reports.Toggle()
    ensure()
    f.UserToggle()
end

function Reports.Show()
    ensure()
    f.UserShow()
end

--- The view the window shows: `view` unless it is popped out; a Breakdown subtab popped out gives the other one
--- (when it is in), else the first tab still in the window.
function Reports.FirstIn(view)
    local other = (view == "accuracy" and "odds") or (view == "odds" and "accuracy") or nil
    if other and Reports.pops.IsOut(view) and not Reports.pops.IsOut(other) then return other end
    return Reports.pops.FirstIn(view)
end

--- The tabs as the pop-outs leave them (Widgets.PopOuts.Dim): a Breakdown subtab popped out dims (a click puts it
--- back); the Breakdown tab dims when both are out.
function Reports.DimTabs()
    local each = { accuracy = breakdownTabs.accuracy, odds = breakdownTabs.odds }
    for key, b in pairs(tabs) do if key ~= "accuracy" then each[key] = b end end
    Reports.pops.Dim(each)
    local b = tabs.accuracy
    if not b then return end
    local out = Reports.pops.IsOut("accuracy") and Reports.pops.IsOut("odds")
    b:SetAlpha(out and 0.45 or 1)
    b.poppedOut = out or nil
    if not rawget(b, "popHooked") then
        b.popHooked = true
        b:HookScript("OnEnter", function(self)
            if not rawget(self, "poppedOut") then return end
            if not GameTooltip:IsOwned(self) then
                W.TipOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(TITLES.accuracy, 1, 1, 1)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("(popped out) Overview and Odds are in windows of their own: click to put one back here.",
                0.5, 0.8, 1, true)
            GameTooltip:Show()
        end)
    end
end

--- Shows the window on a view ("odds": the Breakdown's Odds); a tab in its own window comes to the front there.
function Reports.ShowView(key)
    -- (A Competition tab before 0.4.22: the Sales tab's Competition subtab.)
    if key == "competition" then key, Reports.salesTab = "materials", "competition" end
    if not TITLES[key] then return end
    if Reports.pops.IsOut(key) then Reports.pops.frames[key]:Raise() return end
    ensure()
    Reports.view = key
    saved().view = key
    if BREAKDOWN[key] then
        Reports.breakdownTab = key
        saved().breakdownTab = key
    end
    if f:IsShown() then Reports.Refresh() else f.UserShow() end
end

--- Opens the window again if it was open the last time.
function Reports.Restore()
    local s = ns.db.windows.reports
    if not (s and s.open) then return end
    ensure()
    f:Show()
end

for _, e in ipairs({ "SALVAGER_LEDGER", "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS", "SALVAGER_GOLD",
    "SALVAGER_COMPETITION", "SALVAGER_LISTINGS" }) do
    ns.On(e, function() Reports.Refresh() end)
end
