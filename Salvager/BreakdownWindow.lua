-- Salvager: the Breakdown window. Click a material anywhere in the addon to see where it came
-- from: which gear and which item level bands gave it, what it cost from each, and whether
-- that source pays. A window of its own. At its top the material's last auction house scan (LastScan, SDD 132), with
-- a Scan button for it and the Auction window (Buy, Sell) in the footer.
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
    { "Average cost each", 84, kind = "average", formula = "the part of the purchase prices of this source that went "
        .. "to this material / the units of it from them (only disenchants with a recorded purchase)",
        help = help("Average cost each", "What one unit cost you from this source on average: the part of the "
        .. "purchase prices that went to this material, divided by the units. Only disenchants with a recorded purchase count.") },
    { "Average price each", 84, kind = "average", formula = "the price of your last material scan (the average of the "
        .. "cheapest units) x (1 - the 5% cut)",
        help = help("Average price each", "What one unit brings if you sell it at the price of your last "
        .. "material scan, after the 5% cut. That price is the average of the cheapest units listed.") },
    { "Expected profit each", 84, key = "Profit each", kind = "estimate",
        formula = "Average price each - Average cost each",
        help = help("Expected profit each", "Average price each minus Average cost each: expected, "
        .. "not sold yet.\n\n+ green: each unit from "
        .. "this source sells for more than it cost you. - red: it costs you more than it sells for now.") },
}
local function columns(first)
    local cols = { { first, 190, kind = "raw" } }
    for _, c in ipairs(SHARED) do cols[#cols + 1] = c end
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

local f, parts, summary, icon, name = nil, {}, {}, nil, nil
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
function Breakdown.Rows(sources, matID, label)
    local price = ns.PriceOf(matID)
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
                nowEach and white(ns.Money(nowEach, "column")) or (GREY .. "no price|r"),
                signed(x.perUnit),
                s.known > 0 and signed(s.got - s.paid) or (GREY .. "not known|r") },
            notes = { string.format("Its profit rests on %d %s with a recorded purchase.", s.known,
                s.known == 1 and "disenchant" or "disenchants") },
        }
    end
    if #rows == 0 then rows[1] = { cells = { GREY .. "No disenchant gave this material yet.|r" }, span = true } end
    return rows
end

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
    local price = ns.PriceOf(matID)
    local sold, net = 0, 0
    for _, list in ipairs({ l.sales, l.archive and l.archive.s or {} }) do
        for _, s in ipairs(list) do
            if s.id == matID and not s.lost then sold, net = sold + s.count, net + s.net end
        end
    end
    local line2 = string.format("%sAverage price now|r %s", GOLD, price and (ns.Money(price, "average") .. " each, "
        .. ns.Money(math.floor(price * (1 - ns.Cut()) + 0.5), "average") .. " after the cut") or "not scanned")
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

--- The height the three tables share: the window less the heading and the first title (122 px), the depth line under
--- the last scan (DEPTH_H), the two other titles (24 each) and the footer (42).
local DEPTH_H = 20
function Breakdown.RoomAll() return math.max(0, (tonumber((f:GetHeight())) or 0) - 122 - DEPTH_H - 24 - 24 - 42) end

--- The last scan's table height: its share of the room (a bar under it moves it), each table at least TABLE_MIN.
function Breakdown.ScanHeight()
    local room, least = Breakdown.RoomAll(), W.TABLE_MIN
    local share = math.max(W.SPLIT_LO, math.min(W.SPLIT_HI, f.saved.scanSplit or 0.3))
    return math.max(least, math.min(room - 2 * least, math.floor(room * share)))
end

