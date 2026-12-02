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
    [2] = { "Cheapest at", "The price of the cheapest unit on the auction house at the last scan, without your own "
        .. "listings: one listing's price, as it was listed.\n\n\"-\" when the last scan found none of it, or when the "
        .. "price shown is not from that scan (* or ~)." },
    [3] = { "Average Price Each", "The average price of one of the cheapest units on the auction house (20 by default, "
        .. "Options), without your own listings: an average, not one listing's price (Cheapest at is that).\n\n"
        .. "* = none listed now, the last price seen.\n\n"
        .. "~ = worked out from the other essence form (3 lesser = 1 greater).\n\n"
        .. "^ = held at its calculated ceiling: the scan's average was far over its prices of the last 24 hours.\n\n"
        .. "m = a thin market: the median of the cheapest units, not their average.\n\n"
        .. "Hover the row for what its mark means." },
    [4] = { "Age", "How long ago the price shown was scanned (with * or ~: that price's own scan). Orange = older "
        .. "than twice your rescan setting." },
    [5] = { "Bags", "How many you carry now. AH opens the Salvager Auction window: Sell posts these." },
    [6] = { "Listed", "How many you have on the auction house that are not sold yet, as of the last time the addon "
        .. "read your auctions (the Ledger's Sales view shows when)." },
    [7] = { "Sold", "How many are sold and waiting for their money. The game pays about an hour after the sale. "
        .. "The sale is booked, and these leave the list, when you take that mail." },
    [8] = { "Avg cost each", "What one cost you on average: the price of the gear you disenchanted, shared out over the "
        .. "materials they gave. It covers what you carry and what is listed; units sold, paid or not, are not in it. "
        .. "+2? = 2 more units with no recorded purchase." },
    [9] = { "Calculated break-even", "The lowest price each at which a sale does not lose money: average cost with "
        .. "the 5% auction house cut added." },
    [10] = { "Expected profit each", "What one unit brings if you sell it at the average price now: the price after "
        .. "the 5% cut, minus its average cost. Expected: not sold yet.\n\n+ green: a sale at this price gains. - red: "
        .. "it loses money (the price is below your break-even)." },
    [11] = { "Median sell price ratio", "What one unit really sold for (before the cut) against the Average Price "
        .. "Each when you posted it: the median of your own sales of this material, recent ones weighing more (a sale "
        .. "weighs its units x 0.5^(its age in days / 30)).\n\nGrey with * = few sales: its sales weigh under 5 (each "
        .. "sale 0.5^(its age in days / 30)), so its median can still move a lot. Grey - = no sale of it yet.\n\n"
        .. "The forecast (EDV, deal values, buy limits) uses the price times this ratio; while it has few sales, the "
        .. "forecast blends it with the median of all your sales (and, with none at all, 100%). "
        .. "The material's tooltip has the number of sales and the deposits lost per unit sold." },
    [12] = { "Median time to sell", "How long your posts of it took to sell: from the post to the sale, the median of "
        .. "your own sales of this material, recent ones weighing more (posts made with Salvager; a sale weighs its "
        .. "units x 0.5^(its age in days / 30)).\n\nGrey with * = few sales: its sales weigh under 5, so its median "
        .. "can still move a lot. Grey - = no sale of it yet.\n\nExpected return per day (ER/day %) in the Scan tab's "
        .. "tooltips uses it, blended with the median of all your materials while it has few sales." },
    -- (Which clock, read when the help shows: the Times option, UI.md Data 3.)
    [13] = { "Highest avg at", function() return "The 3 hours of the day when its average price is highest: the time "
        .. "to sell.\n\nFrom its prices of the last 14 days, each against its own day's average, so a price that rose "
        .. "over the days does not count. 3 hours count only with 8 prices on 3 days or more of their own.\n\nGrey \"few "
        .. "data\": fewer than 3 days, or fewer than 12 hours of the day, with a price, or no 3 hours with 8 prices on "
        .. "3 days. Grey \"no clear time\": no 3 hours stand out by 3% or more.\n\nHover the row for how much higher "
        .. "than the day's average, and on how many prices and days in those 3 hours.\n\n" .. ns.TimesNote() end },
    [14] = { "Lowest avg at", function() return "The 3 hours of the day when its average price is lowest: the time to "
        .. "buy.\n\nFrom its prices of the last 14 days, each against its own day's average. 3 hours count only with 8 "
        .. "prices on 3 days or more of their own.\n\nGrey \"few data\": fewer than 3 days, or fewer than 12 hours "
        .. "of the day, with a price, or no 3 hours with 8 prices on 3 days. Grey \"no clear time\": no 3 hours stand "
        .. "out by 3% or more.\n\nHover the row for how much lower than the day's average, and on how many prices and "
        .. "days in those 3 hours.\n\n" .. ns.TimesNote() end },
}

