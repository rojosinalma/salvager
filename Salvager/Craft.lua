-- Salvager: the Arcane Salvager's recipe in money (SDD 128). Pure functions, no game API: the prices, the stock's
-- costs and the recipe come in as arguments.
--   cost to craft one = each reagent × its quantity, at the stock's average cost when you hold enough known-cost
--   units of it, else at its price now (each part says which); the tool is not used up and costs nothing per craft.
--   price to buy one crafted = the Arcane Salvager's price now; cheaper = craft or buy, by how much.
--   profit for crafting and selling one = its price now after the cut - the cost to craft.
--   per stack of 20 and Blueprint payback: the materials of many crafts, each reagent at the stock's average cost only
--   for the units the stock holds, the rest at its price now (Craft.Units); payback = crafts made and sold one after
--   another until their profits add up to the Blueprint's price.
-- (The tab names the cost to craft one "Craft Cost" and the profit per craft "Craft Profit": SalvagerTab.Statement.)
local _, ns = ...
ns = ns or {}

local Data = ns.Data
local Craft = {}
ns.Craft = Craft

--- The cost to craft one. `opts`: priceOf(id) = price each now (nil: not known), avgCostOf(id) = the stock's average
--- cost each of the known-cost units (nil: none), knownOf(id) = the known-cost units held, recipe (default
--- Data.SALVAGER_RECIPE).
--- @return table { total (nil when a reagent has no cost at all), parts = { { id, qty, each, source } }, source =
---   "stock" | "price" | "mixed" (nil when nothing is known), missing = { id, ... } }
function Craft.Cost(opts)
    local recipe = opts.recipe or Data.SALVAGER_RECIPE
    local out = { parts = {}, missing = {} }
    local total, sources = 0, {}
    for _, r in ipairs(recipe.reagents) do
        local held = opts.knownOf and opts.knownOf(r.id) or 0
        local avg = opts.avgCostOf and opts.avgCostOf(r.id)
        local each, source
        if avg and held >= r.qty then
            each, source = avg, "stock"
        else
            each = opts.priceOf and opts.priceOf(r.id)
            source = each and "price" or nil
        end
        out.parts[#out.parts + 1] = { id = r.id, qty = r.qty, each = each, source = source }
        if each then
            total = total + each * r.qty
            sources[source] = true
        else
            out.missing[#out.missing + 1] = r.id
        end
    end
    if #out.missing == 0 then out.total = math.floor(total + 0.5) end
    if sources.stock and sources.price then out.source = "mixed" else out.source = next(sources) end
    return out
end

--- Craft or buy: "craft" when crafting costs less than buying one, "buy" when buying does, "same" when equal; nil when
--- either is not known. @return string|nil, number|nil by how much (copper, 0 or more)
function Craft.Cheaper(cost, buy)
    if not cost or not buy then return nil end
    if cost < buy then return "craft", buy - cost end
    if buy < cost then return "buy", cost - buy end
    return "same", 0
end

--- Profit for crafting and selling one: the sale price after the cut, less the cost to craft. nil when unknown.
function Craft.Profit(sale, cost, cut)
    if not sale or not cost then return nil end
    return math.floor(sale * (1 - (cut or 0)) + 0.5) - cost
end

--- The materials of `crafts` crafts after `done` crafts already took their share of the stock (default 0): per
--- reagent, min(units the stock still holds, units needed) at the stock's average cost, the rest at its price now.
--- `opts` as Craft.Cost.
--- @return table { total (nil when a unit has no cost), need, stock (units, all reagents), parts = { { id, need,
---   stock, rest, avg, price } }, missing = { id, ... } }
function Craft.Units(opts, crafts, done)
    local recipe = opts.recipe or Data.SALVAGER_RECIPE
    local out = { parts = {}, missing = {}, need = 0, stock = 0 }
    local total = 0
    for _, r in ipairs(recipe.reagents) do
        local need = r.qty * crafts
        local avg = opts.avgCostOf and opts.avgCostOf(r.id)
        local left = avg and math.max(0, (opts.knownOf and opts.knownOf(r.id) or 0) - r.qty * (done or 0)) or 0
        local stock = math.min(left, need)
        local rest = need - stock
        local price = opts.priceOf and opts.priceOf(r.id)
        out.parts[#out.parts + 1] = { id = r.id, need = need, stock = stock, rest = rest, avg = avg, price = price }
        out.need, out.stock = out.need + need, out.stock + stock
        total = total + (stock > 0 and stock * avg or 0)
        if rest > 0 then
            if price then total = total + rest * price else out.missing[#out.missing + 1] = r.id end
        end
    end
    if #out.missing == 0 then out.total = math.floor(total + 0.5) end
    return out
end

--- How many crafts, made and sold one after another, pay back `price` (the Blueprint's): each craft's profit = `sale`
--- (one crafted, after the cut) - its materials (Craft.Units of that craft: from the stock while it holds them, then
--- at the price now). @return number|nil crafts; nil and true = never (after the stock a craft makes no profit), nil
--- alone = not known
function Craft.PaybackFrom(opts, price, sale)
    if not price or not sale then return nil end
    local recipe = opts.recipe or Data.SALVAGER_RECIPE
    local stocked = 0   -- (the crafts that take at least one unit from the stock)
    for _, r in ipairs(recipe.reagents) do
        if opts.avgCostOf and opts.avgCostOf(r.id) then
            stocked = math.max(stocked, math.ceil((opts.knownOf and opts.knownOf(r.id) or 0) / r.qty))
        end
    end
    local sum = 0
    for n = 1, stocked do
        local c = Craft.Units(opts, 1, n - 1).total
        if not c then return nil end
        sum = sum + sale - c
        if sum >= price then return n end
    end
    local c = Craft.Units(opts, 1, stocked).total
    if not c then return nil end
    local each = sale - c
    if each <= 0 then return nil, true end
    return math.max(1, stocked + math.ceil((price - sum) / each))
end

--- Everything the Arcane Salvager tab's statement shows. `opts` as Craft.Cost, plus cut and known (the recipe is
--- known).
--- @return table { known, cost (Craft.Cost), buy (price to buy one crafted), cheaper, by, sale (after the cut),
---   profit, profitStack, stack, stackCost (Craft.Units of a stack), blueprint (its price now), payback, never (it
---   never pays back), paybackUnits (Craft.Units of the payback's crafts) }
function Craft.Summary(opts)
    local recipe = opts.recipe or Data.SALVAGER_RECIPE
    local priceOf = opts.priceOf or function() return nil end
    local s = { known = opts.known and true or false, stack = recipe.stack }
    s.cost = Craft.Cost(opts)
    s.buy = priceOf(recipe.result)
    s.cheaper, s.by = Craft.Cheaper(s.cost.total, s.buy)
    s.sale = s.buy and math.floor(s.buy * (1 - (opts.cut or 0)) + 0.5) or nil
    s.profit = Craft.Profit(s.buy, s.cost.total, opts.cut)
    s.stackCost = Craft.Units(opts, recipe.stack)
    s.profitStack = s.sale and s.stackCost.total and (s.sale * recipe.made * recipe.stack - s.stackCost.total) or nil
    s.blueprint = priceOf(Data.SALVAGER_BLUEPRINT)
    s.payback, s.never = Craft.PaybackFrom(opts, s.blueprint, s.sale and s.sale * recipe.made)
    s.paybackUnits = s.payback and Craft.Units(opts, s.payback) or nil
    return s
end

return Craft
