-- The breakdown windows (the user, 2026-12-01): "Salvager Materials Breakdown" and "Salvager Gear Breakdown", opened by
-- a click on a material or a gear anywhere; their tables in the order By gear / By material, By item level band,
-- Auction house (no sellers); a click on a band's range anywhere opens that band's odds in a window of its own.
local wow = require("spec.wow")

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function titlesOf(list)
    local out = {}
    for i, c in ipairs(list.columns) do out[i] = c[1] end
    return out
end

describe("The breakdown windows (the user, 2026-12-01)", function()
    local env, ns, D
    local BOOTS, SWORD, DUST, ESSENCE = 7001, 7002, 11083, nil
    local LINK = "|cff1eff00|Hitem:7001::::::::60:::::|h[Test Boots]|h|r"

    setup(function()
        env = wow.install({ layout = true })
        env.items[BOOTS] = { name = "Test Boots", quality = 2, ilvl = 28, classID = 4 }
        env.items[SWORD] = { name = "Test Sword", quality = 2, ilvl = 28, classID = 2 }
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        D = ns.Data
        ESSENCE = D.MATERIALS[#D.MATERIALS].id
        for id in pairs(D.MATERIAL_BY_ID) do if id ~= DUST and D.MaterialRank(id) > D.MaterialRank(DUST) then ESSENCE = id break end end
        local L = ns.db.ledger
        -- Three disenchants of the boots (two with a recorded purchase), one of the sword.
        L.disenchants[#L.disenchants + 1] = { t = env.clock - 30, itemID = BOOTS, link = LINK, quality = 2, classID = 4,
            band = 30, ilvl = 28, got = { [DUST] = 2 }, vals = { [DUST] = 900 }, value = 900, cost = 600, costKnown = true }
        L.disenchants[#L.disenchants + 1] = { t = env.clock - 20, itemID = BOOTS, link = LINK, quality = 2, classID = 4,
            band = 30, ilvl = 28, got = { [DUST] = 3, [ESSENCE] = 1 }, vals = { [DUST] = 1350, [ESSENCE] = 450 },
            value = 1800, cost = 1000, costKnown = true }
        L.disenchants[#L.disenchants + 1] = { t = env.clock - 10, itemID = BOOTS, link = LINK, quality = 2, classID = 4,
            band = 30, ilvl = 28, got = { [DUST] = 1 }, vals = { [DUST] = 450 }, value = 450 }
        L.disenchants[#L.disenchants + 1] = { t = env.clock - 5, itemID = SWORD, quality = 2, classID = 2, band = 30,
            ilvl = 28, got = { [DUST] = 4 }, vals = { [DUST] = 1800 }, value = 1800, cost = 700, costKnown = true }
    end)

    it("sums a gear's disenchants per material and per band (Ledger.GearBreakdown)", function()
        local b = ns.Ledger.GearBreakdown(ns.db.ledger, BOOTS)
        assert.are.same({ 3, 2, 1600, 2700, 7 }, { b.all, b.known, b.paid, b.got, b.units })
        assert.are.equal(2, #b.mats)
        assert.are.equal(DUST, b.mats[1].id)                         -- the materials' order (UI.md Tables 16)
        assert.are.same({ 3, 6, 5 }, { b.mats[1].gave, b.mats[1].units, b.mats[1].knownUnits })
        assert.are.same({ 1, 1, 1 }, { b.mats[2].gave, b.mats[2].units, b.mats[2].knownUnits })
        assert.are.equal(1600, b.mats[1].cost + b.mats[2].cost)      -- the purchase prices, shared over the materials
        -- (SDD 178: by their value at the disenchants, over this gear's own purchases: 1600 x 2250 / 2700, x 450 / 2700.)
        assert.are.same({ 1333, 267 }, { b.mats[1].cost, b.mats[2].cost })
        assert.are.equal(1333, ns.Ledger.Breakdown(ns.db.ledger, DUST).items[1].cost)
        assert.are.equal(1, #b.bands)
        assert.are.same({ 2, 4, 30, 3, 2, 1600, 2700, 7 }, { b.bands[1].quality, b.bands[1].classID, b.bands[1].band,
            b.bands[1].all, b.bands[1].known, b.bands[1].paid, b.bands[1].got, b.bands[1].units })
        assert.are.equal(0, ns.Ledger.GearBreakdown(ns.db.ledger, 9999).all)
    end)

    it("tells a material, a gear and a band apart, and a row with its own click keeps it", function()
        assert.are.equal("material", ns.RowKind({ itemID = DUST }))
        assert.are.equal("gear", ns.RowKind({ itemID = BOOTS }))
        assert.are.equal("gear", ns.RowKind({ link = LINK }))
        assert.are.equal("band", ns.RowKind({ bandRef = { quality = 2, classID = 4, band = 30 } }))
        assert.is_nil(ns.RowKind({ cells = { "x" } }))
        assert.is_nil(ns.RowKind({ itemID = D.SALVAGER_ITEMS and D.SALVAGER_ITEMS[1] and D.SALVAGER_ITEMS[1].id or 0 }))
        assert.is_nil(ns.RowHint({ itemID = BOOTS, onClick = function() end }))
        assert.is_truthy(ns.RowHint({ itemID = BOOTS }):find("gear", 1, true))
        assert.is_truthy(ns.RowHint({ bandRef = { quality = 2, band = 30 } }):find("odds", 1, true))
    end)

    it("names the windows Salvager Materials Breakdown and Salvager Gear Breakdown", function()
        assert.are.equal("material", ns.RowClick({ itemID = DUST }))
        assert.is_true(_G.SalvagerBreakdownFrame:IsShown())
        assert.are.equal("Salvager Materials Breakdown", _G.SalvagerBreakdownFrame.titleText:GetText())
        assert.are.equal("gear", ns.RowClick({ itemID = BOOTS, link = LINK }))
        assert.is_true(_G.SalvagerGearBreakdownFrame:IsShown())
        assert.are.equal("Salvager Gear Breakdown", _G.SalvagerGearBreakdownFrame.titleText:GetText())
    end)

    it("orders the material's tables By gear, By item level band, Auction house; no seller column", function()
        ns.Breakdown.Open(DUST)
        local s = ns.Breakdown.stack
        assert.is_truthy(plain(s.titles[1]:GetText()):find("^By gear"))
        assert.are.equal("By item level band", plain(s.titles[2]:GetText()))
        assert.is_truthy(plain(s.titles[3]:GetText()):find("^Auction house"))
        assert.are.equal("Gear", s.lists[1].columns[1][1])
        assert.are.equal("Band", s.lists[2].columns[1][1])
        assert.are.same({ "Price each", "Yours", "Units", "Total units up to here" }, titlesOf(s.lists[3]))
        -- Top to bottom on the screen.
        assert.is_true(s.lists[1]:GetTop() > s.lists[2]:GetTop() and s.lists[2]:GetTop() > s.lists[3]:GetTop())
        -- Its gear rows open the Gear Breakdown, its band rows the band's odds.
        local gear = s.lists[1].getRow(1)
        assert.are.equal("gear", ns.RowKind(gear))
        local band
        for i = 1, rawget(s.lists[2], "count") do
            local r = s.lists[2].getRow(i)
            if r.bandRef and r.bandRef.classID == 4 then band = r end
        end
        assert.are.same({ quality = 2, classID = 4, band = 30 }, band.bandRef)
        assert.is_nil(band.onClick)
    end)

    it("orders the gear's tables By material, By item level band, Auction house; no seller column", function()
        ns.Scanner.deals[#ns.Scanner.deals + 1] = { auctionID = 991, itemID = BOOTS, link = LINK, buyout = 500, value = 800,
            profit = 300, ilvl = 28, quality = 2, classID = 4 }
        ns.GearBreakdown.Open(BOOTS, LINK)
        local s = ns.GearBreakdown.stack
        assert.are.equal("By material", plain(s.titles[1]:GetText()))
        assert.are.equal("By item level band", plain(s.titles[2]:GetText()))
        assert.is_truthy(plain(s.titles[3]:GetText()):find("^Auction house"))
        assert.are.equal("Material", s.lists[1].columns[1][1])
        assert.are.equal("Band", s.lists[2].columns[1][1])
        for _, t in ipairs(titlesOf(s.lists[3])) do assert.is_nil(t:lower():find("seller", 1, true)) end
        assert.is_true(s.lists[1]:GetTop() > s.lists[2]:GetTop() and s.lists[2]:GetTop() > s.lists[3]:GetTop())
        -- By material: the dust first, 3 of 3 disenchants, 6 units, 2.00 on average; a click opens its breakdown.
        local dust = s.lists[1].getRow(1)
        assert.are.same({ "Soul Dust", "3", "100%", "6", "2.00" }, { plain(dust.cells[1]), plain(dust.cells[2]),
            plain(dust.cells[3]), plain(dust.cells[4]), plain(dust.cells[5]) })
        assert.are.equal("material", ns.RowKind(dust))
        -- By band: its one band, a click opens its odds.
        local band
        for i = 1, rawget(s.lists[2], "count") do
            local r = s.lists[2].getRow(i)
            if r.bandRef then band = r end
        end
        assert.are.same({ "3", "7", plain(ns.Money(1600)), plain(ns.Money(2700)), "+" .. plain(ns.Money(1100)) },
            { plain(band.cells[2]), plain(band.cells[3]), plain(band.cells[4]), plain(band.cells[5]), plain(band.cells[6]) })
        assert.are.equal("band", ns.RowKind(band))
        -- Auction house: its auction in the Scan list; the click is its Gear Details.
        local auction = s.lists[3].getRow(1)
        assert.are.equal(plain(ns.Money(500)), plain(auction.cells[1]))
        assert.are.equal("+" .. plain(ns.Money(300)), plain(auction.cells[4]))
        assert.is_function(auction.onClick)
        ns.Scanner.deals[#ns.Scanner.deals] = nil
        ns.GearBreakdown.Refresh()
        assert.is_truthy(plain(s.lists[3].getRow(1).cells[1]):find("No auction of this gear", 1, true))
    end)

    it("opens one band's odds in a window of its own from a band's row, whatever the Reports' filters say", function()
        local x = ns.Odds.Filter()
        x.qualities[2] = false   -- (the Reports' Odds tab hides Uncommon)
        assert.are.equal("band", ns.RowClick({ bandRef = { quality = 2, classID = 4, band = 30 } }))
        local win = _G.SalvagerBandOddsFrame
        assert.is_true(win:IsShown())
        assert.are.equal("Salvager Disenchant Odds", win.titleText:GetText())
        local cards = ns.Odds.BandCards(ns.Odds.bandWin.ref)
        assert.are.equal(1, #cards)
        assert.are.same({ 2, 4, 30 }, { cards[1].band.quality, cards[1].band.classID, cards[1].band.band })
        assert.are.equal(plain(ns.BandShort(2, 4, 30)), plain(cards[1].title))
        assert.is_true(#cards[1].rows > 0)
        -- A row with no gear type (the Limits: Armor and Weapons in one row): both cards.
        local both = ns.Odds.BandCards({ quality = 2, band = 30 })
        assert.are.equal(2, #both)
        x.qualities[2] = true
        -- Sized to its card both ways, no strip left empty (the user, 2026-12-02); the ⋮ and the "?" in the card's
        -- title band, top right, the ⋮ right of the "?"; no scroll bar and no room kept for one: it fits the screen.
        local stack = ns.Odds.bandWin.stack
        assert.is_true(stack.barOff)
        assert.are.equal(32 + stack.contentHeight + 14, win:GetHeight())
        assert.are.equal(stack.fitWidth + 24, win:GetWidth())
        local card = stack.cards[1]
        assert.are.equal(card, stack.chooser:GetParent())
        assert.is_true(stack.chooser:IsShown())
        local function point(region)
            local p = region.points[#region.points]
            return { p[1], p[2], p[4], p[5] }
        end
        assert.are.same({ "TOPRIGHT", card, -5, -5 }, point(stack.chooser))
        assert.are.same({ "TOPRIGHT", card, -25, -4 }, point(card.more))
        -- Its "?" box: the money only. The band window has no general "?".
        assert.is_truthy(table.concat(cards[1].more(), " "):find("EDV now", 1, true))
        assert.is_nil(table.concat(cards[1].more(), " "):find("Learning: ", 1, true))
        local function helps(frame, out)
            for _, c in ipairs(frame._children) do
                if rawget(c, "panel") and rawget(c, "Refit") then out[#out + 1] = c end
                helps(c, out)
            end
            return out
        end
        assert.are.equal(0, #helps(win, {}))
        -- Every table of bands grouped the one way carries the band on its rows (ns.GroupedRows).
        local rows = ns.GroupedRows({ { quality = 3, classID = 2, band = 35 } }, function() return { cells = { "" } } end)
        assert.are.same({ quality = 3, classID = 2, band = 35 }, rows[#rows].bandRef)
        -- The Limits' band rows too.
        local n = 0
        for _, r in ipairs(ns.LimitsWindow.Rows and ns.LimitsWindow.Rows() or {}) do
            if r.limits then
                n = n + 1
                assert.are.equal("band", ns.RowKind(r))
            end
        end
        win:Hide()
    end)

    it("calls the actual return Actual Return (the user, 2026-12-01), a calculated value by its name", function()
        assert.is_nil(ns.Widgets.KindProblem({ "Actual Return (AR %)", 50, kind = "calculated", formula = "AP / PP x 100" }))
        for _, file in ipairs({ "ReportsWindow", "GearWindow" }) do
            local fh = assert(io.open("Salvager/" .. file .. ".lua"))
            local src = fh:read("*a")
            fh:close()
            assert.is_nil(src:find("Calculated actual return", 1, true), file)
            assert.is_truthy(src:find("Actual Return (AR %)", 1, true), file)
        end
    end)
end)
