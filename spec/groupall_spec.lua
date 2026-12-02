-- Collapse all / Expand all (the user, 2026-11-29: "Add a collapse/expand all button above any inset table that has
-- collapsible/expansible groups"; SDD 149, UI.md Tables 15; 2026-12-02 a small + / - in the table's title band, over
-- the topmost heading's arrow). For every table with headings that open and close: its + / - shows in its title band,
-- at its left end, and says what a click does; a click closes every heading, the next
-- opens every one (the ones that start closed, and those under a heading that was closed), a click on one heading still
-- flips it alone, and all of it is kept in the saved data over a /reload. Old saved data (no Collapse all in it) loads
-- as before.
local wow = require("spec.wow")
local check = require("spec.layoutcheck")

local NAMES = { "Azure Silk Hood", "Hillman's Shoulders", "Hillman's Leather Gloves", "Hillman's Cloak",
    "Embossed Leather Gloves", "Green Iron Bracers", "Silvered Bronze Boots", "Guardian Gloves" }
local DAY = 86400

local function seed(env, ns)
    local gear = {}
    for i, n in ipairs(NAMES) do
        local id = 7000 + i
        env.items[id] = { name = n, quality = 2 + (i % 3 == 0 and 1 or 0), ilvl = 18 + i * 4, req = 15 + i * 3,
            classID = i % 2 == 0 and 2 or 4 }
        env.bags[id] = 1
        gear[#gear + 1] = id
    end
    local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. env.items[id].name .. "]|h|r" end
    for i, m in ipairs(ns.Data.MATERIALS) do
        local p = 400 + i * 97
        env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 }
        ns.db.prices[m.id] = { p = p, lo = p, t = env.clock - 300 }
        for d = 1, 5 do ns.History.Add(ns.db.history, m.id, env.clock - d * DAY, p + d * 11, p, 20) end
        ns.History.Add(ns.db.history, m.id, env.clock - 300, p, p, 20)
        env.ah.commodities[m.id] = { { unitPrice = p, quantity = 20, numOwnerItems = 0 } }
        env.bags[m.id] = 5
    end
    env.bagSize = { [0] = 16, [1] = 14, [2] = 14, [3] = 14, [4] = 14 }
    env.bagFree = { [0] = 2, [1] = 3, [2] = 0, [3] = 1, [4] = 4 }
    -- Two pieces of each of the last three names in the bags: the Disenchant panel's headings.
    env.bagItems, env.bagLinks = {}, {}
    for i = 6, 8 do
        for k = 1, 2 do
            env.bagItems[k .. ":" .. i] = gear[i]
            env.bagLinks[k .. ":" .. i] = link(gear[i])
        end
        env.bags[gear[i]] = 2
    end
    env.money = 127940
    local s = ns.db.settings
    s.priceRescan = 0
    wow.filters(ns, { minProfit = 0, minReturn = 0, qualities = { [2] = true, [3] = true, [4] = true } })
    -- A gear scan: two auctions of each piece (the Gear tab's headings).
    env.ah.browse = {}
    for i, id in ipairs(gear) do
        env.ah.browse[i] = { itemKey = { itemID = id, itemLevel = env.items[id].ilvl, itemSuffix = 0 }, minPrice = 900 + i }
        env.ah.itemResults[id] = {}
        for a = 1, 2 do
            env.ah.itemResults[id][a] = { auctionID = id * 10 + a, buyoutAmount = 900 + i + a * 37, itemLink = link(id),
                containsOwnerItem = false }
        end
    end
    ns.UI.Show()
    ns.Scanner.Scan(true)
    for _ = 1, 400 do
        if ns.Scanner.state == "browsing" then wow.fire(ns, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
        local task = ns.Queue.current
        if task and task.itemKey then wow.fire(ns, "ITEM_SEARCH_RESULTS_UPDATED", task.itemKey) end
        if task and task.commodity then wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", task.commodity) end
        wow.tick(ns, 0.2)
        if ns.Scanner.state == "idle" and not ns.Queue.current then break end
    end
    -- Purchases over several days (in the mail, and picked up), disenchants of them over the days too.
    local L = ns.db.ledger
    for i, id in ipairs(gear) do
        ns.Ledger.AuctionPurchase(L, id, 900 + i, 1300 + i, env.clock - i * DAY / 2, link(id))
        ns.Ledger.AddPurchase(L, id, 3, 2700 + i, 3900 + i, env.clock - i * DAY / 2, link(id))
    end
    for i, m in ipairs(ns.Data.MATERIALS) do
        if i <= 10 then
            env.bagLinks["0:1"] = link(gear[(i % #gear) + 1])
            wow.fire(ns, "UNIT_SPELLCAST_SENT", "player", nil, "cast-guid", 13262)
            wow.fire(ns, "ITEM_LOCK_CHANGED", 0, 1)
            env.loot = { { id = m.id, qty = 1 + i % 3 } }
            wow.fire(ns, "LOOT_READY")
        end
    end
    env.bagLinks["0:1"] = nil
    -- Sales: some seen sold (the Sold table), some paid by mail over the days (the History).
    for i, m in ipairs(ns.Data.MATERIALS) do
        if i <= 4 then
            ns.Ledger.AddStock(L, m.id, 20, 20 * 300)
            ns.Ledger.SaleSeen(L, m.id, 2, 500 + i, 0.05, env.clock - 600)
            for d = 1, 3 do ns.Ledger.SalePaid(L, m.id, 1, 700 + i, 35, env.clock - d * 9 * DAY) end
        end
    end
    -- Gold changes over the days (the Gold log), competitors under several materials.
    for d = 1, 3 do
        env.clock = env.clock + 60
        env.money = env.money + 1000 * d
        wow.fire(ns, "PLAYER_MONEY")
    end
    local C, CS = ns.Competition, ns.db.competition
    for i, m in ipairs(ns.Data.MATERIALS) do
        if i <= 4 then
            C.Observe(CS, m.id, { { each = 400, qty = 20, ownQty = 0, owners = { i % 2 == 0 and "Thrallbank" or "Jainabank" },
                total = 1 } }, { { each = 500, qty = 5 } }, env.clock - 3600 * i)
        end
    end
    wow.fire(ns, "BAG_UPDATE_DELAYED")
    wow.tick(ns, 0.5)
    return gear
end

-- Every heading of rows (or parts, or cards): those with `open` ~= nil.
local function heads(rows)
    local out = {}
    for _, r in ipairs(rows or {}) do if type(r) == "table" and r.open ~= nil then out[#out + 1] = r end end
    return out
end
local function opens(h)
    local out = {}
    for i, r in ipairs(h) do out[i] = r.open end
    return out
end
local function all(h, value)
    for _, r in ipairs(h) do if r.open ~= value then return false end end
    return true
end

describe("Collapse all / Expand all above every table with headings (SDD 149)", function()
    local env, ns, mat

    local function boot(db)
        local old = env
        for k in pairs(_G) do
            if type(k) == "string" and k ~= "SalvagerDB" and (k:find("^Salvager") or k:find("^SLASH_SALVAGER")) then _G[k] = nil end
        end
        env = wow.install({ layout = true })
        if old then
            for _, k in ipairs({ "items", "bags", "bagItems", "bagLinks", "bagSize", "bagFree", "bagSlots", "money", "clock",
                "now", "cvars" }) do env[k] = old[k] end
            for _, k in ipairs({ "commodities", "browse", "itemResults", "owned" }) do env.ah[k] = old.ah[k] end
        end
        _G.SalvagerDB = db
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
    end

    setup(function()
        boot(nil)
        assert.is_true(#seed(env, ns) > 0)
        mat = nil
        -- The Breakdown's material: one disenchants of two or more bands gave.
        for _, m in ipairs(ns.Data.MATERIALS) do
            if not mat and #heads(ns.Breakdown.BandRows(m.id)) >= 2 then mat = m.id end
        end
        assert.is_number(mat, "no material with disenchants of two bands")
    end)

    local function ledger(view, salesTab, purchaseTab, historyGroup)
        return function()
            local s = ns.db.windows.ledger or {}
            ns.db.windows.ledger = s
            s.view, s.salesTab, s.purchaseTab, s.historyGroup = view, salesTab, purchaseTab, historyGroup
            ns.LedgerWindow.Show()
            ns.LedgerWindow.view = view
            ns.LedgerWindow.Refresh()
        end
    end
    local function reports(view, goldTab, gearTab)
        return function()
            ns.Reports.Show()
            ns.Reports.view, ns.Reports.goldTab, ns.Reports.gearTab = view, goldTab or "statement", gearTab or "bands"
            ns.Reports.Refresh()
        end
    end

    -- Each table: how it shows, its button, its rows as the table has them now, the table under the button (nil:
    -- the main window's own table), and whether its rows come from the saved data (checked over the /reload).
    local CASES
    local function cases()
        if CASES then return CASES end
        local LW, R = ns.LedgerWindow, ns.Reports
        CASES = {
            { "main window, Gear", function() ns.UI.ShowView("deals") ns.UI.Refresh() end,
                function() return ns.UI.gearAll end, function() return ns.UI.Rows("deals") end,
                function() return ns.UI.listArea end },
            { "main window, Arcane Salvager", function() ns.UI.ShowView("salvager") ns.UI.Refresh() end,
                function() return ns.UI.salvagerAll end,
                function() local st = ns.SalvagerTab.Statement() return { st.cost, st.profit } end,
                function() return ns.SalvagerTab.statement end, true },
            { "Ledger, All purchases", ledger("purchases", nil, nil), function() return LW.bars.purchaseAll end,
                function() return LW.PurchaseRows() end, function() return LW.list end, true },
            { "Ledger, Pending", ledger("purchases", nil, "batch"), function() return LW.bars.groupAll end,
                function() return LW.BatchRows() end, function() return LW.list end, true },
            { "Ledger, Sold", ledger("sales", nil, nil), function() return LW.bars.soldAll end,
                function() return LW.SoldRows(false) end, function() return LW.salesParts[4] end, true },
            { "Ledger, History by item", ledger("sales", "history", nil), function() return LW.bars.historyAll end,
                function() return LW.SoldRows(true) end, function() return LW.list end, true },
            { "Ledger, History by date", ledger("sales", "history", nil, "date"), function() return LW.bars.historyAll end,
                function() return LW.SoldRows(true) end, function() return LW.list end, true },
            { "Ledger, Competition", ledger("sales", "competition", nil), function() return LW.bars.compAll end,
                function() return LW.CompetitionRows() end, function() return LW.list end, true },
            { "Reports, Gold statement", reports("gold", "statement"), function() return R.bars.groupAll end,
                function() return R.StatementRows() end, function() return R.list end, true },
            { "Reports, All gold changes", reports("gold", "changes"), function() return R.bars.groupAll end,
                function() return R.ChangeRows() end, function() return R.list end, true },
            { "Reports, Gear bands", reports("gear", nil, "bands"), function() return R.bars.groupAll end,
                function() return R.ProfitRows() end, function() return R.list end, true },
            { "Reports, Accuracy", reports("accuracy"), function() return R.bars.groupAll end,
                function() return R.AccuracyRows() end, function() return R.list end, true },
            { "Reports, Competition summary", reports("competition"), function() return R.bars.groupAll end,
                function() return R.CompetitionSummaryRows() end, function() return R.comp.summary end, true },
            { "Reports, Per competitor", reports("competition"), function() return R.comp.namesAll end,
                function() return R.CompetitorRows() end, function() return R.comp.names end, true },
            { "Reports, Per material", reports("competition"), function() return R.comp.matsAll end,
                function() return R.CompetitionMaterialRows() end, function() return R.comp.mats end, true },
            { "Reports, Odds", reports("odds"), function() return R.oddsView.groupAll end,
                function() return ns.Odds.Cards() end, function() return R.oddsView.stack end, true },
            { "Limits", function() ns.LimitsWindow.Show() ns.LimitsWindow.Refresh() end,
                function() return ns.LimitsWindow.groupAll end, function() return ns.LimitsWindow.Rows() end,
                function() return ns.LimitsWindow.list end, true },
            { "Charts, Bands", function() ns.Market.ShowView("value") if not _G.SalvagerMarketFrame:IsShown() then
                    ns.Market.Toggle() end ns.Market.Refresh() end,
                function() return ns.Market.list.marketAll end, function() return (ns.Market.Rows()) end,
                function() return ns.Market.list end, true },
            { "Breakdown, bands", function() ns.Breakdown.Open(mat) end, function() return ns.Breakdown.bandsAll end,
                function() return ns.Breakdown.BandRows(mat) end, function() return ns.Breakdown.stack.lists[2] end, true },
        }
        return CASES
    end

    local function show(c)
        c[2]()
        local b = c[3]()
        assert.is_table(b, c[1] .. ": no button")
        return b
    end
    local function now(c) return heads(c[4]()) end

    -- The + / - is in its table's title band, at its left end, on the x of the topmost heading's arrow (the user,
    -- 2026-12-02: "to the left of the first column title. Leftmost aligned. It should align with the top most
    -- expand/collapse marker without it being another column on its own"); where that arrow is in the same band (a
    -- title band that opens and closes, the first Odds card) it is left of it. No text or control under it.
    local function arrows(x, out)
        if not x:IsShown() then return out end
        for _, t in ipairs(x._regions) do
            if t.kind == "Texture" and rawget(t, "open") ~= nil and t:IsShown() then
                local r = check.rect(t)
                if r and r.w > 0 then out[#out + 1] = r end
            end
        end
        for _, k in ipairs(x._children) do arrows(k, out) end
        return out
    end
    local function placed(c, b)
        local br = check.rect(b)
        assert.is_table(br, c[1] .. ": the button is not placed")
        assert.is_true(br.w <= 16 and br.h <= 16, c[1] .. ": the + / - is no small icon")
        local l = c[5] and c[5]()
        assert.is_table(l, c[1] .. ": no table")
        local lr = check.rect(l)
        assert.is_true(br.l >= lr.l - 0.5 and br.l <= lr.l + 30, string.format("%s: the + / - (%.0f) is not at the "
            .. "table's left end (%.0f)", c[1], br.l, lr.l))
        assert.is_true(br.t <= lr.t + 0.5 and br.b >= lr.t - 48, string.format("%s: the + / - (%.0f..%.0f) is not in "
            .. "the table's title band (top %.0f)", c[1], br.b, br.t, lr.t))
        -- The topmost arrow of the table.
        local top
        for _, r in ipairs(arrows(l, {})) do if not top or r.t > top.t + 0.5 then top = r end end
        -- (A table too short to show a heading under its totals has no arrow on show: nothing to line up with.)
        if top then
            local cy, ty = (br.t + br.b) / 2, (top.t + top.b) / 2
            if math.abs(cy - ty) < 6 then
                assert.is_true(br.r <= top.l + 0.5, string.format("%s: the + / - (%.0f..%.0f) is not left of the "
                    .. "arrow in its band (%.0f)", c[1], br.l, br.r, top.l))
            else
                local cx, tx = (br.l + br.r) / 2, (top.l + top.r) / 2
                assert.is_true(math.abs(cx - tx) <= 1, string.format("%s: the + / - (centre %.1f) is not over the "
                    .. "topmost arrow (centre %.1f)", c[1], cx, tx))
            end
            c.aligned = true
        end
        local function visit(x)
            if not x:IsShown() or x == b then return end
            local r = check.rect(x)
            if x.kind == "FontString" then
                if r and (x.text or "") ~= "" then
                    local a, z = check.textSpan(x)
                    if a and not check.apart({ l = a, r = z, b = r.b, t = r.t }, br) then
                        error(string.format("%s: the + / - overlaps the text \"%s\"", c[1], tostring(x.text):sub(1, 40)))
                    end
                end
                return
            end
            if x.kind == "Texture" then return end
            if r and r.w > 0 and r.h > 0 and rawget(x, "uiKind") and (rawget(x, "uiKind") == "button"
                or rawget(x, "uiKind") == "dropdown") and not check.apart(r, br) then
                error(string.format("%s: the + / - overlaps a %s", c[1], x.uiKind))
            end
            for _, k in ipairs(x._children) do visit(k) end
            for _, t in ipairs(x._regions) do visit(t) end
        end
        local win = b
        while rawget(win, "parent") and win.parent ~= _G.UIParent do win = win.parent end
        visit(win)
    end

    local seen = {}
    it("closes every heading, opens every one (and those under them), and a single heading still flips alone", function()
        for _, c in ipairs(cases()) do
            local b = show(c)
            local h = now(c)
            assert.is_true(#h > 0, c[1] .. ": no heading in the data")
            assert.is_true(b:IsShown(), c[1] .. ": no button")
            placed(c, b)
            local anyOpen = not all(h, false)
            assert.are.equal(anyOpen and "Collapse all" or "Expand all", b:GetText(), c[1])
            -- (Every heading open first, where all start closed.)
            if not anyOpen then b:Click() end
            assert.are.equal("Collapse all", b:GetText(), c[1])
            b:Click()
            h = now(c)
            assert.is_true(all(h, false), c[1] .. ": not every heading closed")
            assert.are.equal("Expand all", b:GetText(), c[1])
            assert.is_true(b:IsShown(), c[1])
            local closedN = #h
            b:Click()
            h = now(c)
            assert.is_true(all(h, true), c[1] .. ": not every heading open")
            assert.is_true(#h >= closedN, c[1])
            assert.are.equal("Collapse all", b:GetText(), c[1])
            c.nested = #h > closedN
            -- A click on one heading (the last: no heading under it) flips it alone, and the button stays.
            h[#h].onClick()
            local after = now(c)
            assert.are.equal(#h, #after, c[1])
            for i = 1, #after - 1 do assert.is_true(after[i].open, c[1] .. ": heading " .. i) end
            assert.is_false(after[#after].open, c[1] .. ": the last heading did not close")
            assert.are.equal(#h > 1 and "Collapse all" or "Expand all", b:GetText(), c[1])
        end
        -- (Nearly every table shows a heading's arrow to line up with; one too short for it is let off.)
        local aligned, names = 0, {}
        for _, c in ipairs(cases()) do if c.aligned then aligned = aligned + 1 else names[#names + 1] = c[1] end end
        assert.is_true(aligned >= #cases() - 2, "not lined up with an arrow: " .. table.concat(names, ", "))
        -- (What each table shows now, for the /reload: after all of them, as the History by item and by date share
        -- one table's headings, and an Expand all of one is the other's too.)
        for _, c in ipairs(cases()) do
            c[2]()
            seen[c[1]] = opens(now(c))
        end
    end)

    it("opens the headings under one that was closed, and the ones that start closed (the History by date)", function()
        local n = 0
        for _, c in ipairs(cases()) do if c.nested then n = n + 1 end end
        assert.is_true(n >= 5, n .. " tables with headings under headings")
        local found
        for _, c in ipairs(cases()) do if c[1] == "Ledger, History by date" then found = c.nested end end
        assert.is_true(found)
    end)

    it("keeps every table's headings over a /reload of the saved data", function()
        _G.SalvagerDB = ns.db
        wow.fire(ns, "PLAYER_LOGOUT")
        boot(_G.SalvagerDB)
        CASES = nil
        for _, c in ipairs(cases()) do
            if c[6] then
                show(c)
                assert.are.same(seen[c[1]], opens(now(c)), c[1])
            end
        end
    end)

    -- (The monkey, seed 101 of the merge of 0.4.19-0.4.21: the Show list opened while the Ledger was wide, a search
    -- made the window narrower, the list stood out past its right edge: "cut text: Disenchanted".)
    it("makes room for the Charts' filters before its Collapse all when Bands follows Profit (monkey seed 505)", function()
        -- Profit has no search: its Time filter sits at the row's left. Bands has one: the table's room for the
        -- filters before its button is measured with the Time filter back in its place, the same on the first draw.
        if not _G.SalvagerMarketFrame:IsShown() then ns.Market.Toggle() end
        ns.Market.ShowView("profit")
        ns.Market.ShowView("value")   -- (one draw, as a click on the tab)
        local list = ns.Market.list
        assert.is_true(list.marketAll:IsShown())
        local first = list.controlsWidth
        ns.Market.Refresh()
        assert.are.equal(list.controlsWidth, first)
    end)

    it("keeps the Ledger's open Show list inside the window when the window gets narrower", function()
        ledger("purchases", nil, nil)()
        local f, LW = _G.SalvagerLedgerFrame, ns.LedgerWindow
        local pf = ns.db.windows.ledger.purchaseFilter
        pf.search = ""
        LW.Refresh()
        local d
        for _, c in ipairs(LW.bars.purchaseFilters._children) do
            for _, o in ipairs(rawget(c, "options") or {}) do if o[2] == "Not disenchanted" then d = c end end
        end
        assert.is_table(d, "no Show dropdown")
        local wide = f:GetWidth()
        d.scripts.OnClick(d)
        assert.is_true(d.list:IsShown())
        local logged = #(ns.db.log or {})
        pf.search = "no such gear"
        LW.Refresh()
        assert.is_true(f:GetWidth() < wide - 20, string.format("the window did not get narrower (%.0f, was %.0f)",
            f:GetWidth(), wide))
        assert.is_true(d.list:IsShown())
        local wr, lr = check.rect(f), check.rect(d.list)
        assert.is_true(lr.r <= wr.r + 0.5 and lr.l >= wr.l - 0.5, string.format("the list (%.0f..%.0f) is not inside the "
            .. "window (%.0f..%.0f)", lr.l, lr.r, wr.l, wr.r))
        for i = logged + 1, #(ns.db.log or {}) do
            local r = ns.db.log[i]
            assert.is_not_equal("layout", r.cat, tostring(r.msg))
        end
        d:Close()
        pf.search = ""
        LW.Refresh()
    end)

    it("loads saved data from before Collapse all unchanged, and a heading of it flips as before", function()
        local state = { a = true }
        local row = {}
        assert.is_false(ns.HeadingToggle(row, state, "a", nil))
        assert.is_true(ns.HeadingToggle(row, state, "b", nil))
        assert.is_true(ns.HeadingToggle(row, state, "a", nil, true))
        assert.is_false(ns.HeadingToggle(row, state, "c", nil, true))
        assert.are.same({ a = true }, state)
        -- A Collapse all, then a heading seen later follows it once; its own click is kept.
        ns.GroupAll(state, "closed")
        assert.is_false(ns.GroupOpen(state, "b"))
        assert.is_false(ns.GroupOpen(state, "c", true))
        ns.HeadingToggle(row, state, "b", nil)
        row.onClick()
        assert.is_true(ns.GroupOpen(state, "b"))
        assert.is_false(ns.GroupOpen(state, "a"))
        ns.GroupAll(state, "open")
        assert.is_true(ns.GroupOpen(state, "a"))
        assert.is_true(ns.GroupOpen(state, "c", true))
        assert.is_true(ns.GroupOpen(state, "b"))
    end)
end)
