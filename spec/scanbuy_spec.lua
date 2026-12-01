-- Buying during the background scan, ForeverForge Auction's way (SDD 145, the user 2026-11-29): Buy never
-- follows the scan (it stays on while Play runs), a click turns it off once and on again once, when the state is
-- stable (no flicker); a click while the scan's message holds the lock sends nothing, holds the scan, and the next
-- click buys; selecting a gear stops the auto scan and searches it, Play continues. Played on spec/player.lua's
-- auction house (the lock shuts 0.7 s at each message, an answer 0.2 s after it).
local P = require("spec.player")

describe("Buying during the background scan (SDD 145)", function()
    local w, ns

    before_each(function()
        w = P.world({ seed = 21 })
        ns = w.ns
        assert.is_true(w:scanOnce(200))
        assert.is_true(#ns.Scanner.deals > 0, "the scan found no deal")
    end)

    -- Buy Top's look each 0.1 s: "on", "off" and its text.
    local function look() return (ns.UI.buyTop:IsEnabled() and "on" or "off") .. ":" .. tostring(ns.UI.buyTop:GetText()) end

    it("keeps Buy Top on through 60 s of Play: no message of the scan turns it off", function()
        w:click(ns.UI.playButton)
        local off, ticks, scanned = 0, 0, 0
        for _ = 1, 600 do
            local n0 = #w.env.ah.sent
            w:run(0.1)
            scanned = scanned + #w.env.ah.sent - n0
            if #ns.Scanner.deals > 0 and ns.UI.TopDeal() then
                ticks = ticks + 1
                if not ns.UI.buyTop:IsEnabled() then off = off + 1 end
            end
        end
        print(string.format("\nscan buy: %d scan messages in 60 s of Play, Buy Top off %d of %d ticks", scanned, off,
            ticks))
        assert.is_true(scanned > 20, "the scan sent only " .. scanned .. " messages")
        assert.is_true(ticks > 100)
        assert.are.equal(0, off, "Buy Top went off without a click")
    end)

    it("turns Buy Top off once per click and on again once, when the purchase is answered and the lock open", function()
        w:click(ns.UI.playButton)
        w:run(2)
        local clicks, worst = 0, 0
        for _ = 1, 6 do
            -- (A click with the lock open: one that finds it shut is the next test's case.)
            for _ = 1, 50 do
                if w.env.ah.ready and ns.UI.buyTop:IsEnabled() then break end
                w:run(0.1)
            end
            if not (w.env.ah.ready and ns.UI.buyTop:IsEnabled()) then break end
            local bids = #w.env.ah.bids
            w:click(ns.UI.buyTop)
            assert.are.equal(bids + 1, #w.env.ah.bids, "a lit Buy Top with the lock open sent no PlaceBid")
            clicks = clicks + 1
            local seen, changes, last = { look() }, 0, look()
            for i = 1, 40 do
                w:run(0.1)
                local now = look()
                if now ~= last then changes, last = changes + 1, now seen[#seen + 1] = now end
                if changes == 1 and now:sub(1, 3) == "on:" and not seen.checked then
                    seen.checked = true
                    worst = math.max(worst, i / 10)
                    -- On again only with the purchase answered and the lock open (the moment it lights).
                    assert.is_false(ns.Scanner.PurchaseOut(), "on again with the purchase still out")
                    assert.is_true(w.env.ah.ready, "on again with the lock shut")
                end
            end
            -- off ("...") right after the click, then on: one transition back, never off again by itself.
            assert.are.equal("off:...", seen[1], table.concat(seen, " > "))
            assert.is_true(#seen >= 2 and seen[#seen]:sub(1, 3) == "on:", table.concat(seen, " > "))
            for k = 2, #seen do assert.are.equal("on:", seen[k]:sub(1, 3), "flicker: " .. table.concat(seen, " > ")) end
        end
        print(string.format("\nscan buy: %d clicks during Play, Buy Top on again at most %.1f s after each", clicks,
            worst))
        assert.is_true(clicks >= 3, "only " .. clicks .. " clicks")
    end)

    it("a click while the scan's message holds the lock sends nothing, holds the scan, and the next click buys",
        function()
        w:click(ns.UI.playButton)
        local shut
        for _ = 1, 600 do
            w:run(0.1)
            if not w.env.ah.ready and not ns.Scanner.PurchaseOut() and ns.UI.buyTop:IsEnabled() then shut = true break end
        end
        assert.is_true(shut, "no moment with the lock shut by the scan and Buy Top on")
        local bids, sent = #w.env.ah.bids, #w.env.ah.sent
        w:click(ns.UI.buyTop)
        assert.are.equal(bids, #w.env.ah.bids, "PlaceBid sent into a shut lock (lost on this client, SDD 65)")
        assert.are.equal("off:...", look())
        local lit
        for i = 1, 20 do
            w:run(0.1)
            if ns.UI.buyTop:IsEnabled() then lit = i / 10 break end
        end
        assert.is_number(lit, "Buy Top stayed off 2 s after a busy click")
        assert.is_true(w.env.ah.ready)
        assert.are.equal(sent, #w.env.ah.sent, "the scan sent a message while the click settled")
        w:click(ns.UI.buyTop)
        assert.are.equal(bids + 1, #w.env.ah.bids, "the click after the busy one sent no PlaceBid")
    end)

    it("selecting a gear stops the auto scan and searches it; Play continues with the list kept", function()
        w:click(ns.UI.playButton)
        assert.is_true(w:rounds(1, 200))
        assert.is_true(ns.Scanner.auto)
        local row
        for _, r in ipairs(ns.UI.list.tableParts.rows) do
            if r:IsShown() and r.item and r.item.deal then row = r break end
        end
        assert.is_table(row, "no Gear row with a deal")
        local d = row.item.deal
        local sent = #w.env.ah.sent
        w:click(row)
        assert.is_false(ns.Scanner.auto, "the auto scan still runs after a gear was selected")
        assert.is_false(ns.UI.Running(), "the toggle still shows Stop")
        w:run(1)
        local searched
        for i = sent + 1, #w.env.ah.sent do
            local s = w.env.ah.sent[i]
            if (s.kind == "search" or s.kind == "refreshI") and s.key and s.key.itemID == d.itemID then searched = true end
            assert.is_true(s.kind ~= "browse", "a look went out after the select")
        end
        assert.is_true(searched, "the selected gear was not searched")
        _G.SalvagerGearFrame:Hide()
        local n = #ns.Scanner.deals
        assert.is_true(n > 0)
        w:click(ns.UI.playButton)
        assert.is_true(ns.Scanner.auto)
        assert.is_true(#ns.Scanner.deals > 0, "Play after a select emptied the list")
        assert.is_true(w:rounds(1, 200), "Play did not continue")
    end)

    it("shows how many are ready to buy while Play runs", function()
        w:click(ns.UI.playButton)
        local said
        for _ = 1, 300 do
            w:run(0.1)
            local t = ns.UI.status and ns.UI.status:GetText() or ""
            if t:find("ready to buy", 1, true) then said = t break end
        end
        assert.is_string(said, "the status never said how many are ready to buy")
    end)
end)

describe("The Gear tab's footer and Buy Top's tooltip (the user, 2026-11-29)", function()
    local w, ns

    setup(function()
        w = P.world({ seed = 21 })
        ns = w.ns
        assert.is_true(w:scanOnce(200))
    end)

    it("shows Play and Buy Top only on the Scan tab; the Materials tab has the Materials window's footer", function()
        ns.UI.ShowView("deals")
        w:run(0.3)
        assert.is_true(ns.UI.playButton:IsVisible())
        assert.is_true(ns.UI.buyTop:IsVisible())
        assert.is_true(ns.UI.topItem:IsVisible())             -- (the gear Buy Top buys, over it: the scan found deals)
        -- (The user, 2026-12-01: "In the arcane salvager tab and limits tab we dont need to display the buy top button".)
        for _, tab in ipairs({ "materials", "salvager", "limits" }) do
            ns.UI.ShowView(tab)
            w:run(0.3)
            assert.is_false(ns.UI.playButton:IsVisible(), "Play on the " .. tab .. " tab")
            assert.is_false(ns.UI.buyTop:IsVisible(), "Buy Top on the " .. tab .. " tab")
            assert.is_false(ns.UI.topItem:IsVisible(), "the gear Buy Top buys on the " .. tab .. " tab")
            if tab ~= "materials" then
                -- The gold and the bag space stay, at the footer's right end.
                assert.is_true(ns.UI.bags:IsVisible(), "no bag space on the " .. tab .. " tab")
                assert.is_true(math.abs(ns.UI.bags:GetRight() - (ns.UI.footerBar:GetRight() - 2)) < 0.5)
            end
        end
        ns.UI.ShowView("materials")
        w:run(0.3)
        assert.is_false(ns.UI.buyTop:IsVisible(), "Buy Top on the Materials tab")
        assert.is_true(ns.UI.materialsFooter:IsVisible())
        local labels = {}
        for _, c in ipairs({ ns.UI.materialsFooter:GetChildren() }) do
            if c:IsVisible() and c.GetText then labels[#labels + 1] = tostring(c:GetText()) end
        end
        local text = table.concat(labels, ",")
        assert.is_truthy(text:find("Scan owned", 1, true), text)
        assert.is_truthy(text:find("Scan materials", 1, true), text)
        ns.UI.ShowView("deals")
        w:run(0.3)
    end)

    it("puts the status at the left of the footer row", function()
        local st, bar = ns.UI.status, ns.UI.footerBar
        assert.is_true(st:GetLeft() < bar:GetLeft() + 20, "the status is not at the footer's left end")
    end)

    it("Buy Top has no tooltip while it buys; the gear above it shows ours, not the game's item tooltip", function()
        local tip = _G.GameTooltip
        local hyper, lines = 0, {}
        local setH, add, addD, setT = tip.SetHyperlink, tip.AddLine, tip.AddDoubleLine, tip.SetText
        tip.SetHyperlink = function() hyper = hyper + 1 end
        tip.AddLine = function(_, t) lines[#lines + 1] = tostring(t) end
        tip.AddDoubleLine = function(_, a) lines[#lines + 1] = tostring(a) end
        tip.SetText = function(_, t) lines = { tostring(t) } end
        local shown = false
        local show, hide = tip.Show, tip.Hide
        tip.Show = function() shown = true end
        tip.Hide = function() shown = false end
        assert.is_true(ns.UI.buyTop:IsEnabled())
        ns.UI.buyTop.scripts.OnEnter(ns.UI.buyTop)
        assert.is_false(shown, "Buy Top showed a tooltip while it can buy")
        ns.UI.buyTop.scripts.OnLeave(ns.UI.buyTop)
        local item = ns.UI.topItem
        assert.is_true(item:IsShown())
        lines = {}
        item.scripts.OnEnter(item)
        assert.is_true(shown)
        assert.are.equal(0, hyper, "the game's item tooltip")
        local all = table.concat(lines, "\n")
        assert.is_truthy(all:find("Buy Top buys this one", 1, true), all)
        assert.is_truthy(all:find("Estimated loss risk", 1, true), all)
        item.scripts.OnLeave(item)
        tip.SetHyperlink, tip.AddLine, tip.AddDoubleLine, tip.SetText, tip.Show, tip.Hide = setH, add, addD, setT, show,
            hide
    end)
end)
