local wow = require("spec.wow")

-- BUG-08 (bugs-found.md): every control of the Auction window that is off says why in its tooltip (UI.md Actions 3),
-- in every state: scanned, never scanned, no material in the bags, the auction house closed, a purchase on its way,
-- a post on its way, the Blueprint (one auction at a time). SDD 132i.
describe("The Auction window: no control off without its reason (BUG-08)", function()
    local env, ns
    local DUST, BLUEPRINT = 11083, 273103

    setup(function()
        env = wow.install()
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        env.items[BLUEPRINT] = { name = "Blueprint: Arcane Salvager", quality = 2, ilvl = 25, classID = 9,
            commodity = false }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    --- The controls on show that are off with no reason: buttons and edit boxes of the window.
    local function offWithoutReason(where, found)
        local checked = 0
        local function walk(x)
            if not x:IsVisible() then return end
            local kind = rawget(x, "uiKind")
            if (kind == "button" or kind == "edit") and x.IsEnabled then
                checked = checked + 1
                local why = rawget(x, "reason")
                if not x:IsEnabled() and not (type(why) == "string" and why ~= "") then
                    found[#found + 1] = string.format("%s: %s %q off with no reason", where, kind,
                        tostring(rawget(x, "text") or ""))
                end
            end
            for _, c in ipairs(x._children) do walk(c) end
        end
        walk(_G.SalvagerAuctionFrame)
        assert.is_true(checked >= 3, where .. ": controls seen")
    end
    local function both(id, label, found)
        for _, tab in ipairs({ "sell", "buy" }) do
            ns.Auction.Open(id, tab)
            ns.Auction.Select(tab)
            ns.Auction.Refresh()
            offWithoutReason(label .. " " .. tab, found)
        end
    end
    local function scanned(lines)
        ns.LastScan.Put(DUST, lines or { { p = 480, q = 20, mine = 0, who = { "" } },
            { p = 520, q = 8, mine = 3, who = { "Thrallbank" } } }, env.clock - 60)
    end

    it("says why each control is off, in every state of both tabs", function()
        local found = {}
        -- Away from the auction house, nothing in the bags, never scanned, no price.
        both(DUST, "closed, never scanned, no material", found)
        -- Scanned, still closed.
        scanned()
        both(DUST, "closed, scanned", found)
        -- The auction house open, some in the bags, a search of the client at hand.
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        env.ah.commodities[DUST] = { { unitPrice = 480, quantity = 20, numOwnerItems = 0 } }
        env.bags[DUST] = 6
        env.bagSlots = { [2] = DUST }
        both(DUST, "open, scanned, in the bags", found)
        -- A quantity over the bags' count, a price of 0.
        ns.Auction.Open(DUST, "sell")
        local sell = _G.SalvagerPostFrame
        sell.qty:SetText("99")
        sell.qty.scripts.OnTextChanged(sell.qty, true)
        offWithoutReason("sell, quantity over the bags", found)
        sell.qty:SetText("6")
        sell.price:Set(0)
        sell.price.onTyping()
        offWithoutReason("sell, price 0", found)
        -- Nothing in the bags, never scanned, at the auction house.
        env.bags[DUST] = 0
        ns.db.lastScan[DUST] = nil
        ns.db.prices[DUST] = nil
        both(DUST, "open, never scanned, no material", found)
        -- A purchase on its way.
        env.bags[DUST] = 6
        scanned()
        local done = wow.buying(ns)
        both(DUST, "a purchase on its way", found)
        done()
        wow.tick(ns, 1.5)
        -- A post on its way.
        assert.is_true(ns.Post.Send(DUST, 2, 480, 2))
        ns.Auction.Select("sell")
        ns.Auction.Refresh()
        offWithoutReason("a post on its way", found)
        ns.Post.pending = nil
        -- The Blueprint: its quantity is one auction.
        ns.Auction.Open(BLUEPRINT, "buy")
        local qty = _G.SalvagerBuyPanel.qty
        assert.is_false(qty:IsEnabled())
        assert.is_truthy(tostring(rawget(qty, "reason")):find("single auctions", 1, true))
        both(BLUEPRINT, "the Blueprint", found)
        assert.are.equal("", table.concat(found, "\n"))
    end)
end)
