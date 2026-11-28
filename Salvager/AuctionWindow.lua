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
function Auction.Select(key)
    if not f then return end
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

--- The "AH" button of a row (the Materials tab and window, the Arcane Salvager tab): on where the auction house sells
--- the item. @return boolean enabled, string tooltip (which tab it opens), string|nil reason (off)
function Auction.ButtonState(itemID)
    if not Auction.Is(itemID) then
        return false, nil, string.format("%s binds when picked up: it is not sold at the auction house.",
            ns.MaterialName(itemID))
    end
    local bags = ns.Post.BagCount(itemID)
    if Auction.CanSell(itemID) and bags > 0 then
        return true, string.format("Opens the Salvager Auction window on Sell: you hold %d. Its Buy tab buys more.", bags)
    end
    if not Auction.CanSell(itemID) then return true, "Opens the Salvager Auction window on Buy." end
    return true, "Opens the Salvager Auction window on Buy: you hold none. Its Sell tab posts what you hold."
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
    Auction.Select(tab)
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
    local ok, why = ns.Buy.Can(itemID, qty)
    return { cost = ns.LastScan.Cost(itemID, qty), listed = listed, commodity = commodity, ok = ok, why = why,
        qty = qty }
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
    d.note = W.Label(d, "", "GameFontHighlightSmall")
    d.note:SetPoint("TOPLEFT", d.lines[5], "BOTTOMLEFT", 0, -8)
    d.note:SetWidth(LEFT_W)
    d.note:SetJustifyH("LEFT")
    d.warn = W.Label(d, "", "GameFontHighlightSmall")
    d.warn:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 16, 44)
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
    d.list:SetColumns(ns.LastScan.Columns(), "auction.buy")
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
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        W.AddHelp(GameTooltip, self:GetText() or "Buy", { "Buys at once: the cheapest units the others list, in this "
            .. "click. The auction house says the price first: Salvager confirms it only when it is at most "
            .. math.floor(ns.Buy.CEILING * 100 + 0.5) .. "% over the total shown, within "
            .. ns.Buy.QUOTE_WAIT .. " s; else it cancels and says why." })
        if self.reason then GameTooltip:AddLine(self.reason, 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    d.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
    footer:Hide()

    function p.quantity()
        if d.itemID and not ns.Prices.IsCommodity(d.itemID) then return 1 end
        return math.max(0, math.floor(tonumber(d.qty:GetText()) or 0))
    end

    function p.setItem(itemID)
        if d.itemID == itemID then return end
        d.itemID, d.searching = itemID, false
        local commodity = ns.Prices.IsCommodity(itemID)
        d.qty:SetText(tostring(commodity and (ns.db.settings.priceUnits or 20) or 1))
        d.qty:SetEnabled(commodity)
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
            d.lines[1]:SetText("Cost: " .. GREY .. "not scanned yet|r")
        elseif not c then
            d.lines[1]:SetText("Cost: " .. GREY .. "nobody else lists it|r")
        else
            d.lines[1]:SetText(string.format("Cost of the cheapest %d: %s%s", c.qty, ns.Money(c.total),
                c.short and (RED .. string.format("  (only %d listed)", c.qty) .. "|r") or ""))
        end
        d.lines[2]:SetText("Avg price each: " .. (c and ns.Money(c.each) or "-")
            .. (c and c.top and c.top ~= c.each and ("   " .. GREY .. "the dearest " .. ns.Money(c.top) .. "|r") or ""))
        local price = ns.PriceOf(id)
        d.lines[3]:SetText("Price now: " .. (price and ns.Money(price) or (GREY .. "not scanned|r"))
            .. (x.commodity and string.format("  %s(avg of the cheapest %d)|r", GREY, ns.db.settings.priceUnits or 20)
                or ""))
        local s = ns.db.ledger.stock[id]
        local avg = ns.Ledger.AvgCost(ns.db.ledger, id)
        d.lines[4]:SetText("In your stock: " .. (s and s.qty > 0 and (s.qty .. (avg and (" at " .. ns.Money(avg)
            .. " each") or "")) or (GREY .. (Data.MATERIAL_BY_ID[id] and "none" or "not a material: not in stock")
            .. "|r")))
        d.lines[5]:SetText("Your gold: " .. ns.Money(GetMoney()))
        d.note:SetText(GREY .. string.format("Buy pays at most %d%% over the total of the last search: a dearer price "
            .. "is cancelled. A material bought goes into your stock at what it cost.",
            math.floor(ns.Buy.CEILING * 100 + 0.5)) .. "|r")
        d.warn:SetText(c and GetMoney() < c.total and "Not enough gold for all of them." or "")
        local e = ns.LastScan.Get(id)
        d.marketLines[1]:SetText(ns.LastScan.Heading(id))
        local lines = e and #e.lines or 0
        d.marketLines[2]:SetText(string.format("%sOthers list|r %d units in %d price lines", GOLD, x.listed, lines))
        local rows = ns.LastScan.Rows(id, ns.Queue.open and "click Search again." or "open the auction house.")
        -- A click on a line buys up to it: the quantity becomes the units at or under its price.
        for _, row in ipairs(rows) do
            if row.sort and x.commodity then
                row.onClick = function()
                    d.qty:SetText(tostring(row.sort[4]))
                    p.refresh()
                end
            end
        end
        d.list:SetSource(#rows, function(i) return rows[i] end)
        d.list:Refresh()
        W.FitTables(win, { d.list }, "buy")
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
