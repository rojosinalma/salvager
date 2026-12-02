-- Salvager: the tables. Widgets.List is one scrolling table; Widgets.CardList is a scrolling stack
-- of small tables, one per card. Both have the same look: a sunken panel, a title band, striped rows.
local _, ns = ...

local Widgets = ns.Widgets

-- Why a column of the chooser cannot be hidden (its row is ticked and greyed).
local FIRST_REASON = "The first column names the row: it always shows."
local ACTION_REASON = "This column holds the rows' buttons: it always shows."
Widgets.FIRST_COLUMN_REASON, Widgets.ACTION_COLUMN_REASON = FIRST_REASON, ACTION_REASON
-- Why a column is unticked that the player did not hide: no room for it (the only sign of a column left out).
-- (The window may be as wide as the screen, or the player made it narrower: UI.md Tables 2. Up to 0.4.16 it said
-- "as wide as the screen" at a window's smallest size too.)
Widgets.LEFT_OUT_REASON = "Left out: the window is too narrow for this column. Make the window wider, or hide another "
    .. "column to make room for it."

--- The column's name in the chooser and in the saved choice: its title without a sort arrow (`col.key`).
function Widgets.ColumnKey(col) return col.key or col[1] end

-- What a value is (UI.md Words 2, the user 2026-12-01: "No value ... IN ANY WINDOW, MUST say whether it's an average or
-- a calculated product in its title"): every column declares `kind`. "raw": a fact as recorded (one listing's buyout,
-- one sale's amount, a count of real records, a time, a name); the others say so in the title with one of their words
-- and give `formula` (the formula and its inputs), which the title's hover shows last. "label": a statement's amount
-- column, each amount named by its own line's label (which carries the word).
Widgets.VALUE_WORDS = {
    raw = {},
    label = {},
    average = { "average", "avg", "median", "mean", "weighted" },
    estimate = { "expected", "estimated", "estimate", "forecast", "pessimistic", "optimistic", "projected" },
    -- ("return": a return is a ratio by its name; the user, 2026-12-01: "Rename \"Calculated actual return\" to
    -- \"Actual Return\"".)
    calculated = { "calculated", "total", "sum", "net", "ratio", "rate", "share", "difference", "return" },
}

--- Does `text` carry one of the words of `kind`? (Whole words, any case; colour codes and abbreviations ignored.)
function Widgets.HasKindWord(text, kind)
    local words = Widgets.VALUE_WORDS[kind]
    if not words then return false end
    if #words == 0 then return true end
    local plain = " " .. tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower():gsub("[^%a]", " ") .. " "
    for _, w in ipairs(words) do
        if plain:find(" " .. w .. " ", 1, true) then return true end
    end
    return false
end

--- What is wrong with a column's kind, or nil: none declared, an unknown one, a non-raw one without its word in the
--- title, or without its formula.
function Widgets.KindProblem(col)
    local kind, title = col.kind, tostring(col[1] or "")
    if kind == nil then return title .. ": no kind" end
    if not Widgets.VALUE_WORDS[kind] then return title .. ": unknown kind " .. tostring(kind) end
    if kind == "raw" or kind == "label" then return nil end
    if not Widgets.HasKindWord(title, kind) then
        return string.format("%s: %s, its title lacks %s", title, kind, table.concat(Widgets.VALUE_WORDS[kind], "/"))
    end
    local f = col.formula
    if not (type(f) == "function" or (type(f) == "string" and f:find("%S"))) then return title .. ": " .. kind .. ", no formula" end
    return nil
end

--- The item level column of a table that shows gear (UI.md Tables 30, the user 2026-12-01: "Any table showing gear
--- should have an item level column after the gear name"): one definition for every such table, its second column.
--- `note`: which level it is ("as it was when you disenchanted it").
function Widgets.ItemLevelColumn(note)
    return { Widgets.ITEM_LEVEL, 60, kind = "raw", help = { Widgets.ITEM_LEVEL, note or "The gear's item level." } }
end
Widgets.ITEM_LEVEL = "Item level"

--- Is this the first column of a table that shows gear: its title "Gear" (or one that starts with it, "Gear or
--- band"), or `col.gear` for a gear's name under another title?
function Widgets.IsGearColumn(col)
    if type(col) ~= "table" then return false end
    local title = tostring(col[1] or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return rawget(col, "gear") == true or title == "Gear" or title:find("^Gear ") ~= nil
end

--- What is wrong with the columns of a table that shows gear, or nil: its second column is the item level
--- (UI.md Tables 30). The self-check (Widgets.CheckLayout) asks it of every table, so a new one cannot skip it.
function Widgets.GearProblem(cols)
    if type(cols) ~= "table" or not Widgets.IsGearColumn(cols[1]) then return nil end
    local second = type(cols[2]) == "table" and tostring(cols[2][1] or "") or ""
    if second ~= Widgets.ITEM_LEVEL then
        return string.format("%s: a table of gear without \"%s\" as its second column (it has \"%s\")",
            tostring(cols[1][1]), Widgets.ITEM_LEVEL, second)
    end
    return nil
end

--- The column definitions of a table (a Widgets.List, a CardList, or a table that gives `defsOf`, the main window's).
function Widgets.ColumnDefs(l)
    local defsOf = rawget(l, "defsOf")
    if defsOf then return defsOf() or {} end
    local cols = rawget(l, "columns")
    if cols == nil then
        local ok, v = pcall(function() return l.columns end)
        cols = ok and v or nil
    end
    return type(cols) == "table" and cols or {}
end

--- A column's help as its title shows it: its own, then "How it is made:" and the formula (non-raw columns).
function Widgets.ColumnHelp(col)
    if not col then return nil end
    local f = col.kind and col.kind ~= "raw" and col.kind ~= "label" and col.formula
    if not f then return col.help end
    local help = col.help or { tostring(col[1]) }
    local out = { help[1] }
    for n = 2, #help do out[#out + 1] = help[n] end
    out[#out + 1] = function() return "How it is made: " .. (type(f) == "function" and f() or f) end
    return out
end

--- Which columns a table shows, saved per column set: SalvagerDB.columns[setId][title] = false (hidden).
--- Titles that are not in the table are ignored.
function Widgets.ColumnShown(setId, title)
    local all = setId and ns.db and rawget(ns.db, "columns")
    local set = type(all) == "table" and all[setId]
    return not (type(set) == "table" and set[title] == false)
end

function Widgets.SetColumnShown(setId, title, on)
    if not (setId and ns.db) then return end
    if type(ns.db.columns) ~= "table" then ns.db.columns = {} end
    local set = ns.db.columns[setId] or {}
    if on then set[title] = nil else set[title] = false end
    ns.db.columns[setId] = next(set) ~= nil and set or nil
end

function Widgets.ShowAllColumns(setId)
    if setId and ns.db and type(ns.db.columns) == "table" then ns.db.columns[setId] = nil end
end

------------------------------------------------------------------ sorting (UI.md Tables 10)
-- One implementation for every table (Widgets.List, Widgets.CardList, the main window's): a click on a title sorts by
-- that column, again turns it round; the arrow is on the sorted title only (and counts in its width, Tables 2); the
-- choice is saved per table (SalvagerDB.sorts[id] = { key = column key, desc }). A row sorts by `row.sort[i]` where it
-- gives one, else by its cell's full text (Util.SortValue: money in copper, percents and numbers as numbers, times in
-- order); unknown ("-", "") last both ways; ties keep the previous order. Headings (row.head, row.group), totals
-- (row.rule, row.bold) and notes (row.span) stay in place: the rows sort inside each group, each row with the rows
-- indented under it. A column with `sort = false` (a statement's, the buttons') is not clickable and has no arrow.
Widgets.SORT_DOWN = " |TInterface\\Buttons\\Arrow-Down-Up:10|t"
Widgets.SORT_UP = " |TInterface\\Buttons\\Arrow-Up-Up:10|t"
Widgets.SORT_HINT = "Click: sort by this column; again: the other way round."
-- A Material column (UI.md Tables 16; the user, 2026-12-02: "Tables that list materials should start sorted by the
-- material difficulty (respective to their item level band), clicking the material column sorts them by name, the
-- third click restores the sorting"): its first click sorts by name, the second the other way round, the third brings
-- back the materials' order (Data.MaterialRank: by item level band, then dust, essences, shards).
Widgets.MATERIAL_SORT_HINT = "Click: sort by name; again: the other way round; a third time: back to the materials' "
    .. "order (by item level band, then dust, lesser and greater essence, small and large shard, crystal)."

--- Is the column a table's Material column (its title "Material", or `material = true`)? Its click cycles name,
--- name the other way round, the materials' order.
function Widgets.MaterialColumn(col)
    if type(col) ~= "table" then return false end
    return col.material == true or Widgets.ColumnKey(col) == "Material"
end
--- The sort hint of a column's title (Widgets.SORT_HINT, a Material column's own).
function Widgets.SortHint(col) return Widgets.MaterialColumn(col) and Widgets.MATERIAL_SORT_HINT or Widgets.SORT_HINT end

--- The saved order of table `id` ({ key, desc } or nil); `create`: make it.
function Widgets.SortState(id, create)
    if not (id and ns.db) then return nil end
    if type(ns.db.sorts) ~= "table" then
        if not create then return nil end
        ns.db.sorts = {}
    end
    local s = ns.db.sorts[id]
    if type(s) ~= "table" and create then s = {} ns.db.sorts[id] = s end
    return type(s) == "table" and s or nil
end

--- The column index a sort state names in `cols` (by its key, else its index `col`), or nil.
function Widgets.SortColumn(cols, state)
    if not (state and cols) then return nil end
    if state.key ~= nil then
        for i, col in ipairs(cols) do if Widgets.ColumnKey(col) == state.key then return i end end
        return nil
    end
    local i = tonumber(state.col)
    return i and cols[i] and i or nil
end

--- Can the table's column i be sorted? (Not a statement's, not a column of controls, not one with sort = false.)
function Widgets.ColumnSortable(cols, i)
    local col = cols and cols[i]
    if not col or cols.statement or col.sort == false or col.least then return false end
    return true
end

--- The title of column i with the arrow where the table is sorted by it.
function Widgets.SortTitle(title, i, sortedBy, desc)
    if i ~= sortedBy then return title end
    return tostring(title) .. (desc and Widgets.SORT_DOWN or Widgets.SORT_UP)
end

-- (Fixed in the sort: headings, totals and notes. `item`: a row of its own that opens to rows under it, a competitor or
-- a material, sorts with them; `picked`: only the band, SDD 131a.)
local function fixedRow(d) return d.head or (d.group and not d.item) or d.rule or d.bold or d.span or d.fixed end
Widgets.FixedRow = fixedRow
local function sortValue(d, i)
    local v = type(d.sort) == "table" and d.sort[i] or nil
    if v ~= nil then return v, type(v) == "number" and "number" or "text" end
    return ns.Util.SortValue(d.cells and d.cells[i])
end

--- Rows sorted by column i (desc: highest first), groups kept (see above). Returns a new array.
function Widgets.SortRows(rows, i, desc)
    local n = #rows
    if n < 2 then return rows end
    -- The column's kind: numbers where any row has one (a text in a number column then counts as unknown).
    local values, numeric = {}, false
    for r = 1, n do
        local v, kind = sortValue(rows[r], i)
        values[r] = { v = v, kind = kind }
        if kind == "number" then numeric = true end
    end
    for r = 1, n do
        local x = values[r]
        if numeric and x.kind ~= "number" then x.v = nil end
        if not numeric and x.v ~= nil then x.v = tostring(x.v) end
    end
    -- The tree by indent: each row with the rows indented deeper right under it.
    local function indentOf(r) return rows[r].indent or 0 end
    local out = {}
    local function emit(r, last)   -- row r and its subtree (rows r+1..last), its children sorted
        out[#out + 1] = rows[r]
        local kids, k = {}, r + 1
        while k <= last do
            local e = k + 1
            while e <= last and indentOf(e) > indentOf(k) do e = e + 1 end
            kids[#kids + 1] = { first = k, last = e - 1 }
            k = e
        end
        -- Runs of children between fixed ones (headings, totals, notes) sort; the fixed ones keep their place.
        local s = 1
        while s <= #kids do
            if fixedRow(rows[kids[s].first]) then
                s = s + 1
            else
                local e = s
                while e + 1 <= #kids and not fixedRow(rows[kids[e + 1].first]) do e = e + 1 end
                local run = {}
                for x = s, e do run[#run + 1] = kids[x] end
                table.sort(run, function(a, b)
                    local va, vb = values[a.first].v, values[b.first].v
                    if va == vb or (va == nil and vb == nil) then return a.first < b.first end
                    if va == nil then return false end
                    if vb == nil then return true end
                    if desc then return va > vb end
                    return va < vb
                end)
                for x = s, e do kids[x] = run[x - s + 1] end
                s = e + 1
            end
        end
        for _, kid in ipairs(kids) do emit(kid.first, kid.last) end
    end
    -- A virtual root over every row.
    local root = { indent = -1, cells = {} }
    table.insert(rows, 1, root)
    table.insert(values, 1, { v = nil })
    emit(1, n + 1)
    table.remove(rows, 1)
    table.remove(values, 1)
    table.remove(out, 1)
    return out
end

--- A click on title i of a table whose order is `state` (made with Widgets.SortState(id, true)): sorts by it, highest
--- first for numbers and A to Z for text; a second click turns it round. `cols`, `rows` tell the column's kind.
function Widgets.SortClick(state, cols, i, rows)
    local key = Widgets.ColumnKey(cols[i])
    if state.key == key or (state.key == nil and tonumber(state.col) == i) then
        -- (A Material column's third click: no sort, the rows in the materials' order they come in.)
        if state.desc and Widgets.MaterialColumn(cols[i]) then
            state.key, state.col, state.desc = nil, nil, nil
            return
        end
        state.desc = not state.desc
    else
        local numeric = false
        for _, d in ipairs(rows or {}) do
            if not fixedRow(d) then
                local _, kind = sortValue(d, i)
                if kind == "number" then numeric = true break end
            end
        end
        state.desc = numeric and not Widgets.MaterialColumn(cols[i])   -- (a Material column: by name, A to Z)
    end
    state.key, state.col = key, nil
end

--- The column chooser of a table: a small button with three stacked dots (the game fonts have no vertical
--- ellipsis). A click opens a menu under it: one check row per column (ticked = shown), and "Show all".
--- A click on a row shows or hides that column at once; the menu stays open. It closes on a click outside,
--- on Escape, or on the button again.
---   getColumns() -> setId, { { key = title, label = shown name (default key), locked = reason or nil }, ... };
---   changed() runs after each change.
function Widgets.ColumnChooser(parent, getColumns, changed)
    local b = Widgets.IconButton(parent, 16)
    b.icon:Hide()
    for i = 1, 3 do
        local dot = b:CreateTexture(nil, "OVERLAY")
        dot:SetColorTexture(1, 0.82, 0, 1)
        dot:SetSize(2, 2)
        dot:SetPoint("CENTER", b, "CENTER", 0, 8 - i * 4)
    end
    b:SetScript("OnEnter", function(self)
        Widgets.TipOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Columns", 1, 1, 1)
        Widgets.AddHelp(GameTooltip, nil, "Choose the columns this table shows.")
        local _, cols = getColumns()
        local out = {}
        for _, col in ipairs(cols or {}) do if col.leftOut then out[#out + 1] = col.key end end
        if #out > 0 then
            GameTooltip:AddLine("Left out, the window is too narrow: " .. table.concat(out, ", ") .. ".",
                1, 0.3, 0.3, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- (On UIParent: the tables clip what is inside them.)
    local menu = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("DIALOG")
    menu:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -2)
    if menu.SetBackdrop then
        -- The look of the drop-downs (Widgets.CheckDropdown): the game's tooltip, near-black fill, grey border.
        menu:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        menu:SetBackdropColor(0, 0, 0, 0.92)
        menu:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    else
        local bg = menu:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.92)
    end
    menu:EnableMouse(true)
    menu:Hide()
    local checks = {}
    b.checks = checks   -- (the specs read them)
    local showAll
    local function newCheck(i)
        local c = Widgets.Check(menu, "", nil, function(on)
            local id = getColumns()
            local key = rawget(checks[i], "key")
            Widgets.SetColumnShown(id, key, on)
            b.Update()
            changed()
        end)
        c:SetPoint("TOPLEFT", menu, "TOPLEFT", 8, -6 - (i - 1) * 22)
        c:SetMotionScriptsWhileDisabled(true)
        c:SetScript("OnEnter", function(self)
            local why = rawget(self, "reason")
            if not why then return end
            Widgets.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(rawget(self, "shownName") or rawget(self, "key"), 1, 1, 1)
            Widgets.AddHelp(GameTooltip, nil, why)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        checks[i] = c
        return c
    end
    showAll = Widgets.Button(menu, "Show all", 100, function()
        Widgets.ShowAllColumns((getColumns()))
        b.Update()
        changed()
    end)
    showAll:SetMotionScriptsWhileDisabled(true)
    showAll:HookScript("OnEnter", function(self)
        Widgets.TipOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Show all", 1, 1, 1)
        Widgets.AddHelp(GameTooltip, nil, self:IsEnabled() and "Shows every column of this table again."
            or "Every column shows already.")
        GameTooltip:Show()
    end)
    showAll:HookScript("OnLeave", function() GameTooltip:Hide() end)

    --- Fills the menu from the table's columns now.
    function b.Update()
        local id, cols = getColumns()
        local widest, any = Widgets.TextWidth("Show all") or 60, false
        for i, col in ipairs(cols) do
            local c = checks[i] or newCheck(i)
            c.key, c.reason = col.key, col.locked or col.leftOut
            -- (The shown name is the title now; the key may be an older one, kept for the saved choice.)
            c.shownName = col.label or col.key
            c.label:SetText(c.shownName)
            -- (A column left out for want of room shows unticked, the reason on hover: the only sign of it.)
            local on = col.locked ~= nil or (Widgets.ColumnShown(id, col.key) and not col.leftOut)
            if not on and not col.leftOut then any = true end
            c:SetChecked(on)
            c:SetEnabled(col.locked == nil)
            if col.locked then c.label:SetTextColor(0.5, 0.5, 0.5) else c.label:SetTextColor(1, 1, 1) end
            c:Show()
            widest = math.max(widest, Widgets.TextWidth(c.shownName) or 120)
        end
        for i = #cols + 1, #checks do checks[i]:Hide() end
        local w = math.max(140, math.ceil(widest) + 46)
        showAll:ClearAllPoints()
        showAll:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -8 - #cols * 22)
        showAll:SetWidth(w - 20)
        showAll:SetEnabled(any)
        menu:SetSize(w, #cols * 22 + 40)
    end
    function b.Close() menu:Hide() end
    b:SetScript("OnClick", function()
        if menu:IsShown() then menu:Hide() return end
        b.Update()
        menu:Show()
    end)
    b:SetScript("OnHide", function() menu:Hide() end)
    -- Escape closes the menu (and only the menu); every other key goes on to the game. The keyboard is not
    -- taken in combat, where the client does not let an addon pass keys on.
    local function combat() return InCombatLockdown and InCombatLockdown() end
    menu:SetScript("OnKeyDown", function(self, key)
        if combat() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
    -- A click anywhere else closes the menu. The click still does what it was aimed at.
    local watching = pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN")
    if watching then menu:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
    menu:SetScript("OnShow", function(self)
        if watching then self:RegisterEvent("GLOBAL_MOUSE_DOWN") end
        if not combat() then
            self:EnableKeyboard(true)
            self:SetPropagateKeyboardInput(true)
        end
    end)
    menu:SetScript("OnHide", function(self)
        if watching then self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
        if not combat() then self:EnableKeyboard(false) end
    end)
    if watching then
        menu:SetScript("OnEvent", function(self)
            if not self:IsMouseOver() and not b:IsMouseOver() then self:Hide() end
        end)
    else
        -- A client without that event: an invisible sheet behind the menu takes the click.
        local sheet = CreateFrame("Button", nil, menu)
        sheet:SetAllPoints(UIParent)
        sheet:SetFrameLevel(math.max(0, menu:GetFrameLevel() - 1))
        sheet:SetScript("OnClick", function() menu:Hide() end)
    end
    b.menu, b.checks, b.showAll = menu, checks, showAll
    return b
end

-- A title's help text: a string, or a function that gives it when the help shows (ns.TimeHelp: which clock).
local function helpLine(text)
    if type(text) == "function" then return text() end
    return text
end

--- A scrolling table. The caller anchors the returned frame.
---   list:SetColumns({ { title, width, help = { title, text or function() -> text }, sample = text, key = title,
---                       sub = text }, ... }, setId)
---                                                         the first column takes the spare width; help shows
---                                                         on the column title; sample = the widest text the
---                                                         column can hold ("00:00:00"), so it keeps its width;
---                                                         key = the title without a sort arrow; sub = a second,
---                                                         grey line under the title (a range's "low - avg - high":
---                                                         the title band grows by Widgets.SUB_H). setId names the
---                                                         column set: the columns hidden with the chooser (the
---                                                         button at the right end of the titles) are saved under
---                                                         it; a list without one has no chooser.
---                                                         No column sets its justification: Widgets.ColumnJustify
---                                                         (the first left, the others centred; SDD 153). A title
---                                                         wider than its values wraps, its abbreviation under it
---                                                         (Widgets.TitleLayout, SDD 159).
---   cols.statement = true                                 a statement (label and amounts): its totals' rules; it
---                                                         does not sort (its lines are in their order)
---                                                         (every table spans its window: its first column takes
---                                                         the free width, so the last column ends at the right
---                                                         edge, UI.md Tables 2, SDD 127)
---   col.sort = false                                      the column does not sort (Widgets.SortRows)
---   col.stack = true                                      a column of values on lines (a range: low, avg, high,
---                                                         ns.StackText): as wide as its widest value, each row as
---                                                         tall as its lines, every cell centred in its row;
---                                                         `col.lines = 2`: a value with its share under it (the
---                                                         Breakdown's EL and AL, the self-check's count of lines)
---   row.ask = { tip = { title, line, ... }, onClick }     a small "?" right after the first cell's text
---   col.room = function(list) -> px                       a column of running text that wraps (centred as every
---                                                         column but the first, UI.md Tables 8):
---                                                         at most this wide, its cells on as many lines as they
---                                                         need, each row as tall as its text (SDD 156: the Log's
---                                                         Message). The other cells keep one line, at the top. The
---                                                         offset and the scroll bar count rows; only the rows on
---                                                         screen and the last screen of rows are measured.
---   list.onColumnsChanged = fn                            runs after a change in the chooser (else list:Refresh),
---                                                         and after a sort click (list.onSortChanged first)
---   list.sortId = id                                      where the order is saved (else the column set's id)
---   list.titleOpen = true | false, list.onTitleClick = fn  the title band opens and closes the table (its arrow
---                                                         before the first title; a click on the band calls fn)
---   list:SetSource(count, getRow)                         getRow(i) -> row, only called for rows on screen
---   list:Refresh()
--- row = { cells = { text, ... }, itemID = icon and tooltip, link = tooltip (both over its name only), indent = pixels,
---         tip = { title, line, ... } (hover help of the row, instead of an item tooltip),
---         hover = text (one line under the item's tooltip: where a Disenchant panel piece is in the bags),
---         rule = "total" (a line over the amounts: a subtotal) or "final" (that line and a double one under), or
---         "under" (a line under the amounts: a totals row at the top, over the rows it sums),
---         pinned = true (on the first row only: it stays right under the titles while the rows under it scroll;
---         the Disenchant panel's Results totals, the user 2026-11-29; give it `bold` so a sort keeps it first),
---         bold = true (a total: its texts in the larger font, BOLD_FONT),
---         span = true (a note, an empty table's why: its first cell spans the row; it sets no column's width) }
--- row.group = true marks the first row of a group (an item with its materials under it): it gets a heading's strip
--- (UI.md Tables 21), and the sort keeps it in place (a heading). row.picked = true: the gold band only (the row
--- picked, the next one): it sorts.
--- opts = { rowHeight = 22, header = true, plain = false }
--- Unless `plain`, the list is drawn as a sunken table: dark panel, title band, every second row shaded.
-- The fonts a table draws in, and measures in (Widgets.TextWidth): titles, cells, a total's texts (12 pt).
local TITLE_FONT, CELL_FONT, BOLD_FONT = Widgets.TITLE_FONT, Widgets.CELL_FONT, Widgets.BOLD_FONT

--- A cell's text with its own colour code (SDD 142c): a plain text (none at its start) gets white, so a font string
--- that drew a coloured text before never draws it in that colour (the client's reused cells did, SDD 132h, 139c).
local function ownColour(text)
    text = Widgets.CellText(text)
    if text == "" or text:find("^|c") then return text end
    return "|cffffffff" .. text .. "|r"
end
Widgets.OwnColour = ownColour

-- Group headings (UI.md Tables 21, the user 2026-11-30, style "Dim headings"): a heading row is one dark strip,
-- darker than any row under it and lighter than the totals, each level a little lighter. No line under it (the user,
-- 2026-12-01: "Remove the bottom border from group headers, only the title row should have it"): the one line of a
-- table is under its title row (Widgets.TitleRule). Its first cell keeps its colour and its arrow, its numbers are
-- grey, so only the rows under it read bright. Those rows: opaque light stripes. The totals as they were.
local function rgb(hex) return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
    tonumber(hex:sub(5, 6), 16) / 255 } end
Widgets.HEAD_BG = { rgb("121014"), rgb("161418"), rgb("1b191c") }
Widgets.CHILD_BG = { rgb("24221e"), rgb("2c2a26") }     -- the odd and the even rows under headings
Widgets.HEAD_GREY = "|cff8f8f8f"
Widgets.TITLE_RULE = { 1, 0.82, 0, 0.45 }
--- The line under a table's title row (UI.md Tables 21), the only row with one: on `frame`, along the bottom of
--- `band` (the title band or the strip of the column titles), `inset` px in at both ends, `lift` px over its bottom
--- (a band that ends 1 px inside the first row: the row's own strip would cover the line). One look in every table
--- (Widgets.List, Widgets.CardList, the main window's table).
function Widgets.TitleRule(frame, band, inset, lift)
    local c = Widgets.TITLE_RULE
    local t = frame:CreateTexture(nil, "ARTWORK")
    t:SetHeight(1)
    t:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", inset or 0, lift or 0)
    t:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", -(inset or 0), lift or 0)
    t:SetColorTexture(c[1], c[2], c[3], c[4])
    return t
end
--- Is `data` a group heading (not the totals, not a picked row)?
function Widgets.IsHeading(data)
    return data ~= nil and (data.group == true or data.head == true or data.dayHead == true) and not data.picked
        and not data.pinned and data.rule == nil
end
--- A heading's level: 1 at the top, 2 under a heading, 3 under that (`depth` 2: a day under its month).
function Widgets.HeadingLevel(data)
    if (data.indent or 0) <= 0 and (data.depth or 0) <= 0 then return 1 end
    return math.min(3, 1 + math.max(1, data.depth or 1))
end
--- The textures of the look on `row` (hidden until ShowHeading / ChildStripe): the strip and the light stripe.
--- `row.stripe` (the faint white one of every second row), if any, gives way to the light stripe.
--- `left`: px the textures start right of the row's left edge (a Widgets.List row: 1, its table's border).
function Widgets.HeadingStrip(row, left)
    row.headStrip = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    Widgets.RowFill(row.headStrip, row, left)
    row.headStrip:Hide()
    row.childBg = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    Widgets.RowFill(row.childBg, row, left)
    row.childBg:Hide()
end
--- Lays a row's background texture `t` over `row`, `left` px in from its left edge (0: all of it).
function Widgets.RowFill(t, row, left)
    if (left or 0) == 0 then t:SetAllPoints() return end
    t:SetPoint("TOPLEFT", row, "TOPLEFT", left, 0)
    t:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
end
--- Shows the strip of `level` (1-3) on `row`, or hides it (nil).
function Widgets.ShowHeading(row, level)
    if not rawget(row, "headStrip") then return end
    local bg = Widgets.HEAD_BG[level or 1]
    if level then row.headStrip:SetColorTexture(bg[1], bg[2], bg[3], 1) end
    row.headStrip:SetShown(level ~= nil)
end
--- A row under headings (`light`): the light stripe of its place `r` (odd, even) instead of the faint white one.
function Widgets.ChildStripe(row, light, r)
    if not rawget(row, "childBg") then return end
    if light then
        local c = Widgets.CHILD_BG[r % 2 == 0 and 2 or 1]
        row.childBg:SetColorTexture(c[1], c[2], c[3], 1)
    end
    row.childBg:SetShown(light and true or false)
    local stripe = rawget(row, "stripe")
    if stripe then stripe:SetShown(not light) end
end
--- A heading's number: its own colours taken out, grey.
function Widgets.GreyText(text)
    text = Widgets.CellText(text)
    if text == "" then return text end
    return Widgets.HEAD_GREY .. text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
end
--- Rows that fit a height, columns that fit a width: a size may come back this much short (the client's rounding at a
--- UI scale).
Widgets.FIT_SLACK = 0.5

--- The item a row shows (its link, else its itemID as a link), or nil.
function Widgets.RowLink(data)
    return type(data) == "table" and (data.link or (data.itemID and ("item:" .. data.itemID))) or nil
end

--- The game's item tooltip shows over an item's name only, never over the rest of its row (the user, 2026-11-30;
--- UI.md Tables 28): a button over the row's name cell `cell`, hidden until the row shows an item. Its hover runs
--- `show(area)` and keeps the row's highlight; a click on it is a click on the row.
function Widgets.NameArea(row, cell, show)
    local a = CreateFrame("Button", nil, row)
    a:SetAllPoints(cell)
    a:SetScript("OnEnter", function(self)
        row:LockHighlight()
        show(self)
    end)
    a:SetScript("OnLeave", function()
        row:UnlockHighlight()
        GameTooltip:Hide()
    end)
    a:SetScript("OnClick", function(_, button)
        local fn = row:GetScript("OnClick")
        if fn then fn(row, button) end
    end)
    a:Hide()
    return a
end

--- Is a row a heading (one that rows sit under)?
local function isHead(d) return d.open ~= nil or d.group or d.head or d.dayHead end

--- The heading a row sits under, as the rows come (`count`, `getRow(r)`): a row more indented than an open heading
--- before it, or as indented as one that is indented itself and is no heading, is under it (UI.md Tables 27).
--- Returns { [row] = its level: how many headings it is under } (weak keys).
function Widgets.IndentLevels(count, getRow)
    local levels = setmetatable({}, { __mode = "k" })
    local stack = {}
    for r = 1, count do
        local d = getRow(r)
        if d and not d.span then
            local ind, head = d.indent or 0, isHead(d)
            while #stack > 0 and (stack[#stack] > ind or (stack[#stack] == ind and (head or ind <= 0))) do
                stack[#stack] = nil
            end
            levels[d] = #stack
            if head then stack[#stack + 1] = ind end
        end
    end
    return levels
end

--- The self-check of the indents (the user, 2026-12-02: "Expanded items should always be indented from their parent
--- header"): every row under a heading has its text right of that heading's text. `textX(row)`: where a row's text
--- starts. Returns a problem text, or nil.
function Widgets.IndentProblem(count, getRow, textX)
    local stack = {}
    for r = 1, count do
        local d = getRow(r)
        if d and not d.span then
            local ind, head = d.indent or 0, isHead(d)
            while #stack > 0 and (stack[#stack].ind > ind or (stack[#stack].ind == ind and (head or ind <= 0))) do
                stack[#stack] = nil
            end
            local parent = stack[#stack]
            local x = textX(d)
            if parent and x and parent.x and x <= parent.x then
                local name = tostring(d.cells and d.cells[1] or "?"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                local pname = tostring(parent.d.cells and parent.d.cells[1] or "?"):gsub("|c%x%x%x%x%x%x%x%x", "")
                    :gsub("|r", "")
                return string.format("\"%s\" (x %d) is not indented from its heading \"%s\" (x %d)", name:sub(1, 30),
                    x, pname:sub(1, 30), parent.x)
            end
            if head then stack[#stack + 1] = { ind = ind, x = x, d = d } end
        end
    end
    return nil
end

function Widgets.List(parent, opts)
    opts = opts or {}
    local ROW_H = opts.rowHeight or 22
    local TOGGLE = math.min(ROW_H, 18)   -- the open / close sign
    -- A row's small "?" right after its name (`data.ask` = { tip = { title, line, ... }, onClick }: the Breakdown's
    -- bands, the user 2026-12-02: "add a small question button to the right of every band to open the window to its
    -- odds"): its size, and the room it takes after the text (measured in the first column).
    local ASK, ASK_ROOM = 16, 16 + 6
    local HEAD_H = opts.header == false and 0 or ROW_H
    -- The title band's height now: HEAD_H, and SUB_H more while a column on show has a second line (`col.sub`).
    local headH = HEAD_H
    -- MAX_COLS: the cells made per row; a table with more columns is refused (SetColumns), not cut.
    local MAX_ROWS, MAX_COLS, BAR_W = 60, 17, 18
    local MIN_FIRST = 90       -- the first column never gets narrower than this
    -- The buttons' column (opts.actionWidth set): the warning sign (22) and the button (64), right after the last
    -- column, then 4 px. Its width is the button's: a true constant.
    local ACTION_W = opts.actionWidth and (22 + 64 + 4) or 0
    local list = CreateFrame("Frame", nil, parent)
    if list.SetClipsChildren then list:SetClipsChildren(true) end
    list.offset, list.count, list.columns = 0, 0, {}
    local headers, helps, helpText, rows, subs = {}, {}, {}, {}, {}
    list.headers, list.helps, list.rows, list.subs = headers, helps, rows, subs
    list.headHeight = HEAD_H
    list.rowHeight = ROW_H   -- (a row of one line; a row of more lines is taller: the layout specs read it)
    local SKIN = not opts.plain
    -- (The rows end over the bottom border's 1 px, never on it: Widgets.RowsOverEdge.)
    local EDGE = SKIN and 1 or 0
    list.edge = EDGE   -- (a window as tall as its rows adds it: MaterialsWindow)
    if SKIN then
        Widgets.Skin(list, 0, 0, 0, 0.5)
        if HEAD_H > 0 then
            local band = list:CreateTexture(nil, "BACKGROUND", nil, 1)
            band:SetPoint("TOPLEFT", list, "TOPLEFT", 1, -1)
            band:SetPoint("TOPRIGHT", list, "TOPRIGHT", -1, -1)
            band:SetHeight(HEAD_H)
            band:SetColorTexture(1, 1, 1, 0.07)
            list.headBand = band
            list.titleRule = Widgets.TitleRule(list, band, 0, 1)
        end
    end

    if ACTION_W > 0 and HEAD_H > 0 and opts.actionTitle then
        -- The title over the rows' buttons.
        local t = list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetHeight(ROW_H)
        t:SetWidth(64)
        t:SetJustifyH("CENTER")
        t:SetPoint("TOPRIGHT", list, "TOPRIGHT", -BAR_W - 4, 0)
        t:SetText(opts.actionTitle)
        list.actionTitle = t
    end
    for i = 1, MAX_COLS do
        local h = list:CreateFontString(nil, "OVERLAY", TITLE_FONT)
        h:SetHeight(ROW_H)
        h.measureFont = TITLE_FONT
        headers[i] = h
        -- A title's second line (`col.sub`: a range's "low - avg - high"), grey, under it.
        local s = list:CreateFontString(nil, "OVERLAY", Widgets.SUB_FONT)
        s:SetHeight(Widgets.SUB_H)
        s:SetWordWrap(false)
        s:SetPoint("TOPLEFT", h, "TOPLEFT", 0, -(ROW_H - 4))
        s:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, -(ROW_H - 4))
        s.measureFont = Widgets.SUB_FONT
        s:Hide()
        subs[i] = s
        -- An invisible area over the title (and its second line), for its help text.
        local area = CreateFrame("Frame", nil, list)
        area:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
        area:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
        area:EnableMouse(true)
        area:SetScript("OnEnter", function(self)
            local help = helpText[i]
            local sortable = list.columns[i] and list:Sortable(i)
            if not help and not sortable then return end
            Widgets.TipOwner(self, "ANCHOR_TOP")
            local lines = {}
            for n = 2, #(help or {}) do lines[#lines + 1] = helpLine(help[n]) end
            Widgets.AddHelp(GameTooltip, help and help[1] or tostring(Widgets.ColumnKey(list.columns[i])), lines)
            if sortable then Widgets.AddHelp(GameTooltip, nil, Widgets.SortHint(list.columns[i]), 0.5, 0.8, 1) end
            GameTooltip:Show()
        end)
        area:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- A click on a title sorts by that column (Widgets.SortClick); again, the other way round.
        area:SetScript("OnMouseUp", function()
            if list.columns[i] and list:Sortable(i) then list:SortBy(i)
            elseif rawget(list, "titleOpen") ~= nil and rawget(list, "onTitleClick") then list.onTitleClick() end
        end)
        area:Hide()
        helps[i] = area
    end
    -- A title band that opens and closes the table (`list.titleOpen` true or false; nil: none), UI.md Tables 15: the
    -- arrow before the first title, a click anywhere on the band calls `list.onTitleClick()` (the Arcane Salvager
    -- tab's Craft Cost and Craft Profit, their totals in the titles).
    if HEAD_H > 0 then
        local band = CreateFrame("Button", nil, list)
        band:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 0)
        band:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)
        band:SetHeight(HEAD_H)
        local hl = band:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        band.arrow = band:CreateTexture(nil, "ARTWORK")
        band.arrow:SetSize(TOGGLE, TOGGLE)
        band.arrow:SetPoint("LEFT", band, "LEFT", 4, 0)
        band:SetScript("OnClick", function() if rawget(list, "onTitleClick") then list.onTitleClick() end end)
        band:Hide()
        list.titleToggle = band
        -- (The titles' help areas over it: their hover shows the help, their click does the same.)
        for _, area in ipairs(helps) do area:SetFrameLevel((tonumber((band:GetFrameLevel())) or 1) + 1) end
    end
    -- The column chooser, at the right end of the title band, over the scroll bar: the titles end before it.
    if HEAD_H > 0 then
        local chooser = Widgets.ColumnChooser(list, function()
            local entries = {}
            local out = {}
            for _, k in ipairs(rawget(list, "leftOut") or {}) do out[k] = true end
            for i, col in ipairs(list.columns) do
                local key = Widgets.ColumnKey(col)
                entries[i] = { key = key, label = col[1], locked = i == 1 and FIRST_REASON or nil,
                    leftOut = out[tostring(key)] and Widgets.LEFT_OUT_REASON or nil }
            end
            if rawget(list, "actionTitle") then entries[#entries + 1] = { key = opts.actionTitle, locked = ACTION_REASON } end
            return rawget(list, "columnSet"), entries
        end, function()
            local fn = rawget(list, "onColumnsChanged")
            if fn then fn() else list:Refresh() end
        end)
        chooser:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -math.floor((HEAD_H - 16) / 2))
        chooser:Hide()
        list.chooser = chooser
    end
    for r = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -HEAD_H - (r - 1) * ROW_H)
        row:SetPoint("RIGHT", list, "RIGHT", -BAR_W, 0)
        -- (The row starts at the table's left edge; its backgrounds 1 px right of it, so an opaque one never covers
        -- the table's border: the rows read as outside the table, the user 2026-12-02. Widgets.RowsOverEdge.)
        local IN = SKIN and 1 or 0
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        Widgets.RowFill(hl, row, IN)
        hl:SetColorTexture(1, 1, 1, 0.08)
        if SKIN then
            if r % 2 == 0 then
                local stripe = row:CreateTexture(nil, "BACKGROUND")
                Widgets.RowFill(stripe, row, IN)
                stripe:SetColorTexture(1, 1, 1, 0.035)
                row.stripe = stripe
            end
            row.groupBand = row:CreateTexture(nil, "BACKGROUND", nil, 1)
            Widgets.RowFill(row.groupBand, row, IN)
            row.groupBand:SetColorTexture(1, 0.82, 0, 0.07)
            row.groupBand:Hide()
            Widgets.HeadingStrip(row, IN)   -- (a heading's strip; the light stripes under headings)
        end
        -- The rules of a total line, over the amount columns: one above, and a double one under the final total.
        row.rules = {}
        for i = 1, 3 do
            local t = row:CreateTexture(nil, "ARTWORK")
            t:SetHeight(1)
            t:SetColorTexture(1, 0.82, 0, 0.6)
            t:Hide()
            row.rules[i] = t
        end
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ROW_H - 4, ROW_H - 4)
        -- The open / close sign of a row that opens (data.open ~= nil), first on the row, before the icon.
        row.toggle = row:CreateTexture(nil, "ARTWORK")
        row.toggle:SetSize(TOGGLE, TOGGLE)
        row.toggle:Hide()
        row.ask = Widgets.Button(row, "?", ASK, function()
            local a = row.data and row.data.ask
            if a and a.onClick then a.onClick() end
        end)
        row.ask:SetHeight(ASK)
        row.ask:SetScript("OnEnter", function(self)
            local a = row.data and row.data.ask
            if not (a and a.tip) then return end
            Widgets.TipOwner(self, "ANCHOR_RIGHT")
            local lines = {}
            for i = 2, #a.tip do lines[#lines + 1] = a.tip[i] end
            Widgets.AddHelp(GameTooltip, a.tip[1], lines)
            GameTooltip:Show()
        end)
        row.ask:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.ask:Hide()
        row.cells = {}
        for i = 1, MAX_COLS do
            local fs = row:CreateFontString(nil, "OVERLAY", CELL_FONT)
            fs:SetHeight(ROW_H)
            fs:SetWordWrap(false)
            row.cells[i] = fs
        end
        -- Only the first column may be cut ("...", in full on hover; UI.md Tables 2): the others are as wide as
        -- their widest text. (`canCut`: the fit spec allows the cut.)
        row.cells[1].canCut = true
        row:SetScript("OnEnter", function(self)
            local data = self.data
            -- The amounts a cell shows short (gold and silver), in full; a cell's note ("*": few sales).
            local function exact() Widgets.AddExactLines(GameTooltip, list.columns, data) end
            -- A row's own help: what the line is and how it is computed.
            local tip = data and data.tip
            if tip then
                Widgets.TipOwner(self, "ANCHOR_RIGHT")
                local lines = {}
                for i = 2, #tip do lines[#lines + 1] = tip[i] end
                Widgets.AddHelp(GameTooltip, tip[1], lines)
                exact()
                GameTooltip:Show()
                return
            end
            -- (An item's own tooltip is on its name alone, row.nameArea; the rest of the row has the row's lines.)
            local link = Widgets.RowLink(data)
            -- A cut first cell shows in full on hover (UI.md Tables 2).
            local first = self.cells[1]
            local cut = data and first:IsShown() and first:IsTruncated()
            -- (A row's own lines: on any row, a band's too (its actual values, SDD 181).)
            local hover = data and data.hover
            -- (A band's row has no item: its click, the band's odds, is said on the whole row.)
            local hint = (link or (data and data.bandRef)) and ns.RowHint and ns.RowHint(data)
            if cut or hover or (hint and not link) or Widgets.HasExactLines(list.columns, data) then
                Widgets.TipOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(cut and first:GetText() or Widgets.CellText(data.cells[1]) or "", 1, 1, 1, 1, true)
                if hint then GameTooltip:AddLine(hint, 0.5, 0.8, 1) end
                if hover then GameTooltip:AddLine(hover, 1, 1, 1, true) end
                exact()
                GameTooltip:Show()
            end
        end)
        -- Over the name, the game's item tooltip (the user, 2026-11-30, UI.md Tables 28), with the row's lines.
        row.nameArea = Widgets.NameArea(row, row.cells[1], function(self)
            local data = row.data
            local link = Widgets.RowLink(data)
            if not link or data.tip then return end
            Widgets.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(link)
            local hint = ns.RowHint and ns.RowHint(data)
            if hint then GameTooltip:AddLine(hint, 0.5, 0.8, 1) end
            if data.hover then GameTooltip:AddLine(data.hover, 1, 1, 1, true) end
            Widgets.AddExactLines(GameTooltip, list.columns, data)
            GameTooltip:Show()
        end)
        row:SetScript("OnClick", function(self)
            if self.data and self.data.onClick then self.data.onClick(self.data) return end
            if self.data and ns.RowClick then ns.RowClick(self.data) end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if ACTION_W > 0 then
            row.action = Widgets.Button(row, "", 64, function()
                local a = row.data and row.data.action
                if a and a.onClick then a.onClick() end
            end)
            row.action:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            -- (Its hover: the row's `action.tip` (title, text) and, while it is off, `action.reason`, UI.md Actions 3.)
            row.action:SetScript("OnEnter", function(self)
                local a = row.data and row.data.action
                if not a or not (a.tip or self.reason) then return end
                Widgets.TipOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self:GetText() or "", 1, 1, 1)
                if a.tip then GameTooltip:AddLine(a.tip, 1, 0.82, 0, true) end
                GameTooltip:Show()
            end)
            row.action:SetScript("OnLeave", function() GameTooltip:Hide() end)
            Widgets.ReasonTip(row.action)
            row.action:Hide()
            row.warn = CreateFrame("Frame", nil, row)
            row.warn:SetSize(18, 18)
            row.warn:SetPoint("RIGHT", row.action, "LEFT", -4, 0)
            local sign = row.warn:CreateTexture(nil, "ARTWORK")
            sign:SetAllPoints()
            sign:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
            row.warn:EnableMouse(true)
            row.warn:SetScript("OnEnter", function(self)
                local w = row.data and row.data.warn
                if not w then return end
                Widgets.TipOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(w.title, 1, 0.3, 0.3)
                Widgets.AddHelp(GameTooltip, nil, w.text)
                GameTooltip:Show()
            end)
            row.warn:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.warn:Hide()
        end
        row:Hide()
        rows[r] = row
    end

    local bar = Widgets.ScrollBar(list, function(value)
        if value ~= list.offset then
            list.offset = value
            list:Refresh()
        end
    end)
    bar:SetPoint("TOPRIGHT", list, "TOPRIGHT", SKIN and -3 or 0, -HEAD_H - (SKIN and 3 or 0))
    bar:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", SKIN and -3 or 0, SKIN and 3 or 0)
    local function wheel(_, delta)
        list.offset = math.max(0, list.offset - delta * 3)
        list:Refresh()
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", wheel)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", wheel)

    -- The title band's height (HEAD_H; TITLE_LINE_H more per line of a wrapped title, SDD 159; SUB_H more with a
    -- title's second line, `col.sub`): the band, the titles, the rows under it, the scroll bar and the titles' help
    -- areas move with it.
    local titleH = HEAD_H
    local function placeHead(wrapH, subH)
        local h = HEAD_H + wrapH + subH
        if h == headH and titleH == HEAD_H + wrapH then return end
        if h ~= headH then list.headChanged = true end   -- (list.onHeadChanged runs after this Refresh)
        headH, titleH = h, HEAD_H + wrapH
        list.headHeight = h
        for i, t in ipairs(headers) do
            -- (A band of more lines: every title's last line at the same height, right over its second line.)
            t:SetHeight(wrapH > 0 and titleH - 5 or titleH)
            t:SetJustifyV(wrapH > 0 and "BOTTOM" or "MIDDLE")
            subs[i]:ClearAllPoints()
            subs[i]:SetPoint("TOPLEFT", t, "TOPLEFT", 0, -(titleH - 4))
            subs[i]:SetPoint("TOPRIGHT", t, "TOPRIGHT", 0, -(titleH - 4))
        end
        if rawget(list, "headBand") then list.headBand:SetHeight(h) end
        if rawget(list, "titleToggle") then list.titleToggle:SetHeight(h) end
        for r, row in ipairs(rows) do
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -h - (r - 1) * ROW_H)
            row:SetPoint("RIGHT", list, "RIGHT", -BAR_W, 0)
            row.wrapY = nil   -- (a wrapping row is placed again at its next Refresh)
        end
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", list, "TOPRIGHT", SKIN and -3 or 0, -h - (SKIN and 3 or 0))
        bar:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", SKIN and -3 or 0, SKIN and 3 or 0)
        for i, area in ipairs(helps) do
            area:ClearAllPoints()
            area:SetPoint("TOPLEFT", headers[i], "TOPLEFT", 0, 0)
            area:SetPoint("BOTTOMRIGHT", headers[i], "BOTTOMRIGHT", 0, -(h - (wrapH > 0 and titleH - 5 or titleH)))
        end
    end
    function list:SetColumns(cols, setId)
        assert(#cols <= MAX_COLS, "Widgets.List: " .. #cols .. " columns, at most " .. MAX_COLS)
        local chooser = rawget(self, "chooser")
        if chooser and setId ~= rawget(self, "columnSet") then chooser.Close() end
        self.columns, self.columnSet = cols, setId
        self.sortDirty = true
    end

    function list:SetSource(count, getRow)
        self.rawCount, self.rawGet = count, getRow
        self.count, self.getRow = count, getRow
        self.sortDirty = true
    end

    -- Sorting (Widgets.SortRows). The order is saved under `list.sortId` (else the column set's id); a list with
    -- neither, without titles, or a statement has none. `list.sortState(create)`: the owner keeps the order itself.
    function list:SortState(create)
        local own = rawget(self, "sortState")
        if own then return own(create) end
        return Widgets.SortState(rawget(self, "sortId") or rawget(self, "columnSet"), create)
    end
    function list:Sortable(i)
        if opts.sort == false or HEAD_H == 0 then return false end
        if not (rawget(self, "sortState") or rawget(self, "sortId") or rawget(self, "columnSet")) then return false end
        return Widgets.ColumnSortable(self.columns, i)
    end
    function list:ApplySort()
        self.sortDirty = nil
        local count, getRow = self.rawCount or 0, self.rawGet
        local st = self:SortState(false)
        local i = st and Widgets.SortColumn(self.columns, st)
        self.sortedBy, self.sortDesc = nil, nil
        if not (i and getRow and self:Sortable(i)) then
            self.count, self.getRow = count, getRow
            return
        end
        self.sortedBy, self.sortDesc = i, st.desc and true or false
        -- (`list.presorted`: the owner's rows come in this order already, by values of its own: the Purchases' groups.)
        if count < 2 or rawget(self, "presorted") then return end
        local all = {}
        for r = 1, count do all[#all + 1] = getRow(r) end
        local sorted = Widgets.SortRows(all, i, st.desc)
        self.count, self.getRow = #sorted, function(r) return sorted[r] end
    end
    function list:SortBy(i)
        local all = {}
        for r = 1, math.min(self.rawCount or 0, Widgets.MEASURE_ROWS) do all[#all + 1] = self.rawGet(r) end
        Widgets.SortClick(self:SortState(true), self.columns, i, all)
        self.sortDirty, self.offset = true, 0
        local fn = rawget(self, "onSortChanged") or rawget(self, "onColumnsChanged")
        if fn then fn() else self:Refresh() end
    end

    function list:Refresh()
        local cols = self.columns
        -- A table shown before it has columns (a window drawing its views) has nothing to draw yet.
        if not cols or #cols == 0 then return end
        if self.sortDirty then self:ApplySort() end
        local sortedBy, sortDesc = rawget(self, "sortedBy"), rawget(self, "sortDesc")
        -- The columns hidden with the chooser take no room; the first one always shows.
        local setId, shown = rawget(self, "columnSet"), {}
        for i, col in ipairs(cols) do shown[i] = i == 1 or Widgets.ColumnShown(setId, Widgets.ColumnKey(col)) end
        local chooser = rawget(self, "chooser")
        if chooser then chooser:SetShown(setId ~= nil) end
        -- Every title laid out by the one rule (Widgets.TitleLayout, SDD 159): wrapped to its values' width, its
        -- abbreviation on the second line; the band is as tall as the tallest title on show.
        local titles, samples, subTexts = {}, {}, {}
        for i, col in ipairs(cols) do samples[i] = col.sample end
        local need, textNeed, lines = nil, nil, 1
        -- One left edge for the first column (the user, 2026-11-30): its title, its top-level rows and its totals start
        -- at one x, after the icon and the open/close arrow of the top-level rows (`lead`); a row under a heading is one
        -- step (STEP) right of that heading's text, each level one step further (2026-12-02); a table without headings
        -- has no indent at all.
        local STEP = TOGGLE + 4
        local hasHeads, lead = false, 0
        for r = 1, math.min(self.count, Widgets.MEASURE_ROWS) do
            local data = self.getRow(r)
            if data and (data.open ~= nil or data.group or data.head) then hasHeads = true break end
        end
        -- A table with headings (the Log's days too) draws its other rows on the light stripes.
        self.dimHeads = hasHeads
        for r = 1, hasHeads and 0 or math.min(self.count, Widgets.MEASURE_ROWS) do
            local data = self.getRow(r)
            if data and data.dayHead then self.dimHeads = true break end
        end
        local function ownLead(data)
            return (data.open ~= nil and STEP or 0) + (data.itemID and ROW_H or 0)
        end
        for r = 1, math.min(self.count, Widgets.MEASURE_ROWS) do
            local data = self.getRow(r)
            if data and not data.span and (not hasHeads or (data.indent or 0) <= 0) then lead = math.max(lead, ownLead(data)) end
        end
        -- The table's + / - (Collapse all / Expand all, Widgets.GroupAllButton) in the title band before the first
        -- title, on the x of the topmost heading's arrow: the first title starts after it. A title band that opens and
        -- closes keeps its own arrow one step right of it (`groupAllSlot`: a table that lines up with one that has it).
        local gAll = HEAD_H > 0 and rawget(self, "groupAll") or nil
        local slot = HEAD_H > 0 and (rawget(self, "groupAllSlot") or gAll ~= nil) or false
        local bandOpen = HEAD_H > 0 and rawget(self, "titleOpen") ~= nil
        if bandOpen then lead = math.max(lead, slot and 2 * STEP or STEP) end
        if gAll and hasHeads then lead = math.max(lead, STEP) end
        self.bandArrowX = (bandOpen and slot) and 4 + STEP or 4
        -- Every row under a heading one step right of that heading's text, each level further (the user, 2026-12-02:
        -- "Expanded items should always be indented from their parent header"): its level is the number of headings
        -- it is under (Widgets.IndentLevels), never less than its own `depth`.
        local levels = hasHeads and Widgets.IndentLevels(self.count, self.getRow) or {}
        local function textX(data)
            local level = (hasHeads and (data.indent or 0) > 0)
                and math.max(1, levels[data] or 1, tonumber(data.depth) or 0) or 0
            return math.max(lead + STEP * level, ownLead(data))
        end
        self.textX, self.titleLead, self.askRoom = textX, lead, ASK_ROOM
        -- (Where the + / - goes: the arrow of the topmost heading in the rows, else the band's left end.)
        self.groupAllX = 4
        if not bandOpen then
            for r = 1, math.min(self.count, Widgets.MEASURE_ROWS) do
                local data = self.getRow(r)
                if data and data.open ~= nil and not data.span then
                    self.groupAllX = 4 + textX(data) - (data.itemID and ROW_H or 0) - STEP
                    break
                end
            end
        end
        local function cellsOf(r)
            local data = self.getRow(r)
            if not data or data.span then return nil end
            -- (A total's texts are in its larger font, measured in that font.)
            return data.cells, textX(data) + (data.ask and ASK_ROOM or 0), data.bold and BOLD_FONT or CELL_FONT
        end
        if opts.fit ~= false and HEAD_H > 0 then
            need, textNeed, titles, subTexts, lines = Widgets.FitTitled(cols, self.count, cellsOf, samples, sortedBy,
                sortDesc, shown)
        else
            for i, col in ipairs(cols) do
                titles[i] = Widgets.SortTitle(col[1], i, sortedBy, sortDesc)
                subTexts[i] = HEAD_H > 0 and col.sub or nil
            end
            if opts.fit ~= false then
                need, textNeed = Widgets.FitColumns(titles, self.count, cellsOf, nil, samples, subTexts)
            end
        end
        local anySub = false
        for i = 1, #cols do if shown[i] and subTexts[i] then anySub = true end end
        if HEAD_H > 0 then placeHead((lines - 1) * Widgets.TITLE_LINE_H, anySub and Widgets.SUB_H or 0) end
        -- A column whose cells wrap (`col.room`, SDD 156): its rows have heights of their own, laid out below once
        -- the column's width is known.
        local prose
        for i, col in ipairs(cols) do if shown[i] and col.room then prose = i end end
        local proseRoom = prose and cols[prose].room(self)
        -- (Its height as its anchors give it, Widgets.SettledHeight: GetHeight() is 0 before the client places it.)
        -- (+ FIT_SLACK: the client gives sizes back a little short at a UI scale like 0.7, 625.9999 for 626; floored
        -- as they are, a window sized to its rows lost its last row to the scroll bar.)
        local fit
        if not prose then
            fit = math.max(1, math.min(MAX_ROWS,
                math.floor((Widgets.SettledHeight(self) - headH - EDGE + Widgets.FIT_SLACK) / ROW_H)))
            self.offset = math.max(0, math.min(self.offset, self.count - fit))
            self.atBottom = self.offset >= self.count - fit   -- (a log follows its last line while this is true)
            bar:Update(self.offset, self.count - fit)
        end
        -- Column positions. The first column takes what is left of the width and shrinks with the
        -- window; a column that still does not fit is left out, from the right.
        -- (Its width as its anchors give it now: GetWidth() lags its window for a frame, Widgets.SettledWidth; where
        -- its anchors do not reach the window and the client has not placed it, 0: see below.)
        local width = Widgets.SettledWidth(self)
        local avail = width - BAR_W - 8 - ACTION_W
        local spanW = avail - 4   -- (a note's width: the whole row up to the scroll bar)
        -- Every column but the first is as wide as its widest text (title or cell), and no wider; the first
        -- takes the room that is left. Where the client cannot measure text, the widths given are used.
        -- A column that holds a control (`least`: the control's width, a true constant) is at least that wide.
        if need then
            for i, col in ipairs(cols) do if col.least then need[i] = math.max(need[i], col.least) end end
            -- (A column that wraps is as wide as its widest text, at most its room: a longer text takes more lines.)
            if prose and proseRoom then
                local room = math.max(40, math.floor(proseRoom))
                need[prose] = math.min(need[prose], room + Widgets.CELL_PAD)
                if textNeed and textNeed[prose] then textNeed[prose] = math.min(textNeed[prose], room) end
            end
        end
        -- A title band that opens and closes: its arrow before the first title, counted in that column's width.
        local titleOpen = rawget(self, "titleOpen")
        if HEAD_H == 0 then titleOpen = nil end
        local arrowW = titleOpen ~= nil and TOGGLE + 4 or 0
        local band = rawget(self, "titleToggle")
        if band then
            band:SetShown(arrowW > 0)
            if arrowW > 0 then
                Widgets.GroupArrow(band.arrow, titleOpen)
                band.arrow:ClearAllPoints()
                band.arrow:SetPoint("LEFT", band, "LEFT", self.bandArrowX or 4, 0)
            end
        end
        -- (The first title starts where the top-level rows' text does: `lead`, the band's arrow in it.)
        if need and lead > 0 then
            local tw = Widgets.TextWidth(titles[1], TITLE_FONT)
            if tw then need[1] = math.max(need[1], math.ceil(tw) + Widgets.CELL_PAD + lead) end
            -- (What the self-check places in the first title's box, which starts `lead` in: its rows' text from there.)
            if textNeed then textNeed[1] = math.max((textNeed[1] or 0) - lead, tw or 0) end
        end
        -- (What the self-check places in each column's box: the widest text of the data, on show or not.)
        self.textNeed = textNeed
        -- The space before each column: its text NORMAL_GAP from the one before, by the one justification rule.
        local gapBefore, prev = {}, 1
        for i = 2, #cols do
            if shown[i] then
                gapBefore[i] = Widgets.ColumnGap(Widgets.ColumnJustify(prev, cols), Widgets.ColumnJustify(i, cols))
                prev = i
            end
        end
        local fixed = 0
        for i = 2, #cols do if shown[i] then fixed = fixed + (need and need[i] or cols[i][2]) + gapBefore[i] end end
        local allFixed = fixed
        -- Not laid out by the client yet (a panel shown in this frame: its width is 0 until the client places it):
        -- as wide as its columns need, never its first column squeezed to 10 px with the others left out (the Sell
        -- tab's "Price each" and the Materials window's "Material" read as cut in the client, 2026-11-29). Its
        -- OnSizeChanged lays it out again at its real width.
        if width <= 1 and need then
            avail = fixed + need[1]
            spanW = avail - 4
        end
        -- Where text is measured: the first column keeps room for its text (up to MIN_FIRST); a column that would
        -- leave it less is left out, from the right, and the first column takes its room too.
        -- (+ FIT_SLACK: a window sized to its table's need gets its width back a hair short in the client, 818.9999 for
        -- 819; with a first column under MIN_FIRST that left the last column out: the Limits' Weapons: Override.)
        local fits = {}
        for i = 1, #cols do fits[i] = shown[i] end
        -- A column left out shows unticked in the column chooser, the reason on hover (UI.md Tables 2): no note.
        local leftOut = {}
        if need then
            local least = math.min(need[1], MIN_FIRST)
            for i = #cols, 2, -1 do
                if avail - fixed + Widgets.FIT_SLACK >= least then break end
                if fits[i] then
                    fits[i], fixed = false, fixed - need[i] - gapBefore[i]
                    table.insert(leftOut, 1, tostring(Widgets.ColumnKey(cols[i])))
                end
            end
        end
        self.leftOut = leftOut
        local first = math.max(MIN_FIRST, avail - fixed)
        -- The first column (the row's label) takes all the free width, so the other columns end at the right edge
        -- (UI.md Tables 2): in a statement and in every other table alike.
        if need then first = math.max(math.min(40, need[1]), avail - fixed) end
        local xs, ws, x = {}, {}, 4
        for i, col in ipairs(cols) do
            if i > 1 and ((need and fits[i]) or (not need and shown[i])) then x = x + gapBefore[i] end
            xs[i], ws[i] = x, (i == 1 and first or (need and need[i] or col[2]))
            if not need then fits[i] = shown[i] and (i == 1 or (x + ws[i] <= avail + 4)) end
            if (need and fits[i]) or (not need and shown[i]) then x = x + ws[i] end
        end
        -- Where no other column fits (or none shows), the first one takes the width.
        local second
        for i = 2, #cols do if shown[i] then second = i break end end
        if not (second and fits[second]) then ws[1] = math.max(10, avail - 4) end
        -- The buttons' column is a column like the others: right after the last one, as wide as its warning
        -- sign and its button. (Where text cannot be measured, it stays at the right edge.)
        local actionX = need and ACTION_W > 0 and math.min(x, avail + 4) or nil
        -- Where the amounts are: from the second column shown to the right end of the last one (the rules).
        local ruleL, ruleR
        for i = 2, #cols do
            if fits[i] then
                ruleL = ruleL or xs[i]
                ruleR = xs[i] + ws[i]
            end
        end
        self.amountsRight = ruleR
        -- The width the columns need, the buttons' column and the scroll bar included (a window that fits
        -- its list reads it), with the first column at its full width even where this one cut it. nil where
        -- text cannot be measured.
        local full = need and (4 + need[1] + allFixed) or nil
        -- An empty table's note (a row with `span`) is shown in full (UI.md Tables 6): it is content too.
        local noteNeed = 0
        if need then
            for r = 1, math.min(self.count, Widgets.MEASURE_ROWS) do
                local data = self.getRow(r)
                if data and data.span then
                    noteNeed = math.max(noteNeed, math.ceil(Widgets.TextWidth(data.cells[1]) or 0) + BAR_W + 12)
                end
            end
        end
        self.neededWidth = need and math.max(full + ACTION_W + BAR_W + 4, noteNeed) or nil
        self.columnsWidth = need and (full + ACTION_W + BAR_W + 4) or nil   -- (the same without the note: the self-check)
        self.noteWidth = need and noteNeed or nil   -- (a window keeps it at its smallest width too)
        -- What the first column was given over its text (a window forced wider by its controls): the self-check
        -- allows that much more after it (Widgets.CheckLayout).
        self.spare = need and fits[1] and math.max(0, ws[1] - need[1]) or 0
        -- The narrowest width that leaves no column out: the first one with room for its text up to MIN_FIRST
        -- (a window that fits its tables reads it, Widgets.FitTables).
        self.fitWidth = need and math.max(noteNeed, math.ceil(4 + math.min(need[1], MIN_FIRST) + allFixed + BAR_W + 4
            + ACTION_W)) or nil
        if actionX and rawget(list, "actionTitle") then
            list.actionTitle:ClearAllPoints()
            list.actionTitle:SetPoint("TOPLEFT", self, "TOPLEFT", actionX + 22, 0)
        end
        for i = 1, MAX_COLS do
            local h, col = headers[i], cols[i]
            local on = col and fits[i] and HEAD_H > 0
            if on then
                h:ClearAllPoints()
                local shift = i == 1 and lead or 0
                h:SetPoint("TOPLEFT", self, "TOPLEFT", xs[i] + shift, 0)
                h:SetWidth(ws[i] - shift) h:SetJustifyH(Widgets.ColumnJustify(i, cols)) h:SetText(titles[i]) h:Show()
            else
                h:Hide()
            end
            local sub = on and subTexts[i]
            if sub then
                subs[i]:SetJustifyH(Widgets.ColumnJustify(i, cols))
                subs[i]:SetText(sub)
            end
            subs[i]:SetShown(sub and true or false)
            helpText[i] = on and Widgets.ColumnHelp(col) or nil
            helps[i]:SetShown(on and (helpText[i] ~= nil or self:Sortable(i)) or false)
        end
        -- A pinned first row (row.pinned) stays in the first line; the rows under it scroll (its count is the same:
        -- row r shows row r + offset, the first line row 1).
        local top = self.count > 0 and self.getRow(1) or nil
        local pinned = top ~= nil and top.pinned == true
        -- Rows that wrap (SDD 156): each row as tall as its wrapped text (ROW_H for one line). The offset counts rows;
        -- its end is the first row of the last screen that fits in full, so the last row is always whole at the bottom.
        -- Measured: the rows on screen and that last screen, no more (a 5000-line log stays fast). At the end before
        -- (the offset not moved since), it stays at the end: a resize keeps a log following its last line.
        local tops, heights, rowsOf
        -- Columns of values on lines (`col.stack`: a range, low, avg and high, ns.StackText): a row as tall as its
        -- lines (the user, 2026-11-30: "one value per line").
        local stack = {}
        for i, col in ipairs(cols) do if shown[i] and fits[i] and col.stack then stack[#stack + 1] = i end end
        if prose or #stack > 0 then
            pinned = false
            local room = Widgets.SettledHeight(self) - headH - EDGE + Widgets.FIT_SLACK
            local wrapW = prose and math.max(10, ws[prose])
            local memo = {}
            rowsOf = {}
            local function heightOf(idx)
                local h = memo[idx]
                if h then return h end
                local data = self.getRow(idx)
                rowsOf[idx] = data
                h = ROW_H
                if data and prose and fits[prose] and not data.span then
                    local text = Widgets.CellText(data.cells[prose])
                    h = ROW_H + Widgets.WrapExtra(text, data.bold and BOLD_FONT or CELL_FONT, wrapW)
                end
                if data and not data.span and data.cells then
                    for _, i in ipairs(stack) do
                        local _, n = Widgets.CellText(data.cells[i]):gsub("\n", "")
                        if n > 0 then
                            h = math.max(h, ROW_H + math.ceil(n * Widgets.LineHeight(data.bold and BOLD_FONT or CELL_FONT)))
                        end
                    end
                end
                memo[idx] = h
                return h
            end
            local lastEnd = rawget(self, "maxOffset")
            if rawget(self, "atBottom") and lastEnd and self.offset >= lastEnd then self.offset = math.huge end
            local k, used = self.count, 0
            while k >= 1 and self.count - k < MAX_ROWS do
                local h = heightOf(k)
                if k < self.count and used + h > room then break end
                used, k = used + h, k - 1
            end
            local maxOffset = math.max(0, k)
            self.offset = math.max(0, math.min(self.offset, maxOffset))
            self.atBottom, self.maxOffset = self.offset >= maxOffset, maxOffset
            bar:Update(self.offset, maxOffset)
            tops, heights, fit = {}, {}, 0
            local y = 0
            while fit < MAX_ROWS and self.offset + fit < self.count do
                local h = heightOf(self.offset + fit + 1)
                if fit > 0 and y + h > room then break end
                fit = fit + 1
                tops[fit], heights[fit], y = y, h, y + h
            end
            fit = math.max(1, fit)
        end
        for r = 1, MAX_ROWS do
            local row = rows[r]
            if heights then
                local h = heights[r] or ROW_H
                -- (TOPLEFT and TOPRIGHT: a middle anchor (RIGHT) would make its height the distance to the list's
                -- middle, not its own.)
                -- (Placed again only where it moved: each move makes the client lay the list out again.)
                local y = -headH - (tops[r] or (r - 1) * ROW_H)
                if rawget(row, "wrapY") ~= y then
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, y)
                    row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -BAR_W, y)
                    row.wrapY = y
                end
                if rawget(row, "wrapped") ~= h then row:SetHeight(h) row.wrapped = h end
            elseif rawget(row, "wrapped") then
                -- (Back to one height: the wrapping column hidden with the chooser.)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -headH - (r - 1) * ROW_H)
                row:SetPoint("RIGHT", list, "RIGHT", -BAR_W, 0)
                row:SetHeight(ROW_H)
                for _, fs in ipairs(row.cells) do
                    fs:SetHeight(ROW_H) fs:SetWordWrap(false) fs:SetJustifyV("MIDDLE")
                    fs.wrapH, fs.wraps = nil, nil
                end
                row.wrapped, row.wrapY = nil, nil
            end
            local idx = (pinned and r == 1) and 1 or (r + self.offset)
            local data = r <= fit and idx <= self.count and ((rowsOf and rowsOf[idx]) or self.getRow(idx)) or nil
            row.data = data
            local dim = SKIN and Widgets.IsHeading(data)
            if SKIN then
                row.groupBand:SetShown(data ~= nil and not dim and (data.group == true or data.picked == true))
                Widgets.ShowHeading(row, dim and Widgets.HeadingLevel(data) or nil)
                local light = data ~= nil and not dim and rawget(self, "dimHeads") == true and not data.pinned
                    and data.rule == nil
                Widgets.ChildStripe(row, light, r)
            end
            if ACTION_W > 0 then
                local a = data and data.action
                row.action:SetShown(a ~= nil)
                if a then
                    row.action:SetText(a.text)
                    row.action:SetEnabled(a.enabled and true or false)
                    -- (Off: its reason on hover; a row's `action.reason`, UI.md Actions 3.)
                    row.action.reason = not a.enabled and a.reason or nil
                end
                row.warn:SetShown(data ~= nil and data.warn ~= nil)
                if actionX then
                    row.warn:ClearAllPoints()
                    row.warn:SetPoint("LEFT", row, "LEFT", actionX, 0)
                    row.action:ClearAllPoints()
                    row.action:SetPoint("LEFT", row, "LEFT", actionX + 22, 0)
                end
            end
            local rule = data and ruleL and data.rule
            for i, t in ipairs(row.rules) do
                local on = rule == "final" or ((rule == "total" or rule == "under") and i == 1)
                if on and rule == "under" then
                    -- (A totals row's line spans the whole table, the row's name too: SDD 153.)
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 1, 1)
                    t:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", BAR_W - 1, 1)
                elseif on then
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", row, i == 1 and "TOPLEFT" or "BOTTOMLEFT", ruleL, i == 1 and -1 or (i == 2 and 4 or 2))
                    t:SetWidth(ruleR - ruleL)
                end
                t:SetShown(on and true or false)
            end
            if not data then
                row:Hide()
            else
                -- (Its text at textX: the arrow and the icon right before it.)
                local textIndent = self.textX(data)
                local indent = textIndent - (data.itemID and ROW_H or 0) - (data.open ~= nil and TOGGLE + 4 or 0)
                if data.open ~= nil then
                    Widgets.GroupArrow(row.toggle, data.open)
                    row.toggle:ClearAllPoints()
                    row.toggle:SetPoint("LEFT", row, "LEFT", 4 + indent, 0)
                    row.toggle:Show()
                    indent = indent + TOGGLE + 4
                else
                    row.toggle:Hide()
                end
                local icon = data.itemID and Widgets.IconOf(data.itemID)
                if icon then
                    row.icon:ClearAllPoints()
                    row.icon:SetPoint("LEFT", row, "LEFT", 4 + indent, 0)
                    row.icon:SetTexture(icon)
                    row.icon:Show()
                else
                    row.icon:Hide()
                end
                for i = 1, MAX_COLS do
                    local fs, col = row.cells[i], cols[i]
                    if col and fits[i] and not (data.span and i > 1) then
                        local extra = i == 1 and textIndent or 0
                        fs:ClearAllPoints()
                        if heights then
                            -- (Rows of their own heights: every cell as tall as its row, its text centred in it, one
                            -- line or more: the user, 2026-11-30, "center lines in rows vertically", any row.)
                            local wraps = (i == prose or (data.cells[i] or ""):find("\n", 1, true) ~= nil)
                                and not data.span
                            fs:SetPoint("TOPLEFT", row, "TOPLEFT", xs[i] + extra, 0)
                            local fh = heights[r]
                            if rawget(fs, "wrapH") ~= fh then fs:SetHeight(fh) fs.wrapH = fh end
                            if rawget(fs, "wraps") ~= wraps then fs:SetWordWrap(wraps) fs.wraps = wraps end
                        else
                            fs:SetPoint("LEFT", row, "LEFT", xs[i] + extra, 0)
                        end
                        local askW = (i == 1 and data.ask and not data.span) and ASK_ROOM or 0
                        fs:SetWidth(math.max(10, (data.span and spanW or ws[i]) - extra - askW))
                        -- (A first cell may end with "...", its text on hover; a note must fit: the fit spec checks.)
                        if i == 1 then fs.canCut = not data.span end
                        fs:SetJustifyH(Widgets.ColumnJustify(i, cols))
                        fs.measureFont = data.bold and BOLD_FONT or CELL_FONT
                        fs:SetFontObject(fs.measureFont)
                        -- (After the font: setting a font object sets its own vertical justification. Centred.)
                        fs:SetJustifyV("MIDDLE")
                        fs:SetText((dim and i > 1) and Widgets.GreyText(data.cells[i]) or ownColour(data.cells[i]))
                        fs:Show()
                    else
                        fs:Hide()
                    end
                end
                row.nameArea:SetShown(Widgets.RowLink(data) ~= nil and not data.tip and not data.span)
                -- (The "?" 6 px after the first cell's text, inside the column: its room is measured with it.)
                local ask = data.ask ~= nil and not data.span and fits[1] and true or false
                row.ask:SetShown(ask)
                if ask then
                    local tw = math.min(tonumber((row.cells[1]:GetStringWidth())) or 0,
                        math.max(0, ws[1] - textIndent - ASK_ROOM))
                    row.ask:ClearAllPoints()
                    row.ask:SetPoint("LEFT", row, "LEFT", xs[1] + textIndent + tw + 6, 0)
                end
                row:Show()
            end
        end
        self:SyncGroupAll()
        -- (A title band of another height, wrapped titles, SDD 159: a window that sizes itself by it lays out again.)
        local changed = rawget(self, "onHeadChanged")
        if rawget(self, "headChanged") then
            self.headChanged = nil
            if changed then changed() end
        end
    end

    --- The table's Collapse all / Expand all, its + / - (Widgets.GroupAllButton, SDD 149): `button` (nil: none) follows
    --- the table's headings (rows with `open` ~= nil, and a title band that opens and closes) at each Refresh, in the
    --- table's title band before the first title, on the x of the topmost heading's arrow (the user, 2026-12-02); a
    --- click sets every heading of `states` (the tables of ns.GroupState the headings are kept in) closed or open, then
    --- `changed()`.
    function list:SetGroupAll(button, states, changed)
        local old = rawget(self, "groupAll")
        if old and old ~= button then old:Hide() end
        if button and button:GetParent() ~= self then button:SetParent(self) end
        self.groupAll, self.groupStates, self.groupChanged = button, states, changed
    end
    function list:SyncGroupAll()
        local b = rawget(self, "groupAll")
        if not b or not self:IsShown() then return end
        local any, open = false, false
        local band = rawget(self, "titleOpen")
        if HEAD_H > 0 and band ~= nil then any, open = true, band == true end
        local getRow = rawget(self, "rawGet")
        for r = 1, getRow and (self.rawCount or 0) or 0 do
            if open then break end
            local data = getRow(r)
            if data and data.open ~= nil then any, open = true, data.open and true or false end
        end
        b:Sync(any, open, rawget(self, "groupStates"), rawget(self, "groupChanged"))
        if HEAD_H == 0 then b:Hide() return end
        -- (Level with the first title: its one line, the last line of a band of wrapped titles.)
        b:At(self, (rawget(self, "groupAllX") or 4) + TOGGLE / 2, titleH > HEAD_H and titleH - 11 or HEAD_H / 2)
    end

    --- Draws again only the live cells of the rows on screen (row.live = { [column] = function() -> text, seconds
    --- left }: a countdown), in the widths they have (a live column keeps its `sample`'s width). Returns true when one
    --- reached its end: the caller draws the table again.
    function list.RefreshLive()
        local ended = false
        for _, row in ipairs(rows) do
            local data = row:IsShown() and row.data
            if data and data.live then
                for i, fn in pairs(data.live) do
                    local fs = row.cells[i]
                    if fs and fs:IsShown() then
                        local text, left = fn()
                        if left and left <= 0 then ended = true end
                        fs:SetText(ownColour(text))
                    end
                end
            end
        end
        return ended
    end

    list:SetScript("OnSizeChanged", function() list:Refresh() end)
    return list
end

--- A scrolling stack of small tables ("cards"), each in its own sunken panel with a title band.
--- The caller anchors the returned frame.
---   stack:SetColumns({ { title, width, help = { title, text }, key = title, sep = true }, ... }, setId)
---                                                         the first column takes the spare width; setId as in
---                                                         Widgets.List (the chooser sits at the top right, over the
---                                                         scroll bar); `sep`: a vertical line before the column
---                                                         (two groups of columns, the Odds' table and yours)
---   stack:SetCards({ { title = text, facts = text or { { text, help = { title, text } }, ... },
---                      factsHelp = { title, text }, more = { title, line, ... } or function() -> that,
---                      pair = true, rows = { { cells, itemID } } }, ... })
---                                                         facts as parts: each with its own help on hover; `more`:
---                                                         a "?" at the card's top right shows the lines on hover;
---                                                         `pair`: cards next to each other share a row, two per row
---                                                         where both fit (else one), the same width each
---   stack:Refresh()
--- stack.fitWidth: the width two cards per row need (one where there are no pairs); stack.leastWidth: one per row;
--- stack.perRow: the cards per row now. stack.widthOf = function() -> the stack's width, from its window's (a constant
--- margin): read instead of the stack's own width, which lags its window's for a frame while the window is sized.
--- The column chooser: in the corner over the scroll bar; stack:ChooserOn(bar) at the right end of a row of controls;
--- stack:ChooserInCard() in the title band of the first row's last card, right of its "?" (no column kept for it).
--- stack.barOff = true: no scroll bar and no room kept for it (a window that fits its cards; it sets it false when
--- they do not fit the screen). stack.contentHeight: the height the cards need.
function Widgets.CardList(parent)
    -- (The title band has two lines: the title, and under it the card's facts.)
    local TITLE_H, HEAD_H, ROW_H, GAP, BAR_W, STEP, MAX_COLS = 40, 18, 22, 8, 18, 22, 10
    local HEADING_H, TOGGLE, SEP, MORE = 26, 18, 12, 18   -- a heading card; the open / close sign; a separator; "?"
    -- The group headings over the column titles (`col.group` on a group's first column: "Game rates"), one line.
    local GROUP_H = 16
    -- A card may be a heading (data.heading: its title only), may open and close (data.open ~= nil: the sign
    -- before its title, a click on its title band calls data.onClick), and may sit in (data.indent).
    local stack = CreateFrame("Frame", nil, parent)
    stack.offset, stack.cards, stack.data, stack.columns, stack.perRow = 0, {}, {}, {}, 1
    local scroll = CreateFrame("ScrollFrame", nil, stack)
    scroll:SetPoint("TOPLEFT", stack, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", stack, "BOTTOMRIGHT", -BAR_W, 0)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(10, 10)
    scroll:SetScrollChild(content)
    local bar = Widgets.ScrollBar(stack, function(value)
        if value ~= stack.offset then
            stack.offset = value
            stack:Refresh()
        end
    end)
    -- The column chooser, in the corner over the scroll bar (one for every card: they share their columns).
    local chooser = Widgets.ColumnChooser(stack, function()
        local entries = {}
        for i, col in ipairs(stack.columns) do
            entries[i] = { key = Widgets.ColumnKey(col), label = col[1], locked = i == 1 and FIRST_REASON or nil }
        end
        return rawget(stack, "columnSet"), entries
    end, function()
        local fn = rawget(stack, "onColumnsChanged")
        if fn then fn() else stack:Refresh() end
    end)
    chooser:SetPoint("TOPRIGHT", stack, "TOPRIGHT", -1, -2)
    chooser:Hide()
    stack.chooser = chooser
    -- The scroll bar under the chooser (`top` 20), or the whole height where the chooser is elsewhere (0).
    local function placeBar(top)
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", stack, "TOPRIGHT", 0, -top)
        bar:SetPoint("BOTTOMRIGHT", stack, "BOTTOMRIGHT", 0, 0)
    end
    placeBar(20)
    function stack:ChooserOn(row)
        chooser:SetParent(row)
        row:AddRight(chooser, 16)
        self.chooserAt = "bar"
        placeBar(0)
    end
    function stack:ChooserInCard()
        self.chooserAt = "card"
        placeBar(0)
    end
    -- The scroll bar's width now: none while `barOff`.
    local function barW() return rawget(stack, "barOff") and 0 or BAR_W end
    local function wheel(_, delta)
        stack.offset = math.max(0, stack.offset - delta * 3)
        stack:Refresh()
    end
    stack:EnableMouseWheel(true)
    stack:SetScript("OnMouseWheel", wheel)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", wheel)

    -- Where each column sits: packed from the left, each as wide as stack.widths says (see Refresh); a column
    -- hidden with the chooser takes no room; a column with `sep` starts SEP px later, after its line.
    -- The first column (the row's label) takes the card's spare width (`extra`), so the other columns end at the
    -- card's right edge and line up over cards of any indent.
    -- The space after column c: the next shown column's text NORMAL_GAP from its own (Widgets.ColumnGap); 0 at the end.
    local function gapAfter(c)
        local cols, shown = stack.columns, stack.colShown
        for n = c + 1, #cols do
            if shown[n] then return Widgets.ColumnGap(Widgets.ColumnJustify(c, cols), Widgets.ColumnJustify(n, cols)) end
        end
        return 0
    end
    local function columnX(i, extra)
        local cols, ws, shown = stack.columns, stack.widths, stack.colShown
        local x = 30
        for c = 1, i - 1 do
            if shown[c] then x = x + ws[c] + (c == 1 and extra or 0) + gapAfter(c) + (cols[c].sep and SEP or 0) end
        end
        -- (Every line before it moves it on, its own too: the columns after a line overlapped it by 4 px, 0.3.151.)
        if cols[i] and cols[i].sep then x = x + SEP end
        return x
    end
    local function place(region, card, i, _, extra)
        local cols, ws = stack.columns, stack.widths
        extra = extra or 0
        region:ClearAllPoints()
        -- (The first title where its rows' text starts, after their icon: one left edge, the user 2026-11-30.)
        do
            region:SetPoint("LEFT", card, "LEFT", columnX(i, extra), 0)
            region:SetWidth(ws[i] + (i == 1 and extra or 0))
        end
        region:SetJustifyH(Widgets.ColumnJustify(i, cols))
    end

    local function tip(self, help)
        if not help then return end
        Widgets.TipOwner(self, "ANCHOR_TOP")
        local lines = {}
        for n = 2, #help do lines[#lines + 1] = helpLine(help[n]) end
        Widgets.AddHelp(GameTooltip, help[1], lines)
        GameTooltip:Show()
    end

    local function newCard()
        local card = Widgets.Panel(content, 0, 0, 0, 0.5)
        local band = card:CreateTexture(nil, "BACKGROUND", nil, 1)
        band:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
        band:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -1)
        band:SetHeight(TITLE_H)
        band:SetColorTexture(1, 0.82, 0, 0.09)
        card.band = band
        card.toggle = card:CreateTexture(nil, "OVERLAY")
        card.toggle:SetSize(TOGGLE, TOGGLE)
        card.toggle:Hide()
        card.click = CreateFrame("Button", nil, card)
        card.click:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
        card.click:SetPoint("TOPRIGHT", card, "TOPRIGHT", -200, 0)   -- (the facts' help stays reachable on the right)
        local clickHl = card.click:CreateTexture(nil, "HIGHLIGHT")   -- (a heading that opens and closes lights up)
        clickHl:SetAllPoints()
        clickHl:SetColorTexture(1, 1, 1, 0.08)
        card.click:SetScript("OnClick", function()
            if card.data and card.data.onClick then card.data.onClick(card.data) end
        end)
        -- A heading's help (data.help), on its whole band.
        card.click:SetScript("OnEnter", function(self) tip(self, card.data and card.data.help) end)
        card.click:SetScript("OnLeave", function() GameTooltip:Hide() end)
        card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -5)
        -- A heading's summary (data.summary: what the cards under it add up to), after its title.
        card.summary = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        card.summary:SetWordWrap(false)
        card.facts = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        card.facts:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -23)
        card.facts:SetJustifyH("LEFT")
        card.factsHelp = CreateFrame("Frame", nil, card)
        card.factsHelp:SetAllPoints(card.facts)
        card.factsHelp:EnableMouse(true)
        card.factsHelp:SetScript("OnEnter", function(self) tip(self, card.data and card.data.factsHelp) end)
        card.factsHelp:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- The facts as parts, each with its own help (made as needed).
        card.parts, card.partHelps = {}, {}
        -- The "?" at the top right: the card's other facts on hover.
        card.more = Widgets.Button(card, "?", MORE)
        card.more:SetHeight(MORE)
        card.more:SetPoint("TOPRIGHT", card, "TOPRIGHT", -5, -4)
        card.more:SetScript("OnEnter", function(self)
            local more = card.data and card.data.more
            if type(more) == "function" then more = more() end
            tip(self, more)
        end)
        card.more:SetScript("OnLeave", function() GameTooltip:Hide() end)
        card.more:Hide()
        -- The column titles, in a strip under the title band.
        card.heads = CreateFrame("Frame", nil, card)
        card.heads:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -TITLE_H - 1)
        card.heads:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -TITLE_H - 1)
        card.heads:SetHeight(HEAD_H)
        -- A line under the column titles (the user, 2026-11-29, SDD 153): the titles stand apart from the rows.
        card.headRule = Widgets.TitleRule(card.heads, card.heads, 1)
        card.headTexts, card.headHelps, card.seps, card.groupTexts = {}, {}, {}, {}
        for i = 1, MAX_COLS do
            local h = card.heads:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetHeight(HEAD_H)
            h.measureFont = TITLE_FONT   -- (its lines measured one by one: a wrapped title, SDD 159)
            card.headTexts[i] = h
            local area = CreateFrame("Frame", nil, card.heads)
            area:SetAllPoints(h)
            area:EnableMouse(true)
            area:SetScript("OnEnter", function(self)
                local col = stack.columns[i]
                local help = Widgets.ColumnHelp(col)
                if col and stack:Sortable(i) then
                    local own = help or {}
                    help = { own[1] or tostring(Widgets.ColumnKey(col)) }
                    for n = 2, #own do help[#help + 1] = own[n] end
                    help[#help + 1] = Widgets.SortHint(col)
                end
                tip(self, help)
            end)
            area:SetScript("OnLeave", function() GameTooltip:Hide() end)
            area:SetScript("OnMouseUp", function()
                if stack.columns[i] and stack:Sortable(i) then stack:SortBy(i) end
            end)
            card.headHelps[i] = area
        end
        card.rows = {}
        return card
    end

    -- A separator before column i: a thin line from the column titles to the card's bottom.
    local function separator(card, n, x)
        local t = card.seps[n]
        if not t then
            t = card:CreateTexture(nil, "ARTWORK")
            t:SetWidth(1)
            t:SetColorTexture(1, 0.82, 0, 0.45)
            card.seps[n] = t
        end
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", card, "TOPLEFT", x, -(TITLE_H + 3))
        t:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", x, 3)
        t:Show()
    end

    -- The facts of a card as parts, left to right, each with its help area; each as wide as its text in its font.
    local function factWidth(text)
        return math.ceil(Widgets.TextWidth(text, CELL_FONT) or Widgets.EstimateWidth(text)) + 2
    end
    -- What a card's title band needs: its facts in a row, 16 px apart, after the title's indent, and the "?".
    local function titleWidth(text)
        return math.ceil(Widgets.TextWidth(text or "", "GameFontNormal") or Widgets.EstimateWidth(text or "")) + 2
    end
    local CHOOSER_W = 16 + 4   -- (the chooser in a card: right of its "?", 4 px apart)
    -- The stack's Collapse all / Expand all (`stack.groupAll`, Widgets.GroupAllButton, shown: its Sync before the
    -- Refresh): its + / - at the left end of the first card's title band, on the x of the arrows; that card's arrow
    -- and title one step right of it (the user, 2026-12-02).
    local function groupAllOn(data)
        local b = rawget(stack, "groupAll")
        return b ~= nil and b:IsShown() and stack.data ~= nil and stack.data[1] == data
    end
    local function factsNeed(data)
        local parts = type(data.facts) == "table" and data.facts or {}
        local tx = (data.open ~= nil and (6 + TOGGLE + 4) or 8) + (groupAllOn(data) and TOGGLE + 4 or 0)   -- (as drawCard)
        if data.summary then return tx + titleWidth(data.title) + 12 + factWidth(data.summary) + 8 end
        if #parts == 0 then return 0 end
        local w = tx
        for n, part in ipairs(parts) do w = w + factWidth(part[1]) + (n > 1 and 16 or 0) end
        local inCard = rawget(stack, "chooserAt") == "card" and CHOOSER_W or 0
        return w + (data.more and (MORE + 5 + 8) or 8) + inCard
    end
    local function factParts(card, parts, x)
        for n, part in ipairs(parts) do
            local fs = card.parts[n]
            if not fs then
                fs = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(false)
                card.parts[n] = fs
                local area = CreateFrame("Frame", nil, card)
                area:SetAllPoints(fs)
                area:EnableMouse(true)
                area.uiKind = "help"
                area:SetScript("OnEnter", function(self) tip(self, rawget(self, "help")) end)
                area:SetScript("OnLeave", function() GameTooltip:Hide() end)
                card.partHelps[n] = area
            end
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", card, "TOPLEFT", x, -23)
            fs:SetText(part[1])
            local w = factWidth(part[1])
            fs:SetWidth(w)
            fs:Show()
            card.partHelps[n].help = part.help
            card.partHelps[n]:SetShown(part.help ~= nil)
            x = x + w + 16
        end
        for n = #parts + 1, #card.parts do card.parts[n]:Hide() card.partHelps[n]:Hide() end
    end

    local function newRow(card, r)
        local row = CreateFrame("Button", nil, card)
        row:SetHeight(ROW_H)
        row.index = r   -- (placed under the titles by drawCard: the titles' height depends on the group headings)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        if r % 2 == 0 then
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints()
            stripe:SetColorTexture(1, 1, 1, 0.035)
        end
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ROW_H - 4, ROW_H - 4)
        row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.cells = {}
        for i = 1, MAX_COLS do
            local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetHeight(ROW_H)
            fs:SetWordWrap(false)
            row.cells[i] = fs
        end
        -- Over the name, the game's item tooltip with the row's own lines (UI.md Tables 28); elsewhere those lines
        -- alone (the Odds: how many of your disenchants gave it), under the name.
        local function lines(data)
            for _, line in ipairs(data.lines or {}) do Widgets.AddHelp(GameTooltip, nil, line) end
            local hint = ns.RowHint and ns.RowHint(data)
            if hint then GameTooltip:AddLine(hint, 0.5, 0.8, 1) end
        end
        row:SetScript("OnEnter", function(self)
            local data = self.data
            if not (data and data.itemID and data.lines and #data.lines > 0) then return end
            Widgets.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(Widgets.CellText(data.cells and data.cells[1]) or "", 1, 1, 1, 1, true)
            lines(data)
            GameTooltip:Show()
        end)
        row.nameArea = Widgets.NameArea(row, row.cells[1], function(self)
            local id = row.data and row.data.itemID
            if not id then return end
            Widgets.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. id)
            lines(row.data)
            GameTooltip:Show()
        end)
        row:SetScript("OnClick", function(self)
            if self.data and self.data.onClick then self.data.onClick(self.data) return end
            if self.data and ns.RowClick then ns.RowClick(self.data) end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return row
    end

    function stack:SetColumns(cols, setId)
        assert(#cols <= MAX_COLS, "Widgets.CardList: " .. #cols .. " columns, at most " .. MAX_COLS)
        if setId ~= rawget(self, "columnSet") then chooser.Close() end
        self.columns, self.columnSet = cols, setId
    end
    function stack:SetCards(cards) self.data = cards end
    -- (Its cards for the indent check, Widgets.IndentProblem: a card under a heading card right of its title; the
    -- title's x as drawCard places it.)
    function stack.indentRows()
        local cards = rawget(stack, "data") or {}
        return #cards, function(r) return cards[r] end, function(d)
            return (d.indent or 0) + (d.open ~= nil and (6 + TOGGLE + 4) or 8)
        end
    end
    -- Sorting (Widgets.SortRows): the rows inside each card, by one order for every card of the stack, saved under
    -- `stack.sortId` (else the column set's id).
    function stack:SortState(create) return Widgets.SortState(rawget(self, "sortId") or rawget(self, "columnSet"), create) end
    function stack:Sortable(i)
        return (rawget(self, "sortId") or rawget(self, "columnSet")) ~= nil and Widgets.ColumnSortable(self.columns, i)
    end
    function stack:SortBy(i)
        local all = {}
        for _, data in ipairs(self.data) do for _, r in ipairs(data.rows or {}) do all[#all + 1] = r end end
        Widgets.SortClick(self:SortState(true), self.columns, i, all)
        local fn = rawget(self, "onSortChanged") or rawget(self, "onColumnsChanged")
        if fn then fn() else self:Refresh() end
    end

    -- The group headings (col.group on a group's first column): each group from its first column to the column
    -- before the next group (or the last), only the columns on show.
    local function groupsOf()
        local cols, shown, out = stack.columns, stack.colShown, {}
        for i = 1, #cols do
            if cols[i].group then out[#out + 1] = { text = cols[i].group, cols = {} } end
            local g = out[#out]
            if g and shown[i] then table.insert(g.cols, i) end
        end
        local kept = {}
        for _, g in ipairs(out) do if #g.cols > 0 then kept[#kept + 1] = g end end
        return kept
    end

    -- Draws one card at (x, -y) in the content, `width` wide; returns its height.
    local function drawCard(card, data, x, y, width, used, measured, rows)
        card.data = data
        local cols = stack.columns
        local titleH = data.heading and HEADING_H or TITLE_H
        local groups = stack.groups or {}
        local titleLinesH = ((rawget(stack, "titleLines") or 1) - 1) * Widgets.TITLE_LINE_H
        local headH = HEAD_H + titleLinesH + (#groups > 0 and GROUP_H or 0)
        local height = titleH + 2 + (#rows > 0 and (headH + #rows * ROW_H + 2) or 0)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
        card:SetSize(width, height)
        card.band:SetHeight(titleH)
        -- A heading card's band is a heading's strip (its level by its indent); a band card keeps its gold band.
        if data.heading then
            local lvl = (data.indent or 0) > 0 and 2 or 1
            local bg = Widgets.HEAD_BG[lvl]
            card.band:SetColorTexture(bg[1], bg[2], bg[3], 1)
        else
            card.band:SetColorTexture(1, 0.82, 0, 0.09)
        end
        -- (A heading card has no line around it and none under it: the user, 2026-12-01.)
        Widgets.SetEdges(card, not data.heading)
        card.click:SetHeight(titleH)
        -- A heading card has no facts: the whole title band is the click target.
        card.click:ClearAllPoints()
        card.click:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
        card.click:SetPoint("TOPRIGHT", card, "TOPRIGHT", data.heading and 0 or -200, 0)
        card.click:SetShown(data.onClick ~= nil)
        local tx, ax = 8, 6
        if groupAllOn(data) then
            stack.groupAll:At(card, 6 + TOGGLE / 2, (data.heading and 4 or 3) + TOGGLE / 2)
            tx, ax = tx + TOGGLE + 4, ax + TOGGLE + 4
        end
        if data.open ~= nil then
            Widgets.GroupArrow(card.toggle, data.open)
            card.toggle:ClearAllPoints()
            card.toggle:SetPoint("TOPLEFT", card, "TOPLEFT", ax, -(data.heading and 4 or 3))
            card.toggle:Show()
            tx = ax + TOGGLE + 4
        else
            card.toggle:Hide()
        end
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", card, "TOPLEFT", tx, data.heading and -6 or -5)
        card.title:SetText(data.title or "")
        if data.summary then
            card.summary:ClearAllPoints()
            card.summary:SetPoint("LEFT", card.title, "LEFT", titleWidth(data.title) + 12, 0)
            card.summary:SetWidth(factWidth(data.summary))
            card.summary:SetText(data.heading and Widgets.GreyText(data.summary) or data.summary)
            card.summary:Show()
        else
            card.summary:Hide()
        end
        local parts = type(data.facts) == "table" and data.facts or {}
        card.facts:ClearAllPoints()
        card.facts:SetPoint("TOPLEFT", card, "TOPLEFT", tx, -23)
        card.facts:SetText(type(data.facts) == "string" and data.facts or "")
        card.facts:SetShown(type(data.facts) == "string")
        card.factsHelp:SetShown(type(data.facts) == "string" and data.factsHelp ~= nil)
        factParts(card, parts, tx)
        card.more:SetShown(data.more ~= nil)
        card.more:ClearAllPoints()
        card.more:SetPoint("TOPRIGHT", card, "TOPRIGHT", -5, -4)   -- (Refresh moves it left of a chooser in the card)
        -- The room the columns leave in this card: the first column takes it.
        local extra = measured and math.max(0, math.floor(width - used)) or 0
        card.heads:SetShown(#rows > 0)
        card.heads:ClearAllPoints()
        card.heads:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -titleH - 1)
        card.heads:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -titleH - 1)
        card.heads:SetHeight(headH)
        local nSep = 0
        for i = 1, MAX_COLS do
            local h, col = card.headTexts[i], cols[i]
            if col and stack.colShown[i] and #rows > 0 then
                place(h, card.heads, i, i == 1, extra)
                -- (Under the group headings, on the strip's lower line.)
                local _, _, _, px = h:GetPoint(1)
                h:ClearAllPoints()
                h:SetPoint("BOTTOMLEFT", card.heads, "BOTTOMLEFT", px or 0, 0)
                h:SetHeight(HEAD_H + titleLinesH)
                h:SetText(stack.titles[i])
                h:Show()
                if col.sep then
                    nSep = nSep + 1
                    separator(card, nSep, columnX(i, extra) - SEP / 2 - 4)
                end
            else
                h:Hide()
            end
            card.headHelps[i]:SetShown(col ~= nil and stack.colShown[i] and #rows > 0
                and (col.help ~= nil or stack:Sortable(i)))
        end
        for n = nSep + 1, #card.seps do card.seps[n]:Hide() end
        -- The group headings: each centred over its columns, as wide as they are (they were made wide enough for it).
        for n, g in ipairs(groups) do
            local fs = card.groupTexts[n]
            if not fs then
                fs = card.heads:CreateFontString(nil, "OVERLAY", TITLE_FONT)
                fs:SetHeight(GROUP_H)
                fs:SetJustifyH("CENTER")
                fs:SetWordWrap(false)
                fs.measureFont = TITLE_FONT
                card.groupTexts[n] = fs
            end
            local first, last = g.cols[1], g.cols[#g.cols]
            local l, r = columnX(first, extra), columnX(last, extra) + stack.widths[last]
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", card.heads, "TOPLEFT", l, 0)
            fs:SetWidth(math.max(1, r - l))
            fs:SetText(g.text)
            fs:SetShown(#rows > 0)
        end
        for n = #groups + 1, #card.groupTexts do card.groupTexts[n]:Hide() end
        for r = 1, math.max(#rows, #card.rows) do
            local row, rowData = card.rows[r], rows[r]
            if rowData and not row then
                row = newRow(card, r)
                card.rows[r] = row
            end
            if row then
                row.data = rowData
                row:SetShown(rowData ~= nil)
                if rowData then
                    local top = -titleH - headH - 1 - (r - 1) * ROW_H
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", card, "TOPLEFT", 1, top)
                    row:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, top)
                    local icon = rowData.itemID and Widgets.IconOf(rowData.itemID)
                    if icon then row.icon:SetTexture(icon) row.icon:Show() else row.icon:Hide() end
                    row.nameArea:SetShown(rowData.itemID ~= nil and stack.colShown[1] == true)
                    for i = 1, MAX_COLS do
                        local fs = row.cells[i]
                        if cols[i] and stack.colShown[i] then
                            place(fs, row, i, nil, extra)
                            fs:SetText(ownColour(rowData.cells[i]))
                            fs.measureFont = CELL_FONT
                            fs:Show()
                        else
                            fs:Hide()
                        end
                    end
                end
            end
        end
        card:Show()
        return height
    end

    function stack:Refresh()
        local cols = self.columns
        if not cols or #cols == 0 then return end
        -- The order of the rows in each card (a click on a title), the arrow on its title.
        local st = self:SortState(false)
        local sortedBy = st and Widgets.SortColumn(cols, st)
        if sortedBy and not self:Sortable(sortedBy) then sortedBy = nil end
        self.sortedBy = sortedBy
        -- Every column is as wide as its widest text over all cards, and no wider, so the cards line up.
        -- Where the client cannot measure text, the widths given are used.
        local samples, all = {}, {}
        for i, col in ipairs(cols) do samples[i] = col.sample end
        local rowsOf = {}
        for n, data in ipairs(self.data) do
            local rows = data.rows or {}
            if sortedBy and #rows > 1 then rows = Widgets.SortRows(rows, sortedBy, st.desc) end
            rowsOf[n] = rows
            for _, row in ipairs(rows) do all[#all + 1] = row.cells end
        end
        self.widths, self.colShown = {}, {}
        local setId = rawget(self, "columnSet")
        for i, col in ipairs(cols) do self.colShown[i] = i == 1 or Widgets.ColumnShown(setId, Widgets.ColumnKey(col)) end
        -- (The titles by the one rule, Widgets.TitleLayout: wrapped to their values, SDD 159.)
        local need, _, titles, _, lines = Widgets.FitTitled(cols, #all, function(r) return all[r] end, samples, sortedBy,
            st and st.desc, self.colShown)
        self.titles, self.titleLines = titles, lines or 1
        for i, col in ipairs(cols) do self.widths[i] = need and need[i] or col[2] end
        -- A group heading is never wider than its group can hold: a group too narrow for its heading widens, the room
        -- shared by its columns (`groupWide`: their gaps may be wider than 16 px, the self-check allows it).
        self.groups, self.groupWide = groupsOf(), {}
        if need then
            for _, g in ipairs(self.groups) do
                local w = Widgets.TextWidth(g.text, TITLE_FONT)
                local span = 0
                for k, i in ipairs(g.cols) do
                    span = span + self.widths[i] + (k < #g.cols and gapAfter(i) or 0)
                end
                local short = w and math.ceil(w + Widgets.CELL_PAD - span) or 0
                if short > 0 then
                    local each = math.ceil(short / #g.cols)
                    for _, i in ipairs(g.cols) do
                        self.widths[i] = self.widths[i] + each
                        self.groupWide[i] = true
                    end
                end
            end
        end
        chooser:SetShown(setId ~= nil)
        local bw = barW()
        scroll:SetPoint("BOTTOMRIGHT", stack, "BOTTOMRIGHT", -bw, 0)
        local widthOf = rawget(self, "widthOf")
        local room = widthOf and (tonumber((widthOf())) or 0) - bw or tonumber((scroll:GetWidth())) or 0
        content:SetWidth(math.max(10, room))
        -- What one card's columns take (the icon, the gaps, the separators), and the widest indent.
        -- (The icon's 30 px, the columns their gaps apart, 8 px after the last one.)
        local used, indent, pairs_ = 30 + 8, 0, false
        for i = 1, #cols do
            if self.colShown[i] then used = used + self.widths[i] + gapAfter(i) + (cols[i].sep and SEP or 0) end
        end
        -- A card is at least as wide as its facts in a row (they are never cut): the first column takes the rest.
        local least = used
        for _, data in ipairs(self.data) do
            indent = math.max(indent, data.indent or 0)
            if data.pair then pairs_ = true end
            if need then least = math.max(least, factsNeed(data)) end
        end
        -- Two cards per row where both fit next to each other (UI.md Tables 17), else one. (1 px of slack: a window at
        -- the width two need may be a fraction short of it at the game's UI scale, and then showed one per row.)
        local perRow = (pairs_ and room - indent >= 2 * least + GAP - 1) and 2 or 1
        self.perRow = perRow
        local y, n, rowH, col = 0, 0, 0, 0
        local corner   -- the first row's last card: where a chooser in a card goes
        for k, data in ipairs(self.data) do
            n = n + 1
            local card = self.cards[n]
            if not card then
                card = newCard()
                self.cards[n] = card
            end
            local x = data.indent or 0
            local width = room - x
            if data.pair and perRow == 2 then
                width = math.floor((room - x - GAP) / 2)
                if col == 1 then x = x + width + GAP end
            elseif col > 0 then
                -- (A card that is not a pair after a half row: the row ends.)
                y, rowH, col = y + rowH + GAP, 0, 0
            end
            local h = drawCard(card, data, x, y, width, used, need ~= nil, rowsOf[k])
            if y == 0 then corner = card end
            if data.pair and perRow == 2 and col == 0 then
                col, rowH = 1, h
            else
                rowH = math.max(rowH, h)
                y, rowH, col = y + rowH + GAP, 0, 0
            end
        end
        if col > 0 then y = y + rowH + GAP end
        for k = n + 1, #self.cards do self.cards[k]:Hide() end
        -- A chooser in a card: in the title band of the first row's last card, top right; its "?" left of it.
        if rawget(self, "chooserAt") == "card" and corner then
            chooser:SetParent(corner)
            chooser:SetFrameLevel((tonumber((corner:GetFrameLevel())) or 0) + 5)
            chooser:ClearAllPoints()
            chooser:SetPoint("TOPRIGHT", corner, "TOPRIGHT", -5, -5)
            if corner.more:IsShown() then
                corner.more:ClearAllPoints()
                corner.more:SetPoint("TOPRIGHT", corner, "TOPRIGHT", -5 - CHOOSER_W, -4)
            end
        end
        -- The width the cards need (a window that fits its tables reads it): two per row where there are pairs, one.
        if need then
            self.leastWidth = math.ceil(least + indent + bw)
            self.fitWidth = math.ceil((pairs_ and (2 * least + GAP) or least) + indent + bw)
        end
        content:SetHeight(math.max(10, y))
        self.contentHeight = math.max(0, y - GAP)   -- what the cards need, for a window that fits them
        -- Scrolling goes in steps of one row.
        local max = math.max(0, math.ceil((y - GAP - (scroll:GetHeight() or 0)) / STEP))
        self.offset = math.max(0, math.min(self.offset, max))
        scroll:SetVerticalScroll(self.offset * STEP)
        bar:Update(self.offset, bw > 0 and max or 0)
    end

    stack:SetScript("OnSizeChanged", function() stack:Refresh() end)
    return stack
end
