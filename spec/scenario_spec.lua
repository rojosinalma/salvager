-- Scripted player journeys (the user, 2026-11-28: "run scenarios and test for stupid bugs"): a realistic world (an
-- auction house with 200+ listings over the bands and qualities, a material market with history, a ledger, mail,
-- bags), played through real clicks on the stand-in (spec/player.lua): each journey checks what a player expects to
-- see next, and after every step the invariants (no Lua error, no layout self-check line, the books balanced, one sort
-- arrow per table, the main window as wide as its view). A bug found here and not fixed yet is `pending("BUG-nn")`
-- with its repro; the list is .agents/handoff/bugs-found.md (main tree).
local P = require("spec.player")

local function fail(w, problems, where)
    if #problems == 0 then return end
    error(string.format("%s:\n  %s\nlast actions:\n%s", where, table.concat(problems, "\n  "), w:repro()), 2)
end

--- One step: its problems fail the journey at once, with the repro.
local function step(w, text, fn)
    local problems = w:step(text, fn)
    if #problems > 0 then
        error(string.format("step \"%s\":\n  %s\nlast actions:\n%s", text, table.concat(problems, "\n  "), w:repro()), 2)
    end
end

-- The settings block's text boxes, in their order: min profit (g, s, c), min return, max price (g, s, c), item level
-- from, to, Show top.
local function settingsBoxes(w)
    local box = w:find("SalvagerFrame", "settings")
    local out = w:walk(box, function(x) return x.kind == "EditBox" end)
    assert.are.equal(10, #out, "the settings block's text boxes")
    return { profitG = out[1], profitS = out[2], profitC = out[3], ret = out[4], capG = out[5], capS = out[6],
        capC = out[7], from = out[8], to = out[9], top = out[10] }
end

local function money(w, g, s, c, copper)
    w:type(g, math.floor(copper / 10000))
    w:type(s, math.floor(copper % 10000 / 100))
    w:type(c, copper % 100)
end

--- Opens dropdown `title` of the settings block, clicks the rows `labels` (plain text), closes it.
local function dropdown(w, title, labels)
    local box = w:find("SalvagerFrame", "settings")
    local d
    for _, x in ipairs(w:walk(box, function(x) return rawget(x, "uiKind") == "dropdown" end)) do
        if x.title == title then d = x end
    end
    assert(d, "no dropdown " .. title)
    w:click(d)
    assert.is_true(d.list:IsShown(), title .. ": the list did not open")
    for _, label in ipairs(labels) do
        local row
        for _, c in ipairs(d.checks) do
            local t = tostring(c.label.text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if t == label and c:IsVisible() then row = c end
        end
        assert(row, title .. ": no row " .. label)
        w:click(row)
    end
    if d.list:IsShown() then w:click(d) end
end

--- Play's list after its next rounds, against the list a fresh scan gives (Stop, Scan once: Gear): the same auctions.
local function playVsFresh(w, where)
    local ns = w.ns
    assert.is_true(w:rounds(2, 400), where .. ": Play's rounds did not end")
    local played = w:gearList()
    -- (Stop, then the click that asks for new content: the list empties and fills again.)
    w:click(ns.UI.playButton)
    w:settle(60)
    w:click(w:find("SalvagerFrame", "button", "Gear"))
    assert.is_true(w:settle(200), where .. ": the scan did not end")
    local fresh = w:gearList()
    w:click(ns.UI.playButton)
    return played, fresh
end

--- The auctions of list `a` not in `b`, and of `b` not in `a`, as a short text ("" when the lists are the same).
local function diff(w, a, b)
    local inA, inB = {}, {}
    for _, x in ipairs(a) do inA[x] = true end
    for _, x in ipairs(b) do inB[x] = true end
    local function name(id)
        local au = w.byAuction[id]
        local g = au and au.gear
        return g and string.format("%d(%s q%d c%d il%d %dc)", id, g.name, g.quality, g.classID, g.ilvl, au.buyout or -1)
            or tostring(id)
    end
    local onlyA, onlyB = {}, {}
    for _, x in ipairs(a) do if not inB[x] then onlyA[#onlyA + 1] = name(x) end end
    for _, x in ipairs(b) do if not inA[x] then onlyB[#onlyB + 1] = name(x) end end
    if #onlyA + #onlyB == 0 then return "" end
    local function keys(list) local k, n = {}, 0 for _, x in ipairs(list) do local au = w.byAuction[x] if au and not k[au.gear.id] then k[au.gear.id] = true n = n + 1 end end return n end
    local sum = w.ns.Scanner.summary
    local head = string.format("[gear: %d vs %d; candidates of the last scan %s]", keys(a), keys(b), tostring(sum and sum.candidates))
    local function cut(t) return table.concat(t, ", ", 1, math.min(#t, 6)) .. (#t > 6 and (" ... (" .. #t .. ")") or "") end
    return head .. string.format(" %d vs %d; only in the first: %s; only in the second: %s", #a, #b, cut(onlyA), cut(onlyB))
end

local function same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

describe("Journey a: the scan settings, changed while Play runs, give what a fresh scan gives", function()
    local w, ns, boxes, base
    setup(function()
        w = P.world({ seed = 11 })
        ns = w.ns
        boxes = settingsBoxes(w)
        -- (Show top over the count of gear under its limit: the lists compare the filters, not the cut; Show top has
        -- its own case below.)
        step(w, "type Show top 100", function() w:type(boxes.top, "100") end)
        step(w, "click Play", function() w:click(ns.UI.playButton) end)
        assert.is_true(w:rounds(1, 200))
        local played, fresh = playVsFresh(w, "start")
        base = fresh
        assert.is_true(#base > 20, "deals at the start: " .. #base)
        assert.are.equal("", diff(w, played, fresh), "Play's list at the start is not a fresh scan's")
    end)
    teardown(function() if ns then ns.Scanner.Stop() end end)

    -- (Between two rounds of Play: a change during a round is BUG-03, its own case below.) Returns the fresh scan's
    -- list and how Play's list differs from it ("" the same).
    local function change(text, fn, expectFewer)
        assert.is_true(w:settle(200), text .. ": Play's round did not end")
        step(w, text, fn)
        local played, fresh = playVsFresh(w, text)
        if expectFewer then assert.is_true(#fresh < #base, text .. ": no deal left out (" .. #fresh .. ")") end
        return fresh, diff(w, played, fresh)
    end
    -- Tighten, then loosen: back at the start's setting, the start's list (a hard rule); Play's list against a fresh
    -- scan's after the tighter one (BUG-04 while it differs).
    local function roundTrip(name, tighten, loosen, check)
        local tight, d1 = change(tighten[1], tighten[2], true)
        if check then check(tight) end
        local back, d2 = change(loosen[1], loosen[2])
        assert.are.equal("", diff(w, back, base), name .. ": back at the start's setting (first) against the start's list")
        assert.are.equal("", d2, name .. ": Play's list back at the start's setting (first) against a fresh scan's")
        if d1 ~= "" then
            pending("BUG-04: " .. name .. ": Play keeps the rows a stricter setting leaves out (Play's list first): "
                .. d1:sub(1, 240))
        end
    end

    it("min profit up, then back to 0: the deals come back", function()
        roundTrip("min profit", { "type min profit 5g", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 50000) end },
            { "type min profit 0", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 0) end })
    end)
    it("min return up, then down: the deals come back", function()
        roundTrip("min return", { "type min return 80", function() w:type(boxes.ret, "80") end },
            { "type min return 0", function() w:type(boxes.ret, "0") end })
    end)
    it("max price down, then off: the deals come back", function()
        roundTrip("max price", { "type max price 1g", function() money(w, boxes.capG, boxes.capS, boxes.capC, 10000) end },
            { "type max price 0", function() money(w, boxes.capG, boxes.capS, boxes.capC, 0) end })
    end)
    it("bands off, then on: the deals come back", function()
        roundTrip("bands", { "Bands: untick 26-30 and 31-35", function() dropdown(w, "Bands", { "26-30", "31-35" }) end },
            { "Bands: tick 26-30 and 31-35", function() dropdown(w, "Bands", { "26-30", "31-35" }) end })
    end)
    it("quality off, then on: the deals come back", function()
        roundTrip("quality", { "Quality: untick Rare", function() dropdown(w, "Quality", { "Rare" }) end },
            { "Quality: tick Rare", function() dropdown(w, "Quality", { "Rare" }) end })
    end)
    it("gear type off, then on: the deals come back", function()
        roundTrip("gear type", { "Gear: untick Weapons", function() dropdown(w, "Gear", { "Weapons" }) end },
            { "Gear: tick Weapons", function() dropdown(w, "Gear", { "Weapons" }) end })
    end)
    it("the Arcane Salvager box on, then off: the deals are a fresh scan's each time", function()
        local box = w:find("SalvagerFrame", "check", "Arcane Salvager")
        assert.is_table(box)
        local on = box:GetChecked()
        local _, d1 = change("click Arcane Salvager", function() w:click(box) end)
        assert.are_not.equal(on, box:GetChecked())
        local back, d2 = change("click Arcane Salvager again", function() w:click(box) end)
        assert.are.equal("", diff(w, back, base))
        assert.are.equal("", d2)
        if d1 ~= "" then pending("BUG-04: the Arcane Salvager box: " .. d1:sub(1, 240)) end
    end)
    it("Show top down, then up: the deals come back", function()
        roundTrip("Show top", { "type Show top 5", function() w:type(boxes.top, "5") end },
            { "type Show top 100", function() w:type(boxes.top, "100") end },
            function(few) assert.is_true(#few <= 5 * 3, "Show top 5: " .. #few .. " auctions") end)
    end)
    it("Play's list holds at most Show top gear, as a fresh scan's does (its help: 'the Gear list holds at most this many')", function()
        step(w, "type Show top 20", function() w:type(boxes.top, "20") end)
        local played, fresh = playVsFresh(w, "Show top 20")
        local function gear(list)
            local k, n = {}, 0
            for _, id in ipairs(list) do
                local g = w.byAuction[id] and w.byAuction[id].gear
                if g and not k[g.id] then k[g.id], n = true, n + 1 end
            end
            return n
        end
        step(w, "type Show top 100", function() w:type(boxes.top, "100") end)
        w:rounds(1, 200)
        assert.is_true(gear(fresh) <= 20)
        if gear(played) > 20 then
            -- Repro: Show top 60 (the default), 65 gear under its limit; Play: after two Live rounds the Gear list
            -- holds 65 gear; Stop, Scan once: Gear: 60.
            pending(string.format("BUG-02: Play's Live list holds more gear than Show top (%d gear at Show top 20; a "
                .. "fresh scan %d)", gear(played), gear(fresh)))
        end
    end)
    it("item level range in, then out: the deals come back", function()
        roundTrip("item level range", { "type item level 20 to 40", function() w:type(boxes.from, "20") w:type(boxes.to, "40") end },
            { "type item level 0 to 0", function() w:type(boxes.from, "0") w:type(boxes.to, "0") end })
    end)
    it("a stricter setting during a Live round: the round's searches use it (no row over its new limit)", function()
        -- Repro: Play; while a Live round is looking (its first look sent), type min profit 5g; wait two rounds.
        assert.is_true(w:settle(200))
        assert.is_true(w:rounds(1, 200))
        for _ = 1, 1500 do
            if ns.Scanner.state == "looking" or ns.Scanner.state == "searching" then break end
            w:run(0.1)
        end
        assert.is_true(ns.Scanner.state == "looking" or ns.Scanner.state == "searching", ns.Scanner.state)
        step(w, "type min profit 5g during a Live round", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 50000) end)
        local played, fresh = playVsFresh(w, "min profit 5g during a round")
        step(w, "type min profit 0", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 0) end)
        w:settle(200)
        local d = diff(w, played, fresh)
        if d ~= "" then
            pending("BUG-03: a setting changed during a Live round is not used by that round; its rows over the new "
                .. "limit stay in the Gear list: " .. d:sub(1, 300))
        end
    end)
    it("a looser setting brings the deals back without waiting for a scan (UI.md Actions 4)", function()
        -- Play stopped: a tighter min profit takes the deals out at once; the looser one again must show them.
        w:click(ns.UI.playButton)
        w:settle(60)
        local before = w:gearList()
        step(w, "type min profit 5g (Play stopped)", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 50000) end)
        local tight = w:gearList()
        step(w, "type min profit 0 (Play stopped)", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 0) end)
        local after = w:gearList()
        w:click(ns.UI.playButton)
        if #tight < #before and not same(before, after) then
            pending(string.format("BUG-01: a looser filter does not bring the deals back until the next scan "
                .. "(%d deals, %d at 5g min profit, %d back at 0)", #before, #tight, #after))
            return
        end
        assert.are.equal("", diff(w, after, before))
    end)
end)

------------------------------------------------------------------ helpers for the other journeys

--- The main window's Gear rows on screen with an enabled Buy: { row, ... }.
local function buyRows(w)
    local out = {}
    for _, row in ipairs(w.ns.UI.rows) do
        if row:IsVisible() and row.buy:IsVisible() and row.buy:IsEnabled() and row.item and row.item.deal then
            out[#out + 1] = row
        end
    end
    return out
end

local function tab(w, win, text)
    local t = w:find(win, "tab", text)
    assert(t, "no tab " .. text .. " in " .. tostring(win))
    w:click(t)
    return t
end
local function subtab(w, win, text)
    local t = w:find(win, "subtab", text)
    assert(t, "no subtab " .. text .. " in " .. tostring(win))
    w:click(t)
    return t
end

-- The purchases the auction house answered (Ledger: `bought`).
local function purchases(w) return #(w.ns.db.ledger.bought or {}) end

local function scanOnce(w)
    w:click(w:find("SalvagerFrame", "button", "Gear"))
    assert.is_true(w:settle(200), "the gear scan did not end")
end

--- Pieces of bought gear in the bags (what the Disenchant panel lists).
local function pieces(w) return #w.ns.DisenchantPanel.Pieces() end

describe("Journey c: buy, the mail, disenchant, post, the sales; the books balance at every step", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 21 })
        ns = w.ns
        step(w, "Scan once: Gear", function() scanOnce(w) end)
        assert.is_true(#ns.Scanner.deals > 20, #ns.Scanner.deals .. " deals")
    end)
    teardown(function() if ns then ns.Scanner.Stop() end end)

    it("buys one row with its Buy button", function()
        local rows = buyRows(w)
        assert.is_true(#rows > 0, "no row with Buy")
        local row = rows[1]
        local deal = row.item.deal
        local before = purchases(w)
        step(w, "click Buy on " .. P.label(row), function() w:click(row.buy) end)
        w:run(1)
        assert.are.equal(before + 1, purchases(w), "the purchase is in the ledger")
        for _, d in ipairs(ns.Scanner.deals) do assert.are_not.equal(deal.auctionID, d.auctionID, "the row stays") end
    end)

    it("buys with Buy Top ten times fast: every click that was on bought, none lost", function()
        local before, bids0 = purchases(w), #w.env.ah.bids
        local on = 0
        for i = 1, 10 do
            step(w, "click Buy Top (" .. i .. ")", function()
                if ns.UI.buyTop:IsEnabled() then on = on + 1 end
                w:click(ns.UI.buyTop)
            end)
            w:run(0.1)
        end
        w:settle(30)
        local sent = #w.env.ah.bids - bids0
        assert.is_true(sent >= 1, "Buy Top sent nothing")
        assert.are.equal(sent, purchases(w) - before, "a purchase sent was not booked")
        assert.is_true(sent <= on, "more purchases than enabled clicks")
        -- Each click that was off said why.
        assert.is_true(ns.UI.buyTop:IsEnabled() or ns.UI.buyTop.reason ~= nil)
    end)

    it("a purchase that fails (sold): its row goes, a chat line says so, nothing is booked", function()
        w:settle(10)
        local row = buyRows(w)[1]
        assert.is_table(row, "no row with Buy")
        local deal = row.item.deal
        w.failBids[deal.auctionID] = true
        local before, chat = purchases(w), #w.env.chat
        step(w, "click Buy (it was sold meanwhile)", function() w:click(row.buy) end)
        w:run(1)
        assert.are.equal(before, purchases(w))
        local said = false
        for i = chat + 1, #w.env.chat do if w.env.chat[i]:find("could not buy", 1, true) then said = true end end
        assert.is_true(said, "no chat line for the failed purchase")
        for _, d in ipairs(ns.Scanner.deals) do assert.are_not.equal(deal.auctionID, d.auctionID) end
    end)

    it("a busy auction house: Buy is off with the reason, and lights by itself when it is ready; that click buys", function()
        w:settle(10)
        w.busy = true
        w.env.ah.ready = false
        w:run(0.3)
        local row = buyRows(w)[1]
        local off = nil
        for _, r in ipairs(w.ns.UI.rows) do
            if r:IsVisible() and r.buy:IsVisible() and r.item and r.item.deal then off = r break end
        end
        assert.is_table(off)
        assert.is_false(off.buy:IsEnabled(), "Buy is on while the auction house is busy")
        assert.is_string(off.buy.reason)
        assert.is_nil(row, "a Buy is on while busy")
        local bids = #w.env.ah.bids
        step(w, "click the off Buy", function() w:click(off.buy) end)
        assert.are.equal(bids, #w.env.ah.bids, "a purchase went out into the busy auction house")
        w.busy = false
        w:run(1)
        assert.is_true(off.buy:IsEnabled(), "Buy did not light again")
        local before = purchases(w)
        step(w, "click Buy again", function() w:click(off.buy) end)
        w:run(1)
        assert.are.equal(before + 1, purchases(w))
    end)

    -- The player clicks Buy Top the moment it is lit; a lit click that sends nothing is a lost click (BUG-05). Up to
    -- three tries; returns the clicks lost.
    local function buyTopWhenLit(where)
        local lost = 0
        for _ = 1, 3 do
            local bids = #w.env.ah.bids
            local lit
            step(w, "point at Buy Top and click it when lit, " .. where, function()
                lit = w:clickWhenOn(ns.UI.buyTop, 5)
            end)
            if not lit then return lost, "Buy Top did not light in 5 s (" .. tostring(rawget(ns.UI.buyTop, "reason")) .. ")" end
            if #w.env.ah.bids > bids then return lost end
            lost = lost + 1
            w:run(0.3)
        end
        local lines = {}
        for i = math.max(1, #ns.db.log - 12), #ns.db.log do lines[#lines + 1] = ns.db.log[i].lvl .. " " .. ns.db.log[i].msg:sub(1, 200) end
        error(where .. ": three lit clicks on Buy Top, no purchase sent; the log:\n" .. table.concat(lines, "\n"))
    end

    it("buys during a Live round and during a full scan: the click goes out at once", function()
        local lost = 0
        step(w, "click Play", function() w:click(ns.UI.playButton) end)
        -- (Play's click empties the list, its first round fills it: the next round's look is the case.)
        assert.is_true(w:rounds(1, 200))
        for _ = 1, 1500 do
            if ns.Scanner.state == "looking" and #ns.Scanner.deals > 0 then break end
            w:run(0.1)
        end
        assert.is_true(ns.Scanner.state == "looking", ns.Scanner.state)
        local l1, off1 = buyTopWhenLit("during a Live round")
        lost = lost + l1
        w:run(1)
        step(w, "click Play (stop)", function() w:click(ns.UI.playButton) end)
        w:settle(60)
        step(w, "Scan once: Gear", function()
            local b = w:find("SalvagerFrame", "button", "Gear")
            assert.is_true(w:clickWhenOn(b, 5), "Scan once: Gear stays off: " .. tostring(rawget(b, "reason")))
        end)
        for _ = 1, 200 do
            if (ns.Scanner.state == "browsing" or ns.Scanner.state == "checking") and #ns.Scanner.deals > 0 then break end
            w:run(0.1)
        end
        if ns.Scanner.state == "idle" then
            local lines = {}
            for i = math.max(1, #ns.db.log - 15), #ns.db.log do lines[#lines + 1] = ns.db.log[i].lvl .. " " .. ns.db.log[i].msg:sub(1, 160) end
            error("the scan ended before a deal showed: " .. #ns.Scanner.deals .. " deals; " .. table.concat(lines, "\n"))
        end
        local l2, off2 = buyTopWhenLit("during a full scan")
        lost = lost + l2
        w:settle(200)
        if off1 or off2 then
            -- Repro: Scan once: Gear; while it checks the gear (its searches back to back), point at Buy Top: it
            -- stays off ("answering a request of the scan"), a row's Buy too, until the scan ends (about 0.7 s a
            -- piece, up to Show top pieces).
            pending("BUG-06: no Buy can be clicked while a scan checks the gear: " .. tostring(off1 and ("Live: " .. off1)
                or "") .. " " .. tostring(off2 and ("full scan: " .. off2) or ""))
        end
        -- (A lit click that sends nothing is a lost click, UI.md Actions 1.)
        assert.are.equal(0, lost, "lit Buy Top clicks that sent nothing")
    end)

    it("the mail arrives: Mail and Pending count it, the Disenchant panel shows what was picked up", function()
        local bought = #w.mailQueue
        assert.is_true(bought >= 3, bought .. " purchases")
        step(w, "the mail arrives", function() w:deliver() end)
        step(w, "open the Ledger (mini panel)", function() w:click(w:find("SalvagerMiniFrame", "button", "Ledger")) end)
        step(w, "Ledger: Purchases tab", function() tab(w, "SalvagerLedgerFrame", "Purchases") end)
        step(w, "Ledger: Mail subtab", function() subtab(w, "SalvagerLedgerFrame", "Mail") end)
        local mailTab = w:find("SalvagerLedgerFrame", "subtab", "Mail")
        assert.are.equal("Mail (" .. bought .. ")", mailTab.text)
        local half = math.floor(bought / 2)
        for i = 1, half do step(w, "take mail " .. i, function() w:takeMail(1) end) end
        assert.are.equal("Mail (" .. (bought - half) .. ")", mailTab.text)
        assert.are.equal(half, pieces(w), "the Disenchant panel's pieces")
        step(w, "Ledger: Pending subtab", function() subtab(w, "SalvagerLedgerFrame", "Pending") end)
        local pend = w:find("SalvagerLedgerFrame", "subtab", "Pending")
        assert.is_truthy(tostring(pend.text):find("(" .. bought .. ")", 1, true), tostring(pend.text))
        step(w, "take the rest of the mail", function() w:takeAllMail() end)
        assert.are.equal(bought, pieces(w))
    end)

    it("disenchants every piece with the panel's button", function()
        local n = pieces(w)
        assert.is_true(n > 0)
        local des = #ns.db.ledger.disenchants
        if not (_G.SalvagerDisenchantFrame and _G.SalvagerDisenchantFrame:IsShown()) then
            step(w, "open the Disenchant panel (mini panel)", function() w:click(w:find("SalvagerMiniFrame", "button", "Disenchant")) end)
        end
        local button = _G.SalvagerDisenchantButton
        for i = 1, n do
            assert.is_true(button:IsEnabled(), "the Disenchant button is off with " .. pieces(w) .. " pieces: "
                .. tostring(button.reason))
            step(w, "click Disenchant (" .. i .. ")", function() w:click(button) end)
        end
        assert.are.equal(0, pieces(w))
        assert.are.equal(des + n, #ns.db.ledger.disenchants)
        assert.is_false(button:IsEnabled())
        assert.is_string(button.reason)
    end)

    it("posts a material from the Materials tab: the Post window, its Post button, the auction", function()
        step(w, "main window: Materials tab", function() tab(w, "SalvagerFrame", "Materials") end)
        local row
        for _, r in ipairs(ns.UI.rows) do
            if r:IsVisible() and r.buy:IsVisible() and r.buy:IsEnabled() and r.item and r.item.post then row = r break end
        end
        assert.is_table(row, "no material row with Post on")
        step(w, "click Post on " .. P.label(row), function() w:click(row.buy) end)
        w:run(1)
        local d = _G.SalvagerPostFrame
        assert.is_true(d and d:IsShown(), "the Post window did not open")
        local owned = #w.env.ah.owned
        -- (Its main button says Confirm where the price is under the market's: the game asks for a second click.)
        local post = w:find(d, "button", "Post") or w:find(d, "button", "Confirm")
        step(w, "click " .. P.label(post) .. " in the Post window", function() w:click(post) end)
        w:run(1)
        if d:IsShown() and w:find(d, "button", "Confirm") then
            step(w, "click Confirm", function() w:click(w:find(d, "button", "Confirm")) end)
            w:run(1)
        end
        assert.are.equal(owned + 1, #w.env.ah.owned, "no auction made")
        assert.is_false(d:IsShown(), "the Post window stays open after the auction is made")
        step(w, "main window: Gear tab", function() tab(w, "SalvagerFrame", "Gear") end)
    end)

    it("a sale comes in: its mail, the money taken; the sale is in the ledger", function()
        local sales = #ns.db.ledger.sales
        step(w, "an auction sells", function() assert.are.equal(1, w:sell(1)) end)
        local money = w.env.money
        step(w, "take the sale's money", function() w:takeAllMail() end)
        assert.is_true(w.env.money > money)
        assert.are.equal(sales + 1, #ns.db.ledger.sales)
        step(w, "Ledger: Sales tab", function() tab(w, "SalvagerLedgerFrame", "Sales") end)
        step(w, "Reports (mini panel)", function() w:click(w:find("SalvagerMiniFrame", "button", "Reports")) end)
        step(w, "Reports: Gold tab", function() tab(w, "SalvagerReportsFrame", "Gold") end)
        local problems = w:check({ layout = true })
        fail(w, problems, "after the session")
    end)
end)

-- The mini panel's buttons and the window each one opens.
local PANEL = { { "Ledger", "SalvagerLedgerFrame" }, { "Materials", "SalvagerMaterialsFrame" },
    { "Limits", "SalvagerLimitsFrame" }, { "Reports", "SalvagerReportsFrame" }, { "Charts", "SalvagerMarketFrame" },
    { "Log", "SalvagerLogFrame" }, { "Options", "SalvagerOptionsFrame" }, { "Disenchant", "SalvagerDisenchantFrame" } }

local function isShown(name) local f = rawget(_G, name) return f ~= nil and f:IsShown() end

--- What happens around the player for a while: the bags, the ledger, the money, time.
local function life(w)
    w:bagsChanged()
    w.ns.Fire("SALVAGER_LEDGER")
    w:fire("PLAYER_MONEY")
    w:fire("MAIL_INBOX_UPDATE")
    w:run(2)
end

local function panelButton(w, label)
    if not isShown("SalvagerMiniFrame") then w.ns.MiniPanel.Show() end
    local b = w:find("SalvagerMiniFrame", "button", label)
    assert(b, "no mini panel button " .. label)
    return b
end

describe("Journey d: every window opens and closes as the player says, and stays as he left it", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 31 })
        ns = w.ns
        step(w, "Scan once: Gear", function() scanOnce(w) end)
        -- Bought gear in the bags (the Disenchant panel has pieces).
        for i = 1, 3 do
            local row = buyRows(w)[1]
            if row then step(w, "click Buy", function() w:click(row.buy) end) w:settle(10) end
        end
        w:deliver()
        w:takeAllMail()
        assert.is_true(pieces(w) > 0)
    end)

    it("opens each from the mini panel; X, Escape and its button close it; it stays closed", function()
        for _, x in ipairs(PANEL) do
            local label, name = x[1], x[2]
            local function open(how)
                if not isShown(name) then
                    step(w, "mini panel: " .. label .. " (" .. how .. ")", function() w:click(panelButton(w, label)) end)
                end
                assert.is_true(isShown(name), label .. " did not open (" .. how .. ")")
            end
            open("first")
            step(w, label .. ": X", function() w:closeX(_G[name]) end)
            assert.is_false(isShown(name), label .. ": X did not close it")
            life(w)
            assert.is_false(isShown(name), label .. ": opened again by itself after X")
            open("after X")
            step(w, "Escape", function() w:escape() end)
            if label ~= "Disenchant" or true then
                assert.is_false(isShown(name), label .. ": Escape did not close it")
            end
            life(w)
            assert.is_false(isShown(name), label .. ": opened again by itself after Escape")
            open("after Escape")
            step(w, "mini panel: " .. label .. " again", function() w:click(panelButton(w, label)) end)
            assert.is_false(isShown(name), label .. ": its button did not close it")
            life(w)
            assert.is_false(isShown(name), label .. ": opened again by itself after its button closed it")
        end
    end)

    it("the main window's X closes the windows it opened, not the mini panel's; they come back with it", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        -- One from the main window (a slash command while it shows), one from the mini panel.
        step(w, "/salv ledger", function() SlashCmdList.SALVAGER("ledger") end)
        step(w, "mini panel: Log", function() w:click(panelButton(w, "Log")) end)
        assert.is_true(isShown("SalvagerLedgerFrame") and isShown("SalvagerLogFrame"))
        step(w, "main window: X", function() w:closeX(_G.SalvagerFrame) end)
        assert.is_false(isShown("SalvagerFrame"))
        assert.is_false(isShown("SalvagerLedgerFrame"), "the Ledger the main window opened stays")
        assert.is_true(isShown("SalvagerLogFrame"), "the Log from the mini panel closed with the main window")
        assert.is_true(isShown("SalvagerMiniFrame"), "the mini panel closed with the main window")
        step(w, "mini panel: Salvager", function() w:click(panelButton(w, "Salvager")) end)
        assert.is_true(isShown("SalvagerFrame"))
        assert.is_true(isShown("SalvagerLedgerFrame"), "the Ledger did not come back with the main window")
        step(w, "Log: X", function() w:closeX(_G.SalvagerLogFrame) end)
        step(w, "Ledger: X", function() w:closeX(_G.SalvagerLedgerFrame) end)
    end)

    it("the minimap button: a click opens and closes the main window, Shift + click the mini panel", function()
        local b = _G.SalvagerMinimapButton
        assert.is_table(b, "no minimap button")
        local was = isShown("SalvagerFrame")
        step(w, "minimap button: click", function() w:click(b, "LeftButton") end)
        assert.are_not.equal(was, isShown("SalvagerFrame"))
        step(w, "minimap button: click", function() w:click(b, "LeftButton") end)
        assert.are.equal(was, isShown("SalvagerFrame"))
        local mini = isShown("SalvagerMiniFrame")
        w.env.shift = true
        step(w, "minimap button: Shift + click", function() w:click(b, "LeftButton") end)
        w.env.shift = false
        assert.are_not.equal(mini, isShown("SalvagerMiniFrame"))
        life(w)
        assert.are_not.equal(mini, isShown("SalvagerMiniFrame"), "the mini panel came back by itself")
        w.env.shift = true
        step(w, "minimap button: Shift + click", function() w:click(b, "LeftButton") end)
        w.env.shift = false
        assert.are.equal(mini, isShown("SalvagerMiniFrame"))
    end)

    it("after a /reload what was open is open, what was closed stays closed, the popped-out list stays out", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        step(w, "mini panel: Reports", function() if not isShown("SalvagerReportsFrame") then w:click(panelButton(w, "Reports")) end end)
        step(w, "mini panel: Materials (pop out)", function() if not isShown("SalvagerMaterialsFrame") then w:click(panelButton(w, "Materials")) end end)
        step(w, "mini panel: Disenchant", function() if not isShown("SalvagerDisenchantFrame") then w:click(panelButton(w, "Disenchant")) end end)
        step(w, "Disenchant: X (pieces in the bags: dismissed)", function() w:closeX(_G.SalvagerDisenchantFrame) end)
        step(w, "mini panel: Log", function() if not isShown("SalvagerLogFrame") then w:click(panelButton(w, "Log")) end end)
        step(w, "Log: X", function() w:closeX(_G.SalvagerLogFrame) end)
        local before = w:shown()
        local was = {}
        for name in pairs(before) do was[#was + 1] = name end
        table.sort(was)
        step(w, "/reload", function() w:reload() end)
        step(w, "open the auction house", function() w:openAH(true) end)
        life(w)
        local now = {}
        for name in pairs(w:shown()) do now[#now + 1] = name end
        table.sort(now)
        assert.are.equal(table.concat(was, ", "), table.concat(now, ", "), "the windows on show before and after the /reload")
        assert.is_true(w.ns.Materials.IsPoppedOut(), "the materials list is back in the main window")
        assert.is_false(isShown("SalvagerDisenchantFrame"), "the dismissed Disenchant panel opened after the /reload")
    end)
end)

describe("Journey e: away from the auction house every window opens; what needs it is off, with the reason", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 41 })
        ns = w.ns
        step(w, "Scan once: Gear", function() scanOnce(w) end)
        local row = buyRows(w)[1]
        step(w, "click Buy", function() w:click(row.buy) end)
        w:settle(10)
        step(w, "close the auction house", function() w:closeAH() end)
    end)

    it("opens every window, tab and subtab; no Lua error, nothing sent to the auction house", function()
        local sent = #w.env.ah.sent
        step(w, "mini panel: Salvager", function() w:click(panelButton(w, "Salvager")) end)
        local wins = { { "Salvager", "SalvagerFrame" } }
        for _, x in ipairs(PANEL) do wins[#wins + 1] = x end
        for _, x in ipairs(wins) do
            if not isShown(x[2]) then step(w, "mini panel: " .. x[1], function() w:click(panelButton(w, x[1])) end) end
            assert.is_true(isShown(x[2]), x[1] .. " did not open away from the auction house")
            local win = _G[x[2]]
            for _, t in ipairs(w:walk(win, function(r) return rawget(r, "uiKind") == "tab" and r:IsVisible() end)) do
                step(w, x[1] .. ": tab " .. P.label(t), function() w:click(t) end)
                for _, st in ipairs(w:walk(win, function(r) return rawget(r, "uiKind") == "subtab" and r:IsVisible() end)) do
                    step(w, x[1] .. ": subtab " .. P.label(st), function() w:click(st) end)
                end
            end
            fail(w, w:check({ layout = true }), x[1] .. " away from the auction house")
        end
        assert.are.equal(sent, #w.env.ah.sent, "a request went to the closed auction house")
    end)

    it("every action that needs the auction house is off, with the reason", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        tab(w, "SalvagerFrame", "Gear")
        local need = { ns.UI.playButton, ns.UI.buyTop }
        for _, b in ipairs(ns.UI.scanButtons) do need[#need + 1] = b end
        for _, row in ipairs(ns.UI.rows) do if row:IsVisible() and row.buy:IsVisible() then need[#need + 1] = row.buy end end
        local bad = {}
        for _, b in ipairs(need) do
            if b:IsVisible() and (b:IsEnabled() or not rawget(b, "reason")) then
                bad[#bad + 1] = P.label(b) .. (b:IsEnabled() and " is on" or " is off with no reason")
            end
        end
        tab(w, "SalvagerFrame", "Materials")
        for _, row in ipairs(ns.UI.rows) do
            if row:IsVisible() and row.buy:IsVisible() and (row.buy:IsEnabled() or not rawget(row.buy, "reason")) then
                bad[#bad + 1] = "Materials: " .. P.label(row) .. "'s " .. P.label(row.buy)
                    .. (row.buy:IsEnabled() and " is on" or " is off with no reason")
            end
        end
        tab(w, "SalvagerFrame", "Gear")
        -- The Ledger's undercut buttons.
        if not isShown("SalvagerLedgerFrame") then w:click(panelButton(w, "Ledger")) end
        tab(w, "SalvagerLedgerFrame", "Sales")
        for _, label in ipairs({ "Check undercuts", "Cancel undercut" }) do
            local b = w:find("SalvagerLedgerFrame", "button", label)
            if b and (b:IsEnabled() or not rawget(b, "reason")) then
                bad[#bad + 1] = "Ledger: " .. label .. (b:IsEnabled() and " is on" or " is off with no reason")
            end
        end
        -- A click on each one does nothing and prints no error.
        local chat = #w.env.chat
        for _, b in ipairs(need) do if b:IsVisible() then w:click(b) end end
        for i = chat + 1, #w.env.chat do bad[#bad + 1] = "a click printed: " .. w.env.chat[i] end
        assert.are.equal("", table.concat(bad, "\n"))
    end)
end)

describe("Journey f: a brand-new SalvagerDB, then the first scan, purchase, disenchant and sale", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 51, fresh = true })
        ns = w.ns
    end)

    local function everyView(where)
        local wins = { { "Salvager", "SalvagerFrame" } }
        for _, x in ipairs(PANEL) do wins[#wins + 1] = x end
        for _, x in ipairs(wins) do
            if not isShown(x[2]) then step(w, "mini panel: " .. x[1], function() w:click(panelButton(w, x[1])) end) end
            assert.is_true(isShown(x[2]), x[1] .. " did not open (" .. where .. ")")
            local win = _G[x[2]]
            for _, t in ipairs(w:walk(win, function(r) return rawget(r, "uiKind") == "tab" and r:IsVisible() end)) do
                step(w, x[1] .. ": tab " .. P.label(t), function() w:click(t) end)
                for _, st in ipairs(w:walk(win, function(r) return rawget(r, "uiKind") == "subtab" and r:IsVisible() end)) do
                    step(w, x[1] .. ": subtab " .. P.label(st), function() w:click(st) end)
                end
            end
            fail(w, w:check({ layout = true }), x[1] .. " (" .. where .. ")")
            if x[2] ~= "SalvagerFrame" and isShown(x[2]) then w:closeX(win) end
        end
    end

    it("opens every window and view with nothing in it: no error, no cut text", function()
        assert.are.same({}, ns.db.prices)
        everyView("a new SalvagerDB")
    end)

    it("the first material scan, the first gear scan, purchase, disenchant, post and sale", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        tab(w, "SalvagerFrame", "Gear")
        step(w, "Scan once: Materials", function() w:click(w:find("SalvagerFrame", "button", "Materials")) end)
        assert.is_true(w:settle(120), "the material scan did not end")
        assert.is_not_nil(next(ns.db.prices), "no material priced")
        w:makeHouse(120)
        step(w, "Scan once: Gear", function() scanOnce(w) end)
        assert.is_true(#ns.Scanner.deals > 0, "no deal after the first scan")
        local row = buyRows(w)[1]
        step(w, "the first Buy", function() w:click(row.buy) end)
        w:settle(10)
        assert.are.equal(1, purchases(w))
        w:deliver()
        w:takeAllMail()
        assert.are.equal(1, pieces(w))
        if not isShown("SalvagerDisenchantFrame") then w:click(panelButton(w, "Disenchant")) end
        step(w, "the first Disenchant", function() w:click(_G.SalvagerDisenchantButton) end)
        assert.are.equal(1, #ns.db.ledger.disenchants)
        local mat
        for id, st in pairs(ns.db.ledger.stock) do if (st.qty or 0) > 0 then mat = id end end
        assert.is_number(mat, "no stock after the disenchant")
        step(w, "post it", function() assert.is_true(ns.Post.Send(mat, 1, 99999, 1)) end)
        w:run(1)
        step(w, "it sells", function() assert.are.equal(1, w:sell(1)) end)
        w:takeAllMail()
        assert.are.equal(1, #ns.db.ledger.sales)
        everyView("after the first sale")
    end)
end)
