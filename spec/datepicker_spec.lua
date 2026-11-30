-- The date picker of the time filters (SDD 154): All time first, the presets, then a calendar of the month whose
-- days show how many entries (sessions, scans) they have; a day with one entry is picked at once, one with more opens
-- its entries ("Whole day" first); "Range (from - to)": two clicks. Reports' Period, the Ledger History's Period and
-- the Charts' Time each filter as designed; old saved values keep working.
local wow = require("spec.wow")
local helper = require("spec.helper")

local H, DAY = 3600, 86400
local T = 1700000000   -- the stand-in's clock: 2023-11-14 22:13:20 UTC

describe("Days on the Times option's clock (pure)", function()
    local Util
    before_each(function() Util = helper.load().Util end)
    after_each(function() Util.ClockOffset = function() return nil end end)

    it("starts a day at its 00:00 and spans a day or a range to its last second", function()
        Util.ClockOffset = function() return H end   -- the realm on UTC+1
        local start = Util.DayStart("2023-11-14")
        assert.are.equal(Util.DaysFromCivil(2023, 11, 14) * DAY - H, start)
        assert.are.equal("2023-11-14 00:00", Util.FormatDateTime(start))
        assert.are.equal(Util.DayStart("2023-12-01"), Util.DayStart("2023-11-14", 1))   -- the next month's first
        assert.are.equal(Util.DayStart("2024-01-01"), Util.DayStart("2023-12-31", 1))
        local from, to, text = Util.DaySpan("day:2023-11-14")
        assert.are.same({ start, start + DAY - 1, "2023-11-14" }, { from, to, text })
        from, to, text = Util.DaySpan("range:2023-11-20:2023-11-14")   -- (either order)
        assert.are.same({ start, Util.DayStart("2023-11-20") + DAY - 1, "2023-11-14 to 2023-11-20" }, { from, to, text })
        assert.is_nil(Util.DaySpan("all"))
        assert.is_nil(Util.DaySpan("day:11-14"))
        assert.is_nil(Util.DayStart("2023-11"))
    end)

    it("in local time too", function()
        local start = Util.DayStart(Util.FormatDate(T))
        assert.are.equal(Util.FormatDate(T) .. " 00:00", Util.FormatDateTime(start))
        assert.are.equal(Util.FormatDate(T), Util.FormatDate(start + DAY - 1))
        assert.are_not.equal(Util.FormatDate(T), Util.FormatDate(start + DAY))
    end)
end)

