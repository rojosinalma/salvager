-- Salvager: the Gear Breakdown window ("Salvager Gear Breakdown"; the user, 2026-12-01: "Clicking on a row of a table
-- that displays Gear should open a window ... similar to the salvager breakdown for materials, but for the gear").
-- Click a gear anywhere in the addon to see what it gave you: which materials came from your disenchants of it, what
-- each cost and whether it pays, the item level bands it was disenchanted in, and its auctions in the Scan list now.
-- The tables' order: By material, By item level band, Auction house. A click on a material's row opens its Materials
-- Breakdown, on a band's row its odds (ns.RowClick), on an auction's row its Gear Details.
local _, ns = ...

local Ledger, Data, W, Breakdown = ns.Ledger, ns.Data, ns.Widgets, ns.Breakdown

local Gear = {}
ns.GearBreakdown = Gear

local GREY, GOLD, GREEN, RED, WHITE = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040", "|cffffffff"
local MIN_W = 640   -- the width it opens with, before its content is measured (Widgets.FitTables sets it)

local function white(t) return WHITE .. t .. "|r" end
local function grey(t) return GREY .. t .. "|r" end
local function signed(c)
    if not c then return grey("not known") end
    c = math.floor(c + 0.5)
    if c > 0 then return GREEN .. "+" .. ns.Money(c, "column") .. "|r" end
    return (c < 0 and RED or WHITE) .. ns.Money(c, "column") .. "|r"
end
local function pct(x) return math.floor(x * 100 + 0.5) .. "%" end

local MATERIAL_COLUMNS = {
    { "Material", 150, kind = "raw", help = { "Material", "What your disenchants of this gear gave. Click one: where "
        .. "that material came from." } },
    { "Disenchants", 70, kind = "raw", help = { "Disenchants", "How many of your disenchants of this gear gave this "
        .. "material." } },
    { "Result rate", 60, kind = "calculated", formula = "the disenchants of this gear that gave it / all your "
        .. "disenchants of this gear x 100", help = { "Result rate", "How often this material came from one disenchant "
        .. "of this gear, in yours." } },
    { "Units", 50, kind = "raw", help = { "Units", "How many of this material came from this gear." } },
    { "Avg units", 60, kind = "average", formula = "the units of it from this gear / the disenchants of this gear "
        .. "that gave it", help = { "Avg units: average units", "How many came on average when a disenchant of this "
        .. "gear gave it: an average of whole units (one disenchant gives a whole number)." } },
    -- (SDD 178: this gear's own purchase prices, so the costs of its materials add up to its PP.)
    { "Average cost each", 84, kind = "average", formula = "(this gear's purchase prices x this material's value / "
        .. "the value of all materials they gave, both at the disenchants) / the units of it from them (only "
        .. "disenchants with a recorded purchase)",
        help = { "Average cost each", "What one unit cost you from this gear on average: this gear's purchase prices, "
        .. "shared over all the materials they gave by their value when disenchanted; this material's part, divided "
        .. "by its units. Only disenchants with a recorded purchase count.\n\nThe costs of all its materials add up "
        .. "to what you paid for it." } },
    { "Average price each", 84, kind = "average", formula = "the price of your last material scan (the average of the "
        .. "cheapest units) x (1 - the 5% cut)", help = { "Average price each", "What one unit brings if you sell it "
        .. "at the price of your last material scan, after the 5% cut. That price is the average of the cheapest "
        .. "units listed." } },
    { "Expected profit each", 84, kind = "estimate", formula = "Average price each - Average cost each",
        help = { "Expected profit each", "Average price each minus Average cost each: expected, not sold yet.\n\n"
        .. "+ green: each unit from this gear sells for more than it cost you. - red: it costs you more than it sells "
        .. "for now." } },
}
local BAND_COLUMNS = {
    { "Band", 190, kind = "raw", help = { "Band", "The gear type, quality and item level band your disenchants of this "
        .. "gear were in. Click one: the disenchant odds of that band." } },
    { "Disenchants", 70, kind = "raw", help = { "Disenchants", "How many disenchants of this gear you made in this "
        .. "band." } },
    { "Units", 50, kind = "raw", help = { "Units", "How many units of all materials they gave." } },
    { "Total purchase price (PP)", 90, kind = "calculated", formula = "the sum of the purchase prices of these "
        .. "disenchants (only those with a recorded purchase)", help = { "Total purchase price (PP)", "What the pieces "
        .. "of these disenchants cost you together. Only disenchants with a recorded purchase count: hover the row "
        .. "for how many." } },
    { "Expected materials value (EMV)", 90, kind = "estimate", formula = "the sum of the values of the materials of "
        .. "these disenchants at their prices (after the cut) when each was disenchanted",
        help = { "Expected materials value (EMV)", "What their materials were worth at the prices of the moment of "
        .. "each disenchant, after the cut. Expected: not what they sold for." } },
    { "Expected materials profit (EMP)", 90, kind = "estimate", formula = "EMV - PP: Expected materials value (EMV) - "
        .. "Total purchase price (PP)", help = { "Expected materials profit (EMP)", "EMV - PP: the value of the "
        .. "materials at the prices of each disenchant, minus what you paid. Expected: not what they sold for.\n\n"
        .. "+ green: it pays at those prices. - red: it does not." } },
}
-- The gear's auctions in the Scan list. No seller (the user, 2026-12-01).
local AUCTION_COLUMNS = {
    { "Purchase price (PP)", 90, kind = "raw", help = { "Purchase price (PP)", "The buyout of one auction of this "
        .. "gear in the Scan list. Click the row: its Gear Details." } },
    { "Item level", 60, kind = "raw", help = { "Item level", "The item level of that auction's piece." } },
    { "Expected disenchant value (EDV)", 90, kind = "estimate", formula = "the sum over the materials of the band of "
        .. "(rate x average units x price now x median sell price ratio x 0.95 (the cut) - the deposits lost per unit "
        .. "sold)", help = { "Expected disenchant value (EDV)", "What one "
        .. "disenchant of it is worth on average over many pieces at today's prices, times the sell price ratio, after "
        .. "the cut, less the deposits lost; one disenchant "
        .. "gives one of its outcomes." } },
    { "Expected profit (EP)", 90, kind = "estimate", formula = "EDV - PP", help = { "Expected profit (EP)",
        "EDV - PP: the expected disenchant value minus the buyout, an average over many pieces." } },
    { "Expected return (ER %)", 60, kind = "estimate", formula = "EP / PP x 100", help = { "Expected return (ER %)",
        "EP / PP: the expected profit as a share of the buyout." } },
}
Gear.COLUMNS = { material = MATERIAL_COLUMNS, band = BAND_COLUMNS, auction = AUCTION_COLUMNS }   -- (the specs read them)

--- Is this something the Gear Breakdown can show? A gear: armor or a weapon, or what you disenchanted; never a
--- material or an Arcane Salvager item.
function Gear.Is(itemID)
    if type(itemID) ~= "number" or Data.MATERIAL_BY_ID[itemID] or Data.SALVAGER_ITEM_BY_ID[itemID] then return false end
    local classID = ns.ClassOf(itemID)
    if classID == Data.CLASS_ARMOR or classID == Data.CLASS_WEAPON then return true end
    return Ledger.GearBreakdown(ns.db.ledger, itemID).all > 0
end

--- The gear's name as the tables show it: its link (in its quality's colour), else its name.
function Gear.Name(itemID, link)
    return link or (ns.GetItemInfo(itemID)) or ("gear " .. tostring(itemID))
end

local function known(n)
    return { string.format("Its costs rest on %d %s with a recorded purchase.", n, n == 1 and "disenchant" or "disenchants") }
end

--- By material: one row per material your disenchants of the gear gave, in the materials' order (UI.md Tables 16).
function Gear.MaterialRows(b)
    local rows = {}
    -- Min disenchants (SDD 171): a material stays with at least that many Disenchants (its column).
    local mats, hidden = ns.MinDe.Keep(b.mats, ns.MinDisenchants(), function(m) return m.gave end)
    Gear.hiddenMats = hidden
    if hidden > 0 and #mats == 0 then return Breakdown.Emptied("material") end
    for _, m in ipairs(mats) do
        local price = ns.PriceOf(m.id)
        local nowEach = price and math.floor(price * (1 - ns.Cut()) + 0.5) or nil
        local costEach = m.knownUnits > 0 and (m.cost / m.knownUnits) or nil
        local perUnit = (nowEach and costEach) and (nowEach - costEach) or nil
        rows[#rows + 1] = { itemID = m.id,
            cells = { ns.MaterialName(m.id), white(tostring(m.gave)), white(pct(m.gave / b.all)), white(tostring(m.units)),
                white(string.format("%.2f", m.units / m.gave)),
                costEach and white(ns.Money(costEach, "column")) or grey("not known"),
                nowEach and white(ns.Money(nowEach, "column")) or grey("no price"), signed(perUnit) },
            sort = { Data.MaterialRank(m.id), m.gave, m.gave / b.all, m.units, m.units / m.gave, costEach, nowEach, perUnit },
            notes = known(b.known) }
    end
    if #rows == 0 then rows[1] = { cells = { grey("No disenchant of this gear yet.") }, span = true } end
    return rows
end

--- By item level band: grouped the one way (gear type, quality, then each band by its range), headings that open and
--- close (remembered).
function Gear.BandRows(b)
    local entries = {}
    local bands, hidden = Breakdown.Kept(b.bands)
    Gear.hiddenBands = hidden
    if hidden > 0 and #bands == 0 then return Breakdown.Emptied("band") end
    for _, s in ipairs(bands) do
        entries[#entries + 1] = { quality = s.quality, classID = s.classID, band = s.band, row = {
            cells = { "", white(tostring(s.all)), white(tostring(s.units)),
                s.known > 0 and white(ns.Money(s.paid, "column")) or grey("not known"),
                s.known > 0 and white(ns.Money(s.got, "column")) or grey("not known"),
                s.known > 0 and signed(s.got - s.paid) or grey("not known") },
            sort = { s.band, s.all, s.units, s.known > 0 and s.paid or nil, s.known > 0 and s.got or nil,
                s.known > 0 and (s.got - s.paid) or nil },
            notes = known(s.known) } }
    end
    if #entries == 0 then return { { cells = { grey("No disenchant of this gear yet.") }, span = true } } end
    return ns.GroupedRows(entries, function(e) return e.row end,
        function(_, label) return { group = true, cells = { label } } end, nil,
        { collapsed = ns.GroupState("gearbreakdown.bands"), changed = function() Gear.Refresh() end })
