-- Salvager: crafting the Arcane Salvager, booked (SDD 132). A cast of the recipe (spell 1263056) that succeeds takes
-- its reagents (2 Vision Dust, 1 Lesser Nether Essence) out of stock at their cost, known-cost units first (as a sale
-- takes them), and that cost goes to the crafted Arcane Salvagers (`ledger.crafted`, the books' check: paid +
-- materials bought + carried in = sales' cost + stock + crafted). The Arcane Salvager is no material: it has no stock
-- of its own; each craft is a record in `ledger.crafts` (the newest Crafted.MAX). Crafted.Book is pure (the specs load
-- it); the event glue at the end needs the game.
-- Reinvestment (SDD 157, option 1 "neutral at cost"): each record keeps what its reagents were worth at the craft
-- (`value`, as the Gold statement counts the stock), so the statement's stock change counts them at value = cost (no
-- drop); `ledger.craftedUnits[id]` counts every unit used (it outlives the cap of the records).
local _, ns = ...
ns = ns or {}

local Crafted = {}
ns.Crafted = Crafted

Crafted.MAX = 500   -- craft records kept (the newest); the cost of every craft stays in `crafted`

--- Books `times` crafts of `recipe` (default Data.SALVAGER_RECIPE) at time `t` on a ledger state.
--- `valueOf(id)`: what one unit of a reagent is worth now (Model.UnitValue), or nil: that reagent counts at its cost.
--- @return table the record { t, id (the item made), qty, cost (of the known-cost reagents), unknown (reagent units of
---   no known cost, or not in stock), used = { [reagent] = units }, value (the reagents' worth at the craft) }
function Crafted.Book(state, t, recipe, times, valueOf)
    recipe = recipe or ns.Data.SALVAGER_RECIPE
    times = math.max(1, math.floor(times or 1))
    local cost, unknown, used, value = 0, 0, {}, 0
    state.craftedUnits = state.craftedUnits or {}
    for _, r in ipairs(recipe.reagents) do
        local qty = r.qty * times
        local c, known = ns.Ledger.Take(state, r.id, qty)
        local each = valueOf and valueOf(r.id)
        cost, unknown, used[r.id] = cost + c, unknown + (qty - known), qty
        value = value + (each and math.floor(each * qty) or c)
        state.craftedUnits[r.id] = (state.craftedUnits[r.id] or 0) + qty
    end
    state.crafted = (state.crafted or 0) + cost
    state.crafts = state.crafts or {}
    local rec = { t = t, id = recipe.result, qty = recipe.made * times, cost = cost, unknown = unknown, used = used,
        value = value }
    state.crafts[#state.crafts + 1] = rec
    ns.Util.Cap(state.crafts, Crafted.MAX, "crafts booked")
    return rec
end

--- What every craft cost (the books' `crafted`).
function Crafted.Total(state) return state.crafted or 0 end

--- Once (`state.craftsValued`): the records from before 0.4.28 get their `value`, `valueAt(id, t)` (one unit's worth
--- at the craft: the price nearest before it, else now, times the sell price ratio) per reagent; with no price, the
--- record counts at its cost (neutral). `craftedUnits` is filled from the records kept.
--- @return number|nil the records valued, nil when done before
function Crafted.ValueOld(state, valueAt)
    if state.craftsValued then return nil end
    state.craftsValued = true
    local n, units = 0, state.craftedUnits == nil and {} or nil
    for _, rec in ipairs(state.crafts or {}) do
        if units then
            for id, qty in pairs(rec.used or {}) do units[id] = (units[id] or 0) + qty end
        end
        if rec.value == nil then
            local value, priced = 0, false
            for id, qty in pairs(rec.used or {}) do
                local each = valueAt(id, rec.t or 0)
                if each then value, priced = value + math.floor(each * qty), true end
            end
            -- (A reagent with no price: its share of the cost, as Book counts it; all unpriced: the cost.)
            if priced then
                local total = 0
                for _, qty in pairs(rec.used or {}) do total = total + qty end
                for id, qty in pairs(rec.used or {}) do
                    if not valueAt(id, rec.t or 0) then
                        value = value + math.floor((rec.cost or 0) * qty / math.max(1, total))
                    end
                end
                rec.value = value
            else
                rec.value = rec.cost or 0
            end
            n = n + 1
        end
    end
    if units then state.craftedUnits = units end
    return n
end

--- The reagent units used in crafts from `from` to `to` (both included; both nil: every craft, the records dropped
--- by the cap too). @return table { [id] = units }
function Crafted.UnitsUsed(state, from, to)
    if not from and not to and state.craftedUnits then return state.craftedUnits end
    local out = {}
    for _, rec in ipairs(state.crafts or {}) do
        local t = rec.t or 0
        if t >= (from or 0) and t <= (to or math.huge) then
            for id, qty in pairs(rec.used or {}) do out[id] = (out[id] or 0) + qty end
        end
    end
    return out
end

-- The game: the player's cast of the recipe succeeded (once per cast).
if ns.On then
    local seen = {}
    ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID, spellID)
        if unit ~= "player" or spellID ~= ns.Data.SALVAGER_RECIPE_SPELL then return end
        if castGUID and seen[castGUID] then return end
        if castGUID then seen[castGUID] = true end
        local rec = Crafted.Book(ns.db.ledger, time(), nil, 1, ns.UnitValue)
        local parts = {}
        for id, qty in pairs(rec.used) do parts[#parts + 1] = qty .. "x " .. ns.MaterialName(id) end
        table.sort(parts)
        ns.Log("INFO", "ledger", string.format("crafted %dx %s: %s out of stock, total cost %s, estimated "
            .. "value %s%s", rec.qty, ns.MaterialName(rec.id), table.concat(parts, " and "), ns.Money(rec.cost, "calculated"),
            ns.Money(rec.value, "estimate"),
            rec.unknown > 0 and string.format(" (%d of no known cost)", rec.unknown) or ""),
            { item = rec.id, qty = rec.qty, cost = rec.cost, value = rec.value, unknown = rec.unknown, used = rec.used })
        ns.Fire("SALVAGER_LEDGER")
    end)
end

return Crafted
