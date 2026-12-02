-- Salvager: price history. One point per material and time slot, kept in SalvagerDB.history.
-- Pure functions on a state table, no game API.
--   state = { [matID] = { { t, p, lo, n }, ... } }    oldest first
--   t = time of the scan, p = price each (average of the cheapest units; nil when none was listed),
--   lo = the lowest listing, n = units listed by others
local _, ns = ...
ns = ns or {}

local History = {}
ns.History = History

History.SLOT = 60          -- seconds: scans closer together than this share one point (the last one stays)
History.MAX_POINTS = 1000 -- per material; past this, the older half keeps every second point

--- Adds a scan result.
function History.Add(state, matID, t, p, lo, n)
    local list = state[matID] or {}
    state[matID] = list
    local point = { t = t, p = p, lo = lo, n = n }
    local last = list[#list]
    if last and t - last.t < History.SLOT then
        list[#list] = point
        point.t = last.t   -- the slot keeps its start, so a run of quick scans does not slide forward for ever
        if t - last.t >= History.SLOT / 2 then point.t = t end
    else
        list[#list + 1] = point
    end
    if #list > History.MAX_POINTS then
        -- Old points get thinner, so a long time still fits: every second one of the older half goes.
        local half, kept = math.floor(#list / 2), {}
        for i = 1, #list do
            if i > half or i % 2 == 1 then kept[#kept + 1] = list[i] end
        end
        state[matID] = kept
    end
end

--- Puts older observations into the history: { { id, t, p, lo, n }, ... } in any order. They are merged
--- with the points already there, in time order.
--- @return number  points given
function History.Merge(state, points)
    local byMat = {}
    for _, pt in ipairs(points) do
        if pt.id and pt.t and pt.p then
            local list = byMat[pt.id]
            if not list then
                list = {}
                for _, old in ipairs(state[pt.id] or {}) do list[#list + 1] = old end
                byMat[pt.id] = list
            end
            list[#list + 1] = { t = pt.t, p = pt.p, lo = pt.lo, n = pt.n }
        end
    end
    for id, list in pairs(byMat) do
        table.sort(list, function(a, b) return a.t < b.t end)
        state[id] = {}
        for _, pt in ipairs(list) do History.Add(state, id, pt.t, pt.p, pt.lo, pt.n) end
    end
    return #points
end

--- The points of a material from `since` on (all when nil), up to `till` (included; nil: now).
function History.Points(state, matID, since, till)
    local out = {}
    for _, pt in ipairs(state[matID] or {}) do
        if (not since or pt.t >= since) and (not till or pt.t <= till) then out[#out + 1] = pt end
    end
    return out
end

--- The price of a material at a moment: the last one seen at or before it. nil when none yet.
function History.At(state, matID, t)
    local p
    for _, pt in ipairs(state[matID] or {}) do
        if pt.t > t then break end
        if pt.p then p = pt.p end
    end
    return p
end

--- Every moment at which one of these materials has a point, from `since` on (up to `till`), oldest first.
function History.Times(state, ids, since, till)
    local seen, out = {}, {}
    for _, id in ipairs(ids) do
        for _, pt in ipairs(state[id] or {}) do
            if (not since or pt.t >= since) and (not till or pt.t <= till) and not seen[pt.t] then
                seen[pt.t] = true
                out[#out + 1] = pt.t
            end
        end
    end
    table.sort(out)
    return out
end

History.SCAN_GAP = 300   -- seconds: points of materials closer together than this are one material scan

--- The material scans between `since` and `till` (SDD 154): the moments with a point of these materials, those less
--- than SCAN_GAP apart joined into one scan. Oldest first: { { from, to, n = materials with a point }, ... }.
function History.Scans(state, ids, since, till)
    local pts = {}
    for _, id in ipairs(ids) do
        for _, pt in ipairs(state[id] or {}) do
            if (not since or pt.t >= since) and (not till or pt.t <= till) then pts[#pts + 1] = { pt.t, id } end
        end
    end
    table.sort(pts, function(a, b) return a[1] < b[1] end)
    local out, cur = {}, nil
    for _, p in ipairs(pts) do
        if not cur or p[1] - cur.to >= History.SCAN_GAP then
            cur = { from = p[1], to = p[1], n = 0, seen = {} }
            out[#out + 1] = cur
        end
        cur.to = p[1]
        if not cur.seen[p[2]] then cur.seen[p[2]], cur.n = true, cur.n + 1 end
    end
    for _, s in ipairs(out) do s.seen = nil end
    return out
end

History.CEILING_WINDOW = 24 * 3600   -- seconds of history the ceiling looks at
History.CEILING_POINTS = 3           -- points it needs
History.CEILING_RISE = 1.25          -- how far over the median a price may go
History.THIN_UNITS = 20              -- fewer units listed than this: the price is no more than the median

--- The highest price each a material may be valued at now, from its own history: a thin market (one silly
--- listing) cannot raise the value of a whole band. nil when the history is too short to say.
--- @param units number|nil  units the price now rests on
--- @param thinUnits number|nil  fewer units than this = a thin market (the price setting's units; THIN_UNITS)
function History.Ceiling(state, matID, now, units, thinUnits)
    local ps = {}
    for _, pt in ipairs(state[matID] or {}) do
        if pt.p and pt.t >= now - History.CEILING_WINDOW then ps[#ps + 1] = pt.p end
    end
    if #ps < History.CEILING_POINTS then return nil end
    table.sort(ps)
    local mid = math.floor((#ps + 1) / 2)
    local median = (#ps % 2 == 1) and ps[mid] or (ps[mid] + ps[mid + 1]) / 2
    if units and units < (thinUnits or History.THIN_UNITS) then return math.floor(median + 0.5) end
    return math.floor(median * History.CEILING_RISE + 0.5)
end

-- Charts > Time of day: an hour with fewer prices than this is never its lowest or highest hour (SDD NEXT: one
-- price at 06:00 was "Lowest avg at"); 3 is the fewest that can show a time, not one scan.
History.HOUR_MIN_POINTS = 3

--- The average price per hour of the day (0 to 23) of a list of points.
--- @return table { { hour, average, prices }, ... } for the hours that have a price, in order
function History.ByHour(points, hourOf)
    local sum, n = {}, {}
    for _, pt in ipairs(points) do
        if pt.p then
            local h = hourOf(pt.t)
            sum[h], n[h] = (sum[h] or 0) + pt.p, (n[h] or 0) + 1
        end
    end
    local out = {}
    for h = 0, 23 do
        if n[h] then out[#out + 1] = { h, math.floor(sum[h] / n[h] + 0.5), n[h] } end
    end
    return out
end

--- First and last price of a list of points, and the change between them as a share. nil when unknown.
function History.Change(points)
    local first, last
    for _, pt in ipairs(points) do
        if pt.p then
            first = first or pt.p
            last = pt.p
        end
    end
    if not first or first == 0 then return nil end
    return (last - first) / first, first, last
end

-- "Highest at" / "Lowest at" (SDD 128): the 3 hours of the day when a price is highest or lowest, from the last 14
-- days. Each point counts as its price against its own day's average price (so a price that rose over the 14 days does
-- not make the later hours look high); a window is 3 hours from a whole hour on, past midnight too (22:00-01:00).
History.BEST_DAYS = 14         -- days of history looked at
History.BEST_WINDOW = 3        -- hours in the window
History.BEST_MIN_DAYS = 3      -- fewer days with points: "few data"
History.BEST_MIN_HOURS = 12    -- fewer hours of the day with points: "few data"
-- A window counts only with this many points from this many days of its own (SDD NEXT): 3
-- prices from 2 days, the floor before, let one odd scan make a window 47% higher. 8 prices on 3 days is about 3 days
-- with one scan or more in that window: no single scan or day makes it, and a window scanned daily passes in 3 days.
History.BEST_MIN_POINTS = 8
History.BEST_MIN_WINDOW_DAYS = 3
History.BEST_CLEAR = 0.03      -- the window must be this far over (or under) the day's average: else "no clear time"

--- The best time of day to sell (`mode` "high": when the price is highest) or to buy ("low": lowest).
--- `hourOf(t)` = the hour (0-23) of a moment on the clock the player picked (the Times option, SDD 110); `dayOf(t)` =
--- its day (any number per day, the same clock; default: the UTC day).
--- @return table { status = "ok" | "few" | "none", from = first hour, to = the hour it ends (from + 3, past midnight
---   wrapped), diff = the window's average against the day's average as a share (+0.08 = 8 % higher), points, days
---   (all the 14 days' prices), winPoints, winDays (the window's own) }
---   "few" = not enough history to say (`thin` = true: the history is enough, but no window has BEST_MIN_POINTS
---   prices on BEST_MIN_WINDOW_DAYS days); "none" = no window stands out ("no clear time"). A window under that
---   floor is never the highest or the lowest.
function History.BestTime(state, matID, now, hourOf, mode, dayOf)
    dayOf = dayOf or function(t) return math.floor(t / 86400) end
    local since = now - History.BEST_DAYS * 86400
    local pts, byDay = {}, {}
    for _, pt in ipairs(state[matID] or {}) do
        if pt.p and pt.p > 0 and pt.t >= since and pt.t <= now then
            local d = dayOf(pt.t)
            local x = byDay[d] or { sum = 0, n = 0 }
            byDay[d] = x
            x.sum, x.n = x.sum + pt.p, x.n + 1
            pts[#pts + 1] = { h = hourOf(pt.t) % 24, d = d, p = pt.p }
        end
    end
    local days = 0
    for _ in pairs(byDay) do days = days + 1 end
    local hours = {}   -- [hour] = { sum of shares, n, days = { [day] = true } }
    local nHours = 0
    for _, x in ipairs(pts) do
        local dayAvg = byDay[x.d].sum / byDay[x.d].n
        local h = hours[x.h]
        if not h then
            h = { sum = 0, n = 0, days = {} }
            hours[x.h] = h
            nHours = nHours + 1
        end
        h.sum, h.n, h.days[x.d] = h.sum + x.p / dayAvg, h.n + 1, true
    end
    local out = { status = "few", points = #pts, days = days }
    if days < History.BEST_MIN_DAYS or nHours < History.BEST_MIN_HOURS then return out end
    local best
    for from = 0, 23 do
        local sum, n, ds, nd = 0, 0, {}, 0
        for k = 0, History.BEST_WINDOW - 1 do
            local h = hours[(from + k) % 24]
            if h then
                sum, n = sum + h.sum, n + h.n
                for d in pairs(h.days) do
                    if not ds[d] then ds[d], nd = true, nd + 1 end
                end
            end
        end
        if n >= History.BEST_MIN_POINTS and nd >= History.BEST_MIN_WINDOW_DAYS then
            local share = sum / n - 1
            if not best or (mode == "low" and share < best.diff) or (mode ~= "low" and share > best.diff) then
                best = { from = from, diff = share, n = n, nd = nd }
            end
        end
    end
    if not best then
        out.thin = true
        return out
    end
    out.from, out.to, out.diff = best.from, (best.from + History.BEST_WINDOW) % 24, best.diff
    out.winPoints, out.winDays = best.n, best.nd
    local clear = mode == "low" and best.diff <= -History.BEST_CLEAR or mode ~= "low" and best.diff >= History.BEST_CLEAR
    out.status = clear and "ok" or "none"
    return out
end

--- A window of History.BestTime as text: "18:00-21:00", or "6 PM-9 PM" on a 12-hour clock (Util.FormatHour; the
--- hours are on the clock hourOf used). nil when it has none.
function History.WindowText(r)
    if not r or not r.from then return nil end
    local hour = ns.Util.FormatHour   -- (Util loads first, in the client and the tests)
    return hour(r.from) .. "-" .. hour(r.to)
end

return History