describe("Material scans and a time's end in the history (pure)", function()
    local History
    before_each(function() History = helper.load().History end)

    it("joins the points of materials less than SCAN_GAP apart into one scan; points and times end at `till`", function()
        local s = {}
        History.Add(s, 1, 1000, 10)
        History.Add(s, 2, 1100, 20)
        History.Add(s, 3, 1250, 30)
        History.Add(s, 1, 5000, 11)
        History.Add(s, 2, 5030, 21)
        local scans = History.Scans(s, { 1, 2, 3 })
        assert.are.equal(2, #scans)
        assert.are.same({ 1000, 1250, 3 }, { scans[1].from, scans[1].to, scans[1].n })
        assert.are.same({ 5000, 5030, 2 }, { scans[2].from, scans[2].to, scans[2].n })
        assert.are.equal(1, #History.Scans(s, { 1, 2, 3 }, 4000, 6000))
        assert.are.equal(1, #History.Points(s, 1, 900, 1200))
        assert.are.same({ 1000, 1100 }, History.Times(s, { 1, 2, 3 }, nil, 1200))
    end)
end)

describe("The date picker (a widget)", function()
    local ns, win, value, d, today, entries
    local function key(y, m, dd) return string.format("%04d-%02d-%02d", y, m, dd) end
    local function cellOf(day)
        for _, c in ipairs(d.cells) do if c.day == day and c:IsShown() then return c end end
    end
    local function plain(t) return tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    local function open()
        if d.list:IsShown() then d.list:Hide() end
        d.scripts.OnClick(d)
        assert.is_true(d.list:IsShown())
    end

    before_each(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        win = CreateFrame("Frame", nil, UIParent)
        win:SetSize(600, 500)
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
        today = ns.Util.FormatDate(time())
        local y, m = today:match("^(%d+)%-(%d+)")
        y, m = tonumber(y), tonumber(m)
        -- The 3rd: three entries; the 5th: one; the 9th: none. Last month's 20th: two.
        local base3, base5 = ns.Util.DayStart(key(y, m, 3)), ns.Util.DayStart(key(y, m, 5))
        local py, pm = m == 1 and y - 1 or y, m == 1 and 12 or m - 1
        local base20 = ns.Util.DayStart(key(py, pm, 20))
        entries = {
            { key = "s:" .. (base20 + 9 * H), t = base20 + 9 * H, text = "09:00, 1 h 00 min", note = "+1g" },
            { key = "s:" .. (base20 + 20 * H), t = base20 + 20 * H, text = "20:00, 34 min", note = "-2g" },
            { key = "s:" .. (base3 + 9 * H), t = base3 + 9 * H, text = "09:00, 34 min", note = "+1g" },
            { key = "s:" .. (base3 + 18 * H), t = base3 + 18 * H, text = "18:00, 1 h 10 min", note = "+3g" },
            { key = "s:" .. (base3 + 22 * H), t = base3 + 22 * H, text = "22:00, 48 min", note = "-2g" },
            { key = "s:" .. (base5 + 12 * H), t = base5 + 12 * H, text = "12:00, 20 min", note = "+5g" },
        }
        value = "24h"
        d = ns.Widgets.DatePicker(win, 200, { title = "Period", tooltip = "The time.", noun = "sessions",
            presets = { { "session", "This session" }, { "24h", "Last 24 hours" }, { "7d", "Last 7 days" } },
            get = function() return value end, set = function(k) value = k end,
            entries = function(from, to)
                local out = {}
                for _, e in ipairs(entries) do if e.t >= from and e.t <= to then out[#out + 1] = e end end
                return out
            end,
            entryTime = function(k) return tonumber(tostring(k):match("^s:(%d+)$")) end,
            entryName = function(k)
                local t = tonumber(tostring(k):match("^s:(%d+)$"))
                return t and (ns.Util.FormatDateTime(t) .. ", 34 min") or nil
            end })
        d:SetPoint("TOPLEFT", win, "TOPLEFT", 20, -20)
        d:Update()
        _G.__y, _G.__m, _G.__py, _G.__pm = y, m, py, pm
    end)

    it("lists All time first, then the presets; a preset or All time is picked in one click", function()
        local labels = {}
        for _, c in ipairs(d.checks) do labels[#labels + 1] = plain(c.label.text) end
        assert.are.same({ "All time", "This session", "Last 24 hours", "Last 7 days" }, labels)
        assert.are.equal("Last 24 hours", plain(d.text))
        open()
        assert.is_true(d.checks[3]:GetChecked())
        d.checks[1]:Click()
        assert.are.equal("all", value)
        assert.is_false(d.list:IsShown())
        assert.are.equal("All time", plain(d.text))
        -- The calendar is under the presets.
        assert.is_true(d.checks[4]:GetBottom() > d.month:GetTop())
    end)

    it("opens on the month of today; the arrows move a month or a year, never past today's month", function()
        open()
        local y, m = _G.__y, _G.__m
        local names = { "January", "February", "March", "April", "May", "June", "July", "August", "September",
            "October", "November", "December" }
        assert.are.equal(names[m] .. " " .. y, d.month.text)
        assert.is_true(cellOf(today).today)
        assert.is_false(d.nav.nm:IsEnabled())
        assert.is_false(d.nav.ny:IsEnabled())
        assert.is_truthy(d.nav.nm.reason)
        -- Monday first: the 1st sits in the column of its weekday.
        local first
        for i, c in ipairs(d.cells) do if c:IsShown() and not first then first = i end end
        assert.are.equal((ns.Util.DaysFromCivil(y, m, 1) + 3) % 7 + 1, first)
        d.nav.pm:Click()
        assert.are.equal(names[_G.__pm] .. " " .. _G.__py, d.month.text)
        assert.is_true(d.nav.nm:IsEnabled())
        d.nav.py:Click()
        assert.are.equal(names[_G.__pm] .. " " .. (_G.__py - 1), d.month.text)
        d.nav.ny:Click()
        d.nav.ny:Click()   -- (no further than today's month)
        assert.are.equal(names[m] .. " " .. y, d.month.text)
    end)

    it("shows the number of entries of each day; a day with none cannot be picked and says why", function()
        open()
        local y, m = _G.__y, _G.__m
        assert.are.equal("3", cellOf(key(y, m, 3)).count.text)
        assert.are.equal("1", cellOf(key(y, m, 5)).count.text)
        local none = cellOf(key(y, m, 9))
        if none then
            assert.are.equal("", none.count.text)
            assert.is_false(none:IsEnabled())
            assert.is_truthy(none.reason)
            none:Click()
            assert.are.equal("24h", value)
            assert.is_true(d.list:IsShown())
        end
    end)

    it("picks a day with one entry at once, as the whole day", function()
        open()
        local day = key(_G.__y, _G.__m, 5)
        cellOf(day):Click()
        assert.are.equal("day:" .. day, value)
        assert.is_false(d.list:IsShown())
        assert.are.equal(day, plain(d.text))
        open()
        assert.is_true(cellOf(day).selected)
    end)

    it("opens the entries of a day with more at its right: Whole day first, then each entry", function()
        open()
        local day = key(_G.__y, _G.__m, 3)
        cellOf(day):Click()
        assert.is_true(d.list:IsShown())
        assert.is_true(d.sub:IsShown())
        local rows = {}
        for _, r in ipairs(d.subRows) do
            if r:IsShown() then rows[#rows + 1] = plain(r.label.text) .. " | " .. plain(r.note.text) end
        end
        assert.are.same({ "Whole day | 3 sessions", "09:00, 34 min | +1g", "18:00, 1 h 10 min | +3g",
            "22:00, 48 min | -2g" }, rows)
        assert.is_true(d.sub:GetLeft() >= d.list:GetRight())   -- at the right of the calendar
        -- A click on the entries does not close the list (they hang outside its edges); one outside does.
        rawset(d.sub, "mouseOver", true)
        d.list.scripts.OnEvent(d.list, "GLOBAL_MOUSE_DOWN")
        assert.is_true(d.list:IsShown())
        rawset(d.sub, "mouseOver", false)
        -- One entry: that session.
        d.subRows[3]:Click()
        assert.are.equal(entries[4].key, value)
        assert.are.equal(ns.Util.FormatDateTime(entries[4].t) .. ", 34 min", plain(d.text))
        -- Whole day.
        open()
        assert.is_true(cellOf(day).selected)
        cellOf(day):Click()
        assert.is_true(d.subRows[3]:GetChecked())
        d.subRows[1]:Click()
        assert.are.equal("day:" .. day, value)
        -- A second click on the day closes its entries.
        open()
        cellOf(day):Click()
        cellOf(day):Click()
        assert.is_false(d.sub:IsShown())
        d.list.scripts.OnEvent(d.list, "GLOBAL_MOUSE_DOWN")   -- a click outside
        assert.is_false(d.list:IsShown())
    end)

    it("picks a range in two clicks with Range ticked, any past day; the days inside are marked", function()
        open()
        local y, m = _G.__y, _G.__m
        d.rangeCheck:SetChecked(true)
        d.rangeCheck:Click()
        assert.is_true(d.state.range)
        assert.are.equal("Click the first day.", d.foot.text)
        local a, b = key(y, m, 9), key(y, m, 2)
        local ca = cellOf(a)
        if not ca then return end   -- (today before the 9th: no such past day)
        assert.is_true(ca:IsEnabled())   -- (no entry, still an end of a range)
        ca:Click()
        assert.are.equal("From " .. a .. ". Click the last day.", d.foot.text)
        assert.is_true(d.list:IsShown())
        cellOf(b):Click()                -- (earlier: the range turns round)
        assert.are.equal("range:" .. b .. ":" .. a, value)
        assert.are.equal(b .. " to " .. a, plain(d.text))
        open()
        assert.is_true(d.rangeCheck:GetChecked())
        assert.is_true(cellOf(key(y, m, 5)).inside)
        assert.is_true(cellOf(a).selected and cellOf(b).selected)
    end)

    it("stays on the screen: a field at the screen's bottom right opens its list up and leftwards", function()
        d:ClearAllPoints()
        d:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -5, 5)
        win:ClearAllPoints()
        win:SetAllPoints(UIParent)
        open()
        assert.is_true(d.list:GetLeft() >= -0.5 and d.list:GetRight() <= 1920.5)
        assert.is_true(d.list:GetBottom() >= -0.5 and d.list:GetTop() <= 1080.5)
        cellOf(key(_G.__y, _G.__m, 3)):Click()
        assert.is_true(d.sub:GetLeft() >= -0.5 and d.sub:GetRight() <= 1920.5)
        assert.is_true(d.sub:GetRight() <= d.list:GetLeft() + 0.5)   -- (no room at the right: at the left)
        assert.is_true(d.sub:GetBottom() >= -0.5)
    end)
end)

describe("The three time filters filter as designed", function()
    local env, ns, char
    local DUST = 11083
    before_each(function()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "PLAYER_ENTERING_WORLD", true, false)
        wow.tick(ns, 5)
        char = ns.Gold.Char(true)
    end)
    local function session(start, len)
        local s = { c = char, start = start, last = start + len, stop = start + len, sum = { trading = 0, total = 100 } }
        table.insert(ns.db.sessions.list, s)
        return s
    end
    local function sale(t, extra)
        local s = { id = DUST, count = 1, gross = 500, net = 475, cost = 100, untracked = 0, profit = 375, each = 500, t = t,
            unpaid = 0, paidAt = t + 60 }
        for k, v in pairs(extra or {}) do s[k] = v end
        return s
    end

    it("Reports: a day and a range of days from 00:00 to their end; a session by its day; an old saved one stays", function()
        local now = time()
        local yesterday = ns.Util.FormatDate(now - DAY)
        local y0 = ns.Util.DayStart(yesterday)
        local s1 = session(y0 + 2 * H, 1800)
        session(y0 + 5 * H, 600)
        ns.Reports.range = "day:" .. yesterday
        local from, name, to = ns.Reports.From()
        assert.are.same({ y0, yesterday, y0 + DAY - 1 }, { from, name, to })
        -- (The period is on the first heading's hover since SDD 152: Reports.SpanText.)
        local span = ns.Reports.SpanText(from, name, to)
        assert.is_truthy(span:find("(1 d 0 h)", 1, true), span)
        -- Today's: up to now.
        ns.Reports.range = "range:" .. yesterday .. ":" .. ns.Util.FormatDate(now)
        from, name, to = ns.Reports.From()
        assert.are.same({ y0, yesterday .. " to " .. ns.Util.FormatDate(now) }, { from, name })
        assert.is_nil(to)
        -- The sessions of yesterday on the calendar, oldest first, each with its total.
        local e = ns.Reports.SessionEntries(y0, y0 + DAY - 1)
        assert.are.same({ "s:" .. s1.start, 2 }, { e[1].key, #e })
        assert.is_truthy(e[1].text:find(ns.Clock(s1.start) .. ", 30 min", 1, true))
        -- An old saved past session (the list's rows before 0.4.24): its key is the calendar's session.
        ns.db.windows.reports = { range = "s:" .. s1.start }
        ns.Reports.Show()
        assert.are.equal("s:" .. s1.start, ns.Reports.range)
        assert.are.equal("Session " .. ns.Reports.SessionName(s1), select(2, ns.Reports.From()))
    end)

    it("Ledger History: a day, a session, a range; the old presets stay, an unknown value is All time", function()
        local now = time()
        local yesterday = ns.Util.FormatDate(now - DAY)
        local y0 = ns.Util.DayStart(yesterday)
        local s1 = session(y0 + 2 * H, 1800)
        ns.db.ledger.sales = { sale(y0 - 3 * DAY), sale(y0 + 2 * H + 60), sale(y0 + 2 * H + 120, { lost = "expired",
            count = 0, qty = 1, profit = -5 }), sale(y0 + 10 * H), sale(now - 60) }
        local x = ns.LedgerWindow.HistoryFilter()
        local function n(period)
            x.period = period
            local c = 0
            for _, s in ipairs(ns.db.ledger.sales) do
                local from, to = ns.LedgerWindow.HistorySpan(ns.LedgerWindow.HistoryFilter().period, now)
                if (not from or s.t >= from) and (not to or s.t <= to) then c = c + 1 end
            end
            return c
        end
        assert.are.equal(3, n("day:" .. yesterday))
        assert.are.equal(2, n("s:" .. s1.start))
        assert.are.equal(4, n("range:" .. yesterday .. ":" .. ns.Util.FormatDate(now)))
        assert.are.equal(1, n("day"))                        -- (Last 24 hours, saved before 0.4.24)
        assert.are.equal(5, n("all"))
        x.period = "s:12345"                                 -- a session no longer kept
        assert.are.equal("all", ns.LedgerWindow.HistoryFilter().period)
        -- The rows follow: yesterday's three entries.
        x.period = "day:" .. yesterday
        local rows = ns.LedgerWindow.SoldRows(true)
        assert.is_truthy(rows[1].cells[1]:find("2 sales", 1, true), rows[1].cells[1])
        -- The calendar's session says what it holds.
        local e = ns.LedgerWindow.SessionEntries(y0, y0 + DAY - 1)
        assert.are.same({ "s:" .. s1.start, "1 sold, 1 expired" }, { e[1].key, (e[1].note:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) })
    end)

    it("Charts: a day or a scan is only that time; a preset from then to now; an old saved value stays", function()
        local now = time()
        local yesterday = ns.Util.FormatDate(now - DAY)
        local y0 = ns.Util.DayStart(yesterday)
        ns.db.history[DUST] = {}
        for _, t in ipairs({ y0 - DAY, y0 + 3 * H, y0 + 3 * H + 100, y0 + 9 * H, now - 60 }) do
            ns.History.Add(ns.db.history, DUST, t, 100 + (t % 7))
        end
        ns.db.ledger.sales = { sale(y0 - DAY), sale(y0 + 4 * H), sale(now - 30) }
        local M = ns.Market
        M.range = "day:" .. yesterday
        assert.are.same({ y0, y0 + DAY - 1 }, { M.Span() })
        local data = M.VIEWS.material.Chart(DUST)
        assert.are.equal(3, #data.lines[2].points)
        assert.are.equal(y0 + DAY - 1, data.to)
        assert.are.equal(1, #M.VIEWS.profit.Rows())
        -- The scans of yesterday: two (03:00 with 03:01, and 09:00); one picked is only its time.
        local e = M.ScanEntries(y0, y0 + DAY - 1)
        assert.are.equal(2, #e)
        assert.are.equal("scan:" .. (y0 + 3 * H) .. ":" .. (y0 + 3 * H + 100), e[1].key)
        M.range = e[1].key
        assert.are.equal(2, #M.VIEWS.material.Chart(DUST).lines[2].points)
        -- A preset: from then to now.
        M.range = "7d"
        local from, to = M.Span()
        assert.are.same({ now - 7 * DAY }, { from })
        assert.is_nil(to)
        assert.are.equal(5, #M.VIEWS.material.Chart(DUST).lines[2].points)
        -- Saved values: "all" (All time, first now), a day, a scan.
        for _, v in ipairs({ "all", "day:" .. yesterday, e[2].key }) do
            assert.is_true(v == "all" or ns.Util.DaySpan(v) ~= nil or v:match("^scan:") ~= nil)
        end
    end)
end)

describe("The time filters in the windows", function()
    local env, ns
    before_each(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "PLAYER_ENTERING_WORLD", true, false)
        wow.tick(ns, 5)
    end)
    local function pickers()
        local out = {}
        for _, f in ipairs(env.frames) do
            if rawget(f, "uiPicker") and f:IsVisible() then out[#out + 1] = f end
        end
        return out
    end

    it("Reports, Ledger History and Charts: All time first, labelled, every text in full, the list on the screen", function()
        ns.db.windows.market = { range = "all" }
        ns.Reports.Show()
        ns.LedgerWindow.ShowView("sales")
        ns.db.windows.ledger.salesTab = "history"
        ns.LedgerWindow.Refresh()
        ns.Market.Toggle()
        local seen = {}
        for _, p in ipairs(pickers()) do
            seen[tostring(p.title)] = (seen[tostring(p.title)] or 0) + 1
            assert.are.equal("All time", tostring(p.checks[1].label.text))
            p.scripts.OnClick(p)
            assert.is_true(p.list:IsShown())
            assert.is_true(p.list:GetLeft() >= -0.5 and p.list:GetRight() <= 1920.5, tostring(p.title))
            assert.is_true(p.list:GetBottom() >= -0.5 and p.list:GetTop() <= 1080.5, tostring(p.title))
            -- The longest texts it shows fit the field: a session, a range (the game's dropdown font, 12 pt).
            for _, t in ipairs({ "2026-11-26 10:49 PM, 12 h 10 min", "2026-11-18 to 2026-11-26", "2026-11-26 10:52 PM" }) do
                assert.is_true(wow.textWidth(t, 12) + 32 <= p.maxWidth, t .. " in " .. p.maxWidth)
            end
            p.list:Hide()
        end
        assert.are.same({ Period = 2, Time = 1 }, seen)
        assert.are.equal("all", ns.Market.range)   -- (an old saved "All": All time)
        for _, p in ipairs(pickers()) do
            if p.title == "Time" then assert.are.equal("All time", tostring(p.text)) end
        end
    end)
    it("This session in every picker, since the game client started (GetSessionTime), in every span", function()
        ns.db.windows.market = { range = "all" }
        ns.Reports.Show()
        ns.LedgerWindow.ShowView("sales")
        ns.db.windows.ledger.salesTab = "history"
        ns.LedgerWindow.Refresh()
        ns.Market.Toggle()
        local launched = env.launch
        assert.are.equal(launched, ns.SessionStart())
        local n = 0
        for _, p in ipairs(pickers()) do
            n = n + 1
            assert.are.equal("This session", tostring(p.checks[2].label.text), tostring(p.title))
            for i = 3, #p.checks do assert.are_not.equal("This session", tostring(p.checks[i].label.text)) end
        end
        assert.are.equal(3, n)
        -- The Competition subtab's Period too.
        ns.db.windows.ledger.salesTab = "competition"
        ns.LedgerWindow.Refresh()
        assert.are.equal("This session", tostring(ns.LedgerWindow.bars.compPeriod.checks[2].label.text))
        -- Each window's span of "session": from the client's start to now.
        assert.are.same({ launched }, { ns.LedgerWindow.HistorySpan("session") })
        ns.Market.range = "session"
        assert.are.same({ launched }, { ns.Market.Span() })
        ns.Reports.range = "session"
        assert.are.same({ launched, "This session" }, { ns.Reports.From() })
        ns.LedgerWindow.SetCompetitionPeriod("session")
        assert.are.equal("session", ns.LedgerWindow.CompetitionPeriod())
        ns.LedgerWindow.SetCompetitionPeriod("all")
        -- A client without GetSessionTime: the login session's start.
        local orig = _G.GetSessionTime
        _G.GetSessionTime = nil
        local s = ns.Gold.Session()
        assert.are.equal(s and s.start or time(), ns.SessionStart())
        _G.GetSessionTime = orig
    end)
end)
