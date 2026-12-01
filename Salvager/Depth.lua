-- Salvager: market depth per material (pure: no game API; SDD 139b). From the last scan's price lines (LastScan, SDD
-- 132: the cheapest lines of one search, each { p = unit price, q = other sellers' units, mine = yours }): how many
-- units the other sellers list at most 5 % and 10 % over the cheapest of their listings. A buyer of that many pays at
-- most that much over the cheapest each; a post of yours at that price waits behind that many units. A count that rests
-- on a scan older than a day, or on few price lines, is grey with "*"; a scan cut to its cheapest lines while every kept
-- line is still within the step counts at least that many ("340+"); no scan: "-".
local _, ns = ...

local Depth = {}
ns.Depth = Depth

Depth.STEPS = { 5, 10 }   -- percent over the cheapest listing: the two columns
Depth.OLD = 24 * 3600     -- a scan older than this is grey with "*"
Depth.FEW_LINES = 3       -- fewer price lines of other sellers than this: grey with "*"

local GREY, WHITE, GOLD = "|cff808080", "|cffffffff", "|cffffd100"

--- The depth of one scan (`scan` = { t, lines, partial } of LastScan, or nil) at `now`. @return table|nil { cheapest,
--- lines (others' price lines), age, old, few, units = { [5] = n, [10] = n }, more = { [5] = true: at least } }
function Depth.Of(scan, now)
    if type(scan) ~= "table" or type(scan.lines) ~= "table" then return nil end
    local cheapest, n, dearest = nil, 0, nil
    for _, l in ipairs(scan.lines) do
        if (l.q or 0) > 0 and l.p then
            n = n + 1
            if not cheapest or l.p < cheapest then cheapest = l.p end
        end
        if l.p and (not dearest or l.p > dearest) then dearest = l.p end
    end
    local age = scan.t and now and math.max(0, now - scan.t) or nil
    local d = { cheapest = cheapest, lines = n, age = age, old = age == nil or age > Depth.OLD,
        few = n < Depth.FEW_LINES, units = {}, more = {} }
    for _, step in ipairs(Depth.STEPS) do
        local units = 0
        if cheapest then
            -- (Whole copper: a line counts when its price is at most cheapest x (100 + step) / 100.)
            local limit = cheapest * (100 + step)
            for _, l in ipairs(scan.lines) do
                if (l.q or 0) > 0 and l.p and l.p * 100 <= limit then units = units + l.q end
            end
            -- The scan kept only its cheapest lines and the dearest kept is still within the step: more may follow.
            d.more[step] = scan.partial and dearest ~= nil and dearest * 100 <= limit or nil
        end
        d.units[step] = units
    end
    return d
end

--- A cell of the step's column: its text (each part with its own colour code) and the value it sorts by (false = none,
--- last both ways).
function Depth.Cell(d, step)
    if not d then return GREY .. "-|r", false end
    local n = d.units[step] or 0
    local text = tostring(n) .. (d.more[step] and "+" or "")
    if d.old or d.few then return GREY .. text .. "*|r", n end
    return WHITE .. text .. "|r", n
end

--- The line of a row's hover: what the counts are and which scan they rest on (`ago`: the scan's age in words,
--- "3 min ago"; `money`: a price in words).
function Depth.Note(d, ago, money)
    if not d then return "Total units within 5% / 10%: no scan of it yet (Scan materials, or its Breakdown's Scan)." end
    if not d.cheapest then
        return string.format("Total units within 5%% / 10%%: nobody else listed it at the last scan, %s.", ago)
    end
    local function n(step) return tostring(d.units[step]) .. (d.more[step] and " or more" or "") end
    local why = {}
    if d.old then why[#why + 1] = "the scan is older than a day" end
    if d.few then why[#why + 1] = string.format("only %d price %s", d.lines, d.lines == 1 and "line" or "lines") end
    return string.format("Total units within 5%% / 10%%: %s / %s units, the sum of the listings of others at most "
        .. "5%% / 10%% over the cheapest (%s), at the last scan, %s (%d price %s).%s", n(5), n(10), money(d.cheapest),
        ago, d.lines, d.lines == 1 and "line" or "lines", #why > 0 and (" * " .. table.concat(why, ", ") .. ".") or "")
end

--- The line under the Breakdown window's last-scan table (its heading says the scan's age; `money`: a price in words):
--- "Total units within 5% 920   Total within 10% 1288   of the cheapest 4s 37c", grey with "* over a day old" or "* 2 price lines".
function Depth.Line(d, money)
    local head = GOLD .. "Total units within 5%|r "
    if not d then return head .. GREY .. "-   no scan yet|r" end
    if not d.cheapest then return head .. GREY .. "0   nobody else listed it|r" end
    local grey = d.old or d.few
    local function n(step)
        return (grey and GREY or WHITE) .. tostring(d.units[step]) .. (d.more[step] and "+" or "") .. (grey and "*" or "")
            .. "|r"
    end
    local why = d.old and "over a day old" or (d.few and string.format("%d price %s", d.lines,
        d.lines == 1 and "line" or "lines"))
    return string.format("%s%s   %sTotal within 10%%|r %s   %sof the cheapest %s%s|r", head, n(5), GOLD, n(10), GREY,
        money(d.cheapest), why and ("   * " .. why) or "")
end
