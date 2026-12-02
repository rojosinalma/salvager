-- Salvager: the Ledger window. A window of its own (move it, resize it), with two views:
--   Sales:     your auctions, every material sale with its profit against what the materials cost you, and who
--              undercuts you.
--   Purchases: every item bought, and under it what it was disenchanted into; what waits in the mail; the batch.
-- (The Odds moved to the Reports in 0.3.148: OddsWindow.lua; the Accuracy on 2026-11-29, SDD 147.)
local _, ns = ...

local Ledger, Data, W = ns.Ledger, ns.Data, ns.Widgets

local Window = { view = "sales" }
ns.LedgerWindow = Window

local GREY, GOLD, GREEN, RED = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040"
-- A plain value has a colour code of its own: the client's reused font string draws a plain text in the colour of the
-- text it had before (SDD 132h). A table's plain cell gets its white in Tables.lua (SDD 142c); white() is for a 0
-- that is also drawn outside a table.
local WHITE = "|cffffffff"
local function white(t) return WHITE .. t .. "|r" end
-- The Sales tables' money columns (item 12 of 2026-11-28): each title says whether it is one unit's or the row's.
local PRICE_EACH = { "Price each", 64, kind = "raw", help = { "Price each", "The price of one unit, before the auction "
    .. "house cut: the price it was posted at (a sale: its amount over its units, all sold at that one price)." } }
local PRICE_TOTAL = { "Price total", 76, kind = "calculated",
    formula = "Price each × the units of the row; on a heading or the totals the sum of its rows.",
    help = { "Price total", "Price each times the units of the row, before the cut: what the buyer pays." } }
local YOU_GET = { "Net you get", 76, key = "You get", kind = "calculated",
    formula = "Price total × (1 - the auction house cut).",
    help = { "Net you get", "Price total after the auction house cut: the money that comes by mail for every unit "
        .. "of the row." } }
local COST = { "Cost total", 84, key = "Cost", kind = "calculated",
    formula = "An open auction: Avg cost each of the material (what its known-cost units cost you / those units) × the "
        .. "units. A sale: each unit's share of the purchase price (PP) of the gear it came from, summed over the "
        .. "row's units. A heading or the totals: the sum of its rows.",
    help = { "Cost total", "What every unit of the row cost you: their share of what you "
    .. "paid for the gear they came from.", "\"+3?\" = 3 units with no recorded cost, left out of the cost and the "
    .. "profit." } }
local PROFIT_TOTAL = { "Actual profit total", 76, key = "Profit total", kind = "calculated",
    formula = "Net you get - Cost total, of the units with a known cost (an expired or cancelled auction: minus the "
        .. "deposit kept; a heading or the totals: the sum of its rows).",
    help = { "Actual profit total", "Net you get minus Cost total: "
    .. "what you get after the cut minus what "
    .. "the materials cost you, for every unit of the row with a known cost.", "\"+3?\" in Cost total = 3 units with no "
    .. "recorded cost, left out.", "An auction that expired or was cancelled shows the deposit the auction house kept, "
    .. "as a loss." } }
local PROFIT_EACH = { "Avg actual profit each", 64, key = "Profit each", kind = "average",
    formula = "Actual profit total / the units of the row with a known cost.",
    help = { "Avg actual profit each", "Actual profit total divided "
    .. "by the units with a "
    .. "known cost: what one unit made, on average over the row.", "Empty for an auction that expired or was "
    .. "cancelled: no unit sold." } }
-- The Open auctions table's own profit columns: not sold yet, so expected, never "actual" (values audit 14). The
-- keys of the Actual ones, so a saved column choice and sort of the table stay.
local EXP_PROFIT_TOTAL = { "Expected profit total", 76, key = "Profit total", kind = "estimate",
    formula = "Net you get - Cost total: Price total × (1 - the auction house cut) - Avg cost each of the material × "
        .. "the units, if it all sells at its price.",
    help = { "Expected profit total", "What the auction is expected to make if it all sells at its price: Net you get "
    .. "minus Cost total. Grey: not sold yet.", "Empty where the material has no known cost." } }
local EXP_PROFIT_EACH = { "Avg expected profit each", 64, key = "Profit each", kind = "estimate",
    formula = "Expected profit total / the units of the auction.",
    help = { "Avg expected profit each", "Expected profit total divided by the units of the auction: what one unit "
    .. "is expected to make, on average over the auction." } }
local INDENT = 22
-- The longest countdown (an auction runs up to 48 hours): the Time columns keep this width while they count.
local COUNTDOWN_MAX = "00:00:00"

local EDV_FORMULA = "As the Scan tab computed it when you bought: the sum over the materials the gear can give of "
    .. "(Result rate × Avg units × price each × sell price ratio × (1 - the auction house cut) - deposits lost), at the "
    .. "prices of that moment. A heading or the totals: the sum of its pieces that have one."
local EMV_FORMULA = "The sum over the materials the disenchant gave of (units × price each at the moment you "
    .. "disenchanted × (1 - the auction house cut)). A heading or the totals: the sum of its pieces."
local PP_SUM = "On a heading or the totals: the total of its pieces."

local COLUMNS = {
    purchases = { { "Gear", 220, kind = "raw" },
        W.ItemLevelColumn("The gear's item level, as the Scan tab judged it when you bought (a heading of several "
            .. "pieces: theirs when they all have the same)."),
        { "Bought", 82, kind = "raw", help = ns.TimeHelp("Bought", "When you "
        .. "bought it.") }, { "Purchase price (PP)", 84, key = "Paid", kind = "raw", help = { "Purchase price (PP)",
            "What you paid for it: its buyout.", PP_SUM, "\"+1?\" on a heading: 1 piece with no recorded purchase price, "
            .. "left out of PP and EMP." } },
        { "Expected disenchant value (EDV)", 84, key = "Avg value", kind = "estimate", formula = EDV_FORMULA,
            help = { "Expected disenchant value (EDV)", "The "
            .. "expected disenchant value the Scan tab showed when you bought: the average over many pieces at the "
            .. "prices of that moment, after the auction house cut. One disenchant gives one of its outcomes, not this." } },
        { "Expected materials value (EMV)", 96, key = "Disenchant value", kind = "estimate", formula = EMV_FORMULA,
            help = { "Expected materials value (EMV)", "The "
            .. "market value of the materials you got, at the prices of the moment you disenchanted, after the auction "
            .. "house cut: expected, they are not sold yet." } },
        { "Expected materials profit (EMP)", 84, key = "Profit", kind = "estimate",
            formula = "EMV - PP. A heading: the sum, of its disenchanted pieces with a recorded purchase price (\"+1?\" "
                .. "in PP: 1 piece with none, left out of PP and EMP).",
            help = { "Expected materials profit (EMP)", "EMV - PP: the "
            .. "expected materials value minus the purchase price." } } },
    -- The Purchases view's second subtab: what waits in the mail.
    waiting = { { "Gear", 220, kind = "raw" },
        W.ItemLevelColumn("The gear's item level, as the Scan tab judged it when you bought."),
        { "Bought", 82, kind = "raw", help = ns.TimeHelp("Bought", "When you bought it.") }, { "Purchase price "
            .. "(PP)", 84, key = "Paid", kind = "raw", help = { "Purchase price (PP)", "What you paid for it: its buyout.",
            PP_SUM } },
        { "Expected disenchant value (EDV)", 84, key = "Avg value", kind = "estimate", formula = EDV_FORMULA,
            help = { "Expected disenchant value (EDV)", "The "
            .. "expected disenchant value the Scan tab showed when you bought: the average over many pieces at the "
            .. "prices of that moment, after the auction house cut." } } },
    -- The Purchases view's third subtab: the current batch (SDD 107).
    batch = { { "Gear", 220, kind = "raw" },
        W.ItemLevelColumn("The gear's item level, as the Scan tab judged it when you bought (or as it was "
            .. "disenchanted)."),
        { "Purchase price (PP)", 84, key = "Paid", kind = "raw", help = { "Purchase price (PP)", "What you paid for it: "
            .. "its buyout.", PP_SUM } },
        { "Expected disenchant value (EDV)", 84, key = "Avg value (EV)", kind = "estimate", formula = EDV_FORMULA,
            help = { "Expected disenchant value (EDV)", "The expected "
            .. "disenchant value the Scan tab showed when you bought: the average over many pieces at the prices of that moment, after the "
            .. "auction house cut. On a heading or the totals: the sum of averages, an average too." } },
        { "Expected profit (EP)", 84, key = "Profit", sub = "low - avg - high", stack = true, kind = "estimate",
            formula = "EDV - PP; low and high: the pessimistic and optimistic outcome the Scan tab showed (what 9 in 10 "
                .. "and 1 in 10 disenchants reach) - PP. A heading or the totals: the sum of EDV - PP, of the pieces that "
                .. "have both (a grey ?: some left out, its hover says how many).",
            help = { "Expected profit (EP): pessimistic - "
            .. "average - optimistic",
            "Before the disenchant: what one disenchant is expected to make against the purchase price (PP), as the Scan tab "
                .. "showed it when you bought "
            .. "(9 in 10 give the first or more, the middle is the average over many pieces, 1 in 10 gives the last "
            .. "or more). Gear bought before 0.4.0 has no saved range: its first and last show \"-\", no estimate "
            .. "stands in. Gear with one possible outcome: that value alone.",
            "A disenchanted piece keeps what it showed. A heading and the totals: the average profit alone (EDV - PP; "
            .. "summed: an average too)." } },
        { "Materials", 120, key = "Materials got", kind = "raw", help = { "Materials", "What the disenchant gave: each "
            .. "material and its units. Grey \"not disenchanted yet\": "
            .. "not known until you disenchant it." } },
        { "Expected materials value (EMV)", 96, key = "Disenchant value (DV)", kind = "estimate", formula = EMV_FORMULA,
            help = { "Expected materials value (EMV)", "The "
            .. "market value of the materials you got, at the prices of the moment you disenchanted, after the auction "
            .. "house cut: expected, they are not sold yet." } },
        { "Expected materials deviation (EDV/EMV %)", 46, key = "DV/EV %", kind = "estimate",
            formula = "(EMV - EDV) / EDV × 100. A heading or the totals: (the sum of EMV - the sum of EDV) / the sum of "
                .. "EDV, of the disenchanted pieces with an EDV.",
            help = { "Expected materials deviation (EDV/EMV "
            .. "%)", "(EMV - EDV) / EDV: the "
            .. "difference between the expected materials value (EMV) and the expected disenchant value (EDV), in "
            .. "percent of the EDV: the luck of the disenchant (or material rates that are not what the addon assumes). On the "
                .. "totals: of the disenchanted pieces only.", "Not the same measure: EMV is units x price x 0.95 (the "
                .. "cut); EDV also has the sell price ratio and takes off the deposits lost per unit, so an average "
                .. "result reads a few percent (about 0 to 2%) off 0." } },
        { "Expected materials profit (EMP)", 84, key = "Profit so far", kind = "estimate",
            formula = "EMV - PP. A heading or the totals: the sum, of the disenchanted pieces with a recorded purchase "
                .. "price.",
            help = { "Expected materials profit (EMP)", "EMV - PP: "
            .. "what the disenchant "
            .. "is expected to make, before the materials sell. On the totals: of the disenchanted pieces only." } },
        { "Calculated not posted yet", 120, key = "Not posted yet", kind = "calculated",
            formula = "The units the disenchant gave - the units your posts, sales and what you no longer hold took from "
                .. "it, first in, first out over the disenchants of each material. A heading or the totals: the sum of "
                .. "the units.",
            help = { "Calculated not posted yet", "The materials of this disenchant you have not posted "
            .. "yet. Your posts, sales and what you hold take them, first in, first out. When none is left, the gear "
            .. "leaves the batch." } },
        { "Expected value", 84, key = "Value now", kind = "estimate",
            formula = "The sum over the materials not posted yet of units × (price each now × sell price ratio × (1 - the "
                .. "auction house cut) - deposits lost per unit). A heading or the totals: the sum of its pieces.",
            help = { "Expected value", "The materials not posted yet (real units, not an "
            .. "average) at what one unit is expected to be worth now: price × sell price ratio, after the cut, less the deposits "
            .. "lost." } } },
    -- The Sales view is two tables: your auctions, and the sales already paid.
    listed = { { "Material", 150, kind = "raw" }, { "Status", 110, kind = "raw" },
        { "Time left", 62, sample = COUNTDOWN_MAX, key = "Time", kind = "raw", help = { "Time left",
            "A sold auction: the time until its money arrives by mail. "
            .. "An auction still for sale: the time until it ends. It counts down from the last time the addon read "
            .. "your auctions (see \"as of\" above).", "Where the game gives no seconds: its band (\"2 h - 12 h\")." } },
        PRICE_EACH, PRICE_TOTAL, YOU_GET, COST, EXP_PROFIT_TOTAL, EXP_PROFIT_EACH },
    history = { { "Material", 150, kind = "raw" },
        { "Sold", 110, kind = "raw", help = ns.TimeHelp("Sold", "When it sold (an auction that expired or was "
            .. "cancelled: when that was). Grouped by date: the time of day.") },
        { "Collected", 110, kind = "raw", help = ns.TimeHelp("Collected", "When you took the money of this sale from "
            .. "the mail. \"collected unseen\": its mail was gone when you opened the mailbox, taken without the addon seeing "
            .. "the take. \"not seen in 30 days\": its take was never seen, and the sale was closed after 30 days.") },
        COST, PRICE_TOTAL, PRICE_EACH, PROFIT_TOTAL, PROFIT_EACH },
    -- The Sales view's third subtab: who undercuts you (SDD 109).
    competition = { { "Name", 150, kind = "raw", help = { "Name", "The seller whose listing was under the price of one "
            .. "of your auctions of that material, as the auction house names them. A seller the client gave no name for is left "
            .. "out. Click a row for each time it was seen, newest first." } },
        { "Times seen", 60, kind = "raw", help = { "Times seen", "How many times a search found a price line of theirs "
            .. "under one of your auctions: once per line, not again while the line stays the same. All time." } },
        { "Last seen", 82, kind = "raw", help = ns.TimeHelp("Last seen", "The last time a search found them under you.") },
        { "Materials", 120, kind = "raw", help = { "Materials", "Which of your materials they undercut, the most often "
            .. "first." } },
        { "Median gap", 76, key = "Typical gap", kind = "average",
            formula = "The median, over the times seen, of (your price each - their price each).",
            help = { "Median gap", "How far under your price their price each was: the median, in coins.", "- on a row "
                .. "of more than one material: coins of different materials do not compare (Median gap % does)." } },
        { "Median gap %", 50, key = "Typical gap %", kind = "average",
            formula = "The median, over the times seen, of (your price each - their price each) / your price each × 100.",
            help = { "Median gap %", "The same in percent of your price each." } },
        { "Lowest price each", 76, key = "Lowest price seen", kind = "raw", help = { "Lowest price each", "The lowest "
            .. "price each of theirs seen under your price (the material is in the row's tooltip).", "- on a row of "
            .. "more than one material: prices of different materials do not compare." } },
        { "Calculated profit lost to them", 84, key = "Profit lost to them", kind = "calculated",
            formula = "The sum of: the cancel fees and deposits of your undercut auctions you cancelled, the deposits of "
                .. "the reposts, and (your first price each - the price each your reposted units sold at) × those units; "
                .. "each split evenly over the sellers that were under you then.",
            help = { "Calculated profit lost to them", "What their undercuts cost you: the "
            .. "cancel fees and deposits of your undercut auctions you cancelled, the deposits of the reposts, and "
            .. "the lower price your reposted units sold at against your first price. Split evenly when several "
            .. "were under you. Units not sold yet are not in it." } } },
    paid = { { "Material", 150, kind = "raw" },
        { "Sold", 110, kind = "raw", help = ns.TimeHelp("Sold", "When it sold. Grouped by date: the time of day.") },
        { "Time left", 62, sample = COUNTDOWN_MAX, key = "Time", kind = "raw", help = { "Time left",
            "The time until the money of this sale arrives by mail.",
            "\"in the mail\": its money is due: take it from the mailbox.",
            "\"collected\": you took its money (shown here for 12 hours, then in History only).",
            "\"collected unseen\": its mail was gone when you opened the mailbox: taken without the addon seeing the "
                .. "take (the mailbox closed before the take showed, or another computer)." } },
        COST, PRICE_TOTAL, PRICE_EACH, PROFIT_TOTAL, PROFIT_EACH },
}

