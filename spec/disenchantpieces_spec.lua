-- The Disenchant panel after the user's asks of 2026-11-29 (0.4.16): "showing this weird 'Backpack slot X' instead of
-- items" (each piece's row the item itself, its bag place on its hover only), "if there's just one of a particular
-- item it just doesn't expand" (a name of one piece is a plain row, no heading) and "remove the tooltip from the
-- disenchant button, not needed" (none, on or off; SDD 144 has its one exception).
local wow = require("spec.wow")

describe("The Disenchant panel's piece rows and its button (the user, 2026-11-29)", function()
    local env, ns, P, tip
    local BRACERS, CLOAK, DUST = 6001, 6003, 10940
    local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::::::30:::::|h[" .. env.items[id].name .. "]|h|r" end
    local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function put(bag, slot, id)
        env.bagItems[bag .. ":" .. slot] = id
        env.bagLinks[bag .. ":" .. slot] = id and link(id) or nil
        local n = {}
        for _, v in pairs(env.bagItems) do n[v] = (n[v] or 0) + 1 end
        env.bags[BRACERS], env.bags[CLOAK] = n[BRACERS], n[CLOAK]
    end

    setup(function()
        env = wow.install({ layout = true })
        env.items[BRACERS] = { name = "Test Bracers", quality = 2, ilvl = 25, req = 20, classID = 4 }
        env.items[CLOAK] = { name = "Test Cloak", quality = 2, ilvl = 27, req = 22, classID = 4 }
        env.items[DUST] = { name = "Strange Dust", quality = 1, ilvl = 1, classID = 7 }
        env.bagSize = { [0] = 8, [1] = 8 }
        env.bagItems, env.bagLinks = {}, {}
        -- The tooltip keeps what it shows.
        tip = _G.GameTooltip
        tip.lines = {}
        tip.SetOwner = function() tip.lines, tip.shown, tip.link = {}, false, nil end
        tip.SetText = function(_, t) tip.lines = { tostring(t) } end
        tip.AddLine = function(_, t) table.insert(tip.lines, tostring(t)) end
        tip.AddDoubleLine = function(_, a, b) table.insert(tip.lines, tostring(a) .. "  " .. tostring(b)) end
        tip.SetHyperlink = function(_, l) tip.link = l end
        tip.Show = function() tip.shown = true end
        tip.Hide = function() tip.shown = false end
        tip.IsOwned = function() return false end
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        P = ns.DisenchantPanel
        ns.db.prices[DUST] = { p = 100, t = env.clock }
        -- Two Bracers (0:2, 0:5) and one Cloak (0:3).
        put(0, 2, BRACERS) put(0, 3, CLOAK) put(0, 5, BRACERS)
        ns.Ledger.AddPurchase(ns.db.ledger, BRACERS, 2, 1000, 900, env.clock, link(BRACERS))
        ns.Ledger.AddPurchase(ns.db.ledger, CLOAK, 1, 700, 1000, env.clock, link(CLOAK))
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
        P.Show()
    end)

    local function hover(fr)
        tip.lines, tip.shown, tip.link = {}, false, nil
        fr.scripts.OnEnter(fr)
        local out = { shown = tip.shown, lines = tip.lines, link = rawget(tip, "link") }
        fr.scripts.OnLeave(fr)
        return out
    end

    it("shows each piece as the item itself (its link), never its bag place; the place is on its hover", function()
        local top = P.Rows()
        for _, r in ipairs(top) do
            assert.is_nil(plain(r.cells[1]):find("slot", 1, true), "a bag place in the first column: " .. plain(r.cells[1]))
            if not r.group then
                assert.is_truthy(tostring(r.cells[1]):find("|Hitem:", 1, true), "not the item link: " .. plain(r.cells[1]))
                assert.is_number(r.itemID)                              -- (its icon)
            end
        end
        -- On screen: a piece's row, its hover the item and where it is.
        local list = P.bags
        list:Refresh()
        local seen = 0
        for _, row in ipairs(list.rows) do
            local d = row:IsShown() and row.data
            if d and not d.group then
                seen = seen + 1
                assert.is_truthy(tostring(row.cells[1]:GetText()):find("|Hitem:", 1, true))
                -- (The item over its name only, UI.md Tables 28; the bag place over the whole row.)
                local t = hover(row.nameArea)
                assert.is_truthy(tostring(t.link):find("|Hitem:", 1, true))
                assert.is_truthy(table.concat(t.lines, "\n"):find("In your bags: Backpack, slot", 1, true))
                t = hover(row)
                assert.is_nil(t.link, "the item's tooltip over another cell")
                assert.is_truthy(table.concat(t.lines, "\n"):find("In your bags: Backpack, slot", 1, true))
            end
        end
        assert.are.equal(3, seen)
    end)

    it("makes a name of one piece a plain row with no heading; two pieces a heading with their two rows", function()
        local top = P.Rows()
        local headings, cloak, under = 0, nil, 0
        for i, r in ipairs(top) do
            if r.group then
                headings = headings + 1
                assert.are.equal("Test Bracers  2 pieces", plain(r.cells[1]))
                assert.is_truthy(r.onClick)                             -- (it opens and closes)
                for k = i + 1, #top do
                    if top[k].indent and top[k].itemID == BRACERS then under = under + 1 end
                end
            elseif r.itemID == CLOAK then
                cloak = r
            end
        end
        assert.are.equal(1, headings)
        assert.are.equal(2, under)
        assert.is_table(cloak, "the Cloak's row")
        assert.is_nil(cloak.indent)
        assert.is_nil(cloak.group)
        assert.is_nil(cloak.onClick)                                    -- (nothing to open)
        assert.are.equal(ns.Money(700), cloak.cells[3])
        -- (Its row on screen has no open/close sign.)
        for _, row in ipairs(P.bags.rows) do
            if row:IsShown() and row.data == cloak and row.toggle then assert.is_false(row.toggle:IsShown()) end
        end
    end)

    -- (Off for any reason but the missing boost of "Arcane Salvager Buff Protection" too: the footer says why, SDD 144.)
    it("has no tooltip on its Disenchant button, on or off", function()
        local b = P.button
        P.Update()
        assert.is_nil(rawget(b, "reason"))
        assert.is_false(hover(b).shown)
        P.state.loot = true                                             -- (off: the loot window is open)
        P.Update()
        assert.are.equal("The loot window is open: take the loot first.", b.reason)
        assert.is_false(hover(b).shown)
        P.state.loot = false
        P.Update()
    end)
end)
