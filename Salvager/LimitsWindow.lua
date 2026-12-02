-- Salvager: the buy limits per item level band, for armor and for weapons: the main window's Limits tab, and its
-- pop-out (this window, Widgets.PopOuts, SDD 158). Each row is a band of a quality; type your own limit, or go back to
-- the recommended one.
local _, ns = ...

local Data, W = ns.Data, ns.Widgets

local Limits = {}
ns.LimitsWindow = Limits

local WIDTH, ROW_H = 780, 24   -- the width it opens with (Widgets.FitTables sets it)
-- A column of boxes is as wide as the boxes and their x (the reset button, 20 px, 6 px into the boxes' frame).
local EDIT_W = W.MONEY_W + 14
local EDIT = { [3] = "armor", [5] = "weapon" }   -- the columns with the gold, silver and copper boxes

--- What cautious pricing adds to the lowest amounts: the Salvager's part while the "Arcane Salvager" box is checked.
function Limits.SalvagerPart()
    return ns.SalvagerForBuy() and " plus the Arcane Salvager's average extra units" or ""
end

-- The mark of a recommended price set by the pessimistic value (ns.LimitBasis: the band's rule is not measured on
-- Forever, SDD 116); its meaning is on the row's hover.
local LOW_MARK = "(low)"
Limits.LOW_MARK = LOW_MARK

--- How a recommended price is made, for a gear type ("armor's", "the weapons'"): the column's formula (its hover).
function Limits.Formula(whose)
    local cut = math.floor(ns.Cut() * 100 + 0.5) .. "%"
    local value = ns.db and ns.db.settings and ns.db.settings.cautious
        and ("the value of one disenchant with every material at its lowest amount" .. Limits.SalvagerPart()
            .. " (cautious pricing)")
        or "the Expected disenchant value (EDV) of one disenchant of the band at today's prices"
    return value .. "; for a band whose rule is not measured on Forever: its pessimistic value (the 10th percentile "
        .. "outcome), when that is lower (marked " .. LOW_MARK .. "); after the " .. cut .. " cut, minus " .. whose
        .. " min profit; or that value after the cut / (1 + " .. whose .. " min return), when that is lower; never "
        .. "below 0c: 0c = no price pays"
end

-- (The titles are centred over their columns, the cells keep their own justification: a pair of columns per gear
-- type, the price and its override, reads as one group. UI.md Tables 8, the user 2026-11-28.)
local COLUMNS = {
    { "Item level", 90, kind = "raw" },
    { "Armor: Calculated recommended price", 120, key = "Armor: Recommended price", kind = "calculated",
        formula = function() return Limits.Formula("armor's") end, help = { "Armor: Calculated recommended price",
        "The most to pay for one piece of armor of this band: its value after the cut, less armor's min profit, or less "
            .. "its min return when that asks for more (the Armor subtab of the Scan settings).",
        "A % after the amount: the min return sets it. ?: a material of the band has no price yet. (low): the "
            .. "band's rule is not measured on Forever, so its pessimistic value sets it. 0c: no price pays." } },
    { "Armor: Override", 184, least = EDIT_W, kind = "raw", help = { "Armor: Override",
        "The limit you set by hand for armor of this band: the scan uses it instead of the recommended price.",
        "Empty: the recommended price. Type your own (yellow); the x next to it empties it again.",
        "Grey: the scan does not look at armor, or at this quality." } },
    { "Weapons: Calculated recommended price", 120, key = "Weapons: Recommended price", kind = "calculated",
        formula = function() return Limits.Formula("the weapons'") end, help = { "Weapons: Calculated recommended price",
        "The same for weapons, with the weapons' min profit and min return: the most to pay for one weapon of this band." } },
    { "Weapons: Override", 184, least = EDIT_W, kind = "raw", help = { "Weapons: Override",
        "The limit you set by hand for weapons of this band, used instead of the recommended price.",
        "Empty: the recommended price." } },
}

local function recommendedText(x, dim)
    if not x then return "-" end
    local t = ns.Money(x.recommended, "column")
    if x.missing then t = t .. "?" end
    if x.rule == "return" then t = t .. " %" end   -- (set by the min return, not the min profit)
    if x.fromLow then t = t .. " |cff808080" .. LOW_MARK .. "|r" end   -- (set by the pessimistic value)
    if dim then return "|cff808080" .. t .. "|r" end
    return t
end

--- The rows: a heading per quality, then its bands (every quality, whatever the scan looks at). A heading opens
--- and closes (ns.HeadingToggle).
function Limits.Rows()
    local out = {}
    local classes = ns.GearClasses()
    local qa, qw = ns.TypeFilter("armor").qualities, ns.TypeFilter("weapons").qualities
    local state = ns.GroupState("limits")
    local last, open
    -- (No Min disenchants and no "(<N)" mark: the main window has none, the user 2026-12-02, SDD 171i.)
    for _, r in ipairs(ns.Limits(true)) do
        if r.quality ~= last then
            last = r.quality
            local head = { cells = { ns.QualityText(r.quality), "", "", "", "" }, head = true, group = true }
            open = ns.HeadingToggle(head, state, tostring(r.quality), function() Limits.Refresh() end)
            out[#out + 1] = head
        end
        if open then
            -- Grey where the scan does not look: that gear type, or that quality of that type (SDD 163).
            local dimA = not qa[r.quality] or not classes[Data.CLASS_ARMOR]
            local dimW = not qw[r.quality] or not classes[Data.CLASS_WEAPON]
            -- A price set by the pessimistic value says why on the row's hover.
            local low = {}
            if r.armor and r.armor.fromLow then low[#low + 1] = "armor" end
            if r.weapon and r.weapon.fromLow then low[#low + 1] = "weapons" end
            out[#out + 1] = {
                hover = #low > 0 and (LOW_MARK .. ": the rule of this band is not measured on Forever, so the "
                    .. table.concat(low, " and ") .. (#low > 1 and " prices come" or " price comes")
                    .. " from its pessimistic value (the 10th percentile outcome), lower than its Expected disenchant value (EDV).") or nil,
                cells = { ns.BandRange(r.quality, r.up),
                    recommendedText(r.armor, dimA), "", recommendedText(r.weapon, dimW), "" },
                indent = 22,
                sort = { r.up, r.armor and r.armor.recommended, nil, r.weapon and r.weapon.recommended },
                limits = { armor = r.armor, weapon = r.weapon },
                bandRef = { quality = r.quality, band = r.up },   -- (a click: the odds of the band, Armor and Weapons)
                dim = { armor = dimA, weapon = dimW },
            }
        end
    end
    return out
end

--- What the columns and marks mean, one line each (the "?" button).
function Limits.HelpLines()
    local cut = math.floor(ns.Cut() * 100 + 0.5) .. "%"
    return {
        "Armor and Weapons: two columns each. The rows are the bands of every quality.",
        ns.db.settings.cautious and ("Calculated recommended price: the value with every material at its lowest amount"
            .. Limits.SalvagerPart() .. ", after the "
            .. cut .. " cut, minus that gear type's min profit (cautious pricing is on).")
            or ("Calculated recommended price: the Expected disenchant value (EDV) after the " .. cut .. " cut, minus "
                .. "that gear type's min profit, or "
                .. "minus its min return when that asks for more (a % after the amount)."),
        LOW_MARK .. ": the band's rule is not measured on Forever: its pessimistic value (the 10th percentile outcome) "
            .. "sets the price instead, as it is lower. Never below 0c: 0c = no price pays.",
        "Limit used: the limit the scan uses. Type gold, silver and copper to set your own; it then shows in yellow. "
            .. "x: back to the recommended one.",
        "Grey: a gear type, or a quality of it, that the scan does not look at.",
        "?: a material of that band has no price yet.",
        "Each gear type's Max price, when set, still applies on top of these limits, and gear under its Min price is "
            .. "no deal.",
        "Min profit, Min return, Min price and Max price are set per gear type (the Armor and Weapons subtabs), Cautious "
            .. "for both, in the main window's Scan settings.",
    }
end

local f   -- the window (the Limits tab's pop-out), once built
local win  -- its content: { list, status, groupAll }

--- Shows one limit box: yellow when set by hand, white for the recommended limit, grey where the scan does not look.
local function showEdit(e, x, dim)
    e.limit = x
    if not x then e:Hide() e.reset:Hide() return end
    e:Show()
    e.reset:SetShown(x.manual)
    e:Set(x.limit)
    if dim then e:SetTextColor(0.5, 0.5, 0.5)
    elseif x.manual then e:SetTextColor(1, 0.82, 0)
    else e:SetTextColor(1, 1, 1) end
end

-- The limit boxes of a list row, made the first time the row shows a band.
local function editsOf(row)
    if rawget(row, "edits") then return row.edits end
    row.edits = {}
    for _, which in pairs(EDIT) do
        local e
        e = W.Money(row, function(copper)
            local lim = e.limit
            if not lim or copper == lim.limit then return end
            if copper == lim.recommended and lim.manual then
                ns.SetLimitOverride(lim.quality, lim.classID, lim.band, nil)
            elseif copper ~= lim.recommended then
                ns.SetLimitOverride(lim.quality, lim.classID, lim.band, copper)
            end
        end)
        e.reset = W.Button(e:Right(), "x", 20, function()
            local lim = e.limit
            if lim then ns.SetLimitOverride(lim.quality, lim.classID, lim.band, nil) end
        end, "Use the recommended limit again.")
        e.reset:SetPoint("LEFT", e:Right(), "RIGHT", -6, 0)
        e.reset:Hide()
        e:Hide()
        row.edits[which] = e
    end
    return row.edits
end

--- The status line of the table: what cautious pricing does to it, or "".
local function statusText()
    return ns.db.settings.cautious and ("Cautious pricing is on: the limits count every material at its lowest amount"
        .. Limits.SalvagerPart() .. ".")
        or ""
end

--- Fills one content (the window's, or the main window's Limits tab's, `Limits.Content`): its rows, its status, then
--- `fit()` (the window's width from the table), then the limit boxes on the cells as drawn.
function Limits.Fill(c, fit)
    local rows = Limits.Rows()
    -- The x next to the boxes shows only where a limit of your own is set: the columns keep room for it only then.
    local manual = false
    for _, r in ipairs(rows) do
        for _, which in pairs(EDIT) do
            local x = r.limits and r.limits[which]
            if x and x.manual then manual = true end
        end
    end
    for col in pairs(EDIT) do COLUMNS[col].least = W.MONEY_W + (manual and 14 or 0) end
    local list = c.list
    list:SetSource(#rows, function(i) return rows[i] end)
    list:SetGroupAll(c.groupAll, { ns.GroupState("limits") }, Limits.Refresh)
    c.status:SetText(statusText())
    list:Refresh()
    -- (The width first: the boxes follow the cells where they are drawn.)
    if fit then fit() end
    for _, row in ipairs(list.rows) do
        local data = row:IsShown() and rawget(row, "data") or nil
        if data and data.limits then
            local edits = editsOf(row)
            for col, which in pairs(EDIT) do
                local e = edits[which]
                e:ClearAllPoints()
                e:SetPoint("LEFT", row.cells[col], "LEFT", 0, 0)
                showEdit(e, row.cells[col]:IsShown() and data.limits[which] or nil, data.dim[which])
            end
        elseif rawget(row, "edits") then
            for _, e in pairs(row.edits) do showEdit(e, nil) end
        end
    end
end

--- The table of a content, on `parent` (its rows, sort and column changes); `changed()` draws it again.
function Limits.NewList(parent, changed)
    local list = W.List(parent, { rowHeight = ROW_H })
    list:SetColumns(COLUMNS)
    list.sortId = "limits"   -- (a click on a title sorts it; the limit boxes' columns do not sort)
    list.onColumnsChanged = changed
    list:SetSource(0, function() return nil end)   -- (empty until it first shows: a resize before draws nothing)
    return list
end

--- The Limits tab's content in the main window (UI.lua places it): its filter row, the status at the left, the help
--- at the right end; the table under it (the caller anchors it), its Collapse all / Expand all the + / - in its title
--- band.
--- @return table c { bar, list, status, groupAll }
function Limits.Content(f0, top, changed)
    local bar = W.Bar(f0, "filters"):Place(top, 12, 12)
    local c = { bar = bar }
    local help = W.HelpButton(bar, "Limits", Limits.HelpLines)
    bar:AddRight(help, 22)
    c.status = W.Label(bar, "", "GameFontHighlightSmall")
    bar:Add(c.status, 300)
    c.status:SetPoint("RIGHT", help, "LEFT", -10, 0)
    c.status:SetJustifyH("LEFT")
    c.status:SetWordWrap(false)
    c.list = Limits.NewList(f0, changed)
    c.groupAll = W.GroupAllButton(c.list)
    return c
end

local function refreshWindow()
    if not f or not f:IsShown() then return end
    Limits.Fill(win, function() W.FitTables(f, { win.list }, "limits") end)
end

--- Draws the table where it shows: its window, and the main window's Limits tab (it draws with the main window).
function Limits.Refresh()
    if ns.UI and ns.UI.Shows and ns.UI.Shows("limits") then ns.UI.Refresh() end
    refreshWindow()
end

-- `host`: the main window's pop-out of its Limits tab (Widgets.PopOuts): its name, title and saved key.
local function build(host)
    -- As wide as its columns; the height is the player's.
    f = W.Window(host.global, host.title, host.key, WIDTH, 560, WIDTH, 220, "vertical")
    ns.UI.pops.TitleButton(f, host.tab)
    local footer = W.Bar(f, "footer"):PlaceBottom(8, 12, 24)
    local help = W.HelpButton(footer, "Limits", Limits.HelpLines)
    footer:AddRight(help, 22)
    local status = W.Label(footer, "", "GameFontHighlightSmall")
    footer:Add(status, 300)
    status:SetPoint("RIGHT", help, "LEFT", -10, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    f.layoutName = "limits"
    local list = Limits.NewList(f, function() Limits.Refresh() end)
    -- (Its Collapse all / Expand all: the + / - in the table's title band, SDD 149.)
    local groupAll = W.GroupAllButton(list)
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -34)
    list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 40)
    win = { list = list, status = status, groupAll = groupAll }
    Limits.list, Limits.footer, Limits.groupAll = list, footer, groupAll   -- (the specs read them)
    f.onResize = refreshWindow
    f:HookScript("OnShow", refreshWindow)
end

--- The window of the Limits tab's pop-out (Widgets.PopOuts builds it once).
function Limits.Build(host)
    if not f then build(host) end
    return f
end

--- Is the Limits table in its own window now?
function Limits.IsPoppedOut() return f ~= nil and f:IsShown() and true or false end

--- The Limits tab in its own window (its pop-out), or back in the main window.
function Limits.Toggle()
    if Limits.IsPoppedOut() then ns.UI.pops.PutBack("limits", true) else Limits.Show() end
end

--- Shows the Limits tab in its own window (its pop-out).
function Limits.Show()
    ns.UI.pops.FrameOf("limits").UserShow()
end

for _, e in ipairs({ "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS", "SALVAGER_LEDGER" }) do
    ns.On(e, refreshWindow)   -- (the main window refreshes on these itself)
end
