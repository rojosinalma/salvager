-- Salvager: the date picker of the time filters (SDD 154, UI.md Controls 17): Reports' Period, the Ledger History's
-- Period, the Charts' Time. A one-choice dropdown (Widgets.Dropdown with `single`) whose list has All time first,
-- then This session (since the game client started), then the presets, then a calendar of one month: a day with
-- entries (sessions, scans) shows their number in gold; a click picks the day (one entry) or opens its entries at
-- the right of the calendar ("Whole day" first). With "Range (from - to)" ticked, the first click is From and the
-- second To. Days on the Times option's clock.
local _, ns = ...
local W, Util = ns.Widgets, ns.Util

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
    "November", "December" }
local WEEKDAYS = { "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" }   -- (the week starts on Monday: the user, 2026-11-29)
local CELL_W, CELL_H, CELL_GAP = 36, 28, 2
local PAD, STEP, ROW_H, SEP = 6, 22, 20, 9
local GRID_W = 7 * CELL_W
local LIST_W = GRID_W + 2 * PAD
local HEAD_H, WEEK_H, FOOT_H, CHECK_H = 24, 16, 30, 24
local SUB_GAP, SUB_HEAD = 4, 18
local FIRST_YEAR = 2004   -- the calendar goes back no further (the game's first year)
local DIM = { 0.35, 0.35, 0.35 }
W.DATE_PICKER_W = LIST_W   -- (the specs read it)

--- The text a filter shows for `key`: All time, a preset's name, a day ("2026-11-26"), a range ("2026-11-18 to
--- 2026-11-26"), or an entry's name (`entryName(key)`); nil for a key it does not know.
function W.PeriodText(key, options, entryName)
    for _, o in ipairs(options) do if o[1] == key then return o[2] end end
    local _, _, text = Util.DaySpan(key)
    if text then return text end
    return entryName and entryName(key) or nil
end

local function dayOf(y, m, d) return string.format("%04d-%02d-%02d", y, m, d) end
local function monthDays(y, m)
    local ny, nm = m == 12 and y + 1 or y, m == 12 and 1 or m + 1
    return Util.DaysFromCivil(ny, nm, 1) - Util.DaysFromCivil(y, m, 1)
end

-- A thin line across a list.
local function sep(parent, x, y, w)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(0.33, 0.33, 0.33, 1)
    t:SetHeight(1)
    t:SetWidth(w)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return t
end

-- Four 1 px edges, to color later (hidden with alpha 0).
local function box(f)
    local out = {}
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetPoint(e[1], f, e[1], 0, 0)
        t:SetPoint(e[2], f, e[2], 0, 0)
        if e[3] then t:SetHeight(1) else t:SetWidth(1) end
        out[#out + 1] = t
    end
    function out.Color(_, r, g, b, a) for _, t in ipairs(out) do t:SetColorTexture(r, g, b, a) end end
    return out
end

-- A solid fill under a list, so nothing behind it shows through (the calendar is large; a client or a sim without
-- the backdrop's art still draws it).
local function fill(f)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    bg:SetColorTexture(0, 0, 0, 0.92)
end

-- The list's look (the game's tooltip: near-black, grey border), as Widgets.Dropdown's.
local function backdrop(f)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropColor(0, 0, 0, 0.92)
        f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    end
    fill(f)
end

--- A date picker. o = {
---   title, tooltip            the field's help on hover (as Widgets.Dropdown)
---   presets = { {key, name}, ... }, columns (the presets in that many columns, default 1), allLabel ("All time")
---   get() -> key, set(key)   the value: "all", a preset's key, "day:YYYY-MM-DD", "range:YYYY-MM-DD:YYYY-MM-DD", or
---                             an entry's key
---   entries(from, to) -> { { key, t, text, note }, ... }   the entries that start in that time, oldest first
---   entryName(key) -> text, entryTime(key) -> t   an entry's field text and its start (nil: not an entry)
---   noun                      what an entry is ("sessions", "scans")
--- }
--- Returns the dropdown (d:Update(), d:Close(), d.list, d.checks: All time and the presets); d.cells (the days),
--- d.nav (py, pm, nm, ny), d.rangeCheck, d.sub (the entries of a day) and d.subRows, d.state, d:ShowMonth(y, m).
function W.DatePicker(parent, width, o)
    local options = { { "all", o.allLabel or "All time" } }
    -- This session (since the game client started, ns.SessionStart) in every picker, the first preset (the user,
    -- 2026-11-30); the caller's span reads the key "session".
    local hasSession = false
    for _, p in ipairs(o.presets) do if p[1] == "session" then hasSession = true end end
    if not hasSession then
        local presets = { { "session", "This session" } }
        for _, p in ipairs(o.presets) do presets[#presets + 1] = p end
        o.presets = presets
    end
    for _, p in ipairs(o.presets) do options[#options + 1] = { p[1], p[2] } end
    local b
    local function textOf(key) return W.PeriodText(key, options, o.entryName) or options[1][2] end
    b = W.Dropdown(parent, width, options, function(k) return k == o.get() end, function(k) o.set(k) end,
        o.tooltip, o.title, function() return textOf(o.get()) end, true)
    b.uiPicker = true
    local list = b.list
    fill(list)
    local st = { range = false, byDay = {} }
    b.state = st
    local function pick(key)
        o.set(key)
        list:Hide()
        b:Update()
    end

    -- All time across the top, the presets under it (in columns, filled top to bottom).
    local cols = math.max(1, o.columns or 1)
    local colW = math.floor(GRID_W / cols)
    local rows = math.ceil(#o.presets / cols)
    local function placeRow(r, x, y, w)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", list, "TOPLEFT", x, y)
        r:SetWidth(w)
        r.label:SetWidth(w - 18)
    end
    placeRow(b.checks[1], PAD, -PAD, GRID_W)
    for i = 1, #o.presets do
        local col, row = math.floor((i - 1) / rows), (i - 1) % rows
        placeRow(b.checks[i + 1], PAD + col * colW, -PAD - (1 + row) * STEP, colW - (cols > 1 and 2 or 0))
    end
    local y = -PAD - (1 + rows) * STEP - 2
    sep(list, PAD, y, GRID_W)
    y = y - (SEP - 2)

    -- The month: its name between the arrows (year and month before at the left, after at the right).
    local month = list:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    month:SetPoint("TOP", list, "TOPLEFT", LIST_W / 2, y - 4)
    b.month = month
    local navs = {}
    local function nav(key, text, tip, x, step)
        local n = CreateFrame("Button", nil, list)
        n.uiKind = "nav"
        n:SetSize(22, ROW_H)
        n:SetPoint("TOPLEFT", list, "TOPLEFT", x, y)
        local bg = n:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.12, 0.12, 0.12, 0.95)
        box(n):Color(0.42, 0.42, 0.42, 1)
        local hl = n:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.10)
        n:SetNormalFontObject("GameFontNormalSmall")
        n:SetHighlightFontObject("GameFontHighlightSmall")
        n:SetDisabledFontObject("GameFontDisableSmall")
        n:SetText(text)
        n.tip = tip
        n:SetMotionScriptsWhileDisabled(true)
        n:SetScript("OnClick", function() b:ShowMonth(st.y, st.m + step) end)
        n:SetScript("OnEnter", function(self)
            W.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip, 1, 1, 1)
            if self.reason and not self:IsEnabled() then GameTooltip:AddLine(self.reason, 1, 0.3, 0.3, true) end
            GameTooltip:Show()
        end)
        n:SetScript("OnLeave", function() GameTooltip:Hide() end)
        navs[key] = n
        return n
    end
    nav("py", "<<", "Year before", PAD, -12)
    nav("pm", "<", "Month before", PAD + 26, -1)
    nav("nm", ">", "Next month", PAD + GRID_W - 48, 1)
    nav("ny", ">>", "Next year", PAD + GRID_W - 22, 12)
    b.nav = navs
    y = y - HEAD_H
    for i, name in ipairs(WEEKDAYS) do
        local t = list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetPoint("TOP", list, "TOPLEFT", PAD + (i - 0.5) * CELL_W, y)
        t:SetText(name)
    end
    y = y - WEEK_H

    -- The days: 6 weeks of 7, the days of other months hidden.
    local cells = {}
    b.cells = cells
    local dayClick
    for i = 1, 42 do
        local c = CreateFrame("Button", nil, list)
        c.uiKind = "day"
        c:SetSize(CELL_W - CELL_GAP, CELL_H)
        c:SetPoint("TOPLEFT", list, "TOPLEFT", PAD + ((i - 1) % 7) * CELL_W + CELL_GAP / 2,
            y - math.floor((i - 1) / 7) * (CELL_H + CELL_GAP))
        c.bg = c:CreateTexture(nil, "BACKGROUND")
        c.bg:SetAllPoints()
        local hl = c:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.14)
        c.edge = box(c)
        c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        c.label:SetPoint("TOP", c, "TOP", 0, -4)
        c.count = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        c.count:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -2, 2)
        c:SetMotionScriptsWhileDisabled(true)
        c:SetScript("OnClick", function(self) dayClick(self.day) end)
        c:SetScript("OnEnter", function(self)
            W.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.day or "", 1, 1, 1)
            if self.tip then GameTooltip:AddLine(self.tip, 1, 0.82, 0, true) end
            if self.reason and not self:IsEnabled() then GameTooltip:AddLine(self.reason, 1, 0.3, 0.3, true) end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cells[i] = c
    end
    y = y - 6 * (CELL_H + CELL_GAP) - 2
    local foot = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    foot:SetPoint("TOPLEFT", list, "TOPLEFT", PAD + 2, y)
    foot:SetWidth(GRID_W - 4)
    foot:SetJustifyH("LEFT")
    b.foot = foot
    y = y - FOOT_H
    sep(list, PAD, y, GRID_W)
    y = y - 4
    local render, showSub
    local range = W.Check(list, "Range (from - to)", "Tick it, then click the first day and the last day: the "
        .. "time from the start of the first to the end of the last.", function(on)
        st.range, st.from, st.day = on, nil, nil
        render()
        showSub()
    end)
    range:SetPoint("TOPLEFT", list, "TOPLEFT", PAD, y)
    b.rangeCheck = range
    y = y - CHECK_H
    local listH = -y + PAD

    -- The entries of the day clicked, at the right of the calendar ("Whole day" first).
    local sub = CreateFrame("Frame", nil, list, BackdropTemplateMixin and "BackdropTemplate" or nil)
    sub:SetFrameStrata("DIALOG")
    sub:SetFrameLevel((list:GetFrameLevel() or 1) + 10)
    backdrop(sub)
    sub:EnableMouse(true)
    sub:Hide()
    local subHead = sub:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    subHead:SetPoint("TOPLEFT", sub, "TOPLEFT", PAD + 4, -PAD - 3)
    local subSep = sep(sub, PAD, 0, 10)
    local more = sub:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    local subRows = {}
    b.sub, b.subRows = sub, subRows
    local function subRow(i)
        local r = subRows[i]
        if r then return r end
        r = CreateFrame("Button", nil, sub)
        r.uiKind = "option"
        r:SetHeight(ROW_H)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.10)
        r.tint = r:CreateTexture(nil, "BACKGROUND")
        r.tint:SetAllPoints()
        r.tint:SetColorTexture(1, 0.82, 0, 0.16)
        r.mark = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        r.mark:SetPoint("LEFT", r, "LEFT", 4, 0)
        r.mark:SetText("|cffffd100>|r")
        r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.label:SetPoint("LEFT", r, "LEFT", 16, 0)
        r.label:SetJustifyH("LEFT")
        r.label:SetWordWrap(false)
        r.note = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.note:SetPoint("RIGHT", r, "RIGHT", -4, 0)
        r.note:SetJustifyH("RIGHT")
        r.note:SetWordWrap(false)
        function r.SetChecked(_, on)
            r.selected = on and true or false
            r.tint:SetShown(r.selected)
            r.mark:SetShown(r.selected)
        end
        function r.GetChecked() return r.selected end
        r:SetScript("OnClick", function(self) pick(self.key) end)
        subRows[i] = r
        return r
    end

    -- The screen in this field's units (a window may have a scale of its own).
    local function screen()
        local k = (UIParent:GetEffectiveScale() or 1) / (b:GetEffectiveScale() or 1)
        return (tonumber(UIParent:GetWidth()) or 0) * k, (tonumber(UIParent:GetHeight()) or 0) * k
    end

    function showSub()
        local day = st.day
        local entries = day and st.byDay[day]
        if not entries then sub:Hide() return end
        local sw, sh = screen()
        local cur = o.get()
        local items = { { key = "day:" .. day, text = "Whole day", note = "|cff808080" .. #entries .. " " .. o.noun .. "|r" } }
        -- Each column as tall as the screen allows; as many columns as it has room for, the newest shown.
        local perCol = math.max(4, math.floor(((sh > 0 and sh or 768) - 2 * PAD - SUB_HEAD - STEP - SEP - 20) / STEP))
        local textW, noteW = 0, 0
        for _, e in ipairs(entries) do
            textW = math.max(textW, W.TextWidth(e.text, "GameFontHighlightSmall") or 0)
            noteW = math.max(noteW, W.TextWidth(e.note or "", "GameFontHighlightSmall") or 0)
        end
        textW = math.max(textW, W.TextWidth("Whole day", "GameFontHighlightSmall") or 0)
        noteW = math.max(noteW, W.TextWidth(items[1].note, "GameFontHighlightSmall") or 0)
        local rowW = math.ceil(16 + textW + 16 + noteW + 4)
        local room = sw > 0 and math.max(1, math.floor((sw - LIST_W - SUB_GAP - 2 * PAD) / (rowW + 2))) or 4
        local colsN = math.min(room, math.ceil(#entries / perCol))
        local shown = math.min(#entries, colsN * perCol)
        local first = #entries - shown + 1
        if first > 1 then first = first + 1 end   -- (the last place says how many are left out)
        for i = first, #entries do items[#items + 1] = entries[i] end
        subHead:SetText(day)
        local top = -PAD - SUB_HEAD
        local whole = subRow(1)
        whole:ClearAllPoints()
        whole:SetPoint("TOPLEFT", sub, "TOPLEFT", PAD, top)
        whole:SetWidth(rowW)
        subSep:ClearAllPoints()
        subSep:SetPoint("TOPLEFT", sub, "TOPLEFT", PAD, top - STEP - 2)
        top = top - STEP - SEP + 2
        local used = 0
        for i, it in ipairs(items) do
            local r = subRow(i)
            if i > 1 then
                local k = i - 2
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", sub, "TOPLEFT", PAD + math.floor(k / perCol) * (rowW + 2), top - (k % perCol) * STEP)
                r:SetWidth(rowW)
                used = math.max(used, k % perCol + 1)
            end
            r.key = it.key
            r.label:SetText(it.text)
            r.note:SetText(it.note or "")
            r:SetChecked(it.key == cur)
            r:Show()
        end
        for i = #items + 1, #subRows do subRows[i]:Hide() end
        more:ClearAllPoints()
        if first > 1 then
            more:SetPoint("TOPLEFT", sub, "TOPLEFT", PAD + 16, top - used * STEP - 3)
            more:SetText((first - 1) .. " earlier: Whole day takes them in.")
            more:Show()
            used = used + 1
        else
            more:Hide()
        end
        local w = 2 * PAD + colsN * (rowW + 2) - 2
        local h = 2 * PAD + SUB_HEAD + STEP + SEP - 2 + used * STEP
        sub:SetSize(w, h)
        subSep:SetWidth(w - 2 * PAD)
        -- At the right of the calendar, or at its left where the screen has no room; never under the screen's edge.
        sub:ClearAllPoints()
        local lr, lt = list:GetRight(), list:GetTop()
        local left = lr and sw > 0 and lr + SUB_GAP + w > sw
        local dy = (lt and lt - h < 0) and (h - lt) or 0
        if left then sub:SetPoint("TOPRIGHT", list, "TOPLEFT", -SUB_GAP, dy)
        else sub:SetPoint("TOPLEFT", list, "TOPRIGHT", SUB_GAP, dy) end
        sub:Show()
    end

    -- The days a value covers (a day, a range, an entry's day), for the marks.
    local function marks(key)
        local a, z = tostring(key):match("^range:([%d%-]+):([%d%-]+)$")
        if a then return a, z end
        a = tostring(key):match("^day:([%d%-]+)$")
        if a then return a, a end
        local t = o.entryTime and o.entryTime(key)
        if t then local d = Util.FormatDate(t) return d, d end
        return nil
    end

    function render()
        local y0, m0 = st.y, st.m
        local first = Util.DayStart(dayOf(y0, m0, 1))
        local after = Util.DayStart(dayOf(y0, m0, 1), 1)
        st.byDay = {}
        for _, e in ipairs(o.entries(first, after - 1) or {}) do
            local d = Util.FormatDate(e.t)
            st.byDay[d] = st.byDay[d] or {}
            table.insert(st.byDay[d], e)
        end
        local lead = (Util.DaysFromCivil(y0, m0, 1) + 3) % 7   -- (1970-01-01 was a Thursday)
        local n = monthDays(y0, m0)
        local today = Util.FormatDate(time())
        local a, z = marks(o.get())
        for i, c in ipairs(cells) do
            local d = i - lead
            if d < 1 or d > n then
                c.day = nil
                c:Hide()
            else
                local day = dayOf(y0, m0, d)
                local list_ = st.byDay[day]
                c.day = day
                c.label:SetText(tostring(d))
                c.count:SetText(list_ and tostring(#list_) or "")
                local can = list_ ~= nil or (st.range and day <= today)
                c:SetEnabled(can)
                c.tip = list_ and (#list_ .. " " .. o.noun .. (st.range and "" or (#list_ == 1
                    and ". Click: the whole day." or ". Click: the whole day or one of them."))) or nil
                c.reason = (not can) and (day > today and "A day still to come." or ("No " .. o.noun .. " on this day."))
                    or nil
                if can then c.label:SetTextColor(1, 1, 1) else c.label:SetTextColor(DIM[1], DIM[2], DIM[3]) end
                local sel = (a and (day == a or day == z)) or day == st.from
                local inside = a and day > a and day < z
                if sel then c.bg:SetColorTexture(1, 0.82, 0, 0.22)
                elseif inside then c.bg:SetColorTexture(1, 0.82, 0, 0.10)
                elseif list_ then c.bg:SetColorTexture(1, 1, 1, 0.05)
                else c.bg:SetColorTexture(0, 0, 0, 0) end
                if day == st.day then c.edge:Color(1, 1, 1, 1)
                elseif sel then c.edge:Color(1, 0.82, 0, 1)
                elseif day == today then c.edge:Color(0.55, 0.55, 0.55, 1)
                else c.edge:Color(0, 0, 0, 0) end
                c.selected, c.today, c.inside = sel and true or nil, day == today or nil, inside or nil
                c:Show()
            end
        end
        month:SetText(MONTHS[m0] .. " " .. y0)
        local ty, tm = today:match("^(%d+)%-(%d+)")
        local nowM = tonumber(ty) * 12 + tonumber(tm)
        local atM = y0 * 12 + m0
        local function onOff(key, on, reason)
            navs[key]:SetEnabled(on)
            navs[key].reason = (not on) and reason or nil
        end
        onOff("nm", atM < nowM, "This is the month of today.")
        onOff("ny", atM < nowM, "This is the month of today.")
        onOff("pm", y0 * 12 + m0 - 1 >= FIRST_YEAR * 12 + 1, "The calendar starts in " .. FIRST_YEAR .. ".")
        onOff("py", y0 > FIRST_YEAR, "The calendar starts in " .. FIRST_YEAR .. ".")
        range:SetChecked(st.range)
        if st.range then
            foot:SetText(st.from and ("From " .. st.from .. ". Click the last day.") or "Click the first day.")
        else
            foot:SetText("A number: the " .. o.noun .. " that day (days in " .. ns.TimesName() .. ").")
        end
    end

    --- Shows month `m` of year `y` (a month past 12 or under 1 rolls over), never past the month of today.
    function b.ShowMonth(_, y0, m0)
        local idx = y0 * 12 + (m0 - 1)
        local ty, tm = Util.FormatDate(time()):match("^(%d+)%-(%d+)")
        idx = math.max(FIRST_YEAR * 12, math.min(idx, tonumber(ty) * 12 + tonumber(tm) - 1))
        st.y, st.m, st.day = math.floor(idx / 12), idx % 12 + 1, nil
        render()
        showSub()
    end

    function dayClick(day)
        if not day then return end
        if st.range then
            if not st.from then
                st.from = day
                render()
                return
            end
            local a, z = st.from, day
            if z < a then a, z = z, a end
            st.from = nil
            pick(a == z and ("day:" .. a) or ("range:" .. a .. ":" .. z))
            return
        end
        local entries = st.byDay[day]
        if not entries then return end
        if #entries == 1 then pick("day:" .. day) return end   -- (one entry: the whole day at once, the user)
        st.day = st.day ~= day and day or nil
        render()
        showSub()
    end

    list:SetSize(LIST_W, listH)
    -- Open: on the month of the value (today's for a preset), placed as the dropdown's list and kept on the screen.
    list:HookScript("OnShow", function()
        local cur = o.get()
        local a = marks(cur)
        local yy, mm = (a or Util.FormatDate(time())):match("^(%d+)%-(%d+)")
        st.range = tostring(cur):match("^range:") ~= nil
        st.from = nil
        b:ShowMonth(tonumber(yy), tonumber(mm))
        local l, r, btm, top = b:GetLeft(), b:GetRight(), b:GetBottom(), b:GetTop()
        if not (l and r and btm and top) then return end
        local sw, sh = screen()
        local win = b
        while true do
            local p = win:GetParent()
            if type(p) ~= "table" or p == UIParent or not p.GetParent then break end
            win = p
        end
        local wl, wr = win:GetLeft() or 0, win:GetRight() or sw
        local x = l
        if l + LIST_W > wr + 0.5 then x = math.max(wl, r - LIST_W) end
        if sw > 0 then x = math.max(0, math.min(x, sw - LIST_W)) end
        local t = btm - 2
        if t - listH < 0 then
            t = (top + 2 + listH <= sh) and (top + 2 + listH) or listH
        end
        if sh > 0 then t = math.min(t, sh) end
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", x - l, t - btm)
    end)
    list:HookScript("OnHide", function()
        st.day, st.from = nil, nil
        sub:Hide()
    end)
    -- A click outside the list and the day's entries closes it (the entries hang outside the list's own edges).
    if list:GetScript("OnEvent") then
        list:SetScript("OnEvent", function(self)
            if not self:IsMouseOver() and not b:IsMouseOver() and not (sub:IsShown() and sub:IsMouseOver()) then
                self:Hide()
            end
        end)
    end
    -- (The choices are fixed: All time and the presets. The days come from `entries` each time the list opens.)
    function b.SetOptions() end
    return b
end
