-- Market depth in the windows (SDD 139b): the line under the Breakdown window's last-scan table. The Materials tab's
-- and window's columns "Units within 5%" and "Units within 10%" are gone (0.4.14, the user).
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

    -- (0.4.14, the user: "We dont need the units within 5% and units within 10% columns either, remove them.")
    it("has no depth columns in the tab or the window, nor the depth on the row's hover", function()
        local titles = {}
        for i, c in ipairs(ns.Materials.COLUMNS) do titles[i] = c[1] end
        assert.are.equal("Lowest avg at", titles[#titles])
        assert.are.equal(14, #titles)
        for _, t in ipairs(titles) do assert.is_nil(t:find("within", 1, true), t) end
        ns.LastScan.Put(DUST, { { p = 437, q = 20, mine = 0 }, { p = 445, q = 300, mine = 0 } }, env.clock - 60)
        local row = rowOf(DUST)
        assert.are.equal(14, #row.cells)
        assert.is_nil(row.sort[15])
        assert.is_nil(table.concat(row.notes, " "):find("units listed by others", 1, true))
        assert.is_nil(table.concat(row.notes, " "):find("no scan of it yet", 1, true))
        ns.UI.Show()
        ns.UI.view = "materials"
        ns.UI.Refresh()
        assert.are.equal(14, #ns.UI.Rows("materials")[1].cells)
        -- A saved sort or column choice on a removed column: the default order, no stale chooser entry.
        ns.db.sorts = ns.db.sorts or {}
        ns.db.sorts.materials = { key = "Units within 5%", desc = true }
        ns.db.columns = ns.db.columns or {}
        ns.db.columns.materials = { ["Units within 10%"] = false }
        assert.is_nil(ns.Widgets.SortColumn(ns.Materials.COLUMNS, ns.db.sorts.materials))
        ns.UI.Refresh()
        ns.Materials.PopOut()
        ns.Materials.Refresh()
        local list
        for _, c in ipairs(_G.SalvagerMaterialsFrame._children) do
            if rawget(c, "columnSet") == "materials" then list = c end
        end
        assert.is_table(list)
        assert.is_nil(rawget(list, "sortedBy"))
        assert.are.equal(14, #list.columns)
        ns.Materials.PutBack()
        ns.db.sorts.materials, ns.db.columns.materials = nil, nil
        ns.db.lastScan = {}
    end)

    it("writes the depth under the Breakdown's last-scan table, and '-' before a scan", function()
        ns.db.lastScan = {}
        ns.Breakdown.Open(DUST)
        local line = ns.Breakdown.scanParts.depth
        assert.truthy(plain(line:GetText()):find("Total units within 5% -", 1, true))
        ns.LastScan.Put(DUST, { { p = 437, q = 20, mine = 0 }, { p = 445, q = 300, mine = 0 },
            { p = 480, q = 9, mine = 0 } }, env.clock - 60)
        assert.are.equal("Total units within 5% 320   Total within 10% 329   of the cheapest " .. plain(ns.Money(437)),
            plain(line:GetText()))
    end)
end)
