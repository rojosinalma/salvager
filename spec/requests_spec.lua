-- The request gate owns every auction house message (SDD 137): a scan of the addon's source fails on any call of a
-- C_AuctionHouse send function outside Salvager/Queue.lua, unless it goes through `Queue.Click` (what the player
-- clicked, sent in the click).
describe("The request gate", function()
    -- Every C_AuctionHouse function that sends a message to the auction house.
    local SENDS = { "SendBrowseQuery", "RequestMoreBrowseResults", "SendSearchQuery", "SendSellSearchQuery",
        "RefreshItemSearchResults", "RefreshCommoditySearchResults", "QueryOwnedAuctions", "QueryBids",
        "SearchForItemKeys", "SearchForFavorites", "ReplicateItems", "PlaceBid", "StartCommoditiesPurchase",
        "ConfirmCommoditiesPurchase", "CancelCommoditiesPurchase", "PostItem", "PostCommodity", "ConfirmPostItem",
        "ConfirmPostCommodity", "CancelAuction", "CancelSell", "RequestMoreItemSearchResults",
        "RequestMoreCommoditySearchResults", "RequestOwnedAuctionBidderInfo" }

    --- The lines of `text` that send a message outside the gate: "<line>: <text>".
    local function offences(text)
        local out, n = {}, 0
        for line in (text .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            local code = line:gsub("%-%-.*$", "")
            local through = code:find("Queue%.Click%s*[%(,]")
            local found = false
            for _, name in ipairs(SENDS) do
                for _, api in ipairs({ "AH", "C_AuctionHouse" }) do
                    local ref = api .. "%." .. name .. "%f[^%w_]"
                    local call = code:find(ref .. "%s*%(") or code:find("pcall%(%s*" .. ref)
                    local alias = code:find("=[^=].-" .. ref) and not code:find("^%s*if ") and not code:find("^%s*elseif ")
                    if not through and not found and (call or alias) then
                        found = true
                        out[#out + 1] = n .. ": " .. line
                    end
                end
            end
        end
        return out
    end

    it("finds a send outside the gate, and lets the gate's own forms pass", function()
        assert.are.equal(1, #offences("    AH.PlaceBid(id, 100)"))
        assert.are.equal(1, #offences("    local ok = pcall(AH.SendBrowseQuery, q)"))
        assert.are.equal(1, #offences("    local fn = confirmed and AH.ConfirmPostCommodity or AH.PostCommodity"))
        assert.are.equal(1, #offences("C_AuctionHouse.SendSearchQuery(key, sorts, true)"))
        assert.are.equal(0, #offences('    ns.Queue.Click("buy", name, AH.PlaceBid, id, 100)'))
        assert.are.equal(0, #offences('    local ok = pcall(ns.Queue.Click, "buy", name, AH.PlaceBid, id, 100)'))
        assert.are.equal(0, #offences('if hooksecurefunc and AH and AH.CancelAuction then'))
        assert.are.equal(0, #offences('    hooksecurefunc(AH, "SendBrowseQuery", function() end)'))
        assert.are.equal(0, #offences("    -- AH.PlaceBid(id) in a comment"))
        assert.are.equal(0, #offences("    local n = AH.GetNumBrowseResults()"))
    end)

    it("is the only sender: no C_AuctionHouse send call anywhere else in the addon", function()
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
end)
