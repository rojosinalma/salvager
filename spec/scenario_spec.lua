-- Scripted player journeys (the user, 2026-11-28: "run scenarios and test for stupid bugs"): a realistic world (an
-- auction house with 200+ listings over the bands and qualities, a material market with history, a ledger of a few
-- days of trading, mail, bags), played through real clicks on the stand-in (spec/player.lua): each journey checks what
-- a player expects to see next, and after every step the invariants (no Lua error, no layout self-check line, the
-- books balanced, one sort arrow per table, the main window as wide as its view). A bug found here and not fixed yet
-- is `pending("BUG-nn: ...")` with its repro; the list is .agents/handoff/bugs-found.md (main tree). "KNOWN: ..." is
-- a bug another stream works on already (the request layer: Scanner.lua, Live.lua, Queue.lua).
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

-- The settings block's text boxes on show (the Armor subtab, SDD 163), in their order: Show top, item level from, to,
-- min price (g, s, c), max price (g, s, c), min profit (g, s, c), min return.
local function settingsBoxes(w)
    local box = w:find("SalvagerFrame", "settings")
    local out = w:walk(box, function(x) return x.kind == "EditBox" and x:IsVisible() end)
    assert.are.equal(13, #out, "the settings block's text boxes")
    return { top = out[1], from = out[2], to = out[3], minG = out[4], minS = out[5], minC = out[6], capG = out[7],
        capS = out[8], capC = out[9], profitG = out[10], profitS = out[11], profitC = out[12], ret = out[13] }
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

--- Play's list after enough rounds to look at every target again (a round looks at LOOKS_PER_ROUND of them), against
--- the list a fresh scan gives (Stop, Scan once: Gear): the same auctions.
local function playVsFresh(w, where)
    local ns = w.ns
    local rounds = math.ceil(math.max(1, ns.Live.targets or 1) / ns.Live.LOOKS_PER_ROUND) + 1
    assert.is_true(w:rounds(rounds, 400), where .. ": Play's rounds did not end")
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
    local function cut(t) return table.concat(t, ", ", 1, math.min(#t, 4)) .. (#t > 4 and (" ... (" .. #t .. ")") or "") end
    return string.format("%d vs %d auctions; only in the first: %s; only in the second: %s", #a, #b, cut(onlyA), cut(onlyB))
end

--- Gear (not auctions) in a list of auction IDs.
local function gearCount(w, list)
    local k, n = {}, 0
    for _, id in ipairs(list) do
        local g = w.byAuction[id] and w.byAuction[id].gear
        if g and not k[g.id] then k[g.id], n = true, n + 1 end
    end
    return n
end

------------------------------------------------------------------ a. the scan settings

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
        return fresh, diff(w, played, fresh), played
    end
    -- Tighten, then loosen: back at the start's setting, the start's list (a hard rule); Play's list against a fresh
    -- scan's after the tighter one.
    local function roundTrip(name, tighten, loosen, bug)
        local _, d1 = change(tighten[1], tighten[2], true)
        local back, d2 = change(loosen[1], loosen[2])
        assert.are.equal("", diff(w, back, base), name .. ": back at the start's setting, against the start's list")
        assert.are.equal("", d2, name .. ": Play's list back at the start's setting, against a fresh scan's")
        if d1 ~= "" then
            pending((bug or "BUG-01") .. ": " .. name .. ": Play keeps the rows a stricter setting leaves out (Play's "
                .. "list first): " .. d1:sub(1, 240))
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
    it("quality off, then on: the deals come back", function()
        roundTrip("quality", { "Quality: untick Rare", function() dropdown(w, "Armor quality", { "Rare" }) end },
            { "Quality: tick Rare", function() dropdown(w, "Armor quality", { "Rare" }) end })
    end)
    it("min price up, then off: the deals come back", function()
        roundTrip("min price", { "type min price 1g", function() money(w, boxes.minG, boxes.minS, boxes.minC, 10000) end },
            { "type min price 0", function() money(w, boxes.minG, boxes.minS, boxes.minC, 0) end })
    end)
    -- Repro BUG-01: Play; Bands: untick 26-30 and 31-35 (or Gear: untick Weapons, or item level 20 to 40); wait for
    -- Play's next rounds: the Gear list still holds the gear of the bands (the type, the levels) left out. A fresh scan
    -- (Stop, Scan once: Gear) does not.
    it("bands off, then on: the deals come back", function()
        roundTrip("bands", { "Bands: untick 26-30 and 31-35", function() dropdown(w, "Armor bands", { "26-30", "31-35" }) end },
            { "Bands: tick 26-30 and 31-35", function() dropdown(w, "Armor bands", { "26-30", "31-35" }) end })
    end)
    it("gear type off, then on: the deals come back", function()
        local function weapons(text)
            return { text, function()
                w:click(w:find("SalvagerFrame", "subtab", "Weapons"))
                w:click(w:find("SalvagerFrame", "check", "Scan weapons"))
                w:click(w:find("SalvagerFrame", "subtab", "Armor"))
            end }
        end
        roundTrip("gear type", weapons("Weapons: untick Scan weapons"), weapons("Weapons: tick Scan weapons"))
    end)
    it("item level range in, then out: the deals come back", function()
        roundTrip("item level range", { "type item level 20 to 40", function() w:type(boxes.from, "20") w:type(boxes.to, "40") end },
            { "type item level 0 to 0", function() w:type(boxes.from, "0") w:type(boxes.to, "0") end })
    end)
    it("the Arcane Salvager box on, then off: the deals are a fresh scan's each time", function()
        local box = w:find("SalvagerFrame", "check", "Arcane Salvager")
        assert.is_table(box)
        local on = box:GetChecked()
        local _, d1 = change("click Arcane Salvager", function() w:click(box) end)
        assert.are_not.equal(on, box:GetChecked())
        local back, d2 = change("click Arcane Salvager again", function() w:click(box) end)
        assert.are.equal("", diff(w, back, base))
        if d1 ~= "" or d2 ~= "" then
            pending("BUG-01: the Arcane Salvager box: " .. (d1 ~= "" and d1 or d2):sub(1, 240))
        end
    end)
    -- Repro BUG-02: Show top 20; Play; wait three Live rounds: the Gear list holds more than 20 gear (each round adds
    -- the best 20 of its own looks); Stop, Scan once: Gear: 20.
    it("Show top down, then up: the deals come back", function()
        roundTrip("Show top", { "type Show top 5", function() w:type(boxes.top, "5") end },
            { "type Show top 100", function() w:type(boxes.top, "100") end }, "BUG-02")
    end)
    it("Play's list holds at most Show top gear, as a fresh scan's does (its help: 'the Scan List holds at most this many')", function()
        step(w, "type Show top 20", function() w:type(boxes.top, "20") end)
        local played, fresh = playVsFresh(w, "Show top 20")
        step(w, "type Show top 100", function() w:type(boxes.top, "100") end)
        w:rounds(1, 200)
        assert.is_true(gearCount(w, fresh) <= 20)
        assert.is_true(gearCount(w, played) <= 20, string.format("BUG-02: Play's Live list holds more gear than Show "
            .. "top (%d gear at Show top 20; a fresh scan %d)", gearCount(w, played), gearCount(w, fresh)))
    end)
    -- Repro BUG-03: Play; while a Live round searches its gear, type min profit 5g; the round's searches still list
    -- the auctions under the old limit (the limit is the one of the look): the Gear list shows deals of less than 5g
    -- profit, and Buy Top buys them.
    it("a stricter setting during a Live round: the round's searches use it (no row over its new limit)", function()
        assert.is_true(w:settle(200))
        assert.is_true(w:rounds(1, 200))
        for _ = 1, 1500 do
            if ns.Scanner.state == "searching" then break end
            w:run(0.1)
        end
        assert.are.equal("searching", ns.Scanner.state)
        step(w, "type min profit 5g during a Live round", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 50000) end)
        -- Right after the round: every row of the Gear list is a deal under the new setting.
        for _ = 1, 400 do if ns.Scanner.state == "idle" then break end w:run(0.1) end
        local under = 0
        for _, d in ipairs(ns.Scanner.deals) do if d.profit < 50000 then under = under + 1 end end
        step(w, "type min profit 0", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 0) end)
        w:settle(200)
        if under > 0 then
            pending(string.format("BUG-03: a setting changed during a Live round is not used by that round's searches: "
                .. "%d rows of less than 5g profit in the Gear list right after it", under))
        end
    end)
    -- KNOWN (the request layer's stream): a looser filter does not bring the deals back until the next scan.
    it("a looser setting brings the deals back without waiting for a scan (UI.md Actions 4)", function()
        w:click(ns.UI.playButton)
        w:settle(60)
        assert(w:scanOnce())
        local before = w:gearList()
        step(w, "type min profit 5g (Play stopped)", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 50000) end)
        local tight = w:gearList()
        assert.is_true(#tight < #before, "min profit 5g left no deal out")
        step(w, "type min profit 0 (Play stopped)", function() money(w, boxes.profitG, boxes.profitS, boxes.profitC, 0) end)
        local after = w:gearList()
        w:click(ns.UI.playButton)
        if diff(w, after, before) ~= "" then
            pending(string.format("KNOWN: a looser filter does not bring the deals back until the next scan (%d deals, "
                .. "%d at 5g min profit, %d back at 0)", #before, #tight, #after))
        end
    end)
end)

------------------------------------------------------------------ helpers for the other journeys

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

--- Pieces of bought gear in the bags (what the Disenchant panel lists).
local function pieces(w) return #w.ns.DisenchantPanel.Pieces() end

-- The mini panel's buttons and the window each one opens.
local PANEL = { { "Ledger", "SalvagerLedgerFrame" }, { "Materials", "SalvagerMaterialsFrame" },
    { "Salvager", "SalvagerSalvagerPopOut" }, { "Reports", "SalvagerReportsFrame" }, { "Charts", "SalvagerMarketFrame" },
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

--- Opens window `x` ({ label, global name }) from the mini panel (the main window: "Scan").
local function open(w, x)
    if not isShown(x[2]) then step(w, "mini panel: " .. x[1], function() w:click(panelButton(w, x[1])) end) end
    assert.is_true(isShown(x[2]), x[1] .. " did not open")
    return _G[x[2]]
end

local ALL = { { "Scan", "SalvagerFrame" } }
for _, x in ipairs(PANEL) do ALL[#ALL + 1] = x end

--- Every window, tab and subtab, clicked through; the layout check on each view.
local function everyView(w, where, keepOpen)
    for _, x in ipairs(ALL) do
        local win = open(w, x)
        w:eachView(x[2], function(view)
            -- (The self-check's text scan runs once a second per view: each view here gets its own.)
            w:run(1.1)
            fail(w, w:check({ layout = true }), x[1] .. ": " .. view .. " (" .. where .. ")")
        end)
        if not keepOpen and x[2] ~= "SalvagerFrame" and isShown(x[2]) then w:closeX(win) end
    end
end

------------------------------------------------------------------ b. tables

describe("Journey b: sort, click, open, close, tab away and back: what the player set stays", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 61 })
        ns = w.ns
        w:history(4)
        assert(w:scanOnce())
    end)

    it("every table sorts by every column both ways: in order, one arrow, on that column", function()
        local bad, sorted = {}, 0
        for _, x in ipairs(ALL) do
            open(w, x)
            w:eachView(x[2], function(view)
                for _, t in ipairs(w:tables(_G[x[2]])) do
                    local rows = w:rowsOf(t)
                    for _, title in ipairs(w:sortTitles(t)) do
                        for pass = 1, 2 do
                            step(w, string.format("%s %s: click the title %s (%d)", x[1], view, title.title, pass),
                                function() w:clickTitle(title.area) end)
                            local by, desc = w:sortedBy(t)
                            local where = string.format("%s %s, table %s, column %s, click %d", x[1], view,
                                tostring(t.kind == "main" and "main" or t.obj.columns[1][1]), title.title, pass)
                            if by ~= title.col then
                                bad[#bad + 1] = where .. ": sorted by column " .. tostring(by)
                            else
                                local p = P.orderProblem(ns, w:rowsOf(t), title.col, desc)
                                if p then bad[#bad + 1] = where .. ": " .. p end
                                local a = w:arrows(t)
                                if #a ~= 1 or a[1] ~= title.col then
                                    bad[#bad + 1] = where .. ": the arrows are on columns " .. table.concat(a, ",")
                                end
                                sorted = sorted + 1
                            end
                        end
                    end
                    -- (The rows did not change in the clicks: the same count.)
                    if #w:rowsOf(t) ~= #rows then bad[#bad + 1] = x[1] .. " " .. view .. ": the rows changed in a sort click" end
                end
            end)
        end
        assert.is_true(sorted > 100, "columns sorted: " .. sorted)
        assert.are.equal("", table.concat(bad, "\n"))
    end)

    it("a click on a row never re-sorts or reorders its table", function()
        local bad, clicked = {}, 0
        for _, x in ipairs(ALL) do
            open(w, x)
            w:eachView(x[2], function(view)
                for _, t in ipairs(w:tables(_G[x[2]])) do
                    local rowsOnShow = t.kind == "main" and ns.UI.rows or t.obj.rows
                    for k = 1, 3 do
                        local row = rowsOnShow[k]
                        local data = row and row:IsVisible() and (rawget(row, "data") or rawget(row, "item"))
                        -- (A row whose click shows another view, the Sessions' statement of one, SDD 152: not this.)
                        if data and data.open == nil and not data.span and not data.showsView then
                            local before = w:orderText(t)
                            local was = {}
                            for name in pairs(w:shown()) do was[name] = true end
                            step(w, string.format("%s %s: click row %d (%s)", x[1], view, k, P.label(row)), function() w:click(row) end)
                            if w:orderText(t) ~= before then
                                bad[#bad + 1] = string.format("%s %s: a click on row %d (%s) changed the order", x[1], view, k,
                                    P.label(row))
                            end
                            clicked = clicked + 1
                            -- (A row that opens a window: closed again, so the walk goes on where it was.)
                            for name, f in pairs(w:shown()) do if not was[name] then f:Hide() end end
                        end
                    end
                end
            end)
        end
        assert.is_true(clicked > 20, "rows clicked: " .. clicked)
        assert.are.equal("", table.concat(bad, "\n"))
    end)

    it("headings open and close with a click; the state stays over a tab change and a /reload", function()
        local bad, toggled = {}, 0
        local function headings(t)
            local out = {}
            for _, row in ipairs(t.kind == "main" and ns.UI.rows or t.obj.rows) do
                local data = row:IsVisible() and (rawget(row, "data") or rawget(row, "item"))
                if data and data.open ~= nil then out[#out + 1] = { row = row, label = P.label(row), open = data.open } end
            end
            return out
        end
        local seen = {}
        for _, x in ipairs(ALL) do
            open(w, x)
            w:eachView(x[2], function(view)
                for _, t in ipairs(w:tables(_G[x[2]])) do
                    local h = headings(t)[1]
                    if h then
                        step(w, string.format("%s %s: click the heading %s", x[1], view, h.label), function() w:click(h.row) end)
                        local now
                        for _, g in ipairs(headings(t)) do if g.label == h.label then now = g end end
                        if not now or now.open == h.open then
                            bad[#bad + 1] = string.format("%s %s: the heading %s did not %s", x[1], view, h.label,
                                h.open and "close" or "open")
                        else
                            toggled = toggled + 1
                            seen[#seen + 1] = { win = x, view = view, label = h.label, open = now.open }
                        end
                    end
                end
            end)
        end
        assert.is_true(toggled >= 5, "headings toggled: " .. toggled)
        -- After a /reload each heading is as the player left it.
        step(w, "/reload", function() w:reload() end)
        ns = w.ns
        w:openAH(true)
        for _, s in ipairs(seen) do
            open(w, s.win)
            w:eachView(s.win[2], function(view)
                if view ~= s.view then return end
                local found
                for _, t in ipairs(w:tables(_G[s.win[2]])) do
                    for _, g in ipairs(headings(t)) do if g.label == s.label then found = g end end
                end
                if found and found.open ~= s.open then
                    bad[#bad + 1] = string.format("%s %s: the heading %s is %s after a /reload", s.win[1], view, s.label,
                        found.open and "open" or "closed")
                end
            end)
        end
        assert.are.equal("", table.concat(bad, "\n"))
    end)

    -- Repro BUG-06: Reports (mini panel), Materials tab: click the title Got: its sort arrow takes 12 px from the gap
    -- before it (the window keeps its width); click Competition, then Materials: now the window is 12 px wider.
    -- Repro BUG-07: Charts, Materials tab: scroll down; click Bands, then Materials: the list is back at its top (the
    -- main window's Materials tab and Arcane Salvager the same).
    it("a tab away and back: the sort, the scroll, the order and the width stay", function()
        local bad, compared, widths, scrolls = {}, 0, {}, {}
        for _, x in ipairs(ALL) do
            local win = open(w, x)
            local tabs = w:walk(win, function(r) return rawget(r, "uiKind") == "tab" and r:IsVisible() end)
            if #tabs >= 2 then
                for k, t in ipairs(tabs) do
                    local other = tabs[k % #tabs + 1]
                    step(w, x[1] .. ": tab " .. P.label(t), function() w:click(t) end)
                    -- Scroll each table down a step, sort it by its second sortable column.
                    for _, tb in ipairs(w:tables(win)) do
                        local titles = w:sortTitles(tb)
                        if titles[2] then step(w, x[1] .. ": sort by " .. titles[2].title, function() w:clickTitle(titles[2].area) end) end
                        local wheel = tb.obj.scripts.OnMouseWheel
                        if wheel then step(w, x[1] .. ": scroll down", function() wheel(tb.obj, -1) end) end
                    end
                    w:run(0.3)
                    local function state()
                        local out, offsets = {}, {}
                        for _, tb in ipairs(w:tables(win)) do
                            local by, desc = w:sortedBy(tb)
                            out[#out + 1] = string.format("sorted %s %s; %s", tostring(by), tostring(desc), w:orderText(tb, 12))
                            offsets[#offsets + 1] = tostring(tb.kind == "main" and ns.UI.offset or rawget(tb.obj, "offset"))
                        end
                        return table.concat(out, "\n    "), win:GetWidth(), table.concat(offsets, ",")
                    end
                    local before, w0, o0 = state()
                    step(w, x[1] .. ": tab " .. P.label(other), function() w:click(other) end)
                    step(w, x[1] .. ": tab " .. P.label(t) .. " again", function() w:click(t) end)
                    w:run(0.3)
                    local after, w1, o1 = state()
                    local where = string.format("%s: %s and back to %s", x[1], P.label(other), P.label(t))
                    if after ~= before then
                        bad[#bad + 1] = string.format("%s:\n  before %s\n  after  %s", where, before, after)
                    end
                    -- (A window with a chart, fitGrows, keeps a width it grew to until a view change: by design.)
                    if math.abs(w1 - w0) >= 1 and not rawget(win, "fitGrows") then
                        widths[#widths + 1] = string.format("%s: %.0f, then %.0f", where, w0, w1)
                    end
                    if o1 ~= o0 then scrolls[#scrolls + 1] = string.format("%s: offset %s, then %s", where, o0, o1) end
                    compared = compared + 1
                end
            end
        end
        assert.is_true(compared >= 8, "tabs compared: " .. compared)
        assert.are.equal("", table.concat(bad, "\n"))
        local found = {}
        if #widths > 0 then found[#found + 1] = "BUG-06: the window's width is not the same after a tab away and back "
            .. "(a sort click did not fit it): " .. table.concat(widths, "; ") end
        if #scrolls > 0 then found[#found + 1] = "BUG-07: a tab away and back loses the scroll: " .. table.concat(scrolls, "; ") end
        if #found > 0 then pending(table.concat(found, " || ")) end
    end)
end)

describe("Journey b2: the Charts' chart follows what is picked", function()
    -- Repro BUG-09: Charts (mini panel), Time of day tab (a material picked: its chart with the hours 00:00 .. 21:00
    -- under it); type "zzz" in Search: "Nothing matches", the chart says it is empty, and the hour labels of the chart
    -- before are still on show (chart:Refresh returns before it hides them); a wider list then puts them past the
    -- window's edge (the monkey, seed 101).
    it("an empty chart shows none of the labels of the chart before", function()
        local w = P.world({ seed = 62 })
        w:history(2)
        local win = open(w, { "Charts", "SalvagerMarketFrame" })
        step(w, "Charts: Time of day", function() tab(w, "SalvagerMarketFrame", "Time of day") end)
        local time = w:find(win, "dropdown", "24 hours")
        assert.is_table(time, "no Time list")
        step(w, "Charts: Time: 7 days", function()
            w:click(time)
            for _, c in ipairs(time.checks) do
                if c:IsVisible() and tostring(c.label.text):find("7 days", 1, true) then w:click(c) break end
            end
        end)
        w:run(0.3)
        local function hours()
            local n = 0
            w:walk(win, function(x)
                for _, r in ipairs(x._regions) do
                    if r.kind == "FontString" and r:IsVisible() and tostring(rawget(r, "text") or ""):match("^%d%d:00$") then n = n + 1 end
                end
                return false
            end)
            return n
        end
        assert.is_true(hours() > 0, "the Time of day chart has no hour labels")
        local search = w:walk(win, function(x) return x.kind == "EditBox" end)[1]
        step(w, "Charts: type zzz in Search", function() w:type(search, "zzz") end)
        w:run(0.3)
        local left = hours()
        step(w, "Charts: clear the search", function() w:type(search, "") end)
        if left > 0 then pending("BUG-09: an empty chart keeps the labels of the chart before: " .. left .. " hour labels on show") end
    end)
end)

------------------------------------------------------------------ c. buying, the mail, disenchanting, selling

describe("Journey c: buy, the mail, disenchant, post, the sales; the books balance at every step", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 21 })
        ns = w.ns
        step(w, "Scan once: Gear", function() assert(w:scanOnce()) end)
        assert.is_true(#ns.Scanner.deals > 20, #ns.Scanner.deals .. " deals")
    end)
    teardown(function() if ns then ns.Scanner.Stop() end end)

    it("buys one row with its Buy button", function()
        local rows = w:buyRows()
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
        assert.is_true(ns.UI.buyTop:IsEnabled() or ns.UI.buyTop.reason ~= nil)
    end)

    it("a purchase that fails (sold): its row goes, a chat line says so, nothing is booked", function()
        w:settle(10)
        local row = w:buyRows()[1]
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

    it("a busy auction house: Buy stays on; a click sends nothing and settles; on again when ready, that click buys "
        .. "(SDD 145)", function()
        w:settle(10)
        w.busy = true
        w.env.ah.ready = false
        w:run(0.3)
        local on
        for _, r in ipairs(ns.UI.rows) do
            if r:IsVisible() and r.buy:IsVisible() and r.item and r.item.deal then on = r break end
        end
        assert.is_table(on)
        assert.is_true(on.buy:IsEnabled(), "Buy is off while a request holds the auction house")
        local bids = #w.env.ah.bids
        step(w, "click Buy while busy", function() w:click(on.buy) end)
        assert.are.equal(bids, #w.env.ah.bids, "a purchase went out into the busy auction house")
        assert.is_false(on.buy:IsEnabled(), "the click did not settle")
        w.busy = false
        w:run(1)
        assert.is_true(on.buy:IsEnabled(), "Buy did not light again")
        local before = purchases(w)
        step(w, "click Buy again", function() w:click(on.buy) end)
        w:run(1)
        assert.are.equal(before + 1, purchases(w))
    end)

    -- The player clicks Buy Top the moment it is lit; a lit click that sends nothing is a lost click. Up to three
    -- tries; returns the clicks lost and why it never lit.
    local function buyTopWhenLit(where)
        local lost = 0
        for _ = 1, 3 do
            local bids = #w.env.ah.bids
            local lit
            step(w, "point at Buy Top and click it when lit, " .. where, function() lit = w:clickWhenOn(ns.UI.buyTop, 5) end)
            if not lit then return lost, "Buy Top did not light in 5 s (" .. tostring(rawget(ns.UI.buyTop, "reason")) .. ")" end
            if #w.env.ah.bids > bids then return lost end
            lost = lost + 1
            w:run(0.3)
        end
        return lost, "three lit clicks sent nothing"
    end

    -- Repro BUG-04: Scan once: Gear; while it checks the gear (its searches back to back, Show top 60: about 40 s),
    -- point at Buy Top: it stays "..." ("The auction house is answering a request of the scan"), each row's Buy is
    -- off too, until the scan ends. The queue sends its next search on the ready event, before any click can come.
    it("buys during a Live round and during a full scan: the click goes out at once", function()
        local lost = 0
        step(w, "click Play", function() w:click(ns.UI.playButton) end)
        assert.is_true(w:rounds(1, 200))
        for _ = 1, 1500 do
            if ns.Scanner.state == "looking" and #ns.Scanner.deals > 0 then break end
            w:run(0.1)
        end
        assert.are.equal("looking", ns.Scanner.state)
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
            if ns.Scanner.state == "checking" and #ns.Scanner.deals > 0 then break end
            w:run(0.1)
        end
        assert.are.equal("checking", ns.Scanner.state)
        local l2, off2 = buyTopWhenLit("during a full scan")
        lost = lost + l2
        w:settle(200)
        -- (A click in the moment the scan's request holds the lock sends nothing and settles; the next one buys,
        -- SDD 145b: at most one such click per try.)
        print(string.format("\nscenario: %d lit Buy Top clicks sent nothing (a busy or stale moment) in 2 tries", lost))
        assert.is_true(lost <= 4, lost .. " lit Buy Top clicks sent nothing")
        -- Repro BUG-12 (0.4.8's gate, a regression of 0.4.4): Play; wait one Live round; while the next round looks
        -- and searches, point at Buy Top: it stays "..." for the whole round (about 40 s with 45 gear to search).
        -- Each tick: the answer comes (0.3 s), the lock stays shut 0.7 s, AUCTION_HOUSE_THROTTLED_SYSTEM_READY,
        -- and Queue's pump sends the next look or search in that same event, so the lock is never open on a frame
        -- where a click can come (Scanner.BuyBusy is never nil).
        -- (Fixed by the gate's click window and the round's search of Buy Top's gear after a look, SDD 137k.)
        assert.is_nil(off1, "BUG-12: no Buy can be clicked during a Live round: " .. tostring(off1))
        assert.is_nil(off2, "BUG-04: no Buy can be clicked while a full scan checks the gear: " .. tostring(off2))
    end)

    it("the mail arrives: Mail and Pending count it, the Disenchant panel shows what was picked up", function()
        local bought = #w.mailQueue
        assert.is_true(bought >= 3, bought .. " purchases")
        step(w, "the mail arrives", function() w:deliver() end)
        step(w, "open the Ledger (mini panel)", function() w:click(panelButton(w, "Ledger")) end)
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
        if not isShown("SalvagerDisenchantFrame") then
            step(w, "open the Disenchant panel (mini panel)", function() w:click(panelButton(w, "Disenchant")) end)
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

    -- (0.4.7: the Materials tab's Post became AH; 0.4.14: it says Sell and opens the Auction window's Sell tab, SDD 132g.)
    it("posts a material from the Materials tab: Sell, the Auction window's Sell tab, its Post button, the auction", function()
        step(w, "main window: Materials tab", function() tab(w, "SalvagerFrame", "Materials") end)
        local row
        for _, r in ipairs(ns.UI.rows) do
            if r:IsVisible() and r.buy:IsVisible() and r.buy:IsEnabled() and r.item and r.item.ah
                and ns.Auction.CanSell(r.item.itemID) and ns.Post.BagCount(r.item.itemID) > 0 then
                row = r
                break
            end
        end
        assert.is_table(row, "no material row held in the bags with Sell on")
        assert.are.equal("Sell", row.buy:GetText())
        step(w, "click Sell on " .. P.label(row), function() w:click(row.buy) end)
        w:run(1)
        local d = _G.SalvagerAuctionFrame
        assert.is_true(d and d:IsShown(), "the Auction window did not open")
        assert.are.equal("sell", ns.Auction.tab, "Sell opened the Auction window on another tab")
        local owned = #w.env.ah.owned
        -- (Its main button says Confirm where the price is under the market's: the game asks for a second click.)
        local post = w:find(d, "button", "Post") or w:find(d, "button", "Confirm")
        assert.is_table(post, "no Post button on the Sell tab")
        assert.is_true(post:IsEnabled(), "Post is off: " .. tostring(rawget(post, "reason")))
        step(w, "click " .. P.label(post) .. " on the Sell tab", function() w:click(post) end)
        w:run(1)
        if d:IsShown() and w:find(d, "button", "Confirm") then
            step(w, "click Confirm", function() w:click(w:find(d, "button", "Confirm")) end)
            w:run(1)
        end
        assert.are.equal(owned + 1, #w.env.ah.owned, "no auction made")
        assert.is_false(d:IsShown(), "the Auction window stays open after the auction is made")
        step(w, "main window: Scan tab", function() tab(w, "SalvagerFrame", "Scan") end)
    end)

    it("a sale comes in: its mail, the money taken; the sale is in the ledger and the statement", function()
        local sales = #ns.db.ledger.sales
        step(w, "an auction sells", function() assert.are.equal(1, w:sell(1)) end)
        local cash = w.env.money
        step(w, "take the sale's money", function() w:takeAllMail() end)
        assert.is_true(w.env.money > cash)
        assert.are.equal(sales + 1, #ns.db.ledger.sales)
        step(w, "Ledger: Sales tab", function() tab(w, "SalvagerLedgerFrame", "Sales") end)
        step(w, "Reports (mini panel)", function() w:click(panelButton(w, "Reports")) end)
        step(w, "Reports: Gold tab", function() tab(w, "SalvagerReportsFrame", "Gold") end)
        fail(w, w:check({ layout = true }), "after the session")
    end)
end)

describe("Journey c2: a Scan once button clicked while a scan runs", function()
    -- Repro BUG-11: Scan once: Gear; while it runs, click Both (or Materials during a material scan, or Gear again):
    -- the button is on, the click does nothing and says nothing (ns.ScanBoth, Prices.Scan, Scanner.Scan return when
    -- busy); the Log has no line for it.
    it("is off with its reason, or its click is taken (it runs next, and says so)", function()
        local w = P.world({ seed = 23 })
        local ns = w.ns
        ns.UI.Show()
        tab(w, "SalvagerFrame", "Scan")
        step(w, "Scan once: Gear", function() w:click(w:find("SalvagerFrame", "button", "Gear")) end)
        w:run(1)
        assert.are_not.equal("idle", ns.Scanner.state)
        local lost = {}
        for _, label in ipairs({ "Both", "Materials", "Gear" }) do
            local b = w:find("SalvagerFrame", "button", label)
            local log, chat, sent = #ns.db.log, #w.env.chat, #w.env.ah.sent
            if b:IsEnabled() then
                step(w, "click " .. label .. " while the gear scan runs", function() w:click(b) end)
                local said = #ns.db.log > log or #w.env.chat > chat
                if not said and ns.scanBothPending ~= true and #w.env.ah.sent == sent then lost[#lost + 1] = label end
            elseif not rawget(b, "reason") then
                lost[#lost + 1] = label .. " (off with no reason)"
            end
        end
        assert.is_true(w:settle(300))
        assert.are.same({}, lost, "BUG-11: Scan once buttons on during a scan, their click lost")
    end)
end)

------------------------------------------------------------------ d. windows

describe("Journey d: every window opens and closes as the player says, and stays as he left it", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 31 })
        ns = w.ns
        w:history(2)
        -- Bought gear in the bags (the Disenchant panel has pieces).
        w:scanOnce()
        for _ = 1, 3 do
            local row = w:buyRows()[1]
            if row then step(w, "click Buy", function() w:click(row.buy) end) w:settle(10) end
        end
        w:deliver()
        w:takeAllMail()
        assert.is_true(pieces(w) > 0)
    end)

    it("opens each from the mini panel; X, Escape and its button close it; it stays closed", function()
        for _, x in ipairs(PANEL) do
            local label, name = x[1], x[2]
            local function show(how)
                if not isShown(name) then
                    step(w, "mini panel: " .. label .. " (" .. how .. ")", function() w:click(panelButton(w, label)) end)
                end
                assert.is_true(isShown(name), label .. " did not open (" .. how .. ")")
            end
            show("first")
            step(w, label .. ": X", function() w:closeX(_G[name]) end)
            assert.is_false(isShown(name), label .. ": X did not close it")
            life(w)
            assert.is_false(isShown(name), label .. ": opened again by itself after X")
            show("after X")
            step(w, "Escape", function() w:escape() end)
            assert.is_false(isShown(name), label .. ": Escape did not close it")
            life(w)
            assert.is_false(isShown(name), label .. ": opened again by itself after Escape")
            show("after Escape")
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
        step(w, "mini panel: Scan", function() w:click(panelButton(w, "Scan")) end)
        assert.is_true(isShown("SalvagerFrame"))
        assert.is_true(isShown("SalvagerLedgerFrame"), "the Ledger did not come back with the main window")
        step(w, "Log: X", function() w:closeX(_G.SalvagerLogFrame) end)
        step(w, "Ledger: X", function() w:closeX(_G.SalvagerLedgerFrame) end)
    end)

    it("the main window's Minimize hides it alone: the mini panel stays", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        local min = w:find("SalvagerFrame", "minimize")
        assert.is_table(min, "no Minimize button")
        step(w, "main window: Minimize", function() w:click(min) end)
        assert.is_false(isShown("SalvagerFrame"))
        assert.is_true(isShown("SalvagerMiniFrame"))
        step(w, "mini panel: Scan", function() w:click(panelButton(w, "Scan")) end)
        assert.is_true(isShown("SalvagerFrame"))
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
        step(w, "/reload", function() w:reload() end)
        ns = w.ns
        b = _G.SalvagerMinimapButton
        assert.are_not.equal(mini, isShown("SalvagerMiniFrame"), "the mini panel's state did not survive a /reload")
        w:openAH(true)
        assert.are_not.equal(mini, isShown("SalvagerMiniFrame"), "the auction house changed the mini panel's state")
        w.env.shift = true
        step(w, "minimap button: Shift + click", function() w:click(b, "LeftButton") end)
        w.env.shift = false
        assert.are.equal(mini, isShown("SalvagerMiniFrame"))
    end)

    it("after a /reload what was open is open, what was closed stays closed, the popped-out list stays out", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        local function openIt(label, name) if not isShown(name) then w:click(panelButton(w, label)) end end
        step(w, "mini panel: Reports", function() openIt("Reports", "SalvagerReportsFrame") end)
        step(w, "mini panel: Materials (pop out)", function() openIt("Materials", "SalvagerMaterialsFrame") end)
        step(w, "mini panel: Disenchant", function() openIt("Disenchant", "SalvagerDisenchantFrame") end)
        step(w, "Disenchant: X (pieces in the bags: dismissed)", function() w:closeX(_G.SalvagerDisenchantFrame) end)
        step(w, "mini panel: Log", function() openIt("Log", "SalvagerLogFrame") end)
        step(w, "Log: X", function() w:closeX(_G.SalvagerLogFrame) end)
        local was = {}
        for name in pairs(w:shown()) do was[#was + 1] = name end
        table.sort(was)
        step(w, "/reload", function() w:reload() end)
        ns = w.ns
        step(w, "open the auction house", function() w:openAH(true) end)
        life(w)
        local now = {}
        for name in pairs(w:shown()) do now[#now + 1] = name end
        table.sort(now)
        assert.are.equal(table.concat(was, ", "), table.concat(now, ", "), "the windows on show before and after the /reload")
        assert.is_true(ns.Materials.IsPoppedOut(), "the materials list is back in the main window")
        assert.is_false(isShown("SalvagerDisenchantFrame"), "the dismissed Disenchant panel opened after the /reload")
        -- More of the same batch comes: the dismissed panel stays closed (UI.md Layout 11).
        step(w, "one more piece of the batch arrives", function()
            local row = w:buyRows()[1]
            if row then w:click(row.buy) w:settle(10) w:deliver() w:takeAllMail() end
        end)
        life(w)
        assert.is_false(isShown("SalvagerDisenchantFrame"), "the dismissed Disenchant panel opened for the same batch")
    end)

    it("the auction house closes: the windows it showed go; it opens: they come back as they were", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        local was = {}
        for name in pairs(w:shown()) do was[#was + 1] = name end
        table.sort(was)
        step(w, "close the auction house", function() w:closeAH() end)
        step(w, "open the auction house", function() w:openAH(true) end)
        life(w)
        local now = {}
        for name in pairs(w:shown()) do now[#now + 1] = name end
        table.sort(now)
        assert.are.equal(table.concat(was, ", "), table.concat(now, ", "))
    end)
end)

------------------------------------------------------------------ e. away from the auction house

describe("Journey e: away from the auction house every window opens; what needs it is off, with the reason", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 41 })
        ns = w.ns
        w:history(2)
        step(w, "Scan once: Gear", function() w:scanOnce() end)
        local row = w:buyRows()[1]
        step(w, "click Buy", function() w:click(row.buy) end)
        w:settle(10)
        step(w, "close the auction house", function() w:closeAH() end)
    end)

    it("opens every window, tab and subtab; no Lua error, nothing sent to the auction house", function()
        local sent = #w.env.ah.sent
        everyView(w, "away from the auction house")
        assert.are.equal(sent, #w.env.ah.sent, "a request went to the closed auction house")
    end)

    it("every action that needs the auction house is off, with the reason", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        tab(w, "SalvagerFrame", "Scan")
        local need = { ns.UI.playButton, ns.UI.buyTop }
        for _, b in ipairs(ns.UI.scanButtons) do need[#need + 1] = b end
        for _, row in ipairs(ns.UI.rows) do if row:IsVisible() and row.buy:IsVisible() then need[#need + 1] = row.buy end end
        local bad = {}
        local function offWithReason(b, where)
            if b:IsVisible() and (b:IsEnabled() or not rawget(b, "reason")) then
                bad[#bad + 1] = where .. P.label(b) .. (b:IsEnabled() and " is on" or " is off with no reason")
            end
        end
        for _, b in ipairs(need) do offWithReason(b, "") end
        -- The Materials tab's Sell is on away from the auction house by design (0.4.7, SDD 132g): it opens the
        -- Salvager Auction window; the window's own actions are off there, with the reason.
        tab(w, "SalvagerFrame", "Materials")
        local held
        for _, row in ipairs(ns.UI.rows) do
            if row:IsVisible() and row.buy:IsVisible() and row.item and row.item.ah then
                if not rawget(row.buy, "reason") and not row.buy:IsEnabled() then
                    bad[#bad + 1] = "Materials: " .. P.label(row) .. "'s " .. tostring(row.buy:GetText()) .. " is off with no reason"
                end
                if not held and row.buy:IsEnabled() and ns.Post.BagCount(row.item.itemID) > 0 then held = row end
            end
        end
        assert.is_table(held, "no material row held in the bags with Sell on")
        assert.are.equal("Sell", held.buy:GetText())
        local sent = #w.env.ah.sent
        step(w, "click Sell on " .. P.label(held), function() w:click(held.buy) end)
        local a = _G.SalvagerAuctionFrame
        assert.is_true(a and a:IsShown(), "Sell did not open the Auction window away from the auction house")
        assert.are.equal("sell", ns.Auction.tab, "Sell opened the Auction window on another tab")
        local post = w:find(a, "button", "Post") or w:find(a, "button", "Confirm")
        assert.is_table(post, "no Post button on the Sell tab")
        offWithReason(post, "Auction, Sell: ")
        step(w, "Auction window: Buy tab", function() tab(w, a, "Buy") end)
        local buy = w:find(a, "button", "Buy cheapest")
        assert.is_table(buy, "no Buy cheapest button on the Buy tab")
        offWithReason(buy, "Auction, Buy: ")
        local again = w:find(a, "button", "Search")
        if again then offWithReason(again, "Auction, Buy: ") end
        local chat0 = #w.env.chat
        for _, b in ipairs({ post, buy, again }) do if b:IsVisible() then w:click(b) end end
        for i = chat0 + 1, #w.env.chat do bad[#bad + 1] = "a click in the Auction window printed: " .. w.env.chat[i] end
        assert.are.equal(sent, #w.env.ah.sent, "the Auction window sent a request to the closed auction house")
        step(w, "close the Auction window (X)", function() w:closeX(a) end)
        tab(w, "SalvagerFrame", "Arcane Salvager")
        local scan = w:find("SalvagerFrame", "button", "Scan")
        if scan then offWithReason(scan, "Arcane Salvager: ") end
        tab(w, "SalvagerFrame", "Scan")
        if not isShown("SalvagerLedgerFrame") then w:click(panelButton(w, "Ledger")) end
        tab(w, "SalvagerLedgerFrame", "Sales")
        for _, label in ipairs({ "Check undercuts", "Cancel undercut" }) do
            local b = w:find("SalvagerLedgerFrame", "button", label)
            if b then offWithReason(b, "Ledger: ") end
        end
        -- A click on each one does nothing and prints no error.
        local chat = #w.env.chat
        for _, b in ipairs(need) do if b:IsVisible() then w:click(b) end end
        for i = chat + 1, #w.env.chat do bad[#bad + 1] = "a click printed: " .. w.env.chat[i] end
        assert.are.equal("", table.concat(bad, "\n"))
    end)
end)

------------------------------------------------------------------ f. the first run

describe("Journey f: a brand-new SalvagerDB, then the first scan, purchase, disenchant and sale", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 51, fresh = true })
        ns = w.ns
    end)

    it("opens every window and view with nothing in it: no error, no cut text", function()
        assert.are.same({}, ns.db.prices)
        everyView(w, "a new SalvagerDB")
    end)

    it("the first material scan, the first gear scan, purchase, disenchant, post and sale", function()
        if not isShown("SalvagerFrame") then ns.UI.Show() end
        tab(w, "SalvagerFrame", "Scan")
        step(w, "Scan once: Materials", function() w:click(w:find("SalvagerFrame", "button", "Materials")) end)
        assert.is_true(w:settle(120), "the material scan did not end")
        assert.is_not_nil(next(ns.db.prices), "no material priced")
        w:makeHouse(120)
        step(w, "Scan once: Gear", function() assert(w:scanOnce()) end)
        assert.is_true(#ns.Scanner.deals > 0, "no deal after the first scan")
        local row = w:buyRows()[1]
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
        everyView(w, "after the first sale")
    end)
end)

------------------------------------------------------------------ g. extremes

describe("Journey g: extremes: many records, the gold cap, tiny and huge prices, full bags, missing data", function()
    it("500 purchases of one gear in a day: the Ledger, Mail, Pending and the Disenchant panel count them all", function()
        local w = P.world({ seed = 71 })
        local ns = w.ns
        local g = w:addGear(2, ns.Data.CLASS_ARMOR, 25, 900, 1)
        local id = g.id
        local L = ns.db.ledger
        -- (As the addon books each purchase the auction house answered, Scanner.lua: AUCTION_HOUSE_PURCHASE_COMPLETED;
        -- the 500 mails then come.)
        step(w, "500 purchases of one gear", function()
            for i = 1, 500 do
                ns.Ledger.AuctionPurchase(L, id, 900 + i, 1500, w.env.clock - i, w:link(id), { q = 2, cls = 4, ilvl = 25 })
                w.mailQueue[#w.mailQueue + 1] = { sender = "Auction House", subject = "Auction won: " .. g.name,
                    link = w:link(id), invoice = { "buyer", g.name, "Seller", 900 + i, 900 + i, 0, 0, 0, 0, 0, 1 } }
            end
            ns.Fire("SALVAGER_LEDGER")
        end)
        step(w, "the 500 mails arrive", function() w:deliver() end)
        open(w, { "Ledger", "SalvagerLedgerFrame" })
        tab(w, "SalvagerLedgerFrame", "Purchases")
        subtab(w, "SalvagerLedgerFrame", "Mail")
        assert.are.equal("Mail (500)", w:find("SalvagerLedgerFrame", "subtab", "Mail").text)
        local pend = w:find("SalvagerLedgerFrame", "subtab", "Pending")
        assert.is_truthy(tostring(pend.text):find("(500)", 1, true), "Pending: " .. tostring(pend.text))
        -- The bags fill up: the mail stops at the last free slot.
        step(w, "take the mail until the bags are full", function() w:takeAllMail() end)
        local free = 0
        for _, n in pairs(w.env.bagFree) do free = free + n end
        assert.are.equal(0, free)
        assert.is_true(#w.env.inbox > 0)
        assert.are.equal(#w.env.inbox, tonumber(w:find("SalvagerLedgerFrame", "subtab", "Mail").text:match("%((%d+)%)")))
        assert.are.equal(500 - #w.env.inbox, pieces(w))
        everyView(w, "500 purchases")
    end)

    it("5000 log lines: the Log window opens, shows the last ones, and stays bounded", function()
        local w = P.world({ seed = 72 })
        local ns = w.ns
        step(w, "5000 log lines", function()
            for i = 1, 5000 do ns.Log("INFO", "scan", "checked item number " .. i, { n = i }) end
        end)
        local win = open(w, { "Log", "SalvagerLogFrame" })
        w:run(1)
        local t = w:tables(win)[1]
        assert.is_table(t, "the Log window has no table")
        local rows = w:rowsOf(t)
        assert.is_true(#rows > 0)
        local found = false
        for _, d in ipairs(rows) do if tostring(d.cells[#d.cells] or ""):find("number 5000", 1, true) then found = true end end
        assert.is_true(found or rawget(t.obj, "count") > 400, "the last line is not in the Log window")
        assert.is_true(#ns.db.log <= 5000 + 50, "the log keeps " .. #ns.db.log .. " lines")
        -- Repro BUG-05: 5000 log lines "checked item number 1" .. "checked item number 5000"; open the Log: the last
        -- lines on show are cut by the client (137 px of text in a 134 px column, no "..."): the columns are as wide as
        -- the widest of the first 400 rows only (Widgets.FitColumns), and the Log shows its last rows.
        local problems, cut = w:check({ layout = true }), 0
        for _, p in ipairs(problems) do if p:find("SalvagerLogFrame", 1, true) and p:find(" cut: ", 1, true) then cut = cut + 1 end end
        if cut > 0 and cut == #problems then
            pending("BUG-05: a table measures its columns on its first 400 rows only: " .. cut .. " Log lines on show are "
                .. "cut: " .. problems[1])
        end
        fail(w, problems, "5000 log lines")
    end)

    it("the gold cap, prices of 1 copper and 9999g: no cut text, no error", function()
        local w = P.world({ seed = 73 })
        local ns = w.ns
        local mats = ns.Data.MATERIALS
        step(w, "the gold cap", function() w.env.money = 99999999999 w:fire("PLAYER_MONEY") end)
        step(w, "a material at 1 copper, another at 9999g", function()
            w.env.ah.commodities[mats[1].id] = { { unitPrice = 1, quantity = 500, numOwnerItems = 0 } }
            w.env.ah.commodities[mats[2].id] = { { unitPrice = 99990000, quantity = 1, numOwnerItems = 0 } }
        end)
        step(w, "Scan once: Materials", function() w:click(w:find("SalvagerFrame", "button", "Materials")) end)
        assert.is_true(w:settle(120))
        assert.are.equal(1, ns.db.prices[mats[1].id].p)
        assert.are.equal(99990000, ns.db.prices[mats[2].id].p)
        w:history(1)
        step(w, "Scan once: Gear", function() assert(w:scanOnce()) end)
        everyView(w, "the gold cap, 1c and 9999g prices")
    end)

    it("0 free bag slots: Buy says so or still buys; the mail waits; nothing breaks", function()
        local w = P.world({ seed = 74 })
        w:history(1)
        step(w, "the bags are full", function() w:fillBags() end)
        step(w, "Scan once: Gear", function() assert(w:scanOnce()) end)
        local row = w:buyRows()[1]
        if row then
            step(w, "click Buy with full bags", function() w:click(row.buy) end)
            w:settle(10)
        end
        step(w, "the mail arrives", function() w:deliver() end)
        local inbox = #w.env.inbox
        step(w, "take the mail (the bags are full)", function() w:takeAllMail() end)
        assert.are.equal(inbox, #w.env.inbox + 0, "mail taken into full bags")
        everyView(w, "full bags")
        step(w, "empty the bags", function() w:emptyJunk() end)
        step(w, "take the mail", function() w:takeAllMail() end)
        assert.are.equal(0, #w.env.inbox)
    end)

    it("a material with no price, gear with no item level, auctions with no buyout: no deal from them, no error", function()
        local w = P.world({ seed = 75, noBuyoutEvery = 5 })
        local ns = w.ns
        local mats = ns.Data.MATERIALS
        local gone = mats[#mats].id
        step(w, "one material has no price", function()
            ns.db.prices[gone] = nil
            ns.Fire("SALVAGER_PRICES_DONE")
        end)
        local noLevel = w:addGear(3, ns.Data.CLASS_WEAPON, 40, 50, 1, { unknownLevel = true })
        local noBuyout = w:addGear(2, ns.Data.CLASS_ARMOR, 30, 10, 2, { noBuyout = true })
        step(w, "Scan once: Gear", function() assert(w:scanOnce()) end)
        for _, d in ipairs(ns.Scanner.deals) do
            assert.are_not.equal(noBuyout.id, d.itemID, "a deal from an auction with no buyout")
            assert.is_true(d.buyout > 0)
        end
        assert.is_true(#ns.Scanner.deals > 0)
        local _ = noLevel
        everyView(w, "missing data")
    end)
end)

describe("Journey g2: a help box in a window at its narrowest", function()
    -- Repro BUG-10: Disenchant panel (mini panel); drag its corner to its narrowest; click its "?"; a bag change (the
    -- panel draws again): the help box (470 px, opening to the left of the "?") stands past the panel's left edge, and
    -- the self-check logs the cut text. (Found by the monkey on 0.4.4, seed 55 step 1407.)
    it("the \"?\" box of the Disenchant panel stays inside it", function()
        local w = P.world({ seed = 61 })
        step(w, "Disenchant (mini panel)", function() w:click(panelButton(w, "Disenchant")) end)
        local f = _G.SalvagerDisenchantFrame
        assert.is_true(f:IsShown())
        local b = rawget(f, "_bounds")
        local narrow = b and b[1] or 300
        step(w, "drag the Disenchant panel's corner to its narrowest (" .. narrow .. ")", function()
            rawset(f, "userW", narrow)
            f:SetWidth(narrow)
        end)
        local help = w:find(f, "button", "?")
        assert.is_table(help, "no \"?\" on the Disenchant panel")
        local problems = w:step("click \"?\"", function()
            w:click(help)
            w:bagsChanged()
            w:run(1.1)
        end)
        for _, p in ipairs(w:check({ layout = true })) do problems[#problems + 1] = p end
        local box = rawget(help, "panel")
        assert.is_true(box ~= nil and box:IsShown(), "the \"?\" box did not open")
        -- (The layout check does not measure the DIALOG-strata boxes: their edges against the window, here.)
        local out = math.max(f:GetLeft() - box:GetLeft(), box:GetRight() - f:GetRight(), 0)
        if out > 0.5 then problems[#problems + 1] = string.format("the box stands %.0f px past the panel's edge", out) end
        if #problems > 0 then
            pending("BUG-10: a \"?\" help box past the edge of the Disenchant panel at " .. math.floor(f:GetWidth())
                .. " px: " .. table.concat(problems, " | "):gsub("\n", " "):sub(1, 300))
        end
    end)
end)

------------------------------------------------------------------ h. options

describe("Journey h: every option: its effect at once, kept over a /reload; Clear history and Restore backup", function()
    local w, ns
    setup(function()
        w = P.world({ seed = 81 })
        ns = w.ns
        w:history(3)
        assert(w:scanOnce())
    end)

    -- The Options in five tabs (0.4.9, SDD 133): { key, tab title }.
    local OPTION_TABS = { { "scanning", "Scanning" }, { "buying", "Buying" }, { "disenchant", "Disenchant" },
        { "windows", "Windows" }, { "data", "Data" } }
    local KIND = { check = "check", dropdown = "dropdown", slider = "slider" }

    --- The Options window, on tab `key` (clicked as the player does).
    local function optionsOn(key)
        local win = open(w, { "Options", "SalvagerOptionsFrame" })
        for _, t in ipairs(OPTION_TABS) do
            if t[1] == key and win.tab ~= key then
                step(w, "Options: " .. t[2] .. " tab", function() tab(w, win, t[2]) end)
            end
        end
        return win
    end

    --- The controls of tab `key` that are on: { kind = "edit" | "check" | "dropdown" | "slider", region, label (the
    --- row's name) }, in the rows' order. (A row of two boxes, the required level: both.)
    local function controls(key)
        local win = optionsOn(key)
        local out = {}
        for _, it in ipairs(win.pages[key].items) do
            if it.control then
                local name = it.label:GetText()
                for _, x in ipairs(w:walk(it.control, function(x)
                    return x.kind == "EditBox" or KIND[rawget(x, "uiKind")] ~= nil
                end)) do
                    if x:IsVisible() and x:IsEnabled() then
                        out[#out + 1] = { kind = x.kind == "EditBox" and "edit" or KIND[rawget(x, "uiKind")], region = x,
                            label = name }
                    end
                end
            end
        end
        return out
    end

    --- Every control on every tab: { key, i (its place on the tab), kind, region, label }.
    local function allControls()
        local out = {}
        for _, t in ipairs(OPTION_TABS) do
            for i, c in ipairs(controls(t[1])) do
                c.key, c.i = t[1], i
                out[#out + 1] = c
            end
        end
        return out
    end

    local function sliderStep(x) return math.floor((x:GetValue() or 1) + 0.5) end

    local function copy(t)
        if type(t) ~= "table" then return t end
        local o = {}
        for k, v in pairs(t) do o[k] = copy(v) end
        return o
    end
    local function changes(a, b, path, out)
        out = out or {}
        for k, v in pairs(a) do
            local p = (path and (path .. ".") or "") .. tostring(k)
            if type(v) == "table" and type(b[k]) == "table" then changes(v, b[k], p, out)
            elseif v ~= b[k] then out[#out + 1] = p end
        end
        for k, v in pairs(b) do
            if a[k] == nil and v ~= nil then out[#out + 1] = (path and (path .. ".") or "") .. tostring(k) end
        end
        return out
    end

    -- What an option changes: the settings, and whether the mini panel shows (the Windows tab's Mini panel box; no
    -- `open` saved yet = it shows).
    local function state()
        local mini = ns.db.windows.mini
        return copy({ settings = ns.db.settings, miniShown = not (mini and mini.open == false) })
    end

    it("each option box, check box, list and slider on every tab changes a setting at once, and it survives a /reload", function()
        local bad, changed = {}, {}
        local list = allControls()
        assert.is_true(#list >= 12, "Options controls: " .. #list)
        local start = state()
        for _, c in ipairs(list) do
            c.text = c.kind == "edit" and c.region:GetText() or nil
            c.checked = c.kind == "check" and c.region:GetChecked() or nil
            c.step = c.kind == "slider" and sliderStep(c.region) or nil
        end
        for _, was in ipairs(list) do
            local c = controls(was.key)[was.i]
            if c then
                local before = state()
                local label = was.key .. ": " .. tostring(c.label)
                if c.kind == "edit" then
                    local now = tonumber(c.region:GetText()) or 0
                    step(w, "Options: type " .. (now + 7) .. " in " .. label, function() w:type(c.region, now + 7) end)
                elseif c.kind == "check" then
                    step(w, "Options: click " .. label, function() w:click(c.region) end)
                elseif c.kind == "slider" then
                    local n = #c.region.values
                    local to = sliderStep(c.region) % n + 1
                    step(w, "Options: drag " .. label .. " to step " .. to, function() c.region:Pick(to) end)
                else
                    step(w, "Options: open " .. label, function() w:click(c.region) end)
                    local rows = {}
                    for _, r in ipairs(rawget(c.region, "checks") or {}) do if r:IsVisible() then rows[#rows + 1] = r end end
                    local pick = rows[#rows]
                    if pick then step(w, "Options: " .. label .. ": click " .. P.label(pick), function() w:click(pick) end) end
                    if c.region.list and c.region.list:IsShown() then w:click(c.region) end
                end
                local diffs = changes(before, state())
                if #diffs == 0 then
                    bad[#bad + 1] = string.format("%s %s changed no setting", c.kind, label)
                else
                    changed[#changed + 1] = { label = label, keys = diffs }
                end
            end
        end
        local kept = state()
        step(w, "/reload", function() w:reload() end)
        ns = w.ns
        w:openAH(true)
        local lost = changes(kept, state())
        for _, p in ipairs(lost) do bad[#bad + 1] = "after a /reload the setting " .. p .. " is not what it was" end
        -- The boxes and sliders show the kept values.
        local after = allControls()
        local shown = {}
        for _, c in ipairs(after) do shown[c.key .. c.i] = c end
        for _, c in ipairs(list) do
            local now = shown[c.key .. c.i]
            if c.kind == "edit" and now and now.region:GetText() ~= c.region:GetText() then
                bad[#bad + 1] = string.format("%s: %s shows %s after a /reload, %s before", c.key, c.label,
                    tostring(now.region:GetText()), tostring(c.region:GetText()))
            end
        end
        assert.is_true(#changed >= 10, "options that changed a setting: " .. #changed)
        -- Back: each control again (a box: its first value; a check box: one more click; a slider: its first step;
        -- a list: the same row, or the row that gives the first setting back).
        for _, was in ipairs(list) do
            local c = controls(was.key)[was.i]
            if c then
                if c.kind == "edit" then
                    w:type(c.region, was.text)
                elseif c.kind == "check" then
                    if c.region:GetChecked() ~= was.checked then w:click(c.region) end
                elseif c.kind == "slider" then
                    c.region:Pick(was.step)
                else
                    w:click(c.region)
                    local rows = {}
                    for _, r in ipairs(rawget(c.region, "checks") or {}) do if r:IsVisible() then rows[#rows + 1] = r end end
                    if rows[#rows] then w:click(rows[#rows]) end
                    if #changes(start, state()) > 0 and rows[1] and c.region.list:IsShown() then w:click(rows[1]) end
                    if c.region.list and c.region.list:IsShown() then w:click(c.region) end
                    if #changes(start, state()) > 0 and rows[1] then
                        w:click(c.region)
                        if c.region.list:IsShown() then w:click(rows[1]) end
                        if c.region.list:IsShown() then w:click(c.region) end
                    end
                end
            end
        end
        local left = changes(start, state())
        assert.are.equal("", table.concat(left, ", "), "settings not back at their first values")
        assert.are.equal("", table.concat(bad, "\n"))
    end)

    it("Highlight returns from (Buying tab): the Gear list's orange rows follow it at once", function()
        local function orange()
            local n = 0
            for _, d in ipairs(ns.Scanner.deals) do if ns.UI.HighReturn(d) then n = n + 1 end end
            return n
        end
        assert(w:scanOnce())
        assert.is_true(#ns.Scanner.deals > 5, #ns.Scanner.deals .. " deals")
        local slider
        for _, c in ipairs(controls("buying")) do
            if c.kind == "slider" and c.label == "Highlight returns from" then slider = c.region end
        end
        assert.is_table(slider, "no Highlight returns from slider on the Buying tab")
        -- (Its lowest step is Off: the one after it is the lowest highlight.)
        step(w, "Options: drag Highlight returns from to its lowest", function() slider:Pick(2) end)
        local many = orange()
        step(w, "Options: drag Highlight returns from to its highest", function() slider:Pick(#slider.values) end)
        local few = orange()
        assert.is_true(many > few, string.format("orange rows: %d at %d%%, %d at %d%%", many, slider.values[2], few,
            slider.values[#slider.values]))
    end)

    it("the minimap button box (Windows tab) hides and shows the button at once and after a /reload", function()
        local function box()
            for _, c in ipairs(controls("windows")) do
                if c.kind == "check" and c.label == "Minimap button" then return c.region end
            end
        end
        local function shown() local b = rawget(_G, "SalvagerMinimapButton") return b ~= nil and b:IsShown() end
        assert.is_table(box(), "no Minimap button box on the Windows tab")
        local was = shown()
        step(w, "Options: click Minimap button", function() w:click(box()) end)
        assert.are_not.equal(was, shown())
        step(w, "/reload", function() w:reload() end)
        ns = w.ns
        assert.are_not.equal(was, shown(), "the minimap button's state after a /reload")
        step(w, "Options: click Minimap button", function() w:click(box()) end)
        assert.are.equal(was, shown())
        w:openAH(true)
    end)

    it("Clear history, then Restore backup: the ledger is as it was; the books balance at each step", function()
        local L0 = copy(ns.db.ledger)
        local function count(L) local n = 0 for _, l in pairs(L.purchases) do n = n + #l end return #L.disenchants, #L.sales, n end
        local d0, s0, p0 = count(L0)
        assert.is_true(d0 > 0 and s0 > 0, "a ledger with disenchants and sales")
        optionsOn("data")
        local clear = w:find("SalvagerOptionsFrame", "button", "Clear history")
        assert.is_table(clear, "no Clear history on the Data tab")
        step(w, "Options: Clear history", function() w:click(clear) end)
        assert.are.equal("SALVAGER_CLEAR_LEDGER", w.env.popup, "Clear history did not ask first")
        w.allowShrink = true
        step(w, "accept", function() _G.StaticPopupDialogs.SALVAGER_CLEAR_LEDGER.OnAccept() end)
        local d1, s1, p1 = count(ns.db.ledger)
        assert.are.equal(0, d1)
        assert.is_true(s1 <= s0)
        assert.are.equal(p0, p1, "purchases not disenchanted yet stay")
        everyView(w, "after Clear history")
        optionsOn("data")
        local restore = w:find("SalvagerOptionsFrame", "button", "Restore backup")
        assert.is_table(restore, "no Restore backup on the Data tab")
        assert.is_true(restore:IsEnabled(), "Restore backup is off after a clear")
        step(w, "Options: Restore backup", function() w:click(restore) end)
        local name = w.env.popup
        assert.is_string(name)
        step(w, "accept", function() _G.StaticPopupDialogs[name].OnAccept() end)
        local d2, s2, p2 = count(ns.db.ledger)
        assert.are.same({ d0, s0, p0 }, { d2, s2, p2 })
        step(w, "/reload", function() w:reload() end)
        ns = w.ns
        local d3, s3, p3 = count(ns.db.ledger)
        assert.are.same({ d0, s0, p0 }, { d3, s3, p3 })
        w:openAH(true)
        everyView(w, "after Restore backup")
    end)
end)
