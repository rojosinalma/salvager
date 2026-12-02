-- Salvager: the Day Details window ("Salvager Day Details"; the user, 2026-12-02: "In the profit tab of the charts,
-- when clicking on a day, open a window with the details of that particular day ... The window we open shows what was
-- sold through auctions in materials and the gear they were obtained from. Give Gear and Materials subtabs in that
-- window."). One day of the Charts' Profit view (Ledger.Day): the materials sold on it, and the gear those units came
-- from, whenever it was bought; both add up to the day's profit. A click on a material's row opens its Materials
-- Breakdown, on a gear's row its Gear Breakdown (ns.RowClick).
local _, ns = ...

local Ledger, Data, W = ns.Ledger, ns.Data, ns.Widgets

local Day = {}
ns.Day = Day

local GREY, GOLD, GREEN, RED, WHITE = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040", "|cffffffff"
local MIN_W = 420   -- the width it opens with, before its content is measured (Widgets.FitTables sets it)
local HEAD_TOP, TABS_TOP = 30, 54
local LINES_TOP = TABS_TOP + W.BAR_H.subtabs + 6
local LIST_TOP = LINES_TOP + 2 * 16 + 6

local TRACE = "which sales took the materials of each disenchant, first in, first out (the units carry no tag of "
    .. "their piece: an estimate)"
local MATERIAL_COLUMNS = {
    { "Material", 150, kind = "raw", help = { "Material", "What sold on this day. Click one: where that material "
        .. "came from." } },
    { "Sales", 50, kind = "raw", help = { "Sales", "The sales of this material on this day. An auction cancelled "
        .. "or run out is no sale." } },
    { "Total units sold", 60, kind = "calculated", formula = "the units of these sales added up (units with a "
        .. "recorded cost)", help = { "Total units sold", "How many units these sales sold." } },
    { "Net you got", 80, kind = "calculated", formula = "the sum of these sales, each after the auction house cut "
        .. "(units with a recorded cost)", help = { "Net you got", "What the sales brought, after the cut." } },
    { "Cost total", 80, kind = "calculated", formula = "the sum over the units sold of each unit's avg cost when "
        .. "it sold: its share of the purchase price of the gear of its band", help = { "Cost total", "The part of "
        .. "what you paid for the gear that went to the units sold. That gear was bought on this day or before it." } },
    { "Deposits lost total", 70, kind = "calculated", formula = "the sum of the deposits of the material's auctions "
        .. "that were cancelled or ran out on this day", help = { "Deposits lost total", "Deposits of auctions that "
        .. "were cancelled or ran out on this day." } },
    { "Actual profit total", 80, kind = "calculated", formula = "Net you got - Cost total - Deposits lost total",
        help = { "Actual profit total", "You got, minus the cost of the units sold, minus the deposits lost. The "
        .. "Total row is the day's profit in the Charts." } },
}
local GEAR_COLUMNS = {
    { "Gear", 200, kind = "raw", help = { "Gear", "The gear the units sold on this day came from, whenever you "
        .. "bought it. Click one: what that gear gave you." } },
    W.ItemLevelColumn("The gear's item level, as it was when you disenchanted it."),
    { "Estimated pieces", 60, kind = "estimate", formula = "the disenchants of this gear that gave a unit sold on "
        .. "this day, by the trace: " .. TRACE, help = { "Estimated pieces", "How many pieces of this gear had a "
        .. "unit of theirs sold on this day." } },
    { "Estimated units sold", 60, kind = "estimate", formula = "the units sold on this day that the trace gives to "
        .. "this gear: " .. TRACE, help = { "Estimated units sold", "How many of the units sold on this day came "
        .. "from this gear." } },
    { "Net you got share", 80, kind = "calculated", formula = "each sale's amount after the cut x this gear's "
        .. "units in it / the sale's units, added up", help = { "Net you got share", "This gear's part of what the "
        .. "day's sales brought, after the cut." } },
    { "Cost share", 80, kind = "calculated", formula = "each sale's cost (its units' avg cost when it sold) x this "
        .. "gear's units in it / the sale's units, added up", help = { "Cost share", "This gear's part of the cost of "
        .. "the units sold: the cost the sale was booked with, not this gear's own purchase price." } },
    { "Deposits lost share", 70, kind = "calculated", formula = "each material's deposits lost on this day x this "
        .. "gear's units of it sold on this day / all its units sold on this day, added up",
        help = { "Deposits lost share", "This gear's part of the deposits of auctions that were cancelled or ran out "
        .. "on this day." } },
    { "Actual profit share", 80, kind = "calculated", formula = "Net you got share - Cost share - Deposits lost share",
        help = { "Actual profit share", "This gear's part of the day's profit. The Total row is the day's profit in "
        .. "the Charts." } },
}
Day.COLUMNS = { materials = MATERIAL_COLUMNS, gear = GEAR_COLUMNS }   -- (the specs read them)
local TABS = {
    { "materials", "Materials", "What sold on this day, by material." },
    { "gear", "Gear", "The gear the units sold on this day came from, whenever you bought it." },
}

local function white(t) return WHITE .. t .. "|r" end
local function grey(t) return GREY .. t .. "|r" end
local function note(text) return { cells = { grey(text) }, span = true } end
local function money(c) return white(ns.MoneyColumn(c, "column")) end
local function signed(c)
    if c == 0 then return money(0) end
    return (c > 0 and (GREEN .. "+") or RED) .. ns.MoneyColumn(c, "column") .. "|r"
end
local function lost(c) return c > 0 and (RED .. "-" .. ns.MoneyColumn(c, "column") .. "|r") or grey("-") end

local function dayOf(t) return ns.Util.FormatDate(t or 0) end

--- The day's numbers (Ledger.Day), on the Times option's clock.
function Day.Data(day) return Ledger.Day(ns.db.ledger, day, dayOf) end

--- The newest day with a sale or a deposit lost, or nil.
function Day.Latest()
    local best
    local l = ns.db.ledger
    for _, s in ipairs(l.sales) do if s.t and (not best or s.t > best) then best = s.t end end
    for _, b in ipairs(l.archive and l.archive.s or {}) do
        local t = (b.n or 0) > 0 and math.floor(b.ts / b.n) or nil
        if t and (not best or t > best) then best = t end
    end
    return best and dayOf(best) or nil
end

local ROLLED = "The sales of this day are rolled up (Options, Data, Days kept in full): its sums above stay, the "
    .. "single sales and their gear are gone."

local function total(cells)
    return { rule = "under", bold = true, pinned = true, cells = cells }
end

--- The Materials subtab: one row per material sold (or with a deposit lost) on the day, in the materials' order; the
--- totals first.
function Day.MaterialRows(d)
    if d.rolled then return { note(ROLLED) } end
    if #d.mats == 0 then return { note("No sale and no deposit lost on this day.") } end
    local mats = {}
    for i, m in ipairs(d.mats) do mats[i] = m end
    Data.SortMaterials(mats, function(m) return m.id end)
    local rows = { total({ "Total", white(tostring(d.sales)), white(tostring(d.units)), money(d.net), money(d.cost),
        lost(d.deposits), signed(d.profit) }) }
    for _, m in ipairs(mats) do
        rows[#rows + 1] = { itemID = m.id,
            cells = { ns.MaterialText(m.id), white(tostring(m.sales)), white(tostring(m.units)), money(m.net),
                money(m.cost), lost(m.deposits), signed(m.profit) },
            sort = { Data.MaterialRank(m.id), m.sales, m.units, m.net, m.cost, m.deposits, m.profit } }
    end
    return rows
end

--- The Gear subtab: one row per gear the units sold came from, the most pieces first; the totals first; the units
--- no disenchant explains last.
function Day.GearRows(d)
    if d.rolled then return { note(ROLLED) } end
    local traced = 0
    for _, g in ipairs(d.gear) do if not g.none then traced = traced + 1 end end
    if traced == 0 then
        return { note(d.sales == 0 and "No sale on this day: no gear to show."
            or "No unit sold on this day came from a disenchant on record (your stock from before the addon, bought "
                .. "or crafted materials): no gear to show.") }
    end
    local pieces = 0
    for _, g in ipairs(d.gear) do pieces = pieces + (g.pieces or 0) end
    local rows = { total({ "Total", "", white(tostring(pieces)), white(tostring(d.units)), money(d.net),
        money(d.cost), lost(d.deposits), signed(d.profit) }) }
    for _, g in ipairs(d.gear) do
        local cells = { g.none and grey("No gear on record") or ns.GearBreakdown.Name(g.itemID, g.link),
            g.none and "" or ns.GearLevelText(g), g.none and grey("-") or white(tostring(g.pieces)),
            white(tostring(g.units)), money(g.net), money(g.cost), lost(g.deposits), signed(g.profit) }
        rows[#rows + 1] = { itemID = not g.none and g.itemID or nil, link = g.link, cells = cells,
            sort = { not g.none and tostring(g.link or g.itemID) or nil, ns.GearLevel(g), not g.none and g.pieces or nil,
                g.units, g.net, g.cost, g.deposits, g.profit },
            notes = g.none and { "Units sold that no disenchant on record explains (your stock from before the addon, "
                .. "bought or crafted materials), and the deposits lost of materials with no sale on this day." }
                or nil }
    end
    return rows
end

--- The two lines under the subtabs: the day's numbers, the same in both.
function Day.Summary(d)
    local line1 = string.format("%sSales|r %d    %sTotal units sold|r %d    %sDeposits lost|r %d", GOLD, d.sales,
        GOLD, d.units, GOLD, d.lost)
    local line2 = string.format("%sNet you got|r %s    %sCost total|r %s    %sDeposits lost total|r %s    "
        .. "%sTotal actual profit|r %s", GOLD, ns.Money(d.net, "calculated"), GOLD, ns.Money(d.cost, "calculated"),
        GOLD, (d.deposits > 0 and (RED .. "-") or WHITE) .. ns.Money(d.deposits, "calculated") .. "|r", GOLD,
        (d.profit > 0 and (GREEN .. "+") or d.profit < 0 and RED or WHITE) .. ns.Money(d.profit, "calculated") .. "|r")
    return line1, line2
end

local f, list, heading, summary, tabs

local function saved() return ns.db.windows.day end

function Day.Refresh()
    if not f or not f:IsShown() or not Day.day then return end
    local d = Day.Data(Day.day)
    heading:SetText(Day.day)
    local l1, l2 = Day.Summary(d)
    summary[1]:SetText(l1)
    summary[2]:SetText(l2)
    for key, b in pairs(tabs) do b:SetSelected(key == Day.tab) end
    local gear = Day.tab == "gear"
    local rows = gear and Day.GearRows(d) or Day.MaterialRows(d)
    list:SetColumns(gear and GEAR_COLUMNS or MATERIAL_COLUMNS, "day." .. Day.tab)
    list:SetSource(#rows, function(i) return rows[i] end)
    list:Refresh()
    -- As wide as its table and its lines need, no wider; the other subtab is a new view (SDD 113, 120).
    W.FitTables(f, { list }, Day.tab)
end

local function build()
    f = W.Window("SalvagerDayFrame", "Salvager Day Details", "day", MIN_W, 340, MIN_W,
        LIST_TOP + W.TABLE_MIN + 14)
    f.layoutName = "day"
    Day.tab = saved().tab == "gear" and "gear" or "materials"
    heading = W.Label(f, "", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -HEAD_TOP)
    local bar = W.Bar(f, "subtabs"):Place(TABS_TOP, 12, 12)
    tabs = {}
    for _, t in ipairs(TABS) do
        local b = W.Subtab(bar, t[2], function()
            Day.tab = t[1]
            saved().tab = t[1]
            Day.Refresh()
        end, t[3])
        bar:Add(b, 70)
        tabs[t[1]] = b
    end
    summary = {}
    for i = 1, 2 do
        local l = W.Label(f, "", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -LINES_TOP - (i - 1) * 16)
        l:SetJustifyH("LEFT")
        l:SetWordWrap(false)
        summary[i] = l
    end
    W.HelpArea(f, summary[1], "Sales", { "The sales of this day: an auction cancelled or run out is no sale, its "
        .. "deposit only lowers the profit.", "Units with no recorded cost are left out, as in the Charts' Profit.",
        "How Total units sold is made: the units of these sales added up." })
    W.HelpArea(f, summary[2], "Total actual profit", { "What the day's sales made: what you got after the cut minus "
        .. "what the materials cost you. It is the gold of this day's sales, whenever their gear was bought.",
        "The cost of a unit is its avg cost when it sold: its share of the purchase price of the gear of its band.",
        "How it is made: Net you got - Cost total - Deposits lost total, over the day's sales and deposits lost. "
            .. "The Charts' Profit row of this day is the same sum." })
    list = W.List(f, { rowHeight = 22 })
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -LIST_TOP)
    list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)
    list.onColumnsChanged = function() Day.Refresh() end
    Day.list, Day.tabs, Day.summary = list, tabs, summary   -- (the specs read them)
    f.extraNeed = function()
        local w = 0
        for _, l in ipairs({ heading, summary[1], summary[2] }) do
            w = math.max(w, 14 + (tonumber((l:GetStringWidth())) or 0) + 14)
        end
        return math.ceil(w)
    end
    f.onResize = Day.Refresh
    f:HookScript("OnShow", Day.Refresh)
    -- (The Charts' Profit row of the day has the picked band while this window shows it.)
    f:HookScript("OnHide", function() if ns.Market and ns.Market.Refresh then ns.Market.Refresh() end end)
end

--- The day on show ("YYYY-MM-DD"), or nil while the window is closed.
function Day.Shown() return f and f:IsShown() and Day.day or nil end

--- Opens the window for a day ("YYYY-MM-DD" on the Times option's clock).
function Day.Open(day)
    if type(day) ~= "string" or not day:match("^%d%d%d%d%-%d%d%-%d%d$") then return end
    if not f then build() end
    Day.day = day
    f:Show()
    if f.Raise then f:Raise() end
    Day.Refresh()
end

for _, e in ipairs({ "SALVAGER_LEDGER", "SALVAGER_SETTINGS" }) do
    ns.On(e, function() Day.Refresh() end)
end
