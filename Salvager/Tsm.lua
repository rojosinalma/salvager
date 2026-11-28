-- Salvager: TradeSkillMaster's prices as a second source (SDD 134). Values only through TSM's public `TSM_API`
-- (GetCustomPriceValue with AuctionDB's price sources); without TSM it gives nothing. The age of TSM's data is taken
-- from the AppHelper's data calls as they pass (Tsm.Hook: the download time only). Pure: the API is passed in.
local _, ns = ...
ns = ns or {}

local Tsm = {}
ns.Tsm = Tsm

Tsm.GUARD = 1.5               -- our price over this × TSM's market value: the lower is used
Tsm.CACHE_SECONDS = 300       -- TSM's values of an item are asked again after this (they change at a TSM data load)
Tsm.EMPTY_SECONDS = 30        -- an item TSM had nothing for (or TSM not ready yet) is asked again after this
-- TSM's AuctionDB price sources (TSM_API price source keys). Facts read from TSM 4.15 on Forever: TSM loads the
-- realm data of the realm it is on (on Forever from the game rules: "PvP-Horde", "Normal-Horde", ...), and of one
-- "alt realm" the player can set in TSM's settings (the DBAlt sources); region values are the region's.
Tsm.SOURCES = {
    min = "DBMinBuyout", recent = "DBRecent", market = "DBMarket",
    altMin = "DBAltMinBuyout", altRecent = "DBAltRecent", altMarket = "DBAltMarket",
    region = "DBRegionMarketAvg",
}
-- Where the values come from (settings.tsmRealm): "auto", or one of these.
Tsm.KINDS = { "realm", "alt", "region" }
local KEYS = {
    realm = { min = "min", recent = "recent", market = "market" },
    alt = { min = "altMin", recent = "altRecent", market = "altMarket" },
    region = { market = "region" },
}

local cache, cached = {}, 0
Tsm.CACHE_MAX = 5000          -- items kept at most (gear too, SDD 140): over it the cache starts again

--- Forgets the values asked so far and the kind chosen (`Tsm.chosen`, set by the glue: ns.TsmKind).
function Tsm.Clear()
    cache, cached = {}, 0
    Tsm.chosen = nil
end

--- TSM's values of an item: { min, recent, market, altMin, altRecent, altMarket, region } in copper, each nil when
--- TSM has none. nil when `api` is not TSM's API (TSM not installed). A source that errors counts as none. Cached for
--- CACHE_SECONDS from `now` (EMPTY_SECONDS when TSM had nothing: it may not have loaded its data yet).
function Tsm.Values(api, itemID, now)
    if type(api) ~= "table" or type(api.GetCustomPriceValue) ~= "function" then return nil end
    now = now or 0
    local c = cache[itemID]
    if c and now >= c.at and now - c.at < (next(c.v) and Tsm.CACHE_SECONDS or Tsm.EMPTY_SECONDS) then return c.v end
    local v = {}
    for key, source in pairs(Tsm.SOURCES) do
        local ok, x = pcall(api.GetCustomPriceValue, source, "i:" .. itemID)
        if ok and type(x) == "number" and x > 0 then v[key] = math.floor(x + 0.5) end
    end
    if not c then
        if cached >= Tsm.CACHE_MAX then cache, cached = {}, 0 end
        cached = cached + 1
    end
    cache[itemID] = { at = now, v = v }
    return v
end

--- The values of one kind ("realm" | "alt" | "region"): { min, recent, market }, each nil when missing.
function Tsm.Of(v, kind)
    local out = {}
    if not v then return out end
    for k, key in pairs(KEYS[kind] or KEYS.realm) do out[k] = v[key] end
    return out
end

--- The value our price is checked against: the kind's market value, else the region's.
--- @return number|nil value, string|nil the kind it came from
function Tsm.Reference(v, kind)
    if not v then return nil end
    kind = kind or "realm"
    local m = Tsm.Of(v, kind).market
    if m then return m, kind end
    if v.region then return v.region, "region" end
    return nil
end

--- The price that fills a gap (our price missing or old): the lowest of the kind's values (minimum buyout, recent,
--- market), so a buy limit never rests on more than the pessimistic one; else the region's market value.
--- @return number|nil value, string|nil the kind it came from
function Tsm.Fill(v, kind)
    if not v then return nil end
    kind = kind or "realm"
    local p
    local of = Tsm.Of(v, kind)
    for _, key in ipairs({ "min", "recent", "market" }) do
        if of[key] and (not p or of[key] < p) then p = of[key] end
    end
    if p then return p, kind end
    if v.region then return v.region, "region" end
    return nil
