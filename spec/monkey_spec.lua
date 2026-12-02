-- A seeded random player (the user, 2026-11-28: "test for stupid bugs"): on the world of spec/player.lua (an auction
-- house of 200+ listings, the material market, a ledger of two days, mail, bags), each step is one random valid action:
-- a click on any visible enabled control of any Salvager window (buttons, tabs, subtabs, column titles, dropdown rows,
-- check boxes, rows, the menus), a typed value (valid or not), a plausible game event (results, purchases completed or
-- failed, the throttle dropped or ready, mail, bags, loot, money, combat, the auction house open or closed), a tick of
-- 0.1 to 5 s, a window resized or moved, a /reload. After EVERY step the invariants (World:check: no Lua error, no
-- layout self-check line, the books balanced, no negative stock, no record count shrinking without a logged bound,
-- one sort arrow per table, totals last, the main window as wide as its view), plus here: windows the player closed
-- stay closed. Every LAYOUT_EVERY steps the full layout check (nothing outside its window, no overlap in a bar). At the
-- end of a seed: the settings back at their start and a scan give what a fresh client gives. On a failure: the seed,
-- the step and the last 15 actions (a minimal repro).
-- MONKEY_STEPS (env) sets the steps per seed; MONKEY_SEEDS a comma list of seeds.
local P = require("spec.player")

