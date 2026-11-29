-- The Disenchant panel after the user's two asks of 2026-11-29 (SDD 112, 0.4.14): "group items in that window by name
-- and make them collapsible" (In your bags: a heading per name with its count and totals, its pieces under it, open
-- and closed with ns.HeadingToggle, remembered) and "keep the bottom line totals of the results as the first line
-- fixed" (Results: its totals the first row, pinned under the titles while the rows scroll and when a column sorts).
local wow = require("spec.wow")

describe("The Disenchant panel's groups and pinned totals", function()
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

    it("groups the pieces by name: a heading each with its count and totals, the pieces under it", function()
        local top, _, pieces = P.Rows()
        assert.are.equal(4, #pieces)
        local h = heads(top)
        assert.are.equal(2, #h)
        assert.are.equal("Test Bracers  3 pieces", plain(h[1].cells[1]))
        assert.are.equal("Test Cloak  1 piece", plain(h[2].cells[1]))   -- (one piece: a heading too, one look)
        assert.are.equal(ns.Money(1500), h[1].cells[3])                 -- paid: 3 x 500
        assert.are.equal(ns.Money(2700), h[1].cells[4])                 -- avg value: 3 x 900
        assert.are.equal(ns.Money(700), h[2].cells[3])
        -- Rows: Bracers heading, its three pieces (where each is), the Cloak heading, its piece.
        assert.are.same({ "Test Bracers  3 pieces", "Backpack, slot 2", "Backpack, slot 5", "Bag 1, slot 1",
            "Test Cloak  1 piece", "Backpack, slot 3" }, (function()
                local t = {}
                for i, r in ipairs(top) do t[i] = plain(r.cells[1]) end
                return t
            end)())
        for _, r in ipairs(top) do
            if not r.group then assert.are.equal(22, r.indent) end
        end
        -- The next piece: the first Bracers, its row with the band; the button aims at it.
        assert.is_true(top[2].picked)
        assert.are.equal(0, P.button:GetAttribute("target-bag"))
        assert.are.equal(2, P.button:GetAttribute("target-slot"))
    end)

    it("closes a heading at a click: its pieces hidden, its totals kept; the button takes an open group's piece", function()
        P.Show()
        local top = P.Rows()
        heads(top)[1].onClick()                                         -- (the whole row: Widgets.List's OnClick)
        top = P.Rows()
        local h = heads(top)
        assert.is_false(h[1].open)
        assert.is_true(h[2].open)
        assert.are.equal(3, #top)                                       -- Bracers (closed), Cloak, its piece
        assert.are.equal("Test Bracers  3 pieces", plain(top[1].cells[1]))
        assert.are.equal(ns.Money(1500), top[1].cells[3])               -- (a closed heading keeps its totals)
        -- The next piece is the Cloak's, in an open group: its row shows, with the band.
        assert.are.equal(3, P.button:GetAttribute("target-slot"))
        assert.is_true(top[3].picked)
        assert.truthy(plain(P.nextLabel:GetText()):find("Test Cloak", 1, true))
        -- Every group closed: the first group's first piece, its heading banded, the footer names it.
        heads(top)[2].onClick()
        top = P.Rows()
        assert.are.equal(2, #top)
        assert.are.equal(2, P.button:GetAttribute("target-slot"))
        assert.is_true(top[1].picked)
        assert.truthy(plain(P.nextLabel:GetText()):find("Test Bracers", 1, true))
        heads(top)[2].onClick()                                         -- (the Cloak open again)
    end)

    it("remembers the closed heading over a /reload", function()
        local db = _G.SalvagerDB
        assert.is_true(db.groups["disenchant.bags"]["Test Bracers"])
        boot(db)
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
        local top = P.Rows()
        assert.is_false(heads(top)[1].open)
        assert.is_true(heads(top)[2].open)
        heads(top)[1].onClick()
        assert.is_true(heads(P.Rows())[1].open)
    end)

    it("sorts inside each group, the headings in the sort's order", function()
        local top = P.Rows()
        local sorted = ns.Widgets.SortRows(top, 3, false)                -- Paid, lowest first
        assert.are.equal("Test Cloak  1 piece", plain(sorted[1].cells[1]))
        assert.are.equal("Backpack, slot 3", plain(sorted[2].cells[1]))
        assert.are.equal("Test Bracers  3 pieces", plain(sorted[3].cells[1]))
        for i = 4, 6 do assert.is_nil(sorted[i].group) end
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
