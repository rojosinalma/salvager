-- Salvager: the main window: the Scan, Materials, Arcane Salvager and Limits tabs, the scan settings, and the footer.
local _, ns = ...

local W = ns.Widgets

local UI = { view = "deals", offset = 0 }   -- (view "deals": the Gear tab)
ns.UI = UI
-- An unusually high average return (UI.HighReturn): the orange tint of its row; [2] on a light stripe under a
-- heading (UI.md Tables 21): lighter and fainter, so it does not read brown.
UI.HIGH_TINT = { { 1, 0.5, 0.15, 0.16 }, { 1, 0.72, 0.4, 0.09 } }

local MAX_ROWS, ROW_H = 40, 24
local MAX_COLS = 15
-- (940: the footer's row holds the window buttons, the gold, the bag space, Play, Stop and Buy Top, SDD 101a.)
local WIDTH, HEIGHT = 940, 560
local MIN_W, MIN_H = 940, 470
local LIST_MARGIN = 10 + 2 + 20 + 10   -- the window's width less the list's (inset and list anchors, below)
-- Under the title bar: the tabs (24 to 54 px), then the view: the Gear view's settings block, or the Materials
-- view's filter row; the list under it. The footer: two lines of text and the row of buttons (UI.md Controls 1).
local TABS_TOP, SETTINGS_TOP, SETTINGS_H, FILTERS_TOP, LIST_BOTTOM = 24, 58, 140, 58, 68
local SALV_ALL_H = 6   -- the Arcane Salvager tab: from the items' table to Craft Cost
local ROWS = 15          -- rows that fit now (set from the list height)
local CLASS_NAME = { [2] = "Weapon", [4] = "Armor" }

local VIEWS = {
    deals = {
        id = "deals",   -- the column set: the columns hidden with the chooser are saved under it
        icon = true,
        -- Its group headings ("Gear xN") look like its other rows: no dark strip, no rule, their numbers in their
        -- colours (the user, 2026-12-01; UI.md Tables 21). Every other table keeps the dim headings.
        plainHeads = true,
        indent = 46,
        actionTitle = "Buy",
        -- (Loss chance before Avg return: the risk next to the profit range, the user, 2026-11-28.)
        -- (Item level right after the gear's name, as in every table of gear: UI.md Tables 30.)
        header = { "Gear", "Item level", "Type", "Purchase price (PP)", "Expected profit (EP)", "Estimated loss risk",
            "Expected return (ER %)" },
        -- What each value is, and how it is made (UI.md Words 2): the title's hover shows the formula last.
        kinds = { "raw", "raw", "raw", "raw", "estimate", "estimate", "estimate" },
        formulas = {
            [5] = "EP = EDV - PP. Each outcome of one disenchant: its units x the material's average price each x its "
                .. "median sell price ratio x 0.95 (the cut), less the deposits lost per unit sold; the average weighs "
                .. "every outcome by its chance (your results and the game's rates); pessimistic and optimistic: the "
                .. "values 9 in 10 and 1 in 10 disenchants reach.",
            [6] = "the sum of the chances of the outcomes whose value (as in EP) is under PP.",
            [7] = "EP (average) / PP x 100.",
        },
        subs = { [5] = "low - avg - high" },   -- (a title's second line, grey: the range's parts, SDD 153)
        sortable = { [5] = "profit", [7] = "return" },
        -- Shown when the mouse is over a column's title.
        help = {
            [4] = { "Purchase price (PP)", "What this auction costs: its buyout. \"!\" after it, on an orange row: an unusually "
                .. "high average "
                .. "return (from the percent set in the options): check the gear before you buy." },
            [5] = { "Expected profit (EP): pessimistic - average - optimistic", "What one disenchant of this gear is "
                .. "expected to make against its purchase price (PP). One disenchant gives whole units of one material, so there "
                    .. "are three numbers: pessimistic "
                .. "(9 in 10 disenchants give this or more), the average over many pieces, and optimistic (1 in 10 "
                .. "gives this or more). Each is a material's value at the scanned price times its sell price ratio, "
                .. "after the 5% auction house cut, less the deposits you lose per unit sold. Green: a gain, red: a "
                .. "loss. A grey \"?\" after the optimistic one: not proven on Forever.\n\n"
                .. "Hover a value for every outcome of one disenchant. The average is over many pieces; one disenchant "
                .. "gives one of the outcomes.\n\nClick to list the deals by the average profit." },
            [6] = { "Estimated loss risk", "The chance that ONE disenchant of this gear is worth less than its buyout, after the cut.\n\n"
                .. "Example: you pay 10s 00c for a piece of gear. 3 times out of 4 it gives dust worth 5s 00c: you lose 5s 00c. 1 time "
                .. "out of 4 it gives an essence worth 30s 00c: you gain 20s 00c. Loss risk is 75%. Over many pieces you still "
                .. "gain: the average is 11s 25c per piece, so 1s 25c of profit each.\n\n"
                .. "Green: under 30%. Yellow: 30% or more. Red: 60% or more.\n\n"
                .. "A high Loss risk with a good average profit needs many pieces before the average shows. A low "
                .. "Loss risk is safe even for a few pieces." },
            [7] = { "Expected return (ER %)", "EP / PP: the average expected profit as a share of the purchase price: "
                .. "what each gold you pay brings back on top, "
                .. "on average over many pieces. When your gold is what limits you, buy the highest first.\n\n"
                .. "Click to list the deals by the average return." },
        },
        cols = { { 205 }, { 34 }, { 46 }, { 80 }, { 240 },
            { 54 }, { 44 } },
    },
    materials = {
        id = "materials",   -- (the same set as the Materials window's list: one choice for both)
        icon = true,
        titleOverIcon = true,   -- (its help is at the filter row's right end, as in the Materials window)
        actionTitle = "Auction",   -- (its Sell buttons, the Salvager Auction window, SDD 132g; as Materials.ACTION_TITLE)
        ahTab = "sell",
        -- (Titles, widths, kinds and formulas: Materials.COLUMNS, one definition for the tab and the window.)
        header = {}, cols = {}, kinds = {}, formulas = {},
        help = "materials",                        -- (the titles' help is Materials.HELP)
    },
    -- The Arcane Salvager tab (SalvagerTab.lua, SDD 131c): its items' table here, its statement under it.
    salvager = {
        id = "salvager",
        icon = true,
        actionTitle = "Auction",   -- (its Buy buttons, the Salvager Auction window, SDD 132g)
        ahTab = "buy",
        header = ns.SalvagerTab.HEADER,
        cols = ns.SalvagerTab.COLS,
        samples = ns.SalvagerTab.SAMPLES,
        help = ns.SalvagerTab.HELP,
        kinds = ns.SalvagerTab.KINDS,
        formulas = ns.SalvagerTab.FORMULAS,
    },
    -- The Limits tab (SDD 158): not this window's own table but the Limits table (LimitsWindow.lua, `P.limits`), as
    -- in its pop-out. No columns here: the window's own list hides on it.
    limits = { header = {}, cols = {} },
}

for i, col in ipairs(ns.Materials.COLUMNS) do
    local m = VIEWS.materials
    m.header[i], m.cols[i], m.kinds[i], m.formulas[i] = col[1], { col[2] }, col.kind, col.formula
end

--- A view's columns as definitions (title, kind, formula, help): what the value-kind check (Widgets.KindProblem) and
--- the titles' hover read.
function UI.ViewDefs(view)
    local out = {}
    local help = view.help == "materials" and ns.Materials.HELP or view.help
    for i, title in ipairs(view.header or {}) do
        out[i] = { title, kind = view.kinds and view.kinds[i], formula = view.formulas and view.formulas[i],
            help = type(help) == "table" and help[i] or nil }
    end
    return out
end

-- The tabs in their order (the row of tabs and its pop-outs): Limits a tab again after Arcane Salvager (SDD 158).
UI.TABS = { { "deals", "Scan" }, { "materials", "Materials" }, { "salvager", "Arcane Salvager" }, { "limits", "Limits" } }

local f, rows, headers, status, footer, playButton, tabs =
    nil, {}, {}, nil, nil, nil, {}
local cautious, materialsOnly, scanOwned, gold, maxChecks
local helpButton
local headerHelp, subTexts = {}, {}
local columnsButton, columnsView   -- the column chooser, and the view its menu was filled for
local actionHeader
local REFRESH_GAP, lastRefresh, refreshQueued = 0.25, 0, false
local spinner, bigSpinner, bigSpinnerText
local buyTop, topItem, footer2, bags
local P = {}   -- the window's rows and panels: footerBar, tabBar, settingsBox, materialsBar, inset

------------------------------------------------------------------ rows per view

local function dealName(d)
    return (d.link and d.link:match("%[(.-)%]")) or (ns.GetItemInfo(d.itemID)) or ("gear " .. d.itemID)
end

-- The average profit and return, with their sign: green when they gain, red when they lose (UI.md Tables 7).
local GREY, GREEN, RED, ORANGE = "|cff808080", "|cff40ff40", "|cffff4040", "|cffff8040"
local function driverColor(_, gain) return gain and GREEN or RED end
local function byReturn() return ns.db.settings.dealSort == "return" end
local function profitText(d)
    return driverColor(not byReturn(), d.profit >= 0) .. (d.profit >= 0 and "+" or "-") .. ns.Money(math.abs(d.profit), "column")
        .. "|r"
end
local function returnText(d)
    local r = ns.Scanner.Return(d)
    return string.format("%s%+d%%|r", driverColor(byReturn(), r >= 0), math.floor(r * 100 + 0.5))
end
UI.ProfitText, UI.ReturnText = profitText, returnText

--- The deal's profit range: pessimistic - average - optimistic (SDD 116).
local function rangeText(d)
    local sp = d.spread
    return ns.RangeText(d.low and d.low - d.buyout, d.profit, d.high and d.high - d.buyout, sp and sp.unproven)
end
UI.RangeText = rangeText
UI.VIEWS = VIEWS   -- (the specs read the views: their columns and title lines)

--- Is the deal's average return unusually high (Options, "Highlight returns from (%)"; 0 = off)? SDD 116.
function UI.HighReturn(d)
    local from = tonumber(ns.db.settings.highlightReturn) or 0
    return from > 0 and d ~= nil and ns.Scanner.Return(d) >= from / 100
end
UI.HIGH_HELP = "Unusually high return (%d%% or more): check the gear, its item level and the rule behind its value "
    .. "before you buy (see the outcomes)."
local function highHelp() return string.format(UI.HIGH_HELP, tonumber(ns.db.settings.highlightReturn) or 0) end

--- The values a Gear row sorts by: the name's text, then numbers (the range by its average, UI.md Tables 1). A group
--- of auctions sorts by its best one (as the scan's order does).
local function dealSort(d)
    return { nil, d.ilvl, nil, d.buyout, d.profit, d.lose, ns.Scanner.Return(d) }
end
local function dealCells(d, label)
    return { label, tostring(d.ilvl or ""), CLASS_NAME[d.classID or ns.ClassOf(d.itemID)] or "",
        ns.Money(d.buyout, "column") .. (UI.HighReturn(d) and (" " .. ORANGE .. "!|r") or ""), rangeText(d), ns.LoseText(d.lose),
        returnText(d) }
end

--- The Gear tab's rows: auctions grouped by the gear's name, best profit first. A group with more than one auction
--- is a heading row (its numbers: the cheapest one) that opens and closes (ns.HeadingToggle, remembered; it starts
--- closed) to show each auction.
local function dealRows()
    local groups, order = {}, {}
    for _, d in ipairs(ns.Scanner.deals) do
        local name = dealName(d)
        local g = groups[name]
        if not g then
            g = { name = name, deals = {} }
            groups[name] = g
            order[#order + 1] = g
        end
        g.deals[#g.deals + 1] = d
    end
    for _, g in ipairs(order) do
        table.sort(g.deals, function(a, b) return a.buyout < b.buyout end)
        for _, d in ipairs(g.deals) do if not g.best or ns.Scanner.Better(d, g.best) then g.best = d end end
    end
    table.sort(order, function(a, b) return ns.Scanner.Better(a.best, b.best) end)
    local out = {}
    for _, g in ipairs(order) do
        -- The row's numbers are those of the auction its Buy button buys: the cheapest not being bought.
        local first = ns.Scanner.Cheapest(g.deals) or g.deals[1]
        if #g.deals == 1 then
            out[#out + 1] = { cells = dealCells(first, first.link or g.name), link = first.link, itemID = first.itemID,
                deal = first, high = UI.HighReturn(first), sort = dealSort(first) }
        else
            -- (A heading takes the highlight when any auction under it has it.)
            local high = false
            for _, d in ipairs(g.deals) do high = high or UI.HighReturn(d) end
            local head = { cells = dealCells(first, (first.link or g.name) .. " |cffffd100x" .. #g.deals .. "|r"),
                link = first.link, itemID = first.itemID, group = g, high = high, sort = dealSort(g.best) }
            out[#out + 1] = head
            if ns.HeadingToggle(head, ns.GroupState("main.gear"), g.name, function() UI.Refresh() end, true) then
                for _, d in ipairs(g.deals) do
                    out[#out + 1] = { cells = dealCells(d, d.link or g.name), link = d.link, itemID = d.itemID, indent = 22,
                        deal = d, child = true, high = UI.HighReturn(d), sort = dealSort(d) }
                end
            end
        end
    end
    return out
end

-- The Scan List keeps its width while a scan runs (the user, 2026-12-01: "The scan tab should not resize when the
-- scan is running, calculate column width to make it so"): each column is as wide as the widest text it can hold,
-- measured, whatever rows the scan has found so far, and with none.
UI.SCAN_WIDEST = {
    name = "[Glimmering Mail Shoulderpads of the Monkey] x99",   -- the room of the Gear column: a long name and a count
    goldDigits = 4,     -- purchase prices and profits up to 9999g 99s 99c
    levelDigits = 3,    -- item levels
    returnDigits = 4,   -- returns up to +9999%
}
local scanSamples, scanSamplesDigit
--- The widest text of each Scan List column (Widgets.FitColumns, `fixed`), in the client's widest digit; nil where
--- the client cannot measure text yet.
local function dealSamples()
    local digit = W.WidestDigits("0")
    if not digit then return nil end
    if scanSamples and scanSamplesDigit == digit then return scanSamples end
    local S = UI.SCAN_WIDEST
    -- (Money of the most digits, then each digit made the widest one: a number of the widest digit itself is 0 where
    -- that digit is "0", as in the game's font. The coin icons' and colours' escapes keep their own digits.)
    local money = tonumber(("1"):rep(S.goldDigits + 4))
    local function widest(text)
        local kept = {}
        local function keep(m)
            kept[#kept + 1] = m
            return "\1" .. ("\3"):rep(#kept) .. "\2"
        end
        text = text:gsub("|T.-|t", keep):gsub("|c%x%x%x%x%x%x%x%x", keep)
        text = text:gsub("%d", digit)
        return (text:gsub("\1(\3+)\2", function(n) return kept[#n] end))
    end
    local types = {}
    for _, name in pairs(CLASS_NAME) do types[#types + 1] = name end
    table.sort(types)
    scanSamples = {
        S.name,
        digit:rep(S.levelDigits),
        table.concat(types, "\n"),   -- (a text of more lines measures as its widest line)
        widest(ns.Money(money, "column")) .. " " .. ORANGE .. "!|r",
        widest(ns.SignedProfit(money)) .. GREY .. "?|r\n" .. widest(ns.SignedProfit(-money)) .. GREY .. "?|r",
        digit:rep(3) .. "%",
        "+" .. digit:rep(S.returnDigits) .. "%",
        fixed = true,
    }
    scanSamplesDigit = digit
    return scanSamples
end
UI.DealSamples = dealSamples   -- (the specs read them)

UI.MAX_LOSS_HELP = "Hides gear whose Estimated loss risk is above this percent, armor and weapons alike. "
    .. "Empty, 0 or 100 = off: all gear shows.\n\n"
    .. "Estimated loss risk is the chance that ONE disenchant of the gear is worth less than its buyout, after the cut: "
    .. "the sum of the chances of the outcomes worth less than the purchase price.\n\n"
    .. "Hidden gear is not in the Scan List, and Buy Top never buys it: Buy Top takes the best of the gear that "
    .. "shows. The footer says how many deals it hides now. A higher number, or an empty box, shows them again."

local SOURCES = { deals = dealRows, materials = function() return ns.Materials.Rows() end,
    salvager = function() return ns.SalvagerTab.Rows() end,
    limits = function() return ns.LimitsWindow.Rows() end }   -- (the Limits tab's table, LimitsWindow.lua)

local sortOf   -- (below: the column a view is sorted by)

--- The rows sorted by the column picked (Widgets.SortRows): the Gear tab's groups each with their auctions under
--- them (the group by its own numbers, the auctions inside it sorted too).
local function sorted(name, data)
    if not VIEWS[name] then return data end
    local i, desc = sortOf(VIEWS[name])
    if not i or #data < 2 then return data end
    if name ~= "deals" then return W.SortRows(data, i, desc) end
    local units = {}
    for _, r in ipairs(data) do
        if r.child and #units > 0 then table.insert(units[#units].kids, r)
        else units[#units + 1] = { cells = r.cells, sort = r.sort, row = r, kids = {} } end
    end
    local out = {}
    for _, u in ipairs(W.SortRows(units, i, desc)) do
        out[#out + 1] = u.row
        for _, k in ipairs(W.SortRows(u.kids, i, desc)) do out[#out + 1] = k end
    end
    return out
end
local unsorted = SOURCES
SOURCES = {}
for name, fn in pairs(unsorted) do SOURCES[name] = function() return sorted(name, fn()) end end
UI.Unsorted = function(name) return unsorted[name]() end

--- The rows of a tab of the main window, or of the Limits window (for the tests).
function UI.Rows(view) return SOURCES[view]() end

------------------------------------------------------------------ drawing

local statusText

--- Shows the status text. `changed` = only when the text changed (each tick while Play runs: the Live countdown).
function UI.SetStatus(changed)
    if not status then return end
    local text = statusText()
    if changed and text == status:GetText() then return end
    status:SetText(text)
    -- As wide as its text (never cut): the footer's texts wrap in what it leaves (UI.layoutFooter).
    local before = tonumber((status:GetWidth())) or 0
    local sw = tonumber((status:GetStringWidth())) or 0
    status:SetWidth(math.max(1, sw + 2))
    -- (A tick's new width: the footer's texts wrap again; the list is drawn again only when its bottom moves.)
    if changed and math.abs(before - (sw + 2)) >= 1 and UI.reflowFooter then UI.reflowFooter() end
end

function statusText()
    -- (The Materials tab's status is the Materials window's: the tab looks as its pop-out.)
    if UI.view == "materials" then return ns.Materials.StatusText() end
    local parts = {}
    if ns.Prices.scanning then parts[#parts + 1] = string.format("Materials %d/%d", ns.Prices.done, ns.Prices.total) end
    local s = ns.Scanner
    if s.state == "browsing" then
        parts[#parts + 1] = string.format("Browsing %s (%d gear listings)", s.passName or "", s.browsed)
    elseif s.state == "checking" then parts[#parts + 1] = string.format("Checking %d/%d", s.checked, s.toCheck)
    elseif s.state == "looking" or s.state == "searching" then parts[#parts + 1] = ns.Live.Status()
    elseif ns.scanBothPending and not ns.Prices.scanning then parts[#parts + 1] = "Starting gear scan"
    elseif s.state == "idle" and not ns.Prices.scanning and ns.Live.Status() then parts[#parts + 1] = ns.Live.Status()
    end
    if s.paused then table.insert(parts, 1, "|cffffd100Paused|r") end
    -- While Play scans in the background: how many auctions can be bought now (ForeverForge Auction's count, SDD 145).
    -- ("Live: 12 deals waiting" says it already.)
    if s.auto and UI.view == "deals" and not (ns.Live.Waiting() and s.state == "idle") then
        local n = 0
        for _, d in ipairs(s.deals) do if not d.pending then n = n + 1 end end
        if n > 0 then parts[#parts + 1] = string.format("%d ready to buy", n) end
    end
    if #parts == 0 then parts[1] = ns.Queue.open and (s.auto and "Waiting for the next scan" or "Ready")
        or "Auction house closed" end
    return table.concat(parts, "  ·  ")
end

--- The two lines under the list: what the last scan found, then the gear closest to its limit.
--- (What the columns mean is behind the "?" button.)
local function footerText()
    if UI.view == "deals" then
        local sum = ns.Scanner.summary
        local text, closest = string.format("%d deals.", #ns.Scanner.deals), ""
        if sum then
            text = text .. string.format(" Last scan: %d gear listings in %.0fs, %d under their limit.", sum.browsed,
                sum.seconds or 0, sum.candidates)
            if (sum.levelOut or 0) > 0 then
                text = text .. string.format(" %d outside your level filter.", sum.levelOut)
            end
            if (sum.underMin or 0) > 0 then
                text = text .. string.format(" %d under your min price.", sum.underMin)
            end
            if (sum.learning or 0) > 0 then
                text = text .. string.format(" %d skipped while their item level loads (next scan has them).", sum.learning)
            end
            if sum.best then
                local b = sum.best
                local room = b.room or (b.margin or 0)
                closest = string.format("Closest: %s at %s, calculated buy limit %s (calculated difference %s).",
                    (ns.GetItemInfo(b.itemID)) or ("gear " .. b.itemID), ns.Money(b.price, "raw"),
                    ns.Money(b.limit or b.value, "calculated"), room >= 0 and (ns.Money(room, "calculated") .. " under it")
                        or (ns.Money(-room, "calculated") .. " over it"))
            end
        else
            text = text .. " No gear scan yet: click Play, or Scan once: Both."
        end
        -- A filter that hides rows shows it (UI.md Controls 5): Max loss risk, with how many it hides now.
        local maxLoss = ns.MaxLossRisk()
        if maxLoss then
            local n = ns.Scanner.HiddenByRisk()
            text = text .. string.format(" |cffff8040Max loss risk %d%% is on: %d %s hidden, Buy Top skips %s.|r", maxLoss, n,
                n == 1 and "deal is" or "deals are", n == 1 and "it" or "them")
        end
        -- A limit that hides gear says so, most of all when the list is empty (per gear type, SDD 163).
        for _, kind in ipairs({ "armor", "weapons" }) do
            local t = ns.TypeFilter(kind)
            if t.on and t.maxPrice > 0 then
                text = text .. string.format(" |cffff8040Max price %s is on for %s: dearer gear is never listed.|r",
                    ns.Money(t.maxPrice, "raw"), kind)
            end
            if t.on and t.minPrice > 0 then
                text = text .. string.format(" |cffff8040Min price %s is on for %s: cheaper gear is never listed.|r",
                    ns.Money(t.minPrice, "raw"), kind)
            end
        end
        return text, closest
    end
    return "", ""
end

--- Which of two auctions "Buy Top" buys first: the active sort's number (Expected profit or Return), then the
--- other one, then the lower buyout, then the auction ID (so the pick is stable).
local function topBetter(a, b)
    local pa, pb, ra, rb = a.profit, b.profit, ns.Scanner.Return(a), ns.Scanner.Return(b)
    if ns.db.settings.dealSort == "return" then pa, pb, ra, rb = ra, rb, pa, pb end
    if pa ~= pb then return pa > pb end
    if ra ~= rb then return ra > rb end
    if a.buyout ~= b.buyout then return a.buyout < b.buyout end
    return (a.auctionID or 0) < (b.auctionID or 0)
end

--- The auction the "Buy Top" button buys: of every auction in the Gear tab not being bought already, the
--- one with the best number of the active sort (`topBetter`), whatever its row. When the gold is short for that
--- one, the best one the gold covers.
--- @return table|nil deal, string|nil why, table|nil skipped  (why: the reason there is none, for the button's
--- tooltip; skipped: the best auction, left out for the gold)
local function topDeal()
    if not ns.Queue.open then return nil, "Open the auction house first." end
    if #ns.Scanner.deals == 0 then
        if not ns.Scanner.summary then return nil, "No gear scan yet: click Play, or Scan once: Gear." end
        return nil, "The Scan List is empty: the next scan fills it."
    end
    local money = GetMoney() or 0
    local best, affordable
    for _, d in ipairs(ns.Scanner.deals) do
        -- A click that waits for the auction house, or its "Buy now", comes first: the next click is for it.
        if (d.wait or d.buyNow) and not d.pending then return d end
    end
    for _, d in ipairs(ns.Scanner.deals) do
        if not d.pending then
            if not best or topBetter(d, best) then best = d end
            if d.buyout <= money and (not affordable or topBetter(d, affordable)) then affordable = d end
        end
    end
    if not best then return nil, "Every auction in the list is being bought already." end
    if not affordable then
        return nil, string.format("Not enough gold for %s (%s).", dealName(best), ns.Money(best.buyout, "raw"))
    end
    return affordable, nil, affordable ~= best and best or nil
end
UI.TopDeal = topDeal

--- What the list's columns and marks mean, one line each (for the "?" button).
local function helpLines()
    if UI.view == "materials" then return ns.Materials.HelpLines() end
    if UI.view == "salvager" then return ns.SalvagerTab.HelpLines() end
    local cut = math.floor(ns.Cut() * 100 + 0.5) .. "%"
    local by = ns.db.settings.dealSort == "return" and "the expected return" or "the expected profit"
    return {
                "A click on a title sorts the list by it (the arrow), again the other way round. Each scan checks the gear by "
            .. by .. " (a click on Expected profit or Expected return picks it), and Buy Top buys in that order.",
        "Arcane Salvager (Scan settings): ticked, the gear is valued with the Salvager's bonus.",
        "The other windows open from the mini panel (Shift + click the minimap button shows or hides it); the gear "
            .. "icon in the title bar opens the options.",
        "One disenchant gives whole units of one material: hover the profit for every outcome and its chance.",
        "Expected profit (EP): pessimistic (9 in 10 give this or more) - average (over many pieces) - optimistic "
            .. "(1 in 10), against the purchase price (PP), "
            .. "after the " .. cut .. " cut.",
        "A grey ? after the optimistic profit: that outcome rests on a rule not measured on Forever.",
        "Expected return (ER %): EP / PP, the average expected profit as a share of the purchase price.",
        "Loss risk: the chance that one disenchant is worth less than its purchase price.",
        "An orange row with ! after its buyout: an unusually high average return. Check it before you buy.",
        "A name with x3 stands for three auctions of the same gear. Its numbers and its Buy are for the cheapest one.",
        "Click such a row to open or close it (the arrow shows which); it stays as you left it.",
        "Click an auction's row to see its Gear details: every outcome of one disenchant, your history with it.",
        "Buy needs one click per auction. After a purchase that gear is searched again.",
        "Buy stays on while the scan runs. After a click it is off once, until your purchase is answered, and then on "
            .. "again.",
        "A click in the moment the auction house still answers a request of the scan sends nothing (the game would lose "
            .. "the purchase): Buy shows ... for that moment, the scan waits, and your next click buys.",
        "A click on a gear's row (or on the gear above Buy Top) stops the auto scan and searches that gear again. Play "
            .. "continues the scan.",
        string.format("Each scan searches and shows the top %d gear candidates, the best by the sort first (Show top, in the "
            .. "Scan settings).",
            ns.db.settings.maxChecks),
        "Hover a column title for more about that column.",
    }
end

--- Column widths: the first column takes the room the window has over its default width.
--- Every column is as wide as its widest text (title or cell), and no wider. The columns with input
--- boxes keep the width of their boxes. Where the client cannot measure text, the widths given are used
--- and the first column takes the room the window has over its default width.
--- A title as it shows: the one the list is ordered by has the arrow (so the column is measured with it).
-- (Every column sorts by a click, Widgets.SortRows, the order saved per view: "main.deals", and the Materials list's
-- "materials" shared with the Materials window. With none saved, the Gear tab is in the order of the scan's sort,
-- dealSort: the average profit or the average return, highest first.)
function sortOf(view)
    local st = W.SortState(view.id == "deals" and "main.deals" or view.id)
    local cols = {}
    for i, t in ipairs(view.header) do cols[i] = { t } end
    local i = st and W.SortColumn(cols, st)
    if i then return i, st.desc and true or false end
    if view.sortable then
        for c, key in pairs(view.sortable) do if key == ns.db.settings.dealSort then return c, true end end
    end
    return nil
end
UI.SortOf = function(name) return sortOf(VIEWS[name]) end
UI.SortOfView = sortOf
local function shownTitle(view, i, title)
    local by, desc = sortOf(view)
    return W.SortTitle(title, i, by, desc)
end

--- Does column i of a view show? The first always does; the others unless hidden with the chooser.
local function colShown(view, i)
    return i == 1 or not view.id or W.ColumnShown(view.id, view.header[i])
end

-- The space after column i of a view: the next shown column's text NORMAL_GAP from its own (Widgets.ColumnGap);
-- 0 after the last one.
local function gapAfter(view, i)
    for n = i + 1, #view.cols do
        if colShown(view, n) then return W.ColumnGap(W.ColumnJustify(i), W.ColumnJustify(n)) end
    end
    return 0
end

local function widths(view, data)
    if #view.cols == 0 then UI.textNeed = nil return {} end   -- (the Limits tab: its table is its own)
    local cols, shown = {}, {}
    for i, title in ipairs(view.header) do
        cols[i] = { title, sub = view.subs and view.subs[i] }
        shown[i] = colShown(view, i)
    end
    -- (A column of live values is as wide as its widest possible value: the Materials tab's Age.)
    local samples = view.samples
    if view.id == "deals" then samples = dealSamples() end
    if view.help == "materials" then
        samples = {}
        for i, col in ipairs(ns.Materials.COLUMNS) do samples[i] = col.sample end
    end
    local need, text
    -- The titles by the one rule (Widgets.TitleLayout, SDD 159): wrapped to their values, the abbreviation under them.
    if data then
        local by, desc = sortOf(view)
        local titles, subs, lines
        need, text, titles, subs, lines = W.FitTitled(cols, #data, function(r) return data[r].cells end, samples, by,
            desc, shown)
        view.shownTitles, view.shownSubs, view.titleLines = titles, subs, lines or 1
    end
    UI.textNeed = text   -- (the widest text of each column in the data: the self-check places it in the box)
    local w = {}
    if need then
        for i = 1, #view.cols do w[i] = need[i] end
        -- The width authority (SDD 120): every column its text's width, COL_GAP apart; the first column takes only
        -- what the window has over that (a window its controls make wider), so the buttons' column ends at the
        -- list's right edge (UI.md Tables 2).
        local used = view.indent or (view.icon and 30 or 4)
        for i = 1, #view.cols do if colShown(view, i) then used = used + w[i] + gapAfter(view, i) end end
        if view.actionTitle then used = used + 22 + 64 end   -- (the warning sign and the button, as `layout` puts them)
        -- (Its width as its anchors give it now: GetWidth() lags the window for a frame, Widgets.SettledWidth.)
        local room = UI.list and W.SettledWidth(UI.list) or 0
        UI.tableNeed = used   -- (the list's width that shows every column in full: the window widens to it)
        if room > used + 4 then
            w[1] = w[1] + math.floor(room - used - 4)
        elseif room > 0 and used + 4 > room then
            -- Narrower than its columns (the screen is too small): the first column gives way, down to 90 px, and its
            -- text ends with "..." (the full name on hover).
            w[1] = math.max(90, w[1] - math.ceil(used + 4 - room))
        end
        return w
    end
    local extra = math.max(0, math.floor((f:GetWidth() or WIDTH) - WIDTH))
    for i, col in ipairs(view.cols) do w[i] = col[1] + (i == 1 and extra or 0) end
    return w
end

local groupTitles, dividers, titleBand = {}, {}, nil

--- The room a view takes over its column titles: one more row for titles over groups of columns.
local function topOf(view) return view.groupHeader and ROW_H or 0 end
--- The room a title's second line adds under the titles (a view with `subs`, SDD 153).
local function subOf(view)
    local any = false
    for i in pairs(view.shownSubs or view.subs or {}) do if colShown(view, i) then any = true end end
    return (any and W.SUB_H or 0) + ((view.titleLines or 1) - 1) * W.TITLE_LINE_H
end
UI.HeadExtra = subOf   -- (the title band's room over one line: the Arcane Salvager tab sizes its items' table by it)


-- The indent of a row under a heading in the main window's table: one step, the arrow's 14 px and 4 (UI.md Tables 27).
UI.CHILD_STEP = 18

local function layout(view, data)
    local x = view.indent or (view.icon and 30 or 4)
    UI.cellX1 = x   -- (where the first column's text starts: a row under a heading one step right of it)
    local w = widths(view, data)
    local top, sub = topOf(view), subOf(view)
    local xs = {}
    if titleBand then titleBand:SetHeight(ROW_H + top + sub) end
    for r, row in ipairs(rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", UI.list, "TOPLEFT", 0, -r * ROW_H - top - sub)
        row:SetPoint("RIGHT", UI.list, "RIGHT", 0, 0)
    end
    if UI.bar then
        UI.bar:ClearAllPoints()
        UI.bar:SetPoint("TOPRIGHT", UI.bar:GetParent(), "TOPRIGHT", -3, -ROW_H - top - sub - 3)
        UI.bar:SetPoint("BOTTOMRIGHT", UI.bar:GetParent(), "BOTTOMRIGHT", -3, 3)
    end
    -- A band of more title lines (SDD 159): every title's last line at the same height, right over its second line.
    local wrapH = ((view.titleLines or 1) - 1) * W.TITLE_LINE_H
    local titleH = ROW_H + wrapH
    local headH = wrapH > 0 and titleH - 5 or ROW_H
    for i, h in ipairs(headers) do
        h:SetHeight(headH)
        h:SetJustifyV(wrapH > 0 and "BOTTOM" or "MIDDLE")
        subTexts[i]:ClearAllPoints()
        subTexts[i]:SetPoint("TOPLEFT", h, "TOPLEFT", 0, -(titleH - 5))
        subTexts[i]:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, -(titleH - 5))
    end
    -- (The titles' help areas cover their second lines too.)
    for i, area in ipairs(headerHelp) do
        area:ClearAllPoints()
        area:SetPoint("TOPLEFT", headers[i], "TOPLEFT", 0, 0)
        area:SetPoint("BOTTOMRIGHT", headers[i], "BOTTOMRIGHT", 0, -(ROW_H + sub - headH))
    end
    -- (A view whose help is in its filter row has its first title over the icons, as the Materials window's list.)
    UI.titleShift = 0   -- (the first title where its rows' text starts, after the icons: one left edge, 2026-11-30)
    for i = 1, MAX_COLS do
        local col = view.cols[i]
        xs[i] = x
        headers[i]:ClearAllPoints()
        headers[i]:SetPoint("TOPLEFT", headers[i]:GetParent(), "TOPLEFT", x - (i == 1 and UI.titleShift or 0), -top)
        for _, row in ipairs(rows) do
            row.cells[i]:ClearAllPoints()
            row.cells[i]:SetPoint("LEFT", row, "LEFT", x, 0)
        end
        if col and colShown(view, i) then x = x + w[i] + gapAfter(view, i) end
    end
    xs[#view.cols + 1] = x
    -- (The Scan List: the + / - at the left end of its title band, over the headings' arrows (x 4).)
    local groupAll = view.id == "deals" and P.gearAll or nil
    if groupAll then groupAll:At(UI.list, 4 + 7, top + ROW_H / 2) end
    if helpButton then
        helpButton:ClearAllPoints()
        if UI.view == "deals" and P.settingsHeading then
            -- The Scan tab: right of the "Scan settings" heading (the user, 2026-12-02).
            helpButton:SetParent(P.settingsBox)
            helpButton:SetPoint("LEFT", P.settingsHeading, "RIGHT", 6, 0)
        else
            helpButton:SetParent(UI.list)
            helpButton:SetPoint("TOPLEFT", UI.list, "TOPLEFT", 3, -top - 2)
        end
    end
    -- Titles over groups of columns (Limits: Armor, Weapons), and vertical lines between groups.
    for i, gh in ipairs(view.groupHeader or {}) do
        local t = groupTitles[i]
        if not t then
            t = UI.list:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            t:SetHeight(ROW_H)
            t:SetJustifyH("CENTER")
            groupTitles[i] = t
        end
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", UI.list, "TOPLEFT", xs[gh[1]], 0)
        t:SetWidth(math.max(10, xs[gh[2] + 1] - xs[gh[1]] - W.COL_GAP))   -- (a group's title: over its columns)
        t:SetText(gh[3])
        t:Show()
    end
    for i = #(view.groupHeader or {}) + 1, #groupTitles do groupTitles[i]:Hide() end
    for i, after in ipairs(view.dividers or {}) do
        local d = dividers[i]
        if not d then
            d = UI.list:CreateTexture(nil, "ARTWORK")
            d:SetColorTexture(1, 1, 1, 0.18)
            d:SetWidth(1)
            dividers[i] = d
        end
        d:ClearAllPoints()
        d:SetPoint("TOPLEFT", UI.list, "TOPLEFT", xs[after + 1] - 4, 0)
        d:SetPoint("BOTTOMLEFT", UI.list, "BOTTOMLEFT", xs[after + 1] - 4, 0)
        d:Show()
    end
    for i = #(view.dividers or {}) + 1, #dividers do dividers[i]:Hide() end
    -- The buttons' column (Buy, AH) is a column like the others: right after the last one, as wide as its
    -- warning sign and its button. (Where text cannot be measured, it stays at the right edge.)
    if view.actionTitle and W.TextWidth("x") then
        actionHeader:ClearAllPoints()
        actionHeader:SetPoint("TOPLEFT", actionHeader:GetParent(), "TOPLEFT", x + 22, -wrapH)
        for _, row in ipairs(rows) do
            row.warn:ClearAllPoints()
            row.warn:SetPoint("LEFT", row, "LEFT", x, 0)
            row.buy:ClearAllPoints()
            row.buy:SetPoint("LEFT", row, "LEFT", x + 22, 0)
        end
    end
    return w
end

--- Rows that fit in the list now. (Its height as its anchors give it: GetHeight() is 0 before the client first
--- places the list, and lags its new anchors for a frame after a tab change: the first view showed one row until a
--- scroll drew it again, the user 2026-11-29; Widgets.SettledHeight.)
local function fitRows()
    local h = (UI.list and W.SettledHeight(UI.list) or 0) - topOf(VIEWS[UI.view] or {}) - subOf(VIEWS[UI.view] or {})
    return math.max(1, math.min(MAX_ROWS, math.floor(h / ROW_H) - 1))
end

function UI.UpdateScrollBar(total)
    if UI.bar then UI.bar:Update(UI.offset, UI.maxOffset or (total - ROWS)) end
end

--- The rows of a view as tall as their lines (a range, low, avg and high on three lines, ns.StackText; the user,
--- 2026-11-30): each row ROW_H for one line and one line height more for each line under it. From `UI.offset`, as many
--- as fit in the list's `room` (px under the titles). Sets UI.maxOffset: the first row of the last screen that fits.
--- @return number rows, table heights (per row on screen), table tops (px under the titles)
function UI.RowHeights(view, data, room)
    local lineH = W.LineHeight(W.CELL_FONT)
    local function rowH(item)
        local n = 0
        if item and type(item.cells) == "table" then
            for i, c in ipairs(item.cells) do
                if type(c) == "string" and view.cols[i] and colShown(view, i) then
                    local _, k = c:gsub("\n", "")
                    n = math.max(n, k)
                end
            end
        end
        return ROW_H + math.ceil(n * lineH)
    end
    local k, used = #data, 0
    while k >= 1 and #data - k < MAX_ROWS do
        local h = rowH(data[k])
        if k < #data and used + h > room then break end
        used, k = used + h, k - 1
    end
    UI.maxOffset = math.max(0, k)
    UI.offset = math.max(0, math.min(UI.offset, UI.maxOffset))
    local heights, tops, y, n = {}, {}, 0, 0
    while n < MAX_ROWS and UI.offset + n < #data do
        local h = rowH(data[UI.offset + n + 1])
        if n > 0 and y + h > room then break end
        n = n + 1
        heights[n], tops[n], y = h, y, y + h
    end
    return math.max(1, n), heights, tops
end

--- Does a scan run (Play's auto scan, paused or not, or a scan once)? The toggle then shows Stop.
function UI.Running()
    return (ns.Scanner.auto or ns.Busy()) and true or false
end

--- The run toggle: play arrow while no scan runs, stop square while one does; off with the reason while the auction
--- house is closed. The Scan once buttons are off then too (UI.md Actions 3).
function UI.UpdatePlay()
    if not playButton then return end
    local open = ns.Queue.open
    playButton:SetEnabled(open)
    playButton:SetRunning(open and UI.Running())
    playButton:UpdateGlyph()
    playButton.reason = not open and W.AH_CLOSED or nil
    for _, b in ipairs(UI.scanButtons or {}) do
        b:SetEnabled(open)
        b.reason = not open and W.AH_CLOSED or nil
    end
end

--- What a Buy button (a row's, Buy Top, Gear Details) shows for the auction it buys (SDD 105, 143): "Buy", lit,
--- whatever the scan sends; "..." and off while this auction is being bought or its search for a click is out; off
--- (its name kept) while the player's last click settles (Scanner.BuyBusy). The reason in `b.reason`.
function UI.BuyLook(b, d, label)
    -- A Buy follows the player's own clicks only, never the background scan (the user, 2026-11-29: "Buy is never
    -- visually disabled by background scanning"): after a click it is off once and on again once, when it is stable.
    local settle = d and ns.Queue.open and ns.Scanner.BuyBusy() or nil
    local why = not d and "Every auction of this row is being bought." or d.pending and "This auction is being bought."
        or d.wait == "search" and "Searching this gear again first (a scan browse came after its search): Buy comes "
            .. "back in a moment."
        or settle
    b:SetEnabled(why == nil)
    -- (Each why here is a purchase or a request on its way, which ends by itself: the button is off, and its tooltip
    -- says nothing in red, the user 2026-11-29.)
    b.reason, b.quiet = why, why ~= nil or nil
    b:SetText((d and (d.pending or d.wait)) and "..." or label)
    b:UnlockHighlight()
end

--- A deal's numbers in a tooltip: Item level, Buyout (and the high return note), every outcome of one disenchant in
--- whole units with its chance, value and profit against the buyout, lowest first; then the range (pessimistic,
--- optimistic, each a real outcome) and the averages, labelled as averages; Avg return, Loss chance, Time to sell, Avg
--- return per day (SDD 116). One function for a Gear row, its profit cell, the gear above "Buy Top" and the Buy Top
--- button, so they always match.
function UI.AddDealLines(tip, d)
    local function line(label, value) tip:AddDoubleLine(label, value, 1, 0.82, 0, 1, 1, 1) end
    tip:AddLine(" ")
    line("Item level", tostring(d.ilvl or "-"))
    line("Purchase price (PP)", ns.Money(d.buyout, "raw"))
    if UI.HighReturn(d) then tip:AddLine(ORANGE .. "! |r" .. highHelp(), 1, 0.5, 0.25, true) end
    local sp = d.spread
    if sp and #sp.list > 0 then
        tip:AddLine(" ")
        tip:AddDoubleLine("Estimated chance   What one disenchant gives", "Expected value   Expected profit", 1, 0.82,
            0, 1, 0.82, 0)
        for _, x in ipairs(sp.list) do
            tip:AddDoubleLine(string.format("%3d%%   %s", math.floor(x.chance * 100 + 0.5), ns.OutcomeWhat(x)),
                (x.missing and (GREY .. "no price|r") or ns.Money(x.value, "column")) .. "   " .. ns.SignedProfit(x.value - d.buyout),
                1, 1, 1, 1, 1, 1)
        end
        tip:AddLine(" ")
        local function outcome(label, x, note)
            if not x then return end
            line(label, ns.OutcomeWhat(x) .. ": expected " .. ns.Money(x.value, "estimate") .. ", expected profit "
                .. ns.SignedProfit(x.value - d.buyout)
                .. (note and (GREY .. " (" .. note .. ")|r") or ""))
        end
        outcome("Pessimistic (9 in 10 get this or more)", sp.low)
        outcome("Optimistic (1 in 10 gets this or more)", sp.high, sp.unproven and ns.NOT_PROVEN or nil)
    end
    line("Expected disenchant value (EDV, over many pieces)", ns.Money(d.value, "estimate"))
    line("Expected profit (EP, over many pieces)", profitText(d))
    line("Estimated loss risk", ns.LoseText(d.lose))
    line("Expected return (ER %)", returnText(d))
    -- Return per day (SDD 100): in the tooltip, not a column, while it equals Return for nearly every deal.
    local perDay = ns.Scanner.ReturnPerDay(d)
    local few = d.daysFew and " (few sales)" or ""
    line("Median time to sell (its materials)", d.days and (ns.DurationText(d.sellSeconds)
        .. string.format(", counted as %.1f %s", d.days, d.days == 1 and "day" or "days") .. few) or "not known yet")
    line("Expected return per day (ER/day %)", perDay and (string.format("%s%+.1f%%|r", GREY, perDay * 100) .. few) or "not known yet")
    if sp then
        tip:AddLine("Rule: " .. ns.EVIDENCE_TEXT[sp.evidence], 0.5, 0.5, 0.5, true)
        tip:AddLine("Rests on " .. ns.WeightedResultsText(sp.weight, sp.few) .. " of this band (recent ones weigh "
            .. "more)", 0.5, 0.5, 0.5, true)
    end
    tip:AddLine("An average is over many pieces; one disenchant gives one of the outcomes listed.", 0.5, 0.5, 0.5, true)
end

--- The tooltip of a deal's profit cell: the gear, then its deal lines (the outcomes first of all).
function UI.RangeTooltip(owner, d)
    W.TipOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(d.link or dealName(d), 1, 1, 1)
    UI.AddDealLines(GameTooltip, d)
    GameTooltip:Show()
end

--- The tooltip of the gear above "Buy Top" (the user, 2026-11-29: the Buy Top button has none; its gear shows ours,
--- not the game's item tooltip): the gear the next click buys, why it is the one, and its deal lines.
local function topItemTooltip(self)
    local d, _, skipped = topDeal()
    d = d or self.deal
    if not d then return end
    W.TipOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(d.link or dealName(d), 1, 1, 1)
    W.AddHelp(GameTooltip, nil, "Buy Top buys this one: the auction with the highest " .. (byReturn() and "average return"
        or "average profit") .. " in the Scan tab (the sort), from any row. Each click buys the next best one.")
    if skipped then
        GameTooltip:AddLine(string.format("The best one, %s (%s), is skipped: not enough gold.", dealName(skipped),
            ns.Money(skipped.buyout, "raw")), 1, 0.3, 0.3, true)
    end
    UI.AddDealLines(GameTooltip, d)
    GameTooltip:AddLine("Click: Gear Details" .. (ns.Scanner.auto and " (the auto scan stops; Play continues it)" or ""),
        0.5, 0.8, 1, true)
    GameTooltip:Show()
end

--- The "Buy Top" button's tooltip: none while it can buy (its gear's is on the name above it); while it is off for a
--- reason that does not end by itself (no deal, no gold, the auction house closed), that reason (UI.md Actions 3).
local function buyTopTooltip(self)
    local reason = rawget(self, "reason")
    if self:IsEnabled() or not reason or rawget(self, "quiet") then GameTooltip:Hide() return end
    W.TipOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Buy Top", 1, 1, 1)
    GameTooltip:AddLine(reason, 1, 0.3, 0.3, true)
    GameTooltip:Show()
end

--- The "Buy Top" button: on while there is a deal to buy, whatever the scan does (SDD 145); off with "..." once
--- after each click until it settles.
local function updateBuyTop()
    local d, why = topDeal()
    UI.BuyLook(buyTop, d, "Buy Top")
    if not d then
        -- (The last ones on their way: that ends by itself, no red line.)
        local out = ns.Scanner.PurchaseOut()
        buyTop.reason, buyTop.quiet = why, out or nil
        buyTop:SetText(out and "..." or "Buy Top")
    end
    -- (The player's last click settles: "...", the fast clicks' every click, the user 2026-11-29.)
    if d and rawget(buyTop, "quiet") then buyTop:SetText("...") end
    -- Above the button: the gear the next click buys, as wide as its name. Nothing when the button is off: the
    -- reason is in its tooltip.
    topItem.link = d and (d.link or ("item:" .. d.itemID)) or nil
    topItem.deal = d
    topItem.text:SetText(d and (d.link or dealName(d)) or "")
    local icon = d and W.IconOf(d.itemID)
    if icon then topItem.icon:SetTexture(icon) topItem.icon:Show() else topItem.icon:Hide() end
    local tw = tonumber((topItem.text:GetStringWidth())) or 0
    local w = math.max(1, tw + 2)   -- (as wide as its name, never cut: the footer's texts wrap in what is left)
    topItem.text:SetWidth(w)
    topItem:SetWidth(w + (icon and 17 or 0))   -- the icon (14) and its gap (3)
    topItem:SetShown(d ~= nil and UI.view == "deals")
    if buyTop.hover then buyTopTooltip(buyTop) end
    if topItem.hover and d then topItemTooltip(topItem) end
end

--- The footer's two texts wrap in the room left of the status (and its spinner) and the gear Buy Top buys; the list
--- ends above their lines. @return number  the list's bottom (px above the window's bottom)
local function layoutFooter()
    -- (The status is on the row of buttons, at its left end: only the gear Buy Top buys is at the texts' right.)
    local right = 0
    if topItem:IsShown() then right = tonumber((topItem:GetWidth())) or 0 end
    local w = math.max(120, (tonumber((f:GetWidth())) or 0) - 14 - 24 - 16 - right)
    local h = 0
    for _, fs in ipairs({ footer2, footer }) do
        fs:SetWidth(w)
                -- (As tall as its lines, so the client never cuts it.)
        local fh = (fs:GetText() or "") == "" and 0 or math.ceil(tonumber((fs:GetStringHeight())) or 12) + 1
        fs:SetHeight(math.max(1, fh))
        h = h + fh
    end
    -- (The status is on the row of buttons now: the list ends right over it, as the Materials window's, unless the
    -- gear Buy Top buys or the texts need the room.)
    if UI.view == "materials" and h == 0 then return 40 end
    return math.max(LIST_BOTTOM, 36 + h + 4)
end

--- The status's width changed between refreshes (the Live countdown): the footer's texts wrap again.
function UI.reflowFooter()
    if not f or not f:IsShown() or UI.refooting then return end
    if layoutFooter() ~= (UI.listBottom or LIST_BOTTOM) then UI.RequestRefresh() end
end

-- The window and the pop-out of its Arcane Salvager tab (SDD 138): each an instance of the widgets above
-- (Widgets.Instances; the Materials tab pops out into the Materials window, MaterialsWindow.lua). `popTab`: the tab
-- of the pop-out whose widgets are loaded (nil: the window itself). A pop-out has no tabs: its view starts 30 px
-- higher, right under the title bar.
local popTab
local UI_KEYS = { "list", "bar", "offset", "view", "listBottom", "textNeed", "tableNeed", "leastHeight", "leastWidth",
    "fitReadouts", "scanButtons", "footerBar", "tabBar", "materialsBar", "salvagerBar", "listArea", "playButton", "gold",
    "bags", "buyTop", "topItem", "footerLines", "columnsButton", "headers", "subs", "actionHeader", "rows",
    "optionsButton", "minimizeButton", "shownView", "status", "materialsFooter", "salvagerAll", "gearAll" }
local inst = W.Instances(function(t)
    t.f, t.rows, t.headers, t.status, t.footer, t.playButton, t.tabs = f, rows, headers, status, footer, playButton, tabs
    t.cautious, t.materialsOnly, t.scanOwned = cautious, materialsOnly, scanOwned
    t.gold, t.maxChecks, t.helpButton, t.headerHelp = gold, maxChecks, helpButton, headerHelp
    t.subTexts = subTexts
    t.columnsButton, t.columnsView, t.actionHeader, t.spinner, t.bigSpinner, t.bigSpinnerText = columnsButton,
        columnsView, actionHeader, spinner, bigSpinner, bigSpinnerText
    t.buyTop, t.topItem, t.footer2, t.bags, t.P, t.groupTitles, t.dividers, t.titleBand, t.ROWS = buyTop, topItem,
        footer2, bags, P, groupTitles, dividers, titleBand, ROWS
    t.ui = t.ui or {}
    for _, k in ipairs(UI_KEYS) do t.ui[k] = UI[k] end
    t.scanButton, t.statement, t.profit = ns.SalvagerTab.scanButton, ns.SalvagerTab.statement, ns.SalvagerTab.profit
end, function(t)
    f, rows, headers, status, footer, playButton, tabs = t.f, t.rows, t.headers, t.status, t.footer, t.playButton,
        t.tabs
    cautious, materialsOnly, scanOwned = t.cautious, t.materialsOnly, t.scanOwned
    gold, maxChecks, helpButton, headerHelp = t.gold, t.maxChecks, t.helpButton, t.headerHelp
    subTexts = t.subTexts or {}
    columnsButton, columnsView, actionHeader, spinner, bigSpinner, bigSpinnerText = t.columnsButton,
        t.columnsView, t.actionHeader, t.spinner, t.bigSpinner, t.bigSpinnerText
    buyTop, topItem, footer2, bags, P, groupTitles, dividers, titleBand, ROWS = t.buyTop, t.topItem,
        t.footer2, t.bags, t.P or {}, t.groupTitles or {}, t.dividers or {}, t.titleBand, t.ROWS or 15
    local ui = t.ui or {}
    for _, k in ipairs(UI_KEYS) do UI[k] = ui[k] end
    if UI.view == nil then UI.view = "deals" end
    if UI.offset == nil then UI.offset = 0 end
    ns.SalvagerTab.scanButton, ns.SalvagerTab.statement, ns.SalvagerTab.profit = t.scanButton, t.statement, t.profit
    popTab = t.tab
end)
UI.instances = inst
local function shift() return popTab and 30 or 0 end
-- The scroll of each tab (UI.md Layout 2, SDD 138): one per tab, kept with the window, in the window and its pop-out.
local function scrollOf()
    ns.db.window.scroll = type(ns.db.window.scroll) == "table" and ns.db.window.scroll or {}
    return ns.db.window.scroll
end

--- Does the window or one of its pop-outs show this view now?
function UI.Shows(view)
    for _, t in ipairs(inst.all) do
        local shown = t.f and t.f:IsShown()
        if shown and ((t.tab or (inst.Current() == t and UI.view) or (t.ui and t.ui.view)) == view) then return true end
    end
    return false
end

local draw
--- Draws the window and each of its pop-outs that shows.
function UI.Refresh() inst.Each(function() draw() end) end

-- Draws the instance whose widgets are loaded.
function draw()
    if not f or not f:IsShown() then return end
    if not VIEWS[UI.view] then UI.view, UI.offset = "deals", 0 end
    -- A tab in its own window: the window shows the first tab still in it (not remembered), the tab dims.
    if not popTab then
        local v = UI.pops.FirstIn(UI.view)
        if v ~= UI.view then UI.view = v end
        UI.pops.Dim(tabs)
    end
    -- A tab back on show: where it was scrolled to (here or in its pop-out).
    if UI.shownView ~= UI.view then
        UI.offset, UI.shownView = tonumber(scrollOf()[UI.view]) or 0, UI.view
    end
    gold:SetText(ns.Money(GetMoney() or 0, "raw"))
    bags:SetText(ns.LedgerWindow.BagText())
    UI.fitReadouts()
    -- The view under the tabs: Gear has the settings block, Materials its filter row; the list starts under it.
    local materials, salvager, limits = UI.view == "materials", UI.view == "salvager", UI.view == "limits"
    local filtered = materials or salvager or limits   -- (a filter row under the tabs, not the settings block)
    P.settingsBox:SetShown(not filtered)
    P.materialsBar:SetShown(materials)
    -- The Limits tab: its filter row and its table instead of the window's own list (its footer as Arcane Salvager's).
    P.limits.bar:SetShown(limits)
    P.limits.list:SetShown(limits)
    P.inset:SetShown(not limits)
    -- The footer per tab: Play only on Gear (the user, 2026-11-29); the Materials tab has the Materials window's
    -- footer (its scans), no gold or bags.
    -- (Their hover areas with them: left on show, they lay over Scan owned and Scan materials and took their clicks.)
    for _, x in ipairs({ gold, bags, gold.helpArea, bags.helpArea }) do x:SetShown(not materials) end
    -- Buy Top (and the gear above it) only on the Scan tab, where its list is (the user, 2026-12-01: "In the arcane
    -- salvager tab and limits tab we dont need to display the buy top button").
    buyTop:SetShown(UI.view == "deals")
    playButton:SetShown(UI.view == "deals")
    P.materialsFooter:SetShown(materials)
    helpButton:SetShown(not materials)
    -- (The bag space next to Play, or at the footer's right end where Play and Buy Top are not shown.)
    bags:ClearAllPoints()
    if UI.view == "deals" then bags:SetPoint("RIGHT", playButton, "LEFT", -12, 0)
    else bags:SetPoint("RIGHT", P.footerBar, "RIGHT", -2, 0) end
    P.salvagerBar:SetShown(salvager)
    P.statement:SetShown(salvager)
    P.profit:SetShown(salvager)
    -- The Scan tab: the table right under the settings (its Collapse all / Expand all is on their last line).
    local gear = UI.view == "deals"
    local insetTop = (filtered and (FILTERS_TOP + W.BAR_H.filters + 4) or (SETTINGS_TOP + SETTINGS_H + 4)) - shift()
    P.inset:ClearAllPoints()
    P.inset:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -insetTop)
    if salvager then
        -- The items' table as tall as its rows; under it Craft Cost as tall as its rows, then Craft Profit taking
        -- the rest (it scrolls when short). A closed one is its title band only.
        local n = #ns.SalvagerTab.Items()
        -- (Its title band as tall as its wrapped titles were drawn, SDD 159; drawn once more below where it changed.)
        UI.salvagerHead = UI.HeadExtra(VIEWS.salvager)
        local h = ROW_H * (n + 1) + 6 + UI.salvagerHead
        P.inset:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -10, -(insetTop + h))
        ns.SalvagerTab.UpdateScan()
        local costH
        -- (Between the items' table and Craft Cost: the line of the Collapse all / Expand all of both insets.)
        local st = ns.SalvagerTab.RefreshStatement(function(x)
            costH = (#x.cost.rows + 1) * 22 + 4
            P.statement:ClearAllPoints()
            P.statement:SetPoint("TOPLEFT", P.inset, "BOTTOMLEFT", 0, -SALV_ALL_H)
            P.statement:SetPoint("BOTTOMRIGHT", P.inset, "BOTTOMRIGHT", 0, -(SALV_ALL_H + costH))
            P.profit:ClearAllPoints()
            P.profit:SetPoint("TOPLEFT", P.statement, "BOTTOMLEFT", 0, -6)
            P.profit:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, UI.listBottom or LIST_BOTTOM)
        end)
        -- (Tall enough for both whole insets: its least height, Layout 6; the other tabs keep MIN_H.)
        -- One Collapse all / Expand all for both insets: they are one statement, their state one (SDD 149).
        local any, open = W.HeadingsOf({ st.cost, st.profit })
        P.salvAll:Sync(any, open, { ns.SalvagerTab.Closed() }, UI.Refresh)
        P.salvAll:At(P.statement, 4 + 9, (tonumber(P.statement.headHeight) or 22) / 2)
        UI.leastHeight = math.min(math.floor(UIParent:GetHeight()), insetTop + h + SALV_ALL_H + costH + 6
            + (#st.profit.rows + 1) * 22 + 4 + (UI.listBottom or LIST_BOTTOM))
    else
        UI.leastHeight = nil
        P.inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, UI.listBottom or LIST_BOTTOM)
    end
    materialsOnly:SetChecked(ns.db.settings.materialsDataOnly)
    local view = VIEWS[UI.view]
    UI.list.tableParts.view = UI.view   -- (the checks outside read which view the table shows)
    ROWS = fitRows()
    -- (Texts the width is measured from, before the fit.)
    P.UpdateTypeRows()
    local data = limits and {} or SOURCES[UI.view]()   -- (the Limits tab fills its own table)
    if gear then
        local any, open = W.HeadingsOf(data)
        P.gearAll:Sync(any, open, { ns.GroupState("main.gear") }, UI.Refresh)
    else
        P.gearAll:Hide()
    end
    if not salvager then P.salvAll:Hide() end
    UI.tableNeed = nil
    local w = layout(view, data)
    local limitsW
    if limits then
        -- (Its table under its filter row, down to the footer; filled first: the width below is its need.)
        local l = P.limits.list
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -insetTop)
        l:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, UI.listBottom or LIST_BOTTOM)
        ns.LimitsWindow.Fill(P.limits)
        local need = rawget(l, "neededWidth")
        limitsW = type(need) == "number" and math.ceil(need + 24) or nil
    end
    -- A fixed width (0.3.149, the user): as wide as the view's table needs, never narrower than MIN_W, up to the
    -- screen; only the height can be changed. The width follows the view on show, wider or narrower.
    if not UI.fitting then
        -- (The window's width around the list is fixed: the inset 10 px in from each side, the list 2 px in from its
        -- left and 20 px from its right. Read live, the list's width lags its new anchors for a frame after a tab
        -- change, and the window then took the whole screen: 0.3.143.)
        -- (At least as wide as the footer's buttons and readouts at their widest, 10 + 24 px around them: at 940 the
        -- gold overlapped Log, 0.3.151.)
        -- (The width authority, SDD 120: the rows of controls on show (footer, tabs, the Materials view's filter row)
        -- and the Gear view's settings, measured; or the table's columns; nothing else.)
        local least = W.ControlsWidth(f)
        UI.leastWidth = least
        local stmt = salvager and math.max(tonumber(rawget(P.statement, "neededWidth")) or 0,
            tonumber(rawget(P.profit, "neededWidth")) or 0)
        if stmt == 0 then stmt = nil end
        local want = math.min(math.floor(W.ScreenWidth()),
            math.max(least, UI.tableNeed and math.ceil(UI.tableNeed + 4 + LIST_MARGIN) or least,
                stmt and math.ceil(stmt + P.statement.margin) or 0, limitsW or 0))
        f.contentNeed = want
        local minH = math.max(MIN_H, UI.leastHeight or 0)
        if want ~= f.minWidth or minH ~= f.minHeight then
            f.minWidth, f.minHeight = want, minH
            if f.SetResizeBounds then f:SetResizeBounds(want, minH, want, UIParent:GetHeight())
            elseif f.SetMinResize then
                f:SetMinResize(want, minH)
                if f.SetMaxResize then f:SetMaxResize(want, UIParent:GetHeight()) end
            end
        end
        if (tonumber((f:GetHeight())) or 0) < minH - 0.5 then
            UI.fitting = true
            f:SetHeight(minH)
            UI.fitting = false
            ROWS = fitRows()
            if salvager then P.statement:Refresh() P.profit:Refresh() end
        end
        if math.abs((tonumber((f:GetWidth())) or 0) - want) >= 1 then
            UI.fitting = true
            f:SetWidth(want)
            UI.fitting = false
            w = layout(view, data)
            if salvager then P.statement:Refresh() P.profit:Refresh() end
            if limits then ns.LimitsWindow.Fill(P.limits) end   -- (its columns and boxes at the new width)
        end
    end
    -- (Rows as tall as their lines: as many as fit, UI.RowHeights.)
    local heights, tops
    ROWS, heights, tops = UI.RowHeights(view, data, ROWS * ROW_H)
    scrollOf()[UI.view] = UI.offset
    UI.UpdateScrollBar(#data)
    if columnsView ~= UI.view then columnsButton.Close() columnsView = UI.view end
    columnsButton:SetShown(view.id ~= nil)
    for i, h in ipairs(headers) do
        local col = view.cols[i] and colShown(view, i) and view.cols[i]
        if col then
            local title = view.shownTitles and view.shownTitles[i] or shownTitle(view, i, view.header[i] or "")
            h:SetWidth(w[i] + (i == 1 and UI.titleShift or 0)) h:SetJustifyH(W.ColumnJustify(i)) h:SetText(title) h:Show()
        else
            h:Hide()
        end
        local sub = col and (view.shownSubs or view.subs or {})[i]
        if sub then subTexts[i]:SetJustifyH(W.ColumnJustify(i)) subTexts[i]:SetText(sub) end
        subTexts[i]:SetShown(sub and true or false)
        headerHelp[i].help = col and W.ColumnHelp(UI.ViewDefs(view)[i]) or nil
        headerHelp[i].sortKey = col and view.sortable and view.sortable[i] or nil
        headerHelp[i].sortCol = col and i or nil   -- (every column sorts)
        headerHelp[i].title = view.header[i]
        headerHelp[i]:SetShown(headerHelp[i].help ~= nil or headerHelp[i].sortCol ~= nil)
    end
    actionHeader:SetText(view.actionTitle or "")
    for r = ROWS + 1, MAX_ROWS do rows[r]:Hide() end
    local anyGroup = false   -- (a list with headings draws its other rows on the light stripes, UI.md Tables 21)
    for _, it in ipairs(data) do if it.group then anyGroup = true break end end
    local plain = view.plainHeads == true   -- (headings drawn as the other rows: the Scan's, VIEWS.deals)
    UI.shownData = data   -- (the self-check reads the rows: UI.mainTable.indentRows)
    for r = 1, ROWS do
        local row, item = rows[r], data[r + UI.offset]
        row.item = item
        local dim = item ~= nil and item.group ~= nil and not plain   -- (a dim heading, UI.md Tables 21)
        W.ChildStripe(row, anyGroup and item ~= nil and not dim, r)
        for i, fs in ipairs(row.cells) do
            local col = view.cols[i]
            if col and item and colShown(view, i) then
                local text = (dim and i > 1) and W.GreyText(item.cells[i]) or W.CellText(item.cells[i])
                -- (A row under a heading, the Scan List's auctions: its name one step right of the heading's, the
                -- user 2026-12-02: "Expanded items should always be indented from their parent header".)
                local step = (i == 1 and item.child) and UI.CHILD_STEP or 0
                if i == 1 then
                    fs:ClearAllPoints()
                    fs:SetPoint("LEFT", row, "LEFT", (UI.cellX1 or 4) + step, 0)
                end
                fs:SetWidth(math.max(10, w[i] - step)) fs:SetJustifyH(W.ColumnJustify(i)) fs:SetText(text) fs:Show()
            else
                fs:Hide()
            end
        end
        -- (A row as tall as its lines, the rows under it lower; every cell as tall as the row, its text centred in it.)
        local h = heights[r] or ROW_H
        local y = ROW_H + (view.groupHeader and ROW_H or 0) + UI.HeadExtra(view) + (tops[r] or (r - 1) * ROW_H)
        row:ClearAllPoints()
        -- (TOPLEFT and TOPRIGHT: a middle anchor (RIGHT) would make its height the distance to the list's middle.)
        row:SetPoint("TOPLEFT", UI.list, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", UI.list, "TOPRIGHT", 0, -y)
        row:SetHeight(h)
        for _, fs in ipairs(row.cells) do
            if fs:GetHeight() ~= h then fs:SetHeight(h) end
            local multi = h > ROW_H
            if rawget(fs, "multi") ~= multi then fs:SetWordWrap(multi) fs.multi = multi end
            fs:SetJustifyV("MIDDLE")
        end
        W.ShowHeading(row, dim and 1 or nil)   -- (a group's heading: the strip, UI.md Tables 21)
        local deals = UI.view == "deals" and item ~= nil
        local tint = deals and item.high and true or false
        -- (On a light stripe under a heading the full tint reads brown: there a lighter, fainter one.)
        if tint then
            local c = UI.HIGH_TINT[(anyGroup and not dim) and 2 or 1]
            row.tint:SetColorTexture(c[1], c[2], c[3], c[4])
        end
        row.tint:SetShown(tint)
        row.rangeArea:SetShown(deals and colShown(view, 5))
        row.buyoutArea:SetShown(deals and colShown(view, 4))
        row.nameArea:SetShown(W.RowLink(item) ~= nil)
        local icon = item and view.icon and W.IconOf(item.itemID)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", row, "LEFT", (view.indent and 22 or 4) + (item and item.child and UI.CHILD_STEP or 0), 0)
        if icon then row.icon:SetTexture(icon) row.icon:Show() else row.icon:Hide() end
        if item and item.group then
            W.GroupArrow(row.toggle, item.open)
            row.toggle:Show()
        else
            row.toggle:Hide()
        end
        local s = item and item.suggest
        row.warn:SetShown((item and item.ah and s and s.below) and true or false)
        if item and item.ah then
            -- Sell (Materials) or Buy (Arcane Salvager): the Salvager Auction window on that tab (SDD 132g).
            local on, text, tip, reason = ns.Materials.AhState(item.itemID, view.ahTab)   -- (off with the reason, BUG-08)
            row.buy:Show()
            row.buy:SetEnabled(on)
            row.buy:SetText(text)
            row.buy.reason, row.buy.tip, row.buy.quiet = reason, tip or false, nil
            row.buy:UnlockHighlight()
        elseif item and (item.deal or item.group) then
            local d = item.deal or ns.Scanner.Cheapest(item.group.deals)
            row.buy:Show()
            UI.BuyLook(row.buy, d, "Buy")
        else
            row.buy:Hide()
        end
        row:SetShown(item ~= nil)
    end
    for name, b in pairs(tabs) do
        b:SetSelected(name == UI.view)
    end
    UI.SetStatus(false)
    if ns.Busy() then spinner:Start() else spinner:Stop() end
    local dealsBusy = UI.view == "deals" and (ns.Scanner.state ~= "idle" or ns.scanBothPending)
    if dealsBusy and #data == 0 then
        bigSpinner:Start()
        bigSpinnerText:SetText(statusText():match("^[^·]+") or "Scanning")
        bigSpinnerText:Show()
    else
        bigSpinner:Stop()
        bigSpinnerText:Hide()
    end
    UI.UpdatePlay()

    cautious:SetChecked(ns.db.settings.cautious)
    if not P.maxLoss:HasFocus() then
        local n = ns.MaxLossRisk()
        P.maxLoss:SetText(n and tostring(n) or "")
    end
    P.salvager:SetChecked(ns.SalvagerForBuy())
    P.UpdateTypeRows()
    local st = ns.db.settings
    if not maxChecks:HasFocus() then maxChecks:SetText(tostring(st.maxChecks)) end
    local line1, line2 = footerText()
    footer:SetText(line1)
    footer2:SetText(line2)
    updateBuyTop()
    lastRefresh = GetTime()
    -- (Lines that need more room move the list's bottom up: drawn again once with it.)
    if salvager and UI.salvagerHead ~= UI.HeadExtra(VIEWS.salvager) and not UI.reheading then
        UI.reheading = true
        draw()
        UI.reheading = false
        return
    end
    local bottom = layoutFooter()
    if bottom ~= (UI.listBottom or LIST_BOTTOM) and not UI.refooting then
        UI.listBottom = bottom
        UI.refooting = true
        draw()
        UI.refooting = false
        return
    end
    -- (An open dropdown list or "?" box inside the window again: its width follows the view, narrower too.)
    W.PlaceOpenLists(f)
    -- The self-check (SDD 120): no wider than the content, normal gaps.
    if not UI.fitting then
        W.CheckLayout(f, salvager and { UI.mainTable, P.statement, P.profit } or (limits and { P.limits.list })
            or { UI.mainTable }, UI.view)
    end
end

--- The main window's own table as the self-check reads it (Widgets.CheckLayout): its columns on screen, its need.
UI.mainTable = {
    IsShown = function() return f ~= nil and f:IsShown() end,
    -- (Its rows for the indent check, Widgets.IndentProblem: a row under a heading one step right of it.)
    indentRows = function()
        local data = UI.shownData or {}
        return #data, function(r) return data[r] end,
            function(item) return (UI.cellX1 or 4) + (item.child and UI.CHILD_STEP or 0) end
    end,
    defsOf = function() return VIEWS[UI.view] and UI.ViewDefs(VIEWS[UI.view]) or {} end,
    columnsOf = function()
        local view, cols, need = VIEWS[UI.view], {}, UI.textNeed or {}
        for i, h in ipairs(headers) do
            if h:IsShown() and view.cols[i] then
                local cells = {}
                for _, row in ipairs(rows) do if row:IsShown() then cells[#cells + 1] = row.cells[i] end end
                if subTexts[i] and subTexts[i]:IsShown() then cells[#cells + 1] = subTexts[i] end
                cols[#cols + 1] = { title = view.header[i], header = h, cells = cells, need = need[i],
                    justify = W.ColumnJustify(i) }
            end
        end
        return cols
    end,
}
setmetatable(UI.mainTable, { __index = function(_, k)
    if k == "neededWidth" then return UI.tableNeed and (UI.tableNeed + 4) end
    if k == "margin" then return LIST_MARGIN end
end })

--- Redraws soon, at most four times a second (for events that come in bursts during a scan).
function UI.RequestRefresh()
    if refreshQueued then return end
    local any = false
    for _, t in ipairs(inst.all) do if t.f and t.f:IsShown() then any = true end end
    if not any then return end
    local wait = REFRESH_GAP - (GetTime() - lastRefresh)
    if wait <= 0 then UI.Refresh() return end
    refreshQueued = true
    C_Timer.After(wait, function()
        refreshQueued = false
        UI.Refresh()
    end)
end

------------------------------------------------------------------ building

--- Pins the window by its top left corner where it is now, so resizing
--- from the bottom right corner moves only that corner.
local function anchorTopLeft()
    local left, top = f:GetLeft(), f:GetTop()
    if not (left and top) then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

local function savePosition()
    local point, _, rel, x, y = f:GetPoint()
    local win = ns.db.window
    win.point, win.rel, win.x, win.y = point, rel, x, y
end


-- A row's hover: over its name (`onName`) the game's item tooltip with the row's lines (the user, 2026-11-30, UI.md
-- Tables 28); elsewhere the row's lines alone (an auction's facts, a cell's note), under the name, no item tooltip.
local function rowTooltip(self, onName)
    local item = self.item
    local link = W.RowLink(item)
    if not link then return end
    local hint = UI.view == "materials" and ns.RowHint(item)
    local d = UI.view == "deals" and (item.deal or (item.group and ns.Scanner.Cheapest(item.group.deals)))
    local header = VIEWS[UI.view] and VIEWS[UI.view].header
    if not (onName or d or W.HasExactLines(header, item)) then return end
    W.TipOwner(self, "ANCHOR_RIGHT")
    if onName then
        GameTooltip:SetHyperlink(link)
    else
        GameTooltip:SetText(W.CellText(item.cells and item.cells[1]) or "", 1, 1, 1, 1, true)
    end
    if hint then GameTooltip:AddLine(hint, 0.5, 0.8, 1) end
    W.AddExactLines(GameTooltip, header, item)
    if d then
        UI.AddDealLines(GameTooltip, d)
        GameTooltip:AddLine(item.group and "Click: open or close the group" or "Click: Gear details of this auction",
            0.5, 0.8, 1)
    end
    GameTooltip:Show()
end

-- The window's own frame: its place, drag, title (a pop-out's is a Widgets.Window).
local function placeMain()
    local saved = ns.db.window
    f:SetSize(WIDTH, math.max(MIN_H, saved.h or HEIGHT))   -- (the width follows the view: Refresh)
    f:SetFrameStrata("HIGH")
    -- A click on it brings it to the front, as every other window (Widgets.Window; the user, 2026-12-02: "The main
    -- window should come on top when clicked, just like the others").
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    W.ClampToTitle(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        anchorTopLeft()
        savePosition()
    end)
    -- The default place: 200 px right of the center, less where the screen is too narrow for the window there.
    local function defaultPlace()
        local room = ((UIParent:GetWidth() or 0) - (f:GetWidth() or WIDTH)) / 2
        f:SetPoint("CENTER", UIParent, "CENTER", math.max(0, math.min(200, math.floor(room))), 0)
    end
    local pos = ns.db.window
    if pos and pos.point then
        f:SetPoint(pos.point, UIParent, pos.rel or pos.point, pos.x or 0, pos.y or 0)
    else
        defaultPlace()
    end
    W.windows[#W.windows + 1] = { frame = f, reset = function()
        local win = ns.db.window
        win.point, win.rel, win.x, win.y = nil, nil, nil, nil
        f:ClearAllPoints()
        defaultPlace()
    end }
    local title = f.TitleText
    if type(title) ~= "table" then
        title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("TOP", f, "TOP", 0, -5)
    end
    title:SetText("Salvager Scan")
    W.TitleVersion(f, title, MIN_W)
    tinsert(UISpecialFrames, "SalvagerFrame")
end

-- The window's own size grip, its show and hide, Minimize, Options and the pop-out button (not in a pop-out).
local function finishMain()
    -- Resize from the bottom right corner, the height only (the width is fixed: Refresh sets it and its bounds).
    f:SetResizable(true)
    local maxH = UIParent:GetHeight()
    if f.SetResizeBounds then
        f:SetResizeBounds(MIN_W, MIN_H, MIN_W, maxH)
    elseif f.SetMinResize then
        f:SetMinResize(MIN_W, MIN_H)
        if f.SetMaxResize then f:SetMaxResize(MIN_W, maxH) end
    end
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        anchorTopLeft()
        f:StartSizing("BOTTOMRIGHT", true)
    end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        ns.db.window.w, ns.db.window.h = nil, math.floor(f:GetHeight())
        savePosition()
        UI.Refresh()
    end)
    f:SetScript("OnSizeChanged", function()
        W.ClampToTitle(f)
        UI.Refresh()
    end)

    if VIEWS[ns.db.window.view] then UI.view = ns.db.window.view end
    f:SetScript("OnShow", function()
        ns.SettleSalvager()
        UI.Refresh()
        UI.RestoreWindows()
    end)
    -- The main window closes (X, Escape, the Auction house button): every window it opened goes with it (what was
    -- open is still remembered, and comes back with the main window). Minimize keeps them.
    f:SetScript("OnHide", function()
        if not UI.minimizing then UI.HideOthers() end
    end)
    -- Minimize: left of the close button, the game's minimize look (the condense arrow) where the client has it.
    local mini = CreateFrame("Button", nil, f)
    mini:SetSize(24, 24)
    local close = f.CloseButton
    -- (Right next to it, not over it: 4 px over the close button in the client's layout dump, 0.4.0.)
    if type(close) == "table" then mini:SetPoint("RIGHT", close, "LEFT", 0, 0)
    else mini:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, 0) end
    local atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("RedButton-Condense")
    if atlas and mini.SetNormalAtlas then
        mini:SetNormalAtlas("RedButton-Condense")
        mini:SetPushedAtlas("RedButton-Condense-Pressed")
        mini:SetHighlightAtlas("RedButton-Highlight", "ADD")
    else
        local glyph = mini:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        glyph:SetPoint("CENTER", mini, "CENTER", 0, 3)
        glyph:SetText("_")
        local hl = mini:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.12)
    end
    mini.uiKind = "minimize"
    mini:SetScript("OnClick", function() UI.Minimize() end)
    W.Tooltip(mini, "Minimize", "Hides this window and shows the Salvager mini panel: a small window with a button for "
        .. "each Salvager window. The other windows stay open. Scans go on.")
    UI.minimizeButton = mini   -- (the specs click it)
    -- Options: a gear icon in the title bar, left of Minimize (it left the footer, 0.4.0).
    local options = W.IconButton(f, 20, function() ns.Options.Open() end)
    options:SetIcon("Interface\\Buttons\\UI-OptionsButton", 14, 14)
    options:SetPoint("RIGHT", mini, "LEFT", -2, 0)
    options.uiKind = "titlebutton"
    W.Tooltip(options, "Options", "Opens the addon's options.")
    UI.optionsButton = options   -- (the specs click it)
    -- Left of it: the pop-out of the tab on show (SDD 138).
    UI.pops.TitleButton(f, nil, options)
    f:Hide()
end

-- The Gear view's settings block (in build: the window's or a pop-out's).
local function buildSettings()
    ---------------------------------------------------------------- settings box: what to scan, what to pay
    -- One bounded block with its heading (UI.md Controls 10): settings, not filters of the list. It belongs to the
    -- Gear view (what the scan looks for and what a deal is), under the tabs; the Materials view has none.
    local box = W.Panel(f, 1, 1, 1, 0.05)
    box.uiKind = "settings"
    box:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -(SETTINGS_TOP - shift()))
    box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -(SETTINGS_TOP - shift()))
    box:SetHeight(SETTINGS_H)
    P.settingsBox = box
    local heading = W.Label(box, "Scan settings", "GameFontNormal")
    heading:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -6)
    P.settingsHeading = heading
    W.HelpArea(box, heading, "Scan settings", "What the scan looks at and what counts as a deal. They apply to Play and "
        .. "to every scan, and set the buy limits (the Limits window).")
    -- The search and buy filters of each gear type, set on its own, on two subtabs (Armor, Weapons) under the shared
    -- Scan row (SDD 163); the Scan List under the box shows both types, whichever subtab is on.
    local TYPES = { { "armor", "Armor" }, { "weapons", "Weapons" } }
    local CAPTION_W = 46
    local function caption(text, y)
        local l = W.Label(box, text, "GameFontNormal")
        l:SetPoint("TOPLEFT", box, "TOPLEFT", 10, y)
        l:SetWidth(CAPTION_W)
        l:SetJustifyH("LEFT")
        return l
    end
    -- Row "Scan": how many gear searches, how buys are valued; on the right the one-off scans.
    local scanCaption = caption("Scan", -26)
    local checksLabel = W.Label(box, "Show top", "GameFontHighlightSmall")
    checksLabel:SetPoint("LEFT", scanCaption, "RIGHT", 6, 0)
    W.HelpArea(box, checksLabel, "Show top", "How many of the best gear candidates each scan searches and shows (the best "
        .. "by the sort first). Each one is one auction house search (about 0.7 s), and the Scan List holds at most this many.")
    maxChecks = W.Edit(box, 34, true)
    maxChecks:SetMaxLetters(3)
    maxChecks:SetJustifyH("RIGHT")
    maxChecks:SetTextInsets(2, 4, 0, 0)
    maxChecks:SetPoint("LEFT", checksLabel, "RIGHT", 8, 0)
    maxChecks:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    maxChecks:SetScript("OnEditFocusLost", function(self)
        local n = math.max(1, math.floor(tonumber(self:GetText()) or 0))
        if ns.db.settings.maxChecks ~= n then
            ns.db.settings.maxChecks = n
            ns.Log("INFO", "options", string.format("show top = %d", n), { maxChecks = n })
        end
        ns.Fire("SALVAGER_SETTINGS")
    end)
    P.salvager = W.Check(box, "Arcane Salvager", nil, function(on)
        ns.SetSalvagerForBuy(on)
    end)
    W.Tooltip(P.salvager, "Arcane Salvager", ns.SALVAGER_BOX_HELP)
    P.salvager:SetPoint("LEFT", maxChecks, "RIGHT", 16, 0)
    cautious = W.Check(box, "Cautious", "Cautious pricing: the buy limit counts every material at its lowest amount "
        .. "(1 dust, not the average 1.5). With or without the Arcane Salvager is the box beside it: checked, the "
        .. "Salvager's average extra units count on top of the lowest amount. You see fewer deals, and they lose less "
        .. "often. Value and Profit still show the average.", function(on)
        ns.db.settings.cautious = on
        ns.Log("INFO", "options", "cautious pricing " .. (on and "on" or "off"), { cautious = on and true or false })
        ns.Fire("SALVAGER_SETTINGS")
    end)
    local salvW = math.ceil(tonumber((P.salvager.label:GetStringWidth())) or 0)
    cautious:SetPoint("LEFT", P.salvager, "RIGHT", 2 + salvW + 16, 0)
    -- Max loss risk (the user, 2026-12-02: "We need a filter in the scan tab for max loss"): a number box in percent
    -- after Cautious; empty, 0 or 100 = off. For both gear types, as Cautious.
    local cautiousW = math.ceil(tonumber((cautious.label:GetStringWidth())) or 0)
    local lossLabel = W.Label(box, "Max loss risk", "GameFontHighlightSmall")
    lossLabel:SetPoint("LEFT", cautious, "RIGHT", 2 + cautiousW + 16, 0)
    W.HelpArea(box, lossLabel, "Max loss risk", UI.MAX_LOSS_HELP)
    P.maxLoss = W.Edit(box, 30, true)
    P.maxLoss:SetMaxLetters(3)
    P.maxLoss:SetJustifyH("RIGHT")
    P.maxLoss:SetTextInsets(2, 4, 0, 0)
    P.maxLoss:SetPoint("LEFT", lossLabel, "RIGHT", 6, 0)
    P.maxLoss:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    P.maxLoss:SetScript("OnEditFocusLost", function(self)
        local n = math.max(0, math.min(100, math.floor(tonumber(self:GetText()) or 0)))
        if (tonumber(ns.db.settings.maxLossRisk) or 0) ~= n then
            ns.db.settings.maxLossRisk = n
            ns.Log("INFO", "options", ns.MaxLossRisk() and string.format("max loss risk set to %d%%", n) or "max loss risk off",
                { maxLossRisk = n })
        end
        ns.Fire("SALVAGER_SETTINGS")
    end)
    P.maxLossPct = W.Label(box, "%", "GameFontHighlightSmall")
    P.maxLossPct:SetPoint("LEFT", P.maxLoss, "RIGHT", 3, 0)
    if not popTab then UI.maxLoss = P.maxLoss end   -- (the specs type into it)

    -- Left to right: Gear, Materials, Both (the user's order, 0.3.129).
    local scanBoth = W.Button(box, "Both", 58, function() ns.ScanBoth(true) end,
        "Once: scans the material prices first, then the gear.")
    scanBoth:SetPoint("TOPRIGHT", box, "TOPRIGHT", -8, -22)
    local scanMats = W.Button(box, "Materials", 84, function() ns.Prices.Scan() end,
        "Once: searches each disenchanting material (about 20 seconds) and stores its price.")
    scanMats:SetPoint("RIGHT", scanBoth, "LEFT", -4, 0)
    local scanGear = W.Button(box, "Gear", 58, function() ns.Scanner.Scan(true) end,
        "Once: lists the gear on the auction house and checks each one that is below its buy limit.")
    scanGear:SetPoint("RIGHT", scanMats, "LEFT", -4, 0)
    UI.scanButtons = { scanGear, scanMats, scanBoth }   -- (the specs read them)
    for _, b in ipairs(UI.scanButtons) do W.ReasonTip(b) end
    local onceLabel = W.Label(box, "Scan once", "GameFontHighlightSmall")
    onceLabel:SetPoint("RIGHT", scanGear, "LEFT", -8, 0)
    W.HelpArea(box, onceLabel, "Scan once", "A single scan by hand. Play does all of this by itself, again and again.")

    -- The subtabs (subtabs only on their row): which gear type's filters show. A type the scan skips has a grey
    -- name, and its hover says so.
    local bandOptions = {}
    for _, band in ipairs(ns.LevelBands()) do bandOptions[#bandOptions + 1] = { band.up, band.label } end
    local subBar = W.Bar(box, "subtabs"):Place(48, 8, 8)
    P.typeTabs, P.typeRows = {}, {}
    local function shownKind()
        local k = ns.db.window.scanFilterTab
        return (k == "weapons") and "weapons" or "armor"
    end
    for _, t in ipairs(TYPES) do
        local kind, name = t[1], t[2]
        local b = W.Subtab(subBar, name, function()
            ns.db.window.scanFilterTab = kind
            P.UpdateTypeRows()
        end)
        b:SetScript("OnEnter", function(self)
            W.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(name, 1, 1, 1)
            W.AddHelp(GameTooltip, nil, "The scan's filters for " .. kind .. ": on or off, quality, bands, item levels, and "
                .. "what a deal must cost and make. The Scan List shows both gear types.")
            if not ns.TypeFilter(kind).on then GameTooltip:AddLine("Off: the scan skips " .. kind .. ".", 1, 0.3, 0.3, true) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        subBar:Add(b, 70)
        P.typeTabs[kind] = b
    end

    -- Each type's filters on a panel of its own, at one place; only the subtab's shows. Line 1: on or off and the
    -- search filters; line 2: the buy filters. Both panels lay out alike, so nothing moves on a subtab change.
    local LINE1, LINE2 = -86, -116   -- (the lines' middles)
    for i, t in ipairs(TYPES) do
        local kind, name = t[1], t[2]
        local function tf() return ns.TypeFilter(kind) end
        local panel = CreateFrame("Frame", nil, box)
        panel:SetAllPoints(box)
        local on = W.Check(panel, "Scan " .. kind, nil, function(v) ns.SetGearType(kind, v) end)
        W.Tooltip(on, "Scan " .. kind, "Whether the scan looks at " .. kind .. ". Off, the filters below keep their values.")
        on:SetPoint("LEFT", panel, "TOPLEFT", 6, LINE1)
        local onW = 24 + 2 + math.ceil(tonumber((on.label:GetStringWidth())) or 0)
        local qLabel = W.Label(panel, "Quality", "GameFontHighlightSmall")
        local qDrop = W.Dropdown(panel, 180, {
            { 2, "|cff1eff00Uncommon|r" }, { 3, "|cff0070ddRare|r" }, { 4, "|cffa335eeEpic|r" },
        }, function(q) return tf().qualities[q] end, function(q, v)
            local qs = tf().qualities
            qs[q] = v
            if not (qs[2] or qs[3] or qs[4]) then
                qs[q] = true
                ns.Print("at least one quality must stay on")
            end
            ns.Log("INFO", "options", string.format("%s quality %d = %s", kind, q, tostring(qs[q])),
                { kind = kind, quality = q, on = qs[q] })
            ns.Fire("SALVAGER_SETTINGS")
        end, "Which " .. kind .. " qualities the scan looks at. Uncommon gives dust and essence, rare one shard, epic "
            .. "2-4 shards or Nexus Crystals.", name .. " quality")
        qDrop:SetPoint("LEFT", qLabel, "RIGHT", 6, 0)
        local bLabel = W.Label(panel, "Bands", "GameFontHighlightSmall")
        local bDrop = W.Dropdown(panel, 150, bandOptions,
            function(up) return not tf().levelBandsOff[up] end,
            function(up, v)
                local off = tf().levelBandsOff
                off[up] = (not v) or nil
                local any = false
                for _, band in ipairs(ns.LevelBands()) do if not off[band.up] then any = true end end
                if not any then
                    off[up] = nil
                    ns.Print("at least one band must stay on")
                end
                ns.Log("INFO", "options", string.format("%s level band %s = %s", kind, tostring(up), tostring(not off[up])),
                    { kind = kind, band = up, on = not off[up] })
                ns.Fire("SALVAGER_SETTINGS")
            end,
            "Which item level bands of " .. kind .. " the scan looks at. A band is a range of item levels that "
                .. "disenchants into the same materials. The Limits tab and the Reports' Breakdown, Odds list them.",
            name .. " bands",
            function(names, total)
                if #names == total then return "All" end
                if #names > 3 then return #names .. " bands" end
                return table.concat(names, ", ")
            end)
        bDrop:SetPoint("LEFT", bLabel, "RIGHT", 6, 0)
        local function levelBox(key)
            local e = W.Edit(panel, 34, true)
            e:SetMaxLetters(3)
            e:SetJustifyH("RIGHT")
            e:SetTextInsets(2, 4, 0, 0)
            e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
            e:SetScript("OnEditFocusLost", function(self)
                local n = math.max(0, math.floor(tonumber(self:GetText()) or 0))
                if tf()[key] ~= n then
                    tf()[key] = n
                    ns.Log("INFO", "options", string.format("%s %s = %d", kind, key, n), { kind = kind, [key] = n })
                    ns.Fire("SALVAGER_SETTINGS")
                end
            end)
            return e
        end
        local rLabel = W.Label(panel, "Item level", "GameFontHighlightSmall")
        W.HelpArea(panel, rLabel, "Item level range", "A range of your own, on top of the bands: the scan only lists "
            .. kind .. " whose item level is inside it. 0 = no limit on that side. It must pass both the bands and the range.")
        local lo = levelBox("ilvlMin")
        lo:SetPoint("LEFT", rLabel, "RIGHT", 8, 0)
        local toLabel = W.Label(panel, "to", "GameFontHighlightSmall")
        toLabel:SetPoint("LEFT", lo, "RIGHT", 8, 0)
        local hi = levelBox("ilvlMax")
        hi:SetPoint("LEFT", toLabel, "RIGHT", 10, 0)
        local hint = W.Label(panel, "", "GameFontDisableSmall")
        hint:SetPoint("LEFT", hi, "RIGHT", 8, 0)
        hint:SetWordWrap(false)
        hint:SetText("0 = any")
        local hintW = math.ceil(tonumber((hint:GetStringWidth())) or 0)

        -- Line 2: the least and the most to pay, the least profit (the least return ends line 1).
        local buyAnchor = W.Label(panel, "", "GameFontHighlightSmall")
        buyAnchor:SetPoint("LEFT", panel, "TOPLEFT", 10, LINE2)
        local function money(key, what)
            return W.Money(panel, function(copper)
                tf()[key] = copper
                ns.Log("INFO", "options", string.format("%s %s set to %s", kind, what,
                    copper > 0 and ns.Money(copper, "raw") or "none"), { kind = kind, [key] = copper })
                ns.Fire("SALVAGER_SETTINGS")
            end)
        end
        local minPLabel = W.Label(panel, "Min price", "GameFontHighlightSmall")
        minPLabel:SetPoint("LEFT", buyAnchor, "LEFT", 0, 0)
        W.HelpArea(panel, minPLabel, "Min price", "The least a piece of " .. kind .. " must cost to be a deal: below this "
            .. "buyout it is never listed. All zeroes = no minimum.")
        local minP = money("minPrice", "min price")
        minP:SetPoint("LEFT", minPLabel, "RIGHT", 4, 0)
        local capLabel = W.Label(panel, "Max price", "GameFontHighlightSmall")
        capLabel:SetPoint("LEFT", minP:Right(), "RIGHT", 16, 0)
        W.HelpArea(panel, capLabel, "Max price", "The most you pay for one piece of " .. kind .. ", whatever it is worth. "
            .. "Above this it is never listed. All zeroes = no limit.")
        local maxP = money("maxPrice", "max price")
        maxP:SetPoint("LEFT", capLabel, "RIGHT", 4, 0)
        local mpLabel = W.Label(panel, "Min profit", "GameFontHighlightSmall")
        mpLabel:SetPoint("LEFT", maxP:Right(), "RIGHT", 16, 0)
        W.HelpArea(panel, mpLabel, "Min profit", "The least profit a piece of " .. kind .. " must make on average: it is a "
            .. "deal when it costs no more than its disenchant value minus this.")
        local minPr = money("minProfit", "min profit")
        minPr:SetPoint("LEFT", mpLabel, "RIGHT", 4, 0)
        local mrLabel = W.Label(panel, "Min return", "GameFontHighlightSmall")
        mrLabel:SetPoint("LEFT", hi, "RIGHT", 8 + hintW + 16, 0)
        W.HelpArea(panel, mrLabel, "Min return", "The least return a piece of " .. kind .. " must make as well, in percent "
            .. "of its price: 15 = each 1g 00s 00c you pay must bring 1g 15s 00c back on average. Both rules hold: cheap "
            .. "gear needs the return, expensive gear the profit. 0 = off.")
        local minR = W.Edit(panel, 30, true)
        minR:SetMaxLetters(3)
        minR:SetJustifyH("RIGHT")
        minR:SetTextInsets(2, 4, 0, 0)
        minR:SetPoint("LEFT", mrLabel, "RIGHT", 6, 0)
        minR:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        minR:SetScript("OnEditFocusLost", function(self)
            local n = math.max(0, math.floor(tonumber(self:GetText()) or 0))
            if tf().minReturn ~= n then
                tf().minReturn = n
                ns.Log("INFO", "options", string.format("%s min return set to %d%%", kind, n), { kind = kind, minReturn = n })
                ns.Fire("SALVAGER_SETTINGS")
            end
        end)
        local pct = W.Label(panel, "%", "GameFontHighlightSmall")
        pct:SetPoint("LEFT", minR, "RIGHT", 3, 0)

        local row = { kind = kind, panel = panel, on = on, onW = onW, qLabel = qLabel, qDrop = qDrop, bDrop = bDrop,
            bLabel = bLabel, rLabel = rLabel }
        function row.Update()
            local s = tf()
            on:SetChecked(s.on)
            qDrop:Update()
            bDrop:Update()
            if not lo:HasFocus() then lo:SetText(tostring(s.ilvlMin)) end
            if not hi:HasFocus() then hi:SetText(tostring(s.ilvlMax)) end
            hint:SetText((s.ilvlMin > 0 or s.ilvlMax > 0) and "" or "0 = any")
            minP:Set(s.minPrice or 0)
            maxP:Set(s.maxPrice or 0)
            minPr:Set(s.minProfit or 0)
            if not minR:HasFocus() then minR:SetText(tostring(s.minReturn or 0)) end
        end
        function row.Right() return pct:GetRight() end
        function row.BuyRight() return minPr:Right():GetRight() end
        P.typeRows[i] = row
    end
    if not popTab then UI.typeTabs, UI.typeRows = P.typeTabs, P.typeRows end   -- (the specs read them)
    -- Both panels' columns line up (nothing moves on a subtab change): each control starts where the wider of the
    -- two dropdowns before it ends. The subtab of a type the scan skips: its name grey.
    function P.UpdateTypeRows()
        local qw, bw, ow = 0, 0, 0
        local shown = shownKind()
        for _, r in ipairs(P.typeRows) do ow = math.max(ow, r.onW) end
        for _, r in ipairs(P.typeRows) do
            r.Update()
            qw = math.max(qw, tonumber((r.qDrop:GetWidth())) or 0)
            bw = math.max(bw, tonumber((r.bDrop:GetWidth())) or 0)
            r.panel:SetShown(r.kind == shown)
            local tab = P.typeTabs[r.kind]
            tab:SetSelected(r.kind == shown)
            local fs = tab.GetFontString and tab:GetFontString()
            if fs then
                if not ns.GearTypeOn(r.kind) then fs:SetTextColor(0.5, 0.5, 0.5)
                elseif r.kind == shown then fs:SetTextColor(1, 1, 1)
                else fs:SetTextColor(1, 0.82, 0) end
            end
        end
        for _, r in ipairs(P.typeRows) do
            r.qLabel:ClearAllPoints()
            r.qLabel:SetPoint("LEFT", r.on, "LEFT", ow + 16, 0)
            r.bLabel:ClearAllPoints()
            r.bLabel:SetPoint("LEFT", r.qDrop, "LEFT", qw + 14, 0)
            r.rLabel:ClearAllPoints()
            r.rLabel:SetPoint("LEFT", r.bDrop, "LEFT", bw + 16, 0)
        end
    end

    local settingsRows = {
        { left = function() return P.maxLossPct:GetRight() end, right = onceLabel },
        { left = function() return P.typeRows[1].Right() end, right = box, edge = true },
        { left = function() return P.typeRows[2].Right() end, right = box, edge = true },
        { left = function() return P.typeRows[1].BuyRight() end, right = box, edge = true },
        { left = function() return P.typeRows[2].BuyRight() end, right = box, edge = true },
    }
    function P.settingsNeed()
        local l, r = box:GetLeft(), box:GetRight()
        if not (l and r) then return 0 end
        local most = 0
        for _, row in ipairs(settingsRows) do
            local a = row.left()
            local b = row.right:GetLeft()
            if row.right.GetObjectType and row.right:GetObjectType() == "FontString" then
                local rr = row.right:GetRight()
                if rr then b = rr - (tonumber((row.right:GetStringWidth())) or 0) end
            end
            if row.edge then b = r end
            if a and b then most = math.max(most, (a - l) + (row.edge and 10 or 24) + (r - b)) end
        end
        return math.ceil(most)
    end

end

-- Builds the window (host nil) or the pop-out of its Arcane Salvager tab (host: Widgets.PopOuts), with
-- fresh widgets; a pop-out is the window on that tab, without the tabs and the title bar's own buttons.
local function build(host)
    rows, headers, headerHelp, tabs, P, groupTitles, dividers, ROWS = {}, {}, {}, {}, {}, {}, {}, 15
    subTexts = {}
    popTab = host and host.tab or nil
    local me = inst.Current()
    local function own(fn) return inst.On(me, fn) end
    if host then
        UI.view, UI.offset, UI.listBottom, UI.textNeed, UI.tableNeed, UI.leastHeight = host.tab, 0, nil, nil, nil, nil
        f = W.Window(host.global, host.title, host.key, WIDTH, HEIGHT, MIN_W, MIN_H, "vertical")
        f.layoutName = host.key
    else
        f = CreateFrame("Frame", "SalvagerFrame", UIParent, "BasicFrameTemplateWithInset")
        f.layoutName = "main"
    end
    f.minWidth = MIN_W
    -- The Gear view's settings block is content too (Widgets.ControlsWidth): its rows, plus its 10 px insets.
    f.extraNeed = own(function()
        if not (P.settingsBox and P.settingsBox:IsShown() and P.settingsNeed) then return 0 end
        return P.settingsNeed() + 20
    end)
    if not host then placeMain() end

    ---------------------------------------------------------------- footer: the other windows; run and buy
    -- (UI.md Controls 1 and 7: nothing but the tabs under the title bar. The buttons that open the other windows are
    -- one group at the left of the footer, away from the tabs; the run buttons and "Buy Top", the main action, at
    -- its right end, left of the resize grip.)
    P.footerBar = W.Bar(f, "footer"):PlaceBottom(6, 10, 24)
    UI.footerBar = P.footerBar
    -- Play and Stop are one toggle (the user, 2026-11-27): the play arrow while no scan runs, the stop square while
    -- one does (Play's auto scan, or a scan once); its tooltip says what the click does.
    playButton = W.PlayToggle(P.footerBar, 24, own(function()
        if not ns.Queue.open then return end
        if UI.Running() then ns.Scanner.Stop() else ns.Scanner.Play() end
    end))
    playButton:SetMotionScriptsWhileDisabled(true)
    playButton:SetScript("OnEnter", function(self)
        W.TipOwner(self, "ANCHOR_RIGHT")
        if UI.Running() then
            GameTooltip:SetText("Stop", 1, 1, 1)
            W.AddHelp(GameTooltip, nil, "Ends auto scanning and cancels the scan that is running. The gear found so far stays "
                .. "in the list.")
        else
            GameTooltip:SetText("Play", 1, 1, 1)
            local s = ns.db.settings
            local every = s.priceRescan
            if ns.Live.Usable() then
                W.AddHelp(GameTooltip, nil, "Live scan: each short round looks at the cheapest listings of a few qualities, gear "
                    .. "types and item level bands, searches only the gear that changed, and makes the top deals current "
                    .. "again; then it rests " .. s.liveInterval .. " seconds, so the auction house is free when you click "
                    .. "Buy. Nothing is sent for 3 seconds after a Buy click.")
                W.AddHelp(GameTooltip, nil, "If the auction house does not sort the listings by price, Play scans full rounds "
                    .. "(every page) every " .. s.autoInterval .. " seconds instead, for this session; the status says so.")
            else
                W.AddHelp(GameTooltip, nil, "Full rounds this session (the auction house did not sort the listings by price): "
                    .. "scans every page of the gear now and again every " .. s.autoInterval .. " seconds.")
            end
            W.AddHelp(GameTooltip, nil, (every > 0 and ("Material prices are scanned again when they are older than " .. every
                .. " minutes. ") or "Material prices are not scanned again (see the options). ")
                .. "You still click Buy yourself. Click again to stop.")
        end
        if self.reason then GameTooltip:AddLine(self.reason, 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    playButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.playButton = playButton   -- (the specs click it)
    spinner = W.Spinner(f, 18)   -- (with the status, under the list)

    -- (No window buttons here since 0.4.0, the user: the other windows open from the mini panel, always on, SDD 127.
    -- The footer holds the status, the gold, the bags, Play and Buy Top; Options is a gear icon in the title bar.)
    -- At the bottom right, left of the resize grip: "Buy Top" buys the best auction of the list (the click is the
    -- hardware event the purchase needs). Left of it, what the addon is doing now (scanning, searching), the
    -- spinner before it; the footer takes the room on the left.
    -- (Its global name: the "Salvager Buy" macro clicks it, /click SalvagerBuyTopButton, SDD 127. With the main
    -- window hidden or the button off, a click does nothing.)
    buyTop = W.Button(P.footerBar, "Buy Top", 80, own(function(self)
        if not (f:IsVisible() and self:IsEnabled()) then return end
        local d = topDeal()
        if d and not d.wait then
            ns.Scanner.Buy(d, true)
            updateBuyTop()   -- (the click's "..." at once, not at the next refresh)
        end
    end), nil, not host and "SalvagerBuyTopButton" or nil)
    P.footerBar:AddRight(buyTop, 80)
    P.footerBar:AddRight(playButton, 24, 12)
    -- Left of Play: the bag space, and your gold right next to it (one group: gold, bags, Play), readouts (not
    -- buttons, UI.md Controls 7 and 11); the bag space as the Ledger's Purchases view shows it. Each box is as wide as
    -- the text it shows (UI.fitReadouts, each refresh), measured by its own font string with its coin icons at their
    -- real size; the footer keeps room for their widest values. (Until 0.3.151 the gold sat in a fixed box sized
    -- from the small font's meter, which the client's coin icons outgrew: the gold was cut, far from the bags.)
    local function measure(label, text)
        local before = label:GetText()
        label:SetWidth(0)
        label:SetText(text)
        local m = label.GetUnboundedStringWidth or label.GetStringWidth
        local w = tonumber((m(label))) or W.TextWidth(text)
        label:SetText(before)
        return w
    end
    bags = W.Label(P.footerBar, "", "GameFontHighlightSmall")
    bags:SetJustifyH("RIGHT")
    bags:SetWordWrap(false)
    bags.uiKind = "readout"
    local bagW = math.ceil(measure(bags, ns.LedgerWindow.BagText()) or 60) + 4
    bags:SetWidth(bagW)
    P.footerBar:AddRight(bags, bagW, 12)
    bags.helpArea = W.HelpArea(P.footerBar, bags, "Bag space", ns.LedgerWindow.BAG_HELP)
    gold = W.Label(P.footerBar, "", "GameFontHighlightSmall")
    gold:SetJustifyH("RIGHT")
    gold:SetWordWrap(false)
    gold.uiKind = "readout"
    -- (As wide as the gold it shows now, UI.fitReadouts; the footer's need is measured from it, bar:Need.)
    local goldW = math.ceil(measure(gold, ns.Money(GetMoney() or 0, "raw")) or 60) + 4
    gold:SetWidth(goldW)
    P.footerBar:AddRight(gold, goldW, 8)
    gold.helpArea = W.HelpArea(P.footerBar, gold, "Gold", "The gold you have now.")
    function UI.fitReadouts()
        for _, r in ipairs({ bags, gold }) do
            local text = r:GetText() or ""
            r:SetWidth(text == "" and 1 or math.ceil(measure(r, text) or 0) + 4)
        end
    end
    UI.gold, UI.bags = gold, bags   -- (the specs read them)
    buyTop:SetMotionScriptsWhileDisabled(true)
    buyTop:SetScript("OnEnter", own(function(self)
        self.hover = true
        buyTopTooltip(self)
    end))
    buyTop:SetScript("OnLeave", function(self)
        self.hover = false
        GameTooltip:Hide()
    end)
    UI.buyTop = buyTop
    -- Above "Buy Top", right-aligned to it: the icon and the name of the gear the next click buys, on the
    -- footer's lower line of text (36 to 50 px above the window's bottom, over the buttons' top at 34).
    topItem = CreateFrame("Button", nil, f)
    topItem:SetHeight(14)
    topItem:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 36)
    topItem.text = topItem:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topItem.text:SetPoint("RIGHT", topItem, "RIGHT", 0, 0)
    topItem.text:SetJustifyH("RIGHT")
    topItem.text:SetWordWrap(false)
    topItem.icon = topItem:CreateTexture(nil, "ARTWORK")
    topItem.icon:SetSize(14, 14)
    topItem.icon:SetPoint("RIGHT", topItem.text, "LEFT", -3, 0)
    topItem:SetWidth(1)   -- set from the text in updateBuyTop (anchoring it to its own icon is a loop the client refuses)
    -- Its hover: our tooltip of what Buy Top buys (topItemTooltip: the deal lines of its Gear row, never the game's
    -- item tooltip, the user 2026-11-29); a click selects it, as a click on its row does (Scanner.Select).
    topItem:SetScript("OnEnter", own(function(self)
        self.hover = true
        topItemTooltip(self)
    end))
    topItem:SetScript("OnClick", own(function(self)
        if self.deal then
            ns.Scanner.Select(self.deal)
            ns.GearWindow.Open(self.deal)
        end
    end))
    topItem:SetScript("OnLeave", function(self)
        self.hover = false
        GameTooltip:Hide()
    end)
    UI.topItem = topItem
    -- What the addon is doing now ("Live: ..."), at the left end of the footer's row of buttons, the spinner after it
    -- (the user, 2026-11-29: the Live label and its info at the left; the Materials window has its status there too).
    status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("LEFT", P.footerBar, "LEFT", 2, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    spinner:SetPoint("LEFT", status, "RIGHT", 6, 0)
    P.footerBar:Track(status, "L")
    UI.status = status   -- (the specs read it)
    -- The Materials tab's footer, as the Materials window's (its pop-out): the status at the left, Scan owned and Scan
    -- materials at the right; no gold, bags, Play or Buy Top there (the user, 2026-11-29: the tab looks as the window).
    P.materialsFooter = W.Bar(f, "footer"):PlaceBottom(6, 10, 24)
    P.materialsFooter:AddRight(ns.Materials.ScanAllButton(P.materialsFooter), 115)
    scanOwned = ns.Materials.ScanOwnedButton(P.materialsFooter)
    P.materialsFooter:AddRight(scanOwned, 96)
    P.materialsFooter:Track(status, "L")
    P.materialsFooter:Hide()
    UI.materialsFooter = P.materialsFooter

    buildSettings()

    ---------------------------------------------------------------- tabs, right under the title bar
    -- The row holds the tabs only (UI.md Controls 3): the pop-out, the materials' filter and Scan owned are on the
    -- Materials view's filter row, the gold in the footer.
    P.tabBar = W.Bar(f, "tabs"):Place(TABS_TOP)
    UI.tabBar = P.tabBar
    for _, t in ipairs(UI.TABS) do
        local b = W.Tab(P.tabBar, t[2], own(function()
            scrollOf()[UI.view] = UI.offset   -- (kept for the way back)
            UI.view = t[1]
            ns.db.window.view = t[1]
            UI.Refresh()
        end))
        tabs[t[1]] = b
        P.tabBar:Add(b, 90)
    end
    W.Tooltip(tabs.deals, "Scan", "The gear on the auction house that costs no more than its buy limit, best profit "
        .. "first, with the scan settings. Click a row for its Gear details.")
    W.Tooltip(tabs.materials, "Materials", "Prices, stock and break-even of the disenchanting materials.")
    -- (A pop-out has no tabs: its view starts right under the title bar.)
    if host then P.tabBar:Hide() else UI.tabs = tabs end   -- (the specs read them)
    W.Tooltip(tabs.salvager, "Arcane Salvager", "The Arcane Salvager recipe's items with their prices and best times, "
        .. "and one craft in money: its cost, craft or buy, the profit of crafting and selling one.")
    W.Tooltip(tabs.limits, "Limits", "The buy limits per item level band, for armor and for weapons: the recommended "
        .. "one, or your own.")

    -- The Materials view's filter row: the filter at the left, its actions at the right end.
    P.materialsBar = W.Bar(f, "filters"):Place(FILTERS_TOP - shift())
    UI.materialsBar = P.materialsBar
    materialsOnly = ns.Materials.DataOnlyCheck(P.materialsBar)
    P.materialsBar:AddCheck(materialsOnly)
    -- (Its pop-out button is in the title bar, as every tab's (SDD 138). The help at the filter row's right end, and
    -- Scan owned in the footer, as in the Materials window.)
    P.materialsHelp = W.HelpButton(P.materialsBar, "Materials", ns.Materials.HelpLines)
    P.materialsBar:AddRight(P.materialsHelp, 22)
    P.materialsBar:Hide()
    -- The Arcane Salvager view's filter row: no filter, its Scan at the right end (UI.md Controls 6). Its statement
    -- under the table (placed in UI.Refresh).
    P.salvagerBar = W.Bar(f, "filters"):Place(FILTERS_TOP - shift())
    UI.salvagerBar = P.salvagerBar
    P.salvagerBar:AddRight(ns.SalvagerTab.ScanButton(P.salvagerBar), 64)
    P.salvagerBar:Hide()
    -- The Limits view: the Limits table with its filter row (LimitsWindow.lua; its pop-out is the Limits window).
    P.limits = ns.LimitsWindow.Content(f, FILTERS_TOP - shift(), own(function() UI.Refresh() end))
    P.limits.bar:Hide()
    P.limits.list:Hide()
    if not host then UI.limits = P.limits end   -- (the specs read it)
    P.statement, P.profit = ns.SalvagerTab.BuildStatement(f)
    P.statement:Hide()
    P.profit:Hide()
    -- One Collapse all / Expand all for Craft Cost and Craft Profit, on the line over Craft Cost (SDD 149).
    -- (The + / - at the left end of Craft Cost's title band, its arrow one step right; Craft Profit's in line with it.)
    P.salvAll = W.GroupAllButton(P.statement)
    P.statement.groupAllSlot, P.profit.groupAllSlot = true, true
    UI.salvagerAll = P.salvAll

    ---------------------------------------------------------------- the list, in its own sunken panel
    -- (Its top follows the view: under the settings block or the filter row. Its bottom leaves room for the
    -- footer's two lines and its row of buttons.)
    P.inset = W.Panel(f, 0, 0, 0, 0.5)
    UI.listArea = P.inset   -- (the specs put the mouse on it)
    P.inset:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -(SETTINGS_TOP + SETTINGS_H + 4 - shift()))
    P.inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, UI.listBottom or LIST_BOTTOM)
    titleBand = P.inset:CreateTexture(nil, "BACKGROUND", nil, 1)
    titleBand:SetPoint("TOPLEFT", P.inset, "TOPLEFT", 1, -1)
    titleBand:SetPoint("TOPRIGHT", P.inset, "TOPRIGHT", -1, -1)
    titleBand:SetHeight(ROW_H)
    titleBand:SetColorTexture(1, 1, 1, 0.07)
    UI.titleRule = W.TitleRule(P.inset, titleBand, 0, 1)   -- (the line under the title row, UI.md Tables 21)

    local list = CreateFrame("Frame", nil, P.inset)
    list:SetPoint("TOPLEFT", P.inset, "TOPLEFT", 2, -1)
    list:SetPoint("BOTTOMRIGHT", P.inset, "BOTTOMRIGHT", -20, 2)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", own(function(_, delta)
        UI.offset = math.max(0, UI.offset - delta * 3)
        draw()
    end))
    UI.list = list
    if list.SetClipsChildren then list:SetClipsChildren(true) end
    -- What the list's columns and marks mean: the first thing on the row of column titles.
    helpButton = W.HelpButton(list, own(function()
        return UI.view == "materials" and "Materials" or (UI.view == "salvager" and "Arcane Salvager") or "Scan"
    end), own(helpLines), { left = true })
    helpButton:SetSize(20, 20)
    -- The Scan List's Collapse all / Expand all (SDD 149; the user, 2026-12-02): the + / - in the title band, at its
    -- left end over the headings' arrows.
    P.gearAll = W.GroupAllButton(list)
    UI.gearAll = P.gearAll

    -- Scroll bar on the right, inside the panel.
    local bar = W.ScrollBar(P.inset, own(function(value)
        if value ~= UI.offset then
            UI.offset = value
            draw()
        end
    end))
    bar:SetPoint("TOPRIGHT", P.inset, "TOPRIGHT", -3, -ROW_H - 3)
    bar:SetPoint("BOTTOMRIGHT", P.inset, "BOTTOMRIGHT", -3, 3)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", list:GetScript("OnMouseWheel"))
    UI.bar = bar
    -- The column chooser: at the right end of the title band, over the scroll bar (the list ends before it).
    columnsButton = W.ColumnChooser(P.inset, own(function()
        local view, entries = VIEWS[UI.view], {}
        for i, name in ipairs(view.header) do entries[i] = { key = name, locked = i == 1 and W.FIRST_COLUMN_REASON or nil } end
        if view.actionTitle then entries[#entries + 1] = { key = view.actionTitle, locked = W.ACTION_COLUMN_REASON } end
        return view.id, entries
    end), function() UI.Refresh() end)
    columnsButton:SetPoint("TOPRIGHT", P.inset, "TOPRIGHT", -3, -4)
    UI.columnsButton = columnsButton
    UI.headers = headers
    -- The title over the rows' buttons (Buy, AH).
    actionHeader = list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    actionHeader:SetHeight(ROW_H)
    actionHeader:SetWidth(64)
    actionHeader:SetJustifyH("CENTER")
    actionHeader:SetPoint("TOPRIGHT", list, "TOPRIGHT", -4, 0)
    UI.actionHeader, UI.rows = actionHeader, rows   -- (the fit spec measures them)
    -- (The checks outside the addon read the table from its frame: the sim gate, the layout dump.)
    list.tableParts = { headers = headers, rows = rows, action = actionHeader, view = UI.view, subs = subTexts }
    UI.subs = subTexts
    for i = 1, MAX_COLS do
        local h = list:CreateFontString(nil, "OVERLAY", W.TITLE_FONT)
        h.measureFont = W.TITLE_FONT
        h:SetHeight(ROW_H)
        h:SetWordWrap(true)   -- (a long title takes two lines)
        headers[i] = h
        -- A title's second line (view.subs: the range's "low - avg - high"), grey, under it.
        local s = list:CreateFontString(nil, "OVERLAY", W.SUB_FONT)
        s.measureFont = W.SUB_FONT
        s:SetHeight(W.SUB_H)
        s:SetWordWrap(false)
        s:SetPoint("TOPLEFT", h, "TOPLEFT", 0, -(ROW_H - 5))
        s:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, -(ROW_H - 5))
        s:Hide()
        subTexts[i] = s
        -- An invisible area over the title, for its help text.
        local area = CreateFrame("Frame", nil, list)
        area:SetAllPoints(h)
        area:EnableMouse(true)
        area:SetScript("OnEnter", function(self)
            local help, col = rawget(self, "help"), rawget(self, "sortCol")
            if not (help or col) then return end
            W.TipOwner(self, "ANCHOR_TOP")
            local lines = {}
            for n = 2, #(help or {}) do lines[#lines + 1] = help[n] end
            W.AddHelp(GameTooltip, help and help[1] or tostring(rawget(self, "title") or ""), lines)
            if col then
                local view = VIEWS[UI.view]
                W.AddHelp(GameTooltip, nil, W.SortHint({ view and view.header[col] }), 0.5, 0.8, 1)
            end
            GameTooltip:Show()
        end)
        area:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- A click on a title sorts the list by it (Widgets.SortClick), again the other way round. Profit and Avg
        -- return also set the scan's order (dealSort: what each scan checks first and Buy Top buys first).
        area:SetScript("OnMouseUp", own(function(self)
            local col, sortKey = rawget(self, "sortCol"), rawget(self, "sortKey")
            if not col then return end
            local view = VIEWS[UI.view]
            local id = view.id == "deals" and "main.deals" or view.id
            local st = W.SortState(id, true)
            local by, desc = UI.SortOfView(view)
            if st.key == nil and by then st.key, st.desc = view.header[by], desc end
            local cols = {}
            for n, t in ipairs(view.header) do cols[n] = { t } end
            local plain = {}   -- (a Gear group row is not a heading here: it sorts with its auctions)
            for _, r in ipairs(UI.Unsorted(UI.view)) do plain[#plain + 1] = { cells = r.cells, sort = r.sort } end
            W.SortClick(st, cols, col, plain)
            if sortKey and ns.db.settings.dealSort ~= sortKey then
                ns.db.settings.dealSort = sortKey
                ns.Scanner.Sort()
            end
            ns.Log("INFO", "ui", string.format("%s listed by %s", UI.view == "deals" and "deals" or UI.view,
                tostring(view.header[col])))
            UI.offset = 0
            UI.Refresh()
        end))
        area:Hide()
        headerHelp[i] = area
    end
    for r = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -r * ROW_H)
        row:SetPoint("RIGHT", list, "RIGHT", 0, 0)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        if r % 2 == 0 then
            -- Every second row a shade lighter, so the list reads as lines.
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints()
            stripe:SetColorTexture(1, 1, 1, 0.035)
            row.stripe = stripe
        end
        -- An unusually high average return (UI.HighReturn): an orange tint over the row, with "!" after its buyout.
        row.tint = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.tint:SetAllPoints()
        row.tint:SetColorTexture(unpack(UI.HIGH_TINT[1]))
        row.tint:Hide()
        W.HeadingStrip(row)   -- (a group's heading strip; the light stripes under it)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.cells = {}
        for i = 1, MAX_COLS do
            local fs = row:CreateFontString(nil, "OVERLAY", W.CELL_FONT)
            fs.measureFont = W.CELL_FONT
            fs:SetHeight(ROW_H)
            fs:SetWordWrap(false)
            if i == 1 then fs.canCut = true end   -- (the label gives way on a narrow screen: "...", the name on hover)
            row.cells[i] = fs
        end
        -- Over the profit cell, the deal's outcomes; over a highlighted buyout, why it is highlighted (SDD 116). The
        -- rest of the row has the row's own lines, the name the item's tooltip (row.nameArea, UI.md Tables 28). A click
        -- on them is a click on the row.
        local function cellArea(i, show)
            local a = CreateFrame("Button", nil, row)
            a:SetAllPoints(row.cells[i])
            a:SetScript("OnEnter", own(function(self)
                row:LockHighlight()
                if not show(self, row.item) then rowTooltip(row) end
            end))
            a:SetScript("OnLeave", function()
                row:UnlockHighlight()
                GameTooltip:Hide()
            end)
            a:SetScript("OnClick", function() local fn = row:GetScript("OnClick") if fn then fn(row) end end)
            a:Hide()
            return a
        end
        local function itemDeal(item)
            return UI.view == "deals" and item and (item.deal or (item.group and ns.Scanner.Cheapest(item.group.deals)))
        end
        row.rangeArea = cellArea(5, function(self, item)
            local d = itemDeal(item)
            if not d then return false end
            UI.RangeTooltip(self, d)
            return true
        end)
        row.buyoutArea = cellArea(4, function(self, item)
            if not (itemDeal(item) and item.high) then return false end
            W.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Unusually high return", 1, 0.5, 0.25)
            W.AddHelp(GameTooltip, nil, highHelp())
            GameTooltip:Show()
            return true
        end)
        row.nameArea = W.NameArea(row, row.cells[1], own(function() rowTooltip(row, true) end))
        row.buy = W.Button(row, "Buy", 64, function()
            local item = row.item
            if not item then return end
            if item.ah then ns.Auction.Open(item.itemID, VIEWS[UI.view] and VIEWS[UI.view].ahTab) return end
            local deal = item.deal or (item.group and ns.Scanner.Cheapest(item.group.deals))
            if deal then
                ns.Scanner.Buy(deal)
                UI.Refresh()   -- (the click's "..." at once, not at the next refresh)
            end
        end)
        -- Off, the reason shows on hover.
        row.buy:SetMotionScriptsWhileDisabled(true)
        row.buy:HookScript("OnEnter", function(self)
            local tip = row.item and row.item.ah and self.tip or nil   -- (Sell or Buy: which tab it opens)
            local reason = not rawget(self, "quiet") and self.reason or nil   -- (on its way: no red line, UI.BuyLook)
            if not (reason or tip) then return end
            W.TipOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(self:GetText() or "", 1, 1, 1)
            if tip then GameTooltip:AddLine(tip, 1, 0.82, 0, true) end
            if reason then GameTooltip:AddLine(reason, 1, 0.3, 0.3, true) end
            GameTooltip:Show()
        end)
        row.buy:HookScript("OnLeave", function() GameTooltip:Hide() end)
        row.warn = CreateFrame("Frame", nil, row)
        row.warn:SetSize(18, 18)
        row.warn:SetPoint("RIGHT", row.buy, "LEFT", -4, 0)
        local warnIcon = row.warn:CreateTexture(nil, "ARTWORK")
        warnIcon:SetAllPoints()
        warnIcon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
        row.warn:EnableMouse(true)
        row.warn:SetScript("OnEnter", function(self)
            local sug = row.item and row.item.suggest
            if not sug then return end
            W.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Below your break-even", 1, 0.3, 0.3)
            W.AddHelp(GameTooltip, nil, ns.Materials.WarnText(sug))
            GameTooltip:Show()
        end)
        row.warn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.warn:Hide()
        row.toggle = row:CreateTexture(nil, "ARTWORK")
        row.toggle:SetSize(14, 14)
        row.toggle:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.toggle:Hide()
        -- A group heading opens and closes; an auction's row shows its Gear details; a material its breakdown.
        row:SetScript("OnClick", own(function(self)
            local item = self.item
            if item and item.onClick then
                item.onClick()
            elseif item and item.deal then
                -- (Selecting a gear stops the auto scan and searches it again, SDD 145.)
                ns.Scanner.Select(item.deal)
                ns.GearWindow.Open(item.deal)
            elseif item and UI.view == "materials" then
                ns.RowClick(item)
            end
        end))
        row.buy:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row:SetScript("OnEnter", own(rowTooltip))
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[r] = row
    end
    bigSpinner = W.Spinner(list, 64)
    bigSpinner:SetPoint("CENTER", list, "CENTER", 0, 10)
    bigSpinnerText = list:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bigSpinnerText:SetPoint("TOP", bigSpinner, "BOTTOM", 0, -6)

    -- Two texts under the list, over the footer's row: what the last scan found, then the gear closest to its limit.
    -- Never cut (0.4.0, the user: "no truncated text"): each wraps in the room left of the status and the gear Buy
    -- Top buys, and the list's bottom moves up to make room for their lines (UI.layoutFooter, UI.md Layout 6).
    footer2 = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer2:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 36)
    footer2:SetJustifyH("LEFT")
    footer2:SetWordWrap(true)
    footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", footer2, "TOPLEFT", 0, 2)
    footer:SetJustifyH("LEFT")
    footer:SetWordWrap(true)
    UI.footerLines = { footer, footer2 }

    -- A pop-out: its window sizes itself (Widgets.Window, the height only); its button puts the tab back.
    if host then
        f.onResize = own(function() if not UI.fitting then draw() end end)
        UI.pops.TitleButton(f, host.tab)
        return
    end
    finishMain()
end

--- Minimize: the main window hides, the other windows stay, the mini panel shows (scans go on).
function UI.Minimize()
    if not f then return end
    UI.minimizing = true
    f:Hide()
    UI.minimizing = false
    ns.MiniPanel.Show()
    ns.Log("INFO", "ui", "main window minimized")
end

--- Who opens a window now (Widgets.Window keeps it as the window's owner): the mini panel while one of its buttons
--- runs, else the main window while it shows, else nobody (the window stays on its own).
function W.Opener()
    if W.opening then return W.opening end
    return (f and f:IsShown()) and "main" or "panel"
end

--- Hides the windows the main window opened (owner "main"), without changing what is remembered as open. The ones
--- opened from the mini panel stay. Each on its own: one that fails does not keep the others open.
function UI.HideOthers()
    local n = 0
    for _, w in ipairs(W.windows) do
        local x = w.frame
        if x ~= f and not rawget(x, "launcher") and x:IsShown() and rawget(x, "owner") ~= "panel" then
            local ok, err = pcall(x.Hide, x)
            if ok then
                n = n + 1
            else
                ns.Log("ERROR", "ui", string.format("Lua error closing %s: %s", tostring(x:GetName()), tostring(err)))
            end
        end
    end
    if n > 0 then ns.Log("INFO", "ui", string.format("main window closed: %d windows closed with it", n), { closed = n }) end
end

--- The windows that were open last time, again (with the main window, when the setting is on).
function UI.RestoreWindows()
    if not ns.db.settings.restoreWindows then return end
    ns.LedgerWindow.Restore()
    ns.LogWindow.Restore()
    UI.pops.Restore()
    ns.Market.Restore()
    ns.Reports.Restore()
    ns.Reports.pops.Restore()
    ns.LedgerWindow.pops.Restore()
    ns.Market.pops.Restore()
    ns.Tracker.Restore()
end

--- Only the auction house window (the game's, or another addon's): the Salvager windows close, scans and
--- checks go on. (The auction house window is open already: it is not shown here, another addon may keep
--- the game's one out of sight on purpose.)
function UI.ToAuctionHouse()
    if f then f:Hide() end
end

-- On the auction house window: a button that brings the Salvager windows back. On the game's window and on
-- ForeverForge's (which hides the game's), above the top right corner: the space under the window holds the
-- game's tabs and other addons' buttons. It can be dragged anywhere around the window; the place is kept.
local AH_WINDOWS = { "AuctionHouseFrame", "ForeverForgeAuctionFrame" }
local ahButtons = {}

local function placeAhButton(b, host)
    b:ClearAllPoints()
    local p = ns.db.windows.ahButton
    if type(p) == "table" and tonumber(p.x) and tonumber(p.y) then
        b:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", p.x, p.y)
    else
        b:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -30, 2)
    end
end

local function addAuctionHouseButtons()
    for _, name in ipairs(AH_WINDOWS) do
        local host = _G[name]
        if host and not ahButtons[name] then
            local b = W.Button(host, "Salvager", 90, function() UI.Toggle() end,
                "Opens the Salvager windows over the auction house (and closes them again). Drag it to move it; "
                .. "it stays where you put it.")
            if b.SetFrameLevel and host.GetFrameLevel then b:SetFrameLevel((host:GetFrameLevel() or 0) + 50) end
            b:SetMovable(true)
            b:RegisterForDrag("LeftButton")
            b:SetScript("OnDragStart", function(self) self:StartMoving() end)
            b:SetScript("OnDragStop", function(self)
                self:StopMovingOrSizing()
                -- Kept as an offset from the window's top right corner, for both windows.
                local right, top = host:GetRight(), host:GetTop()
                local bRight, bBottom = self:GetRight(), self:GetBottom()
                if right and top and bRight and bBottom then
                    ns.db.windows.ahButton = { x = math.floor(bRight - right + 0.5), y = math.floor(bBottom - top + 0.5) }
                end
                for n, other in pairs(ahButtons) do placeAhButton(other, _G[n]) end
            end)
            placeAhButton(b, host)
            ahButtons[name] = b
        end
    end
end

function UI.Frame() return f end

-- A build that fails leaves a half-made window: the error goes to the Log too, not only to the game's error box.
local function ensure()
    if inst.main then return end
    local ok, err = pcall(inst.New, {}, function() build(nil) end, true)
    if not ok then
        ns.Log("ERROR", "ui", "Lua error building the main window: " .. tostring(err))
        error(err, 0)
    end
end

-- Every tab but Scan (key "deals", "Gear" before 0.4.22) pops out into a window of its own (SDD 138): Arcane Salvager
-- into an instance of this window, Materials into the Materials window (MaterialsWindow.lua), Limits into the Limits
-- window (LimitsWindow.lua; both with their names and places from before). Scan is the main window's own tab (the
-- user, 2026-11-29): its pop-out icon is off with the reason (UI.md Actions 3; the icon keeps its place).
UI.GEAR_STAYS = "Scan is the main window's own tab: it stays here."
UI.pops = W.PopOuts({ name = "", key = "main", keys = { materials = "materials", limits = "limits" },
    globals = { materials = "SalvagerMaterialsFrame", salvager = "SalvagerSalvagerPopOut",
        limits = "SalvagerLimitsFrame" },
    fixed = { deals = UI.GEAR_STAYS },
    tabs = UI.TABS,
    build = function(h)
        if h.tab == "materials" then return ns.Materials.Build(h) end
        if h.tab == "limits" then return ns.LimitsWindow.Build(h) end
        return inst.New({ tab = h.tab }, function() build(h) end).f
    end,
    show = function(tab) UI.ShowView(tab) end,
    current = function() return inst.main and inst.With(inst.main, function() return UI.view end) or nil end,
    refresh = function()
        UI.Refresh()
        if ns.Materials.Refresh then ns.Materials.Refresh() end
        if ns.LimitsWindow.IsPoppedOut() then ns.LimitsWindow.Refresh() end
    end })

-- The pop-outs' status (the Live countdown) and Buy Top follow the auction house as the window's do (below).
local popStatusAt, popBusy = 0, false
ns.OnTick(function()
    local busy = ns.Scanner.BuyBusy() ~= nil
    local due = ns.Scanner.auto and GetTime() - popStatusAt >= 0.5
    if not due and busy == popBusy then return end
    if due then popStatusAt = GetTime() end
    local changed = busy ~= popBusy
    popBusy = busy
    for _, t in ipairs(inst.all) do
        if t.tab and t.f and t.f:IsVisible() then
            if changed then inst.With(t, draw) else inst.With(t, UI.SetStatus, true) end
        end
    end
end)

--- Shows the window on a tab ("deals": Gear, "materials", "salvager", "limits"); a tab in its own window comes to the
--- front.
function UI.ShowView(tab)
    if UI.pops.IsOut(tab) then UI.pops.frames[tab]:Raise() return end
    ensure()
    if UI.view ~= tab then scrollOf()[UI.view] = UI.offset end
    UI.view = tab
    ns.db.window.view = tab
    if f:IsShown() then UI.Refresh() else f:Show() end
end

function UI.Toggle()
    ensure()
    f:SetShown(not f:IsShown())
end

function UI.Show()
    ensure()
    f:Show()
end

for _, e in ipairs({ "SALVAGER_PRICES", "SALVAGER_PRICES_DONE", "SALVAGER_SCAN", "SALVAGER_DEALS", "SALVAGER_LISTINGS",
    "SALVAGER_LEDGER", "SALVAGER_SETTINGS" }) do
    ns.On(e, function() UI.RequestRefresh() end)
end

ns.On("AUCTION_HOUSE_SHOW", function()
    ns.SettleSalvager()
    addAuctionHouseButtons()
    -- (Another addon may build its auction window a moment after this event.)
    C_Timer.After(0.5, addAuctionHouseButtons)
    C_Timer.After(2, addAuctionHouseButtons)
    if ns.db.settings.autoOpen then
        UI.Show()
        -- The layout of last time: the windows that were open, and the tab that was showing. (Also when the
        -- main window was open already: then it gets no OnShow.)
        UI.RestoreWindows()
    end
    UI.Refresh()
end)
ns.On("AUCTION_HOUSE_CLOSED", function() UI.Refresh() end)
-- Bag counts (the Bags column, the Sell and Buy buttons' tooltips) follow the bags.
ns.On("BAG_UPDATE_DELAYED", function() UI.RequestRefresh() end)
ns.On("PLAYER_MONEY", function() UI.RequestRefresh() end)

-- Where the mouse is holds nothing and sends nothing (SDD 105b, 137): the scan goes on under it, and no search goes
-- out for the deal under it (the hover search flooded the auction house: 85 in the log of 2026-11-28).
local wasBusy = false
local statusAt = 0

ns.OnTick(function()
    -- (The Live countdown in the status, twice a second while Play runs.)
    if ns.Scanner.auto and f and f:IsVisible() and GetTime() - statusAt >= 0.5 then
        statusAt = GetTime()
        UI.SetStatus(true)
    end

    -- Every Buy follows the player's own last click (SDD 145): off once while it settles, on again once.
    local busy = ns.Scanner.BuyBusy() ~= nil
    -- (Also a Buy Top still off from a click that settled before any tick saw it: its answer came at once.)
    if busy ~= wasBusy or (not busy and buyTop and rawget(buyTop, "quiet") and not ns.Scanner.PurchaseOut()) then
        if buyTop and f and f:IsVisible() then updateBuyTop() UI.RequestRefresh() end
        if ns.GearWindow and ns.GearWindow.Frame() and ns.GearWindow.Frame():IsVisible() then ns.GearWindow.Refresh() end
    end
    wasBusy = busy
end)
