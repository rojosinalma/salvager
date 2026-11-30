-- The game's item tooltip only over an item's name (the user, 2026-11-30: "Make it everywhere that the normal tooltip
-- for items only shows when hovering the item name, not the entire row"; UI.md Tables 28). Every table that shows
-- items: the shared one (Widgets.List), the cards (Widgets.CardList: the Odds) and the main window's own table. The
-- rest of the row keeps the row's own lines, its highlight and its click.
local wow = require("spec.wow")

describe("The item tooltip is on the name only (UI.md Tables 28)", function()
    local env, ns, tip
    local DUST = 10940

    setup(function()
        env = wow.install({ layout = true })
        env.items[DUST] = { name = "Strange Dust", quality = 1, ilvl = 1, classID = 7 }
        tip = _G.GameTooltip
        tip.SetOwner = function() tip.lines, tip.shown, tip.itemLink = {}, false, nil end
        tip.SetText = function(_, t) tip.lines = { tostring(t) } end
        tip.AddLine = function(_, t) table.insert(tip.lines, tostring(t)) end
        tip.AddDoubleLine = function(_, a, b) table.insert(tip.lines, tostring(a) .. "  " .. tostring(b)) end
        tip.SetHyperlink = function(_, l) tip.itemLink = l end
        tip.Show = function() tip.shown = true end
        tip.Hide = function() tip.shown = false end
        tip.IsOwned = function() return false end
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    -- What a hover over `fr` shows: shown, its lines, the item it links (nil: no item tooltip).
    local function hover(fr)
        tip.lines, tip.shown, tip.itemLink = {}, false, nil
        fr.scripts.OnEnter(fr)
        local out = { shown = tip.shown, text = table.concat(tip.lines, "\n"), link = rawget(tip, "itemLink") }
        fr.scripts.OnLeave(fr)
        return out
    end

    -- The name area lies over the first cell, keeps the row's highlight while hovered and passes its click on.
    local function checkArea(row, area, clicked)
        assert.is_table(area, "no name area")
        assert.is_true(area:IsShown(), "the name area is hidden on an item's row")
        assert.are.equal(row, area:GetParent())
        local p = rawget(area, "points") or {}
        local onCell = false
        for _, pt in ipairs(p) do for _, v in ipairs(pt) do if v == row.cells[1] then onCell = true end end end
        assert.is_true(onCell, "the name area is not on the name cell")
        local locked = false
        local lock, unlock = row.LockHighlight, row.UnlockHighlight
        row.LockHighlight = function() locked = true end
        row.UnlockHighlight = function() locked = false end
        area.scripts.OnEnter(area)
        assert.is_true(locked, "the row lost its highlight over the name")
        area.scripts.OnLeave(area)
        assert.is_false(locked)
        row.LockHighlight, row.UnlockHighlight = lock, unlock
        local before = clicked()
        area:Click("LeftButton")
        assert.are.equal(before + 1, clicked(), "a click on the name is not a click on the row")
    end

    it("Widgets.List: the item over the name, the row's own lines elsewhere", function()
        local clicks = 0
        local link = "|cffffffff|Hitem:" .. DUST .. "::|h[Strange Dust]|h|r"
        local rows = {
            { cells = { link, "3" }, itemID = DUST, link = link, hover = "In your bags: Backpack, slot 2",
                onClick = function() clicks = clicks + 1 end },
        }
        local list = ns.Widgets.List(_G.UIParent, {})
        list:SetColumns({ { "Material", 100 }, { "Units", 40 } })
        list:SetSource(#rows, function(i) return rows[i] end)
        list.GetWidth = function() return 400 end
        list:Refresh()
        local row = list.rows[1]
        assert.are.equal(rows[1], row.data)
        local name = hover(row.nameArea)
        assert.are.equal(link, name.link)
        assert.is_truthy(name.text:find("In your bags: Backpack, slot 2", 1, true), name.text)
        local other = hover(row)
        assert.is_nil(other.link, "the item's tooltip over another cell")
        assert.is_true(other.shown, "the row's own line is gone")
        assert.is_truthy(other.text:find("In your bags: Backpack, slot 2", 1, true), other.text)
        checkArea(row, row.nameArea, function() return clicks end)
        -- A row with only its item (nothing of its own): nothing over the other cells.
        rows[1].hover = nil
        list:Refresh()
        assert.is_false(hover(row).shown)
        assert.are.equal(link, hover(row.nameArea).link)
        -- A row with no item: no name area, no item tooltip.
        rows[1] = { cells = { "Total", "3" } }
        list:Refresh()
        assert.is_false(row.nameArea:IsShown())
        assert.is_nil(hover(row).link)
    end)

    it("Widgets.CardList (the Odds): the item over the name, the row's lines elsewhere", function()
        local clicks = 0
        local stack = ns.Widgets.CardList(_G.UIParent)
        stack:SetColumns({ { "Material", 150 }, { "Results", 50 } })
        stack:SetCards({ { title = "Band", rows = {
            { cells = { "Strange Dust", "3" }, itemID = DUST, lines = { "Results: 3 of your 4 disenchants" },
                onClick = function() clicks = clicks + 1 end },
        } } })
        stack.GetWidth = function() return 500 end
        stack:Refresh()
        local row = stack.cards[1].rows[1]
        assert.is_table(row, "no card row")
        local name = hover(row.nameArea)
        assert.are.equal("item:" .. DUST, name.link)
        assert.is_truthy(name.text:find("Results: 3 of your 4", 1, true), name.text)
        local other = hover(row)
        assert.is_nil(other.link, "the item's tooltip over another cell")
        assert.is_truthy(other.text:find("Results: 3 of your 4", 1, true), other.text)
        checkArea(row, row.nameArea, function() return clicks end)
    end)

    it("the main window's table: the item over the name, nothing of the item elsewhere", function()
        ns.db.settings.materialsDataOnly = false
        for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = { p = 1000, t = env.clock } end
        ns.UI.Show()
        ns.UI.ShowView("materials")
        local row
        for _, r in ipairs(ns.UI.rows) do if r:IsShown() and r.item and r.item.itemID then row = r break end end
        assert.is_table(row, "no material row")
        local name = hover(row.nameArea)
        assert.are.equal("item:" .. row.item.itemID, name.link:match("item:%d+"))
        local other = hover(row)
        assert.is_nil(other.link, "the item's tooltip over another cell")
        local clicks = 0
        local realClick = ns.RowClick
        ns.RowClick = function() clicks = clicks + 1 end
        checkArea(row, row.nameArea, function() return clicks end)
        ns.RowClick = realClick
        _G.SalvagerFrame:Hide()
    end)
end)
