-- Salvager: the materials list, and its own window.
-- The list lives in the main window's Materials tab. Its pop-out (the main window's, Widgets.PopOuts, SDD 138) moves it
-- to this window ("Salvager – Materials"); its X or its Put back button puts it back in the tab. Scans do not care
-- where the list is shown: they keep running.
local _, ns = ...

local Ledger, Data, W = ns.Ledger, ns.Data, ns.Widgets

local Materials = {}
ns.Materials = Materials

-- Shown when the mouse is over a column title, in the tab and in the window.
Materials.HELP = {
    [2] = { "Price", "The price of one, as the average of the cheapest units on the auction house (20 by default), "
        .. "without your own listings.\n\n* = none listed now, the last price seen.\n\n"
        .. "~ = worked out from the other essence form, or TSM's market value: yours was over 1.5 times it.\n\n"
        .. "Grey TSM = TSM's lowest value, as your price is missing or older than a day.\n\n"
        .. "Hover the row for what its mark means." },
    [3] = { "Age", "How long ago this price was scanned. Orange = older than twice your rescan setting.\n\n"
        .. "Grey \"TSM, 3 h old\": the price is TSM's, downloaded that long ago (\"TSM\" alone: its age is not known)." },
    [4] = { "Bags", "How many you carry now. AH opens the Salvager Auction window: Sell posts these." },
    [5] = { "Listed", "How many you have on the auction house that are not sold yet, as of the last time the addon "
        .. "read your auctions (the Ledger's Sales view shows when)." },
    [6] = { "Sold", "How many are sold and waiting for their money. The game pays about an hour after the sale. "
        .. "The sale is booked, and these leave the list, when you take that mail." },
    [7] = { "Avg cost", "What one cost you on average: the price of the gear you disenchanted, shared out over the "
        .. "materials they gave. It covers what you carry, what is listed and what is sold but not paid yet. "
        .. "+2? = 2 more units with no recorded purchase." },
    [8] = { "Break-even", "The lowest price each at which a sale does not lose money: average cost with the 5% "
        .. "auction house cut added." },
    [9] = { "Profit", "What one unit brings if you sell it at the price now: the price after the 5% cut, minus its "
        .. "average cost.\n\n+ green: a sale at this price gains. - red: it loses money (the price is below your "
        .. "break-even)." },
    [10] = { "Sell price ratio", "What one unit really sold for (before the cut) against the price when you posted it: "
        .. "the median of your sales, recent ones weighing more (a sale counts 0.5^(its age in days / 30)). Deal values "
        .. "and buy limits use the price times this ratio. Grey with * = few sales (weighing under 5): it leans on all "
        .. "your sales together, and with none at all on 100%. "
        .. "The material's tooltip has the number of sales and the deposits lost per unit sold." },
    [11] = { "Time to sell", "How long your posts of it took to sell: from the post to the sale, the median of your "
        .. "sales, recent ones weighing more (posts made with Salvager). Grey with * = few sales (weighing under 5): it "
        .. "leans on all your materials together. Return per day in the Gear tab's tooltips uses it." },
    -- (Which clock, read when the help shows: the Times option, UI.md Data 3.)
    [12] = { "Highest at", function() return "The 3 hours of the day when its price is highest: the time to sell.\n\n"
        .. "From its prices of the last 14 days, each against its own day's average, so a price that rose over the days "
        .. "does not count.\n\nGrey \"few data\": fewer than 3 days, or fewer than 12 hours of the day, with a price. "
        .. "Grey \"no clear time\": no 3 hours stand out by 3% or more.\n\nHover the row for how much higher than the "
        .. "day's average, and on how many prices.\n\n" .. ns.TimesNote() end },
    [13] = { "Lowest at", function() return "The 3 hours of the day when its price is lowest: the time to buy.\n\n"
        .. "From its prices of the last 14 days, each against its own day's average.\n\nGrey \"few data\": fewer "
        .. "than 3 days, or fewer than 12 hours of the day, with a price. Grey \"no clear time\": no 3 hours stand out "
        .. "by 3% or more.\n\nHover the row for how much lower than the day's average, and on how many prices.\n\n"
        .. ns.TimesNote() end },
    -- Market depth (SDD 139b, Depth.lua): from the last scan of each material.
    [14] = { "Units within 5%", "How many units the other sellers list at most 5% over the cheapest of their listings, "
        .. "at the last scan of it (any search of it: the material scan, Post, the Breakdown's Scan).\n\n"
        .. "Buying that many costs at most 5% over the cheapest each. A post of yours at 5% over the cheapest waits "
        .. "behind that many units.\n\nGrey with * = the scan is older than a day, or has fewer than 3 price lines. "
        .. "\"+\" = the scan kept only its cheapest lines, all within 5%: at least that many. - = no scan yet.\n\n"
        .. "Hover the row for the cheapest price and how old the scan is." },
    [15] = { "Units within 10%", "How many units the other sellers list at most 10% over the cheapest of their "
        .. "listings, at the last scan of it.\n\nBuying that many costs at most 10% over the cheapest each.\n\n"
        .. "Grey with * = the scan is older than a day, or has fewer than 3 price lines. \"+\" = at least that many. "
        .. "- = no scan yet.\n\nHover the row for the cheapest price and how old the scan is." },
}

