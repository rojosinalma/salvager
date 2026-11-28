-- Salvager: gear bought under a pricing fault (pure: no game API; SDD 135). A disenchant whose Average value when
-- bought was not a forecast of what it is, so the Accuracy view keeps it apart from the forecast's errors:
--   "marked"  the record carries `pricingFault` (a one-time repair may set it);
--   "judged"  its judgment at the purchase (`judged`: quality, gear type, band) is not the gear's own: the scan valued
--             it as other gear (SDD 66: late pages of one quality's browse judged as the next quality's);
--   "valued"  a record from before the judgment was kept: its Average value when bought is nearer to what the same
--             gear type and band of another quality were valued at than to what its own band was valued at (the
--             medians of the records judged right), where the two are clearly apart.
local _, ns = ...

local Fault = {}
ns.Fault = Fault

Fault.APART = 1.5   -- the two medians at least this many times apart, or the test says nothing
Fault.PEERS = 2     -- records judged right needed for a band's median

local function key(q, cls, band) return tostring(q) .. ":" .. tostring(cls) .. ":" .. tostring(band) end

--- Was the gear valued as something it was not (its judgment against its own quality, gear type and band)?
function Fault.Misjudged(r)
    local j = r.judged
    return j ~= nil and (j.q ~= r.quality or j.cls ~= r.classID or j.band ~= r.band)
end

local function median(list)
    table.sort(list)
    local n = #list
    if n % 2 == 1 then return list[(n + 1) / 2] end
    return (list[n / 2] + list[n / 2 + 1]) / 2
end

-- How far apart two values are, as a ratio (1 = the same).
local function apart(a, b) return math.max(a, b) / math.min(a, b) end

--- The disenchants with a known cost that were bought under a pricing fault.
--- @return table  { [record] = { why = "marked" | "judged" | "valued", as = quality valued as (judged, valued),
---                own = its band's median Average value when bought, other = the other quality's (valued) } }
function Fault.Find(disenchants)
    local out, peers = {}, {}
    for _, r in ipairs(disenchants or {}) do
        if r.costKnown then
            if r.pricingFault then
                out[r] = { why = "marked" }
            elseif Fault.Misjudged(r) then
                out[r] = { why = "judged", as = r.judged.q }
            elseif r.judged and (r.evAtBuy or 0) > 0 then
                local k = key(r.quality, r.classID, r.band)
                peers[k] = peers[k] or {}
                peers[k][#peers[k] + 1] = r.evAtBuy
            end
        end
    end
    local med = {}
    for k, list in pairs(peers) do if #list >= Fault.PEERS then med[k] = median(list) end end
    for _, r in ipairs(disenchants or {}) do
        local ev = r.evAtBuy or 0
        local own = med[key(r.quality, r.classID, r.band)]
        if r.costKnown and not out[r] and not r.judged and ev > 0 and own and own > 0 then
            local best
            for q = 2, 4 do
                local other = q ~= r.quality and med[key(q, r.classID, r.band)]
                if other and other > 0 and apart(other, own) >= Fault.APART and apart(ev, other) < apart(ev, own)
                    and (not best or apart(ev, other) < apart(ev, best.other)) then
                    best = { why = "valued", as = q, own = own, other = other }
                end
            end
            out[r] = best
        end
    end
    return out
end

--- How many records the result holds.
function Fault.Count(found)
    local n = 0
    for _ in pairs(found) do n = n + 1 end
    return n
end
