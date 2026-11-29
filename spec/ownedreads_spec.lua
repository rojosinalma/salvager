local wow = require("spec.wow")

-- The reads of your own auctions while posting (SDD 137, the user's session of 2026-11-29 04:37-04:45: "owned 51
-- sent, 45 answered, 6 dropped, 26 sent with the lock shut" for 8 posts, one read per sale event). Played with the
-- client's lock: it shuts 0.7 s at every request, an answer comes 0.2 s after it.
describe("Reads of your auctions while posting (SDD 137)", function()
    local env, ns
    local LOCK, ANSWER = 0.7, 0.2
    local lockUntil, later, shutSends = 0, {}, 0
    local MATS = { 11083, 11137, 11176, 16204, 10940, 11134, 11135, 11174 }

    local function after(s, fn) later[#later + 1] = { at = env.now + s, fn = fn } end
    local function run(seconds)
        for _ = 1, math.floor(seconds * 20 + 0.5) do
            wow.tick(ns, 0.05)
            for i = #later, 1, -1 do
                if later[i].at <= env.now then table.remove(later, i).fn() end
            end
            if not env.ah.ready and env.now >= lockUntil then
                env.ah.ready = true
                wow.fire(ns, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
            end
        end
    end

    setup(function()
        env = wow.install()
        for i, id in ipairs(MATS) do
            env.items[id] = { name = "Material " .. i, quality = 1, ilvl = 1, classID = 7, commodity = true }
            env.bags[id] = 10
        end
        env.bagSize[0] = #MATS
        env.bagSlots = {}
        for i, id in ipairs(MATS) do env.bagSlots[i] = id end
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        local AH = _G.C_AuctionHouse
        -- The lock shuts at every request; what is sent while it is shut is counted.
        for _, name in ipairs({ "SendSearchQuery", "QueryOwnedAuctions", "PostCommodity", "RefreshCommoditySearchResults" }) do
            local fn = AH[name]
            AH[name] = function(...)
                if not env.ah.ready and name == "QueryOwnedAuctions" then shutSends = shutSends + 1 end
                env.ah.ready, lockUntil = false, env.now + LOCK
                return fn(...)
            end
        end
        local query = AH.QueryOwnedAuctions
        AH.QueryOwnedAuctions = function(...)
            query(...)
            after(ANSWER, function() wow.fire(ns, "OWNED_AUCTIONS_UPDATED") end)
        end
        local post = AH.PostCommodity
        local nextID = 5000
        AH.PostCommodity = function(loc, duration, quantity, unitPrice)
            post(loc, duration, quantity, unitPrice)
            nextID = nextID + 1
            local id = nextID
            after(ANSWER, function()
                env.ah.owned[#env.ah.owned + 1] = { auctionID = id, itemKey = { itemID = env.bagSlots[loc.slot] },
                    quantity = quantity, status = 0, timeLeftSeconds = 172800, buyoutAmount = unitPrice }
                wow.fire(ns, "AUCTION_HOUSE_AUCTION_CREATED", id)
                -- Sales come fast while posting: each one an AUCTION_CANCELED of an auction that is gone.
                for k = 1, 4 do
                    after(0.3 * k, function() wow.fire(ns, "AUCTION_CANCELED", 90000 + id * 10 + k) end)
                end
            end)
            return false   -- (no low-price warning)
        end
        AH.GetItemCommodityStatus = function() return 2 end
        _G.Enum = _G.Enum or {}
        _G.Enum.ItemCommodityStatus = _G.Enum.ItemCommodityStatus or { Commodity = 2 }
    end)

    local function owned()
        local n = 0
        for _, s in ipairs(env.ah.sent) do if s.kind == "owned" then n = n + 1 end end
        return n
    end

    it("8 posts in a row: at most 8 + 1 reads, one at a time, none with the lock shut but the gate's own", function()
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        run(3)
        local before = owned()
        assert.are.equal(1, before)   -- (the opening's read)
        local maxAtOnce = 0
        for i, id in ipairs(MATS) do
            ns.db.prices[id] = { p = 500, lo = 500, t = env.clock }
            local ok, why = ns.Post.Send(id, 10, 499, 2, false)
            assert.is_true(ok == true, "post " .. i .. " not sent: " .. tostring(why))
            for _ = 1, 30 do
                run(0.1)
                local n = 0
                for _, t in ipairs(ns.Queue.flying) do if t.owned then n = n + 1 end end
                for _, t in ipairs(ns.Queue.items) do if t.owned then n = n + 1 end end
                maxAtOnce = math.max(maxAtOnce, n)
            end
        end
        run(30)   -- (the last sales' read)
        local reads = owned() - before
        assert.is_true(reads <= #MATS + 1, reads .. " reads of your auctions for " .. #MATS .. " posts")
        assert.is_true(reads >= #MATS, "a post had no read after it")
        assert.is_true(maxAtOnce <= 2, maxAtOnce .. " reads in flight or in line at once")
        local forced = ns.Queue.session.owned and ns.Queue.session.owned.forced or 0
        assert.is_true(shutSends <= forced, shutSends .. " reads sent with the lock shut, " .. forced .. " by the gate")
        -- Nothing changes: no more reads.
        local n = owned()
        run(120)
        assert.are.equal(n, owned())
    end)
end)
