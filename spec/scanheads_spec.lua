-- The Scan tab's group headings look like its other rows (the user, 2026-12-01, UI.md Tables 21): no rule under them,
-- no dark strip, their numbers in their own colours, the high-return tint kept. Every other table keeps the dim
-- headings: the main window's other tabs (the same drawing without VIEWS.deals.plainHeads), the Limits tab and a
-- Widgets.List table.
local wow = require("spec.wow")

describe("Plain headings in the Scan tab only", function()
    local env, ns, W
    local LEGS, CHEAP = 6031, 6033
    local function link(id, name, q, ilvl)
        return "|cff" .. (q == 4 and "a335ee" or "1eff00") .. "|Hitem:" .. id .. "::::::::" .. ilvl .. ":::::|h[" .. name
            .. "]|h|r"
    end
    local function rowOf(id)
        for _, fr in ipairs(env.frames) do
            if rawget(fr, "buy") and fr:IsShown() and fr.item and fr.item.itemID == id then return fr end
        end
    end
    local function walk(x, fn)
        for _, c in ipairs(x._children) do
            if fn(c) then return c end
            local hit = walk(c, fn)
            if hit then return hit end
        end
    end
    local function clickTab(text)
        local b = walk(_G.SalvagerFrame, function(c) return rawget(c, "uiKind") == "tab" and tostring(c.text) == text end)
        assert.is_truthy(b, "no tab " .. text)
        b:Click()
    end

    setup(function()
        env = wow.install()
        env.items[LEGS] = { name = "Ironfeather Leggings", quality = 4, ilvl = 61, classID = 4 }
        env.items[CHEAP] = { name = "Cheap Boots", quality = 2, ilvl = 28, classID = 4 }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        W = ns.Widgets
        for _, m in ipairs(ns.Data.MATERIALS) do
            local p = m.id == 20725 and 600000 or 1000
            ns.db.prices[m.id] = { p = p, t = env.clock }
            ns.History.Add(ns.db.history, m.id, env.clock - 3600, p, p, 10)
            ns.History.Add(ns.db.history, m.id, env.clock - 60, p, p, 10)
        end
        local s = ns.db.settings
        s.priceRescan, s.salvager = 0, "off"
        wow.filters(ns, { gear = "armor", minProfit = 0, minReturn = 0, qualities = { [2] = true, [3] = false, [4] = true } })
        s.dealSort = "profit"
        env.ah.browse = {
            { itemKey = { itemID = LEGS, itemLevel = 61, itemSuffix = 0 }, minPrice = 500000 },
            { itemKey = { itemID = CHEAP, itemLevel = 28, itemSuffix = 0 }, minPrice = 100 },
        }
        env.ah.itemResults[LEGS] = { { auctionID = 701, buyoutAmount = 500000, itemLink = link(LEGS, "Ironfeather Leggings", 4, 61) } }
        env.ah.itemResults[CHEAP] = { { auctionID = 901, buyoutAmount = 100, itemLink = link(CHEAP, "Cheap Boots", 2, 28) },
            { auctionID = 902, buyoutAmount = 1200, itemLink = link(CHEAP, "Cheap Boots", 2, 28) } }
        ns.UI.Show()
        ns.UI.view = "deals"
        ns.Scanner.Scan(true)
        for _ = 1, 300 do
            if ns.Scanner.state == "browsing" then wow.fire(ns, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
            local task = ns.Queue.current
            if task and task.itemKey then wow.fire(ns, "ITEM_SEARCH_RESULTS_UPDATED", task.itemKey) end
            wow.tick(ns, 0.2)
            if ns.Scanner.state == "idle" and not ns.Queue.current then break end
        end
        ns.UI.Refresh()
    end)

    it("a Scan heading: no rule, no dark strip, a light stripe, its numbers in their colours, its tint", function()
        local head = rowOf(CHEAP)
        assert.is_truthy(head and head.item.group, "no Cheap Boots heading")
        assert.is_false(head.headStrip:IsShown())
        assert.is_nil(rawget(head, "headRule"))
        assert.is_true(head.childBg:IsShown())
        local coloured = 0
        for i = 2, #head.cells do
            local t = head.cells[i]:IsShown() and head.cells[i]:GetText() or ""
            assert.are_not.equal(W.HEAD_GREY, t:sub(1, 10), "cell " .. i .. ": " .. t)
            assert.are.equal(W.CellText(head.item.cells[i]), t)
            if t:find("|cff40ff40", 1, true) or t:find("|cffff4040", 1, true) then coloured = coloured + 1 end
        end
        assert.is_true(coloured > 0, "no green or red number on the heading")
        assert.is_true(head.item.high and head.tint:IsShown())
        assert.is_true(head.toggle:IsShown())
    end)

    it("only the Scan's view has the flag; the same drawing without it keeps the dim heading", function()
        local V = ns.UI.VIEWS
        assert.is_true(V.deals.plainHeads)
        for name, v in pairs(V) do
            if name ~= "deals" then assert.is_nil(v.plainHeads, name) end
        end
        V.deals.plainHeads = nil
        ns.UI.Refresh()
        local head = rowOf(CHEAP)
        assert.is_true(head.headStrip:IsShown())
        assert.is_nil(rawget(head, "headRule"))   -- (no line under a heading: the user, 2026-12-01)
        assert.is_false(head.childBg:IsShown())
        assert.are.equal(W.HEAD_GREY, head.cells[5]:GetText():sub(1, 10))
        assert.is_true(head.tint:IsShown())
        V.deals.plainHeads = true
        ns.UI.Refresh()
        assert.is_false(rowOf(CHEAP).headStrip:IsShown())
    end)

    it("a heading in the Limits tab keeps the dim look", function()
        ns.GroupAll(ns.GroupState("limits"), "open")
        clickTab("Limits")
        local found = 0
        for _, fr in ipairs(env.frames) do
            local d = rawget(fr, "data")
            if fr:IsVisible() and type(d) == "table" and d.head and rawget(fr, "headStrip") then
                found = found + 1
                assert.is_true(fr.headStrip:IsShown())
                assert.is_nil(rawget(fr, "headRule"))
            end
        end
        assert.is_true(found > 0, "no Limits heading on show")
        clickTab("Scan")
    end)

    it("a heading in a Widgets.List table keeps the dim look", function()
        local list = W.List(_G.UIParent, {})
        list:SetColumns({ { "Band", 100 }, { "Profit", 60 } })
        local rows = { { cells = { "Armor", "|cff40ff40+3g|r" }, group = true, open = true, onClick = function() end },
            { cells = { "1-15", "|cff40ff40+66c|r" }, indent = 22 } }
        list:SetSource(#rows, function(i) return rows[i] end)
        list.GetWidth = function() return 400 end
        list:Refresh()
        assert.is_true(list.rows[1].headStrip:IsShown())
        assert.is_nil(rawget(list.rows[1], "headRule"))
        assert.is_true(list.titleRule:IsShown())   -- (the one line: under the title row)
        assert.are.equal(W.HEAD_GREY .. "+3g|r", list.rows[1].cells[2]:GetText())
    end)
end)