end

--- Our price checked against TSM's: over GUARD × the reference, the reference is used.
--- @return number price, boolean guarded, number|nil reference, string|nil its kind
function Tsm.Guard(p, v, kind)
    local ref, k = Tsm.Reference(v, kind)
    if p and ref and p > Tsm.GUARD * ref then return ref, true, ref, k end
    return p, false, ref, k
end

--- How far TSM's market values of a kind lie from our prices: the median of |ln(tsm / ours)| over `sample`
--- ({ { ours = copper, v = Tsm.Values }, ... }), and how many pairs it rests on. nil when no pair.
function Tsm.Gap(sample, kind)
    local gaps = {}
    for _, s in ipairs(sample) do
        local m = Tsm.Of(s.v, kind).market
        if m and s.ours and s.ours > 0 then gaps[#gaps + 1] = math.abs(math.log(m / s.ours)) end
    end
    if #gaps == 0 then return nil, 0 end
    table.sort(gaps)
    local mid = math.floor((#gaps + 1) / 2)
    return (#gaps % 2 == 1) and gaps[mid] or (gaps[mid] + gaps[mid + 1]) / 2, #gaps
end

--- The kind of TSM's values in use for the setting `want` ("auto" | "realm" | "alt" | "region"). "auto": TSM's realm
--- (the player's) when TSM has realm values; else of the alt realm and the region the one whose market values lie
--- closest to our last scans (Tsm.Gap). A kind set by hand is used as it is.
--- @return string|nil kind, string why
function Tsm.Choose(want, sample)
    if want == "realm" or want == "alt" or want == "region" then return want, "set in the options" end
    local function has(kind)
        for _, s in ipairs(sample) do
            if Tsm.Of(s.v, kind).market or Tsm.Of(s.v, kind).min then return true end
        end
        return false
    end
    if has("realm") then return "realm", "TSM's data of your realm" end
    local best, bestGap
    for _, kind in ipairs({ "alt", "region" }) do
        local gap = Tsm.Gap(sample, kind)
        if gap and (not bestGap or gap < bestGap) then best, bestGap = kind, gap end
    end
    if best then
        return best, string.format("no data of your realm; it matches your last scans best (median gap %d%%)",
            math.floor((math.exp(bestGap) - 1) * 100 + 0.5))
    end
    return nil, "TSM has no values of these materials"
end

------------------------------------------------------------------ the age of TSM's data

-- The download time of each data set TSM's AppHelper handed over: loaded["<tag>|<realm or region>"] = time.
Tsm.loaded = {}
-- The data sets each kind's values come from.
local AGE_TAGS = {
    realm = "AUCTIONDB_NON_COMMODITY_DATA", alt = "AUCTIONDB_NON_COMMODITY_DATA", region = "AUCTIONDB_REGION_STAT",
}

--- Notes one AppHelper data call (tag, realm or region, the data text "return {downloadTime=N,...}").
function Tsm.Note(tag, where, data)
    if type(tag) ~= "string" or type(where) ~= "string" or type(data) ~= "string" then return end
    local t = tonumber(data:sub(1, 64):match("^return {downloadTime=(%d+)"))
    if t then Tsm.loaded[tag .. "|" .. where] = t end
end

--- Wraps TSM's global data call in `G` (TSM loads before this addon, its AppHelper after: the TOC's OptionalDeps)
--- so each data set's download time is noted on its way; TSM gets every call as before. Once.
--- @return boolean hooked
function Tsm.Hook(G)
    local orig = rawget(G, "TSM_APPHELPER_LOAD_DATA")
    if type(orig) ~= "function" or Tsm.hooked then return false end
    Tsm.hooked = true
    rawset(G, "TSM_APPHELPER_LOAD_DATA", function(tag, where, data, ...)
        pcall(Tsm.Note, tag, where, data)
        return orig(tag, where, data, ...)
    end)
    return true
end

--- Seconds since TSM's data of a kind was downloaded (the newest set of that kind), or nil when not known.
function Tsm.Age(kind, now)
    local tag, newest = AGE_TAGS[kind or "realm"], nil
    if not tag then return nil end
    for key, t in pairs(Tsm.loaded) do
        if key:sub(1, #tag + 1) == tag .. "|" and (not newest or t > newest) then newest = t end
    end
    return newest and math.max(0, (now or 0) - newest) or nil
end

return Tsm
