-- Salvager: the Materials Breakdown window ("Salvager Materials Breakdown"). Click a material anywhere in the addon
-- to see where it came from: which gear and which item level bands gave it, what it cost from each, and whether that
-- source pays; under them the material's last auction house scan (LastScan, SDD 132), with a Scan button for it and
-- the Auction window (Buy, Sell) in the footer. The tables' order (the user, 2026-12-01): By gear, By item level
-- band, Auction house. A click on a gear's row opens its Gear Breakdown, on a band's row its odds (ns.RowClick).
local _, ns = ...

local Ledger, Data, W = ns.Ledger, ns.Data, ns.Widgets

local Breakdown = {}
ns.Breakdown = Breakdown

local GREY, GOLD, GREEN, RED, WHITE = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040", "|cffffffff"
local MIN_W = 720   -- the width it opens with, before its content is measured (Widgets.FitTables sets it)

local function help(title, text) return { title, text } end
local SHARED = {
    -- (One value per cell, UI.md Tables 1: until 0.4.6 "20 of 21" in one cell and the source profit with its count.)
    { "Disenchants", 70, kind = "raw", help = help("Disenchants", "How many disenchants of this source you made, "
        .. "whatever they gave.") },
    { "Materials", 56, key = "Results", kind = "raw", help = help("Materials", "How many of those disenchants gave "
        .. "this material. Fewer than Disenchants: the others gave something else.") },
    { "Units", 50, kind = "raw", help = help("Units", "How many of this material came from it.") },
    "cost",   -- (Average cost each: its own per table, `costColumn`)
    { "Average price each", 84, kind = "average", formula = "the price of your last material scan (the average of the "
        .. "cheapest units) x (1 - the 5% cut)",
        help = help("Average price each", "What one unit brings if you sell it at the price of your last "
        .. "material scan, after the 5% cut. That price is the average of the cheapest units listed.\n\nA mark before it "
        .. "(* the last price seen, ~ the other essence form, ^ held at its ceiling, m a thin market's median) says "
        .. "where else it comes from: hover the row.") },
    { "Expected profit each", 84, key = "Profit each", kind = "estimate",
        formula = "Average price each - Average cost each",
        help = help("Expected profit each", "Average price each minus Average cost each: expected, "
        .. "not sold yet.\n\n+ green: each unit from "
        .. "this source sells for more than it cost you. - red: it costs you more than it sells for now.") },
}
--- Average cost each: a gear's row from that gear's own purchase prices (SDD 178: a gear's material costs add up to
--- what it cost, as its EMP), a band's row from the band's share (SDD 4, the books' rule).
local function costColumn(first)
    local gear = first == "Gear"
    local whose = gear and "this gear's purchase prices" or "the purchase prices of all gear of this band"
    return { "Average cost each", 84, kind = "average", formula = "(" .. whose .. " x this material's value / the "
        .. "value of all materials they gave, both at the disenchants) / the units of it from them (only disenchants "
        .. "with a recorded purchase)",
        help = help("Average cost each", "What one unit cost you from this " .. first:lower() .. " on average: "
        .. whose .. ", shared over all the materials they gave by their value when disenchanted; this material's "
        .. "part, divided by its units. Only disenchants with a recorded purchase count."
        .. (gear and "\n\nThe costs of all materials of a gear add up to what you paid for it." or "")) }
end
local function columns(first)
    local cols = { { first, 190, kind = "raw" } }
    -- (A table of gear: the item level right after the gear's name, UI.md Tables 30.)
    if W.IsGearColumn(cols[1]) then cols[2] = W.ItemLevelColumn("The gear's item level.") end
    for _, c in ipairs(SHARED) do cols[#cols + 1] = c == "cost" and costColumn(first) or c end
    -- The source's profit with everything it gave, at the prices of each disenchant: EMP (UI.md Words 2; until 0.4.47
    -- "Gear profit" / "Band profit", which read as the real result).
    local title = "Expected materials profit (EMP)"
    cols[#cols + 1] = { title, 90, kind = "estimate", formula = "EMV - PP: the value of all the materials of this "
        .. first:lower() .. " at their prices (after the cut) when each was disenchanted, minus the purchase prices",
        help = help(title, "EMV - PP of this " .. first:lower()
        .. " with everything it gave, not only this material: the value of all its materials at the prices of the "
        .. "moment of each disenchant, after the cut, minus what you paid. Expected: not what they sold for.\n\n"
        .. "It differs from Expected profit each, which values this material at the average price now.\n\n+ green: it pays "
        .. "at those prices. - red: it does not.\n\nOnly disenchants with a recorded purchase count: hover the row "
        .. "for how many.") }
    return cols
end
Breakdown.Columns = columns   -- (the specs read them)

--- The three tables of a breakdown window (this one and the Gear Breakdown), one under the other, each under its
--- title, sharing the height (UI.md Layout 6): two bars move the borders. `o` = { f, top (the first title's y),
--- bottom (px kept under the last table), parts = { { columns, id, rowHeight }, x3 }, refresh }.
--- @return table { titles = { x3 }, lists = { x3 }, bars = { x2 }, Room(), Layout() }
function Breakdown.Stack(o)
    local f = o.f
    local s = { titles = {}, lists = {}, h = { 0, 0, 0 } }
    local prev
    for i, part in ipairs(o.parts) do
        local title = W.Label(f, "", "GameFontNormal")
        local list = W.List(f, { rowHeight = part.rowHeight or 22 })
        list:SetColumns(part.columns, part.id)
        if prev then
            title:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 2, -6)
            list:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -24)
            list:SetPoint("TOPRIGHT", prev, "BOTTOMRIGHT", 0, -24)
        else
            title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -o.top)
            list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -o.top - 18)
            list:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -o.top - 18)
        end
        list:SetHeight(100)
        list.onColumnsChanged = o.refresh
        list:SetSource(0, function() return nil end)   -- (a size change may draw it before its first refresh)
        s.titles[i], s.lists[i], prev = title, list, list
    end
    --- The height the three tables share: the window less what is over the first table, the two other titles and
    --- what is under the last table.
    function s.Room() return math.max(0, (tonumber((f:GetHeight())) or 0) - o.top - 18 - 24 - 24 - o.bottom) end
    -- (Each table keeps its titles and two rows, UI.md Layout 6: its title band is as tall as its titles need.)
    local function least(i)
        local l = s.lists[i]
        return math.max(W.TABLE_MIN, (tonumber(rawget(l, "headHeight")) or 0) + 2 * (o.parts[i].rowHeight or 22) + 2)
    end
    local function lastHeight(room, share)
        return math.max(least(3), math.min(room - least(1) - least(2), math.floor(room * share)))
    end
    --- Sets the three heights: the last table its share of the room (0.3 at first), the first a little over half of
    --- the rest (SDD 113); each at least its titles and two rows. @return boolean a height changed
    function s.Layout()
        local room = s.Room()
        local share = math.max(W.SPLIT_LO, math.min(W.SPLIT_HI, f.saved.scanSplit or 0.3))
        local split = math.max(W.SPLIT_LO, math.min(W.SPLIT_HI, f.saved.split or 0.55))
        local h3 = lastHeight(room, share)
        local h1 = math.max(least(1), math.min(room - h3 - least(2), math.floor((room - h3) * split)))
        local now = { h1, room - h3 - h1, h3 }
        local changed = false
        for i, l in ipairs(s.lists) do
            if now[i] ~= s.h[i] then changed = true end
            s.h[i] = now[i]
            l:SetHeight(now[i])
        end
        return changed
    end
    --- Draws the three tables: their rows (`sources[i]` = the rows of table i), and again where a title band that
    --- grew or shrank moved the heights.
    function s.Show(sources)
        s.Layout()
        for i, l in ipairs(s.lists) do
            local rows = sources[i]
            l:SetSource(#rows, function(r) return rows[r] end)
            l:Refresh()
        end
        if s.Layout() then for _, l in ipairs(s.lists) do l:Refresh() end end
    end
    s.bars = {
        W.SplitBar(f, s.lists[1], function() return s.Room() - s.h[3] end, function(part)
            f.saved.split = part
            o.refresh()
        end),
        -- (The bar over the last table moves its border alone: the first table keeps its height.)
        W.SplitBar(f, s.lists[2], s.Room, function(part)
            local room = s.Room()
            if not part or room <= 0 then
                f.saved.scanSplit = nil
            else
                local last = lastHeight(room, (room - s.h[1] - part * room) / room)
                f.saved.scanSplit = last / room
                if room - last > 0 then f.saved.split = s.h[1] / (room - last) end
            end
            o.refresh()
        end),
    }
    return s
end

local f, stack, summary, icon, name = nil, nil, {}, nil, nil
local scan = {}   -- the last scan's title, table and split bar; the footer's buttons
Breakdown.scanParts = scan   -- (the specs read them)
Breakdown.scanning = {}   -- [matID] = true: its Scan is on its way

local function signed(c)
    if not c then return GREY .. "not known|r" end
    c = math.floor(c + 0.5)
    if c > 0 then return GREEN .. "+" .. ns.Money(c, "column") .. "|r" end
    return (c < 0 and RED or WHITE) .. ns.Money(c, "column") .. "|r"
end
local function white(t) return WHITE .. t .. "|r" end

--- Is this something the Breakdown window can show? (A disenchanting material.)
function Breakdown.Is(itemID)
    return itemID ~= nil and Data.MATERIAL_BY_ID[itemID] ~= nil
end

--- The rows of one table: sources sorted with the worst per-unit result first.
--- @param sources table  Ledger.Breakdown(...).items or .bands
--- @param label function(source) -> text, itemID or nil
--- @param gear boolean  the table of gear ("By gear"): the item level is its second cell (UI.md Tables 30)
function Breakdown.Rows(sources, matID, label, gear)
    local info = ns.PriceInfo(matID)
    local price = info and info.p
    local mark, note = ns.PriceMark(info) or "", ns.PriceNote(info)   -- (the price's one mark, UI.md Tables 2)
    local nowEach = price and math.floor(price * (1 - ns.Cut()) + 0.5) or nil
    local list = {}
    for _, s in ipairs(sources) do
        local costEach = s.knownUnits > 0 and (s.cost / s.knownUnits) or nil
        list[#list + 1] = { s = s, costEach = costEach, perUnit = (nowEach and costEach) and (nowEach - costEach) or nil }
    end
    table.sort(list, function(a, b)
        if (a.perUnit == nil) ~= (b.perUnit == nil) then return a.perUnit ~= nil end
        if a.perUnit and a.perUnit ~= b.perUnit then return a.perUnit < b.perUnit end
        return a.s.units > b.s.units
    end)
    local rows = {}
    for _, x in ipairs(list) do
        local s = x.s
        local text, itemID, link = label(s)
        rows[#rows + 1] = {
            itemID = itemID, link = link,
            cells = { text, white(tostring(s.all)), white(tostring(s.gave)), white(tostring(s.units)),
                x.costEach and white(ns.Money(x.costEach, "column")) or (GREY .. "not known|r"),
                nowEach and white(mark .. ns.Money(nowEach, "column")) or (GREY .. "no price|r"),
                signed(x.perUnit),
                s.known > 0 and signed(s.got - s.paid) or (GREY .. "not known|r") },
            notes = { string.format("Its profit rests on %d %s with a recorded purchase.", s.known,
                s.known == 1 and "disenchant" or "disenchants"), note },
        }
        if gear then table.insert(rows[#rows].cells, 2, ns.GearLevelText({ itemID = itemID, link = link })) end
    end
    if #rows == 0 then rows[1] = { cells = { GREY .. "No disenchant gave this material yet.|r" }, span = true } end
    return rows
end

--- The Min disenchants filter of a breakdown window (SDD 171): a filter row of its own under the heading, `top` px
--- down; `view`: the key its tables count their hidden rows under.
Breakdown.FILTER_H = W.BAR_H.filters
function Breakdown.MinDeRow(win, top, view, count)
    local bar = W.Bar(win, "filters"):Place(top, 12, 12)
    return ns.MinDeBox(bar, { view = view, count = count }), bar
end

--- The sources with at least Min disenchants of them (`s.all`, the row's Disenchants); how many went.
function Breakdown.Kept(sources)
    return ns.MinDe.Keep(sources, ns.MinDisenchants(), function(s) return s.all end)
end

-- The note of a table the filter emptied (UI.md Tables 6).
local function emptied(what)
    return { { cells = { GREY .. ns.MinDe.Empty(what, ns.MinDisenchants()) .. "|r" }, span = true } }
end
Breakdown.Emptied = emptied

local function itemLabel(s)
    local text = s.link or (s.itemID and (ns.GetItemInfo(s.itemID))) or ("gear " .. tostring(s.itemID))
    return text, s.itemID, s.link
end

local function bandLabel(s)
    return ns.BandName(s.quality, s.classID, s.band)
end

--- The two lines above the tables.
function Breakdown.Summary(matID)
    local l = ns.db.ledger
    local b = Ledger.Breakdown(l, matID)
    local function units(n) return n .. (n == 1 and " unit" or " units") end
    local line1 = string.format("%sFrom your disenchants|r %s", GOLD, units(b.units))
    if b.knownUnits > 0 then
        line1 = line1 .. string.format("    %sAverage cost|r %s each (over %s with a recorded purchase)", GOLD,
            ns.Money(b.cost / b.knownUnits, "average"), units(b.knownUnits))
    end
    local info = ns.PriceInfo(matID)
    local price = info and info.p
    local sold, net = 0, 0
    for _, list in ipairs({ l.sales, l.archive and l.archive.s or {} }) do
        for _, s in ipairs(list) do
            if s.id == matID and not s.lost then sold, net = sold + s.count, net + s.net end
        end
    end
    -- (The price's mark before it; after it what it is and when it was scanned, UI.md Tables 2: the Auction house
    -- table under it can be of a later search.)
    local mark = ns.PriceMark(info)
    local line2 = string.format("%sAverage price now|r %s", GOLD, price and ((mark or "") .. ns.Money(price, "average")
        .. " each, " .. ns.Money(math.floor(price * (1 - ns.Cut()) + 0.5), "average") .. " after the cut"
        .. GREY .. " (" .. ns.PriceSource(info) .. ")|r") or "not scanned")
    if sold > 0 then
        line2 = line2 .. string.format("    %sSold|r %d for an average of %s each after the cut", GOLD, sold,
            ns.Money(net / sold, "average"))
    end
    return line1, line2
end

--- The band table's rows: grouped the one way (gear type, quality, then each band by its range), with headings that
--- open and close (remembered).
function Breakdown.BandRows(matID)
    local b = Ledger.Breakdown(ns.db.ledger, matID)
    local hidden
    b.bands, hidden = Breakdown.Kept(b.bands)
    Breakdown.hiddenBands = hidden
    if hidden > 0 and #b.bands == 0 then return emptied("band") end
    local byBand = {}
    for _, s in ipairs(b.bands) do
        local r = Breakdown.Rows({ s }, matID, bandLabel)[1]
        byBand[#byBand + 1] = { quality = s.quality, classID = s.classID, band = s.band, row = r }
    end
    return #byBand > 0 and ns.GroupedRows(byBand, function(e) return e.row end,
        function(_, label) return { group = true, cells = { label } } end, nil,
        { collapsed = ns.GroupState("breakdown.bands"), changed = function() Breakdown.Refresh() end })
        or Breakdown.Rows(b.bands, matID, bandLabel)
end

local DEPTH_H = 20   -- the depth line under the last scan's table

--- Why the Scan button cannot scan now, or nil; and the line its tooltip adds while a purchase holds it.
function Breakdown.ScanBlocked(matID)
    if not ns.Queue.open then return "Open the auction house first: the scan searches it." end
    if Breakdown.scanning[matID] then
        if ns.Scanner.Buying() then
            return "A purchase is on its way: the search goes out the moment it is answered."
        end
        return "The search of " .. ns.MaterialName(matID) .. " is on its way."
    end
    return nil
end

--- The Scan button: one commodity search of the material, ahead of the background work (the Queue), never while a
--- purchase is on its way (the Queue holds it until the purchase is answered; the button says so).
function Breakdown.Scan(matID)
    matID = matID or Breakdown.matID
    if not Breakdown.Is(matID) or Breakdown.ScanBlocked(matID) then return false end
    Breakdown.scanning[matID] = true
    ns.Log("INFO", "scan", "Scan " .. ns.MaterialName(matID) .. " clicked (Breakdown window)", { item = matID,
        held = ns.Scanner.Buying() and true or nil })
    ns.Prices.Refresh(matID, function(ok)
        Breakdown.scanning[matID] = nil
        if not ok then ns.Print("the search of %s got no answer: click Scan again", ns.MaterialName(matID)) end
        Breakdown.Refresh()
        ns.Fire("SALVAGER_LEDGER")
    end)
    Breakdown.RefreshFooter()
    return true
end

--- The footer's buttons: their text, width and state (the material shown, the auction house, a scan on its way).
local function buttonW(text) return math.ceil(W.TextWidth(text, "GameFontNormal") or (#text * 7)) + 24 end
function Breakdown.RefreshFooter()
    if not (f and scan.button and Breakdown.matID) then return end
    local id = Breakdown.matID
    local why = Breakdown.ScanBlocked(id)
    local text = Breakdown.scanning[id] and "Scanning..." or ("Scan " .. ns.MaterialName(id))
    scan.button:SetText(text)
    scan.button:SetWidth(math.max(buttonW("Scan " .. ns.MaterialName(id)), buttonW("Scanning...")))
    scan.button.reason = why
    scan.button:SetEnabled(why == nil)
    scan.lastWhy = why
end

function Breakdown.Refresh()
    if not f or not f:IsShown() or not Breakdown.matID then return end
    local matID = Breakdown.matID
    local b = Ledger.Breakdown(ns.db.ledger, matID)
    icon:SetTexture(W.IconOf(matID))
    name:SetText(ns.MaterialName(matID))
    local a, c = Breakdown.Summary(matID)
    summary[1]:SetText(a)
    summary[2]:SetText(c)
    stack.titles[1]:SetText(GOLD .. "By gear|r" .. GREY .. "  the worst first|r")
    stack.titles[2]:SetText(GOLD .. "By item level band|r")
    scan.title:SetText(ns.LastScan.Heading(matID))
    stack.lists[2]:SetGroupAll(Breakdown.bandsAll, { ns.GroupState("breakdown.bands") }, Breakdown.Refresh)
    -- The last scan (SDD 132), without the sellers (the user, 2026-12-01): your units in "Yours".
    -- Min disenchants (SDD 171): a gear or a band stays with at least that many Disenchants (its column).
    local items, hiddenItems = Breakdown.Kept(b.items)
    local bands = Breakdown.BandRows(matID)
    ns.MinDe.SetHidden("breakdown", hiddenItems + (Breakdown.hiddenBands or 0))
    Breakdown.minDe:Update()
    stack.Show({ (hiddenItems > 0 and #items == 0) and emptied("gear") or Breakdown.Rows(items, matID, itemLabel, true),
        bands, ns.LastScan.Rows(matID, nil, { yours = true }) })
    -- Market depth from the same scan (SDD 139b), under its table.
    scan.depth:SetText(ns.Depth.Line(ns.Depth.Of(ns.LastScan.Get(matID), time()),
        function(copper) return ns.Money(copper, "raw") end))
    Breakdown.RefreshFooter()
    -- As wide as its tables and its heading need, no wider; a new material is a new view (SDD 113, 120).
    W.FitTables(f, stack.lists, matID)
end

--- The heading of a breakdown window: the icon, the name and two summary lines under them.
--- @return texture icon, fontstring name, table { line, line }
function Breakdown.Heading(win)
    local ic = win:CreateTexture(nil, "ARTWORK")
    ic:SetSize(26, 26)
    ic:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -30)
    local nm = W.Label(win, "", "GameFontNormalLarge")
    nm:SetPoint("LEFT", ic, "RIGHT", 8, 0)
    local lines = {}
    for i = 1, 2 do
        local l = W.Label(win, "", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -46 - i * 16)
        l:SetPoint("TOPRIGHT", win, "TOPRIGHT", -14, -46 - i * 16)   -- (TOPRIGHT, not RIGHT: one line high)
        l:SetJustifyH("LEFT")
        l:SetWordWrap(false)
        lines[i] = l
    end
    return ic, nm, lines
end

--- The width a breakdown window's heading and titles need (SDD 120): the name, the summary lines, the tables' titles
--- (`labels`). (The band table's Collapse all is its + / - in its title band: the table's own width.)
function Breakdown.HeadingNeed(nm, labels)
    local function sw(fs) return tonumber((fs:GetStringWidth())) or 0 end
    local w = 14 + 26 + 8 + sw(nm) + 14
    for _, l in ipairs(labels) do w = math.max(w, 14 + sw(l) + 14) end
    return math.ceil(w)
end

local function build()
    f = W.Window("SalvagerBreakdownFrame", "Salvager Materials Breakdown", "breakdown", MIN_W, 660, MIN_W,
        520 + DEPTH_H + Breakdown.FILTER_H)
    f.layoutName = "breakdown"
    icon, name, summary = Breakdown.Heading(f)
    -- By gear, by item level band, then the last scan of the material at the auction house (the user, 2026-12-01).
    Breakdown.minDe, Breakdown.filters = Breakdown.MinDeRow(f, 98, "breakdown", "the row's Disenchants: all your "
        .. "disenchants of that gear or band, all time (By gear, By item level band).")
    stack = Breakdown.Stack({ f = f, top = 104 + Breakdown.FILTER_H, bottom = 42 + DEPTH_H,
        refresh = function() Breakdown.Refresh() end,
        parts = { { columns = columns("Gear"), id = "breakdown.item" }, { columns = columns("Band"), id = "breakdown.band" },
            { columns = ns.LastScan.Columns({ yours = true }), id = "breakdown.lastscan", rowHeight = 20 } } })
    Breakdown.stack = stack   -- (the specs read it)
    scan.title, scan.list = stack.titles[3], stack.lists[3]
    scan.depth = W.Label(f, "", "GameFontHighlightSmall")
    scan.depth:SetPoint("TOPLEFT", scan.list, "BOTTOMLEFT", 2, -5)
    scan.depth:SetJustifyH("LEFT")
    scan.depth:SetWordWrap(false)
    -- The footer: the window's actions at its right end, the main one (Scan) last (UI.md Controls 7).
    local footer = W.Bar(f, "footer"):PlaceBottom(8, 14, 14)
    scan.footer = footer
    scan.button = W.Button(footer, "Scan", 120, function() Breakdown.Scan() end, "One search of this material at the "
        .. "auction house now, ahead of the background scans: the Auction house table and its price update with the "
        .. "answer.")
    W.ReasonTip(scan.button)
    footer:AddRight(scan.button, 120)
    local auctionW = buttonW("Auction")
    scan.auction = W.Button(footer, "Auction", auctionW, function()
        if Breakdown.matID then ns.Auction.Open(Breakdown.matID) end
    end, "Opens the Salvager Auction window for this material: Sell posts it, Buy buys the cheapest units.")
    footer:AddRight(scan.auction, auctionW)
    -- The band table's Collapse all / Expand all: its + / - in the table's title band (SDD 149).
    Breakdown.bandsAll = W.GroupAllButton(stack.lists[2])
    f.extraNeed = function()
        return Breakdown.HeadingNeed(name, { summary[1], summary[2], stack.titles[1], stack.titles[2], scan.title,
            scan.depth })
    end
    f.onResize = Breakdown.Refresh
    f:HookScript("OnShow", Breakdown.Refresh)
end

--- Opens the window for a material.
function Breakdown.Open(matID)
    if not Breakdown.Is(matID) then return end
    if not f then build() end
    Breakdown.matID = matID
    f:Show()
    if f.Raise then f:Raise() end
    Breakdown.Refresh()
end

--- A row anywhere in the addon was clicked (the user, 2026-12-01: "These windows should open any time we click on a
--- piece of material/gear anywhere"): a material opens its Materials Breakdown, a band (`data.bandRef`) its odds, a
--- gear its Gear Breakdown. A row with a click of its own (`onClick`: a heading, a selection, an auction) keeps it.
--- @return string|nil  what opened: "material" | "band" | "gear"
function ns.RowKind(data)
    if type(data) ~= "table" then return nil end
    if Breakdown.Is(data.itemID) then return "material" end
    if ns.Odds.IsBand(data.bandRef) then return "band" end
    if ns.GearBreakdown.Is(data.itemID or ns.ItemID(data.link)) then return "gear" end
    return nil
end

function ns.RowClick(data)
    local kind = ns.RowKind(data)
    if kind == "material" then
        Breakdown.Open(data.itemID)
    elseif kind == "band" then
        ns.Odds.OpenBand(data.bandRef)
    elseif kind == "gear" then
        ns.GearBreakdown.Open(data.itemID or ns.ItemID(data.link), data.link)
    end
    return kind
end

--- The line added to a row's tooltip when a click does something.
local HINTS = { material = "Click: where this material came from, and what pays",
    band = "Click: the disenchant odds of this band", gear = "Click: what this gear gave you, by material and band" }
function ns.RowHint(data)
    if data and data.onClick then return nil end
    return HINTS[ns.RowKind(data) or ""]
end

for _, e in ipairs({ "SALVAGER_LEDGER", "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS", "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED" }) do
    ns.On(e, function() Breakdown.Refresh() end)
end
ns.On("SALVAGER_LASTSCAN", function(id) if id == Breakdown.matID then Breakdown.Refresh() end end)
ns.On("AUCTION_HOUSE_CLOSED", function() wipe(Breakdown.scanning) end)

-- Live while it shows (UI.md Layout 4): the scan's age in its heading; the Scan button follows the auction house and a
-- purchase on its way.
ns.OnTick(function()
    if not (f and f:IsShown() and Breakdown.matID and scan.title) then return end
    local heading = ns.LastScan.Heading(Breakdown.matID)
    if heading ~= scan.title:GetText() then Breakdown.Refresh() return end
    if Breakdown.ScanBlocked(Breakdown.matID) ~= scan.lastWhy then Breakdown.RefreshFooter() end
end)
