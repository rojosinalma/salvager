-- Salvager: the Salvager Auction window (SDD 132): one item at the auction house, in two tabs.
--   Sell = the Post form (Post.lua builds it into this window: the price, the quantity, your break-even, the other
--          sellers' listings; posting needs your click).
--   Buy  = the same layout for buying: the item's price lines from the last scan (LastScan), a quantity, and "Buy
--          cheapest N" with its total, through Buy.lua (one click buys; off while the auction house answers or another
--          purchase is on its way, with the reason). The Blueprint (single auctions) buys its cheapest auction.
-- Open it with ns.Auction.Open(itemID, "sell" | "buy"): with no tab, Sell when you hold some, else Buy.
local _, ns = ...

local Data, W = ns.Data, ns.Widgets

local Auction = { tab = "sell" }
ns.Auction = Auction

local GREY, GOLD, RED = "|cff808080", "|cffffd100", "|cffff6060"
Auction.TOP = 30          -- the tabs' row: the tabs' content starts this far under the window's top
local W0, H0 = 730, 430   -- the size it opens with, before its content is measured (Widgets.FitTables sets the width)

local f, tabBar
local tabs, panels = {}, {}

--- Can the auction house show this item? (A material, or an Arcane Salvager tab item that is sold there.)
function Auction.Is(itemID)
    if not itemID then return false end
    if Data.MATERIAL_BY_ID[itemID] then return true end
    local x = Data.SALVAGER_ITEM_BY_ID[itemID]
    return x ~= nil and x.auction ~= false
end

--- Can Sell post it? Post posts commodities (PostCommodity): materials and the Arcane Salvager, not the Blueprint.
function Auction.CanSell(itemID)
    return Auction.Is(itemID) and ns.Prices.IsCommodity(itemID)
end

local function refresh()
    if not (f and f:IsShown()) then return end
    local p = panels[Auction.tab]
    if p and p.refresh then p.refresh() end
end
Auction.Refresh = refresh

--- Shows one tab: its panel and its footer; the other's hidden. A tab change is a view change (its own width).
--- `fresh`: the tab opens for an item (a row's button, the Breakdown's Auction): Buy starts at 1 as a tab change does.
function Auction.Select(key, fresh)
    if not f then return end
    -- The Buy tab opens with a quantity of 1 (the user, 2026-11-29); typing or a click on a price line changes it.
    if key == "buy" and (fresh or Auction.tab ~= "buy") and panels.buy and panels.buy.startQuantity then
        panels.buy.startQuantity()
    end
    Auction.tab = key
    f.saved.tab = key
    for k, p in pairs(panels) do
        p.frame:SetShown(k == key)
        if p.footer then p.footer:SetShown(k == key) end
        tabs[k]:SetSelected(k == key)
    end
    refresh()
end

