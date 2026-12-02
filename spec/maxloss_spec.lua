-- Max loss risk (the user, 2026-12-02: "We need a filter in the scan tab for max loss"; his picks: it limits the
-- Estimated loss risk in percent, and gear over it is hidden and Buy Top skips it). A number box on the Scan settings;
-- empty, 0 or 100 = off. Hidden gear waits (it comes back when the box allows it), and no Buy reaches it.
local P = require("spec.player")

describe("Max loss risk on the Scan tab", function()
    local w, ns

    local function set(text)
        local e = ns.UI.maxLoss
        e:SetText(text)
        e.scripts.OnEditFocusLost(e)
        w:run(0.5)
    end
    -- The loss risks of the deals on show, in whole percent, sorted.
    local function risks()
        local out = {}
        for _, d in ipairs(ns.Scanner.deals) do out[#out + 1] = ns.LosePercent(d.lose) end
        table.sort(out)
        return out
    end
    -- A limit that hides some deals and keeps some: the lowest risk on show from 1% up (0 is "off").
    local function someLimit()
        local r = risks()
        for _, x in ipairs(r) do if x >= 1 and x < r[#r] then return x end end
        return math.max(1, r[#r] - 1)
    end
    local function shownIDs()
        local ids = {}
        for _, row in ipairs(ns.UI.Rows("deals")) do if row.deal then ids[row.deal.auctionID] = true end end
        return ids
    end

    before_each(function()
        w = P.world({ seed = 21 })
        ns = w.ns
        ns.UI.ShowView("deals")
        assert.is_true(w:scanOnce(200))
        local r = risks()
        assert.is_true(#r >= 2 and r[1] < r[#r], "the scan needs deals of different loss risks")
    end)

    it("is off as a new player starts, and off for an empty box, 0 and 100: every deal shows", function()
        assert.are.equal(0, ns.db.settings.maxLossRisk)
        assert.is_nil(ns.MaxLossRisk())
        local all = #ns.Scanner.deals
        local limit = someLimit()
        set(tostring(limit))
        assert.is_true(#ns.Scanner.deals < all)
        for _, off in ipairs({ "", "0", "100" }) do
            set(tostring(limit))
            set(off)
            assert.is_nil(ns.MaxLossRisk(), "\"" .. off .. "\" is not off")
            assert.are.equal(all, #ns.Scanner.deals, "\"" .. off .. "\" does not show every deal again")
            assert.are.equal(0, ns.Scanner.HiddenByRisk())
        end
    end)

    it("hides the gear whose Estimated loss risk is over it, keeps the gear at it, and says so in the footer", function()
        local r = risks()
        local all, limit = #r, someLimit()
        local from = #ns.db.log
        set(tostring(limit))
        assert.are.equal(limit, ns.db.settings.maxLossRisk)   -- (in the saved settings)
        -- The Log line says why they are hidden: over Max loss risk, not over their buy limit (a bug until 0.4.77).
        local line
        for i = from + 1, #ns.db.log do
            local t = ns.LogText(ns.db.log[i])
            if t:find("settings changed:", 1, true) then line = t end
        end
        assert.is_truthy(line, "no settings changed line")
        assert.is_truthy(line:find(string.format("over Max loss risk %d%%", limit), 1, true), line)
        assert.is_nil(line:find("over their buy limit", 1, true), line)
        local kept = 0
        for _, x in ipairs(r) do if x <= limit then kept = kept + 1 end end
        assert.are.equal(kept, #ns.Scanner.deals)
        for _, d in ipairs(ns.Scanner.deals) do assert.is_true(ns.LosePercent(d.lose) <= limit) end
        assert.are.equal(all - kept, ns.Scanner.HiddenByRisk())
        for _, d in ipairs(ns.Scanner.hidden) do assert.is_true(d.hidden) end
        -- The list has no row of a hidden deal.
        local ids = shownIDs()
        for _, d in ipairs(ns.Scanner.hidden) do assert.is_nil(ids[d.auctionID]) end
        local footer = ""
        for _, fs in ipairs(ns.UI.footerLines) do footer = footer .. " " .. (fs:GetText() or "") end
        assert.is_truthy(footer:find(string.format("Max loss risk %d%% is on: %d", limit, all - kept), 1, true), footer)
        -- The box shows the number; a /reload keeps it.
        assert.are.equal(tostring(limit), ns.UI.maxLoss:GetText())
    end)

    it("hides it at the next scan too: a fresh search never lists gear over it", function()
        local limit = someLimit()
        set(tostring(limit))
        assert.is_true(w:scanOnce(200))
        assert.is_true(#ns.Scanner.deals > 0)
        for _, d in ipairs(ns.Scanner.deals) do
            assert.is_true(ns.LosePercent(d.lose) <= limit, "a deal of " .. ns.LosePercent(d.lose) .. "% is listed")
        end
    end)

    it("Buy Top skips the hidden gear: it buys the best of the gear that shows, and no Buy reaches a hidden deal", function()
        -- The deal Buy Top would buy with the filter off, then a limit under its risk.
        local best
        for _, d in ipairs(ns.Scanner.deals) do if not best or ns.Scanner.Better(d, best) then best = d end end
        local limit
        for _, x in ipairs(risks()) do if x < ns.LosePercent(best.lose) then limit = x end end
        if not limit then
            -- (The best deal has the lowest risk: sort by the other number, so the top one is a risky one.)
            local worst
            for _, d in ipairs(ns.Scanner.deals) do
                if not worst or ns.LosePercent(d.lose) > ns.LosePercent(worst.lose) then worst = d end
            end
            best, limit = worst, ns.LosePercent(worst.lose) - 1
        end
        set(tostring(limit))
        assert.is_true(best.hidden, "the deal is not hidden")
        local bids = #w.env.ah.bids
        ns.Scanner.Buy(best)                                   -- (a row or a macro that still points at it)
        w:run(1)
        assert.are.equal(bids, #w.env.ah.bids)
        assert.is_true(#ns.Scanner.deals > 0)
        for _ = 1, 3 do
            w:clickWhenOn(ns.UI.buyTop, 3)
            if #w.env.ah.bids > bids then break end
        end
        assert.are.equal(bids + 1, #w.env.ah.bids, "Buy Top bought nothing")
        local bought = w.env.ah.bids[#w.env.ah.bids]
        local id = type(bought) == "table" and (bought.auctionID or bought.id or bought[1]) or bought
        assert.are_not.equal(best.auctionID, id)
        for _, d in ipairs(ns.Scanner.hidden) do assert.are_not.equal(d.auctionID, id) end
    end)

    it("has its box on the Scan settings with its help, which says what loss risk is and that Buy Top skips hidden gear", function()
        local e = ns.UI.maxLoss
        assert.is_true(e:IsVisible())
        assert.are.equal("settings", rawget(e.parent, "uiKind"))
        local help = ns.UI.MAX_LOSS_HELP
        assert.is_truthy(help:find("chance that ONE disenchant", 1, true))
        assert.is_truthy(help:find("Buy Top never buys it", 1, true))
        assert.is_truthy(help:find("0 or 100 = off", 1, true))
    end)
end)
