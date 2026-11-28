-- Salvager: the main window's Arcane Salvager tab (SDD 131c). A table of the recipe's items (the Blueprint, the
-- Arcane Salvager, its two reagents, the tool) with their price now, its age and the best times, and under it a
-- statement of one craft in money (Craft.Summary through Prices.Salvager: nothing is computed here again). Its Scan
-- searches these items only (Prices.ScanSalvager). UI.lua draws the table like its other tabs and places the statement.
local _, ns = ...

local Data, W = ns.Data, ns.Widgets

local Tab = {}
ns.SalvagerTab = Tab

local GREY, GOLD, GREEN, RED = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040"
local SUB = 14   -- the statement's lines under a heading
local function grey(t) return GREY .. t .. "|r" end

------------------------------------------------------------------ the table

Tab.HEADER = { "Item", "Price now", "Age of the price", "Highest at", "Lowest at" }
-- (As the main window's views: width, justification. Age grows while it shows: as wide as "00m", the Materials' Age.)
Tab.COLS = { { 200, "LEFT" }, { 80, "RIGHT" }, { 50, "RIGHT" }, { 80, "RIGHT" }, { 80, "RIGHT" } }
Tab.SAMPLES = { nil, nil, "00m" }
Tab.HELP = {
    [2] = { "Price now", "The price of one now. Arcane Salvager, Vision Dust and Lesser Nether Essence are sold as "
        .. "commodities: the average of the cheapest units (20 by default, Options), without your own listings, as in "
        .. "the Materials tab. The Blueprint is sold as single auctions: the cheapest buyout.\n\n* = none listed now: "
        .. "the last price seen.\n\n~ = worked out from the other essence form, or TSM's market value: yours was over "
        .. "1.5 times it.\n\nGrey TSM = TSM's lowest value, as your price is missing or older than a day.\n\n"
        .. "Runed Golden Rod binds when picked "
        .. "up: it is never on the auction house, and a craft does not use it up." },
    [3] = { "Age of the price", "How long ago this price was scanned. Orange = older than twice your rescan setting.\n\n"
        .. "Grey \"TSM, 3 h old\": the price is TSM's, downloaded that long ago.\n\n"
        .. "Scan (above the table) searches these items again." },
    [4] = ns.Materials.HELP[12],
    [5] = ns.Materials.HELP[13],
}
Tab.TOOL_NOTE = "a tool: not used up"

