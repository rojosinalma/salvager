-- Salvager: TSM's gear prices as a hint for the Live scan's order of work (SDD 140). Gear whose TSM market value is far
-- over its buy limit is searched after the rest, and a target whose last look showed only such gear is looked at
-- later; never out: a gear cut by the item checks comes first in the next round, and a target waits at most
-- COLD_DELAY rounds longer than its plain round-robin turn. Without TSM (no values) the order is the caller's.
-- Pure: TSM's API is passed in (read through Tsm.lua); the state is the caller's (TsmGear.New).
local _, ns = ...
ns = ns or {}

local Tsm = ns.Tsm
local TsmGear = {}
ns.TsmGear = TsmGear

TsmGear.FAR = 3              -- TSM's market value over this × the buy limit: "far over" (searched later)
TsmGear.COLD_DELAY = 2       -- rounds a target of only far-over gear waits longer than its round-robin turn, at most
TsmGear.MAX_AGE = 48 * 3600  -- TSM data older than this (when its age is known) gives no hint

--- A new state for one session: { deferred = { [keyString] = rounds cut }, looked = { [target id] = round },
--- cold = { [target id] = true } }.
function TsmGear.New() return { deferred = {}, looked = {}, cold = {} } end

--- Forgets the hints (the Gear list was emptied, the settings changed): every gear and target as without TSM.
function TsmGear.Forget(state)
    state.deferred, state.cold = {}, {}
end

--- A target's id: its name (unique per target in Live's targets), else its key.
local function idOf(t) return t.name or t.key end

--- The function that gives TSM's market value of a gear (`c.key.itemID`) of the kind in use, or nil when there is no
--- hint to give: no TSM API, `kind` nil, or TSM's data of that kind older than MAX_AGE.
--- @param api table|nil TSM_API (nil or false when TSM is off)
--- @param kind string|nil "realm" | "alt" | "region" (ns.TsmKind)
--- @return function|nil valueOf(c) -> copper|nil
function TsmGear.ValueOf(api, kind, now)
    if type(api) ~= "table" or type(api.GetCustomPriceValue) ~= "function" then return nil end
    local age = Tsm.Age(kind, now)
    if age and age > TsmGear.MAX_AGE then return nil end
    return function(c)
        local id = c.key and c.key.itemID or c.itemID
        if not id then return nil end
        return (Tsm.Reference(Tsm.Values(api, id, now), kind))
    end
end

--- Is a candidate's TSM market value far over its buy limit?
function TsmGear.Far(c, valueOf)
    if not valueOf or not c.limit or c.limit <= 0 then return false end
    local v = valueOf(c)
    return v ~= nil and v > TsmGear.FAR * c.limit
end

--- The searches of a round, in order and at most `max`: the first `keep` stay where they are (the keys a settings
--- change made worth a search); then the gear cut in an earlier round (`state.deferred`); then the rest that is not far
--- over its limit at TSM; then the far-over gear; each group in the order given. Far-over gear the cut leaves out is
--- deferred (first next round). Without `valueOf` the list is only cut (the order as given).
--- @return table list, number far (put last), number deferred (cut, first next round)
function TsmGear.Searches(state, list, max, valueOf, keep)
    keep = keep or 0
    local out, early, normal, late = {}, {}, {}, {}
    for i, c in ipairs(list) do
        if i <= keep then out[#out + 1] = c
        elseif state.deferred[c.keyString] then early[#early + 1] = c
        elseif TsmGear.Far(c, valueOf) then late[#late + 1] = c
        else normal[#normal + 1] = c end
    end
    for _, g in ipairs({ early, normal, late }) do
        for _, c in ipairs(g) do out[#out + 1] = c end
    end
    local cut = 0
    for i = #out, max + 1, -1 do
        local c = table.remove(out, i)
        if TsmGear.Far(c, valueOf) or state.deferred[c.keyString] then
            state.deferred[c.keyString] = (state.deferred[c.keyString] or 0) + 1
            cut = cut + 1
        end
    end
    for _, c in ipairs(out) do state.deferred[c.keyString] = nil end
    return out, #late, cut
end

--- After a target's look: notes the round, and whether the look showed gear under its limit that is all far over it
--- at TSM (a "cold" target, looked at later). `candidates` = that look's gear under its limit.
function TsmGear.Looked(state, target, round, candidates, valueOf)
    local id = idOf(target)
    state.looked[id] = round
    local any, all = false, true
    for _, c in ipairs(candidates or {}) do
        any = true
        if not TsmGear.Far(c, valueOf) then all = false break end
    end
    state.cold[id] = (valueOf and any and all) or nil
end

--- The `n` targets to look at in round `round`, or nil when no target is cold (then the caller's round-robin, as
--- without TSM). The ones looked at longest ago first, a cold target counting COLD_DELAY rounds younger; ties in the
--- order given. A target never looked at counts as looked at before round 0.
function TsmGear.Slice(state, targets, n, round)
    local anyCold = false
    for _, t in ipairs(targets) do
        if state.cold[idOf(t)] then anyCold = true break end
    end
    if not anyCold then return nil end
    local rows = {}
    for i, t in ipairs(targets) do
        local id = idOf(t)
        local wait = round - (state.looked[id] or -#targets)
        if state.cold[id] then wait = wait - TsmGear.COLD_DELAY end
        rows[#rows + 1] = { t = t, wait = wait, i = i }
    end
    table.sort(rows, function(a, b)
        if a.wait ~= b.wait then return a.wait > b.wait end
        return a.i < b.i
    end)
    local out = {}
    for i = 1, math.min(n, #rows) do out[i] = rows[i].t end
    return out
end

return TsmGear