--- The height the two breakdown tables share: what the last scan's table leaves.
function Breakdown.Room() return math.max(0, Breakdown.RoomAll() - Breakdown.ScanHeight()) end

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
    parts[1]:SetText(GOLD .. "By gear|r" .. GREY .. "  the worst first|r")
    parts[3]:SetText(GOLD .. "By item level band|r")
    -- The last scan first (SDD 132): its share of the room; the bar under it moves it.
    scan.title:SetText(ns.LastScan.Heading(matID))
    scan.list:SetHeight(Breakdown.ScanHeight())
    local lines = ns.LastScan.Rows(matID)
    scan.list:SetSource(#lines, function(i) return lines[i] end)
    scan.list:Refresh()
    -- Market depth from the same scan (SDD 139b), under its table.
    scan.depth:SetText(ns.Depth.Line(ns.Depth.Of(ns.LastScan.Get(matID), time()),
        function(copper) return ns.Money(copper, "raw") end))
    Breakdown.RefreshFooter()
    -- The upper table takes a little over half of the room at first; the bar between the tables moves it (SDD 113).
    parts[2]:SetHeight(W.SplitHeight(Breakdown.Room(), f.saved.split or 0.55))
    local items = Breakdown.Rows(b.items, matID, itemLabel)
    parts[2]:SetSource(#items, function(i) return items[i] end)
    parts[2]:Refresh()
    local bands = Breakdown.BandRows(matID)
    parts[4]:SetGroupAll(Breakdown.bandsAll, { ns.GroupState("breakdown.bands") }, Breakdown.Refresh)
    parts[4]:SetSource(#bands, function(i) return bands[i] end)
    parts[4]:Refresh()
    -- As wide as its tables and its heading need, no wider; a new material is a new view (SDD 113, 120).
    W.FitTables(f, { scan.list, parts[2], parts[4] }, matID)
end

local function build()
    f = W.Window("SalvagerBreakdownFrame", "Salvager Breakdown", "breakdown", MIN_W, 600, MIN_W, 410 + DEPTH_H)
    f.layoutName = "breakdown"
    icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -30)
    name = W.Label(f, "", "GameFontNormalLarge")
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    for i = 1, 2 do
        local l = W.Label(f, "", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -46 - i * 16)
        l:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -46 - i * 16)   -- (TOPRIGHT, not RIGHT: one line high)
        l:SetJustifyH("LEFT")
        l:SetWordWrap(false)
        summary[i] = l
    end
    -- The last scan of the material at the auction house (SDD 132), then the two breakdown tables.
    scan.title = W.Label(f, "", "GameFontNormal")
    scan.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -104)
    scan.list = W.List(f, { rowHeight = 20 })
    scan.list:SetColumns(ns.LastScan.Columns(), "breakdown.scan")
    scan.list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -122)
    scan.list:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -122)
    scan.list:SetHeight(100)
    scan.list.onColumnsChanged = function() Breakdown.Refresh() end
    scan.list:SetSource(0, function() return nil end)   -- (a size change may draw it before its first refresh)
    scan.split = W.SplitBar(f, scan.list, Breakdown.RoomAll, function(part)
        f.saved.scanSplit = part
        Breakdown.Refresh()
    end)
    -- (Under the split bar's handle: the bar lies over this line and the next title, as it lay over the title.)
    scan.depth = W.Label(f, "", "GameFontHighlightSmall")
    scan.depth:SetPoint("TOPLEFT", scan.list, "BOTTOMLEFT", 2, -8)
    scan.depth:SetJustifyH("LEFT")
    scan.depth:SetWordWrap(false)
    local titleA = W.Label(f, "", "GameFontNormal")
    titleA:SetPoint("TOPLEFT", scan.list, "BOTTOMLEFT", 2, -6 - DEPTH_H)
    local listA = W.List(f, { rowHeight = 22 })
    listA:SetColumns(columns("Gear"), "breakdown.item")
    listA:SetPoint("TOPLEFT", scan.list, "BOTTOMLEFT", 0, -24 - DEPTH_H)
    listA:SetPoint("TOPRIGHT", scan.list, "BOTTOMRIGHT", 0, -24 - DEPTH_H)
    listA:SetHeight(140)
    local titleB = W.Label(f, "", "GameFontNormal")
    titleB:SetPoint("TOPLEFT", listA, "BOTTOMLEFT", 2, -6)
    local listB = W.List(f, { rowHeight = 22 })
    listB:SetColumns(columns("Band"), "breakdown.band")
    listB:SetPoint("TOPLEFT", listA, "BOTTOMLEFT", 0, -24)
    listB:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 42)
    -- The footer: the window's actions at its right end, the main one (Scan) last (UI.md Controls 7).
    local footer = W.Bar(f, "footer"):PlaceBottom(8, 14, 14)
    scan.footer = footer
    scan.button = W.Button(footer, "Scan", 120, function() Breakdown.Scan() end, "One search of this material at the "
        .. "auction house now, ahead of the background scans: the table above and its price update with the answer.")
    W.ReasonTip(scan.button)
    footer:AddRight(scan.button, 120)
    local auctionW = buttonW("Auction")
    scan.auction = W.Button(footer, "Auction", auctionW, function()
        if Breakdown.matID then ns.Auction.Open(Breakdown.matID) end
    end, "Opens the Salvager Auction window for this material: Sell posts it, Buy buys the cheapest units.")
    footer:AddRight(scan.auction, auctionW)
    for _, l in ipairs({ listA, listB }) do l.onColumnsChanged = function() Breakdown.Refresh() end end
    -- The band table's Collapse all / Expand all on its title's line, at its right end (SDD 149).
    Breakdown.bandsAll = W.GroupAllButton(f):Over(listB)
    -- The heading (the name, its two summary lines) and the tables' titles are content too (SDD 120).
    f.extraNeed = function()
        local function sw(fs) return tonumber((fs:GetStringWidth())) or 0 end
        local w = 14 + 26 + 8 + sw(name) + 14
        for _, l in ipairs({ summary[1], summary[2] }) do w = math.max(w, 14 + sw(l) + 14) end
        for _, l in ipairs({ scan.title, scan.depth, titleA, titleB }) do w = math.max(w, 14 + sw(l) + 14) end
        -- (The band table's title with its Collapse all at the right end of the line, 16 px after it.)
        local all = Breakdown.bandsAll
        if all:IsShown() then w = math.max(w, 14 + sw(titleB) + 16 + (tonumber((all:GetWidth())) or 0) + 12) end
        return math.ceil(w)
    end
    parts = { titleA, listA, titleB, listB, W.SplitBar(f, listA, Breakdown.Room, function(part)
        f.saved.split = part
        Breakdown.Refresh()
    end) }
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

--- A row anywhere in the addon was clicked: a material opens its breakdown.
function ns.RowClick(data)
    if data and Breakdown.Is(data.itemID) then Breakdown.Open(data.itemID) end
end

--- The line added to a row's tooltip when a click does something.
function ns.RowHint(data)
    if data and data.onClick then return nil end
    if data and Breakdown.Is(data.itemID) then return "Click: where this material came from, and what pays" end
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
