-- Salvager: TradeSkillMaster's prices as a second source (SDD 131). Read only through TSM's public `TSM_API`
-- (GetCustomPriceValue with AuctionDB's price sources); without TSM it gives nothing. Pure: the API is passed in.
local _, ns = ...
ns = ns or {}

local Tsm = {}
ns.Tsm = Tsm

Tsm.GUARD = 1.5               -- our price over this × TSM's market value: the lower is used
Tsm.CACHE_SECONDS = 300       -- TSM's values of an item are asked again after this (they change at a TSM data load)
-- TSM's AuctionDB price sources (TSM_API price source keys): realm minimum buyout, realm recent value (the last
-- snapshot), realm market value (14 days), region market value average.
Tsm.SOURCES = { min = "DBMinBuyout", recent = "DBRecent", market = "DBMarket", region = "DBRegionMarketAvg" }

local cache = {}

--- Forgets the values asked so far.
function Tsm.Clear() cache = {} end

--- TSM's values of an item: { min, recent, market, region } in copper, each nil when TSM has none. nil when `api` is
--- not TSM's API (TSM not installed). A source that errors counts as none. Cached for CACHE_SECONDS from `now`.
function Tsm.Values(api, itemID, now)
    if type(api) ~= "table" or type(api.GetCustomPriceValue) ~= "function" then return nil end
    now = now or 0
    local c = cache[itemID]
    if c and now - c.at < Tsm.CACHE_SECONDS and now >= c.at then return c.v end
    local v = {}
    for key, source in pairs(Tsm.SOURCES) do
        local ok, x = pcall(api.GetCustomPriceValue, source, "i:" .. itemID)
        if ok and type(x) == "number" and x > 0 then v[key] = math.floor(x + 0.5) end
    end
    cache[itemID] = { at = now, v = v }
    return v
end

--- The value our price is checked against: TSM's realm market value, else its region market value.
--- @return number|nil value, string|nil "realm" | "region"
function Tsm.Reference(v)
    if not v then return nil end
    if v.market then return v.market, "realm" end
    if v.region then return v.region, "region" end
    return nil
end

--- The price that fills a gap (our price missing or old): the lowest of TSM's realm values (minimum buyout, recent,
--- market), so a buy limit never rests on more than the pessimistic one; else the region market value.
function Tsm.Fill(v)
    if not v then return nil end
    local p
    for _, key in ipairs({ "min", "recent", "market" }) do
        if v[key] and (not p or v[key] < p) then p = v[key] end
    end
    return p or v.region
end

--- Our price checked against TSM's: over GUARD × the reference, the reference is used.
--- @return number price, boolean guarded, number|nil reference, string|nil "realm" | "region"
function Tsm.Guard(p, v)
    local ref, kind = Tsm.Reference(v)
    if p and ref and p > Tsm.GUARD * ref then return ref, true, ref, kind end
    return p, false, ref, kind
end

return Tsm
