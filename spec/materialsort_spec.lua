-- The materials' one order (the user, 2026-12-02: "Tables that list materials should start sorted by the material
-- difficulty (respective to their item level band), clicking the material column sorts them by name, the third click
-- restores the sorting"; "Just sort, no groups"; UI.md Tables 16): by the item level band a material first comes
-- from, then dust, lesser essence, greater essence, small shard, large shard, crystal, one flat list. A Material
-- column's first click sorts by name, the second the other way round, the third brings the order back.
local wow = require("spec.wow")

describe("The materials' order by item level band, and the Material column's three clicks", function()
    local env, ns

    setup(function()
        env = wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        for i, m in ipairs(ns.Data.MATERIALS) do
            env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 }
            ns.db.prices[m.id] = { p = 100 + i, t = env.clock }
            env.bags[m.id] = 1
        end
    end)

    local ORDER = { "Strange Dust", "Lesser Magic Essence", "Greater Magic Essence", "Small Glimmering Shard",
        "Lesser Astral Essence", "Soul Dust", "Greater Astral Essence", "Large Glimmering Shard", "Lesser Mystic Essence",
        "Small Glowing Shard", "Vision Dust", "Greater Mystic Essence", "Large Glowing Shard", "Lesser Nether Essence",
        "Small Radiant Shard", "Dream Dust", "Greater Nether Essence", "Large Radiant Shard", "Lesser Eternal Essence",
        "Small Brilliant Shard", "Illusion Dust", "Greater Eternal Essence", "Large Brilliant Shard", "Nexus Crystal" }

    it("orders the materials by their item level band, then dust, essences, shards, crystal", function()
        local names = {}
        for i, m in ipairs(ns.Data.MATERIAL_ORDER) do
            names[i] = m.name
            assert.are.equal(i, ns.Data.MaterialRank(m.id))
        end
        assert.are.same(ORDER, names)
        local ids = {}
        for i = #ns.Data.MATERIALS, 1, -1 do ids[#ids + 1] = ns.Data.MATERIALS[i].id end
        ns.Data.SortMaterials(ids)
        for i, id in ipairs(ids) do assert.are.equal(ORDER[i], ns.Data.MATERIAL_BY_ID[id].name) end
    end)

    it("starts the Materials list in that order", function()
        local names = {}
        for _, r in ipairs(ns.Materials.Rows()) do
            if r.itemID then names[#names + 1] = ns.Data.MATERIAL_BY_ID[r.itemID].name end
        end
        assert.are.same(ORDER, names)
    end)

    it("sorts a Material column by name, then the other way round, then back to the materials' order", function()
        local list = ns.Widgets.List(_G.UIParent, {})
        list:SetSize(500, 700)
        list:SetColumns({ { "Material", 150, kind = "raw" }, { "Price", 80, kind = "raw" } })
        list.sortId = "spec.materialsort"
        local rows = {}
        for i, m in ipairs(ns.Data.MATERIAL_ORDER) do rows[i] = { cells = { m.name, tostring(i) } } end
        list:SetSource(#rows, function(i) return rows[i] end)
        local function shown()
            list:Refresh()
            local out = {}
            for r = 1, list.count do out[r] = list.getRow(r).cells[1] end
            return out
        end
        assert.are.same(ORDER, shown())
        local byName = {}
        for i, n in ipairs(ORDER) do byName[i] = n end
        table.sort(byName)
        list:SortBy(1)
        assert.are.same(byName, shown())
        local back = {}
        for i = #byName, 1, -1 do back[#back + 1] = byName[i] end
        list:SortBy(1)
        assert.are.same(back, shown())
        list:SortBy(1)
        assert.are.same(ORDER, shown())
        assert.is_nil(rawget(list, "sortedBy"))
        -- Another column keeps its two clicks: highest first, then lowest first, and stays sorted.
        list:SortBy(2)
        assert.are.equal(2, rawget(list, "sortedBy"))
        list:SortBy(2)
        list:SortBy(2)
        assert.are.equal(2, rawget(list, "sortedBy"))
    end)
end)