-- (Age grows while it shows: its column is as wide as "00m" with the widest digit, so it does not change width.)
-- `kind` and `formula` (UI.md Words 2): what each value is, and how it is made (the title's hover shows it last).
Materials.COLUMNS = {
    { "Material", 160, kind = "raw" },
    { "Cheapest at", 80, kind = "raw" },
    { "Average Price Each", 80, kind = "average", formula = function() local n = ns.db.settings.priceUnits
        return string.format("the sum of the prices of the cheapest %d units others list (Options, Scanning) / %d; "
            .. "m: their median instead when the dearest of them is over %s x the cheapest. ^: held at a ceiling from "
            .. "its prices of the last 24 hours (3 or more): their median when fewer than %d units are listed, 1.25 x "
            .. "their median otherwise.", n, n, ns.Prices.THIN_SPAN, n) end },
    { "Age", 36, sample = "00m", kind = "raw" },
    { "Bags", 40, kind = "raw" }, { "Listed", 46, kind = "raw" }, { "Sold", 46, kind = "raw" },
    { "Avg cost each", 85, kind = "average", formula = "the purchase prices' shares that went to the units you hold "
        .. "or list / those units (units with no recorded purchase not counted)." },
    { "Calculated break-even", 85, kind = "calculated", formula = "Avg cost each / (1 - 5% cut) = Avg cost each / 0.95, "
        .. "rounded up to the copper." },
    { "Expected profit each", 85, kind = "estimate", formula = "Average Price Each x 0.95 (the 5% cut) - Avg cost each." },
    { "Median sell price ratio", 90, kind = "average", formula = "the weighted median of (price each sold / the "
        .. "Average Price Each when it was posted) over your sales of this material only, each sale weighing its units "
        .. "x 0.5^(its age in whole days / 30)." },
    { "Median time to sell", 80, kind = "average", formula = "the weighted median of (sale time - post time) over your "
        .. "sales of this material only, each sale weighing its units x 0.5^(its age in whole days / 30)." },
    { "Highest avg at", 80, kind = "average", formula = "each price of the last 14 days / the average of its day; of "
        .. "the 3 hours of the day with 8 prices on 3 days or more, the ones whose average of that is highest." },
    { "Lowest avg at", 80, kind = "average", formula = "each price of the last 14 days / the average of its day; of "
        .. "the 3 hours of the day with 8 prices on 3 days or more, the ones whose average of that is lowest." },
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
    local title = mode == "low" and "Lowest avg at" or "Highest avg at"
    local H = ns.History
    local function days(n) return n .. (n == 1 and " day" or " days") end
    if r and r.status == "few" and r.thin then
        return GREY .. "few data|r", nil, string.format("%s: few data (no %d hours of the day with %d prices on %s; "
            .. "%d prices on %s of the last 14 days).", title, H.BEST_WINDOW, H.BEST_MIN_POINTS,
            days(H.BEST_MIN_WINDOW_DAYS), r.points, days(r.days))
    end
    if not r or r.status == "few" then
        return GREY .. "few data|r", nil, string.format("%s: few data (prices on %s of the last 14 days).", title,
            days(r and r.days or 0))
    end
    local pct = math.floor(math.abs(r.diff or 0) * 100 + 0.5)
    local how = string.format("%d%% %s than the day's average", pct, (r.diff or 0) < 0 and "lower" or "higher")
    -- (The window's own prices and days, then all the 14 days': SDD 184.)
    local rests = string.format("%d prices on %s in these %d hours, of %d on %s; %s", r.winPoints, days(r.winDays),
        H.BEST_WINDOW, r.points, days(r.days), ns.TimesName())
    if r.status == "none" then
        return GREY .. "no clear time|r", nil, string.format("%s: no clear time (the best 3 hours, %s, are only %s; %s).",
            title, ns.History.WindowText(r) or "-", how, rests)
    end
    -- (White in its own code: the cell's colour never depends on what its reused font string drew before, a Gear
    -- range that began in red; a time is no signed number, UI.md Tables 7.)
    return WHITE .. ns.History.WindowText(r) .. "|r", r.from,
        string.format("%s %s: %s (%s).", title, ns.History.WindowText(r), how, rests)
end

--- The price cell of an item (UI.md Tables 2, 7, SDD 139): the one mark of ns.PriceMark before the price ("*",
--- "~", white), the price white (a price is no signed number: below the break-even the Profit says it, red
--- with its "-"); `none` (default "-") without a price. Every part has its own colour code: a reused font string never
--- keeps the colour of what it drew before.
function Materials.PriceCell(info, none)
    if not (info and info.p) then return GREY .. (none or "-") .. "|r" end
    local mark = ns.PriceMark(info)
    return WHITE .. (mark or "") .. ns.Money(info.p, "column") .. "|r"
end

--- The age cell: the scan's age, orange when older than twice the rescan setting (`maxAge`), white otherwise.
function Materials.AgeCell(age, maxAge)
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
    if c > 0 then return GREEN .. "+" .. ns.Money(c, "column") .. "|r" end
    if c < 0 then return RED .. ns.Money(c, "column") .. "|r" end
    return WHITE .. ns.Money(0, "column") .. "|r"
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
    -- (No Min disenchants: the main window has none, its Materials tab and that tab's pop-out alike; the user,
    -- 2026-12-02, SDD 171i.)
    for _, m in ipairs(Data.MATERIAL_ORDER) do   -- (the materials' order, UI.md Tables 16)
        local e = ns.db.prices[m.id]
        local info = ns.PriceInfo(m.id)
        local price = info and info.p
        -- Age: of the price shown (the last price seen and the other form's price have their own scan time).
        local age = info and info.t and (time() - info.t) or (e and e.t and (time() - e.t))
        -- Cheapest at: the lowest listing not yours at the last scan (Prices.ReadCommodity's `lo`), a raw price; "-"
        -- when the price shown is not from that scan.
        local cheapest = e and e.lo and not (info and info.src ~= "scan") and e.lo or nil
        local s = ns.db.ledger.stock[m.id]
        local avg = Ledger.AvgCost(ns.db.ledger, m.id)
        local unknown = s and (s.unknown or 0) or 0
        local bags = ns.Post.BagCount(m.id)
        local suggest = bags > 0 and ns.Post.Suggest(m.id) or nil
        local be = Ledger.BreakEven(ns.db.ledger, m.id, ns.Cut())
        -- One mark before the price (ns.PriceMark): "*", "~", "^" or "m"; each part with its own colour.
        local priceText, ageText = Materials.PriceCell(info), Materials.AgeCell(age, maxAge)
        local gain = (price and avg) and (math.floor(price * (1 - ns.Cut()) + 0.5) - math.floor(avg + 0.5)) or 0
        local ratio = ns.SellRatioText(m.id)
        local mine = bags > 0 or listed[m.id] or waiting[m.id] or (s and s.qty > 0) or seen[m.id]
        local highText, highAt, highNote = Materials.BestCell(m.id, "high")
        local lowText, lowAt, lowNote = Materials.BestCell(m.id, "low")
        local notes = { highNote, lowNote }
        local ownRatio, sr = ns.OwnSellRatio(m.id)
        local ownTime, ts = ns.OwnTimeToSell(m.id)
        if (ownRatio and sr.few) or (ownTime and ts.few) then table.insert(notes, 1, ns.FEW_OWN_NOTE) end
        local priceNote = ns.PriceNote(info)
        if priceNote then table.insert(notes, 1, priceNote) end
        local show = not only or mine
        if show then out[#out + 1] = {
            cells = Materials.OwnColours({ ns.MaterialName(m.id), cheapest and ns.Money(cheapest, "column") or "-",
                priceText, ageText, bags > 0 and tostring(bags) or "-",
                listed[m.id] and tostring(listed[m.id]) or "-",
                waiting[m.id] and (WHITE .. waiting[m.id] .. "|r") or "-",
                avg and (ns.Money(avg, "column") .. (unknown > 0 and " |cff808080+" .. unknown .. "?|r" or ""))
                    or (unknown > 0 and "|cff808080unknown|r" or "-"),
                be and ns.Money(be, "column") or "-",
                (price and avg) and Materials.ProfitCell(gain) or "-",
                ratio, ns.TimeToSellText(m.id), highText, lowText }),
            -- (The price sorts by its copper whatever its mark; the two time columns by the
            -- window's start hour; "few data" and "no clear time" last.)
            sort = { [2] = cheapest or false, [3] = price or false,
                [4] = age or false,
                [13] = highAt or false, [14] = lowAt or false },
            itemID = m.id, ah = true, canPost = bags > 0, suggest = suggest,
            -- (What a "*" in the row means, and the best times, on its hover.)
            notes = notes,
        } end
    end
    if #out == 0 then
        out[1] = { cells = { "|cff808080No material with your data yet. Untick \"Only materials with my data\" to see "
            .. "all.|r" } }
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

--- The "Scan materials" button (the tab's footer and the window's each have one).
function Materials.ScanAllButton(parent)
    return scanButton(W.Button(parent, "Scan materials", 115, function() ns.Prices.Scan() end,
        "Searches each disenchanting material once (about 20 seconds) and stores its price."), false)
end

--- The status at the left of the footer (the tab's and the window's): the material scan's progress, or why nothing
--- can run; "" otherwise.
function Materials.StatusText()
    if ns.Prices.scanning then return string.format("Scanning %d/%d", ns.Prices.done, ns.Prices.total) end
    return ns.Queue.open and "" or "Auction house closed: posting, buying and scans need it open"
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
        "Cheapest at: the price of the cheapest unit others list, at the last scan.",
        string.format("Average Price Each: the average of the cheapest %d units on the auction house, without your own.",
            ns.db.settings.priceUnits),
        "* before a price: none is listed now, so it is the last price seen.",
        "~ before a price: worked out from the other essence form (3 lesser = 1 greater).",
        "Bags: how many you carry. Listed: on the auction house, not sold. Sold: sold, money on its way.",
        "Avg cost each: what one cost you on average. \"unknown\" or \"+2?\": units with no recorded purchase (/salv stock sets them).",
        "Calculated break-even: the lowest price each at which a sale does not lose money (Avg cost each / 0.95).",
        "Median sell price ratio, Median time to sell: the weighted medians of your sales.",
        "Highest avg at / Lowest avg at: the 3 hours of the day when its average price is highest (sell then) or lowest (buy then), "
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
    return string.format("The lowest listing is %s. Your calculated break-even (Avg cost each / 0.95) is %s. Posting "
        .. "now loses a calculated %s each (break-even - your price).", sug.lowest and ns.Money(sug.lowest, "raw")
        or "not known", ns.Money(sug.breakEven, "calculated"), ns.Money(sug.breakEven - sug.price, "calculated"))
end

--- A row's Sell or Buy button: `tab` "sell" (the Materials tab and window) or "buy" (the Arcane Salvager tab). On,
--- its text, its tooltip, and the reason when it is off (UI.md Actions 3; BUG-08: "..." while its price loads).
--- The text is the tab the click opens.
Materials.ACTION_TITLE = "Auction"   -- (the column of the Sell and Buy buttons: a noun, UI.md Words 3)
function Materials.AhState(itemID, tab)
    tab = tab == "buy" and "buy" or "sell"
    local word = tab == "sell" and "Sell" or "Buy"
    local on, tip, reason = ns.Auction.ButtonState(itemID, tab)
    if not on then return false, word, tip, reason end
    if ns.Post.loading[itemID] then
        return false, "...", tip, "Its price is being searched: the button is back the moment the auction house answers."
    end
    return true, word, tip, reason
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
    -- (Its title band as its titles wrap, SDD 159: list.onHeadChanged draws the window again when it changes.)
    -- (And the table's bottom border, which the rows end over: Widgets.List's `edge`.)
    local head = (tonumber(rawget(list, "headHeight")) or ROW_H) + (tonumber(rawget(list, "edge")) or 0)
    local fit = math.max(1, math.min(#rows, math.floor((room - TOP - BOTTOM - head) / ROW_H)))
    f:SetHeight(TOP + ROW_H * fit + head + BOTTOM)
    list:SetSource(#rows, function(i) return rows[i] end)
    dataOnly:SetChecked(ns.db.settings.materialsDataOnly)
    status:SetText(Materials.StatusText())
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
    footer:AddRight(Materials.ScanAllButton(footer), 115)
    footer:AddRight(Materials.ScanOwnedButton(footer), 96)
    status = W.Label(footer, "", "GameFontHighlightSmall")
    footer:Add(status, 300)
    status:SetPoint("RIGHT", footer, "RIGHT", -230, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    Materials.bars = { filters = filters, footer = footer }   -- (the specs read them)
    list = W.List(f, { rowHeight = ROW_H, actionWidth = 96, actionTitle = Materials.ACTION_TITLE })
    list.onHeadChanged = function() Materials.Refresh() end
    -- The Sell button says which tab it opens, or why it is off (UI.md Actions 3).
    for _, row in ipairs(list.rows) do
        local b = rawget(row, "action")
        if b then
            b:SetMotionScriptsWhileDisabled(true)
            b:HookScript("OnEnter", function(self)
                local a = row.data and row.data.action
                if not (a and (a.tip or a.reason)) then return end
                W.TipOwner(self, "ANCHOR_LEFT")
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
