-- Salvager: the main window's Arcane Salvager tab (SDD 131c). A table of the recipe's items (the Blueprint, the
-- Arcane Salvager, its two reagents; not the tool, which binds when picked up)
-- with their price now, its age and the best times, and under it the
-- statement of one craft in money, in two insets, Craft Cost and Craft Profit (Craft.Summary through Prices.Salvager:
-- nothing is computed here again). Its Scan
-- searches these items only (Prices.ScanSalvager). UI.lua draws the table like its other tabs and places the statement.
local _, ns = ...

local Data, W = ns.Data, ns.Widgets

local Tab = {}
ns.SalvagerTab = Tab

local GREY, GOLD, GREEN, RED = "|cff808080", "|cffffd100", "|cff40ff40", "|cffff4040"
local SUB = 14   -- the statement's lines under a heading
local function grey(t) return GREY .. t .. "|r" end

------------------------------------------------------------------ the table

Tab.HEADER = { "Item", "Average price now", "Age of the price", "Highest avg at", "Lowest avg at" }
-- What each value is, and how it is made (UI.md Words 2; the title's hover shows the formula last).
Tab.KINDS = { "raw", "average", "raw", "average", "average" }
Tab.FORMULAS = {
    [2] = function() local n = ns.db.settings.priceUnits
        return string.format("a commodity: the sum of the prices of the cheapest %d units others list / %d, held at "
            .. "a ceiling from its last 24 hours as in the Materials tab; the Blueprint: its cheapest buyout.", n, n) end,
    [4] = ns.Materials.COLUMNS[13].formula,
    [5] = ns.Materials.COLUMNS[14].formula,
}
-- (As the main window's views: width, justification. Age grows while it shows: as wide as "00m", the Materials' Age.)
Tab.COLS = { { 200 }, { 80 }, { 50 }, { 80 }, { 80 } }
Tab.SAMPLES = { nil, nil, "00m" }
Tab.HELP = {
    [2] = { "Average price now", "The price of one now. Arcane Salvager, Vision Dust and Lesser Nether Essence are sold as "
        .. "commodities: the average of the cheapest units (20 by default, Options), without your own listings, as in "
        .. "the Materials tab. The Blueprint is sold as single auctions: the cheapest buyout.\n\n* = none listed now: "
        .. "the last price seen.\n\n~ = worked out from the other essence form "
        .. "(3 lesser = 1 greater).\n\n^ = held at its calculated ceiling: the scan's price was far over its prices of "
        .. "the last 24 hours.\n\nm = a thin market: the median of the cheapest units, not their average." },
    [3] = { "Age of the price", "How long ago the price shown was scanned. Orange = older than twice your rescan setting.\n\n"
        .. "Scan (above the table) searches these items again." },
    [4] = ns.Materials.HELP[13],
    [5] = ns.Materials.HELP[14],
}
--- The tab's items: Data.SALVAGER_ITEMS that the auction house sells, in its order (the user, 2026-11-29: the Runed
--- Golden Rod, a tool that binds when picked up, is not in the list).
function Tab.Items()
    local out = {}
    for _, x in ipairs(Data.SALVAGER_ITEMS) do if x.auction ~= false then out[#out + 1] = x end end
    return out
end

--- One row per item of Tab.Items, in its order: { cells, itemID, sort, notes }.
function Tab.Rows()
    local out, maxAge = {}, ns.PriceOldAfter()
    for _, x in ipairs(Tab.Items()) do
        local row = { itemID = x.id, notes = {}, ah = true }   -- (ah: its Buy button, the Auction window, SDD 132g)
        local name = ns.MaterialName(x.id)
        local e = ns.db.prices[x.id]
        local info = ns.PriceInfo(x.id)
        local price = info and info.p
        local age = info and info.t and (time() - info.t) or (e and e.t and (time() - e.t))   -- (of the price shown)
        -- (As the Materials' cells, SDD 139: the one mark of ns.PriceMark, each cell its own colour code.)
        local priceText = ns.Materials.PriceCell(info, e and "none listed" or "not scanned")
        local ageText = ns.Materials.AgeCell(age, maxAge)
        local highText, highAt, highNote = ns.Materials.BestCell(x.id, "high")
        local lowText, lowAt, lowNote = ns.Materials.BestCell(x.id, "low")
        row.cells = ns.Materials.OwnColours({ name, priceText, ageText, highText, lowText })
        row.sort = { nil, price or false, age or false,
            highAt or false, lowAt or false }
        row.notes[#row.notes + 1] = ns.PriceNote(info)
        if x.commodity == false and price then
            -- (Its price is one listing's: the title says "Average", the row says what it is.)
            row.notes[#row.notes + 1] = "Average price now of the Blueprint: its cheapest buyout (one listing), not "
                .. "an average."
        end
        row.notes[#row.notes + 1] = highNote
        row.notes[#row.notes + 1] = lowNote
        out[#out + 1] = row
    end
    return out
end

------------------------------------------------------------------ the statement

-- (A statement, UI.md Statements: labels at the left, amounts flush right; + comes in, - goes out.) Two insets, Craft
-- Cost and Craft Profit (the user, 2026-11-29): each has its total in its title band, next to its name, and opens and
-- closes with a click on that band (Tables 15, remembered in ns.GroupState("salvager.statement")).
local AMOUNT_HELP = { "Amount", "Gold, silver and copper; + comes in, - goes out, at the prices now. Green and red: a "
    .. "gain or a loss, a saving or an extra cost." }

local function flow(c)
    c = math.floor((c or 0) + 0.5)
    return (c > 0 and "+" or "") .. ns.MoneyColumn(c, "column")
end
local function real(c)
    c = math.floor((c or 0) + 0.5)
    return (c > 0 and GREEN or c < 0 and RED or "") .. flow(c) .. ((c ~= 0) and "|r" or "")
end
local function line(label, amount, tip) return { cells = { label, amount }, tip = tip, indent = SUB } end
local function heading(label, tip) return { cells = { GOLD .. label .. "|r", "" }, tip = tip, group = true } end
local function top(label, amount, tip) return { cells = { label, amount }, tip = tip } end
local NOT_SCANNED = grey("not scanned")

-- What a price's mark says, in words, for a statement line that uses it (one mark rule, UI.md Tables 2, SDD 139a: the
-- table marks the price, the statement's label says it; an amount column has no marks).
local MARK_WORDS = { last = "the last price seen", pair = "from the other essence form" }
--- `raw`: the line shows the price before its ceiling (the Blueprint's cheapest buyout), so no ceiling words.
function Tab.MarkWords(id, raw)
    local info = ns.PriceInfo(id)
    local w = info and (MARK_WORDS[info.src] or (info.capped and not raw and "held at its ceiling")
        or (info.thin and "a thin market's median"))
    return w and (" (" .. w .. ")") or ""
end
local SOURCE = { stock = "at your Avg cost", price = "at the average price now" }

--- A label's end for many crafts' materials (Craft.Units `u`): how many units come from the stock, "" when none.
function Tab.FromStock(u)
    return u.stock > 0 and string.format(" (%d of %d from your stock)", u.stock, u.need) or ""
end

--- What many crafts' materials are made of (Craft.Units `u`), per reagent: the units from the stock at their Avg cost
--- and the rest at the average price now, each with its price each.
function Tab.UnitsWords(u)
    local out = {}
    for _, p in ipairs(u.parts) do
        local each = function(c) return c and (" (" .. ns.Money(math.floor(c + 0.5), "average") .. " each)") or
            " (no price yet)" end
        out[#out + 1] = string.format("%d %s: %d from your stock at their Avg cost%s, %d at the average price now%s.",
            p.need, ns.MaterialName(p.id), p.stock, p.stock > 0 and each(p.avg) or "", p.rest,
            p.rest > 0 and each(p.price) or "")
    end
    return table.concat(out, " ")
end

--- What the statement is, for whom and for which time (UI.md Statements 1): the first line of each title's help.
function Tab.StatementTitle()
    local char = ns.Gold and ns.Gold.Char(true)
    return "One Arcane Salvager, at the prices now" .. (char and (", for " .. char) or "")
end

--- The open and closed state of the two insets (saved; both start open).
function Tab.Closed() return ns.GroupState("salvager.statement") end

--- The two insets from a Craft.Summary (`s`, default Prices.Salvager()): { cost = part, profit = part }, each part =
--- { key, title, amount, help, rows, open }: its name and total for the title band, the rows under it (none while
--- it is closed: `all` keeps them, for the specs and the "?").
function Tab.Statement(s)
    s = s or ns.Prices.Salvager()
    local cost, recipe = s.cost, Data.SALVAGER_RECIPE
    local closed = Tab.Closed()
    -- (A cost from the stock's average cost is an average, and so is all that uses it: UI.md Words 2.)
    local avg = cost.source == "stock" or cost.source == "mixed"
    local costName = avg and "Avg Craft Cost" or "Total Craft Cost"
    local cut = math.floor(ns.Cut() * 100 + 0.5) .. "%"
    local who = Tab.StatementTitle() .. "."
    local costAmount = cost.total and flow(-cost.total) or NOT_SCANNED

    local rows = {}
    for _, p in ipairs(cost.parts) do
        local name = ns.MaterialName(p.id)
        rows[#rows + 1] = line(string.format("%d %s, %s%s", p.qty, name, SOURCE[p.source] or "no price yet",
            p.source == "price" and Tab.MarkWords(p.id) or ""),
            p.each and flow(-p.each * p.qty) or NOT_SCANNED, { name, p.each and string.format("%d at %s each: %s.",
                p.qty, ns.Money(math.floor(p.each + 0.5), "average"), p.source == "stock" and "your stock's average cost "
                .. "(what one cost you, over many)" or "the average price now") or "No price yet: scan it (Scan, above)." })
    end
    rows[#rows + 1] = top("Average price to buy one crafted" .. Tab.MarkWords(Data.SALVAGER_ITEM),
        s.buy and flow(-s.buy) or NOT_SCANNED, { "Average price to buy one crafted",
        "The Arcane Salvager's average price now on the auction house (the table above)." })
    local cheaper = "Calculated difference: craft or buy"
    if s.cheaper == "craft" then cheaper = "Calculated difference: crafting saves"
    elseif s.cheaper == "buy" then cheaper = "Calculated difference: crafting costs more by"
    elseif s.cheaper == "same" then cheaper = "Calculated difference: craft or buy, the same" end
    rows[#rows + 1] = top(cheaper, s.cheaper and real(s.buy - cost.total) or grey("not known"), { "Calculated "
        .. "difference", "Average price to buy one crafted - " .. costName .. ". + green: crafting costs less. - red: "
            .. "buying costs less." })
    rows[#rows + 1] = top("You know the recipe", s.known and "Yes" or "No", { "You know the recipe",
        string.format("Whether this character knows the Arcane Salvager recipe (Enchanting %d, a %s tool in the bags). "
            .. "The Blueprint teaches it.", recipe.skill, ns.MaterialName(recipe.tool)) })
    local costPart = { key = "cost", title = costName, amount = costAmount, value = cost.total and -cost.total,
        all = rows, help = { costName, who,
        "The materials one craft uses, together. Each at your stock's average cost when you hold as many as the craft "
            .. "needs with a known cost, else at its price now. The tool is not used up."
            .. (avg and " An average: it rests on your stock's average cost." or ""),
        "A click on the title opens and closes the table." } }

    local profitName = avg and "Avg Craft Profit" or "Expected Craft Profit"
    rows = {}
    rows[#rows + 1] = line("Average sale price, after the " .. cut .. " cut" .. Tab.MarkWords(Data.SALVAGER_ITEM),
        s.sale and flow(s.sale) or NOT_SCANNED,
        { "Average sale price", "The Arcane Salvager's average price now x (1 - " .. cut .. " auction house cut)." })
    rows[#rows + 1] = line(costName, costAmount, { costName, "From " .. costName .. ", above." })
    -- (In the cells' font, the same size as the profit per craft in the title: the user, 2026-11-29.) A stack takes
    -- the stock's Avg cost only for the units it holds, the rest at the price now (Craft.Units).
    local su = s.stackCost
    local stackAvg = su.stock > 0
    rows[#rows + 1] = top(string.format("%s per stack of %d%s", stackAvg and "Avg profit" or "Expected profit", s.stack,
        Tab.FromStock(su)), s.profitStack and real(s.profitStack) or grey("not known"),
        { (stackAvg and "Avg" or "Expected") .. " profit per stack", string.format("%d crafts and sales: %d x the "
            .. "Average sale price, after the cut, less the materials of %d crafts. ", s.stack, s.stack, s.stack)
            .. Tab.UnitsWords(su) })
    if not s.known then
        rows[#rows + 1] = heading("Blueprint: Arcane Salvager", { "Blueprint: Arcane Salvager", "You do not know the "
            .. "recipe: the Blueprint teaches it." })
        rows[#rows + 1] = line("Cheapest buyout now" .. Tab.MarkWords(Data.SALVAGER_BLUEPRINT, true),
            s.blueprint and flow(-s.blueprint) or NOT_SCANNED, { "Blueprint",
            "Its cheapest buyout on the auction house now." })
        local back = s.payback and tostring(s.payback) or grey(s.never and "never at these prices" or "not known")
        local pu = s.paybackUnits
        rows[#rows + 1] = line("Calculated crafts to pay it back" .. (pu and Tab.FromStock(pu) or ""), back,
            { "Calculated crafts to pay it back", "Crafts made and sold one after another until their profits add up "
            .. "to the Blueprint's price: each the Average sale price, after the cut, less its materials, from your "
            .. "stock at their Avg cost while it holds them, then at the average price now."
            .. (pu and (" " .. Tab.UnitsWords(pu)) or ""), "Never: after your stock, a craft makes no profit at "
            .. "these prices." })
    end
    local profitPart = { key = "profit", title = profitName, amount = s.profit and real(s.profit) or grey("not known"),
        value = s.profit, all = rows, help = { profitName, who, "What one crafted Arcane Salvager brings when you sell it at the price "
            .. "now, after the auction house cut, less the " .. costName .. ". No deposit counted."
            .. (avg and " An average: it rests on your stock's average cost." or ""),
        "A click on the title opens and closes the table." } }
    for _, part in ipairs({ costPart, profitPart }) do
        -- (One way to open and close, ns.HeadingToggle: part.open and part.onClick.)
        ns.HeadingToggle(part, closed, part.key, function() if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end end)
        part.rows = part.open and part.all or {}
    end
    return { cost = costPart, profit = profitPart }
end

--- Every line of both insets as rows, each title first as a row of its own (name and total), open or closed: what
--- the statement says, for the specs and the checks.
function Tab.StatementRows(s)
    local st, out = Tab.Statement(s), {}
    for _, part in ipairs({ st.cost, st.profit }) do
        out[#out + 1] = { cells = { part.title, part.amount }, title = true }
        for _, r in ipairs(part.all) do out[#out + 1] = r end
    end
    return out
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
            .. "materials (2 Vision Dust, 1 Lesser Nether Essence) and its tool.",
        "Average price now: the average price of one on the auction house. Scan (above the table) searches these items again; a "
            .. "material scan searches them too.",
        "Highest avg at / Lowest avg at: the 3 hours of the day when its average price is highest (sell then) or lowest (buy then), "
            .. "from the last 14 days, in " .. ns.TimesName() .. ".",
        "Under the table, two tables of one craft in money: Total Craft Cost (its materials, craft or buy) and Expected "
            .. "Craft Profit "
            .. "(crafting and selling one). Each total is in its title; a click on a title closes or opens its table.",
        "Avg: a value from your stock's average cost, an average over many.",
        "Hover a line or a column title for how it is worked out.",
    }
end

--- The statement under the table: two Widgets.Lists, Craft Cost (Tab.statement) and Craft Profit (Tab.profit), made
--- once by the main window (and its pop-out). @return the Craft Cost list, the Craft Profit list
function Tab.BuildStatement(parent)
    local out = {}
    for n = 1, 2 do
        local l = W.List(parent, { rowHeight = 22 })
        l:SetColumns({ { "What", 260, key = "What", kind = "raw" }, { "Amount", 90, key = "Amount", kind = "label" },
            statement = true })
        l.margin = 20   -- (the room around it in the window: 10 px each side)
        l:SetSource(0, function() return nil end)
        out[n] = l
    end
    Tab.statement, Tab.profit = out[1], out[2]
    return out[1], out[2]
end

--- Fills both insets (their titles: name and total) from the prices now. `place(st)`: the window places them first
--- (their heights follow their rows). @return the Statement (Tab.Statement)
function Tab.RefreshStatement(place)
    if not Tab.statement then return end
    local st = Tab.Statement()
    if place then place(st) end
    for _, x in ipairs({ { Tab.statement, st.cost }, { Tab.profit, st.profit } }) do
        local l, part = x[1], x[2]
        -- (Money in a title as in a cell, gold and silver: Tables 2; the copper on its hover.)
        local help = AMOUNT_HELP
        if part.value then
            help = { AMOUNT_HELP[1], "The calculated total, exactly: " .. ns.Money(part.value, "calculated") .. ".",
                AMOUNT_HELP[2] }
        end
        l:SetColumns({ { part.title, 260, key = "What", help = part.help, kind = "raw" },
            { W.CellText(part.amount), 90, key = "Amount", help = help, kind = "label" }, statement = true })
        l.titleOpen = part.open
        l.onTitleClick = part.onClick
        local rows = part.rows
        l:SetSource(#rows, function(i) return rows[i] end)
        l:Refresh()
    end
    return st
end

-- The recipe learned (the Blueprint used): "You know the recipe" changes.
for _, e in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB" }) do
    ns.On(e, function() if ns.UI and ns.UI.Shows and ns.UI.Shows("salvager") then ns.UI.RequestRefresh() end end)
end

return Tab
