-- The player's click window in the request gate (SDD 137k, BUG-12, BUG-04; Buy Top stays lit through the scan since
-- SDD 145): the scan's messages wait a moment after the lock opens while the Gear list shows a deal that can be
-- bought, so a click finds the lock open most of the time; with no
-- deal shown the gate keeps its pace. Played on spec/player.lua's auction house (the lock shuts 0.7 s at each
-- message, an answer comes 0.2 s after it, THROTTLED_SYSTEM_READY when the lock opens).
local P = require("spec.player")

describe("The click window during scans (SDD 137k)", function()
    local w, ns

    -- Play for `seconds`: the scan's messages per minute of round time (looking, searching; purchases not counted).
    local function pace(seconds)
        local sent, busy = 0, 0
        for _ = 1, seconds * 10 do
            local s0, n0 = ns.Scanner.state, #w.env.ah.sent
            w:run(0.1)
            if s0 ~= "idle" then busy, sent = busy + 0.1, sent + #w.env.ah.sent - n0 end
        end
        return busy > 0 and sent * 60 / busy or 0, busy
    end

    -- Seconds until Buy Top is lit (nil: not within `limit`).
    local function lights(limit)
        for i = 1, limit * 10 do
            w:run(0.1)
            if ns.UI.buyTop:IsVisible() and ns.UI.buyTop:IsEnabled() then return i / 10 end
        end
        return nil
    end

    before_each(function()
        w = P.world({ seed = 21 })
        ns = w.ns
        assert.is_true(w:scanOnce(200))
        assert.is_true(#ns.Scanner.deals > 0, "the scan found no deal")
    end)

    -- A look makes every deal's search stale (SDD 105a: a purchase of an auction found before a browse gets no
    -- answer), and no search may go between a look and its pages: during a look Buy Top lights once the look has its
    -- pages and Buy Top's gear was searched again (a look of one page: about 2 s). In the search phase, within 1 s.
    it("lights Buy Top during a Live round with deals shown (within 1 s while it searches), one click sends PlaceBid",
        function()
        w:click(ns.UI.playButton)
        assert.is_true(w:rounds(1, 200))
        local searched, worstLook, worstSearch = 0, 0, 0
        -- (Buy Top stays lit through the scan, SDD 145: a click in the moment the lock is shut, or on a search a look
        -- made stale, sends nothing and settles; the click after it buys. At most three clicks.)
        local function buy(what)
            local bids = #w.env.ah.bids
            for _ = 1, 3 do
                w:clickWhenOn(ns.UI.buyTop, 3)
                if #w.env.ah.bids > bids then break end
            end
            assert.are.equal(bids + 1, #w.env.ah.bids, "three lit Buy Top clicks " .. what .. " sent no PlaceBid")
        end
        for n = 1, 4 do
            for _ = 1, 3000 do
                if ns.Scanner.state == "looking" then break end
                w:run(0.1)
            end
            assert.are.equal("looking", ns.Scanner.state, "no Live round " .. n .. ": " .. tostring(ns.Live.Status()))
            local at = lights(5)
            assert.is_number(at, "Buy Top stayed off 5 s during a look (" .. tostring(rawget(ns.UI.buyTop, "reason")) .. ")")
            worstLook = math.max(worstLook, at)
            buy("during the looks of round " .. n)
            for _ = 1, 100 do
                if ns.Scanner.state == "searching" or ns.Scanner.state == "idle" then break end
                w:run(0.1)
            end
            if ns.Scanner.state == "searching" then
                w:run(0.4)   -- (a moment into the searches)
                if ns.Scanner.state == "searching" then
                    at = lights(1.5)
                    assert.is_number(at, "Buy Top stayed off while the round searched")
                    assert.is_true(at <= 1, "Buy Top lit only after " .. at .. " s while the round searched")
                    worstSearch = math.max(worstSearch, at)
                    buy("while round " .. n .. " searched")
                    searched = searched + 1
                end
            end
        end
        print(string.format("\nclick window: Buy Top lit at most %.1f s after a look started, %.1f s into the "
            .. "searches (%d)", worstLook, worstSearch, searched))
        assert.is_true(searched >= 1, "no round searched")
    end)

    it("lights Buy Top within 1 s during a full scan's gear checks", function()
        w:click(w:find("SalvagerFrame", "button", "Gear"))
        for _ = 1, 300 do
            if ns.Scanner.state == "checking" then break end
            w:run(0.1)
        end
        assert.are.equal("checking", ns.Scanner.state)
        local at = lights(1.5)
        assert.is_number(at, "Buy Top stayed off during the checks")
        local bids = #w.env.ah.bids
        for _ = 1, 3 do   -- (a click in the moment the lock is shut settles; the next one buys, SDD 145b)
            w:clickWhenOn(ns.UI.buyTop, 3)
            if #w.env.ah.bids > bids then break end
        end
        assert.are.equal(bids + 1, #w.env.ah.bids)
    end)

    -- The pace with no deal that can be bought is the gate's own: no message waits for a click window. (A filter
    -- that hides every deal leaves no target to look at: no round to measure.)
    it("keeps the pace of a Live round when no deal can be bought", function()
        w.env.money = 1   -- (deals shown, none can be bought)
        local holds = ns.Queue.gapHolds
        w:click(ns.UI.playButton)
        local poor, secs = pace(180)
        print(string.format("\nclick window: %.1f messages per minute of Live round time with no deal to buy "
            .. "(%.0f s of rounds)", poor, secs))
        assert.are.equal(holds, ns.Queue.gapHolds, "a message waited for a click window with nothing to buy")
        assert.is_true(poor > 30, "the rounds sent " .. poor .. " messages per minute")
    end)

    it("measures the pace of a Live round with deals shown (the click window's cost)", function()
        w:click(ns.UI.playButton)
        local shown, secs = pace(180)
        print(string.format("\nclick window: %.1f messages per minute of Live round time with deals shown "
            .. "(%.0f s of rounds)", shown, secs))
        assert.is_true(shown > 20, "the rounds sent " .. shown .. " messages per minute")
    end)
end)
