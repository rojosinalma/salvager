-- The Materials cells the picture review of 2026-11-28 found (SDD 139c): a signed Profit has its sign (UI.md Tables 7),
-- Sold is white like Listed (gold is the titles' colour), a price below the break-even is not red (a price is no signed
-- number: the Profit says the loss), every cell has its own colour code (a reused font string drew a 10 minute age in
-- the orange of the stale one before it), the scan buttons are off with the reason while they cannot scan (Actions 3),
-- the Breakdown's tables hold one value per cell (Tables 1), the Arcane Salvager tab's statement says a price's mark.
local wow = require("spec.wow")

describe("Materials cells (SDD 139c)", function()
    local env, ns, D
    local WHITE, GREY, GREEN, RED, ORANGE = "ffffffff", "ff808080", "ff40ff40", "ffff4040", "ffff8040"

    local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function colourOf(t) return (tostring(t or ""):match("^|c(%x%x%x%x%x%x%x%x)") or "own"):lower() end
    local function rowOf(rows, id) for _, r in ipairs(rows) do if r.itemID == id then return r end end end

    setup(function()
        env = wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        D = ns.Data
        ns.db.settings.materialsDataOnly = false
    end)

    before_each(function()
        for _, m in ipairs(D.MATERIALS) do ns.db.prices[m.id], ns.db.ledger.stock[m.id] = nil, nil end
        ns.db.listings.rows = {}
    end)

    it("signs the Profit: + green, - red; Sold white; a price under the break-even white", function()
        local VD, DREAM = D.DUST.vision, D.DUST.dream
        ns.db.prices[VD] = { p = 1000, t = env.clock - 60 }
        ns.db.prices[DREAM] = { p = 1000, t = env.clock - 60 }
        ns.db.ledger.stock[VD] = { qty = 2, cost = 1000, unknown = 0 }      -- 5s each: a gain of 4s 50c
        ns.db.ledger.stock[DREAM] = { qty = 2, cost = 3000, unknown = 0 }   -- 15s each: under the break-even
        ns.db.listings.rows = { { itemID = VD, qty = 3, sold = true }, { itemID = VD, qty = 2 } }
        local rows = ns.Materials.Rows()
        local vd, dream = rowOf(rows, VD), rowOf(rows, DREAM)
        assert.are.equal(GREEN, colourOf(vd.cells[10]))
        assert.are.equal("+" .. plain(ns.Money(450)), plain(vd.cells[10]))
        assert.are.equal(RED, colourOf(dream.cells[10]))
        assert.are.equal("-", plain(dream.cells[10]):sub(1, 1))
        assert.are.equal(WHITE, colourOf(dream.cells[3]))
        assert.are.same({ WHITE, "3" }, { colourOf(vd.cells[7]), plain(vd.cells[7]) })
        assert.are.same({ WHITE, "2" }, { colourOf(vd.cells[6]), plain(vd.cells[6]) })
    end)

    it("gives every cell of the Materials rows and the Arcane Salvager rows a colour code of its own", function()
        ns.db.prices[D.DUST.vision] = { p = 843, t = env.clock - 600 }
        ns.db.prices[D.ESS.gnether] = { p = 6360, t = env.clock - 600 }
        for _, rows in ipairs({ ns.Materials.Rows(), ns.SalvagerTab.Rows() }) do
            for _, r in ipairs(rows) do
                for i, c in ipairs(r.cells) do
                    if type(c) == "string" then
                        assert.is_truthy(c:find("^|c"), plain(r.cells[1]) .. " cell " .. i .. ": " .. c)
                    end
                end
            end
        end
        -- A 10 minute old price is white, an unknown age grey, a stale one orange (twice the rescan setting).
        local tab = ns.SalvagerTab.Rows()
        assert.are.same({ WHITE, "10m" }, { colourOf(rowOf(tab, D.DUST.vision).cells[3]),
            plain(rowOf(tab, D.DUST.vision).cells[3]) })
        assert.are.equal(GREY, colourOf(rowOf(tab, D.SALVAGER_ITEM).cells[3]))
        ns.db.prices[D.DUST.vision].t = env.clock - 3 * ns.PriceOldAfter()
        assert.are.equal(ORANGE, colourOf(rowOf(ns.SalvagerTab.Rows(), D.DUST.vision).cells[3]))
    end)

    it("draws the Arcane Salvager tab's ages in their own colour after a stale one drew orange", function()
        ns.db.prices[D.DUST.vision] = { p = 843, t = env.clock - 600 }
        ns.UI.Show()
        ns.UI.view = "salvager"
        for _, row in ipairs(ns.UI.rows) do
            for _, fs in ipairs(row.cells) do fs:SetText("|cffff804018h|r") end
        end
        ns.UI.Refresh()
        local seen = false
        for _, row in ipairs(ns.UI.rows) do
            local d = row:IsShown() and rawget(row, "item")
            if d and d.itemID == D.DUST.vision then
                seen = true
                assert.are.equal(WHITE, colourOf(row.cells[3]:GetText()))
            end
        end
        assert.is_true(seen)
        ns.UI.view = "deals"
    end)

    it("turns the scan buttons off with the reason while the auction house is closed", function()
        ns.Materials.PopOut()
        local buttons = {}
        local function walk(x)
            for _, c in ipairs(x._children) do
                local t = tostring(rawget(c, "text") or "")
                if t == "Scan owned" or t == "Scan materials" then buttons[#buttons + 1] = c end
                walk(c)
            end
        end
        walk(_G.SalvagerMaterialsFrame)
        walk(_G.SalvagerFrame)
        assert.are.equal(4, #buttons)   -- the window's two, the tab's two (its footer, as the window's)
        ns.Queue.open = false
        ns.Materials.UpdateScans()
        for _, b in ipairs(buttons) do
            assert.is_false(b:IsEnabled(), tostring(b.text))
            assert.are.equal(ns.Widgets.AH_CLOSED, b.reason)
        end
        ns.Queue.open = true
        env.bags[D.DUST.soul] = 3
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        for _, b in ipairs(buttons) do assert.is_true(b:IsEnabled(), tostring(b.text)) end
        ns.Queue.open = false
        ns.Materials.PutBack()
    end)

    it("says a price's mark in the statement's label: the table marks it, the amount has none", function()
        ns.db.prices[D.ESS.gnether] = { p = 6360, t = env.clock - 600 }   -- Lesser Nether from the greater form
        local found
        for _, r in ipairs(ns.SalvagerTab.StatementRows()) do
            local label = plain(r.cells[1])
            if label:find("Lesser Nether Essence", 1, true) then found = label end
        end
        assert.are.equal("1 Lesser Nether Essence, at the average price now (from the other essence form)", found)
        assert.are.equal("~", plain(rowOf(ns.SalvagerTab.Rows(), D.ESS.lnether).cells[2]):sub(1, 1))
    end)

    it("keeps one value per cell in the Breakdown's tables: Disenchants, Results, the source's profit", function()
        local cols = {}
        ns.Breakdown.Open(D.DUST.soul)
        local list = ns.Breakdown.scanParts and _G.SalvagerBreakdownFrame
        assert.is_truthy(list)
        local rows = ns.Breakdown.Rows({ { all = 3, gave = 2, units = 5, knownUnits = 5, cost = 1500, known = 2,
            got = 4000, paid = 1500, itemID = 7001 } }, D.DUST.soul, function() return "x" end)
        local c = rows[1].cells
        assert.are.same({ "3", "2", "5" }, { plain(c[2]), plain(c[3]), plain(c[4]) })
        assert.are.equal("+" .. plain(ns.Money(2500)), plain(c[8]))
        assert.is_truthy(rows[1].notes[1]:find("2 disenchants", 1, true))
        for i, x in ipairs(c) do cols[i] = colourOf(x) end
        for i = 2, #c do assert.are_not.equal("own", cols[i], "cell " .. i) end
    end)

    -- The user's Nexus Crystal of 2026-12-01: one Ironfeather Leggings, 63g 99s 67c paid, its crystal worth 59g 79s 85c
    -- after the cut at the disenchant. The source's -4g 19s 82c was titled "Gear profit" next to an Expected profit
    -- each of -77s 94c (the price now) and a sale's -6g 06s 68c; and the header said "1 units".
    it("names the source's profit EMP and counts one unit as 1 unit", function()
        local NEXUS = D.SHARD.nexus
        ns.db.ledger.disenchants = { { itemID = 252486, quality = 4, classID = 4, band = 999, ilvl = 61, cost = 639967,
            costKnown = true, value = 597985, got = { [NEXUS] = 1 }, vals = { [NEXUS] = 597985 }, t = env.clock - 3600 } }
        for _, first in ipairs({ "Gear", "Band" }) do
            local cols = ns.Breakdown.Columns(first)
            local last = cols[#cols]
            assert.are.equal("Expected materials profit (EMP)", last[1])
            assert.is_truthy(last.help[2]:find("EMV - PP", 1, true))
        end
        local rows = ns.Breakdown.Rows(ns.Ledger.Breakdown(ns.db.ledger, NEXUS).items, NEXUS, function() return "x" end)
        assert.are.equal(plain(ns.Money(597985 - 639967)), plain(rows[1].cells[8]))
        local line1 = plain((ns.Breakdown.Summary(NEXUS)))
        assert.is_truthy(line1:find("From your disenchants 1 unit ", 1, true), line1)
        assert.is_truthy(line1:find("over 1 unit with", 1, true), line1)
        assert.is_nil(line1:find("1 units", 1, true), line1)
        ns.db.ledger.disenchants = {}
    end)
    -- SDD NEXT: the Materials show the material's own median, never the blend with all
    -- materials (that stays inside the forecast); few sales grey with "*", no sale a grey "-".
    it("shows a material's own median sell price ratio and time to sell, the forecast keeps its blend", function()
        local VD, SOUL, DREAM = D.DUST.vision, D.DUST.soul, D.DUST.dream
        local sales = ns.db.ledger.sales
        local keep = #sales
        local function sale(id, each, val, wait)
            sales[#sales + 1] = { t = env.clock - 60, id = id, count = 1, gross = each, each = each, cut = 0, net = each,
                cost = 0, val = val, postedAt = env.clock - 60 - wait }
        end
        for _ = 1, 6 do sale(VD, 900, 1000, 60) end         -- Vision Dust: 6 sales at 90%, 1 min each
        sale(SOUL, 1100, 1000, 3 * 3600)                    -- Soul Dust: 1 sale at 110%, 3 h
        ns.ForecastChanged()
        local rows = ns.Materials.Rows()
        local vd, soul, dream = rowOf(rows, VD), rowOf(rows, SOUL), rowOf(rows, DREAM)
        assert.are.same({ "90.0%", "1 min" }, { plain(vd.cells[11]), plain(vd.cells[12]) })
        -- One sale: its own 110% and 3 h, grey with "*"; the forecast blends it toward all sales.
        assert.are.same({ "110.0%*", "3 h 00 min*" }, { plain(soul.cells[11]), plain(soul.cells[12]) })
        assert.are.same({ GREY, GREY }, { colourOf(soul.cells[11]), colourOf(soul.cells[12]) })
        assert.are.equal(ns.FEW_OWN_NOTE, soul.notes[1])
        assert.is_true(ns.SellRatio(SOUL).ratio < 1.1)
        assert.is_true(ns.TimeToSell(SOUL).seconds < 3 * 3600)
        -- No sale: a grey "-" in both (the forecast still has its value from all sales), no "*" note.
        assert.are.same({ "-", "-" }, { plain(dream.cells[11]), plain(dream.cells[12]) })
        assert.are.same({ GREY, GREY }, { colourOf(dream.cells[11]), colourOf(dream.cells[12]) })
        assert.is_number(ns.SellRatio(DREAM).ratio)
        for _, n in ipairs(dream.notes) do assert.are_not.equal(ns.FEW_OWN_NOTE, n) end
        -- The tooltip shows the same: own value, or "no sale yet".
        local lines = {}
        local old = GameTooltip.AddDoubleLine
        GameTooltip.AddDoubleLine = function(_, l, r) lines[plain(l)] = plain(r) end
        env.tooltipPost(GameTooltip, { hyperlink = "|Hitem:" .. SOUL .. "|h" })
        env.tooltipPost(GameTooltip, { hyperlink = "|Hitem:" .. DREAM .. "|h" })
        GameTooltip.AddDoubleLine = old
        assert.are.equal("no sale yet", lines["Salvager median sell price ratio"])
        assert.are.equal("no sale yet", lines["Salvager median time to sell"])
        for i = #sales, keep + 1, -1 do sales[i] = nil end
        ns.ForecastChanged()
    end)
end)