-- (Age grows while it shows: its column is as wide as "00m" with the widest digit, so it does not change width.)
Materials.COLUMNS = {
    { "Material", 160 }, { "Price", 80, "RIGHT" }, { "Age", 36, "CENTER", sample = "00m" }, { "Bags", 40, "CENTER" },
    { "Listed", 46, "CENTER" }, { "Sold", 46, "CENTER" }, { "Avg cost", 85, "RIGHT" }, { "Break-even", 85, "RIGHT" },
    { "Profit", 85, "RIGHT" }, { "Sell price ratio", 90, "RIGHT" }, { "Time to sell", 80, "RIGHT" },
    { "Highest at", 80, "RIGHT" }, { "Lowest at", 80, "RIGHT" },
    { "Units within 5%", 90, "RIGHT" }, { "Units within 10%", 96, "RIGHT" },
}
for i, help in pairs(Materials.HELP) do Materials.COLUMNS[i].help = help end

-- The window's own size: it fits its content and has no resize corner.
local WIDTH, TOP, BOTTOM, ROW_H = 800, 58, 40, 24   -- (TOP: under the filter row; BOTTOM: over the footer)

local function ago(seconds)
    if not seconds then return "-" end
    if seconds < 60 then return "now" end
    if seconds < 3600 then return math.floor(seconds / 60) .. "m" end
    return math.floor(seconds / 3600) .. "h"
