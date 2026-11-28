-- Salvager: the last search result of each material (and of the Arcane Salvager tab's items), kept (SDD 132).
-- Every commodity search that comes in (the material scan, a Post or Stand search, an undercut check, the Breakdown
-- window's Scan, a Buy tab's search) leaves its price lines here: the cheapest LastScan.MAX lines, each { p = unit
-- price, q = units, mine = your units in it, who = the sellers' names the client gave }, and the time. An item search
-- of the Blueprint (single auctions) leaves its auctions the same way, one line each. In SalvagerDB.lastScan (not in a
-- backup's ledger: it is market data, the next search replaces it). The Breakdown window's table and the Auction
-- window's Buy tab read it.
local _, ns = ...

local AH = C_AuctionHouse
local Data = ns.Data

local LastScan = {}
ns.LastScan = LastScan

LastScan.MAX = 30      -- price lines kept per item (the cheapest)
LastScan.NAMES = 3     -- seller names kept per line (the line's count of sellers says how many more)

local function store()
    ns.db.lastScan = ns.db.lastScan or {}
    return ns.db.lastScan
end

local function tracked(itemID)
    if Data.MATERIAL_BY_ID[itemID] then return true end
    local x = Data.SALVAGER_ITEM_BY_ID[itemID]
    return x ~= nil and x.auction ~= false
end

--- The sellers' names of a result as the client gives them (`owners`), "player" (you) left out, at most NAMES.
local function names(owners)
    local out = {}
    if type(owners) ~= "table" then return out end
    for _, o in ipairs(owners) do
        if type(o) == "string" and o ~= "player" and #out < LastScan.NAMES then out[#out + 1] = o end
    end
    return out
end

--- Keeps the cheapest `max` lines, cheapest first. @return table lines, boolean some were left out
function LastScan.Bound(lines, max)
    max = max or LastScan.MAX
    table.sort(lines, function(a, b) return a.p < b.p end)
    local cut = #lines > max
    for i = #lines, max + 1, -1 do lines[i] = nil end
    return lines, cut
end

--- Reads the client's commodity search results of `itemID` into lines (Bound).
function LastScan.ReadCommodity(itemID)
    local lines = {}
    for i = 1, (AH.GetNumCommoditySearchResults(itemID) or 0) do
        local r = AH.GetCommoditySearchResultInfo(itemID, i)
        if r and r.unitPrice and r.unitPrice > 0 and (r.quantity or 0) > 0 then
            local mine = math.min(r.numOwnerItems or 0, r.quantity)
            lines[#lines + 1] = { p = r.unitPrice, q = r.quantity - mine, mine = mine, who = names(r.owners),
                n = r.totalNumberOfOwners }
        end
    end
    local partial = false
    if AH.HasFullCommoditySearchResults then
        local ok, full = pcall(AH.HasFullCommoditySearchResults, itemID)
        partial = ok and full == false
    end
    local _, cut = LastScan.Bound(lines)
    return lines, partial or cut
end

--- Reads the client's item search results of a non-commodity (the Blueprint): one line per auction, its buyout each.
function LastScan.ReadItem(itemID)
    local lines = {}
    local key = AH.MakeItemKey(itemID, 0, 0, 0)
    for i = 1, (AH.GetNumItemSearchResults(key) or 0) do
        local r = AH.GetItemSearchResultInfo(key, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 then
            local qty = math.max(1, r.quantity or 1)
            local mine = r.containsOwnerItem and qty or 0
            lines[#lines + 1] = { p = math.floor(r.buyoutAmount / qty + 0.5), q = qty - mine, mine = mine,
                who = names(r.owners), n = r.totalNumberOfOwners }
        end
    end
    local _, cut = LastScan.Bound(lines)
    return lines, cut
end

--- Puts a search's lines in the store (`t` = when it came in). Fires SALVAGER_LASTSCAN(itemID).
function LastScan.Put(itemID, lines, t, partial)
    store()[itemID] = { t = t or time(), lines = lines, partial = partial and true or nil }
    ns.Fire("SALVAGER_LASTSCAN", itemID)
end

--- The last scan of an item: { t, lines, partial } or nil.
function LastScan.Get(itemID)
    local e = ns.db and ns.db.lastScan and ns.db.lastScan[itemID]
    if type(e) ~= "table" or type(e.lines) ~= "table" then return nil end
    return e
end

--- Seconds since the last scan of an item, or nil.
function LastScan.Age(itemID)
    local e = LastScan.Get(itemID)
    return e and e.t and math.max(0, time() - e.t) or nil
end

--- "now", "3 min ago", "2 h ago", "4 days ago".
function LastScan.AgoText(seconds)
    if not seconds then return "never" end
    if seconds < 60 then return "now" end
    if seconds < 3600 then return math.floor(seconds / 60) .. " min ago" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. " h ago" end
    local d = math.floor(seconds / 86400)
    return d .. (d == 1 and " day ago" or " days ago")
end

--- The rows of a price list from the last scan: each line with the units at or under its price (others' units, the
--- ones a buyer can take), cheapest first. @return table { { p, q, mine, who, n, upTo } }
function LastScan.Ladder(itemID)
    local e = LastScan.Get(itemID)
    local out, total = {}, 0
    for _, l in ipairs(e and e.lines or {}) do
        total = total + (l.q or 0)
        out[#out + 1] = { p = l.p, q = l.q or 0, mine = l.mine or 0, who = l.who or {}, n = l.n, upTo = total }
    end
    return out
end

--- What buying the cheapest `qty` units (others' only) costs at the last scan. @return table|nil { qty, total, each,
--- top, short }
function LastScan.Cost(itemID, qty)
    local need, total, got, top = math.max(1, math.floor(qty or 1)), 0, 0, nil
    for _, l in ipairs(LastScan.Ladder(itemID)) do
        local n = math.min(l.q, need - got)
        if n > 0 then total, got, top = total + n * l.p, got + n, l.p end
        if got >= need then break end
    end
    if got == 0 then return nil end
    return { qty = got, total = total, each = math.floor(total / got + 0.5), top = top, short = got < need }
end

------------------------------------------------------------------ the table (Breakdown window, Auction window's Buy tab)

-- Every cell has its own colour code (a reused font string keeps no colour of its text before): white for what is
-- known, grey for what is not (Unknown seller, UI.md Tables 7) and for notes, gold for You.
local GREY, GOLD, WHITE = "|cff808080", "|cffffd100", "|cffffffff"
local function white(t) return WHITE .. t .. "|r" end

--- The columns of a last-scan table: sortable by a click (UI.md Tables 10; a list sorted by its price at first).
--- `opts.yours`: your units at a price in a column of their own, "Yours" (the Buy tab, UI.md Tables 1); else they
--- show as "+N yours" after the Units (the Breakdown window).
function LastScan.Columns(opts)
    -- (The seller first: the row's label, the column that takes the spare width, Tables 2.)
    if opts and opts.yours then
        return {
            { "Seller", 100, help = { "Seller", "Who lists it, as the auction house names them: Unknown seller where "
                .. "it gave no name. You = your own auctions." } },
            { "Price each", 90, "RIGHT", help = { "Price each", "One price line of the last scan: the game shows the "
                .. "auctions of one price as one line." } },
            { "Yours", 50, "RIGHT", help = { "Yours", "Your own units at that price: you cannot buy them." } },
            { "Units", 60, "RIGHT", help = { "Units", "The other sellers' units at that price: the ones you can buy." } },
            { "Units up to here", 100, "RIGHT", help = { "Units up to here", "The other sellers' units at this price "
                .. "or cheaper, at the last scan: what a purchase of that many costs at most this price each." } },
        }
    end
    return {
        { "Seller", 100, help = { "Seller", "Who lists it, as the auction house names them: Unknown seller where it "
            .. "gave no name. You = your own auctions." } },
        { "Price each", 90, "RIGHT", help = { "Price each", "One price line of the last scan: the game shows the "
            .. "auctions of one price as one line." } },
        { "Units", 60, "RIGHT", help = { "Units", "The other sellers' units at that price: the ones you can buy.",
            "\"+N yours\": your own units at that price too (you cannot buy them)." } },
        { "Units up to here", 100, "RIGHT", help = { "Units up to here", "The other sellers' units at this price or "
            .. "cheaper, at the last scan: what a purchase of that many costs at most this price each." } },
    }
end

--- The seller text of a line: the names the client gave (white), "Unknown seller" for the others (grey), "You" for
--- yours (gold); each part with its own colour code.
local UNKNOWN = "Unknown seller"
function LastScan.SellerText(line)
    local list, seen = {}, {}
    for _, name in ipairs(line.who or {}) do
        local n = (name ~= "" and name ~= "...") and name or UNKNOWN
        if not seen[n] then seen[n] = true list[#list + 1] = n end
    end
    local named = #(line.who or {})
    if (line.q or 0) > 0 and (#list == 0 or ((line.n or 0) - ((line.mine or 0) > 0 and 1 or 0) > named
        and not seen[UNKNOWN])) then
        list[#list + 1] = UNKNOWN
    end
    local parts = {}
    for _, n in ipairs(list) do parts[#parts + 1] = (n == UNKNOWN and GREY or WHITE) .. n .. "|r" end
    if (line.mine or 0) > 0 then parts[#parts + 1] = GOLD .. "You|r" end
    return table.concat(parts, WHITE .. ", |r")
end

--- The rows of the table, cheapest first; an empty store says why it is empty and what fills it (UI.md Tables 6).
function LastScan.Rows(itemID, scanHint, opts)
    local yours = opts and opts.yours
    local rows = {}
    local e = LastScan.Get(itemID)
    local name = ns.MaterialName(itemID)
    if not e then
        return { { cells = { GREY .. string.format("No scan of %s yet: %s", name, scanHint
            or ("click Scan " .. name .. " at the auction house.")) .. "|r" }, span = true } }
    end
    for _, l in ipairs(LastScan.Ladder(itemID)) do
        local seller = LastScan.SellerText(l)
        local plainSeller = (seller:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
        if yours then
            rows[#rows + 1] = { upTo = l.upTo,
                cells = { seller, white(ns.Money(l.p)), l.mine > 0 and white(tostring(l.mine)) or "",
                    white(tostring(l.q)), white(tostring(l.upTo)) },
                sort = { plainSeller, l.p, l.mine, l.q, l.upTo },
            }
        else
            rows[#rows + 1] = { upTo = l.upTo,
                cells = { seller, white(ns.Money(l.p)), white(tostring(l.q)) .. (l.mine > 0 and
                    (GREY .. " +" .. l.mine .. " yours|r") or ""), white(tostring(l.upTo)) },
                sort = { plainSeller, l.p, l.q, l.upTo },
            }
        end
    end
    if #rows == 0 then
        rows[1] = { cells = { GREY .. string.format("Nobody listed %s at the last scan.", name) .. "|r" }, span = true }
    end
    return rows
end

--- The heading of the table: "Auction house  last scan 3 min ago" (the age live while it shows).
function LastScan.Heading(itemID)
    local e = LastScan.Get(itemID)
    local age = e and (GREY .. "  last scan " .. LastScan.AgoText(LastScan.Age(itemID))
        .. (e.partial and ", the cheapest lines" or "") .. "|r") or (GREY .. "  never scanned|r")
    return GOLD .. "Auction house|r" .. age
end

-- Every search answered: its lines into the store (one search answer = one scan; more pages replace it again).
local function commodity(itemID)
    if not (itemID and tracked(itemID) and ns.db) then return end
    local lines, partial = LastScan.ReadCommodity(itemID)
    LastScan.Put(itemID, lines, time(), partial)
end
ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", commodity)
ns.On("COMMODITY_SEARCH_RESULTS_ADDED", commodity)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(key)
    local id = type(key) == "table" and key.itemID
    if not (id and Data.SALVAGER_ITEM_BY_ID[id] and tracked(id) and ns.db) then return end
    if ns.Prices.IsCommodity(id) then return end
    local lines, cut = LastScan.ReadItem(id)
    LastScan.Put(id, lines, time(), cut)
end)