Window.COLUMNS = COLUMNS   -- (the specs read the titles)

local f, list, summary, tabs = nil, nil, nil, {}
local checkButton, cancelButton, autoButton, cancelSelButton
local salesParts = {}   -- title, table, title, table of the Sales view
local purchaseControls = {} -- the Purchases view's search box and filters
local salesTabs = {}    -- the Sales view's subtabs: auctions, history
local purchaseTabs = {} -- the Purchases view's subtabs: all purchases, not picked up
local bagLabel, bagArea -- the Purchases view's bag space, in the footer

--- A filter set as every view keeps it: gear types, qualities, item level bands left out, Salvager
--- ("all" | "with" | "without"), and the closed headings. Missing parts are filled in.
local function filterSet(x)
    x.classes = x.classes or { [Data.CLASS_ARMOR] = true, [Data.CLASS_WEAPON] = true }
    x.qualities = x.qualities or { [2] = true, [3] = true, [4] = true }
    x.bandsOff = x.bandsOff or {}
    x.salvager = x.salvager or "all"
    x.collapsed = x.collapsed or {}
    return x
end
Window.FilterSet = filterSet

--- Does a thing of this gear type, quality, item level (and Salvager) pass the filter? Unknown parts pass.
-- The Purchases view's search and filters (in the window's saved data): text in the item's name, gear types,
-- qualities, item level bands left out.
local function purchaseFilter()
    ns.db.windows.ledger = ns.db.windows.ledger or {}
    local saved = ns.db.windows.ledger
    saved.purchaseFilter = saved.purchaseFilter or {}
    local x = filterSet(saved.purchaseFilter)
    x.open = x.open or {}
    -- Show: "all" gear, only the "done" (disenchanted) or only the "waiting" (not disenchanted). The check box
    -- "Not disenchanted" before 0.3.136 kept its untick as hideWaiting.
    if x.hideWaiting then x.show, x.hideWaiting = "done", nil end
    if x.show ~= "done" and x.show ~= "waiting" then x.show = "all" end
    return x
end
Window.PurchaseFilter = purchaseFilter   -- (the specs set its search)
Window.PurchaseFilter = purchaseFilter

local function filterPasses(x, classID, quality, ilvl, salvager)
    if classID and not x.classes[classID] then return false end
    if quality and not x.qualities[quality] then return false end
    if x.salvager == "with" and salvager == false then return false end
    if x.salvager == "without" and salvager == true then return false end
    if ilvl then
        for _, b in ipairs(ns.LevelBands()) do
            if ilvl <= b.up then return not x.bandsOff[b.up] end
        end
    end
    return true
end
Window.FilterPasses = filterPasses