--- One row per item of Data.SALVAGER_ITEMS, in its order: { cells, itemID, sort, notes }.
function Tab.Rows()
    local out, maxAge = {}, ns.PriceOldAfter()
    for _, x in ipairs(Data.SALVAGER_ITEMS) do
        local row = { itemID = x.id, notes = {}, ah = true }   -- (ah: its AH button, the Auction window, SDD 132)
        local name = ns.MaterialName(x.id)
        if x.auction == false then
            row.cells = ns.Materials.OwnColours({ name, grey(Tab.TOOL_NOTE), grey("-"), grey("-"), grey("-") })
            row.sort = { nil, false, false, false, false }
            row.notes[1] = string.format("%s binds when picked up: it is never on the auction house. The recipe needs it "
                .. "in your bags as a tool; a craft does not use it up.", name)
        else
            local e = ns.db.prices[x.id]
            local info = ns.PriceInfo(x.id)
            local price = info and info.p
            local age = e and e.t and (time() - e.t)
            -- (As the Materials' cells, SDD 139: the one mark of ns.PriceMark, each cell its own colour code.)
            local priceText = ns.Materials.PriceCell(info, e and "none listed" or "not scanned")
            local ageText = ns.Materials.AgeCell(info, age, maxAge)
            local highText, highAt, highNote = ns.Materials.BestCell(x.id, "high")
            local lowText, lowAt, lowNote = ns.Materials.BestCell(x.id, "low")
            row.cells = ns.Materials.OwnColours({ name, priceText, ageText, highText, lowText })
            row.sort = { nil, price or false, (info and info.src == "tsm") and (info.age or false) or (age or false),
                highAt or false, lowAt or false }
            row.notes[#row.notes + 1] = ns.PriceNote(info)
            row.notes[#row.notes + 1] = highNote
            row.notes[#row.notes + 1] = lowNote
        end
        out[#out + 1] = row
    end
    return out
end

------------------------------------------------------------------ the statement

-- (A statement, UI.md Statements: labels at the left, amounts flush right; + comes in, - goes out.)
Tab.STATEMENT_COLUMNS = { { "What", 260, key = "What" }, { "Amount", 90, "RIGHT", help = { "Amount", "Gold, silver and copper; + "
    .. "comes in, - goes out, at the prices now. Green and red: a gain or a loss, a saving or an extra cost." } },
    statement = true }

local function flow(c)
    c = math.floor((c or 0) + 0.5)
    return (c > 0 and "+" or "") .. ns.MoneyColumn(c)
end
local function real(c)
    c = math.floor((c or 0) + 0.5)
    return (c > 0 and GREEN or c < 0 and RED or "") .. flow(c) .. ((c ~= 0) and "|r" or "")
end
local function line(label, amount, tip) return { cells = { label, amount }, tip = tip, indent = SUB } end
local function heading(label, tip) return { cells = { GOLD .. label .. "|r", "" }, tip = tip, group = true } end
local function top(label, amount, tip) return { cells = { label, amount }, tip = tip } end
local function totalLine(label, amount, tip, final)
    return { cells = { label, amount }, tip = tip, rule = final and "final" or "total", bold = true }
end
local NOT_SCANNED = grey("not scanned")

-- What a price's mark says, in words, for a statement line that uses it (one mark rule, UI.md Tables 2, SDD 139a: the
-- table marks the price, the statement's label says it; an amount column has no marks).
local MARK_WORDS = { last = "the last price seen", pair = "from the other essence form", guard = "TSM's market value",
    tsm = "TSM's value" }
function Tab.MarkWords(id)
    local info = ns.PriceInfo(id)
    local w = info and MARK_WORDS[info.src]
    return w and (" (" .. w .. ")") or ""
end
local SOURCE = { stock = "at your Avg cost", price = "at the price now" }

--- The statement's title (UI.md Statements 1: what, for whom, for which time): the first column's title.
function Tab.StatementTitle()
    local char = ns.Gold and ns.Gold.Char(true)
    return "One Arcane Salvager, at the prices now" .. (char and (", for " .. char) or "")
end

--- The statement's rows from a Craft.Summary (`s`, default Prices.Salvager()).
function Tab.StatementRows(s)
    s = s or ns.Prices.Salvager()
    local rows, cost, recipe = {}, s.cost, Data.SALVAGER_RECIPE
    -- (A cost from the stock's average cost is an average, and so is all that uses it: UI.md Words 2.)
    local avg = cost.source == "stock" or cost.source == "mixed"
    local A = avg and "Avg " or ""
    local costLabel = A .. (avg and "cost" or "Cost") .. " to craft one"
    local cut = math.floor(ns.Cut() * 100 + 0.5) .. "%"
    rows[#rows + 1] = top("You know the recipe", s.known and "Yes" or "No", { "You know the recipe",
        string.format("Whether this character knows the Arcane Salvager recipe (Enchanting %d, a %s tool in the bags). "
            .. "The Blueprint teaches it.", recipe.skill, ns.MaterialName(recipe.tool)) })
    rows[#rows + 1] = heading("Craft one", { "Craft one", "The reagents one craft uses. Each at your stock's average "
        .. "cost when you hold as many as the craft needs with a known cost, else at its price now. The tool is not "
        .. "used up." })
    for _, p in ipairs(cost.parts) do
        local name = ns.MaterialName(p.id)
        rows[#rows + 1] = line(string.format("%d %s, %s%s", p.qty, name, SOURCE[p.source] or "no price yet",
            p.source == "price" and Tab.MarkWords(p.id) or ""),
            p.each and flow(-p.each * p.qty) or NOT_SCANNED, { name, p.each and string.format("%d at %s each: %s.",
                p.qty, ns.Money(math.floor(p.each + 0.5)), p.source == "stock" and "your stock's average cost (what one "
                .. "cost you, over many)" or "the price now") or "No price yet: scan it (Scan, above)." })
    end
    rows[#rows + 1] = totalLine(costLabel, cost.total and flow(-cost.total) or NOT_SCANNED, { costLabel,
        "The reagents above together." .. (avg and " An average: it rests on your stock's average cost." or "") })
    rows[#rows + 1] = top("Price to buy one crafted" .. Tab.MarkWords(Data.SALVAGER_ITEM),
        s.buy and flow(-s.buy) or NOT_SCANNED, { "Price to buy one crafted",
        "The Arcane Salvager's price now on the auction house (the table above)." })
    local cheaper = "Cheaper: craft or buy"
    if s.cheaper == "craft" then cheaper = "Cheaper: craft, it saves"
    elseif s.cheaper == "buy" then cheaper = "Cheaper: buy, crafting costs more by"
    elseif s.cheaper == "same" then cheaper = "Craft or buy: the same" end
    rows[#rows + 1] = top(cheaper, s.cheaper and real(s.buy - cost.total) or grey("not known"), { "Craft or buy",
        "The price to buy one crafted minus the cost to craft one. + green: crafting costs less. - red: buying costs "
            .. "less." })
    rows[#rows + 1] = heading("Craft and sell one", { "Craft and sell one", "What one crafted Arcane Salvager brings "
        .. "when you sell it at the price now, after the auction house cut, less what crafting it costs. No deposit "
        .. "counted." })
    rows[#rows + 1] = line("Sale price, after the " .. cut .. " cut" .. Tab.MarkWords(Data.SALVAGER_ITEM),
        s.sale and flow(s.sale) or NOT_SCANNED,
        { "Sale price", "The Arcane Salvager's price now, less the " .. cut .. " auction house cut." })
    rows[#rows + 1] = line(costLabel, cost.total and flow(-cost.total) or NOT_SCANNED, { costLabel, "From above." })
    rows[#rows + 1] = totalLine(A .. (avg and "profit" or "Profit") .. " per craft", s.profit and real(s.profit)
        or grey("not known"), { "Profit per craft", "The sale price after the cut, less the cost to craft one." }, true)
    rows[#rows + 1] = top(string.format("%s%s per stack of %d", A, avg and "profit" or "Profit", s.stack),
        s.profitStack and real(s.profitStack) or grey("not known"), { "Profit per stack",
            string.format("%d crafts and sales: %d times the profit per craft.", s.stack, s.stack) })
    if not s.known then
        rows[#rows + 1] = heading("Blueprint: Arcane Salvager", { "Blueprint: Arcane Salvager", "You do not know the "
            .. "recipe: the Blueprint teaches it." })
        rows[#rows + 1] = line("Price now" .. Tab.MarkWords(Data.SALVAGER_BLUEPRINT),
            s.blueprint and flow(-s.blueprint) or NOT_SCANNED, { "Blueprint",
            "Its cheapest buyout on the auction house now." })
        local back = s.payback and tostring(s.payback)
            or grey((s.blueprint and s.profit) and "never at these prices" or "not known")
        rows[#rows + 1] = line("Crafts sold to pay it back", back, { "Crafts sold to pay it back", "The Blueprint's "
            .. "price divided by the profit per craft, rounded up. Never: a craft makes no profit at these prices." })
    end
    return rows