end

--- Auction house: the gear's auctions in the Scan list now, the cheapest first.
function Gear.AuctionRows(itemID)
    local deals = {}
    for _, d in ipairs(ns.Scanner.deals) do if d.itemID == itemID then deals[#deals + 1] = d end end
    table.sort(deals, function(a, b) return a.buyout < b.buyout end)
    local rows = {}
    for _, d in ipairs(deals) do
        local ret = ns.Scanner.Return(d)
        rows[#rows + 1] = { deal = d, onClick = function() ns.GearWindow.Open(d) end,
            cells = { white(ns.Money(d.buyout, "column")), white(tostring(d.ilvl or "?")),
                white(ns.Money(d.value, "column")), signed(d.profit),
                (ret > 0 and GREEN .. "+" or ret < 0 and RED or WHITE) .. pct(ret) .. "|r" },
            sort = { d.buyout, d.ilvl, d.value, d.profit, ret },
            notes = { "Click: Gear Details of this auction." } }
    end
    if #rows == 0 then
        rows[1] = { cells = { grey("No auction of this gear in the Scan list now: the gear scan lists the auctions "
            .. "under your buy limits.") }, span = true }
    end
    return rows
end

--- The two lines above the tables.
function Gear.Summary(b)
    local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end
    local line1 = string.format("%sYour disenchants of it|r %d    %sMaterials from them|r %s", GOLD, b.all, GOLD,
        count(b.units, "unit", "units"))
    local line2
    if b.known > 0 then
        line2 = string.format("%sTotal purchase price (PP)|r %s    %sExpected materials value (EMV)|r %s    "
            .. "%sExpected materials profit (EMP)|r %s    (over %s with a recorded purchase)", GOLD,
            ns.Money(b.paid, "calculated"), GOLD, ns.Money(b.got, "estimate"), GOLD, signed(b.got - b.paid),
            count(b.known, "disenchant", "disenchants"))
    else
        line2 = grey(b.all > 0 and "No disenchant of it has a recorded purchase: its costs are not known."
            or "Buy and disenchant it to fill the tables.")
    end
    return line1, line2
end

local f, stack, summary, icon, name

function Gear.Refresh()
    if not f or not f:IsShown() or not Gear.itemID then return end
    local id = Gear.itemID
    local b = Ledger.GearBreakdown(ns.db.ledger, id)
    Gear.link = Gear.link or b.link
    icon:SetTexture(W.IconOf(id))
    name:SetText(Gear.Name(id, Gear.link))
    local l1, l2 = Gear.Summary(b)
    summary[1]:SetText(l1)
    summary[2]:SetText(l2)
    stack.titles[1]:SetText(GOLD .. "By material|r")
    stack.titles[2]:SetText(GOLD .. "By item level band|r")
    stack.titles[3]:SetText(GOLD .. "Auction house|r" .. GREY .. "  its auctions in the Scan list now|r")
    stack.lists[2]:SetGroupAll(Gear.bandsAll, { ns.GroupState("gearbreakdown.bands") }, Gear.Refresh)
    local mats, bands = Gear.MaterialRows(b), Gear.BandRows(b)
    ns.MinDe.SetHidden("gearbreakdown", (Gear.hiddenMats or 0) + (Gear.hiddenBands or 0))
    Gear.minDe:Update()
    stack.Show({ mats, bands, Gear.AuctionRows(id) })
    -- As wide as its tables and its heading need, no wider; another gear is a new view (SDD 113, 120).
    W.FitTables(f, stack.lists, id)
end

local function build()
    f = W.Window("SalvagerGearBreakdownFrame", "Salvager Gear Breakdown", "gearbreakdown", MIN_W, 620, MIN_W,
        490 + Breakdown.FILTER_H)
    f.layoutName = "gearbreakdown"
    icon, name, summary = Breakdown.Heading(f)
    Gear.minDe, Gear.filters = Breakdown.MinDeRow(f, 98, "gearbreakdown", "the row's Disenchants: your disenchants "
        .. "of this gear that gave the material (By material), or of this gear in the band (By item level band), "
        .. "all time.")
    stack = Breakdown.Stack({ f = f, top = 104 + Breakdown.FILTER_H, bottom = 14, refresh = function() Gear.Refresh() end,
        parts = { { columns = MATERIAL_COLUMNS, id = "gearbreakdown.material" },
            { columns = BAND_COLUMNS, id = "gearbreakdown.band" },
            { columns = AUCTION_COLUMNS, id = "gearbreakdown.auction", rowHeight = 20 } } })
    Gear.stack = stack   -- (the specs read it)
    -- The band table's Collapse all / Expand all: its + / - in the table's title band (SDD 149).
    Gear.bandsAll = W.GroupAllButton(stack.lists[2])
    f.extraNeed = function()
        return Breakdown.HeadingNeed(name, { summary[1], summary[2], stack.titles[1], stack.titles[2], stack.titles[3] })
    end
    f.onResize = Gear.Refresh
    f:HookScript("OnShow", Gear.Refresh)
end

--- Opens the window for a gear (`link`: its link where the row had one, for its name in its quality's colour).
function Gear.Open(itemID, link)
    if not Gear.Is(itemID) then return end
    if not f then build() end
    Gear.itemID, Gear.link = itemID, link
    f:Show()
    if f.Raise then f:Raise() end
    Gear.Refresh()
end

for _, e in ipairs({ "SALVAGER_LEDGER", "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS", "SALVAGER_DEALS" }) do
    ns.On(e, function() Gear.Refresh() end)
end