local STEPS = tonumber(os.getenv("MONKEY_STEPS") or "") or 3000
local SEEDS = {}
for s in (os.getenv("MONKEY_SEEDS") or "101,202,303,404,505"):gmatch("%d+") do SEEDS[#SEEDS + 1] = tonumber(s) end
local LAYOUT_EVERY = tonumber(os.getenv("MONKEY_LAYOUT_EVERY") or "") or 50

-- Windows that open only from a click (a button, a row, a command): never on a tick or a game event.
local CLICK_ONLY = { SalvagerLedgerFrame = true, SalvagerOddsFrame = true, SalvagerMaterialsFrame = true,
    SalvagerMarketFrame = true, SalvagerReportsFrame = true, SalvagerLogFrame = true, SalvagerLimitsFrame = true,
    SalvagerOptionsFrame = true, SalvagerGearFrame = true, SalvagerBreakdownFrame = true, SalvagerTrackerFrame = true,
    SalvagerGearBreakdownFrame = true, SalvagerBandOddsFrame = true, SalvagerDayFrame = true }
-- Windows a click opens a moment later (after the price of the material comes): Post, Stand.
local LATE = { SalvagerPostFrame = true, SalvagerStandFrame = true }

-- Problems of bugs found already (.agents/handoff/bugs-found.md): kept with their first repro, the run goes on; they
-- end as pending below. { Lua pattern on the problem, bug ID }.
local KNOWN = {
    { "market/%a+ cut text: %d%d:00", "BUG-09" },
    { "SalvagerMarketFrame: FontString \"%d%d:00\" outside the window", "BUG-09" },
    -- (A "?" help box, its title, an empty line, its points: wider than a narrow window, past its edge.)
    { "cut text: [^;]*\n\n", "BUG-10" },
    { "FontString \"[^\"]*\n\n[^\"]*\" outside the window", "BUG-10" },
}

local TEXTS = { "0", "1", "5", "12", "30", "60", "99", "150", "250", "999", "-3", "abc", "", "7.5", "100000000" }

local function copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end

-- A cheap picture of what the player can see changed by a click (UI.md Actions 3: an enabled button does something).
local function serialize(t, out, depth)
    if type(t) ~= "table" then out[#out + 1] = tostring(t) return end
    if depth > 4 then return end
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = t[k]
        if v == nil then v = t[tonumber(k)] end
        out[#out + 1] = k
        serialize(v, out, depth + 1)
    end
end
local function picture(w)
    local ns, env = w.ns, w.env
    local parts = { #ns.db.log, #env.chat, tostring(env.popup), #env.ah.sent + #env.ah.bids + #env.ah.posts
        + #env.ah.cancels + #env.ah.commodityBuys, tostring(ns.Scanner.state), tostring(ns.Scanner.auto),
        tostring(ns.UI.view), #env.casts, #(ns.Scanner.deals or {}) }
    for name in pairs(w:shown()) do parts[#parts + 1] = name end
    for _, m in ipairs(w:menus()) do parts[#parts + 1] = "menu" .. tostring(m) end
    local s = {}
    for _, k in ipairs({ "settings", "windows", "columns", "groups", "sorts" }) do serialize(ns.db[k], s, 0) end
    parts[#parts + 1] = table.concat(s, ",")
    return table.concat(parts, "|")
end

--- One seed: returns the problems (empty: all held), the soft findings, and the steps done.
local function play(seed, steps)
    local w = P.world({ seed = seed })
    w:history(2)
    local r = P.rng(seed * 7 + 3)
    local start = copy(w.ns.db.settings)
    local soft, noEffect, sentClosed, known = {}, {}, 0, {}
    local closed = {}        -- [window] = true: the player closed it (its X, its button on the mini panel)
    local lastClick = -100
    local lastEvent = -100   -- (the end of the last game event's step: the panel's bag check runs 0.2 s after it)
    local failed

    -- 2h: no auction house message is sent while the lock is closed. Counted from the requests the world
    -- sees: the lock shuts at each request and opens at the ready event.
    local closedBy, forcedAt = {}, nil   -- [API name and "shut" | "forced"] = count
    local function watchLock()
        local AH = _G.C_AuctionHouse
        for _, name in ipairs({ "SendSearchQuery", "SendBrowseQuery", "RequestMoreBrowseResults", "PlaceBid",
            "PostCommodity", "RefreshCommoditySearchResults", "RefreshItemSearchResults", "CancelAuction",
            "StartCommoditiesPurchase" }) do
            local fn = AH[name]
            AH[name] = function(...)
                if w.atAH and not w.env.ah.ready then
                    -- (The gate's own rule: a lock shut 1.2 s lets one message go anyway, SDD 137e. Counted apart.)
                    local how = forcedAt == w.env.now and "forced" or "shut"
                    closedBy[name .. " " .. how] = (closedBy[name .. " " .. how] or 0) + 1
                    if how == "shut" then sentClosed = sentClosed + 1 end
                end
                return fn(...)
            end
        end
        local Queue = w.ns.Queue
        local count = Queue.Count
        Queue.Count = function(kind, what)
            if what == "forced" then forcedAt = w.env.now end
            return count(kind, what)
        end
    end
    watchLock()

    local function act()
        local ns, env = w.ns, w.env
        local roll = r.float()
        local before = w:shown()
        local kind
        -- A question on screen (Clear history, Restore backup): the player answers it first.
        if env.popup then
            local name = env.popup
            env.popup = nil
            local dialog = _G.StaticPopupDialogs and _G.StaticPopupDialogs[name]
            if dialog and r.chance(0.5) and dialog.OnAccept then
                w:note("accept " .. name)
                w.allowShrink = true
                dialog.OnAccept()
            else
                w:note("cancel " .. name)
            end
            return "click"
        end
        if roll < 0.45 then
            kind = "click"
            local targets = w:targets()
            local clicks = {}
            for _, t in ipairs(targets) do if t.kind ~= "edit" then clicks[#clicks + 1] = t end end
            local t = clicks[r.int(math.max(1, #clicks))]
            if not t then w:note("no target") w:run(0.1) return kind end
            local label = t.window .. ": " .. P.label(t.region)
            local isButton = rawget(t.region, "uiKind") == "button"
            local pic = isButton and picture(w)
            -- (Its window's X, its button on the mini panel: the player closed it.)
            local win = t.window ~= "menu" and rawget(_G, t.window)
            local isClose = win and t.region == rawget(win, "CloseButton")
            w:note("click " .. label)
            if t.kind == "title" then w:clickTitle(t.region) else w:click(t.region, r.chance(0.1) and "RightButton" or nil) end
            lastClick = env.now
            w:run(0.1)
            if isClose then closed[t.window] = true end
            -- A window its mini panel button hid is closed by the player; one a click showed is open again.
            local now = w:shown()
            if t.window == "SalvagerMiniFrame" then
                for name in pairs(before) do if not now[name] then closed[name] = true end end
            end
            for name in pairs(now) do if not before[name] then closed[name] = nil end end
            if isButton and pic == picture(w) and t.region:IsVisible() then
                noEffect[label] = (noEffect[label] or 0) + 1
            end
            return kind
        elseif roll < 0.55 then
            kind = "type"
            local edits = {}
            for _, t in ipairs(w:targets()) do if t.kind == "edit" then edits[#edits + 1] = t end end
            local t = edits[r.int(math.max(1, #edits))]
            if not t then w:run(0.1) return kind end
            local text = TEXTS[r.int(#TEXTS)]
            w:note(string.format("type %q in %s", text, t.window))
            w:type(t.region, text)
            return kind
        elseif roll < 0.80 then
            kind = "event"
            local e = r.int(18)
            if e == 1 then
                w:note("the mail arrives") w:deliver()
            elseif e == 2 then
                w:note("take a mail") w:takeMail(1)
            elseif e == 3 then
                w:note("an auction sells") w:sell(1)
            elseif e == 4 then
                w:note("BAG_UPDATE_DELAYED") w:bagsChanged()
            elseif e == 5 then
                w:note("PLAYER_MONEY") env.money = env.money + r.int(0, 50000) w:fire("PLAYER_MONEY")
            elseif e == 6 then
                local on = not env.combat
                w:note(on and "combat starts" or "combat ends")
                env.combat = on
                w:fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
            elseif e == 7 then
                if w.atAH then w:note("close the auction house") w:closeAH()
                else w:note("open the auction house") w:openAH(true) end
            elseif e == 8 then
                w:note("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") w:fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
            elseif e == 9 then
                w:note("AUCTION_HOUSE_THROTTLED_SYSTEM_READY (spurious)") w:fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
            elseif e == 10 then
                w:note("AUCTION_HOUSE_SHOW_ERROR (spurious)") w:fire("AUCTION_HOUSE_SHOW_ERROR", 2)
            elseif e == 11 then
                w:note("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED (again)") w:fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
            elseif e == 12 then
                local g = w.house[r.int(#w.house)]
                if g then
                    w:note("ITEM_SEARCH_RESULTS_UPDATED for " .. g.name .. " (not asked)")
                    w:answerSearch({ itemID = g.id, itemLevel = g.ilvl, itemSuffix = 0 })
                end
            elseif e == 13 then
                w:note("the auction house is busy for 3 s") w.busy = true env.ah.ready = false w:run(3) w.busy = false
            elseif e == 14 then
                -- Someone else buys an auction of the list.
                local d = ns.Scanner.deals[r.int(math.max(1, #ns.Scanner.deals))]
                if d and w.byAuction[d.auctionID] then
                    w:note("another player buys auction " .. d.auctionID)
                    local a = w.byAuction[d.auctionID]
                    for k, x in ipairs(a.gear.auctions) do if x == a then table.remove(a.gear.auctions, k) break end end
                    w.failBids[d.auctionID] = true
                end
            elseif e == 15 then
                w:note("new gear is listed") w:makeHouse(r.int(1, 6))
            elseif e == 16 then
                w:note("LOOT_CLOSED (stray)") w:fire("LOOT_CLOSED")
            elseif e == 17 then
                w:note("MAIL_CLOSED") w:fire("MAIL_CLOSED")
            else
                w:note("OWNED_AUCTIONS_UPDATED") w:fire("OWNED_AUCTIONS_UPDATED")
            end
        elseif roll < 0.95 then
            kind = "tick"
            local dt = 0.1 + r.int(0, 49) / 10
            w:note(string.format("wait %.1f s", dt))
            w:run(dt)
        elseif roll < 0.98 then
            kind = "size"
            local names = {}
            -- (Only a window with a corner to drag: its resize bounds.)
            for name, f in pairs(w:shown()) do if rawget(f, "_bounds") then names[#names + 1] = name end end
            table.sort(names)
            local name = names[r.int(math.max(1, #names))]
            local f = name and rawget(_G, name)
            if f then
                local b = rawget(f, "_bounds")
                local lo, hi = b[1] or 300, b[3] or b[1] or 300
                local width = lo + r.int(0, math.max(0, math.floor(math.min(hi, 1800) - lo)))
                w:note(string.format("resize %s to %d wide", name, width))
                -- (As the client after a drag of the corner: the width the player chose, OnSizeChanged on the window
                -- and on every frame under it whose size follows it.)
                rawset(f, "userW", width)
                f:SetWidth(width)
                local function sized(x)
                    local fn = x.scripts.OnSizeChanged
                    if fn then fn(x, x:GetWidth(), x:GetHeight()) end
                    for _, c in ipairs(x._children) do sized(c) end
                end
                sized(f)
            end
        elseif roll < 0.995 then
            kind = "escape"
            w:note("Escape")
            w:escape()
        else
            kind = "reload"
            w:note("/reload")
            w:reload()
            watchLock()
        end
        return kind
    end

    for i = 1, steps do
        local kind
        local was = w:shown()
        local startedAt = w.env.now   -- (a tick's opening counts from its start: a timer the event before set)
        local problems = w:step(nil, function() kind = act() end)
        -- f. A window the player closed (its X, its button) stays closed: no tick, typing or game event opens it (the
        -- main window may open with the auction house; the Disenchant panel on a new batch, never on a tick). A window
        -- only a click opens never opens on a tick or an event but the auction house's opening (it restores them).
        if kind == "tick" or kind == "event" or kind == "type" then
            local opening = w.actions[#w.actions]:find("open the auction house", 1, true) ~= nil
            for name in pairs(w:shown()) do
                if not was[name] then
                    -- (The Disenchant panel opens on a new batch from its bag check, 0.2 s after the event that
                    -- brought it (DisenchantWindow's REFRESH_GAP): within 0.5 s of that event's step it is the event's;
                    -- a long tick that starts right after it holds that timer too.)
                    local dePanel = name == "SalvagerDisenchantFrame"
                    local deEvent = dePanel and (kind == "event" or startedAt - lastEvent <= 0.5)
                    local late = LATE[name] and w.env.now - lastClick <= 15
                    if closed[name] and not late and not (opening and name == "SalvagerFrame")
                        and not deEvent then
                        problems[#problems + 1] = "the player closed " .. name .. ", it opened again by itself (" .. kind .. ")"
                    elseif CLICK_ONLY[name] and not opening then
                        problems[#problems + 1] = name .. " opened without a click (" .. kind .. ")"
                    elseif LATE[name] and w.env.now - lastClick > 15 then
                        problems[#problems + 1] = name .. " opened " .. math.floor(w.env.now - lastClick) .. " s after the last click"
                    elseif dePanel and not deEvent then
                        problems[#problems + 1] = "the Disenchant panel opened on a tick"
                    end
                end
            end
        end
        if kind == "event" then lastEvent = w.env.now end
        -- (Triage: MONKEY_INSPECT=<step> runs .agents/tmp/inspect.lua on the world after that step.)
        if tonumber(os.getenv("MONKEY_INSPECT") or "") == i then dofile(".agents/tmp/inspect.lua")(w) end
        if i % LAYOUT_EVERY == 0 then
            for _, p in ipairs(w:check({ layout = true })) do problems[#problems + 1] = p end
        end
        local left = {}
        for _, p in ipairs(problems) do
            local id
            for _, k in ipairs(KNOWN) do if p:find(k[1]) then id = k[2] end end
            if id then
                known[id] = known[id] or string.format("seed %d, step %d: %s\nlast actions:\n%s", seed, i, p:sub(1, 200), w:repro(15))
            else
                left[#left + 1] = p
            end
        end
        problems = left
        if #problems > 0 then
            failed = string.format("seed %d, step %d:\n  %s\nlast actions:\n%s", seed, i, table.concat(problems, "\n  "),
                w:repro(15))
            return { failed = failed, soft = soft, noEffect = noEffect, steps = i, sentClosed = sentClosed, known = known,
                closedBy = closedBy }
        end
    end
    -- g. The settings back at their start, then a scan; a fresh client (a /reload) with the same settings, a scan:
    -- the same list.
    local ns = w.ns
    ns.Scanner.Stop()
    if not w.atAH then w:openAH(true) end
    ns.db.settings = copy(start)
    ns.Fire("SALVAGER_SETTINGS")
    w.failBids = {}
    w:settle(30)
    local ok1, why1 = w:scanOnce(300)
    local first = w:gearList()
    w:reload()
    w:openAH(true)
    local ok2, why2 = w:scanOnce(300)
    local second = w:gearList()
    local same = #first == #second
    for k = 1, math.min(#first, #second) do if first[k] ~= second[k] then same = false end end
    if not (ok1 and ok2) then
        failed = string.format("seed %d, the settings round trip: the scan did not end (%s; %s)", seed, tostring(why1), tostring(why2))
    elseif not same then
        failed = string.format("seed %d, the settings round trip: a scan with the starting settings gives %d auctions, the "
            .. "same after a /reload %d", seed, #first, #second)
    end
    for k in pairs(w.soft) do soft[k] = true end
    return { failed = failed, soft = soft, noEffect = noEffect, steps = steps, sentClosed = sentClosed, known = known,
        closedBy = closedBy }
end

describe("A seeded random player: every invariant after every step (" .. STEPS .. " steps x " .. #SEEDS .. " seeds)", function()
    local results = {}
    for _, seed in ipairs(SEEDS) do
        it("seed " .. seed, function()
            local t0 = os.clock()
            local res = play(seed, STEPS)
            results[#results + 1] = res
            print(string.format("monkey seed %d: %d steps in %.1fs", seed, res.steps, os.clock() - t0))
            if res.failed then error(res.failed, 0) end
        end)
    end

    it("meets no bug found before (each one pending with its first repro)", function()
        local all = {}
        for _, res in ipairs(results) do
            for id, repro in pairs(res.known) do all[id] = all[id] or repro end
        end
        local lines = {}
        for id, repro in pairs(all) do lines[#lines + 1] = id .. ": " .. repro end
        table.sort(lines)
        if #lines > 0 then pending(table.concat(lines, "\n")) end
    end)

    -- d. Soft findings over all seeds: an enabled button whose click changed nothing; a disabled control with no
    -- reason. Printed for the triage (bugs-found.md); a finding that is a bug gets its own pending case below.
    it("lists the soft findings for the triage", function()
        local noEffect, soft = {}, {}
        for _, res in ipairs(results) do
            for k, n in pairs(res.noEffect) do noEffect[k] = (noEffect[k] or 0) + n end
            for k in pairs(res.soft) do soft[k] = true end
        end
        local lines = {}
        for k, n in pairs(noEffect) do lines[#lines + 1] = string.format("  no effect (%dx): %s", n, k) end
        for k in pairs(soft) do lines[#lines + 1] = "  " .. k end
        table.sort(lines)
        if #lines > 0 then print("monkey soft findings:\n" .. table.concat(lines, "\n")) end
    end)

    -- BUG-08 (fixed in 0.4.13, SDD 142a; the last of it: the Materials window's Sell "..." while its price loads, a
    -- table row's action with no reason of its own): no control on show is off without its reason.
    it("leaves no control off without its reason (UI.md Actions 3)", function()
        local off = {}
        for _, res in ipairs(results) do for k in pairs(res.soft) do off[k] = true end end
        local lines = {}
        for k in pairs(off) do lines[#lines + 1] = k end
        table.sort(lines)
        assert.are.equal("", table.concat(lines, "; "))
    end)

    -- h. No auction house message is sent while the lock is closed (the gate of 0.4.8, Queue.lua; a message the gate
    -- sends anyway after the lock stayed shut 1.2 s, SDD 137e, is counted apart and allowed).
    it("sends no auction house message while the lock is closed (2h)", function()
        local n, by = 0, {}
        for _, res in ipairs(results) do
            n = n + res.sentClosed
            for k, c in pairs(res.closedBy) do by[k] = (by[k] or 0) + c end
        end
        local parts = {}
        for k, c in pairs(by) do parts[#parts + 1] = k .. " " .. c end
        table.sort(parts)
        print("2h: messages while the lock was closed, by call: " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
        -- (A hard check since the gate is in, 0.4.8; the gate's own forced sends are by design and not counted.)
        assert.are.equal(0, n, string.format("2h: %d auction house messages sent while the lock was closed (%s)", n,
            table.concat(parts, ", ")))
    end)
end)