end

------------------------------------------------------------------ the controls

--- The tab's Scan: these items' prices only (Prices.ScanSalvager); off away from the auction house and while a
--- material scan runs (which searches them too), with the reason.
function Tab.ScanButton(parent)
    local b = W.Button(parent, "Scan", 64, function() ns.Prices.ScanSalvager() end, "Searches the prices of the "
        .. "Blueprint, the Arcane Salvager, Vision Dust and Lesser Nether Essence once (a few seconds).")
    W.ReasonTip(b)
    Tab.scanButton = b
    return b
end

--- Sets the Scan button's state (UI.md Actions 3: off with the reason).
function Tab.UpdateScan()
    local b = Tab.scanButton
    if not b then return end
    local reason = (not ns.Queue.open and W.AH_CLOSED)
        or (ns.Prices.scanning and "A material scan runs now: it searches these items too.") or nil
    b.reason = reason
    b:SetEnabled(reason == nil)
end

--- What the table and the statement show, one line each (the "?" button).
function Tab.HelpLines()
    return {
        "The items of the Arcane Salvager recipe: the Blueprint that teaches it, the Arcane Salvager it makes, its "
            .. "reagents (2 Vision Dust, 1 Lesser Nether Essence) and its tool.",
        "Price now: the price of one on the auction house. Scan (above the table) searches these items again; a "
            .. "material scan searches them too.",
        "Highest at / Lowest at: the 3 hours of the day when its price is highest (sell then) or lowest (buy then), "
            .. "from the last 14 days, in " .. ns.TimesName() .. ".",
        "Under the table: one craft in money: its cost, craft or buy, and the profit of crafting and selling one.",
        "Avg: a value from your stock's average cost, an average over many.",
        "Hover a line or a column title for how it is worked out.",
    }
end

--- The statement under the table (a Widgets.List), made once by the main window.
function Tab.BuildStatement(parent)
    local l = W.List(parent, { rowHeight = 22 })
    l:SetColumns(Tab.STATEMENT_COLUMNS)
    l.margin = 20   -- (the room around it in the window: 10 px each side)
    l:SetSource(0, function() return nil end)
    Tab.statement = l
    return l
end

--- Fills the statement (and its title) from the prices now.
function Tab.RefreshStatement()
    local l = Tab.statement
    if not l then return end
    Tab.STATEMENT_COLUMNS[1][1] = Tab.StatementTitle()
    l:SetColumns(Tab.STATEMENT_COLUMNS)
    local rows = Tab.StatementRows()
    l:SetSource(#rows, function(i) return rows[i] end)
    l:Refresh()
    return rows
end

-- The recipe learned (the Blueprint used): "You know the recipe" changes.
for _, e in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB" }) do
    ns.On(e, function() if ns.UI and ns.UI.view == "salvager" and ns.UI.RequestRefresh then ns.UI.RequestRefresh() end end)
end

return Tab
