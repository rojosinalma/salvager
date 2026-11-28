-- Salvager: crafting the Arcane Salvager, booked (SDD 132). A cast of the recipe (spell 1263056) that succeeds takes
-- its reagents (2 Vision Dust, 1 Lesser Nether Essence) out of stock at their cost, known-cost units first (as a sale
-- takes them), and that cost goes to the crafted Arcane Salvagers (`ledger.crafted`, the books' check: paid +
-- materials bought + carried in = sales' cost + stock + crafted). The Arcane Salvager is no material: it has no stock
-- of its own; each craft is a record in `ledger.crafts` (the newest Crafted.MAX). Crafted.Book is pure (the specs load
-- it); the event glue at the end needs the game.
local _, ns = ...
ns = ns or {}

local Crafted = {}
ns.Crafted = Crafted

Crafted.MAX = 500   -- craft records kept (the newest); the cost of every craft stays in `crafted`

--- Books `times` crafts of `recipe` (default Data.SALVAGER_RECIPE) at time `t` on a ledger state.
--- @return table the record { t, id (the item made), qty, cost (of the known-cost reagents), unknown (reagent units of
---   no known cost, or not in stock), used = { [reagent] = units } }
function Crafted.Book(state, t, recipe, times)
    recipe = recipe or ns.Data.SALVAGER_RECIPE
    times = math.max(1, math.floor(times or 1))
    local cost, unknown, used = 0, 0, {}
    for _, r in ipairs(recipe.reagents) do
        local qty = r.qty * times
        local c, known = ns.Ledger.Take(state, r.id, qty)
        cost, unknown, used[r.id] = cost + c, unknown + (qty - known), qty
    end
    state.crafted = (state.crafted or 0) + cost
    state.crafts = state.crafts or {}
    local rec = { t = t, id = recipe.result, qty = recipe.made * times, cost = cost, unknown = unknown, used = used }
    state.crafts[#state.crafts + 1] = rec
    ns.Util.Cap(state.crafts, Crafted.MAX, "crafts booked")
    return rec
end

--- What every craft cost (the books' `crafted`).
function Crafted.Total(state) return state.crafted or 0 end

-- The game: the player's cast of the recipe succeeded (once per cast).
if ns.On then
    local seen = {}
    ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID, spellID)
        if unit ~= "player" or spellID ~= ns.Data.SALVAGER_RECIPE_SPELL then return end
        if castGUID and seen[castGUID] then return end
        if castGUID then seen[castGUID] = true end
        local rec = Crafted.Book(ns.db.ledger, time())
        local parts = {}
        for id, qty in pairs(rec.used) do parts[#parts + 1] = qty .. "x " .. ns.MaterialName(id) end
        table.sort(parts)
        ns.Log("INFO", "ledger", string.format("crafted %dx %s: %s out of stock, cost %s%s", rec.qty,
            ns.MaterialName(rec.id), table.concat(parts, " and "), ns.Money(rec.cost),
            rec.unknown > 0 and string.format(" (%d of no known cost)", rec.unknown) or ""),
            { item = rec.id, qty = rec.qty, cost = rec.cost, unknown = rec.unknown, used = rec.used })
        ns.Fire("SALVAGER_LEDGER")
    end)
end

return Crafted
