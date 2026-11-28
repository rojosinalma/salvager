-- Market depth in the windows (SDD 139b): the Materials tab's and window's columns "Units within 5%" and "Units within
-- 10%" from the last scan (sortable, help on the titles, the scan's age on the row's hover), and the line under the
-- Breakdown window's last-scan table. A search answer of the auction house (Soul Dust's lines, game prices) fills them.
local wow = require("spec.wow")

describe("Market depth in Materials and the Breakdown (SDD 139b)", function()
    local env, ns
    local DUST = 11083
    local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function rowOf(id) for _, r in ipairs(ns.Materials.Rows()) do if r.itemID == id then return r end end end

    setup(function()
        env = wow.install({ layout = true })
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.db.settings.materialsDataOnly = false
    end)

    it("has the two columns after Lowest at, in the tab and the window, with help on their titles", function()
        local cols = ns.Materials.COLUMNS
        assert.are.same({ "Units within 5%", "Units within 10%" }, { cols[14][1], cols[15][1] })
        assert.are.same({ "RIGHT", "RIGHT" }, { cols[14][3], cols[15][3] })
        for _, i in ipairs({ 14, 15 }) do
            local lines = ns.Widgets.Explanations(cols[i].help[2])
            assert.is_true(#lines >= 4, cols[i][1])
            assert.truthy(cols[i].help[2]:find("last scan", 1, true))
        end
        ns.UI.Show()
        ns.UI.view = "materials"
        ns.UI.Refresh()
        assert.are.equal(15, #ns.UI.Rows("materials")[1].cells)
    end)

    it("shows '-' before a scan, then the counts from a search answer, sorted by them", function()
        ns.db.lastScan = {}
        local row = rowOf(DUST)
        assert.are.same({ "-", "-", false }, { plain(row.cells[14]), plain(row.cells[15]), row.sort[14] })
        assert.truthy(table.concat(row.notes, " "):find("no scan of it yet", 1, true))
        env.ah.commodities[DUST] = { { unitPrice = 437, quantity = 20 }, { unitPrice = 445, quantity = 300 },
            { unitPrice = 458, quantity = 260 }, { unitPrice = 470, quantity = 150 }, { unitPrice = 482, quantity = 100 } }
        wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", DUST)
        row = rowOf(DUST)
        assert.are.same({ "580", "730", 580, 730 }, { plain(row.cells[14]), plain(row.cells[15]), row.sort[14],
            row.sort[15] })
        assert.truthy(table.concat(row.notes, " "):find("580 / 730 units listed by others", 1, true))
        assert.truthy(table.concat(row.notes, " "):find("at the last scan, now (5 price lines)", 1, true))
        local sorted = ns.Widgets.SortRows(ns.Materials.Rows(), 14, true)
        assert.are.equal(DUST, sorted[1].itemID)
        -- A day later: grey with *.
        ns.db.lastScan[DUST].t = env.clock - 25 * 3600
        assert.are.equal("580*", plain(rowOf(DUST).cells[14]))
        env.ah.commodities[DUST] = nil
    end)

    it("writes the depth under the Breakdown's last-scan table, and '-' before a scan", function()
        ns.db.lastScan = {}
        ns.Breakdown.Open(DUST)
        local line = ns.Breakdown.scanParts.depth
        assert.truthy(plain(line:GetText()):find("Units within 5% -", 1, true))
        ns.LastScan.Put(DUST, { { p = 437, q = 20, mine = 0 }, { p = 445, q = 300, mine = 0 },
            { p = 480, q = 9, mine = 0 } }, env.clock - 60)
        assert.are.equal("Units within 5% 320   Within 10% 329   of the cheapest " .. plain(ns.Money(437)),
            plain(line:GetText()))
    end)
end)