end
Materials.Ago = ago   -- (the Arcane Salvager tab's Age of the price)

-- "Highest at" / "Lowest at" (SDD 128g, 131): Prices.BestTime per item and mode, kept until the prices, the settings
-- or the hour change (a refresh draws every row: 26 items x 2 modes over 14 days of points each).
local GREY, WHITE, RED, ORANGE, GREEN = "|cff808080", "|cffffffff", "|cffff4040", "|cffff8040", "|cff40ff40"
local bestCache, bestHour = {}, nil
local function bestTime(id, mode)
    local hour = math.floor(time() / 3600)
    if hour ~= bestHour then bestCache, bestHour = {}, hour end
    local k = mode .. id
    local r = bestCache[k]
    if r == nil then
        r = ns.Prices.BestTime(id, mode) or false
        bestCache[k] = r
    end
    return r or nil
end
for _, e in ipairs({ "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS" }) do ns.On(e, function() bestCache = {} end) end
ns.On("SALVAGER_PRICES", function() bestCache = {} end)

--- A "Highest at" ("high") or "Lowest at" ("low") cell of an item: its text, the start hour it sorts by (nil when
--- there is none), and its line for the row's hover.
function Materials.BestCell(id, mode)
    local r = bestTime(id, mode)
    local title = mode == "low" and "Lowest at" or "Highest at"
    if not r or r.status == "few" then
        return GREY .. "few data|r", nil, string.format("%s: few data (prices on %d %s of the last 14 days).", title,
            r and r.days or 0, (r and r.days == 1) and "day" or "days")
    end
    local pct = math.floor(math.abs(r.diff or 0) * 100 + 0.5)
    local how = string.format("%d%% %s than the day's average", pct, (r.diff or 0) < 0 and "lower" or "higher")
    local rests = string.format("%d prices on %d days, %s", r.points, r.days, ns.TimesName())
    if r.status == "none" then
        return GREY .. "no clear time|r", nil, string.format("%s: no clear time (the best 3 hours, %s, are only %s; %s).",
            title, ns.History.WindowText(r) or "-", how, rests)
    end
    -- (White in its own code: the cell's colour never depends on what its reused font string drew before, a Gear
    -- range that began in red; a time is no signed number, UI.md Tables 7.)
    return WHITE .. ns.History.WindowText(r) .. "|r", r.from,
        string.format("%s %s: %s (%s).", title, ns.History.WindowText(r), how, rests)
end

--- The price cell of an item (UI.md Tables 2, 7, SDD 134, 139): the one mark of ns.PriceMark before the price ("*",
--- "~" white, "TSM" grey), the price white (a price is no signed number: below the break-even the Profit says it, red
--- with its "-"); `none` (default "-") without a price. Every part has its own colour code: a reused font string never
--- keeps the colour of what it drew before.
function Materials.PriceCell(info, none)
    if not (info and info.p) then return GREY .. (none or "-") .. "|r" end
    local mark = ns.PriceMark(info)
    if mark == "TSM" then return GREY .. "TSM|r " .. WHITE .. ns.Money(info.p) .. "|r" end
    return WHITE .. (mark or "") .. ns.Money(info.p) .. "|r"
end

--- The age cell: grey "TSM, 3 h old" for a price TSM filled (ns.PriceAgeText), else the scan's age, orange when older
--- than twice the rescan setting (`maxAge`), white otherwise.
function Materials.AgeCell(info, age, maxAge)
    local tsm = ns.PriceAgeText(info)
    if tsm then return GREY .. tsm .. "|r" end
    if not age then return GREY .. "-|r" end
    return ((maxAge and age > maxAge) and ORANGE or WHITE) .. ago(age) .. "|r"
end

--- Gives every cell its own colour code (a reused font string keeps the colour of the text it drew before, in another
--- row or on another tab): "-" grey (not known), a text without a code of its own white.
function Materials.OwnColours(cells)
    for i, c in ipairs(cells) do
        if c == "-" then cells[i] = GREY .. "-|r"
        elseif type(c) == "string" and not c:find("^|c") then cells[i] = WHITE .. c .. "|r" end
    end
    return cells
end

--- A signed amount (the Profit): green with "+" when it gains, red with "-" when it loses, white 0 (UI.md Tables 7).
function Materials.ProfitCell(c)
    if c > 0 then return GREEN .. "+" .. ns.Money(c) .. "|r" end
    if c < 0 then return RED .. ns.Money(c) .. "|r" end
    return WHITE .. ns.Money(0) .. "|r"
end

--- One row per material: { cells, itemID, ah (its Sell button: the Auction window, SDD 132), canPost (some in the
--- bags), suggest (Post.Suggest, when there is something to post) }.
function Materials.Rows()
    local out = {}
    local maxAge = ns.PriceOldAfter()
    -- Your auctions as last read: what is still listed, and what is sold and waiting for its money.
    local listed, waiting = {}, {}
    for _, r in ipairs(ns.db.listings.rows or {}) do
        local t = r.sold and waiting or listed
        t[r.itemID] = (t[r.itemID] or 0) + r.qty
    end
    -- "Only materials with my data": the ones you carry, have listed or sold, or ever got from a disenchant.
    local only = ns.db.settings.materialsDataOnly
    local seen = {}
    if only then
        for _, r in ipairs(ns.db.ledger.disenchants) do
            for id in pairs(r.got or {}) do seen[id] = true end
        end
        for _, sale in ipairs(ns.db.ledger.sales) do seen[sale.id] = true end
        local a = ns.db.ledger.archive or {}
        for _, b in ipairs(a.d or {}) do for id in pairs(b.mats) do seen[id] = true end end
        for _, b in ipairs(a.s or {}) do seen[b.id] = true end
    end
    for _, m in ipairs(Data.MATERIALS) do
        local e = ns.db.prices[m.id]
        local info = ns.PriceInfo(m.id)
        local price = info and info.p
        local age = e and e.t and (time() - e.t)
        local s = ns.db.ledger.stock[m.id]
        local avg = Ledger.AvgCost(ns.db.ledger, m.id)
        local unknown = s and (s.unknown or 0) or 0
        local bags = ns.Post.BagCount(m.id)
        local suggest = bags > 0 and ns.Post.Suggest(m.id) or nil
        local be = Ledger.BreakEven(ns.db.ledger, m.id, ns.Cut())
        -- One mark before the price (ns.PriceMark, SDD 134): "*", "~", or grey "TSM"; each part with its own colour.
        local priceText, ageText = Materials.PriceCell(info), Materials.AgeCell(info, age, maxAge)
        local gain = (price and avg) and (math.floor(price * (1 - ns.Cut()) + 0.5) - math.floor(avg + 0.5)) or 0
        local ratio = ns.SellRatioText(m.id)
        local mine = bags > 0 or listed[m.id] or waiting[m.id] or (s and s.qty > 0) or seen[m.id]
        local highText, highAt, highNote = Materials.BestCell(m.id, "high")
        local lowText, lowAt, lowNote = Materials.BestCell(m.id, "low")
        local notes = { highNote, lowNote }
        if ns.SellRatio(m.id).few or ns.TimeToSell(m.id).few then table.insert(notes, 1, ns.FEW_SALES_NOTE) end
        local priceNote = ns.PriceNote(info)
        if priceNote then table.insert(notes, 1, priceNote) end
        -- Market depth from the last scan (SDD 139b).
        local depth = ns.Depth.Of(ns.LastScan.Get(m.id), time())
        local d5, d5v = ns.Depth.Cell(depth, 5)
        local d10, d10v = ns.Depth.Cell(depth, 10)
        notes[#notes + 1] = ns.Depth.Note(depth, depth and ns.LastScan.AgoText(depth.age) or "never", ns.Money)
        if not only or mine then out[#out + 1] = {
            cells = Materials.OwnColours({ ns.MaterialName(m.id), priceText, ageText, bags > 0 and tostring(bags) or "-",
                listed[m.id] and tostring(listed[m.id]) or "-",
                waiting[m.id] and (WHITE .. waiting[m.id] .. "|r") or "-",
                avg and (ns.Money(avg) .. (unknown > 0 and " |cff808080+" .. unknown .. "?|r" or ""))
                    or (unknown > 0 and "|cff808080unknown|r" or "-"),
                be and ns.Money(be) or "-",
                (price and avg) and Materials.ProfitCell(gain) or "-",
                ratio, ns.TimeToSellText(m.id), highText, lowText, d5, d10 }),
            -- (The price sorts by its copper whatever its mark; a TSM age by TSM's; the two time columns by the
            -- window's start hour; "few data" and "no clear time" last.)
            sort = { [2] = price or false, [3] = (info and info.src == "tsm") and (info.age or false) or (age or false),
                [12] = highAt or false, [13] = lowAt or false, [14] = d5v, [15] = d10v },
            itemID = m.id, ah = true, canPost = bags > 0, suggest = suggest,
            -- (What a "*" in the row means, and the best times, on its hover.)
            notes = notes,
        } end
    end
    if #out == 0 then
        out[1] = { cells = { "|cff808080No material with your data yet. Untick \"Only materials with my data\" to see all.|r" } }
    end
    return out
end

-- The scan buttons of the tab and the window (UI.md Actions 3: off with the reason when a click cannot scan).
local scanButtons, noneOwned = {}, nil

--- Why a scan button cannot scan now, or nil. `owned`: Scan owned (it needs materials in the bags).
function Materials.ScanReason(owned)
    if not ns.Queue.open then return W.AH_CLOSED end
    if ns.Prices.scanning then return "A material scan runs now." end
    if owned then
        if noneOwned == nil then noneOwned = #ns.Prices.Owned() == 0 end
        if noneOwned then return "No disenchanting material in your bags." end
    end
    return nil
end

--- Sets each scan button's state and the reason in its tooltip.
function Materials.UpdateScans()
    for b, owned in pairs(scanButtons) do
        local reason = Materials.ScanReason(owned)
        if reason ~= b.reason or b:IsEnabled() ~= (reason == nil) then
            b.reason = reason
            b:SetEnabled(reason == nil)
        end
    end
end

local function scanButton(b, owned)
    W.ReasonTip(b)
    scanButtons[b] = owned
    Materials.UpdateScans()
    return b
end

--- The "Scan owned" button (the tab and the window each have one).
function Materials.ScanOwnedButton(parent)
    return scanButton(W.Button(parent, "Scan owned", 96, function() ns.Prices.Scan(ns.Prices.Owned()) end,
        "Searches only the materials in your bags: a quick way to get fresh prices for what you can post."), true)
end

ns.OnTick(Materials.UpdateScans)
ns.On("BAG_UPDATE_DELAYED", function() noneOwned = nil Materials.UpdateScans() end)

--- The "Only materials with my data" check box (the tab and the window each have one).
function Materials.DataOnlyCheck(parent)
    return W.Check(parent, "Only materials with my data",
        "Lists only the materials you carry, have listed or sold, or ever got from a disenchant. "
            .. "Untick it to see the price of every material.",
        function(on)
            ns.db.settings.materialsDataOnly = on
            ns.Log("INFO", "options", "materials: only with data " .. (on and "on" or "off"))
            ns.Fire("SALVAGER_SETTINGS")
        end)
end

--- What the list's marks mean, one line each (for the "?" button).
function Materials.HelpLines()
    return {
        string.format("Price: the average of the cheapest %d units on the auction house, without your own.",
            ns.db.settings.priceUnits),
        "* before a price: none is listed now, so it is the last price seen.",
        "~ before a price: worked out from the other essence form (3 lesser = 1 greater), or TSM's market value "
            .. "(yours was over 1.5 times it).",
        "Grey TSM before a price: TSM's lowest value fills a price that is missing or older than a day.",
        "Bags: how many you carry. Listed: on the auction house, not sold. Sold: sold, money on its way.",
        "Avg cost: what one cost you. \"unknown\" or \"+2?\": units with no recorded purchase (/salv stock sets them).",
        "Break-even: the lowest price each at which a sale does not lose money.",
        "Highest at / Lowest at: the 3 hours of the day when its price is highest (sell then) or lowest (buy then), "
            .. "from the last 14 days, in " .. ns.TimesName() .. ".",
        "Auction: Sell opens the Salvager Auction window on its Sell tab (it posts what you hold; its Buy tab buys). "
            .. "The warning sign means "
            .. "the price is below your break-even.",
        "Click a material to see which gear and bands it came from, and what pays.",
        "Hover a column title for more about that column.",
    }
end

--- The text of the below-break-even warning for a row's suggestion.
function Materials.WarnText(sug)
    return string.format("The lowest listing is %s. Your break-even is %s. Posting now loses about %s each.",
        sug.lowest and ns.Money(sug.lowest) or "not known", ns.Money(sug.breakEven), ns.Money(sug.breakEven - sug.price))
end

--- A row's Sell or Buy button: `tab` "sell" (the Materials tab and window) or "buy" (the Arcane Salvager tab). On,
--- its text, its tooltip, and the reason when it is off (UI.md Actions 3; BUG-08: "..." while its price loads).
--- The text is the tab the click opens; off for good (Runed Golden Rod) it reads "Bound", no action it cannot do.
Materials.ACTION_TITLE = "Auction"   -- (the column of the Sell and Buy buttons: a noun, UI.md Words 3)
function Materials.AhState(itemID, tab)
    tab = tab == "buy" and "buy" or "sell"
    local on, tip, reason = ns.Auction.ButtonState(itemID, tab)
    if not on then return false, "Bound", tip, reason end
    if ns.Post.loading[itemID] then
        return false, "...", tip, "Its price is being searched: the button is back the moment the auction house answers."
    end
    return true, tab == "sell" and "Sell" or "Buy", tip, reason
end

------------------------------------------------------------------ the window

local REFRESH_GAP = 0.25
local f, list, status, dataOnly
local lastRefresh, queued = 0, false

--- Is the list in its own window now?
function Materials.IsPoppedOut()
    return f ~= nil and f:IsShown() and true or false
end

function Materials.Refresh()
    if not Materials.IsPoppedOut() then return end
    lastRefresh = GetTime()
    local rows = Materials.Rows()
    for _, row in ipairs(rows) do
        if row.ah then
            -- Sell: the Salvager Auction window on its Sell tab (it replaced Post, SDD 132g).
            local id = row.itemID
            local on, text, tip, reason = Materials.AhState(id, "sell")
            row.action = { text = text, enabled = on, tip = tip, reason = reason,
                onClick = function() ns.Auction.Open(id, "sell") end }
            if row.suggest and row.suggest.below then
                row.warn = { title = "Below your break-even", text = Materials.WarnText(row.suggest) }
            end
        end
    end
    -- The window is as tall as its rows need, up to the room on the screen; past that the list scrolls.
    local room = (UIParent:GetHeight() or 768) - 120
    local fit = math.max(1, math.min(#rows, math.floor((room - TOP - BOTTOM - ROW_H) / ROW_H)))
    f:SetHeight(TOP + ROW_H * (fit + 1) + BOTTOM)
    list:SetSource(#rows, function(i) return rows[i] end)
    dataOnly:SetChecked(ns.db.settings.materialsDataOnly)
    if ns.Prices.scanning then
        status:SetText(string.format("Scanning %d/%d", ns.Prices.done, ns.Prices.total))
    else
        status:SetText(ns.Queue.open and "" or "Auction house closed: posting, buying and scans need it open")
    end
    list:Refresh()
    -- As wide as its columns (the AH column ends with its button) or its footer need, no wider (SDD 120).
    W.FitTables(f, { list }, "materials")
end

local function requestRefresh()
    if not Materials.IsPoppedOut() or queued then return end
    local wait = REFRESH_GAP - (GetTime() - lastRefresh)
    if wait <= 0 then Materials.Refresh() return end
    queued = true
    C_Timer.After(wait, function()
        queued = false
        Materials.Refresh()
    end)
end

-- `host`: the main window's pop-out of its Materials tab (Widgets.PopOuts): its name, title and saved key.
local function build(host)
    f = W.Window(host.global, host.title, host.key, WIDTH, 520, WIDTH, 120, true)
    f.layoutName = "materials"
    ns.UI.pops.TitleButton(f, host.tab)
    -- No tabs: the filter row is right under the title bar (the filter at the left, the help at its right end);
    -- the footer has the status at the left and the scans at the right (UI.md Controls 1).
    local filters = W.Bar(f, "filters"):Place(28, 12, 12)
    dataOnly = Materials.DataOnlyCheck(filters)
    filters:AddCheck(dataOnly)
    filters:AddRight(W.HelpButton(filters, "Materials", Materials.HelpLines), 22)
    local footer = W.Bar(f, "footer"):PlaceBottom(8, 12, 12)
    local scan = scanButton(W.Button(footer, "Scan materials", 115, function() ns.Prices.Scan() end,
        "Searches each disenchanting material once (about 20 seconds) and stores its price."), false)
    footer:AddRight(scan, 115)
    footer:AddRight(Materials.ScanOwnedButton(footer), 96)
    status = W.Label(footer, "", "GameFontHighlightSmall")
    footer:Add(status, 300)
    status:SetPoint("RIGHT", footer, "RIGHT", -230, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    Materials.bars = { filters = filters, footer = footer }   -- (the specs read them)
    list = W.List(f, { rowHeight = ROW_H, actionWidth = 96, actionTitle = Materials.ACTION_TITLE })
    -- The Sell button says which tab it opens, or why it is off (UI.md Actions 3).
    for _, row in ipairs(list.rows) do
        local b = rawget(row, "action")
        if b then
            b:SetMotionScriptsWhileDisabled(true)
            b:HookScript("OnEnter", function(self)
                local a = row.data and row.data.action
                if not (a and (a.tip or a.reason)) then return end
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText(a.text or "", 1, 1, 1)
                if a.tip then GameTooltip:AddLine(a.tip, 1, 0.82, 0, true) end
                if a.reason then GameTooltip:AddLine(a.reason, 1, 0.3, 0.3, true) end
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end
    list:SetColumns(Materials.COLUMNS, "materials")
    list.onColumnsChanged = function() Materials.Refresh() end
    -- (Its size is the content's: a change from elsewhere fits it again.)
    f.onResize = function() if f:IsShown() then Materials.Refresh() end end
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -TOP)
    list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, BOTTOM)
    -- (Shown or closed, the main window gives up its Materials tab or takes it back: Widgets.PopOuts.)
    f:HookScript("OnShow", Materials.Refresh)
end

--- The window of the Materials tab's pop-out (Widgets.PopOuts builds it once).
function Materials.Build(host)
    if not f then build(host) end
    return f
end

--- Moves the list to its own window (the main window's pop-out of its Materials tab).
function Materials.PopOut() ns.UI.pops.PopOut("materials") end

--- Closes its window: the list is back in the main window's tab.
function Materials.PutBack() ns.UI.pops.PutBack("materials", true) end

for _, e in ipairs({ "SALVAGER_PRICES", "SALVAGER_PRICES_DONE", "SALVAGER_LEDGER", "SALVAGER_SETTINGS", "SALVAGER_SCAN",
    "SALVAGER_LISTINGS", "SALVAGER_LASTSCAN",
    "BAG_UPDATE_DELAYED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
    ns.On(e, requestRefresh)
end
