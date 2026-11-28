-- The request gate owns every auction house message (SDD 137): a scan of the addon's source fails on any mention of
-- a C_AuctionHouse send function outside Salvager/Queue.lua. (The player's messages go through the gate's own
-- functions, `Queue.PlaceBid`, `Queue.PostCommodity`, ..., sent in the click.)
describe("The request gate", function()
    -- The send functions of the client (Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua, forever).
    local SENDS = { "CancelAuction", "CancelCommoditiesPurchase", "CancelSell", "CloseAuctionHouse",
        "ConfirmCommoditiesPurchase", "ConfirmPostCommodity", "ConfirmPostItem", "PlaceBid", "PostCommodity", "PostItem",
        "QueryBids", "QueryOwnedAuctions", "RefreshCommoditySearchResults", "RefreshItemSearchResults", "ReplicateItems",
        "RequestMoreBrowseResults", "RequestMoreCommoditySearchResults", "RequestMoreItemSearchResults",
        "RequestOwnedAuctionBidderInfo", "SearchForFavorites", "SearchForItemKeys", "SendBrowseQuery", "SendSearchQuery",
        "SendSellSearchQuery", "SetFavoriteItem", "StartCommoditiesPurchase" }

    --- The lines of `text` (comments left out) that name a send function of C_AuctionHouse: "<line>: <text>".
    local function offences(text)
        local out, n = {}, 0
        for line in (text .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            local code = line:gsub("%-%-.*$", "")
            for _, name in ipairs(SENDS) do
                if code:find("AH%." .. name .. "%f[^%w_]") or code:find("C_AuctionHouse%." .. name .. "%f[^%w_]")
                    or code:find("AH%[%s*[\"']" .. name .. "[\"']") or code:find("C_AuctionHouse%[%s*[\"']" .. name) then
                    out[#out + 1] = n .. ": " .. line
                    break
                end
            end
        end
        return out
    end

    it("finds every form of a send outside the gate", function()
        assert.are.equal(1, #offences("    AH.PlaceBid(id, 100)"))
        assert.are.equal(1, #offences("    local ok = pcall(AH.SendBrowseQuery, q)"))
        assert.are.equal(1, #offences("    local fn = confirmed and AH.ConfirmPostCommodity or AH.PostCommodity"))
        assert.are.equal(1, #offences("C_AuctionHouse.SendSearchQuery(key, sorts, true)"))
        assert.are.equal(1, #offences('    ns.Queue.Click("buy", name, AH.PlaceBid, id, 100)'))
        assert.are.equal(1, #offences('if hooksecurefunc and AH and AH.CancelAuction then'))
        assert.are.equal(1, #offences('    local f = AH["PlaceBid"]'))
        assert.are.equal(0, #offences("    -- AH.PlaceBid(id) in a comment"))
        assert.are.equal(0, #offences("    local n = AH.GetNumBrowseResults()"))
        assert.are.equal(0, #offences("    ns.Queue.PlaceBid(name, id, 100)"))
    end)

    it("is the only sender: no C_AuctionHouse send function named anywhere else in the addon", function()
        local toc = assert(io.open("Salvager/Salvager.toc")):read("*a")
        local files, bad = 0, {}
        for file in toc:gmatch("([%w_]+%.lua)") do
            if file ~= "Queue.lua" then
                local f = assert(io.open("Salvager/" .. file))
                local text = f:read("*a")
                f:close()
                files = files + 1
                for _, o in ipairs(offences(text)) do bad[#bad + 1] = file .. ":" .. o end
            end
        end
        assert.is_true(files > 30)
        assert.are.same({}, bad)
    end)

    it("sends the player's messages in the click with the lock open, refuses them with a reason when it is shut", function()
        local wow = require("spec.wow")
        local env = wow.install()
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        env.ah.ready = false
        local sent, why = ns.Queue.PlaceBid("boots", 77, 500)
        assert.is_false(sent)
        assert.are.equal(ns.Queue.BUSY, why)
        local okPost, posted = ns.Queue.PostCommodity("dust", false, {}, 1, 1, 100)
        assert.is_true(okPost == false and posted == ns.Queue.BUSY)
        wow.tick(ns, 2)
        assert.are.equal(0, #env.ah.bids)                            -- never held for a later tick
        assert.are.equal(0, #env.ah.posts)
        env.ah.ready = true
        assert.is_true(ns.Queue.PlaceBid("boots", 77, 500))
        assert.are.equal(77, env.ah.bids[1].id)                      -- in the click
        assert.are.equal(1, #ns.Queue.clicks)                        -- the scan waits for its answer
        wow.fire(ns, "AUCTION_HOUSE_PURCHASE_COMPLETED", 77)
        assert.are.equal(0, #ns.Queue.clicks)
        assert.are.equal(1, ns.Queue.session.buy.answered)
    end)
end)
