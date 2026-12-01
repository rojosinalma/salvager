-- Salvager: the options, in seven tabs (SDD 133, 143): Scanning, Buying, Disenchant, Windows, Macros, Integrations,
-- Data. Each setting is one row:
-- its name at the left (one column of names per tab), its control (one column of controls), and a grey line under it
-- that says what it does; the help on hover says the rest. The same tabs are shown in two places:
--   a window of its own (the Options button, the minimap button's right-click, /salv config), which
--   opens without closing anything, as wide and as tall as the tab on show; and
--   the game's AddOns settings (Esc > Options > AddOns > Salvager). The game closes other windows
--   when its settings open, so the addon's own buttons do not go there.
local _, ns = ...

local W = ns.Widgets

local Options = {}
ns.Options = Options

local gamePanel, ownWindow, category

local LABEL_FONT, HINT_FONT = "GameFontHighlightSmall", "GameFontDisableSmall"
local INSET = 12          -- the tab's page from the window's edges
local ROW_X = 12          -- a row's name from the page's left edge (a heading is at 4)
local COLUMN_GAP = 16     -- between the column of names and the column of controls
local ROW_H, HINT_H, ROW_GAP, HEAD_H = 24, 13, 8, 22
local SLIDER_W = 180
local TIP_W, SET_PLACE_W = 150, 80   -- the "Tooltips show" dropdown, its "Set place" button (Windows tab)
local BIG = 20 * 1024 * 1024   -- saved data over this: the game loads it at every login (a grey warning)

local function tw(text, font)
    return W.TextWidth(text, font) or W.EstimateWidth(text)
end

local function changed(what, value)
    ns.Log("INFO", "options", string.format("option %s = %s", what, tostring(value)),
        { option = what, value = type(value) == "table" and nil or value })
    ns.Fire("SALVAGER_SETTINGS")
end

--- A count as the addon writes counts everywhere (the Log window's "4999 of 5000 lines"): digits only, no grouping.
local function count(n) return string.format("%d", math.floor(n)) end

-- The steps of the sliders (SDD 133). A 0 at the end is "Unlimited" (or "Never"), a 0 first "Off".
local function steps(lo, hi, by, out)
    out = out or {}
    for v = lo, hi, by do out[#out + 1] = v end
    return out
end
Options.LOG_STEPS = { 500, 1000, 2000, 3000, 5000, 7500, 10000, 15000, 20000, 0 }
Options.DAY_STEPS = { 7, 14, 30, 60, 90, 180, 365, 0 }
local RESCAN_STEPS = steps(5, 120, 5)
RESCAN_STEPS[#RESCAN_STEPS + 1] = 0
local UNIT_STEPS = steps(10, 100, 5, { 1, 2, 3, 4, 5 })
local HIGHLIGHT_STEPS = steps(0, 200, 10)

-- What the material prices take from TSM (settings.tsmData, SDD 134h): one choice.
Options.TSM_DATA = { { "none", "No data" }, { "missing", "Only missing data" },
    { "all", "All data (override Salvager data)" } }

-- The clock of every shown time (settings.timeZone, SDD 110): one choice.
Options.TIME_ZONES = { { "clock", "Follow clock settings" }, { "local", "Local time (your computer)" },
    { "server", "Server time (the realm)" } }

--- Is TradeSkillMaster loaded? Its public API is what the prices read (Prices.lua, SDD 134).
function Options.TsmLoaded() return rawget(_G, "TSM_API") ~= nil end

------------------------------------------------------------------ a tab's page: rows in two columns

--- A page of settings (one tab): rows are added in order, then page:Layout() places them, the names in one column,
--- the controls in the next. page.need: the width its widest row needs (from the page's left edge).
local function newPage(panel, top)
    local page = CreateFrame("Frame", nil, panel)
    page.uiKind = "settings"   -- (a block of settings: the layout checks measure each of its lines)
    page:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, -top)
    page:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -INSET, -top)
    page.items = {}
    page.controls = {}

    --- A heading; `status` (optional): a small text right of it (TSM loaded or not), set by the caller.
    function page.Heading(_, text, status)
        local h = W.Label(page, text, "GameFontNormal")
        local st = status and W.Label(page, "", LABEL_FONT) or nil
        page.items[#page.items + 1] = { heading = h, status = st }
        return h, st
    end
    --- A row: `name`, the `control` (`width` wide) and the grey `hint` lines under it (texts, or font strings the
    --- caller fills: `{ fs }`). `help`: the hover help of the name. `after`: a text right of the control (a slider's
    --- value).
    function page.Row(_, name, control, width, hints, help, after)
        local l = W.Label(page, name, LABEL_FONT)
        l:SetJustifyH("LEFT")
        if help then W.HelpArea(page, l, name, help) end
        local lines = {}
        for _, h in ipairs(hints or {}) do
            local fs = type(h) == "table" and h[1] or W.Label(page, h, HINT_FONT)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            -- (An optional line, a warning, takes room only while it has a text.)
            if type(h) == "table" and h.optional then fs.optional = true end
            lines[#lines + 1] = fs
        end
        local row = { label = l, control = control, width = width, hints = lines, after = after }
        page.items[#page.items + 1] = row
        return row
    end

    function page.Layout()
        local col = 0
        for _, it in ipairs(page.items) do
            if it.label then col = math.max(col, tw(it.label:GetText(), LABEL_FONT)) end
        end
        col = math.ceil(col)
        page.column = ROW_X + col + COLUMN_GAP
        local y, first = 0, true
        for _, it in ipairs(page.items) do
            if it.heading then
                y = y - (first and 0 or 6)
                it.heading:ClearAllPoints()
                it.heading:SetPoint("TOPLEFT", page, "TOPLEFT", 4, y)
                if it.status then
                    it.status:ClearAllPoints()
                    it.status:SetPoint("LEFT", it.heading, "RIGHT", 8, 0)
                end
                y = y - HEAD_H
            else
                local mid = y - ROW_H / 2
                it.label:ClearAllPoints()
                it.label:SetPoint("LEFT", page, "TOPLEFT", ROW_X, mid)
                it.control:ClearAllPoints()
                it.control:SetPoint("LEFT", page, "TOPLEFT", page.column, mid)
                y = y - ROW_H
                for _, h in ipairs(it.hints) do
                    local on = not (rawget(h, "optional") and (h:GetText() or "") == "")
                    h:SetShown(on)
                    if on then
                        h:ClearAllPoints()
                        h:SetPoint("TOPLEFT", page, "TOPLEFT", ROW_X, y)
                        y = y - HINT_H
                    end
                end
                y = y - ROW_GAP
            end
            first = false
        end
        page.height = -y
        page:SetHeight(page.height)
        page.shownLines = page.LinesOn()
        page.Measure()
    end
    --- Which optional lines have a text now ("110"): a change places the rows again.
    function page.LinesOn()
        local on = {}
        for _, it in ipairs(page.items) do
            for _, h in ipairs(it.hints or {}) do
                if rawget(h, "optional") then on[#on + 1] = (h:GetText() or "") == "" and "0" or "1" end
            end
        end
        return table.concat(on)
    end
    --- The width the widest row needs now (its texts measured as they read now).
    function page.Measure()
        local need = 0
        for _, it in ipairs(page.items) do
            if it.heading then
                need = math.max(need, 4 + tw(it.heading:GetText(), "GameFontNormal")
                    + (it.status and (8 + tw(it.status:GetText() or "", LABEL_FONT)) or 0))
            else
                -- (The control as wide as the client made it: the game's dropdown fits its own text.)
                local w = it.width
                if type(w) == "function" then w = w() else w = tonumber((it.control:GetWidth())) or w end
                -- (A slider's value as it reads now: the window follows it while it moves.)
                local after = it.after and (10 + tw(it.after:GetText() or "", LABEL_FONT)) or 0
                need = math.max(need, page.column + w + after)
                for _, h in ipairs(it.hints) do need = math.max(need, ROW_X + tw(h:GetText() or "", HINT_FONT)) end
            end
        end
        page.need = math.ceil(need) + 4
        return page.need
    end
    return page
end

-- A number box (exact values: item levels, required levels).
local function numberBox(parent, width, get, set, title, help, controls)
    local e = W.Edit(parent, width, false)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusLost", function(self)
        local n = tonumber(self:GetText())
        if n then set(n) end
        self:SetText(tostring(get()))
    end)
    if help then W.Tooltip(e, title, help) end
    e.refresh = function() if not e:HasFocus() then e:SetText(tostring(get())) end end
    controls[#controls + 1] = e
    return e
end

-- "from [  ] to [  ]": two number boxes in one control.
local BOX_W = 40
local function rangeBoxes(page, getLo, setLo, getHi, setHi, title, helpLo, helpHi)
    local box = CreateFrame("Frame", nil, page)
    local lo = numberBox(box, BOX_W, getLo, setLo, title, helpLo, page.controls)
    lo:SetPoint("LEFT", box, "LEFT", 6, 0)   -- (the box's art reaches 5 px left of it)
    local to = W.Label(box, "to", LABEL_FONT)
    to:SetPoint("LEFT", lo, "RIGHT", 10, 0)
    local hi = numberBox(box, BOX_W, getHi, setHi, title, helpHi, page.controls)
    hi:SetPoint("LEFT", to, "RIGHT", 12, 0)
    local w = 6 + BOX_W + 10 + math.ceil(tw("to", LABEL_FONT)) + 12 + BOX_W
    box:SetSize(w, 22)
    box.lo, box.hi = lo, hi
    return box, w
end

-- A check box alone in the column of controls (its name is the row's): as the game's own settings.
-- Off, it keeps its box (UI.md Controls 2, one look): the template has no disabled box, so a grey one is set here.
local function checkBox(page, title, help, onClick)
    local c = W.Check(page, "", nil, onClick)
    c:SetDisabledTexture("Interface\\Buttons\\UI-CheckBox-Up")
    local off = c:GetDisabledTexture()
    if type(off) == "table" and off.SetDesaturated then off:SetDesaturated(true) off:SetVertexColor(0.6, 0.6, 0.6) end
    c.offBox = off
    if help then W.Tooltip(c, title, help) end
    return c, 24
end

------------------------------------------------------------------ the tabs

local TABS = {
    { "scanning", "Scanning", "What Play and the scans look at, and how often." },
    { "buying", "Buying", "How the deals are valued and marked." },
    { "disenchant", "Disenchant", "Which gear the Disenchant panel offers, and when it opens." },
    { "windows", "Windows", "The clock of the times shown, where tooltips show, and which windows and buttons show." },
    { "macros", "Macros", "The macros Salvager Buy and Salvager DE." },
    { "integrations", "Integrations", "Other addons Salvager reads: TradeSkillMaster's prices." },
    { "data", "Data", "How much the addon keeps, its size, and the history with its backups." },
}
Options.TABS = TABS

local function scanningTab(page, s, refit)
    page:Heading("Gear scan")
    local levels, lw = rangeBoxes(page,
        function() return s.minLevel end, function(n) s.minLevel = math.max(0, math.floor(n)) changed("minLevel", n) end,
        function() return s.maxLevel end, function(n) s.maxLevel = math.max(0, math.floor(n)) changed("maxLevel", n) end,
        "Required level", "The lowest required level the gear scan asks the auction house for. 0 and 0 = all levels.",
        "The highest required level the gear scan asks for. 0 and 0 = all levels.")
    page:Row("Required level", levels, lw, { "0 and 0 = all levels. The auction house filters by it." },
        "The auction house filters the gear by the level a character needs to wear it.")
    page.levels = levels
    local function seconds(v) return v .. " s" end
    local live = W.Slider(page, SLIDER_W, steps(3, 30, 1), function() return s.liveInterval end,
        function(v) s.liveInterval = math.max(3, v) changed("liveInterval", s.liveInterval) end, seconds, refit,
        "Play's Live scan: how long it waits after a round before the next one. The auction house is free for your Buy "
            .. "clicks while it waits.", "Rest between Live rounds")
    page:Row("Rest between Live rounds", live, SLIDER_W, { "Play waits this long; your Buy clicks go through meanwhile." },
        "Play's Live scan rests between its rounds. A longer rest leaves the auction house free longer, a shorter one "
            .. "sees new auctions sooner.", live.valueText)
    -- (Live.lua reads it; 30 when not set, SDD 142d.)
    local LIFE = "Play, Live: deals wait before the next look (seconds)"
    local life = W.Slider(page, SLIDER_W, steps(10, 120, 5), function() return s.findLife or 30 end,
        function(v) s.findLife = math.max(10, v) changed("findLife", s.findLife) end, seconds, refit,
        "While the deals a Live round found wait in the Scan List, the Live scan sends no new looks for this long, or "
            .. "until you buy them: their searches stay current, so a Buy click buys at once.", LIFE)
    page:Row(LIFE, life, SLIDER_W, { "While a round's deals wait in the Scan List, no new looks go out this long or until you buy them." },
        "A longer wait leaves you more time to buy what a round found; a shorter one looks for new deals sooner.",
        life.valueText)
    local full = W.Slider(page, SLIDER_W, steps(5, 120, 5), function() return s.autoInterval end,
        function(v) s.autoInterval = math.max(5, v) changed("autoInterval", s.autoInterval) end, seconds, refit,
        "When the auction house does not sort the listings by price, Play reads every page instead: this often.",
        "Full round every")
    page:Row("Full round every", full, SLIDER_W, { "When the auction house does not sort by price, Play reads every page." },
        "Play falls back to full rounds where the Live scan cannot work: each reads every page of the gear.",
        full.valueText)

    page:Heading("Material prices")
    local rescan = W.Slider(page, SLIDER_W, RESCAN_STEPS, function() return s.priceRescan end,
        function(v) s.priceRescan = v changed("priceRescan", v) end,
        function(v) return v == 0 and "Never" or (v .. " min") end, refit,
        "While Play runs, the material prices are scanned again before a gear scan when they are older than this. "
            .. "A material scan takes about 20 seconds. 10 minutes suits prices that move a few percent per hour.",
        "Scan prices again after")
    page:Row("Scan prices again after", rescan, SLIDER_W, { "While Play runs, before a gear scan. A scan takes about 20 s." },
        "Never: Play does not scan the material prices by itself; Scan once does.", rescan.valueText)
    local units = W.Slider(page, SLIDER_W, UNIT_STEPS, function() return s.priceUnits end,
        function(v) s.priceUnits = math.max(1, v) changed("priceUnits", s.priceUnits) end,
        function(v) return v == 1 and "1 unit" or (v .. " units") end, refit,
        "A material's price is the average of this many of the cheapest units listed (your own listings left out). "
            .. "More units = a price that one cheap listing moves less.", "Price from the cheapest")
    page:Row("Price from the cheapest", units, SLIDER_W, { "A material's price: the average of these cheapest units." },
        "More units = a price that one cheap listing moves less.", units.valueText)
    page.sliders = { live = live, life = life, full = full, rescan = rescan, units = units }
    for _, sl in pairs(page.sliders) do page.controls[#page.controls + 1] = { refresh = sl.Update } end
end

local function buyingTab(page, s, refit)
    page:Heading("Arcane Salvager")
    local chance = W.Slider(page, SLIDER_W, steps(0, 100, 5), function() return math.floor(s.salvagerChance * 100 + 0.5) end,
        function(v) s.salvagerChance = v / 100 changed("salvagerChance", s.salvagerChance) end,
        function(v) return v .. "%" end, refit,
        "Where your results with the Salvager are few, the forecast starts from these odds (community data: 50%). "
            .. "Your own results take over as they grow. " .. ns.LEARNING_LINES[1] .. " " .. ns.LEARNING_LINES[2],
        "Starting odds")
    page:Row("Starting odds", chance, SLIDER_W, { "Of one extra dust or essence, while your own results are few." },
        "The Salvager's extra unit: where your results with it are few, the forecast starts from these odds.",
        chance.valueText)
    page:Heading("Scan List")
    local high = W.Slider(page, SLIDER_W, HIGHLIGHT_STEPS, function() return s.highlightReturn end,
        function(v) s.highlightReturn = v changed("highlightReturn", v) end,
        function(v) return v == 0 and "Off" or (v .. "%") end, refit,
        "The Scan List marks a deal whose average return is this or more (orange, with \"!\" after its buyout): "
            .. "check it before you buy. Off: no mark.", "Highlight returns from")
    page:Row("Highlight returns from", high, SLIDER_W, { "Such a deal is orange with \"!\" after its buyout: check it first." },
        "An unusually high average return is often a mistake in the data: a price that is old, or an item level read "
            .. "wrong.", high.valueText)
    page.sliders = { chance = chance, high = high }
    for _, sl in pairs(page.sliders) do page.controls[#page.controls + 1] = { refresh = sl.Update } end
end

local function macrosTab(page)
    page:Heading("Macros")
    -- The two macros (SDD 127): made once at the first login; this makes a deleted one again.
    local macros = W.Button(page, "Create the macros again", 170, function() ns.Macros.Create(true) end,
        "Makes the macros Salvager Buy (clicks Buy Top) and Salvager DE (clicks the Disenchant button) where one is "
            .. "missing, as account macros. One you changed is left as it is. Drag them from /macro to your bars, or "
            .. "bind them to keys.\n\nIn combat the game keeps the Disenchant button as it was: the macro casts on the "
            .. "piece it aimed at before the fight, or does nothing.")
    page:Row("Macros", macros, 170, { "Salvager Buy and Salvager DE, where one is missing (/macro)." },
        "Made once at your first login; this makes a deleted one again.")
end

-- Other addons (SDD 133h, 134): TradeSkillMaster as a second source of material prices. Its heading says whether TSM
-- is loaded (green) or not (red), in words too (UI.md Tables 7); the row is off, with the reason, while it is not.
local function integrationsTab(page, s)
    local _, status = page:Heading("TradeSkillMaster", true)
    page.tsmStatus = status
    local tsmData
    tsmData = W.Dropdown(page, 250, Options.TSM_DATA,
        function(v) return (s.tsmData or "missing") == v end,
        function(v)
            tsmData:Close()
            if (s.tsmData or "missing") == v then tsmData:Update() return end
            s.tsmData = v
            changed("tsmData", v)
        end, "No data: TSM is not asked.\n\nOnly missing data: a material price missing or older than a day comes "
            .. "from TSM, marked \"TSM\"; a price over " .. ns.Tsm.GUARD .. " times TSM's market value counts as wrong "
            .. "and takes that value, marked \"~\".\n\nAll data: every material price TSM has comes from TSM, marked "
            .. "\"TSM\"; your scans' prices only where TSM has none.\n\nTSM's values are your realm's (the region's "
            .. "where your realm has none); TSM's lowest of minimum buyout, recent and market value. TSM's data is only "
            .. "read, never changed.", "Material prices from TSM", nil, true)
    W.ReasonTip(tsmData)
    page:Row("Material prices from TSM", tsmData, 250, { "What the material prices take from TSM's data of your realm." })
    page.tsmData = tsmData
    page.controls[#page.controls + 1] = { refresh = function()
        local on = Options.TsmLoaded()
        status:SetText(on and "|cff1eff00Loaded|r" or "|cffff2020Not loaded|r")
        tsmData:Update()
        tsmData:SetEnabled(on)
        tsmData.reason = not on and "TradeSkillMaster is not loaded." or nil
    end }
end

local function disenchantTab(page, s)
    -- Which bought gear the Disenchant panel offers (SDD 112b): it never offers gear you did not buy.
    page:Heading("Disenchant panel")
    local dx = s.disenchantFilter
    local function dChanged(what)
        changed("disenchantFilter." .. what, true)
        if ns.DisenchantPanel then ns.DisenchantPanel.Refresh() end
    end
    -- At least one stays ticked (as in every filter).
    local function lastOne(set, v)
        for k, on in pairs(set) do if on and k ~= v then return false end end
        return true
    end
    local dq = W.Dropdown(page, 200, { { 2, "|cff1eff00Uncommon|r" }, { 3, "|cff0070ddRare|r" }, { 4, "|cffa335eeEpic|r" } },
        function(v) return dx.qualities[v] and true or false end,
        function(v, on)
            if not on and lastOne(dx.qualities, v) then return end
            dx.qualities[v] = on or false
            dChanged("qualities")
        end, "Which qualities of the gear you bought the Disenchant panel offers.", "Quality")
    page:Row("Quality", dq, 200, { "The qualities of your bought gear it offers." })
    local dg = W.Dropdown(page, 140, { { 4, "Armor" }, { 2, "Weapons" } },
        function(v) return dx.classes[v] and true or false end,
        function(v, on)
            if not on and lastOne(dx.classes, v) then return end
            dx.classes[v] = on or false
            dChanged("classes")
        end, "Which gear types the Disenchant panel offers.", "Gear")
    page:Row("Gear", dg, 140, { "Armor, weapons or both." })
    local levels, lw = rangeBoxes(page,
        function() return dx.minIlvl end, function(n) dx.minIlvl = math.max(0, math.floor(n)) dChanged("minIlvl") end,
        function() return dx.maxIlvl end, function(n) dx.maxIlvl = math.max(0, math.floor(n)) dChanged("maxIlvl") end,
        "Item level", "The lowest item level the Disenchant panel offers. 0 = no limit.",
        "The highest item level the Disenchant panel offers. 0 = no limit.")
    page:Row("Item level", levels, lw, { "0 = no limit. It only ever offers gear you bought." })
    page.levels = levels
    local dAuto = checkBox(page, "Open by itself",
        "It opens once when a batch arrives: the first pieces of your purchases land in your bags. Closed, it stays "
            .. "closed until that batch is done. Not in a fight: then it opens when the fight ends. The mini panel, "
            .. "/salv disenchant and the Salvager DE macro work either way.",
        function(on) s.disenchantAutoOpen = on changed("disenchantAutoOpen", on) end)
    page:Row("Open by itself", dAuto, 24, { "When bought gear arrives in your bags: once per batch." })
    page.disenchantAutoBox = dAuto
    page.controls[#page.controls + 1] = { refresh = function()
        dq:Update() dg:Update() dAuto:SetChecked(s.disenchantAutoOpen ~= false)
    end }
end

local function windowsTab(page, s)
    page:Heading("Times")
    -- The clock of every time shown (SDD 110): one choice.
    local TIMES_HELP = "Follow clock settings: as the game clock (the clock at the minimap) is set, local or server "
        .. "time, 24 or 12 hours.\n\nLocal time: your computer's clock. Server time: the realm's clock, read at login "
        .. "and every hour.\n\nEvery time and day in the windows, the log and the chat follows it; what is saved does "
        .. "not change. Dates read 2026-11-29."
    local times
    times = W.Dropdown(page, 220, Options.TIME_ZONES,
        function(v) return s.timeZone == v end,
        function(v)
            times:Close()
            if s.timeZone == v then times:Update() return end
            s.timeZone = v
            changed("timeZone", v)
        end, TIMES_HELP, "Times shown in", nil, true)
    page:Row("Times shown in", times, 220, { "Every time and day in the windows, the log and the chat." })
    page.timesDrop = times
    page:Heading("Tooltips")
    -- Where the addon's tooltips show (SDD 151): one choice; Free floating has its place, set with the placer.
    local tipBox = CreateFrame("Frame", nil, page)
    local tips
    tips = W.Dropdown(tipBox, TIP_W, ns.TipPlace.MODES,
        function(v) return ns.TipPlace.Mode() == v end,
        function(v)
            tips:Close()
            if ns.TipPlace.Mode() == v then tips:Update() return end
            s.tipPlace = v
            changed("tipPlace", v)
            if v == "free" then ns.TipPlace.Open() end
        end, "Window edge: outside the edge of the window you point at, on the side with more room, level with "
            .. "what you point at.\n\nFree floating: always at one place you choose; Set place shows a sample to drag "
            .. "there.\n\nAt mouse: at the mouse pointer, following it.\n\nOnly Salvager's tooltips move: the game's "
            .. "and other addons' stay where they are.", "Tooltips show", nil, true)
    tips:SetPoint("LEFT", tipBox, "LEFT", 0, 0)
    local setPlace = W.Button(tipBox, "Set place", SET_PLACE_W, function() ns.TipPlace.Open() end,
        "Shows a sample tooltip: drag it where the tooltips should show, then Done. They grow away from the nearest "
            .. "corner of the screen.")
    setPlace:SetPoint("LEFT", tips, "RIGHT", 8, 0)
    setPlace:SetShown(ns.TipPlace.Mode() == "free")
    local function tipWidth()
        return TIP_W + (ns.TipPlace.Mode() == "free" and (8 + SET_PLACE_W) or 0)
    end
    tipBox:SetSize(tipWidth(), 24)
    page:Row("Tooltips show", tipBox, tipWidth, { "Where Salvager's tooltips open." })
    page.tipsDrop, page.tipPlaceButton = tips, setPlace
    page:Heading("Opening")
    local autoOpen = checkBox(page, "Open with the auction house", "The main window opens when you open the auction house.",
        function(on) s.autoOpen = on changed("autoOpen", on) end)
    page:Row("Open with the auction house", autoOpen, 24, { "The main window opens with it." })
    local restore = checkBox(page, "Reopen windows",
        "Open is remembered from the buttons, the commands and a window's X. Escape and leaving the auction house "
            .. "close everything at once and do not change it.",
        function(on) s.restoreWindows = on changed("restoreWindows", on) end)
    page:Row("Reopen windows", restore, 24, { "With the main window, the windows that were open last time." })
    page:Heading("Buttons")
    local mini = checkBox(page, "Minimap button", "Left click: the main window. Right click: these options. Shift + left "
        .. "click: shows or hides the mini panel.",
        function(on) s.minimap.hide = not on changed("minimap", on) end)
    page:Row("Minimap button", mini, 24, { "Right click: these options. Shift + left click: the mini panel." })
    local function miniShown()
        local f = ns.MiniPanel and ns.MiniPanel.Frame()
        if f then return f:IsShown() and true or false end
        return not (ns.db.windows.mini and ns.db.windows.mini.open == false)
    end
    local panelBox = checkBox(page, "Mini panel", "The small window with a button for each Salvager window. Its X hides "
        .. "it too; it stays as you left it.",
        function(on)
            if on then ns.MiniPanel.Show() else ns.MiniPanel.Hide() end
            changed("miniPanel", on)
        end)
    page:Row("Mini panel", panelBox, 24, { "The buttons of the windows, at the auction house and away from it." })
    page.miniBox = panelBox
    page.controls[#page.controls + 1] = { refresh = function()
        times:Update()
        tips:Update()
        setPlace:SetShown(ns.TipPlace.Mode() == "free")
        tipBox:SetWidth(tipWidth())
        autoOpen:SetChecked(s.autoOpen) restore:SetChecked(s.restoreWindows) mini:SetChecked(not s.minimap.hide)
        panelBox:SetChecked(miniShown())
    end }
end

------------------------------------------------------------------ the Data tab: what is kept, and its size

--- What the saved data holds now, measured once when the Options show (the size walks the whole saved data):
--- the log's bytes and lines, the full records' bytes (disenchants, sales, posts) and the days they span.
local measured
function Options.Measure(now)
    now = now or time()
    local Util = ns.Util
    local log = ns.db.log
    local first = log[1] and type(log[1]) == "table" and log[1].t or nil
    local L = ns.db.ledger
    local oldest
    for _, list in ipairs({ L.disenchants or {}, L.sales or {}, ns.db.posted or {} }) do
        for _, r in ipairs(list) do if r.t and (not oldest or r.t < oldest) then oldest = r.t end end
    end
    local data, backups = ns.Backup.Sizes()
    measured = {
        now = now, data = data, backups = backups,
        logBytes = Util.SavedSize(log), logLines = #log,
        logDays = first and math.max(1, (now - first) / 86400) or nil,
        fullBytes = Util.SavedSize(L.disenchants or {}) + Util.SavedSize(L.sales or {}) + Util.SavedSize(ns.db.posted or {}),
        fullDays = oldest and math.max(1, (now - oldest) / 86400) or nil,
    }
    return measured
end

--- The size lines of a slider of the Data tab at `value` (0 = unlimited): the size now and at that setting, and
--- the warning when the saved data would pass BIG. @return string size, string warning ("" = none)
function Options.SizeLines(which, value, m)
    m = m or measured or Options.Measure()
    local F = ns.Util.FormatBytes
    local now, each, perDay, what
    if which == "log" then
        now = string.format("Estimated now %s (%s lines).", F(m.logBytes), count(m.logLines))
        if m.logLines == 0 then return now, "" end
        each = m.logBytes / m.logLines
        perDay = m.logDays and each * m.logLines / m.logDays or nil
        what = value > 0 and each * value or nil
    else
        local days = m.fullDays and math.floor(m.fullDays + 0.5) or 0
        now = string.format("Estimated now %s (the full records of %d day%s).", F(m.fullBytes), days, days == 1 and "" or "s")
        if not m.fullDays or m.fullBytes <= 0 then return now, "" end
        perDay = m.fullBytes / m.fullDays
        what = value > 0 and perDay * value or nil
    end
    local part = which == "log" and m.logBytes or m.fullBytes
    if what then
        local total = m.data - part + what
        local line = string.format("%s At %s: estimated %s.", now,
            which == "log" and (count(value) .. " lines") or (value .. " days"), F(what))
        return line, total > BIG and string.format("Estimated saved data %s: the game loads all of it at every login.",
            F(total)) or ""
    end
    if not perDay then return now, "" end
    local year = m.data - part + perDay * 365
    return string.format("%s Unlimited: it grows an estimated %s a day.", now, F(perDay)),
        year > BIG and string.format("Estimated in a year %s: the game loads all of it at every login.", F(year)) or ""
end

local function dataTab(page, s, refit)
    page:Heading("Kept")
    local logSize, logWarn = W.Label(page, "", HINT_FONT), W.Label(page, "", HINT_FONT)
    local function lines(v) return v == 0 and "Unlimited" or count(v) end
    local logSlider = W.Slider(page, SLIDER_W, Options.LOG_STEPS, function() return s.logLines end,
        function(v) s.logLines = v changed("logLines", v) end, lines,
        function(v)
            local a, b = Options.SizeLines("log", v)
            logSize:SetText(a) logWarn:SetText(b)
            refit()
        end,
        "The Log window's records: past this many the oldest go first, at the next line. Unlimited: none go; the "
            .. "saved data grows by the log's lines each day.", "Log lines kept")
    page:Row("Log lines kept", logSlider, SLIDER_W, { "The oldest lines go first.", { logSize }, { logWarn, optional = true } },
        "The log is what the addon did (the Log window, /salv log export).", logSlider.valueText)
    local daySize, dayWarn = W.Label(page, "", HINT_FONT), W.Label(page, "", HINT_FONT)
    -- (Ledger.EXPIRE_AFTER does not follow this setting, SDD 133e: it bounds what waits, not the history.)
    local expire = math.floor(ns.Ledger.EXPIRE_AFTER / 86400)
    local function days(v) return v == 0 and "Unlimited" or (v .. " days") end
    local daySlider = W.Slider(page, SLIDER_W, Options.DAY_STEPS, function() return s.fullDays end,
        function(v)
            s.fullDays = v
            changed("fullDays", v)
            -- (A shorter time rolls up the older records now, as the hourly roll-up would.)
            local r = ns.RollUp()
            if r and r.disenchants + r.sales + r.posts + r.merged > 0 then ns.Fire("SALVAGER_LEDGER") end
        end, days,
        function(v)
            local a, b = Options.SizeLines("full", v)
            daySize:SetText(a) dayWarn:SetText(b)
            refit()
        end,
        "Disenchants, sales and posts are kept one by one this long. Older ones are rolled up per day: every total "
            .. "and what the forecasts learn stay, the single records go (the lists of records show the full ones). "
            .. "Unlimited: nothing is rolled up. Purchases still waiting for their mail, or never disenchanted, go after "
            .. expire .. " days whatever this says: they wait for something that will not come, they are no history.",
        "Days kept in full")
    page:Row("Days kept in full", daySlider, SLIDER_W,
        { "Older records are rolled up per day: the totals stay.",
            string.format("Unmatched purchases still go after %d days.", expire), { daySize },
            { dayWarn, optional = true } },
        "The full records: your disenchants, sales and posts, one by one.", daySlider.valueText)
    page.logSlider, page.daySlider = logSlider, daySlider

    page:Heading("Saved data")
    local size = W.Label(page, "", LABEL_FONT)
    local sizeHint = W.Label(page, "", HINT_FONT)
    page:Row("Estimated size", size, function() return tw(size:GetText() or "", LABEL_FONT) end, { { sizeHint } },
        "About what the game writes to its saved variables file for Salvager (SalvagerDB), and the backups beside it "
            .. "(SalvagerBackup).")
    -- The frequent action first; the destructive one apart, on a row of its own, last (UI.md Controls 7).
    local box = CreateFrame("Frame", nil, page)
    local restoreButton = W.Button(box, "Restore backup", 120, function() ns.Backup.AskRestore() end,
        "Puts the last copy of the ledger back (one is made before each clear). It asks first.")
    restoreButton:SetPoint("LEFT", box, "LEFT", 0, 0)
    W.ReasonTip(restoreButton)   -- (off before the first copy: the reason on hover, UI.md Actions 3)
    local last = W.Label(box, "", HINT_FONT)
    last:SetPoint("LEFT", restoreButton, "RIGHT", 8, 0)
    local function boxWidth() return 120 + 8 + math.ceil(tw(last:GetText() or "", HINT_FONT)) end
    box:SetSize(boxWidth(), 22)
    page:Row("Backup", box, boxWidth, { "Puts the last copy of the history back. It asks first." })
    local clear = W.Button(page, "Clear history", 110, function() StaticPopup_Show("SALVAGER_CLEAR_LEDGER") end,
        "Deletes every purchase, disenchant and sale record. Your stock and its costs stay, and so do purchases not "
            .. "disenchanted yet. It asks first, and keeps a copy you can restore.")
    page:Row("History", clear, 110, { "Deletes the records. It asks first and keeps a copy." })
    page.clearButton, page.restoreButton = clear, restoreButton
    -- (The size walks the whole saved data: on show only, not on every settings change.)
    page.controls[#page.controls + 1] = { onShow = true, refresh = function()
        local m = Options.Measure()
        size:SetText(string.format("%s, backups %s", ns.Util.FormatBytes(m.data), ns.Util.FormatBytes(m.backups)))
        sizeHint:SetText(string.format("Log %s lines, gold journal %s changes.", count(#ns.db.log),
            count(#(ns.db.money.entries or {}))))
        local b = ns.Backup.Last()
        restoreButton:SetEnabled(b ~= nil)
        restoreButton.reason = not b and "No copy yet: Clear history makes one before it deletes anything." or nil
        last:SetText(b and ("last copy: " .. ns.Util.FormatDateTime(b.t)) or "no backup yet")
        box:SetWidth(boxWidth())
    end }
    page.controls[#page.controls + 1] = { refresh = function() logSlider.Update() daySlider.Update() end }
end

local BUILD = { scanning = scanningTab, buying = buyingTab, disenchant = disenchantTab, windows = windowsTab,
    macros = macrosTab, integrations = integrationsTab, data = dataTab }

------------------------------------------------------------------ the panel: tabs over the pages

--- Fills `panel` with the tabs and their pages. `standalone` = the addon's own window (it has a title bar and fits
--- the tab on show); else the game's AddOns settings (its title, and a button to open Salvager).
local function populate(panel, standalone)
    local s = ns.db.settings
    panel.pages, panel.tabs, panel.controls = {}, {}, {}
    local saved = standalone and ns.db.windows.options or {}
    local tabsTop = 28
    if not standalone then
        local title = W.Label(panel, "Salvager", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
        local open = W.Button(panel, "Open Salvager", 120, function() ns.UI.Show() end)
        open:SetPoint("LEFT", title, "RIGHT", 16, 0)
        tabsTop = 44
    end
    local bar = W.Bar(panel, "tabs"):Place(tabsTop, INSET, INSET)
    panel.tabBar = bar
    local pageTop = tabsTop + 30 + 10
    local fitting = false
    local function fit()
        local page = panel.pages[panel.tab]
        if fitting or not (page and page.need) then return end
        if page.LinesOn() ~= page.shownLines then page.Layout() else page.Measure() end
        local width = math.ceil(math.max(W.ControlsWidth(panel), page.need + 2 * INSET))
        if not standalone then
            -- (The game's canvas has its own size: what the widest tab needs is its smallest width.)
            local most = width
            for _, p in pairs(panel.pages) do most = math.max(most, (p.need or 0) + 2 * INSET) end
            panel.minWidth = math.ceil(most)
            return
        end
        fitting = true
        panel.FitWidth(width)
        panel:SetHeight(pageTop + page.height + 30)   -- (and the version line under it)
        fitting = false
    end
    -- (A size set from outside, a reset: the window takes the tab's size again.)
    if standalone then panel.onResize = fit end
    local function pick(key)
        panel.tab = key
        if standalone then saved.tab = key end
        for k, page in pairs(panel.pages) do page:SetShown(k == key) end
        for k, t in pairs(panel.tabs) do t:SetSelected(k == key) end
        fit()
    end
    panel.Select = pick
    for _, t in ipairs(TABS) do
        local tab = W.Tab(bar, t[2], function() pick(t[1]) end, t[3])
        bar:Add(tab)
        panel.tabs[t[1]] = tab
        local page = newPage(panel, pageTop)
        BUILD[t[1]](page, s, fit)
        page.Layout()
        for _, c in ipairs(page.controls) do panel.controls[#panel.controls + 1] = c end
        panel.pages[t[1]] = page
        page:Hide()
    end
    -- (The specs reach these controls.)
    panel.disenchantAutoBox = panel.pages.disenchant.disenchantAutoBox
    panel.timesDrop = panel.pages.windows.timesDrop
    panel.tipsDrop, panel.tipPlaceButton = panel.pages.windows.tipsDrop, panel.pages.windows.tipPlaceButton

    local version = W.Label(panel, "Version " .. ns.VERSION, "GameFontDisableSmall")
    version:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 16)
    panel:SetScript("OnShow", function() Options.Refresh(true) fit() end)
    pick(BUILD[saved.tab or ""] and saved.tab or "scanning")
end

local function refresh(panel, shown)
    if not panel or not panel:IsShown() then return end
    for _, c in ipairs(panel.controls) do
        if c.refresh and (shown or not c.onShow) then c.refresh() end
    end
end

--- Draws the options on show. `shown`: the panel has just opened (the saved data size is measured then too).
function Options.Refresh(shown)
    refresh(gamePanel, shown)
    refresh(ownWindow, shown)
end

--- Opens the addon's own options window (on the tab seen last). Nothing else closes.
function Options.Open()
    if not ownWindow then
        ownWindow = W.Window("SalvagerOptionsFrame", "Salvager Options", "options", 560, 400, 560, 400, true)
        populate(ownWindow, true)
    end
    ownWindow:SetShown(not ownWindow:IsShown())
    if ownWindow:IsShown() and ownWindow.Raise then ownWindow:Raise() end
end

--- The window and the game's panel, for the specs.
function Options.Frames() return ownWindow, gamePanel end

ns.On("SALVAGER_READY", function()
    gamePanel = CreateFrame("Frame", "SalvagerOptionsPanel")
    gamePanel.name = "Salvager"
    populate(gamePanel, false)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(gamePanel, "Salvager")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(gamePanel)
    end
end)
ns.On("SALVAGER_SETTINGS", function() Options.Refresh() end)
