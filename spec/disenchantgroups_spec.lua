-- Since 0.4.64 (the user, 2026-12-01: "Dont group items in the disenchant window and make the column for expected
-- profit be just one line with all three ranges"; SDD 173) In your bags has one row per piece, no headings, and its
-- Expected profit is one line. The pinned totals of Results stay. Before:
-- The Disenchant panel after the user's two asks of 2026-11-29 (SDD 112, 0.4.14): "group items in that window by name
-- and make them collapsible" (In your bags: a heading per name with its count and totals, its pieces under it, open
-- and closed with ns.HeadingToggle, remembered) and "keep the bottom line totals of the results as the first line
-- fixed" (Results: its totals the first row, pinned under the titles while the rows scroll and when a column sorts).
-- Then (0.4.16): each piece's row the item itself, not its bag place; a name of one piece a plain row, no heading.
local wow = require("spec.wow")

describe("The Disenchant panel's rows and pinned totals", function()
    local env, ns, P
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
    local function boot(db)
        env = wow.install({ layout = true })
        env.items[BRACERS] = { name = "Test Bracers", quality = 2, ilvl = 25, req = 20, classID = 4 }
        env.items[CLOAK] = { name = "Test Cloak", quality = 2, ilvl = 27, req = 22, classID = 4 }
        env.items[DUST] = { name = "Strange Dust", quality = 1, ilvl = 1, classID = 7 }
        env.bagSize = { [0] = 8, [1] = 8 }
        env.bagItems, env.bagLinks = {}, {}
        _G.SalvagerDB = db
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        P = ns.DisenchantPanel
        ns.db.prices[DUST] = { p = 100, t = env.clock }
        -- Bracers in 0:2, 0:5 and 1:1; a Cloak in 0:3 (bag order: Bracers first).
        put(0, 2, BRACERS) put(0, 3, CLOAK) put(0, 5, BRACERS) put(1, 1, BRACERS)
    end

    setup(function()
        boot(nil)
        ns.Ledger.AddPurchase(ns.db.ledger, BRACERS, 3, 1500, 900, env.clock, link(BRACERS))
        ns.Ledger.AddPurchase(ns.db.ledger, CLOAK, 1, 700, 1000, env.clock, link(CLOAK))
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
    end)

    local function heads(top)
        local out = {}
        for _, r in ipairs(top) do if r.group then out[#out + 1] = r end end
        return out
    end

    it("lists each piece as its own row in bag order, never grouped (the user, 2026-12-01)", function()
        local top, _, pieces = P.Rows()
        assert.are.equal(4, #pieces)
        assert.are.equal(0, #heads(top))
        assert.are.same({ "[Test Bracers]", "[Test Cloak]", "[Test Bracers]", "[Test Bracers]" }, (function()
            local t = {}
            for i, r in ipairs(top) do t[i] = plain(r.cells[1]):gsub("|H.-|h", ""):gsub("|h", "") end
            return t
        end)())
        for _, r in ipairs(top) do
            assert.is_nil(r.indent)
            assert.is_nil(r.open)
            assert.is_nil(r.onClick)
        end
        assert.are.equal(ns.Money(500), top[1].cells[3])
        assert.are.equal(ns.Money(700), top[2].cells[3])
        -- The next piece: the first in the bags, its row with the band; the button aims at it.
        assert.is_true(top[1].picked)
        assert.are.equal(0, P.button:GetAttribute("target-bag"))
        assert.are.equal(2, P.button:GetAttribute("target-slot"))
        -- A heading closed before 0.4.64 hides nothing.
        ns.GroupState("disenchant.bags")["Test Bracers"] = true
        assert.are.equal(4, #(P.Rows()))
        assert.is_nil(P.bagsAll)                                         -- (no Collapse all: nothing opens or closes)
    end)

    it("shows Expected profit on one line: pessimistic / average / optimistic", function()
        local p = { itemID = BRACERS, link = link(BRACERS), each = 500, ev = 900, t = env.clock, j = { lo = 300, hi = 1400 } }
        local top = P.Rows({ { p = p, link = p.link, itemID = BRACERS } }, { done = {}, mail = {} })
        local cell = top[1].cells[5]
        assert.is_nil(cell:find("\n", 1, true))
        assert.are.equal(ns.SignedProfit(-200) .. P.RANGE_SEP .. ns.SignedProfit(400) .. P.RANGE_SEP .. ns.SignedProfit(900), cell)
        assert.are.equal(" / ", plain(P.RANGE_SEP))
        -- Its column: one line high, the three named under its title, still an estimate with its formula.
        local col = P.BAG_COLS[5]
        assert.is_nil(col.stack)
        assert.are.equal("low / avg / high", col.sub)
        assert.are.equal("estimate", col.kind)
        assert.is_truthy(col.formula:find("EDV - PP", 1, true))
        assert.are.equal(22, ns.Widgets.RowHeightOf(top[1], 22))
        -- The three equal (one outcome): the value alone.
        p.j = { lo = 900, hi = 900 }
        top = P.Rows({ { p = p, link = p.link, itemID = BRACERS } }, { done = {}, mail = {} })
        assert.are.equal(ns.SignedProfit(400), top[1].cells[5])
    end)

    it("keeps the Results totals the first row, under the titles, while the rows scroll and when a column sorts", function()
        local rows = { { bold = true, pinned = true, rule = "under", cells = { "Total: 30 pieces", "1g", "", "", "", "" } } }
        for i = 1, 30 do
            rows[#rows + 1] = { cells = { "Piece " .. i, tostring(i * 100), "", tostring(i), "", "" } }
        end
        P.Show()
        local list = P.results
        list:SetSource(#rows, function(i) return rows[i] end)
        list:SetHeight(22 * 6)
        list.offset = 0
        list:Refresh()
        assert.is_true(list.rows[1].data.pinned)
        assert.are.equal("Piece 1", list.rows[2].data.cells[1])
        list.offset = 3                                                 -- (scrolled: the totals stay)
        list:Refresh()
        assert.are.equal(3, list.offset)
        assert.is_true(list.rows[1].data.pinned)
        assert.are.equal("Piece 4", list.rows[2].data.cells[1])
        assert.is_true(list.rows[1].rules[1]:IsShown())                 -- (the line under the totals)
        list.offset = 999                                               -- (the end: the last piece shows)
        list:Refresh()
        assert.is_true(list.rows[1].data.pinned)
        local last
        for _, r in ipairs(list.rows) do if r:IsShown() then last = r.data end end
        assert.are.equal("Piece 30", last.cells[1])
        list.onSortChanged = function() list:Refresh() end             -- (the panel would build its own rows)
        list:SortBy(2)                                                  -- (a sort: the totals stay first)
        list.offset = 0
        list:Refresh()
        assert.is_true(list.rows[1].data.pinned)
        assert.are_not.equal("Piece 1", list.rows[2].data.cells[1])
        list:SortBy(2)
        assert.is_true(list.rows[1].data.pinned)
        list.onSortChanged = nil
        ns.db.sorts["disenchant.results"] = nil
        P.Refresh()
    end)
end)
