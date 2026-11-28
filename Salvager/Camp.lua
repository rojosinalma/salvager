-- Salvager: the camp planner (pure: no game API; SDD 135). How many pieces of gear and how much gold the next
-- Arcane Salvager camp can take: the camp lasts 15 minutes, then about an hour of cooldown (SDD 76), so the gear for
-- it is bought before and waits in the bags. It takes the listings on offer (the gear scan's deals, each with the
-- Avg profit the scan computed) the best Avg profit first, one bag slot per piece (gear does not stack), while there
-- are bag slots, gold, time in the camp and listings, and says which of them limits it.
local _, ns = ...

local Camp = {}
ns.Camp = Camp

Camp.MINUTES = 15            -- the camp's length (the user, 2026-11-26: SDD 76)
Camp.COOLDOWN_MINUTES = 60   -- and about this long until the next one
Camp.PACE_FIRST = 150 / 36   -- seconds per disenchant of the first camp, measured (36 in 150 s, SDD 74): no data yet
Camp.PACE_GAP = 30           -- two disenchants this close are one sitting
Camp.PACE_MIN = 10           -- gaps of the player's own needed to use his pace

--- Seconds per disenchant near the Salvager: the median gap between two disenchants with it in one sitting.
--- @return number seconds, number gaps it rests on (0 = the first camp's measured pace)
function Camp.Pace(disenchants)
    local gaps, last = {}, nil
    for _, r in ipairs(disenchants or {}) do
        local t = r.t
        if t and r.salvager and last and t >= last and t - last <= Camp.PACE_GAP then gaps[#gaps + 1] = t - last end
        last = r.salvager and t or nil
    end
    if #gaps < Camp.PACE_MIN then return Camp.PACE_FIRST, 0 end
    table.sort(gaps)
    local n = #gaps
    local mid = n % 2 == 1 and gaps[(n + 1) / 2] or (gaps[n / 2] + gaps[n / 2 + 1]) / 2
    return math.max(1, mid), n
end

local function bandKey(o) return tostring(o.quality) .. ":" .. tostring(o.classID) .. ":" .. tostring(o.band) end

--- The plan for the next camp.
--- `x` = { offers = { { quality, classID, band, buyout, profit } } (one per piece on offer), free = free bag slots
--- now, mail = pieces bought still in the mail (each takes a slot), held = pieces bought in the bags, not disenchanted
--- (in the camp already), gold = copper at hand, salvagers = Arcane Salvagers in the bags, pace = seconds per
--- disenchant, minutes = the camp's length (Camp.MINUTES) }.
--- @return table { bands = { { quality, classID, band, offered, offeredGold, offeredProfit, avg, take, gold, profit } },
---   ordered by `avg` (Avg profit per bag slot of the pieces on offer), the best first;
---   total = the same summed (avg over all pieces on offer); slots = free slots for gear to buy (after the mail);
---   capacity = pieces a camp can disenchant; time = pieces of it left for gear to buy; room = the least of the two;
---   pieces = what the camp disenchants (held + mail + take); goldLeft;
---   limit = "salvagers" | "slots" | "time" | "gold" | "listings" (what stops it), short = pieces left out for gold }
function Camp.Plan(x)
    local minutes, pace = x.minutes or Camp.MINUTES, math.max(1, x.pace or Camp.PACE_FIRST)
    local held, mail = math.max(0, x.held or 0), math.max(0, x.mail or 0)
    local capacity = math.floor(minutes * 60 / pace)
    local slots = math.max(0, (x.free or 0) - mail)
    local time = math.max(0, capacity - held - mail)
    local room = math.min(slots, time)
    local out = { bands = {}, slots = slots, capacity = capacity, time = time, room = room, short = 0,
        total = { offered = 0, offeredGold = 0, offeredProfit = 0, take = 0, gold = 0, profit = 0 } }
    -- Each piece on offer, the best Avg profit first (a tie: the cheaper first); a piece that makes no profit is on
    -- offer but never taken.
    local pieces, byKey = {}, {}
    for i, o in ipairs(x.offers or {}) do
        local k = bandKey(o)
        local b = byKey[k]
        if not b then
            b = { quality = o.quality, classID = o.classID, band = o.band, offered = 0, offeredGold = 0,
                offeredProfit = 0, take = 0, gold = 0, profit = 0 }
            byKey[k] = b
            out.bands[#out.bands + 1] = b
        end
        b.offered, b.offeredGold, b.offeredProfit = b.offered + 1, b.offeredGold + o.buyout, b.offeredProfit + o.profit
        pieces[#pieces + 1] = { o = o, b = b, i = i }
    end
    table.sort(pieces, function(a, b)
        if a.o.profit ~= b.o.profit then return a.o.profit > b.o.profit end
        if a.o.buyout ~= b.o.buyout then return a.o.buyout < b.o.buyout end
        return a.i < b.i
    end)
    local gold, taken = math.max(0, x.gold or 0), 0
    for _, p in ipairs(pieces) do
        if taken >= room then break end
        if p.o.profit > 0 then
            if p.o.buyout <= gold then
                gold, taken = gold - p.o.buyout, taken + 1
                p.b.take, p.b.gold, p.b.profit = p.b.take + 1, p.b.gold + p.o.buyout, p.b.profit + p.o.profit
            else
                out.short = out.short + 1
            end
        end
    end
    local t = out.total
    for _, b in ipairs(out.bands) do
        b.avg = b.offeredProfit / b.offered
        for _, f in ipairs({ "offered", "offeredGold", "offeredProfit", "take", "gold", "profit" }) do t[f] = t[f] + b[f] end
    end
    t.avg = t.offered > 0 and t.offeredProfit / t.offered or nil
    table.sort(out.bands, function(a, b)
        if a.avg ~= b.avg then return a.avg > b.avg end
        if a.quality ~= b.quality then return a.quality < b.quality end
        if a.classID ~= b.classID then return a.classID > b.classID end
        return a.band < b.band
    end)
    out.goldLeft, out.pieces = gold, held + mail + taken
    if (x.salvagers or 0) <= 0 then
        out.limit = "salvagers"
    elseif taken >= room then
        out.limit = slots <= time and "slots" or "time"
    elseif out.short > 0 then
        out.limit = "gold"
    else
        out.limit = "listings"
    end
    return out
end