--- The filters every view has: Gear, Quality, Bands (and Salvager with `salvager`), each with its label at its
--- left, added to `bar` (a Widgets.Bar of filters). `changed()` runs after each change.
--- @return table controls  the dropdowns (Update them on refresh)
local function filterRow(bar, x, changed, salvager)
    local controls = {}
    local function setOf(tbl, invert, all)
        return function(key) if invert then return not tbl[key] end return tbl[key] and true or false end,
            function(key, on)
                if invert then tbl[key] = (not on) or nil else tbl[key] = on or nil end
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
    local function add(label, width, drop, help)
        bar:AddFilter(label, drop, width, help)
        controls[#controls + 1] = drop
    end
    local gGet, gSet = setOf(x.classes, false, { Data.CLASS_ARMOR, Data.CLASS_WEAPON })
    add("Gear", 100, W.Dropdown(bar, 100, { { Data.CLASS_ARMOR, "Armor" }, { Data.CLASS_WEAPON, "Weapons" } }, gGet,
        gSet, "Which gear types show.", "Gear", allOr), "Armor, weapons, or both.")
    local qGet, qSet = setOf(x.qualities, false, { 2, 3, 4 })
    add("Quality", 140, W.Dropdown(bar, 140, { { 2, "|cff1eff00Uncommon|r" }, { 3, "|cff0070ddRare|r" },
        { 4, "|cffa335eeEpic|r" } }, qGet, qSet, "Which qualities show.", "Quality", allOr), "Uncommon, Rare, Epic.")
    local bandOptions, bandKeys = {}, {}
    for _, b in ipairs(ns.LevelBands()) do
        bandOptions[#bandOptions + 1] = { b.up, b.label }
        bandKeys[#bandKeys + 1] = b.up
    end
    local bGet, bSet = setOf(x.bandsOff, true, bandKeys)
    add("Bands", 120, W.Dropdown(bar, 120, bandOptions, bGet, bSet, "Which item level bands show.", "Bands",
        function(names, total)
            if #names == total then return "All" end
            if #names > 2 then return #names .. " bands" end   -- (three names did not fit, 0.3.151)
            return table.concat(names, ", ")
        end), "Item level bands: a band is a range of item levels that disenchants into the same materials.")
    if salvager then
        local drop
        drop = W.Dropdown(bar, 100, { { "all", "All" }, { "with", "With it" }, { "without", "Without it" } },
            function(key) return x.salvager == key end,
            function(key)
                x.salvager = key
                drop:Close()
                changed()
                        end, "Disenchants with the Arcane Salvager's bonus, without it, or all.", "Filter salvager results", nil, true)
        add("Filter salvager results", 100, drop, "Disenchants with the Arcane Salvager's bonus, without it, or all.")
    end
    return controls
end
Window.FilterRow = filterRow

local function when(t) return (t and t > 0) and ns.Util.FormatDateTime(t) or "-" end
local function money(c) return c and ns.Money(c, "column") or "-" end
--- One unit's share of `total` over `n` units, rounded to the copper.
local function each(total, n) return math.floor(total / n + 0.5) end
local function itemName(itemID, link)
    return link or (ns.GetItemInfo(itemID)) or ("item " .. tostring(itemID))
end
local function note(text) return { cells = { GREY .. text .. "|r" }, span = true } end

--- A signed number's color (UI.md Tables 7): green when it is good (more than planned, a gain), red when it is
--- bad, none at 0; the sign says it too.
local function tone(n) return n > 0 and GREEN or n < 0 and RED or "" end
local function toned(n, text) return n ~= 0 and (tone(n) .. text .. "|r") or white(text) end

--- "+5%", "-3%": how far `part` is from `whole`, green above, red below.
local function share(part, whole)
    if not whole or whole == 0 then return GREY .. "-|r" end
    local pct = math.floor((part - whole) / whole * 100 + 0.5)
    return toned(pct, (pct > 0 and "+" or "") .. pct .. "%")
end

--- An amount with its sign, green when it gains, red when it loses (Expected profit).
local function gap(c)
    c = math.floor(c + 0.5)
    return toned(c, (c > 0 and "+" or "") .. ns.Money(c, "column"))
end
--- A profit or a sum of gold: the same, "" when there is none (UI.md Tables 7: "+" and green, "-" and red, 0 plain).
local function signed(c)
    if not c then return "" end
    -- (Built in one go, not through gap/toned: the Sales history draws thousands of them; 2x slower that way.)
    c = math.floor(c + 0.5)
    return (c > 0 and GREEN or c < 0 and RED or WHITE) .. (c > 0 and "+" or "") .. ns.Money(c, "column") .. "|r"
end


------------------------------------------------------------------ rows

--- Purchases: one row per item, its materials indented under it.

--- The Purchases view's order: { col, desc }, by Profit (the 7th column), the highest first, until a title
--- is clicked. (`v` 2: the columns since Item level is the second; an older saved column is one further right.)
function Window.PurchaseSort()
    local x = purchaseFilter()
    if type(x.sort) ~= "table" then x.sort = { col = 7, desc = true, v = 2 } end
    if x.sort.v ~= 2 then
        if tonumber(x.sort.col) and x.sort.col >= 2 then x.sort.col = x.sort.col + 1 end
        x.sort.v = 2
    end
    -- (A click on a title saves the column's key, Widgets.SortClick: its index here.)
    if x.sort.key ~= nil then
        for i, col in ipairs(COLUMNS.purchases) do if W.ColumnKey(col) == x.sort.key or col[1] == x.sort.key then x.sort.col = i end end
    end
    if not tonumber(x.sort.col) then x.sort.col, x.sort.desc = 7, true end
    return x.sort
end

--- An entry's gear type, quality and item level: from its record, else from its link.
local function describeEntry(e)
    local classID = e.classID or (e.itemID and ns.ClassOf(e.itemID))
    local quality = e.quality or (e.link and ns.QualityOf(e.link)) or (e.itemID and ns.Items.Quality(e.itemID))
    local ilvl = e.ilvl or e.band or (e.link and ns.ItemLevelOf(e.link))
    return classID, quality, ilvl
end

local function passes(e, x, search)
    if x.show == "done" and not e.done then return false end
    if x.show == "waiting" and e.done then return false end
    local classID, quality, ilvl = describeEntry(e)
    if not filterPasses(x, classID, quality, ilvl) then return false end
    if search ~= "" then
        local name = (e.link and e.link:match("%[(.-)%]")) or (ns.GetItemInfo(e.itemID)) or ""
        if not name:lower():find(search, 1, true) then return false end
    end
    return true
end

--- Totals of a list of History entries: count, paid (known), expected, and for the disenchanted ones what they
--- gave and the result.
local function totalsOf(entries)
    local t = { n = #entries, paid = 0, known = 0, expected = 0, valued = 0, got = 0, done = 0, result = 0,
        resultKnown = 0 }
    for _, e in ipairs(entries) do
        if e.paid then t.paid, t.known = t.paid + e.paid, t.known + 1 end
        if e.expected then t.expected, t.valued = t.expected + e.expected, t.valued + 1 end
        if e.done then t.got, t.done = t.got + (e.got or 0), t.done + 1 end
        if e.result then t.result, t.resultKnown = t.result + e.result, t.resultKnown + 1 end
    end
    return t
end

local function pieces(n) return n .. (n == 1 and " piece" or " pieces") end
--- A heading's PP that leaves out pieces with no recorded purchase price: " +1?" (grey, as the Sales tables' Cost).
local function unrecorded(n) return n > 0 and (GREY .. " +" .. n .. "?|r") or "" end

--- An expected disenchant value when bought (SDD NEXT): nil (none was saved) is a grey "-"; no stand-in.
local function edv(c) return c and ns.Money(c, "column") or (GREY .. "-|r") end
--- The EDV of a sum of `n` pieces, `valued` of them with a saved value: their sum, a grey "-" where none.
local function edvSum(sum, valued) return valued > 0 and ns.Money(sum, "column") or (GREY .. "-|r") end
--- What a heading's hover says where not all its `n` pieces had a value saved when bought (SDD NEXT); nil else.
function Window.SavedNote(valued, n)
    if valued >= n then return nil end
    return string.format("Expected disenchant value (EDV): %d of %s had a value saved when bought; the sum is of "
        .. "those, the others show \"-\" (the value at the disenchant does not stand in).", valued, pieces(n))
end

--- Is a filter of the Purchases view narrowing the list (the search, Gear, Quality, Bands)?
local function narrowed(x, search)
    if search ~= "" or next(x.bandsOff) then return true end
    if not (x.classes[Data.CLASS_ARMOR] and x.classes[Data.CLASS_WEAPON]) then return true end
    return not (x.qualities[2] and x.qualities[3] and x.qualities[4])
end

--- One row per item name of `list` (in the order of the column picked), each opening to its purchases with what
--- they gave; `scope` keeps its open state apart from the same item under another heading.
local function itemRows(rows, entries, x, scope, indent)
    local groups, order = {}, {}
    for _, e in ipairs(entries) do
        local key = tostring(e.itemID)
        local g = groups[key]
        if not g then
            g = { itemID = e.itemID, link = e.link, entries = {}, paid = 0, known = 0, expected = 0, valued = 0, got = 0,
                done = 0, result = 0, resultN = 0, salvager = 0, at = e.boughtAt or e.t }
            groups[key] = g
            order[#order + 1] = g
        end
        g.entries[#g.entries + 1] = e
        if e.paid then g.paid, g.known = g.paid + e.paid, g.known + 1 end
        if e.expected then g.expected, g.valued = g.expected + e.expected, g.valued + 1 end
        if e.done then g.got, g.done = g.got + (e.got or 0), g.done + 1 end
        if e.result then g.result, g.resultN = g.result + e.result, g.resultN + 1 end
        -- Bought: the newest purchase time (a disenchant's own time is not one, values audit 15d).
        local at = e.boughtAt or (not e.done and e.t) or nil
        if at and at > 0 and at > (g.last or 0) then g.last = at end
        if e.salvager then g.salvager = g.salvager + 1 end
        -- (The item's level on its heading: its pieces' when they all have the same.)
        local lvl = ns.GearLevel(e)
        if #g.entries == 1 then g.ilvl = lvl elseif g.ilvl ~= lvl then g.ilvl = nil end
    end
    -- Items in the order of the column picked (a click on its title), the best profit first by default.
    -- The purchases under an item keep their own order (newest first).
    local sort = Window.PurchaseSort()
    local keyOf = {
        function(g) return (itemName(g.itemID, g.link):match("%[(.-)%]") or itemName(g.itemID, g.link)):lower() end,
        function(g) return g.ilvl or -math.huge end,
        function(g) return g.last or g.at or 0 end,   -- (no purchase time: its disenchant's, for the order only)
        function(g) return g.known > 0 and g.paid or -math.huge end,
        function(g) return g.valued > 0 and g.expected or -math.huge end,
        function(g) return g.done > 0 and g.got or -math.huge end,
        function(g) return g.resultN > 0 and g.result or -math.huge end,
    }
    local key = keyOf[sort.col] or keyOf[7]
    for i, g in ipairs(order) do g.index = i end
    table.sort(order, function(a, b)
        local ka, kb = key(a), key(b)
        if ka == kb then return a.index < b.index end
        if sort.desc then return ka > kb end
        return ka < kb
    end)
    for _, g in ipairs(order) do
        local n = #g.entries
        local head = {
            itemID = g.itemID, link = g.link, indent = indent,
            cells = {
                itemName(g.itemID, g.link) .. GREY .. "  x" .. n .. "|r"
                    .. (g.salvager > 0 and ("  |cff9370db[Salvager " .. g.salvager .. "]|r") or ""),
                g.ilvl and tostring(g.ilvl) or "", g.last and when(g.last) or (GREY .. "-|r"),
                g.known > 0 and (ns.Money(g.paid, "column") .. unrecorded(n - g.known)) or (GREY .. "not recorded|r"),
                edvSum(g.expected, g.valued), g.done > 0 and money(g.got) or (GREY .. "not disenchanted|r"),
                g.resultN > 0 and signed(g.result) or (GREY .. "-|r"),
            },
            hover = Window.SavedNote(g.valued, n),
        }
        rows[#rows + 1] = head
        -- A heading that opens and closes (ns.HeadingToggle); it starts closed.
        if ns.HeadingToggle(head, x.open, scope .. ":" .. tostring(g.itemID), function() Window.Refresh() end, true) then
            for _, e in ipairs(g.entries) do
                local gave = {}
                for _, m in ipairs(e.mats or {}) do gave[#gave + 1] = m.qty .. "x " .. ns.MaterialName(m.id) end
                local what = e.done and table.concat(gave, ", ")
                    or (GREY .. (ns.NoDisenchant(e.itemID) and "cannot be disenchanted" or "not disenchanted") .. "|r")
                rows[#rows + 1] = {
                    indent = indent + INDENT, link = e.link,
                    cells = { what .. (e.salvager and "  |cff9370db[Salvager]|r" or ""), ns.GearLevelText(e),
                        when(e.boughtAt or (not e.done and e.t) or nil),
                        e.paid and ns.Money(e.paid, "column") or (GREY .. "not recorded|r"), edv(e.expected),
                        e.done and money(e.got) or "", signed(e.result) },
                }
            end
        end
    end
end

--- Every piece of gear bought (SDD 107): a heading per day it was bought (newest first) with its totals, under it
--- a heading per status (Not disenchanted first: what you act on, then Disenchanted) with theirs, and under those
--- one row per item name that opens to each purchase with what it gave. The search, the filters and Show pick
--- what is in it; every heading opens and closes, remembered.
function Window.PurchaseRows()
    local x = purchaseFilter()
    local search = (x.search or ""):lower()
    local all = Ledger.History(ns.db.ledger)
    local days, order = {}, {}
    -- Min disenchants (SDD 171): a purchase stays when its gear has at least that many of your disenchants, all time
    -- (a row is one purchase, so the count is its gear's); the headings sum the purchases shown.
    local min, ofGear, gone, hidden = ns.MinDisenchants(), ns.DisenchantCounts().items, {}, 0
    local function kept(e)
        if ns.MinDe.Passes(ofGear[e.itemID] or 0, min) then return true end
        if not gone[e.itemID or 0] then gone[e.itemID or 0], hidden = true, hidden + 1 end
        return false
    end
    for _, e in ipairs(all) do
        if passes(e, x, search) and kept(e) then
            local t = e.boughtAt or e.t or 0
            local key = ns.Util.FormatDate(t)
            local d = days[key]
            if not d then
                d = { key = key, t = t, all = {}, waiting = {}, done = {} }
                days[key] = d
                order[#order + 1] = d
            end
            d.all[#d.all + 1] = e
            table.insert(e.done and d.done or d.waiting, e)
        end
    end
    table.sort(order, function(a, b) return a.key > b.key end)
    local rows = {}
    local function refresh() Window.Refresh() end
    for _, d in ipairs(order) do
        local t = totalsOf(d.all)
        local head = { group = true, cells = { GOLD .. ns.Util.FormatDate(d.t) .. "|r" .. GREY .. "  " .. pieces(t.n) .. "|r",
            "", "", t.known > 0 and (ns.Money(t.paid, "column") .. unrecorded(t.n - t.known)) or (GREY .. "not recorded|r"),
            edvSum(t.expected, t.valued),
            t.done > 0 and money(t.got) or "", t.resultKnown > 0 and signed(t.result) or "" },
            tip = { ns.Util.FormatDate(d.t), "The gear you bought this day: how many pieces, their purchase price (PP) and expected "
                .. "disenchant value (EDV); the expected materials value (EMV) and profit (EMP) for the pieces disenchanted so "
                    .. "far (EMP: of those with a recorded purchase price; \"+1?\" in PP: 1 piece with none). Click to "
                .. "open or close. Days in "
                .. ns.TimesName() .. "." } }
        head.tip[#head.tip + 1] = Window.SavedNote(t.valued, t.n)
        ns.MinDe.NoteRow(head, nil, min, hidden)
        rows[#rows + 1] = head
        if ns.HeadingToggle(head, x.collapsed, "d" .. d.key, refresh) then
            for _, st in ipairs({ { "waiting", "Not disenchanted" }, { "done", "Disenchanted" } }) do
                local group = d[st[1]]
                if #group > 0 then
                    local s = totalsOf(group)
                    local sh = { group = true, indent = INDENT, cells = { st[2] .. GREY .. "  " .. pieces(s.n) .. "|r",
                        "", "", s.known > 0 and (ns.Money(s.paid, "column") .. unrecorded(s.n - s.known)) or (GREY .. "not recorded|r"),
                        edvSum(s.expected, s.valued),
                        st[1] == "done" and money(s.got) or "", (st[1] == "done" and s.resultKnown > 0) and signed(s.result)
                        or "" } }
                    local saved = Window.SavedNote(s.valued, s.n)
                    if saved then sh.tip = { st[2], saved } end
                    ns.MinDe.NoteRow(sh, st[2], min, hidden)
                    rows[#rows + 1] = sh
                    if ns.HeadingToggle(sh, x.collapsed, "s" .. d.key .. ":" .. st[1], refresh) then
                        itemRows(rows, group, x, d.key .. ":" .. st[1], 2 * INDENT)
                    end
                end
            end
        end
    end
    ns.MinDe.SetHidden("ledger.purchases", hidden)
    if #rows == 0 then
        -- Why it is empty, for the Show choice (UI.md Tables 6).
        local filtered = narrowed(x, search)
        local text
        if hidden > 0 then
            text = ns.MinDe.Empty("gear", min)
        elseif #all == 0 then
            text = "Nothing yet. Buy from the main window's Scan tab, or take your \"Auction won\" mail, then disenchant."
        elseif x.show == "done" then
            text = filtered and "No disenchanted gear matches the search and the filters."
                or "Nothing disenchanted yet: disenchant the gear you bought, or pick All gear in Show."
        elseif x.show == "waiting" then
            text = filtered and "No gear that is not disenchanted matches the search and the filters."
                or "Every piece of gear you bought is disenchanted. Pick All gear in Show to see it."
        else
            text = "No purchase matches the search and the filters."
        end
        rows[1] = note(text)
    end
    return rows
end

--- The Purchases view's subtab: "all" (every purchase), "mail" (not picked up) or "batch" (the current batch),
--- kept with the window.
local PURCHASE_TABS = { mail = true, batch = true }
function Window.PurchaseTab()
    local saved = ns.db.windows.ledger
    return (saved and PURCHASE_TABS[saved.purchaseTab]) and saved.purchaseTab or "all"
end

--- What you hold of an item, the bags and the bank; nil where the client does not say.
-- (Gear the player wears is not in the batch: SDD 107.)
local function held(id) return ns.HeldCount(id, true) end

--- The current batch (Ledger.Batch, SDD 107).
function Window.Batch() return Ledger.Batch(ns.db.ledger, ns.db.posted, held) end

--- "2x Soul Dust, 1x Greater Astral Essence": units of each material, the most valuable first.
local function matsText(units)
    local names = {}
    for id, n in pairs(units) do if n > 0 then names[#names + 1] = { id = id, n = n } end end
    table.sort(names, function(a, b)
        local va, vb = (ns.PriceOf(a.id) or 0), (ns.PriceOf(b.id) or 0)
        if va ~= vb then return va > vb end
        return a.id < b.id
    end)
    for i, m in ipairs(names) do names[i] = m.n .. "x " .. ns.MaterialName(m.id) end
    return table.concat(names, ", ")
end

--- The current batch (SDD 107): the gear you picked up and have not disenchanted (first: what you act on), then
--- the disenchants whose materials are not all posted, newest first, each under its status heading with totals,
--- and the batch's totals last: what it cost, what it was expected to make, what the disenchants gave so far
--- against what they were expected to give, and the materials still to post.
local NOT_YET, NONE, IN_MAIL = GREY .. "not disenchanted yet|r", GREY .. "-|r", GREY .. "in the mail|r"
local function ilvlText(ilvl) return ilvl and tostring(ilvl) or NONE end

-- The Current batch's columns (COLUMNS.batch), by name: the Disenchant panel shows some of them (SDD 112).
Window.BATCH_COLUMNS = COLUMNS.batch
Window.BATCH = { gear = 1, ilvl = 2, paid = 3, ev = 4, ep = 5, got = 6, dv = 7, dvev = 8, profit = 9, left = 10, now = 11 }

--- The expected profit of a piece as the Scan tab showed it when it was bought (pessimistic, average, optimistic,
--- SDD 116): `ev` its value then, `paid` its price, `j` what was saved with the purchase (lo, hi, q, cls, band, ilvl),
--- `band` = { quality, classID, band, salvager } where the piece is disenchanted. No range saved (a purchase from
--- before 0.4.0): the average between two dashes, on three lines as every range: no estimate stands in, and the rows
--- of the table keep one height (the user, 2026-12-02; SDD NEXT); the average alone where the gear has one possible
--- outcome (Ledger.OneOutcome). No value saved: three dashes.
local function profitRange(ev, paid, j, band)
    j = j or {}
    if ev and j.lo and j.hi then return ns.RangeText(j.lo - paid, ev - paid, j.hi - paid) end
    local quality, classID, up, salvager = j.q, j.cls, j.band or j.ilvl, nil
    if band then quality, classID, up, salvager = band.quality, band.classID, band.band, band.salvager end
    if ev and Ledger.OneOutcome(quality, classID, up, salvager) then return gap(ev - paid) end
    return ns.RangeText(nil, ev and (ev - paid) or nil, nil, nil, true)
end
Window.ProfitRange = profitRange   -- (the specs read it)

--- A row of the Current batch for a piece not disenchanted yet (an entry of Ledger.Batch's `waiting`): its cells in
--- the order of COLUMNS.batch, and its numbers (paid, ev). One builder for the Ledger and the Disenchant panel.
function Window.BatchWaitingRow(p)
    local ilvl = (p.j and p.j.ilvl) or (p.link and ns.ItemLevelOf(p.link)) or ns.db.ilvl[p.itemID]
    return { itemID = p.itemID, link = p.link, indent = INDENT, paid = p.each or 0, ev = p.ev or 0,
        hasPaid = p.each ~= nil, hasEv = p.ev ~= nil,
        cells = { itemName(p.itemID, p.link), ilvlText(ilvl), money(p.each), money(p.ev),
            profitRange(p.ev, p.each or 0, p.j),
            NOT_YET, NONE, NONE, NONE, NONE, NONE } }
end

--- A row of the Current batch for a purchase still in the mail (an entry of Ledger.Batch's `mail`): as one not
--- disenchanted yet, its materials cells "in the mail" (grey).
function Window.BatchMailRow(p)
    local row = Window.BatchWaitingRow(p)
    row.cells[6] = IN_MAIL
    return row
end

--- A row of the Current batch for a disenchant (an entry of Ledger.Batch's `done`): its cells in the order of
--- COLUMNS.batch, and its numbers (paid, ev, got = its Disenchant value, units not posted, now = their value now).
function Window.BatchDoneRow(x)
    local r = x.rec
    -- (The value when bought only: none saved is a grey "-", the piece left out of the EDV sums, SDD NEXT.)
    local ev, paid = r.evAtBuy, r.cost or 0
    local now = 0
    for id, n in pairs(x.left) do now = now + n * (ns.UnitValue(id) or 0) end
    now = math.floor(now + 0.5)
    return { itemID = r.itemID, link = r.link, indent = INDENT, paid = paid, ev = ev or 0, got = r.value or 0,
        units = x.units, now = now, hasPaid = r.costKnown and r.cost ~= nil, hasEv = ev ~= nil,
        -- (The Disenchant panel's sums of EDV, EP and EDV/EMV % read these: the pieces with a value saved when bought.)
        valued = ev and 1 or 0, evPaid = ev and paid or 0, evGot = ev and (r.value or 0) or 0,
        cells = { itemName(r.itemID, r.link) .. (r.salvager and "  |cff9370db[Salvager]|r" or ""),
            ilvlText(r.ilvl or r.band), money(paid), edv(ev), profitRange(ev, paid, r.judged, r),
            matsText(r.got or {}),
            money(r.value or 0), share(r.value or 0, ev), signed((r.value or 0) - paid), matsText(x.left),
            ns.Money(now, "column") } }
end

--- The sums of a group of the Current batch's rows (values audit 15a): each sum over the pieces that have its
--- values (a missing PP or EDV is left out, never 0c): PP, EDV, EP (EDV - PP, both known); of the disenchanted ones
--- EMV, EDV/EMV % (EDV known), EMP (PP known), units not posted and their value now. `*N` = how many are in it.
local function batchSum(rows)
    local t = { n = 0, paid = 0, paidN = 0, ev = 0, evN = 0, ep = 0, epN = 0, d = 0, got = 0, dEv = 0, dGot = 0, dEvN = 0,
        emp = 0, empN = 0, units = 0, now = 0 }
    for _, r in ipairs(rows) do
        t.n = t.n + 1
        if r.hasPaid ~= false then t.paid, t.paidN = t.paid + r.paid, t.paidN + 1 end
        if r.hasEv ~= false then t.ev, t.evN = t.ev + r.ev, t.evN + 1 end
        if r.hasPaid ~= false and r.hasEv ~= false then t.ep, t.epN = t.ep + r.ev - r.paid, t.epN + 1 end
        if r.got then
            t.d, t.got, t.units, t.now = t.d + 1, t.got + r.got, t.units + (r.units or 0), t.now + (r.now or 0)
            if r.hasEv ~= false then t.dEv, t.dGot, t.dEvN = t.dEv + r.ev, t.dGot + r.got, t.dEvN + 1 end
            if r.hasPaid ~= false then t.emp, t.empN = t.emp + r.got - r.paid, t.empN + 1 end
        end
    end
    return t
end
--- A sum that leaves pieces out: its text with a grey "?" (as the Mail heading's EDV); none in it: a grey "-".
local function partial(text, inIt, of)
    if inIt == 0 then return NONE end
    return inIt < of and (text .. GREY .. "?|r") or text
end
--- The hover lines of a batch sum that leaves pieces out: how many, and of what (values audit 15a).
local function leftOutLines(t)
    local out = {}
    local function line(n, of, what, cols)
        if n < of then out[#out + 1] = GREY .. "?|r " .. (of - n) .. " of " .. pieces(of) .. " " .. what .. ": left out "
            .. "of " .. cols .. "." end
    end
    line(t.paidN, t.n, "with no recorded purchase price (PP)", "PP, EP and EMP")
    line(t.evN, t.n, "with no expected disenchant value (EDV)", "EDV, EP and EDV/EMV %")
    return out
end
--- The cells of a batch heading or total in COLUMNS.batch's order, from batchSum; the disenchanted part where `t.d` > 0
--- (`total`: the batch's totals, its units and Expected value always shown).
local function batchCells(label, t, total)
    local function units(n) return n .. (n == 1 and " unit" or " units") end
    local d = t.d > 0
    local dash = total and NONE or ""
    return { label, "", partial(ns.Money(t.paid, "column"), t.paidN, t.n), partial(ns.Money(t.ev, "column"), t.evN, t.n),
        partial(gap(t.ep), t.epN, t.n), "", d and ns.Money(t.got, "column") or dash,
        d and partial(share(t.dGot, t.dEv), t.dEvN, t.d) or dash, d and partial(signed(t.emp), t.empN, t.d) or dash,
        (d or total) and units(t.units) or "", (d or total) and ns.Money(t.now, "column") or "" }
end

--- The cells of a batch total in COLUMNS.batch's order (Paid, EV, EP; DV, DV/EV %, Profit so far where `d.n` > 0):
--- the Disenchant panel's totals. The disenchanted pieces' EDV, EP and EDV/EMV % are of those with a value saved when
--- bought (`d.valued`, `d.evPaid`, `d.evGot`, SDD NEXT); without those fields every piece counts.
function Window.BatchTotals(label, w, d)
    local n = (w.n or 0) + d.n
    local valued = d.valued or d.n
    local evN = (w.n or 0) + valued
    local t = { n = n, paid = w.paid + d.paid, paidN = n, ev = w.ev + d.ev, evN = evN,
        ep = (w.ev + d.ev) - (w.paid + (d.evPaid or d.paid)), epN = evN, d = d.n, got = d.got, dEv = d.ev,
        dGot = d.evGot or d.got, dEvN = valued, emp = d.got - d.paid, empN = d.n, units = d.units or 0, now = d.now or 0 }
    return batchCells(label, t, true)
end

function Window.BatchRows()
    local b = Window.Batch()
    local rows = {}
    if #b.mail == 0 and #b.waiting == 0 and #b.done == 0 then
        rows[1] = note("Nothing pending: every purchase you made is picked up and disenchanted, and its materials are posted.")
        return rows
    end
    local mRows, wRows, dRows, allRows = {}, {}, {}, {}
    for _, p in ipairs(b.mail) do mRows[#mRows + 1] = Window.BatchMailRow(p) end
    for _, p in ipairs(b.waiting) do wRows[#wRows + 1] = Window.BatchWaitingRow(p) end
    for _, x in ipairs(b.done) do dRows[#dRows + 1] = Window.BatchDoneRow(x) end
    for _, group in ipairs({ mRows, wRows, dRows }) do for _, r in ipairs(group) do allRows[#allRows + 1] = r end end
    local state = ns.GroupState("ledger.batch")
    local function refresh() Window.Refresh() end
    --- A heading's hover: its lines, then what its sums leave out (values audit 15a); none when there is nothing.
    local function tipOf(t, title, ...)
        local tip, left = { title, ... }, leftOutLines(t)
        for _, l in ipairs(left) do tip[#tip + 1] = l end
        return (#tip > 1) and tip or nil
    end
    -- In the mail first (still to pick up), then not disenchanted, then disenchanted and not posted.
    local groups = {
        { mRows, "In the mail", "mail", "Gear you bought with Buy whose \"Auction won\" mail you have not taken yet. "
            .. "PP, EDV and EP (sums of averages: averages too)." },
        { wRows, "Not disenchanted", "waiting" },
        { dRows, "Disenchanted, not posted", "done" },
    }
    for _, g in ipairs(groups) do
        if #g[1] > 0 then
            local t = batchSum(g[1])
            local h = { group = true, cells = batchCells(g[2] .. GREY .. "  " .. pieces(t.n) .. "|r", t),
                tip = tipOf(t, g[2], g[4]) }
            rows[#rows + 1] = h
            if ns.HeadingToggle(h, state, g[3], refresh) then
                for _, r in ipairs(g[1]) do rows[#rows + 1] = r end
            end
        end
    end
    -- The batch's totals, the last row (UI.md Tables 13).
    local all = batchSum(allRows)
    -- (Its label as short as the headings' (the count, grey): what is where is in its hover. The whole split in the
    -- label made the Gear column 371 px wide for names of 110, 0.4.0.)
    local split = pieces(all.n) .. ": " .. #mRows .. " in the mail, " .. #wRows .. " waiting, " .. #dRows .. " disenchanted."
    rows[#rows + 1] = { bold = true, rule = "total",
        cells = batchCells("Pending" .. GREY .. "  " .. pieces(all.n) .. "|r", all, true),
        tip = tipOf(all, "Pending", split, "Purchase price (PP), expected disenchant value (EDV) and expected profit (EP): every piece of "
            .. "the batch, the ones in the mail "
            .. "too (sums of averages: "
            .. "averages too), each sum of the pieces that have its values. EMV, EDV/EMV % and EMP: the pieces "
            .. "disenchanted so far, against their EDV. "
            .. "Not posted yet and Expected value: their materials still to post, at what they are worth now. Post them "
            .. "from the Materials window (the main window's Materials tab).") }
    return rows
end

--- What waits in the mail: the count and the price paid of the purchases whose "Auction won" mail is not
--- taken yet.
--- @return number count, number paid
function Window.NotPickedUpTotal()
    local n, paid = 0, 0
    for _, b in ipairs(Ledger.NotPickedUp(ns.db.ledger)) do n, paid = n + 1, paid + (b.each or 0) end
    return n, paid
end

--- The purchases made at the auction house whose "Auction won" mail is not taken yet, oldest first (its
--- mail came first, and goes first when the mail runs out of time). A heading row has the count and totals.
function Window.NotPickedUpRows()
    local rows, waiting = {}, Ledger.NotPickedUp(ns.db.ledger)
    if #waiting == 0 then
        rows[1] = note("Nothing waits in the mail. A purchase made with Buy shows here until you take its "
            .. "\"Auction won\" mail.")
        return rows
    end
    local paid, ev, evMissing = 0, 0, false
    for _, b in ipairs(waiting) do
        paid = paid + (b.each or 0)
        if b.ev then ev = ev + b.ev else evMissing = true end
    end
    local what = #waiting == 1 and " piece of gear" or " pieces of gear"
    rows[1] = { group = true, cells = { GOLD .. #waiting .. what .. " in the mail|r", "", "",
        ns.Money(paid, "column"), ns.Money(ev, "column") .. (evMissing and (GREY .. "?|r") or "") } }
    for _, b in ipairs(waiting) do
        local ilvl = (b.j and b.j.ilvl) or (b.link and ns.ItemLevelOf(b.link)) or ns.db.ilvl[b.itemID]
        rows[#rows + 1] = {
            itemID = b.itemID, link = b.link,
            cells = { itemName(b.itemID, b.link), ilvl and tostring(ilvl) or (GREY .. "-|r"), when(b.t),
                ns.Money(b.each or 0, "column"), money(b.ev) },
        }
    end
    return rows
end

local BAG_ICON = "|TInterface\\Buttons\\Button-Backpack-Up:16:16:0:0|t"
local ALERT_ICON = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14:14:0:0|t"
-- The game fonts have no "→": a small arrow the game ships.
local ARROW_ICON = "|TInterface\\ChatFrame\\ChatFrameExpandArrow:12:12:0:0|t"

--- The bag space for gear: bag icon, free/total now, and while items wait in the mail an arrow and the free
--- space after taking them all (one slot each: gear does not stack). Below 0 it is the slots missing, as a
--- negative, red with the alert sign after it (the sign, not the color alone, says it).
function Window.BagText()
    local free, total = ns.Items.BagSpace()
    local waiting = Window.NotPickedUpTotal()
    local now = string.format("%s %d/%d", BAG_ICON, free, total)
    if waiting == 0 then return now end
    local after = free - waiting
    if after < 0 then
        return string.format("%s %s %s%d/%d|r %s", now, ARROW_ICON, RED, after, total, ALERT_ICON)
    end
    return string.format("%s %s %d/%d", now, ARROW_ICON, after, total)
end

--- The widest bag space text (a column of live values keeps the width of its widest one, UI.md Tables 2).
Window.BAG_SAMPLE = string.format("%s 888/888 %s %s-888/888|r %s", BAG_ICON, ARROW_ICON, RED, ALERT_ICON)
--- The help on the bag space, wherever it shows (the Purchases view, the main window's footer).
Window.BAG_HELP = "Free slots / all slots of your backpack and bags, now; after the arrow: the expected free slots once you "
    .. "take every purchase still in the mail (free slots now - the purchases in the mail, one slot each). Below 0, "
    .. "red with the alert sign: that many slots are missing. "
    .. "Profession bags are left out: they do not hold gear."

-- The game's time-left bands of an auction (Enum.AuctionHouseTimeLeftBand) where it gives no seconds.
local BAND_TEXT = { [0] = "under 30 min", [1] = "30 min - 2 h", [2] = "2 h - 12 h", [3] = "over 12 h" }
Window.BAND_TEXT = BAND_TEXT

--- A countdown: "44:05", or "23:10:42" from one hour up.
local function countdown(seconds)
    if not seconds then return GREY .. "no time given|r" end
    seconds = math.max(0, math.floor(seconds))
    local h, m, sec = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, sec) end
    return string.format("%d:%02d", m, sec)
end
Window.Countdown, Window.COUNTDOWN_MAX = countdown, COUNTDOWN_MAX   -- (the Tracker window counts the same way)

-- The hover line of an open auction: how a click selects (SDD 155).
local SELECT_HINT = "Click: select it alone and see where it stands. Ctrl-click: add or remove it. Shift-click: "
    .. "every auction from the last one clicked to it. Cancel selected cancels them."
Window.SELECT_HINT = SELECT_HINT

--- Your auctions as last read: what is listed, what is sold and waiting for its money. `lst`: the table that shows
--- them (a Shift-click's range follows its order; without it, the order of the rows built here).
--- A click selects (SDD 155): a plain one this auction alone (and shows where it stands), Ctrl-click adds or
--- removes it, Shift-click every auction from the last one clicked to it. Selected rows have the picked band.
function Window.ListingRows(lst)
    local rows = {}
    local l = ns.db.listings
    local mine = l.rows or {}
    if #mine == 0 then
        rows[1] = note(l.t and "Nothing listed." or "Not read yet: open the auction house.")
        return rows
    end
    local function order()
        local ids = {}
        local n, get = rows and #rows or 0, function(i) return rows[i] end
        if lst and rawget(lst, "getRow") then n, get = lst.count or 0, lst.getRow end
        for i = 1, n do
            local d = get(i)
            if d and d.auctionID then ids[#ids + 1] = d.auctionID end
        end
        return ids
    end
    local function click(r)
        if IsShiftKeyDown and IsShiftKeyDown() then
            ns.Listings.Select(r.auctionID, "range", order())
        elseif IsControlKeyDown and IsControlKeyDown() then
            ns.Listings.Select(r.auctionID, "toggle")
        else
            ns.Listings.Select(r.auctionID, "only")
            -- (It shows where it stands among the other sellers' listings, as before.)
            if r.commodity then ns.Stand.Show(r) end
        end
    end
    -- Not sold yet: its money values are expected, in grey (the draft naming, option 3a).
    local function expected(t)
        if t == nil or t == "" then return t end
        return GREY .. tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
    end
    -- Only the auctions still for sale. (The game keeps a sold auction in its list until the money is
    -- mailed; those show in the table of sold auctions, as sales.)
    for _, r in ipairs(mine) do
      if not r.sold then
        local gross = r.qty * r.each
        local net = math.floor(gross * (1 - ns.Cut()) + 0.5)
        local avg = Ledger.AvgCost(ns.db.ledger, r.itemID)
        local cost = avg and math.floor(avg * r.qty + 0.5) or nil
        local left = ns.Listings.TimeLeft(r)
        local status
        local under, lowest = ns.Listings.Undercut(r), ns.Listings.Lowest(r)
        if under then
            status = RED .. "undercut, difference " .. ns.Money(under, "calculated") .. "|r"
        elseif lowest == false then
            status = GREEN .. "only yours|r"
        elseif lowest and lowest < r.each then
            -- (Another seller is cheaper, by less than a cancel and a new post cost: not the lowest, not green.)
            status = "|cffffffffundercut, under the repost cost|r"
        elseif lowest then
            status = GREEN .. "lowest|r"
        else
            status = "listed"
        end
        local built = time()
        rows[#rows + 1] = {
            itemID = r.itemID, link = r.link, auctionID = r.auctionID,
            picked = ns.Listings.IsSelected(r.auctionID) or nil,
            onClick = function() click(r) end,
            hover = SELECT_HINT .. "\nNot sold yet: its money values (grey) are expected.",
            -- The countdown runs: only its cell is drawn again each second (list:RefreshLive).
            live = left and { [3] = function()
                local now = left - (time() - built)
                return countdown(now), now
            end } or nil,
            cells = { r.qty .. "x " .. ((r.link and r.link:match("%[(.-)%]")) or ns.MaterialName(r.itemID)), status,
                -- (No seconds from the game: its time-left band, else the words that say so; never a "?", SDD 146.)
                left and countdown(left) or (GREY .. (BAND_TEXT[r.band] or "no time given") .. "|r"),
                expected(ns.Money(r.each, "column")), expected(ns.Money(gross, "column")), expected(ns.Money(net, "column")),
                cost and expected(ns.Money(cost, "column")) or (GREY .. "not known|r"),
                cost and expected(signed(net - cost)) or "", cost and expected(signed(each(net - cost, r.qty))) or "" },
        }
      end
    end
    if #rows == 0 then rows[1] = note("No open auctions.") end
    return rows
end

-- A collected sale stays in the Sold table this long after its money was taken, its Time left "collected" (SDD 146).
local COLLECTED_SHOWN = 12 * 3600
Window.COLLECTED_SHOWN = COLLECTED_SHOWN

--- How the Sold table (`history` false) or the History (true) groups its rows: "item" (a heading per material, the
--- default) or "date" (year, month, day), kept with the window.
local function ledgerSaved()
    ns.db.windows.ledger = ns.db.windows.ledger or {}
    return ns.db.windows.ledger
end
--- The History's search and filters (kept with the window): `search` (in the material's name, any case), `kind`
--- ("all" | "sold" | "lost": expired or cancelled), `period` ("all" | "day" | "week" | "month", or from the calendar
--- "day:YYYY-MM-DD", "range:YYYY-MM-DD:YYYY-MM-DD", a session "s:<start>": by the sale's time, SDD 154).
local PERIOD = { day = 86400, week = 7 * 86400, month = 30 * 86400 }
Window.PERIOD_W = 250   -- the Period field at most: a session on a 12-hour clock ("2026-11-26 10:49 PM, 12 h 10 min")
local function charSessions() return ns.Statement.Sessions(ns.db.sessions, ns.Gold.Char(true)) end
local function sessionOf(key)
    local start = tonumber(tostring(key):match("^s:(%d+)$"))
    return start and ns.Statement.Find(ns.db.sessions, ns.Gold.Char(true), start) or nil
end
--- The time a History Period value covers: from (nil: all), to (nil: now).
function Window.HistorySpan(key, now)
    if key == "session" then return ns.SessionStart(), nil end
    if PERIOD[key] then return (now or time()) - PERIOD[key], nil end
    local from, to = ns.Util.DaySpan(key)
    if from then return from, to end
    local s = sessionOf(key)
    if s then return s.start, s.stop end
    return nil, nil
end
--- The sessions of this character that started from `from` to `to`, oldest first, each with `noteOf(start, stop)`
--- (a Period's calendar, SDD 154).
local function sessionEntries(from, to, noteOf)
    local out, mine = {}, charSessions()
    for i = #mine, 1, -1 do
        local s = mine[i]
        if s.start >= from and s.start <= to then
            local stop = s.stop or time()
            out[#out + 1] = { key = "s:" .. s.start, t = s.start,
                text = ns.Clock(s.start) .. ", " .. ns.Reports.Length(stop - s.start) .. (s.stop and "" or " (now)"),
                note = "|cff808080" .. noteOf(s.start, stop) .. "|r" }
        end
    end
    return out
end
--- The History Period's calendar: the sessions with their sales, expiries and cancels.
function Window.SessionEntries(from, to)
    return sessionEntries(from, to, function(start, stop)
            local n = { sold = 0, expired = 0, cancelled = 0 }
            for _, x in ipairs(ns.db.ledger.sales) do
                if x.t and x.t >= start and x.t <= stop then
                    local k = not x.lost and "sold" or (x.lost == "cancelled" and "cancelled" or "expired")
                    n[k] = n[k] + 1
                end
            end
            local parts = {}
            for _, k in ipairs({ "sold", "expired", "cancelled" }) do
                if n[k] > 0 or k == "sold" then parts[#parts + 1] = n[k] .. " " .. k end
            end
            return table.concat(parts, ", ")
        end)
end
--- The Competition Period's calendar: the sessions with the undercuts seen in them.
function Window.CompSessionEntries(from, to)
    return sessionEntries(from, to, function(start, stop)
        local n = 0
        for _, e in ipairs(ns.db.competition.events or {}) do
            if e.t >= start and e.t <= stop and e.o ~= ns.Competition.UNKNOWN then n = n + 1 end
        end
        return n .. (n == 1 and " undercut" or " undercuts")
    end)
end
--- A Period value is one the History and Competition know: all, a preset, a day or range, a session.
local function knownPeriod(key)
    return key == "all" or key == "session" or PERIOD[key] or ns.Util.DaySpan(key) or sessionOf(key)
end
--- The Competition subtab's Period (the user, 2026-11-30), its own: "all" until one is picked.
function Window.CompetitionPeriod()
    local x = ledgerSaved()
    if not knownPeriod(x.compPeriod) then x.compPeriod = nil end
    return x.compPeriod or "all"
end
function Window.SetCompetitionPeriod(key)
    ledgerSaved().compPeriod = (key ~= "all" and knownPeriod(key)) and key or nil
    Window.Refresh()
end
function Window.HistoryFilter()
    local x = ledgerSaved()
    x.historyFilter = type(x.historyFilter) == "table" and x.historyFilter or {}
    local hf = x.historyFilter
    if hf.kind ~= "sold" and hf.kind ~= "lost" then hf.kind = "all" end
    if not knownPeriod(hf.period) then hf.period = "all" end
    return hf
end
function Window.SalesGroup(history)
    local v = ledgerSaved()[history and "historyGroup" or "soldGroup"]
    return v == "date" and "date" or "item"
end
function Window.SetSalesGroup(history, v)
    ledgerSaved()[history and "historyGroup" or "soldGroup"] = (v == "date") and "date" or nil
    Window.Refresh()
end

-- Dates as YYYY-MM-DD, times of day as HH:MM, on the Times option's clock (ns.Date, UI.md Data 3).
local function stamp(t) return (t and t > 0) and ns.Util.FormatDateTime(t) or "-" end
local function units(n) return n .. (n == 1 and " unit" or " units") end
local function salesN(n) return n .. (n == 1 and " sale" or " sales") end

--- Is sale `s` in the Sold table (`history` false: its money still to collect, or collected in the last
--- COLLECTED_SHOWN) or in the History (true: its money collected, or the auction expired or was cancelled)?
local function inTable(s, history, now)
    local open = (s.unpaid or 0) > 0
    if history then return not open end
    if open then return true end
    if s.lost then return false end
    local at = s.paidAt or s.goneAt
    return at ~= nil and now - at < COLLECTED_SHOWN
end

--- The sums of a group of sales: sales, units, price total, cost (of the units with one), units with and without a
--- known cost, profit (deposits lost included), the newest sale.
local function newSum() return { n = 0, units = 0, gross = 0, cost = 0, tracked = 0, untracked = 0, profit = 0, last = 0 } end
local function addSale(t, s)
    if s.lost then
        t.profit = t.profit + (s.profit or 0)
    else
        local tracked = s.count - (s.untracked or 0)
        t.n, t.units, t.gross = t.n + 1, t.units + s.count, t.gross + (s.gross or 0)
        t.untracked = t.untracked + (s.untracked or 0)
        if tracked > 0 then
            t.tracked, t.cost, t.profit = t.tracked + tracked, t.cost + (s.cost or 0), t.profit + (s.profit or 0)
        end
    end
    if (s.t or 0) > t.last then t.last = s.t or 0 end
end
--- The cells of a heading or the totals: Cost, Price total and Profit total of the group; no each (they would be
--- averages over the group's sales, UI.md Words 2).
local function sumCells(label, sold, t)
    local cost = t.tracked > 0 and (ns.Money(t.cost, "column") .. (t.untracked > 0 and (GREY .. " +" .. t.untracked .. "?|r") or ""))
        or (t.n > 0 and (GREY .. "not known|r") or "")
    return { label, sold, "", cost, t.n > 0 and ns.Money(t.gross, "column") or "", "", signed(t.profit), "" }
end

--- The sales of the Sold table (`history` false) or the History (true), newest first, grouped as Window.SalesGroup
--- says (SDD 146): by item, a heading per material (they sort with each other by their totals), its sales under it;
--- by date, a heading per year, month and day, newest first, the Sold column the time of day. Every heading has its
--- group's totals and opens and closes (ns.GroupState); the totals of the whole table are the first row, pinned.
--- Time left (Sold): the countdown to the money, "in the mail" once it is due, "collected" or "collected unseen";
--- never a "?" (a sale from before 0.3.66 has no due time of its own: its booking time + MAIL_DELAY).
--- Profit = what you get after the cut - what those materials cost you.
function Window.SoldRows(history)
    local now = time()
    local sales = ns.db.ledger.sales
    local byDate = Window.SalesGroup(history) == "date"
    -- A sale booked before the due time was kept: its time is the one of the sold auction it came from.
    local used = {}
    local function leftOf(s)
        if s.due then return s.due - now end
        for _, r in ipairs(ns.db.listings.rows or {}) do
            if not used[r] and r.sold and r.itemID == s.id and r.qty == s.count and s.each and math.abs(s.each - r.each) < 1 then
                used[r] = true
                local left = ns.Listings.TimeLeft(r)
                if left then return left end
            end
        end
        local due = Ledger.MoneyDue(s)
        return due and (due - now) or 0
    end
    --- Collected: when, or what happened.
    local function collected(s)
        if s.goneAt then return GREY .. "collected unseen|r" end
        if s.paidAt then return stamp(s.paidAt) end
        if s.unpaidExpired then return GREY .. "not seen in 30 days|r" end
        return GREY .. "not seen|r"
    end
    local function saleRow(s, indent)
        local first = byDate and ((s.lost and (s.qty or 0) or s.count) .. "x " .. ns.MaterialName(s.id))
            or units(s.lost and (s.qty or 0) or s.count)
        local sold = byDate and ns.Clock(s.t or 0) or stamp(s.t)
        if s.lost then
            -- An auction that expired or was cancelled: the deposit the auction house kept.
            local word = GREY .. (s.lost == "cancelled" and "cancelled" or "expired") .. "|r"
            return { itemID = s.id, indent = indent, sort = { [2] = s.t or 0 },
                cells = { first, sold, word, "", "", "", signed(s.profit), "" } }
        end
        local tracked = s.count - (s.untracked or 0)
        local cost, profit, profitEach
        if tracked <= 0 then
            cost, profit, profitEach = GREY .. "not known|r", GREY .. "not known|r", GREY .. "not known|r"
        else
            -- "+3?" = units with no known cost: they are left out of the profit.
            cost = ns.Money(s.cost, "column") .. ((s.untracked or 0) > 0 and (GREY .. " +" .. s.untracked .. "?|r") or "")
            profit, profitEach = signed(s.profit), signed(each(s.profit, tracked))
        end
        local third, live, left
        if history then
            third = collected(s)
        elseif (s.unpaid or 0) > 0 then
            left = leftOf(s)
            if left > 0 then
                third = countdown(left)
                -- The countdown runs: only its cell is drawn again each second (list:RefreshLive); at 0 the table
                -- is drawn again, "in the mail".
                live = { [3] = function()
                    local n = left - (time() - now)
                    return countdown(n), n
                end }
            else
                third = "in the mail"
            end
        else
            third = s.goneAt and (GREY .. "collected unseen|r") or "collected"
        end
        return { itemID = s.id, indent = indent, live = live, sort = { [2] = s.t or 0, [3] = left },
            cells = { first, sold, third, cost, ns.Money(s.gross, "column"), ns.Money(math.floor(s.gross / s.count + 0.5), "column"),
                profit, profitEach } }
    end

    -- The History's search and filters: the groups and the totals follow them.
    local hf = history and Window.HistoryFilter() or nil
    local search = hf and (hf.search or ""):lower() or ""
    local since, till
    if hf then since, till = Window.HistorySpan(hf.period, now) end
    local names = {}
    local function kept(s)
        if not hf then return true end
        if hf.kind == "sold" and s.lost then return false end
        if hf.kind == "lost" and not s.lost then return false end
        if since and (s.t or 0) < since then return false end
        if till and (s.t or 0) > till then return false end
        if search ~= "" then
            local name = names[s.id]
            if not name then name = (ns.MaterialName(s.id) or tostring(s.id)):lower() names[s.id] = name end
            if not name:find(search, 1, true) then return false end
        end
        return true
    end
    -- The sales of the table, newest first, and their groups.
    local total, groups, order = newSum(), {}, {}
    for i = #sales, 1, -1 do
        local s = sales[i]
        if inTable(s, history, now) and (s.lost or (s.count or 0) > 0) and kept(s) then
            addSale(total, s)
            local keys
            if byDate then
                local day = ns.Util.FormatDate(s.t or 0)
                keys = { "y" .. day:sub(1, 4), "m" .. day:sub(1, 7), "d" .. day }
            else
                keys = { "i" .. tostring(s.id) }
            end
            local parent = nil
            for level, key in ipairs(keys) do
                local g = groups[key]
                if not g then
                    g = { key = key, level = level, sum = newSum(), kids = {}, sales = {}, id = s.id }
                    groups[key] = g
                    if parent then parent.kids[#parent.kids + 1] = g else order[#order + 1] = g end
                end
                addSale(g.sum, s)
                parent = g
            end
            parent.sales[#parent.sales + 1] = s
        end
    end
    if #order == 0 and search ~= "" then return { note(W.NoMatch(hf.search)) } end
    if #order == 0 and hf and (hf.kind ~= "all" or since) then
        return { note("No entry matches Show and Period. Pick All in Show and All time in Period to see every entry.") }
    end
    if #order == 0 then
        return { note(history and "No sale collected yet. A sale comes here when you take its mail."
            or "No sale is waiting for its money.") }
    end
    -- By item: the materials in their one order (UI.md Tables 16) until a title is clicked.
    if not byDate then Data.SortMaterials(order, function(g) return g.id end) end
    local rows = {}
    local state = ns.GroupState(history and "ledger.history" or "ledger.sold")
    local function refresh() Window.Refresh() end
    -- The totals of the whole table: the first row, fixed under the titles (the totals first, 2026-11-29).
    rows[1] = { bold = true, pinned = true, rule = "under",
        cells = sumCells("Total" .. GREY .. "  " .. salesN(total.n) .. "|r", "", total),
        tip = { "Total", history and "Every sale whose money you collected, and the deposits of the auctions that "
            .. "expired or were cancelled." or "Every sale whose money is on its way or in your mail, and the ones you "
            .. "collected in the last 12 hours." } }
    local PART = { 4, 7, 10 } -- the year, the month, the day of "YYYY-MM-DD"
    -- History by date: the years and months open, the days closed (the totals of each day); the Sold table: all open.
    -- By item: History's materials closed, the Sold table's open.
    -- By date each level is one step right of its parent (`depth`, the user 2026-11-30); its label only its own
    -- part of the date ("2026", "Nov", "30"), its hover the full one.
    local function emit(g, indent)
        local label, sold, tip
        if byDate then
            local part = ns.Util.FormatDate(g.sum.last):sub(1, PART[g.level])
            label = GOLD .. ns.Util.DateHeading(part, g.level) .. "|r"
            sold, tip = "", { part, salesN(g.sum.n) .. "." }
        else
            label = GOLD .. (ns.MaterialName(g.id) or tostring(g.id)) .. "|r"
            sold = stamp(g.sum.last)
        end
        local head = { group = true, item = not byDate or nil, itemID = (not byDate) and g.id or nil, indent = indent,
            sort = { [2] = g.sum.last }, depth = byDate and g.level > 1 and g.level - 1 or nil, tip = tip,
            cells = sumCells(label .. GREY .. "  " .. salesN(g.sum.n) .. "|r", sold, g.sum) }
        rows[#rows + 1] = head
        local closedFirst = history and (not byDate or g.level == 3)
        if ns.HeadingToggle(head, state, g.key, refresh, closedFirst) then
            for _, kid in ipairs(g.kids) do emit(kid, indent + INDENT) end
            for _, s in ipairs(g.sales) do
                local r = saleRow(s, indent + INDENT)
                r.depth = byDate and g.level or nil
                rows[#rows + 1] = r
            end
        end
    end
    for _, g in ipairs(order) do emit(g, 0) end
    return rows
end

------------------------------------------------------------------ competition (SDD 109)

local EVENTS_SHOWN = 30   -- events listed under an opened competitor (the Reports have them all)

local function gapText(g) return g and (RED .. "-" .. ns.Money(math.floor(g + 0.5), "column") .. "|r") or "-" end
local function gapPct(p)
    if not p then return "-" end
    local t = string.format("%.1f", p)
    if tonumber(t) == 0 then return "0.0%" end   -- (a gap under 0.05%: no sign, no "-0.0%")
    return RED .. "-" .. t .. "%|r"
end
-- A row over more than one material (a heading, a seller): its gap in coins and its lowest price are a grey "-",
-- as coins of different materials do not compare; its Median gap % stays (audit 18c).
local MIXED = GREY .. "-|r"
local function oneMaterial(g) return #(g.matOrder or {}) <= 1 end
local function lostText(c)
    c = math.floor((c or 0) + 0.5)
    return c > 0 and (RED .. "-" .. ns.Money(c, "column") .. "|r") or ns.Money(0, "column")
end
Window.GapText, Window.GapPct, Window.LostText = gapText, gapPct, lostText

--- Materials by name, the most often first ("Soul Dust, Vision Dust").
local function matList(order, n)
    local out = {}
    for i, m in ipairs(order) do
        if i > (n or 3) then out[#out] = out[#out] .. ", ..." break end
        out[#out + 1] = ns.MaterialName(m.id) or tostring(m.id)
    end
    return table.concat(out, ", ")
end
Window.MatList = matList

--- How the Competition subtab groups (the user, 2026-11-30): "name" (one heading per competitor, its events under it;
--- the default, the look before), "material" or "date". Saved for the subtab.
function Window.CompetitionGroup()
    local v = ledgerSaved().competitionGroup
    return (v == "material" or v == "date") and v or "name"
end
function Window.SetCompetitionGroup(v)
    ledgerSaved().competitionGroup = (v == "material" or v == "date") and v or nil
    Window.Refresh()
end

local DATE_PART = { 4, 7, 10 } -- the year, the month, the day of "YYYY-MM-DD"

--- Competition by material or by date (Window.CompetitionGroup): a heading per material, or per year, month and
--- day (newest first), each with its group's numbers and opening and closing (ns.GroupState); under it a row per
--- competitor with their numbers in that group. By date a competitor sits under each day they were seen, at their
--- latest event of that day (Last seen: its time of day), the latest first. Sellers the client gave no name for are
--- left out, as in the totals.
local function groupedCompetitionRows(rows, state, lost, byDate, groups, from, to)
    local UNKNOWN = ns.Competition.UNKNOWN
    local refresh = function() Window.Refresh() end
    local function named(keyOf) return function(e) if e.o ~= UNKNOWN then return keyOf(e) end end end
    -- The profit lost per group and name: by material from Competition.Lost; by date summed here per day, month, year.
    local lostIn = {}
    if byDate then
        for _, l in ipairs(state.losses or {}) do
          if l.t >= (from or 0) and (not to or l.t <= to) then
            local day, part = ns.Util.FormatDate(l.t), l.amount / #l.who
            for level = 1, 3 do
                local key = day:sub(1, DATE_PART[level])
                local by = lostIn[key] or {}
                for _, o in ipairs(l.who) do if o ~= UNKNOWN then by[o] = (by[o] or 0) + part end end
                lostIn[key] = by
            end
          end
        end
    end
    local function lostOf(g, name)
        if byDate then return (lostIn[g.key] or {})[name] or 0 end
        local by = lost.by[name]
        return by and by.mats[g.key] or 0
    end
    local function heading(g, level, indent)
        local names, lostSum = {}, 0
        for name, m in pairs(g.byName) do
            names[#names + 1] = m
            lostSum = lostSum + lostOf(g, name)
        end
        local label, tip
        if byDate then
            label = ns.Util.DateHeading(g.key, level)
            tip = { g.key, string.format("%d undercuts seen by %d sellers.", g.n, #names) }
        else
            label = ns.MaterialName(g.key) or tostring(g.key)
            tip = { label, string.format("%d undercuts seen by %d sellers.", g.n, #names) }
        end
        local head = { group = true, item = not byDate or nil, itemID = (not byDate) and g.key or nil, indent = indent,
            depth = byDate and level > 1 and level - 1 or nil, tip = tip,
            cells = { GOLD .. label .. "|r" .. GREY .. "  " .. #names .. (#names == 1 and " seller" or " sellers") .. "|r",
                tostring(g.n), byDate and "" or stamp(g.last), byDate and matList(g.matOrder) or "",
                oneMaterial(g) and gapText(g.gap) or MIXED, gapPct(g.pct),
                oneMaterial(g) and ns.Money(g.lowest, "column") or MIXED, lostText(lostSum) } }
        rows[#rows + 1] = head
        return head, names
    end
    local function competitors(g, names, indent, depth)
        -- Most seen first by material; by date the latest first.
        table.sort(names, function(a, b)
            if byDate and a.last ~= b.last then return a.last > b.last end
            if a.n ~= b.n then return a.n > b.n end
            return a.key < b.key
        end)
        for _, m in ipairs(names) do
            rows[#rows + 1] = { indent = indent, depth = depth, cells = { m.key, tostring(m.n),
                byDate and ns.Clock(m.last) or stamp(m.last), byDate and matList(m.matOrder) or "",
                oneMaterial(m) and gapText(m.gap) or MIXED, gapPct(m.pct),
                oneMaterial(m) and ns.Money(m.lowest, "column") or MIXED, lostText(lostOf(g, m.key)) },
                tip = { m.key, string.format("Lowest price seen: %s each, on %s.", ns.Money(m.lowest, "raw"),
                    ns.MaterialName(m.lowestId) or "?") } }
        end
    end
    if not byDate then
        local mats = ns.Competition.GroupBy(state, named(function(e) return e.id end), from, to)
        Data.SortMaterials(mats, function(g) return g.key end)
        for _, g in ipairs(mats) do
            local head, names = heading(g, 1, 0)
            if ns.HeadingToggle(head, groups, "i" .. tostring(g.key), refresh, true) then
                competitors(g, names, INDENT)
            end
        end
        return
    end
    -- By date: the groups of each level, newest first; a month under its year, a day under its month.
    local levels = {}
    for level = 1, 3 do
        levels[level] = ns.Competition.GroupBy(state, named(function(e)
            return ns.Util.FormatDate(e.t):sub(1, DATE_PART[level])
        end), from, to)
        table.sort(levels[level], function(a, b) return a.key > b.key end)
    end
    local function emit(level, parent)
        for _, g in ipairs(levels[level]) do
            if not parent or g.key:sub(1, #parent) == parent then
                local head, names = heading(g, level, (level - 1) * INDENT)
                -- The years and months open, the days closed (their totals), as in the History.
                if ns.HeadingToggle(head, groups, "d" .. g.key, refresh, level == 3) then
                    if level < 3 then emit(level + 1, g.key) else competitors(g, names, 3 * INDENT, 3) end
                end
            end
        end
    end
    emit(1, nil)
end

--- One row per competitor (all time), the most seen first: a heading that opens to its undercut events, newest first.
--- Grouped by material or date (Window.CompetitionGroup): groupedCompetitionRows. The totals first in each.
function Window.CompetitionRows()
    local state = ns.db.competition
    -- The Period (the user, 2026-11-30): the rows, the headings and the totals follow it.
    local period = Window.CompetitionPeriod()
    local from, to = Window.HistorySpan(period)
    local comps = ns.Competition.Competitors(state, from, to)
    if #comps == 0 and period ~= "all" then
        return { note("No undercut seen in this period. Pick All time in Period to see every one.") }
    end
    if #comps == 0 then
        return { note("No undercut seen yet. Check undercuts, the Post window's search and a material scan record who "
            .. "lists under your price.") }
    end
    local lost = ns.Competition.Lost(state, from, to)
    -- The totals first (2026-11-29), fixed under the titles; their numbers are known after the rows.
    local rows, groups, total, lostTotal = { {} }, ns.GroupState("ledger.competition"), 0, 0
    local grouping = Window.CompetitionGroup()
    local named = 0
    for _, g in ipairs(comps) do
      -- (No Unknown seller, the user 2026-11-29: a seller the client gave no name for is no one to watch.)
      if g.key ~= ns.Competition.UNKNOWN then
        local name = g.key
        -- (All time: the counts kept per name, from before the events kept; a period: its events.)
        local seen = period == "all" and state.names[name] or { n = g.n, last = g.last }
        total = total + seen.n
        local by = lost.by[name] or { total = 0, cancel = 0, repost = 0, price = 0 }
        lostTotal = lostTotal + by.total
        local one = oneMaterial(g)
        local head = { group = true, item = true, cells = { name, tostring(seen.n), stamp(seen.last), matList(g.matOrder),
            one and gapText(g.gap) or MIXED, gapPct(g.pct), one and ns.Money(g.lowest, "column") or MIXED,
            lostText(by.total) },
            tip = { name, string.format("Lowest price seen: %s each, on %s.", ns.Money(g.lowest, "raw"),
                ns.MaterialName(g.lowestId) or "?"),
                "Calculated profit lost to them: cancel fees and deposits " .. lostText(by.cancel) .. ", deposits of the reposts "
                    .. lostText(by.repost) .. ", lower sale prices " .. lostText(by.price) .. ".",
                "Click: each time they were seen under you, newest first." } }
        named = named + 1
        if grouping == "name" then rows[#rows + 1] = head end
        if grouping == "name" and ns.HeadingToggle(head, groups, name, function() Window.Refresh() end, true) then
            local shown = 0
            for i = #state.events, 1, -1 do
                local e = state.events[i]
                if e.o == name and e.t >= (from or 0) and (not to or e.t <= to) then
                    shown = shown + 1
                    if shown > EVENTS_SHOWN then break end
                    rows[#rows + 1] = { indent = INDENT, itemID = e.id, cells = {
                        string.format("%d of theirs under your %d", e.q, e.u), "", stamp(e.t),
                        ns.MaterialName(e.id) or tostring(e.id), gapText(e.g), gapPct(e.my > 0 and e.g / e.my * 100 or 0),
                        ns.Money(e.p, "column"), "" },
                        tip = { ns.MaterialName(e.id) or "", string.format("%s: %d units at %s each, under your %d at %s each "
                            .. "(difference %s).", stamp(e.t), e.q, ns.Money(e.p, "raw"), e.u, ns.Money(e.my, "raw"),
                            ns.Money(e.g, "calculated")) } }
                end
            end
            if shown > EVENTS_SHOWN then
                rows[#rows + 1] = { indent = INDENT, cells = { GREY .. "older ones: Reports, Competition|r" } }
            end
        end
      end
    end
    if named == 0 then
        return { note("No named seller seen under you yet. Check undercuts, the Post window's search and a material "
            .. "scan record who lists under your price.") }
    end
    if grouping ~= "name" then groupedCompetitionRows(rows, state, lost, grouping == "date", groups, from, to) end
    rows[1] = { rule = "under", bold = true, pinned = true, cells = { "Total", tostring(total), "", "", "", "", "",
        lostText(lostTotal) }, tip = { "Total", "Every undercut seen and every copper lost to the sellers listed, in "
        .. "the period picked. Sellers the client gave no name for are left out." } }
    return rows
end

--- The two lines above the list.
function Window.Summary()
    local bought, spent, done, got, waiting, waitingCost = 0, 0, 0, 0, 0, 0
    local waitingBy = {}
    for _, e in ipairs(Ledger.HistoryTotals(ns.db.ledger)) do
        if e.paid then bought, spent = bought + (e.nPaid or 1), spent + e.paid end
        if e.done then
            done, got = done + (e.n or 1), got + (e.got or 0)
        else
            waiting, waitingCost = waiting + 1, waitingCost + (e.paid or 0)
            if e.itemID then waitingBy[e.itemID] = (waitingBy[e.itemID] or 0) + 1 end
        end
    end
    local t = ns.Report.Totals()
    -- The top line: four numbers. The rest is behind the chart button, one line each.
    -- (Sums say "total", after the cut "net": UI.md Words 2.)
    local short = string.format("%sBought|r %d, total %s    %sDisenchanted|r %d    %sSold|r %d, net %s    "
        .. "%sTotal profit|r %s", GOLD, bought, ns.Money(spent, "calculated"), GOLD, done, GOLD, t.sold,
        ns.Money(t.soldNet, "calculated"), GOLD, signed(t.soldProfit))
    -- The Sales view: the money sold and not collected yet, after the cut (the user, 2026-11-29).
    local waitingNet, waitingN = Ledger.Waiting(ns.db.ledger)
    if Window.view == "sales" then short = short .. string.format("    %sNet waiting|r %s", GOLD,
        ns.Money(waitingNet, "calculated")) end
    local lines = {
        string.format("%sBought|r %d pieces of gear for a total of %s", GOLD, bought, ns.Money(spent, "calculated")),
        string.format("%sDisenchanted|r %d, expected materials value (EMV) %s in total after the cut", GOLD, done,
            ns.Money(got, "estimate")),
    }
    if waiting > 0 then
        -- Where those items are: counted in the bags and the bank; the rest is taken to be in the mail.
        local bags, bank = 0, 0
        for id, n in pairs(waitingBy) do
            -- (Worn pieces are not counted: they are not waiting for a disenchant.)
            local inBags = math.min(n, ns.HeldCount(id) or 0)
            bags = bags + inBags
            bank = bank + math.min(n - inBags, math.max(0, (ns.HeldCount(id, true) or 0) - inBags))
        end
        local where = {}
        if bags > 0 then where[#where + 1] = bags .. " in bags" end
        if bank > 0 then where[#where + 1] = bank .. " in bank" end
        if waiting - bags - bank > 0 then where[#where + 1] = (waiting - bags - bank) .. " in mail or gone" end
        lines[#lines + 1] = string.format("%sBought, not disenchanted yet|r %d (total paid %s): %s", GOLD, waiting,
            ns.Money(waitingCost, "calculated"), table.concat(where, ", "))
    end
    lines[#lines + 1] = string.format("%sSold|r %d materials for a net %s after the cut", GOLD, t.sold,
        ns.Money(t.soldNet, "calculated"))
    lines[#lines + 1] = string.format("%sNet waiting|r %s after the cut, of %d %s sold and not collected yet (on its way "
        .. "or in your mail)", GOLD, ns.Money(waitingNet, "calculated"), waitingN, waitingN == 1 and "sale" or "sales")
    lines[#lines + 1] = string.format("%sTotal actual profit on sales|r %s (net after the cut - cost)", GOLD,
        signed(t.soldProfit))
    if t.untracked > 0 then
        lines[#lines + 1] = string.format("%sNo recorded cost|r %d units, net %s after the cut (not in the profit)", GOLD,
            t.untracked, ns.Money(t.untrackedNet, "calculated"))
    end
    if t.depositsLost > 0 then
        lines[#lines + 1] = string.format("%sTotal deposits lost|r %s (in the profit)", GOLD, signed(-t.depositsLost))
    end
    return short, lines
end

local VIEWS = { sales = true, purchases = true }

------------------------------------------------------------------ the window

-- The Sales view's two tables share the height under the tabs; the bar between them moves the border.
local SPLIT_DEFAULT = 0.45
-- From the top (UI.md Controls 1): the tabs (24 to 54 px), the view's subtabs, its filter row, the tables; the
-- footer (FOOT px) has two lines: the totals (one line of the whole width), and under them the view's actions.
local TABS_TOP, FOOT = 24, 70
local bars = {}          -- the rows: tabs, sales and purchases (subtabs), purchaseFilters, totals, footer
local contentTop = 86    -- where the tables of the view on show start (set by Window.Refresh)
local function footH() return FOOT end
local function salesRoom()
    return (f:GetHeight() or 0) - contentTop - footH() - 44   -- (the titles: the upper one 20 px, the lower one 24)
end
-- The window's saved data: the state every instance shares (its pop-outs keep only their place and size).
local function saved()
    ns.db.windows.ledger = ns.db.windows.ledger or {}
    return ns.db.windows.ledger
end

-- The window and its pop-outs (SDD 138): each an instance of the widgets above (Widgets.Instances). `popTab`: the
-- tab of the pop-out whose widgets are loaded (nil: the window itself); `ownView`: the window's own tab meanwhile.
local popTab, ownView
local inst = W.Instances(function(t)
    t.f, t.list, t.summary, t.tabs, t.checkButton, t.cancelButton, t.autoButton = f, list, summary, tabs, checkButton,
        cancelButton, autoButton
    t.cancelSelButton = cancelSelButton
    t.salesParts, t.purchaseControls, t.salesTabs, t.purchaseTabs = salesParts, purchaseControls, salesTabs, purchaseTabs
    t.bagLabel, t.bagArea, t.bars, t.contentTop = bagLabel, bagArea, bars, contentTop
    if not t.tab then ownView = Window.view end
end, function(t)
    f, list, summary, tabs, checkButton, cancelButton, autoButton = t.f, t.list, t.summary, t.tabs, t.checkButton,
        t.cancelButton, t.autoButton
    cancelSelButton = t.cancelSelButton
    salesParts, purchaseControls, salesTabs, purchaseTabs = t.salesParts, t.purchaseControls, t.salesTabs, t.purchaseTabs
    bagLabel, bagArea, bars, contentTop = t.bagLabel, t.bagArea, t.bars, t.contentTop or 86
    popTab = t.tab
    Window.view = t.tab or ownView or Window.view
end)

-- The scroll of each tab's table (UI.md Layout 2, SDD 138): one per tab and subtab, kept with the window, in the window
-- and in its pop-out. `keep()`: the table's scroll now, kept for the view on show; `restore()`: a view back on show
-- gets it.
local function viewKey() return Window.view .. "/" .. tostring(saved().salesTab) .. "/" .. Window.PurchaseTab() end
local function scrolls()
    local s = saved()
    s.scroll = type(s.scroll) == "table" and s.scroll or {}
    return s.scroll
end
local function keep() if list then scrolls()[viewKey()] = list.offset end end
local function restore()
    if list and rawget(list, "shownView") ~= viewKey() then
        list.offset, list.shownView = tonumber(scrolls()[viewKey()]) or 0, viewKey()
    end
end

-- Where the view starts: under the tabs, or right under the title bar in a pop-out (it has no tabs).
local function top0() return popTab and 28 or (TABS_TOP + W.BAR_H.tabs + 4) end

--- Sets how much of the room the upper Sales table takes (0.1 to 0.9), and remembers it.
function Window.SetSalesSplit(part)
    saved().salesSplit = math.max(W.SPLIT_LO, math.min(W.SPLIT_HI, part))
    Window.Refresh()
end

local WIDTH = 890   -- the width it opens with, before its content is measured (Widgets.FitTables sets it)
-- The least height (SDD 113): the rows above the tables (the tabs, a subtab row or a filter row), two titles, two
-- tables of TABLE_MIN each and the footer, so the Sales tables never overlap.
-- (The Sales view's first subtab has both a subtab row and a filter row, its Group by, SDD 146.)
local MIN_H = TABS_TOP + W.BAR_H.tabs + 4 + W.BAR_H.subtabs + 4 + W.BAR_H.filters + 4 + 44 + 2 * W.TABLE_MIN + FOOT

local draw
--- Draws the window and each of its pop-outs that shows.
function Window.Refresh() inst.Each(function() draw() end) end

-- Draws the instance whose widgets are loaded.
function draw()
    if not f or not f:IsShown() then return end
    -- A tab in its own window: the window shows the first tab still in it (not remembered), the tab dims.
    if not popTab then
        Window.view = Window.pops.FirstIn(Window.view)
        Window.pops.Dim(tabs)
    end
    restore()
    -- Sales (its first subtab) is two tables, each in its own panel; the other views are one.
    local sales = Window.view == "sales"
    local history = sales and saved().salesTab == "history"
    local competition = sales and saved().salesTab == "competition"
    local split = sales and not history and not competition
    list:SetShown(not split)
    -- The Sales view has a row of subtabs, the Purchases view its search and filters; the tables start under.
    local purchases = Window.view == "purchases"
    local purchaseTab = Window.PurchaseTab()
    local mailTab = purchases and purchaseTab == "mail"
    local batchTab = purchases and purchaseTab == "batch"
    -- Under the tabs: the view's subtabs (Sales, Purchases), then its filter row (Purchases' first subtab), then its
    -- tables.
    local top = top0()
    bars.sales:SetShown(sales)
    bars.purchases:SetShown(purchases)
    if sales or purchases then top = top + W.BAR_H.subtabs + 4 end
    -- (Pending has no filters, so no filter row: its table's Collapse all is the + / - in its title band, SDD 149.)
    local filterBar = (purchases and purchaseTab == "all" and bars.purchaseFilters)
        or (sales and history and bars.historyFilters) or (sales and not competition and bars.soldFilters)
        or (competition and bars.compFilters) or nil
    for _, b in ipairs({ bars.purchaseFilters, bars.soldFilters, bars.historyFilters, bars.compFilters }) do
        b:SetShown(b == filterBar)
    end
    for _, c in ipairs((filterBar == bars.purchaseFilters and purchaseControls)
        or (filterBar == bars.soldFilters and bars.soldControls)
        or (filterBar == bars.historyFilters and bars.historyControls)
        or (filterBar == bars.compFilters and bars.compControls)
        or {}) do
        if c.Update then c:Update() end
    end
    bars.purchaseFilters2:SetShown(filterBar == bars.purchaseFilters)
    if filterBar then
        filterBar:Place(top, 12, 12)
        if filterBar == bars.purchaseFilters then
            top = top + W.BAR_H.filters + 2
            bars.purchaseFilters2:Place(top, 12, 12)
        end
        top = top + W.BAR_H.filters + 4
    end
    contentTop = top
    local foot = footH()
    if foot ~= Window.placedFoot then   -- (anchored again only when it changes: a new anchor lays the window out again)
        Window.placedFoot = foot
        bars.footer:SetShown(foot == FOOT)
        bars.totals:PlaceBottom(foot == FOOT and (8 + W.BAR_H.footer + 4) or 8, 12, 24)
        list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, foot)
        salesParts[4]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, foot)
    end
    local salesTab = (history and "history") or (competition and "competition") or "open"
    for key, b in pairs(salesTabs) do b:SetSelected(key == salesTab) end
    for key, b in pairs(purchaseTabs) do b:SetSelected(key == purchaseTab) end
    bagLabel:SetShown(purchases)
    bagArea:SetShown(purchases)
    if purchases then
        purchaseTabs.mail:SetText(string.format("Mail (%d)", (Window.NotPickedUpTotal())))
        local batch = Window.Batch()
        purchaseTabs.batch:SetText(string.format("Pending (%d)", #batch.mail + #batch.waiting + #batch.done))
        bagLabel:SetText(Window.BagText())
    end
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -top)
    salesParts[1]:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -top - 2)
    salesParts[2]:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -top - 20)
    salesParts[2]:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -top - 20)
    for _, part in ipairs(salesParts) do part:SetShown(split) end
    if split then
        -- The upper table takes the share of the room that the bar between the tables was dragged to.
        salesParts[2]:SetHeight(W.SplitHeight(salesRoom(), saved().salesSplit or SPLIT_DEFAULT))
    end
    if split then
        local l = ns.db.listings
        local picked = ns.Listings.CountSelected()
        salesParts[1]:SetText(GOLD .. "Open auctions|r" .. (l.t and (GREY .. "  as of " .. ns.Clock(l.t) .. "|r") or "")
            .. (picked > 0 and ("  " .. picked .. " selected") or (GREY .. "  click to select, Ctrl-click for more|r")))
        salesParts[3]:SetText(GOLD .. "Sold|r" .. GREY .. "  the money on its way, in your mail, or collected in the "
            .. "last 12 hours|r")
        local listed, paid = Window.ListingRows(salesParts[2]), Window.SoldRows(false)
        salesParts[4]:SetGroupAll(bars.soldAll, { ns.GroupState("ledger.sold") }, Window.Refresh)
        salesParts[2]:SetColumns(COLUMNS.listed, "listed")
        salesParts[4]:SetColumns(COLUMNS.paid, "paid")
        salesParts[2]:SetSource(#listed, function(i) return listed[i] end)
        salesParts[2]:Refresh()
        salesParts[4]:SetSource(#paid, function(i) return paid[i] end)
        salesParts[4]:Refresh()
    elseif competition then
        local rows = Window.CompetitionRows()
        list:SetGroupAll(bars.compAll, { ns.GroupState("ledger.competition") }, Window.Refresh)
        list.sortState, list.presorted = nil, nil
        list:SetColumns(COLUMNS.competition, "competition")
        list:SetSource(#rows, function(i) return rows[i] end)
        list:Refresh()
    elseif history then
        local rows = Window.SoldRows(true)
        list:SetGroupAll(bars.historyAll, { ns.GroupState("ledger.history") }, Window.Refresh)
        list.sortState, list.presorted = nil, nil
        list:SetColumns(COLUMNS.history, "history")
        list:SetSource(#rows, function(i) return rows[i] end)
        list:Refresh()
    elseif batchTab then
        local rows = Window.BatchRows()
        list:SetGroupAll(bars.groupAll, { ns.GroupState("ledger.batch") }, Window.Refresh)
        list.sortState, list.presorted = nil, nil
        list:SetColumns(COLUMNS.batch, "batch")
        list:SetSource(#rows, function(i) return rows[i] end)
        list:Refresh()
    elseif mailTab then
        local rows = Window.NotPickedUpRows()
        list:SetGroupAll(nil)
        list.sortState, list.presorted = nil, nil
        list:SetColumns(COLUMNS.waiting, "waiting")
        list:SetSource(#rows, function(i) return rows[i] end)
        list:Refresh()
    else
        local rows = Window.PurchaseRows()
        bars.purchaseMinDe:Update()   -- (after the rows: its "N hidden")
        local pf = purchaseFilter()
        list:SetGroupAll(bars.purchaseAll, { pf.collapsed, pf.open }, Window.Refresh)
        -- Ordered by the column picked (a click on its title, Widgets.SortClick), its arrow on it; the rows come
        -- sorted (the items by their groups' totals), so the list does not sort them again.
        local cols = COLUMNS.purchases
        list.sortState, list.presorted = function() return Window.PurchaseSort() end, true
        list:SetColumns(cols, "purchases")
        list:SetSource(#rows, function(i) return rows[i] end)
        list:Refresh()
    end
    -- As wide as the tables on show need (all their columns, the first one not cut, SDD 91), at least its own width,
    -- and no wider (SDD 113): each view sets it again, so a view that needs less makes it narrower.
    local shown = split and { salesParts[2], salesParts[4] } or { list }
    summary:SetText((Window.Summary()))
    keep()
    W.FitTables(f, shown, Window.view .. (sales and ("/" .. salesTab) or purchases and ("/" .. purchaseTab) or ""))
    for name, button in pairs(tabs) do button:SetSelected(name == Window.view) end
    -- The two listing buttons belong to the Sales view; the bag space to the Purchases view. The totals have a
    -- line of their own above them, so no view's controls cut them.
    checkButton:SetShown(sales)
    cancelButton:SetShown(sales)
    cancelSelButton:SetShown(sales)
    autoButton:SetShown(sales)
    if sales then
        local c, n = ns.Listings.checking, ns.Listings.CountUndercut()
        -- Only what is still for sale can be undercut: sold auctions are not checked.
        local unsold = ns.Listings.CountUnsold()
                -- (The counts are in the tooltips since 0.4.0: the labels stay short, the buttons narrow.)
        checkButton:SetText(c and string.format("Checking %d/%d", c.done, c.total) or "Check undercuts")
        checkButton.count = unsold
        local open = ns.Queue.open
        checkButton:SetEnabled(open and not c and unsold > 0)
        checkButton.reason = (not open and W.AH_CLOSED) or (c and "A check is running.")
            or (unsold == 0 and "Nothing of yours is for sale.") or nil
        -- The cancel on its way shows on the button it came from (SDD 155); the other one is off meanwhile.
        local cancelling, mineSel = ns.Listings.Cancelling(), ns.Listings.CancellingSelected()
        cancelButton:SetText((cancelling and not mineSel) and "Cancelling..." or "Cancel undercut")
        cancelButton.count = n
        -- CancelAuction needs the click itself: it cannot wait for a purchase, so the button is off meanwhile.
        local buying = ns.Scanner.Buying()
        local picked = ns.Listings.CountSelected()
        cancelSelButton:SetText(mineSel and "Cancelling..." or "Cancel selected")
        cancelSelButton.count = picked
        cancelSelButton.reason = (not open and W.AH_CLOSED)
            or (buying and "A purchase is on its way: Cancel comes back as soon as it is done.")
            or (cancelling and "A cancel is on its way.")
            or (picked == 0 and "Nothing selected: click one of your open auctions (Ctrl-click for more, Shift-click "
                .. "for a range).")
            or nil
        cancelSelButton:SetEnabled(open and picked > 0 and not cancelling and not buying)
        cancelButton.reason = (not open and W.AH_CLOSED)
            or (buying and "A purchase is on its way: Cancel comes back as soon as it is done.")
            or (ns.Listings.Cancelling() and "A cancel is on its way.")
            or (n == 0 and "None of your listings is undercut by more than a cancel and a new post cost (check first).")
            or nil
        cancelButton:SetEnabled(open and n > 0 and not ns.Listings.Cancelling() and not buying)
        autoButton:SetEnabled(open)
        autoButton:SetRunning(open and ns.Listings.auto)
        autoButton:UpdateGlyph()
        autoButton.reason = not open and W.AH_CLOSED or nil
    end
end

-- Builds the window (host nil) or the pop-out of one tab (host: Widgets.PopOuts), with fresh widgets.
local function build(host)
    tabs, salesParts, purchaseControls, salesTabs, purchaseTabs, bars = {}, {}, {}, {}, {}, {}
    popTab = host and host.tab or nil
    contentTop = top0() + W.BAR_H.subtabs + 4
    local me = inst.Current()
    local function on(fn) return inst.On(me, fn) end
    if VIEWS[saved().view] and not ownView then Window.view, ownView = saved().view, saved().view end
    -- As wide as its tables need; the height is the player's.
    if host then
        f = W.Window(host.global, host.title, host.key, WIDTH, 480, WIDTH, MIN_H, "vertical")
        f.layoutName = host.key
        Window.pops.TitleButton(f, host.tab)
    else
        f = W.Window("SalvagerLedgerFrame", "Salvager Ledger", "ledger", WIDTH, 480, WIDTH, MIN_H, "vertical")
        f.layoutName = "ledger"
        Window.pops.TitleButton(f)
    end
    -- The footer, two lines: the ledger's totals (one short line of the whole width, all of them behind the chart
    -- button before it), and under them the view's actions or its bag space at the right.
    bars.footer = W.Bar(f, "footer"):PlaceBottom(8, 12, 24)
    bars.totals = W.Bar(f, "footer"):PlaceBottom(8 + W.BAR_H.footer + 4, 12, 24)
    local details = W.HelpButton(bars.totals, "Totals", function() return select(2, Window.Summary()) end, {
        glyph = "chart", left = true, up = true,
        tooltip = { "Totals", "Click to see every total of the ledger, one per line." } })
    bars.totals:Add(details, 22)
    summary = W.Label(bars.totals, "", "GameFontHighlightSmall")
    bars.totals:Add(summary, 300)
    summary:SetPoint("RIGHT", bars.totals, "RIGHT", -2, 0)
    summary:SetJustifyH("LEFT")
    summary:SetWordWrap(false)
    bars.tabs = W.Bar(f, "tabs"):Place(TABS_TOP, 12, 12)
    for _, t in ipairs({ { "sales", "Sales" }, { "purchases", "Purchases" } }) do
        local b = W.Tab(bars.tabs, t[2], on(function()
            keep()
            Window.view = t[1]
            saved().view = t[1]
            Window.Refresh()
        end))
        bars.tabs:Add(b, 90)
        tabs[t[1]] = b
    end
    -- (A pop-out has no tabs: its view starts under the title bar.)
    if host then bars.tabs:Hide() end
    W.Tooltip(tabs.purchases, "Purchases", "All gear you bought, by day (newest first), then not disenchanted and "
        .. "disenchanted. Under each one: what it was disenchanted into and what it was worth then. The Mail "
        .. "subtab has what still waits in the mail, with your bag space; Pending what you bought and have not "
        .. "disenchanted or not posted yet.")
    W.Tooltip(tabs.sales, "Sales", "Your open auctions, and what is sold with its money still to collect. The History "
        .. "subtab has the sales you have collected; Competition who undercuts you. Profit = what you get after the cut, minus what those "
        .. "materials cost you.")
    -- (Clear history is in the options, with the backups.)
        -- Each as wide as its longest label (the width authority, SDD 120), measured in the button's font.
    local function buttonW(...)
        local most = 0
        for _, t in ipairs({ ... }) do most = math.max(most, W.TextWidth(t, "GameFontNormal") or (#t * 7)) end
        return math.ceil(most) + 24
    end
    local cancelW = buttonW("Cancel undercut", "Cancelling...")
    cancelButton = W.Button(bars.footer, "Cancel undercut", cancelW, function() ns.Listings.CancelNext() end,
        "Cancels one undercut listing per click (the game wants a click for each). The materials come back by mail, "
        .. "and the auction house keeps its deposit. Needs the auction house open, and a check first.")
    -- The Sales view's actions, at the footer's right end; Cancel the last one (UI.md Actions 5).
    bars.footer:AddRight(cancelButton, cancelW)
    cancelButton:SetMotionScriptsWhileDisabled(true)
    cancelButton:HookScript("OnEnter", function(self)
        local n = rawget(self, "count")
        if n then W.AddHelp(GameTooltip, nil, n .. (n == 1 and " is" or " are") .. " undercut: each click cancels the next one.") end
        local why = self.reason
        if why then GameTooltip:AddLine(why, 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    -- Left of it: the cancel of the auctions the player selected (SDD 155), one per click as well.
    local selW = buttonW("Cancel selected", "Cancelling...")
    cancelSelButton = W.Button(bars.footer, "Cancel selected", selW, function() ns.Listings.CancelSelected() end,
        "Cancels the auctions you selected in Open auctions, one per click (the game wants a click for each), "
        .. "undercut or not. The materials come back by mail, and the auction house keeps their deposits.")
    bars.footer:AddRight(cancelSelButton, selW)
    cancelSelButton:SetMotionScriptsWhileDisabled(true)
    cancelSelButton:HookScript("OnEnter", function(self)
        local rows = ns.Listings.Selected()
        if #rows > 0 then
            local deposit, fee, unknown = ns.Listings.CancelCosts(rows)
            W.AddHelp(GameTooltip, nil, { #rows .. " selected: each click cancels the next one.",
                "Total deposits lost: " .. ns.Money(deposit, "calculated")
                    .. (unknown > 0 and string.format(" (%d posted without Salvager: "
                    .. "their deposits are not known)", unknown) or "")
                    .. (fee > 0 and (", total cancel fees " .. ns.Money(fee, "calculated")) or "") .. ".",
                "Booked in the Ledger as cancelled (the deposit lost), as Cancel undercut's cancels. Not counted as "
                    .. "lost to competitors: you chose these cancels." })
        end
        local why = self.reason
        if why then GameTooltip:AddLine(why, 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    local checkW = buttonW("Check undercuts", "Checking 999/999")
    checkButton = W.Button(bars.footer, "Check undercuts", checkW, function() ns.Listings.Check() end,
        "Searches each material you still have for sale and compares your price with the lowest listing that is not "
        .. "yours. Auctions that are sold are not checked. About one second per material. Needs the auction house "
        .. "open.")
    bars.footer:AddRight(checkButton, checkW)
    checkButton:HookScript("OnEnter", function(self)
        local n = rawget(self, "count")
        if n then
            W.AddHelp(GameTooltip, nil, n .. " of your auctions " .. (n == 1 and "is" or "are") .. " still for sale.")
            GameTooltip:Show()
        end
    end)
    W.ReasonTip(checkButton)
    -- Left of it: the check again and again (the user, 2026-11-27), one toggle: play while off, stop while on.
    autoButton = W.PlayToggle(bars.footer, 24, function()
        if not ns.Queue.open then return end
        ns.Listings.SetAuto(not ns.Listings.auto)
    end)
    autoButton:SetMotionScriptsWhileDisabled(true)
    autoButton:SetScript("OnEnter", function(self)
        W.TipOwner(self, "ANCHOR_RIGHT")
        local every = ns.Listings.AUTO_INTERVAL
        if ns.Listings.auto then
            GameTooltip:SetText("Stop checking undercuts", 1, 1, 1)
            W.AddHelp(GameTooltip, nil, string.format("On: your listings are checked every %d seconds while the auction house "
                .. "is open. Click to stop.", every))
        else
            GameTooltip:SetText("Check undercuts again and again", 1, 1, 1)
            W.AddHelp(GameTooltip, nil, string.format("Checks your listings now and again every %d seconds while the auction "
                .. "house is open, so you see an undercut after everything is posted. It waits while you buy and "
                .. "during a material scan. Off when the auction house closes. Cancel undercut stays a click.", every))
        end
        if self.reason then GameTooltip:AddLine(self.reason, 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    autoButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bars.footer:AddRight(autoButton, 24, 6)
    if not host then
        Window.autoButton, Window.checkButton, Window.cancelButton = autoButton, checkButton, cancelButton
        Window.cancelSelButton = cancelSelButton
    end
    -- The bag space (the Purchases view), where the Sales actions are in that view.
    bagLabel = W.Label(bars.footer, "", "GameFontHighlightSmall")
    bagLabel:SetPoint("RIGHT", bars.footer, "RIGHT", -2, 0)
    bagLabel:SetJustifyH("RIGHT")
    bagArea = W.HelpArea(bars.footer, bagLabel, "Bag space", Window.BAG_HELP)
    bars.footer:Track(bagLabel, "R")
    bagLabel:Hide()
    bagArea:Hide()
    list = W.List(f, { rowHeight = 22 })
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -contentTop)
    list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, FOOT)
    -- The Sales view: a title and a table for your auctions, a title and a table for the paid sales.
    local titleA = W.Label(f, "", "GameFontNormal")
    titleA:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -contentTop - 2)
    local listA = W.List(f, { rowHeight = 22 })
    listA:SetColumns(COLUMNS.listed, "listed")
    listA:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -contentTop - 20)
    listA:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -contentTop - 20)
    listA:SetHeight(120)
    local titleB = W.Label(f, "", "GameFontNormal")
    titleB:SetPoint("TOPLEFT", listA, "BOTTOMLEFT", 2, -6)
    local listB = W.List(f, { rowHeight = 22 })
    listB:SetColumns(COLUMNS.paid, "paid")
    listB:SetPoint("TOPLEFT", listA, "BOTTOMLEFT", 0, -24)
    listB:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, FOOT)
    -- A column shown or hidden with a table's chooser: the window fits its tables again.
    for _, l in ipairs({ list, listA, listB }) do
        l.onColumnsChanged = function() Window.Refresh() end
        l:SetSource(0, function() return nil end)   -- (empty until its view shows: a pop-out of another tab never fills it)
    end
    -- The bar between the two tables: drag it up or down to make one table taller and the other shorter.
    local bar = W.SplitBar(f, listA, on(salesRoom), function(part)
        if part then Window.SetSalesSplit(part) else saved().salesSplit = nil Window.Refresh() end
    end)
    -- The Sold table's Collapse all / Expand all: its + / - in the table's title band (SDD 149).
    bars.soldAll = W.GroupAllButton(listB)
    salesParts = { titleA, listA, titleB, listB, bar }
    -- The window is at least as wide as the two tables' titles (the tables alone may be narrower since their titles
    -- wrap, SDD 159).
    f.extraNeed = function()
        if not titleB:IsShown() then return 0 end
        local a = W.TextWidth(titleA:GetText() or "", "GameFontNormal") or 0
        local b = W.TextWidth(titleB:GetText() or "", "GameFontNormal") or 0
        return math.ceil(math.max(a, b) + 14 + 12)
    end
    -- The subtabs of the Sales view: what is open and what is sold; and the history.
    bars.sales = W.Bar(f, "subtabs"):Place(top0(), 12, 12)
    for _, t in ipairs({ { "open", "Auctions", "Your open auctions, and what is sold with its money still to collect." },
        { "history", "History", "The sales whose money you have taken from the mail, newest first." },
        { "competition", "Competition", "Who undercuts you: each seller whose listing was under one of your auctions, "
            .. "the most seen first, with what it cost you. Click one to see each time." } }) do
        local b = W.Subtab(bars.sales, t[2], on(function()
            keep()
            saved().salesTab = t[1]
            Window.Refresh()
        end), t[3])
        bars.sales:Add(b, t[1] == "open" and 60 or t[1] == "competition" and 84 or 60)
        salesTabs[t[1]] = b
    end
    -- The subtabs of the Purchases view: every purchase; and what waits in the mail.
    bars.purchases = W.Bar(f, "subtabs"):Place(top0(), 12, 12)
    for _, t in ipairs({ { "all", "All purchases", "All gear you bought, with what each piece was disenchanted into." },
        { "mail", "Mail", "The gear you bought with Buy whose \"Auction won\" mail you have not taken "
            .. "yet, the first bought first. The number is how many." },
        { "batch", "Pending", "The gear you bought and have not disenchanted yet (in the mail or picked up), "
            .. "and what you disenchanted whose materials are not all posted yet: what the batch cost, its average "
            .. "value, and what it has made so far. A piece leaves when all its materials are posted. The number counts "
            .. "every piece, the ones in the mail too." } }) do
        local b = W.Subtab(bars.purchases, t[2], on(function()
            keep()
            saved().purchaseTab = t[1] ~= "all" and t[1] or nil
            Window.Refresh()
        end), t[3])
        bars.purchases:Add(b, t[1] == "all" and 90 or 120)
        purchaseTabs[t[1]] = b
    end
    bars.purchases:Hide()
    if not host then
        Window.purchaseTabs, Window.bagLabel = purchaseTabs, bagLabel   -- (the specs click and read them)
        Window.bars, Window.tabs, Window.salesTabs = bars, tabs, salesTabs
        Window.salesParts = salesParts
        Window.list = list
    end
    -- The Purchases view: a search box, and filters by gear type, quality and item level band.
    do
        local pf = purchaseFilter()
        local changed = on(function()
            list.offset = 0
            Window.Refresh()
        end)
        -- The filter row: the search first, then the filters (UI.md Controls 6).
        local fbar = W.Bar(f, "filters")
        bars.purchaseFilters = fbar
        -- (The one search box of every window, Widgets.Search: the X and Escape clear it.)
        local SEARCH_HELP = "Shows the gear whose name has this text in it, in any case."
        local search = W.Search(fbar, 120, function() return purchaseFilter().search or "" end, function(text)
            purchaseFilter().search = text
            changed()
        end, SEARCH_HELP)
        fbar:AddFilter("Search", search, 120, SEARCH_HELP)
        purchaseControls = filterRow(fbar, pf, changed, false)
        -- Show: one choice, All gear first (UI.md Controls 5).
        local SHOW_HELP = "All gear you bought, only what is disenchanted, or only what is not disenchanted yet."
        local show
        show = W.Dropdown(fbar, 150, { { "all", "All gear" }, { "done", "Disenchanted" },
            { "waiting", "Not disenchanted" } },
            function(key) return purchaseFilter().show == key end,
            function(key)
                purchaseFilter().show = key
                show:Close()
                changed()
                        end, SHOW_HELP, "Show", nil, true)
        fbar:AddFilter("Show", show, 150, SHOW_HELP)
        purchaseControls[#purchaseControls + 1] = show
        -- Min disenchants (SDD 171) on a second filter row: the first is as wide as the table (UI.md Layout 6).
        bars.purchaseFilters2 = W.Bar(f, "filters")
        bars.purchaseFilters2:Hide()
        bars.purchaseMinDe = ns.MinDeBox(bars.purchaseFilters2, { view = "ledger.purchases", count = "your disenchants of the same "
            .. "gear, all time (a row is one purchase; the count is on no column)." })
        bars.purchaseAll = W.GroupAllButton(f)   -- (in the table's title band: list:SetGroupAll)
        fbar:Hide()
    end
    -- The Sold table's and the History's filter row: how the sales are grouped (SDD 146), one choice.
    for _, h in ipairs({ false, true }) do
        local GROUP_HELP = (h and "How the History groups the sales" or "How the Sold table groups the sales")
            .. ": by item (a heading per material) or by date (year, month, day; Sold is then the time of day)."
        local gbar = W.Bar(f, "filters")
        local controls = {}
        if h then
            -- The History's search and filters first (UI.md Controls 6), then Group by (2026-11-29).
            local changed = on(function()
                list.offset = 0
                Window.Refresh()
            end)
            local SEARCH_HELP = "Shows the sales of the materials whose name has this text in it, in any case."
            local search = W.Search(gbar, 110, function() return Window.HistoryFilter().search or "" end, function(text)
                Window.HistoryFilter().search = text
                changed()
            end, SEARCH_HELP)
            gbar:AddFilter("Search", search, 110, SEARCH_HELP)
            local function choice(label, key, width, options, help)
                local d
                d = W.Dropdown(gbar, width, options, function(k) return Window.HistoryFilter()[key] == k end,
                    function(k)
                        Window.HistoryFilter()[key] = k
                        d:Close()
                        changed()
                    end, help, label, nil, true)
                gbar:AddFilter(label, d, width, help)
                controls[#controls + 1] = d
            end
            choice("Show", "kind", 170, { { "all", "All" }, { "sold", "Sold" }, { "lost", "Expired or cancelled" } },
                "Every entry, only the sales, or only the auctions that expired or were cancelled (their deposit lost).")
            local PERIOD_HELP = "The entries of this time, by when they sold (or expired, or were cancelled): all "
                .. "time, " .. ns.SESSION_HELP .. ", the last 24 hours, 7 or 30 days, or on the calendar a day, one "
                .. "session or a range of days."
            local period = W.DatePicker(gbar, Window.PERIOD_W, { title = "Period", tooltip = PERIOD_HELP,
                presets = { { "day", "Last 24 hours" }, { "week", "Last 7 days" }, { "month", "Last 30 days" } },
                get = function() return Window.HistoryFilter().period end,
                set = function(k)
                    Window.HistoryFilter().period = k
                    changed()
                end, noun = "sessions", entries = Window.SessionEntries,
                entryTime = function(key) local s = sessionOf(key) return s and s.start or nil end,
                entryName = function(key) local s = sessionOf(key) return s and ns.Reports.SessionName(s) or nil end })
            gbar:AddFilter("Period", period, Window.PERIOD_W, PERIOD_HELP)
            controls[#controls + 1] = period
        end
        local drop
        drop = W.Dropdown(gbar, 80, { { "item", "Item" }, { "date", "Date" } },
            function(key) return Window.SalesGroup(h) == key end,
            on(function(key)
                drop:Close()
                if h then list.offset = 0 else salesParts[4].offset = 0 end
                Window.SetSalesGroup(h, key)
            end), GROUP_HELP, "Group by", nil, true)
        gbar:AddFilter(h and "Group by" or "Group sold by", drop, 80, GROUP_HELP)
        controls[#controls + 1] = drop
        if h then bars.historyAll = W.GroupAllButton(f) end   -- (in the table's title band: list:SetGroupAll)
        bars[h and "historyFilters" or "soldFilters"], bars[h and "historyGroup" or "soldGroup"] = gbar, drop
        bars[h and "historyControls" or "soldControls"] = controls
        gbar:Hide()
    end
    -- Competition's row: how it groups (the user, 2026-11-30).
    do
        local COMP_HELP = "How Competition groups the undercuts: by competitor (each seller, their undercuts under "
            .. "them), by material (a heading per material, its sellers under it) or by date (year, month, day; the "
            .. "sellers of that day under it, Last seen their latest time that day)."
        local cbar = W.Bar(f, "filters")
        -- The Period first (UI.md Controls 6), the shared date picker (SDD 154), then Group by.
        local PERIOD_HELP = "The undercuts of this time, by when they were seen: all time, " .. ns.SESSION_HELP
            .. ", the last 24 hours, 7 or 30 days, or on the calendar a day, one session or a range of days."
        local period = W.DatePicker(cbar, Window.PERIOD_W, { title = "Period", tooltip = PERIOD_HELP,
            presets = { { "day", "Last 24 hours" }, { "week", "Last 7 days" }, { "month", "Last 30 days" } },
            get = function() return Window.CompetitionPeriod() end,
            set = on(function(k)
                list.offset = 0
                Window.SetCompetitionPeriod(k)
            end), noun = "sessions", entries = Window.CompSessionEntries,
            entryTime = function(key) local s = sessionOf(key) return s and s.start or nil end,
            entryName = function(key) local s = sessionOf(key) return s and ns.Reports.SessionName(s) or nil end })
        cbar:AddFilter("Period", period, Window.PERIOD_W, PERIOD_HELP)
        local drop
        drop = W.Dropdown(cbar, 100, { { "name", "Competitor" }, { "material", "Material" }, { "date", "Date" } },
            function(key) return Window.CompetitionGroup() == key end,
            on(function(key)
                drop:Close()
                list.offset = 0
                Window.SetCompetitionGroup(key)
            end), COMP_HELP, "Group by", nil, true)
        cbar:AddFilter("Group by", drop, 100, COMP_HELP)
        bars.compAll = W.GroupAllButton(f)   -- (in the table's title band: list:SetGroupAll)
        bars.compFilters, bars.compGroup, bars.compPeriod, bars.compControls = cbar, drop, period, { period, drop }
        cbar:Hide()
    end
    -- Pending's Collapse all / Expand all (SDD 149): in its table's title band (list:SetGroupAll); no row of its own.
    bars.groupAll = W.GroupAllButton(f)
    f.onResize = on(function() draw() end)
    f:HookScript("OnShow", Window.Refresh)
    f:HookScript("OnHide", on(keep))
end

local function ensure()
    if not inst.main then inst.New({}, function() build(nil) end, true) end
end

-- Every tab pops out into a window of its own (SDD 138).
Window.pops = W.PopOuts({ name = "Ledger", key = "ledger",
    tabs = { { "sales", "Sales" }, { "purchases", "Purchases" } },
    build = function(h) return inst.New({ tab = h.tab }, function() build(h) end).f end,
    show = function(tab) Window.ShowView(tab) end,
    current = function() return inst.main and inst.With(inst.main, function() return Window.view end) or nil end,
    refresh = function() Window.Refresh() end })

function Window.Toggle()
    ensure()
    f.UserToggle()
end

function Window.Show()
    ensure()
    f.UserShow()
end

--- Shows the window on a tab; a tab in its own window comes to the front there.
function Window.ShowView(key)
    if not VIEWS[key] then return end
    if Window.pops.IsOut(key) then Window.pops.frames[key]:Raise() return end
    ensure()
    Window.view = key
    saved().view = key
    if f:IsShown() then Window.Refresh() else f.UserShow() end
end

--- Opens the window again if it was open the last time (the auction house opened).
function Window.Restore()
    local s = ns.db.windows.ledger
    if s and s.open then
        ensure()
        f:Show()
    end
end

--- The mini panel's Auctions (SDD 150): the Sales tab on Auctions, where that tab is (its pop-out while it is
--- out). A click while that view shows closes its window (a pop-out closed is put back); on another view it switches.
function Window.ToggleOpenAndSold()
    ensure()
    local s = saved()
    local onOpen = s.salesTab ~= "history" and s.salesTab ~= "competition"
    if Window.pops.IsOut("sales") then
        if onOpen then Window.pops.PutBack("sales", true) return end
        s.salesTab = "open"
        Window.Refresh()
        Window.pops.frames.sales:Raise()
        return
    end
    if f:IsShown() and Window.view == "sales" and onOpen then f.UserHide() return end
    s.salesTab = "open"
    Window.ShowView("sales")
end

-- The countdowns of the Sales view run: once a second while it shows, only their cells (list:RefreshLive; the whole
-- table each second took 2.4 ms at ten times the data). One that reaches 0 draws the view again.
local lastCount = 0
ns.OnTick(function()
    if GetTime() - lastCount < 1 then return end
    local due = false
    inst.Each(function()
        if not (f and f:IsShown() and Window.view == "sales") then return end
        lastCount = GetTime()
        if not (salesParts[2] and salesParts[2]:IsShown()) then return end
        local a, b = salesParts[2]:RefreshLive(), salesParts[4]:RefreshLive()
        if a or b then due = true end
    end)
    if due then Window.Refresh() end
end)

for _, e in ipairs({ "SALVAGER_LEDGER", "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS", "SALVAGER_LISTINGS",
    "SALVAGER_COMPETITION", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
    ns.On(e, function() Window.Refresh() end)
end
-- The bag space of the Purchases view is live while it shows.
ns.On("BAG_UPDATE_DELAYED", function()
    inst.Each(function() if Window.view == "purchases" then draw() end end)
end)