local function build()
    f = W.Window("SalvagerAuctionFrame", "Salvager Auction", "auction", W0, H0, W0, H0, true)
    f.layoutName = "auction"
    f:SetFrameStrata("DIALOG")
    f.onResize = function() refresh() end
    -- The width rows of the tab on show (its form and its listings' facts): Widgets.ControlsWidth reads it.
    f.extraNeed = function()
        local p = panels[Auction.tab]
        return p and p.extraNeed and p.extraNeed() or 0
    end
    -- Title bar, then the tabs, then the tab's content and its footer (UI.md Controls 1).
    tabBar = W.Bar(f, "tabs"):Place(24, 12, 12)
    local TABS = {
        { "sell", "Sell", "Post this item: the price, the quantity, what is listed ahead of you. Posting needs your click." },
        { "buy", "Buy", "Buy the cheapest units of this item at the price lines of the last scan. One click buys." },
    }
    for _, t in ipairs(TABS) do
        local key = t[1]
        local b = W.Tab(tabBar, t[2], function()
            Auction.Select(key)
            -- Sell at the auction house with some in the bags: its price is searched now, as the Post button does.
            local id = Auction.itemID
            if key == "sell" and id and ns.Queue.open and Auction.CanSell(id) and ns.Post.BagCount(id) > 0 then
                ns.Post.Open(id)
            end
        end, t[3])
        tabBar:Add(b, 72)
        tabs[key] = b
    end
    panels.sell = ns.Post.BuildPanel(f, Auction.TOP)
    panels.buy = Auction.BuildBuy(f, Auction.TOP)
    -- A post or a purchase not answered yet is no longer followed by the window once it is gone (Post.lua, Buy.lua
    -- keep the purchase itself).
    f:HookScript("OnHide", function() ns.Post.pending = nil end)
    f:HookScript("OnShow", refresh)
    Auction.Select(f.saved.tab == "buy" and "buy" or "sell")
    f:Hide()
end

--- The window, built on first use.
function Auction.Frame()
    if not f then build() end
    return f
end

--- The Sell or Buy button of a row: the Materials tab and window open the Sell tab, the Arcane Salvager tab the Buy
--- tab (the user, 2026-11-29: by the place, not by the bags). On where the auction house sells the item; Sell only
--- with some in the bags.
--- @return boolean enabled, string tooltip (which tab it opens), string|nil reason (off)
function Auction.ButtonState(itemID, tab)
    if not Auction.Is(itemID) then
        return false, nil, string.format("%s is not sold at the auction house.",
            ns.MaterialName(itemID))
    end
    local bags = ns.Post.BagCount(itemID)
    local held = bags > 0 and string.format("You hold %d.", bags) or "You hold none."
    if tab == "sell" then
        -- Off with none in the bags (the user, 2026-11-29: "like it used to be", the Post button before 0.4.7).
        if bags == 0 then
            return false, nil, string.format("You hold no %s: nothing to sell.", ns.MaterialName(itemID))
        end
        return true, "Opens the Salvager Auction window on its Sell tab. " .. held .. " Its Buy tab buys more."
    end
    return true, "Opens the Salvager Auction window on its Buy tab. " .. held .. " Its Sell tab posts what you hold."
end

--- Is the window open on this tab?
function Auction.Shown(key) return f ~= nil and f:IsShown() and (key == nil or Auction.tab == key) end

--- Opens the window for an item, on `tab` ("sell" | "buy"); with none, Sell when you hold some, else Buy.
function Auction.Open(itemID, tab)
    if not Auction.Is(itemID) then return end
    if not f then build() end
    if tab ~= "sell" and tab ~= "buy" then
        tab = (Auction.CanSell(itemID) and ns.Post.BagCount(itemID) > 0) and "sell" or "buy"
    end
    Auction.itemID = itemID
    ns.Log("DEBUG", "ui", string.format("Auction window: %s, %s", ns.MaterialName(itemID), tab),
        { item = itemID, tab = tab })
    if tab == "sell" then
        ns.Post.Open(itemID)
    else
        Auction.ShowTab(itemID, "buy")
        if ns.Queue.open then ns.Buy.Prefetch(itemID) end
    end
end

--- Shows the window on a tab for an item, as it is now (no search).
function Auction.ShowTab(itemID, tab)
    if not f then build() end
    Auction.itemID = itemID
    for _, p in pairs(panels) do if p.setItem then p.setItem(itemID) end end
    f:Show()
    if f.Raise then f:Raise() end
    Auction.Select(tab, true)
end

------------------------------------------------------------------ the Buy tab

local LEFT_W, LIST_X = 350, 382   -- the form at the left (its prose wraps in LEFT_W), the price lines at LIST_X

local function buttonW(text) return math.ceil(W.TextWidth(text, "GameFontNormal") or (#text * 7)) + 24 end

--- What the Buy tab says about buying `qty` of an item now, from the last scan. @return table { cost (LastScan.Cost),
--- listed (others' units), commodity, ok, why (Buy.Can's reason) }
function Auction.BuyFacts(itemID, qty)
    local commodity = ns.Prices.IsCommodity(itemID)
    if not commodity then qty = 1 end
    local listed = 0
    for _, l in ipairs(ns.LastScan.Ladder(itemID)) do listed = listed + l.q end
    local ok, why, _, quiet = ns.Buy.Can(itemID, qty)
    return { cost = ns.LastScan.Cost(itemID, qty), listed = listed, commodity = commodity, ok = ok, why = why,
        quiet = quiet and true or nil, qty = qty }
end

--- The Buy tab's "?" (UI.md Words 4): what a click does, and the books.
function Auction.BuyHelp()
    local pct = math.floor(ns.Buy.CEILING * 100 + 0.5)
    return {
        "Buy cheapest N buys at once, in this click: the cheapest units the other sellers list.",
        string.format("The auction house says its price first: Salvager pays at most %d%% over the total of the last "
            .. "search, within %d s; a dearer or later price is cancelled, and it says why.", pct, ns.Buy.QUOTE_WAIT),
        "A material bought goes into your stock at what it cost (the books check: Materials bought).",
        "Click a price line: the quantity becomes its Total units up to here.",
        "Total cost of the cheapest N: their price lines of the last scan added up. Avg price each of these N: that "
            .. "total / N. Average price now: the stored price, the average of the cheapest units at its scan, with "
            .. "its age. In your stock: your avg cost each." }
end

--- The window as tall as the tab on show needs (UI.md Tables 2: no spare room): its form down to `last` (the form's
--- lowest text on show), or its table with `rows` rows (at least 3, at most 14, then it scrolls), and the footer.
Auction.ROWS_MIN, Auction.ROWS_MAX, Auction.LIST_TOP, Auction.BOTTOM = 3, 14, 70, 44
function Auction.FitHeight(panel, last, rows, listTop)
    if not f then return end
    local form = 300   -- (where the client has not placed the form yet)
    local top, bottom = tonumber((panel:GetTop())), last and tonumber((last:GetBottom()))
    if top and bottom and top > bottom then form = top - bottom end
    local n = math.max(Auction.ROWS_MIN, math.min(Auction.ROWS_MAX, rows or 0))
    local list = (listTop or Auction.LIST_TOP) + 20 * (n + 1) + 6
    local h = math.ceil(Auction.TOP + math.max(form + 14, list) + Auction.BOTTOM)
    if math.abs((tonumber((f:GetHeight())) or 0) - h) >= 1 then f:SetHeight(h) end
end

function Auction.BuildBuy(win, top)
    local p = {}
    local d = CreateFrame("Frame", "SalvagerBuyPanel", win)
    d:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -top)
    d:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    p.frame = d
    d.itemID, d.searching = false, false   -- (nothing shown yet)

    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(28, 28)
    d.icon:SetPoint("TOPLEFT", d, "TOPLEFT", 16, -34)
    d.name = W.Label(d, "", "GameFontNormalLarge")
    d.name:SetPoint("LEFT", d.icon, "RIGHT", 8, 0)

    local qLabel = W.Label(d, "Quantity")
    qLabel:SetPoint("TOPLEFT", d, "TOPLEFT", 16, -76)
    d.qty = W.Edit(d, 56, true)
    d.qty:SetJustifyH("RIGHT")
    d.qty:SetTextInsets(2, 4, 0, 0)
    d.qty:SetPoint("LEFT", qLabel, "LEFT", 80, 0)
    d.qty:SetScript("OnTextChanged", function(_, user) if user then p.refresh() end end)
    d.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    d.qty:SetScript("OnEnter", function(self)
        if not self.reason then return end
        W.TipOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Quantity", 1, 1, 1)
        GameTooltip:AddLine(self.reason, 1, 0.3, 0.3, true)
        GameTooltip:Show()
    end)
    d.qty:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.listed = W.Label(d, "", "GameFontHighlightSmall")
    d.listed:SetPoint("LEFT", d.qty, "RIGHT", 10, 0)

    d.lines = {}
    for i = 1, 5 do
        local l = W.Label(d, "", "GameFontHighlightSmall")
        if i == 1 then
            l:SetPoint("TOPLEFT", qLabel, "BOTTOMLEFT", 0, -18)
        else
            l:SetPoint("TOPLEFT", d.lines[i - 1], "BOTTOMLEFT", 0, -4)
        end
        l:SetWidth(LEFT_W)
        l:SetJustifyH("LEFT")
        d.lines[i] = l
    end
    -- What Buy does in full is behind the "?" (UI.md Words 4); the form keeps the live lines only.
    d.help = W.HelpButton(d, "Buy", Auction.BuyHelp, { left = true })
    d.help:SetPoint("TOPRIGHT", d, "TOPLEFT", 16 + LEFT_W, -36)
    d.warn = W.Label(d, "", "GameFontHighlightSmall")
    d.warn:SetPoint("TOPLEFT", d.lines[5], "BOTTOMLEFT", 0, -8)
    d.warn:SetTextColor(1, 0.3, 0.3)
    d.warn:SetWidth(LEFT_W)
    d.warn:SetJustifyH("LEFT")

    -- On the right: the price lines of the last scan, cheapest first, sortable (UI.md Tables 10).
    d.marketLines = {}
    for i = 1, 2 do
        local l = W.Label(d, "", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", d, "TOPLEFT", LIST_X + 2, -16 - i * 16)
        l:SetPoint("RIGHT", d, "RIGHT", -14, 0)
        l:SetJustifyH("LEFT")
        l:SetWordWrap(false)
        d.marketLines[i] = l
    end
    d.list = W.List(d, { rowHeight = 20 })
    d.list:SetColumns(ns.LastScan.Columns({ yours = true }), "auction.buy")
    -- (A saved sort on the Seller column, gone since 0.4.14: by Price each, cheapest first.)
    local st = W.SortState("auction.buy")
    if st and st.key == "Seller" then st.key, st.desc = "Price each", false end
    d.list:SetPoint("TOPLEFT", d, "TOPLEFT", LIST_X, -70)
    d.list:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -14, 44)
    d.list.margin = LIST_X + 14   -- (the form at its left: LEFT_W px of prose that wraps, a layout constant)
    d.list.onColumnsChanged = function() p.refresh() end
    d.list:SetSource(0, function() return nil end)   -- (a size change may draw it before its first refresh)
    p.list = d.list
    p.extraNeed = function()
        local w = 0
        for _, l in ipairs(d.marketLines) do w = math.max(w, tonumber((l:GetStringWidth())) or 0) end
        return math.ceil(LIST_X + 2 + w + 14)
    end

    -- The footer: at the left the search; at the right end the main action, Buy, then Close, the last one (UI.md
    -- Actions 5, Controls 7). A footer of the window itself (Widgets.ControlsWidth reads the window's rows).
    local footer = W.Bar(win, "footer"):PlaceBottom(8, 14, 14)
    p.footer = footer
    local searchW = math.max(buttonW("Search again"), buttonW("Searching..."))
    d.search = W.Button(footer, "Search again", searchW, function()
        local id = d.itemID
        if not id or d.searching or not ns.Queue.open then return end
        d.searching = true
        p.refresh()
        ns.Prices.Refresh(id, function()
            d.searching = false
            p.refresh()
        end)
    end, "One search of this item now, ahead of the background scans: the price lines and the total come from its "
        .. "answer. It waits while a purchase is on its way.")
    W.ReasonTip(d.search)
    footer:Add(d.search, searchW)
    local close = W.Button(footer, "Close", buttonW("Close"), function() win:Hide() end)
    footer:AddRight(close, buttonW("Close"))
    local buyW = math.max(buttonW("Buy cheapest 9999"), buttonW("Buy cheapest"))
    d.buy = W.Button(footer, "Buy cheapest", buyW, function()
        local id = d.itemID
        if not id then return end
        local qty = p.quantity()
        local sent, why = ns.Buy.Click(id, qty)
        if not sent and why ~= "searching" then ns.Print("could not buy: %s", tostring(why)) end
        p.refresh()
    end)
    footer:AddRight(d.buy, buyW)
    d.buy:SetMotionScriptsWhileDisabled(true)
    d.buy:SetScript("OnEnter", function(self)
        -- The mouse on Buy: a Blueprint search that is not current is made again now, so the click buys (SDD 128e).
        if d.itemID and ns.Queue.open and not ns.Prices.IsCommodity(d.itemID) then ns.Buy.Prefetch(d.itemID) end
        W.TipOwner(self, "ANCHOR_RIGHT")
        W.AddHelp(GameTooltip, self:GetText() or "Buy", { "Buys at once: the cheapest units the others list, in this "
            .. "click. The auction house says the price first: Salvager confirms it only when it is at most "
            .. math.floor(ns.Buy.CEILING * 100 + 0.5) .. "% over the total shown, within "
            .. ns.Buy.QUOTE_WAIT .. " s; else it cancels and says why." })
        if self.reason and not rawget(self, "quiet") then GameTooltip:AddLine(self.reason, 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    d.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
    footer:Hide()

    function p.quantity()
        if d.itemID and not ns.Prices.IsCommodity(d.itemID) then return 1 end
        return math.max(0, math.floor(tonumber(d.qty:GetText()) or 0))
    end

    function p.startQuantity() d.qty:SetText("1") end

    function p.setItem(itemID)
        if d.itemID == itemID then return end
        d.itemID, d.searching = itemID, false
        local commodity = ns.Prices.IsCommodity(itemID)
        d.qty:SetText("1")
        d.qty:SetEnabled(commodity)
        -- (Off with the reason, UI.md Actions 3: one auction is one purchase.)
        d.qty.reason = not commodity and (ns.MaterialName(itemID) .. " is sold as single auctions: Buy takes the "
            .. "cheapest one, one at a time.") or false
    end

    function p.refresh()
        local id = d.itemID
        if not id then return end
        d.icon:SetTexture(W.IconOf(id))
        d.name:SetText(ns.MaterialName(id))
        local qty = p.quantity()
        local x = Auction.BuyFacts(id, math.max(1, qty))
        d.listed:SetText(x.commodity and string.format("of %d listed by others", x.listed)
            or "one auction: the cheapest")
        local c = x.cost
        if not ns.LastScan.Get(id) then
            d.lines[1]:SetText("Total cost: " .. GREY .. "not scanned yet|r")
        elseif not c then
            d.lines[1]:SetText("Total cost: " .. GREY .. "nobody else lists it|r")
        else
            d.lines[1]:SetText(string.format("Total cost of the cheapest %d: %s%s", c.qty,
                ns.Money(c.total, "calculated"), c.short and (RED .. string.format("  (only %d listed)", c.qty) .. "|r") or ""))
        end
        -- (Two averages with their own names, UI.md Words 2: of the units these N would buy at the last scan, and
        -- the stored price, the material scan's average of the cheapest N, with its age.)
        d.lines[2]:SetText((c and string.format("Avg price each of these %d: ", c.qty) or "Avg price each of these: ")
            .. (c and ns.Money(c.each, "average") or "-")
            .. (c and c.top and c.top ~= c.each and ("   " .. GREY .. "the dearest " .. ns.Money(c.top, "raw") .. "|r")
                or ""))
        -- (The note from the price's own source, ns.PriceSource: its mark, what it is and the age of that price.)
        local info = ns.PriceInfo(id)
        local price = info and info.p
        d.lines[3]:SetText("Average price now: " .. (price and ((ns.PriceMark(info) or "") .. ns.Money(price, "average"))
            or (GREY .. "not scanned|r")) .. (price and string.format("  %s(%s)|r", GREY, ns.PriceSource(info)) or ""))
        local s = ns.db.ledger.stock[id]
        local avg = ns.Ledger.AvgCost(ns.db.ledger, id)
        d.lines[4]:SetText("In your stock: " .. (s and s.qty > 0 and (s.qty .. (avg and (" at an avg cost of "
            .. ns.Money(avg, "average") .. " each") or "")) or (GREY .. (Data.MATERIAL_BY_ID[id] and "none"
            or "not a material: not in stock") .. "|r")))
        d.lines[5]:SetText("Your gold: " .. ns.Money(GetMoney(), "raw"))
        d.warn:SetText(c and GetMoney() < c.total and "Not enough gold for all of them." or "")
        -- (A line that grows past LEFT_W wraps: as tall as its lines, so the ones under it move down, UI.md Tables 2.)
        for _, l in ipairs({ d.lines[1], d.lines[2], d.lines[3], d.lines[4], d.lines[5], d.warn }) do
            local h = (l:GetText() or "") == "" and 1 or math.ceil(tonumber((l:GetStringHeight())) or 12)
            if math.abs((tonumber((l:GetHeight())) or 0) - h) >= 1 then l:SetHeight(h) end
        end
        local e = ns.LastScan.Get(id)
        d.marketLines[1]:SetText(ns.LastScan.Heading(id))
        local lines = 0
        for _, l in ipairs(e and e.lines or {}) do if (l.q or 0) > 0 then lines = lines + 1 end end
        d.marketLines[2]:SetText(string.format("%sOthers list|r %d units in %s", GOLD, x.listed,
            lines == 1 and "1 price line" or (lines .. " price lines")))
        local rows = ns.LastScan.Rows(id, ns.Queue.open and "click Search again." or "open the auction house.",
            { yours = true })
        -- A click on a line buys up to it: the quantity becomes the units at or under its price.
        for _, row in ipairs(rows) do
            if row.sort and x.commodity then
                row.onClick = function()
                    d.qty:SetText(tostring(row.upTo))
                    p.refresh()
                end
            end
        end
        d.list:SetSource(#rows, function(i) return rows[i] end)
        d.list:Refresh()
        W.FitTables(win, { d.list }, "buy")
        Auction.FitHeight(d, d.warn:GetText() ~= "" and d.warn or d.lines[5], #rows)
        -- Search again: off away from the auction house and while its search is on its way, with the reason.
        local swhy = not ns.Queue.open and "Open the auction house first." or (d.searching and (ns.Scanner.Buying()
            and "A purchase is on its way: the search goes out the moment it is answered."
            or "The search is on its way.")) or nil
        d.search.reason = swhy
        d.search:SetEnabled(swhy == nil)
        d.search:SetText(d.searching and "Searching..." or "Search again")
        -- Buy: one click buys (Buy.Can: off while anything else is on its way, the reason in its tooltip).
        local why = x.why
        if x.ok and qty < 1 then why = "Type how many to buy." end
        local reason = (not x.ok or qty < 1) and why or nil
        d.buy.reason = reason
        d.buy.quiet = reason ~= nil and x.quiet or nil   -- (a purchase or a request on its way: no red line)
        d.buy:SetEnabled(reason == nil)
        d.buy:SetText(x.commodity and ("Buy cheapest " .. math.max(1, qty)) or "Buy cheapest")
        p.lastWhy = reason
        p.lastHeading = d.marketLines[1]:GetText()
    end

    -- Live while it shows: Buy follows the auction house (ready or busy, a purchase on its way); the scan's age.
    ns.OnTick(function()
        if not (Auction.Shown("buy") and d.itemID) then return end
        local x = Auction.BuyFacts(d.itemID, math.max(1, p.quantity()))
        local why = (not x.ok and x.why) or (p.quantity() < 1 and "Type how many to buy.") or nil
        if why ~= p.lastWhy or ns.LastScan.Heading(d.itemID) ~= p.lastHeading then p.refresh() end
    end)
    d:Hide()
    return p
end

for _, e in ipairs({ "SALVAGER_BUY", "SALVAGER_LEDGER", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "PLAYER_MONEY" }) do
    ns.On(e, function() if Auction.Shown("buy") then refresh() end end)
end
ns.On("SALVAGER_LASTSCAN", function(id) if Auction.Shown() and id == Auction.itemID then refresh() end end)

-- A purchase of the item shown answered: its price lines changed, so they are searched again (the table and the total
-- follow the answer).
local wasBusy
ns.On("SALVAGER_BUY", function()
    local busy = ns.Buy.Busy()
    if wasBusy and not busy and Auction.Shown("buy") and Auction.itemID and ns.Queue.open then
        ns.Prices.Refresh(Auction.itemID, function() refresh() end)
    end
    wasBusy = busy
end)
