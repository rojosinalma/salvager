-- Material names in their item quality's colour, as gear names are (the user, 2026-12-02: "Color the materials with
-- their rarities too"): the client's quality where it knows the item, else the kind's (dust Common, essences
-- Uncommon, shards Rare, Nexus Crystal Epic).
local wow = require("spec.wow")

describe("Material names in their quality colour", function()
    local ns
    setup(function()
        wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    it("colours each kind by its quality where the client has no item data", function()
        local want = { dust = "|cffffffff", essence = "|cff1eff00", shard = "|cff0070dd", crystal = "|cffa335ee" }
        for _, m in ipairs(ns.Data.MATERIALS) do
            assert.are.equal(want[m.kind] .. ns.MaterialName(m.id) .. "|r", ns.MaterialText(m.id))
        end
        assert.are.equal(ns.MaterialName(999999), ns.MaterialText(999999))   -- (no material: plain)
    end)

    it("the Materials list's rows and the Reports' materials rows show the coloured name", function()
        ns.db.settings.materialsDataOnly = false
        local row = ns.Materials.Rows()[1]
        assert.are.equal(ns.MaterialText(row.itemID), row.cells[1])
        for _, r in ipairs(ns.Reports.MaterialRows()) do
            if r.itemID then assert.are.equal(ns.MaterialText(r.itemID), r.cells[1]) end
        end
    end)
end)
