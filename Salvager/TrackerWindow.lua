-- Salvager: the Tracker window (SDD 150). A small window of the gold on its way: the materials sold whose money is
-- not collected yet. At the top, always: the gold to collect after the cut (the Ledger's Waiting, Ledger.Waiting),
-- what is in the mail already, and the countdowns to the next and the last arrival. Under it the sold materials, one
-- heading per material with its sales: the table's title band opens and closes it (closed at first, remembered).
-- The countdowns run once a second while it shows (their cells only, as the Ledger's Sales view).
local _, ns = ...

local Ledger, Data, W = ns.Ledger, ns.Data, ns.Widgets

local Tracker = {}
ns.Tracker = Tracker

local GREY, GOLD = "|cff808080", "|cffffd100"
local ROW_H, TOP, INDENT = 20, 28, 22
local MAX_ROWS = 14         -- rows shown before the table scrolls (the window stays small)
local W0, H0 = 260, 120     -- the size it opens with (Widgets.FitTables and Tracker.Refresh set it)

local f, summary, list
local lastCount = 0

local function countdown(n) return ns.LedgerWindow.Countdown(n) end
local function units(n) return n .. (n == 1 and " unit" or " units") end
local function salesN(n) return n .. (n == 1 and " sale" or " sales") end
local IN_MAIL = "in the mail"

--- The gold on its way, from the ledger now: `total` (Ledger.Waiting: after the cut, not collected), `n` sales,
--- `ready` (the part whose money is due: in the mail), `next` and `last` (seconds to the next and the last arrival
--- still to come, nil when none), `units`, and `groups`: one per material in the materials' order (Data.SortMaterials),
--- { id, units, gold, last (seconds to its last arrival, 0 when all is in the mail), sales = { { s, units, gold,
--- left } } }, its sales the first to arrive first ("in the mail" ones first).
function Tracker.Data(now)
    now = now or time()
    local state = ns.db.ledger
    local out = { units = 0, ready = 0, groups = {} }
    out.total, out.n = Ledger.Waiting(state)
    local byId = {}
    for _, s in ipairs(state.sales) do
        local gold = Ledger.WaitingShare(s)
        if gold then
            local due = Ledger.MoneyDue(s)
            local left = due and math.max(0, due - now) or 0
            local g = byId[s.id]
            if not g then
                g = { id = s.id, units = 0, gold = 0, last = 0, sales = {} }
                byId[s.id] = g
                out.groups[#out.groups + 1] = g
            end
            g.units, g.gold, g.last = g.units + s.unpaid, g.gold + gold, math.max(g.last, left)
            g.sales[#g.sales + 1] = { s = s, units = s.unpaid, gold = gold, left = left }
            out.units = out.units + s.unpaid
            if left <= 0 then
                out.ready = out.ready + gold
            else
                out.next = math.min(out.next or left, left)
                out.last = math.max(out.last or left, left)
            end
        end
    end
    for _, g in ipairs(out.groups) do
        table.sort(g.sales, function(a, b)
            if a.left ~= b.left then return a.left < b.left end
            return (a.s.t or 0) < (b.s.t or 0)
        end)
    end
    Data.SortMaterials(out.groups, function(g) return g.id end)
    return out
end

-- A time left cell: "in the mail", or a countdown that runs (row.live; at 0 the window draws again).
local function timeCell(row, col, left, built)
    if left <= 0 then return IN_MAIL end
    row.live = row.live or {}
    row.live[col] = function()
        local n = left - (time() - built)
        return countdown(n), n
    end
    return countdown(left)
end

local AMOUNT_HELP = { "Total gold to collect", "What you get for the materials you sold and have not taken from the "
    .. "mail yet, after the auction house's cut: each sale's amount x (1 - the cut), added up. The same sum as Waiting "
    .. "in the Ledger's Sales.",
    "The money comes by mail about an hour after a sale; take it from any mailbox." }

--- The summary's rows (the inset at the top): in the mail now, the next and the last arrival.
--- @return table rows, string the amount column's title
function Tracker.SummaryRows(d, built)
    if d.n == 0 then
        return { { cells = { GREY .. "No gold is on its way: no sale waits for its mail.|r" }, span = true,
            tip = { "No gold is on its way", "A sale shows here from the moment it sells until you take its money "
                .. "from the mail." } } }, ""
    end
    local rows = {}
    if d.ready > 0 then
        rows[#rows + 1] = { cells = { "Total in the mail now", ns.Money(d.ready, "calculated") }, tip = {
            "Total in the mail now", "The money of these sales is due: it waits in your mailbox. Each sale's amount "
            .. "after the cut, added up." } }
    end
    if d.next then
        local one = d.next == d.last
        local row = { tip = { one and "Arrives in" or "Next arrives in", "The time until the next sale's money is in "
            .. "your mailbox." } }
        row.cells = { one and "Arrives in" or "Next arrives in", timeCell(row, 2, d.next, built) }
        rows[#rows + 1] = row
        if not one then
            local last = { tip = { "Last arrives in", "The time until the money of every sale is in your mailbox." } }
            last.cells = { "Last arrives in", timeCell(last, 2, d.last, built) }
            rows[#rows + 1] = last
        end
    end
    return rows, ns.Money(d.total, "column")
end

--- The sold materials' rows (open: the totals first, a heading per material, its sales under it).
function Tracker.Rows(d, built)
    local rows = {}
    local total = { bold = true, pinned = true, rule = "under",
        tip = { "Total", "Every sale whose money is on its way or in your mail, after the cut." } }
    total.cells = { "Total" .. GREY .. "  " .. salesN(d.n) .. "|r", tostring(d.units), ns.Money(d.total, "column"),
        timeCell(total, 4, d.last or 0, built) }
    rows[1] = total
    local state = ns.GroupState("tracker")
    for _, g in ipairs(d.groups) do
        local head = { group = true, item = true, itemID = g.id }
        head.cells = { GOLD .. (ns.MaterialName(g.id) or tostring(g.id)) .. "|r" .. GREY .. "  " .. salesN(#g.sales)
            .. "|r", tostring(g.units), ns.Money(g.gold, "column"), timeCell(head, 4, g.last, built) }
        rows[#rows + 1] = head
        if ns.HeadingToggle(head, state, "i" .. tostring(g.id), Tracker.Refresh) then
            for _, x in ipairs(g.sales) do
                local s = x.s
                local row = { itemID = s.id, indent = INDENT, tip = { ns.MaterialName(s.id) or tostring(s.id),
                    string.format("Sold %s: %s%s.", ns.Util.FormatDateTime(s.t or 0), units(s.count or x.units),
                        s.each and (" at " .. ns.Money(s.each, "raw") .. " each") or ", the price each not known"),
                    x.units < (s.count or x.units) and (units(x.units) .. " of them still to collect.") or nil } }
                row.cells = { ns.Util.FormatDateTime(s.t or 0), tostring(x.units), ns.Money(x.gold, "column"),
                    timeCell(row, 4, x.left, built) }
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

local COLUMNS = {
    { "Sold materials", 120, key = "Sold materials", sort = false, kind = "raw", help = { "Sold materials",
        "A heading per material, with its sales under it: when each sold.",
        "A click on this title band opens or closes the table." } },
    { "Units", 40, key = "Units", sort = false, kind = "raw", help = { "Units", "The units sold whose money is not "
        .. "collected yet." } },
    { "Net you get", 80, key = "Gold", sort = false, kind = "calculated", formula = "the sale's amount x (1 - the "
        .. "auction house's cut), for its units not collected yet; a heading's and the Total's: their sales added up",
        help = { "Net you get", "What you get for them, after the auction house's cut." } },
    { "Time left", 62, key = "Time left", sort = false, kind = "raw", sample = "00:00:00", help = { "Time left",
        "The time until the money is in your mailbox; a heading's, until its last sale's is.",
        "\"in the mail\": the money is due: take it from the mailbox." } },
}

--- Is the table open (closed at first, remembered in ns.GroupState("tracker.window"))?
function Tracker.IsOpen() return ns.GroupState("tracker.window").open and true or false end
function Tracker.SetOpen(open)
    ns.GroupState("tracker.window").open = open and true or nil
    Tracker.Refresh()
end

--- Draws the window from the ledger now: the summary, the table (open or closed), the size that fits them.
local drawing = false
function Tracker.Refresh()
    if not f or not f:IsShown() or drawing then return end
    drawing = true
    local ok, err = pcall(Tracker.Draw)
    drawing = false
    if not ok then error(err, 0) end
end

function Tracker.Draw()
    local now = time()
    local d = Tracker.Data(now)
    Tracker.shown = d   -- (the specs read it)
    local srows, amount = Tracker.SummaryRows(d, now)
    summary:SetColumns({ { "Total gold to collect", 120, key = "What", kind = "raw", help = AMOUNT_HELP },
        { W.CellText(amount), 90, key = "Amount", kind = "label", sample = "00:00:00", help = AMOUNT_HELP },
        statement = true })
    summary:SetSource(#srows, function(i) return srows[i] end)
    local summaryH = (#srows + 1) * ROW_H + 4
    summary:SetHeight(summaryH)
    local has = d.n > 0
    list:SetShown(has)
    local listH = 0
    if has then
        local open = Tracker.IsOpen()
        local rows = open and Tracker.Rows(d, now) or {}
        list.titleOpen = open
        list.onTitleClick = function() Tracker.SetOpen(not Tracker.IsOpen()) end
        list:SetColumns(COLUMNS, "tracker")
        list:SetSource(#rows, function(i) return rows[i] end)
        listH = (math.min(#rows, MAX_ROWS) + 1) * ROW_H + 4
        list:SetHeight(listH)
        listH = listH + 6
    end
    f:SetHeight(TOP + summaryH + listH + 12)
    summary:Refresh()
    if has then
        list:Refresh()
        -- (Its title band as tall as its wrapped titles drew it, SDD 159: the list and the window grow by that.)
        local extra = (tonumber(rawget(list, "headHeight")) or ROW_H) - ROW_H
        if extra > 0 then
            list:SetHeight(listH - 6 + extra)
            f:SetHeight(TOP + summaryH + listH + extra + 12)
            list:Refresh()
        end
    end
    local view = "tracker/" .. (has and (Tracker.IsOpen() and "open" or "closed") or "empty")
    W.FitTables(f, has and { summary, list } or { summary }, view)
    lastCount = GetTime()
end

local function build()
    f = W.Window("SalvagerTrackerFrame", "Salvager Tracker", "tracker", W0, H0, W0, H0, true)
    f.layoutName = "tracker"
    -- (A size set from outside, a /reload's or the player's: drawn again, its own size again.)
    f.onResize = Tracker.Refresh
    summary = W.List(f, { rowHeight = ROW_H, sort = false })
    summary:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -TOP)
    summary:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -TOP)
    list = W.List(f, { rowHeight = ROW_H, sort = false })
    list:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -6)
    list:SetPoint("TOPRIGHT", summary, "BOTTOMRIGHT", 0, -6)
    list.onColumnsChanged = function() Tracker.Refresh() end
    Tracker.summary, Tracker.list = summary, list   -- (the specs read them)
    f:HookScript("OnShow", Tracker.Refresh)
end

function Tracker.Toggle()
    if not f then build() end
    f.UserToggle()
end

function Tracker.Show()
    if not f then build() end
    f.UserShow()
end

--- Opens it again if it was open the last time (with the other windows, UI.RestoreWindows).
function Tracker.Restore()
    local saved = ns.db.windows.tracker
    if not (saved and saved.open) then return end
    if not f then build() end
    f:Show()
end

function Tracker.Frame() return f end

-- The countdowns run: once a second while it shows, only their cells; one that reaches 0 draws the window again.
ns.OnTick(function()
    if not (f and f:IsShown()) or GetTime() - lastCount < 1 then return end
    lastCount = GetTime()
    local a = summary:RefreshLive()
    local b = list:IsShown() and list:RefreshLive()
    if a or b then Tracker.Refresh() end
end)

-- A sale booked, its money collected (or gone from the mailbox), your auctions read: the window draws again.
for _, e in ipairs({ "SALVAGER_LEDGER", "SALVAGER_LISTINGS" }) do
    ns.On(e, function() Tracker.Refresh() end)
end
