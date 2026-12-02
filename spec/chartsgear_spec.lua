-- The Charts' Gear tab (Bands until 0.4.81) and the Disenchanted column (the user, 2026-12-02): "add a disenchanted
-- column to all tables that refer to materials or gear, shows total processed add it after the material or gear name
-- column.. Rename the bands tab to Gear. This tab groups by item type, quality, band and the bands group the
-- respective items. Add filters for item type, quality, bands. The columns there should be the ones already there,
-- plus what I mentioned, current value and avg value".
local wow = require("spec.wow")

local SOUL = 11083
local BOOTS, HOOD = 5001, 5002

local function plain(t)
    return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", ""))
end

local function load()
    local env = wow.install({ layout = true })
    env.items[SOUL] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7 }
    env.items[BOOTS] = { name = "Alpha Boots", quality = 2, ilvl = 28, classID = 4 }
    env.items[HOOD] = { name = "Beta Hood", quality = 2, ilvl = 27, classID = 4 }
    _G.SalvagerDB = nil
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return env, ns
end

describe("The Charts' Gear tab", function()
    local env, ns
    setup(function()
        env, ns = load()
        ns.db.settings.cut = 0.05
        ns.db.prices[SOUL] = { p = 1000, t = env.clock }
        local function rec(t, itemID, qty, value)
            return { t = t, itemID = itemID, link = "|cff1eff00|Hitem:" .. itemID .. "::|h[" .. env.items[itemID].name
                .. "]|h|r", ilvl = env.items[itemID].ilvl, quality = 2, classID = 4, band = 30, got = { [SOUL] = qty },
                value = value }
        end
        ns.db.ledger.disenchants = { rec(env.clock - 100, BOOTS, 2, 1800), rec(env.clock - 50, BOOTS, 1, 1000),
            rec(env.clock - 10, HOOD, 1, 900) }
        ns.Fire("SALVAGER_LEDGER")
    end)

    local function rowsByName()
        local out = {}
        for _, r in ipairs(ns.Market.Rows()) do out[plain(r.cells[1])] = r end
        return out
    end

    it("is named Gear, and its columns start Gear, Item level, Disenchanted, then the values", function()
        local titles = {}
        for _, c in ipairs(ns.Market.VIEWS.value.columns) do titles[#titles + 1] = c[1] end
        assert.are.same({ "Gear", "Item level", "Disenchanted", "Expected disenchant value now (EDV)",
            "Calculated value change", "Average materials value now each",
            "Average expected materials value each (EMV)" }, titles)
        assert.are.equal("Gear", ns.Market.VIEWS.value.title)
        for _, c in ipairs(ns.Market.VIEWS.value.columns) do assert.is_nil(ns.Widgets.KindProblem(c)) end
        assert.is_nil(ns.Widgets.GearProblem(ns.Market.VIEWS.value.columns))
    end)

    it("groups gear type > quality > band, the band a heading of its gear with their own values", function()
        ns.Market.ShowView("value")
        local rows = ns.Market.Rows()
        local labels = {}
        for _, r in ipairs(rows) do labels[#labels + 1] = plain(r.cells[1]) end
        -- (The band's range, then its gear, the most disenchanted first.)
        assert.are.same({ "Armor", "Uncommon", "26-30", "[Alpha Boots]", "[Beta Hood]" },
            { labels[1], labels[2], labels[3], labels[4], labels[5] })
        local by = rowsByName()
        local band, boots = by["26-30"], by["[Alpha Boots]"]
        assert.is_true(band.group and band.item and band.open)
        assert.is_nil(band.key)                                -- a heading picks no chart
        assert.are.same({ "", "3" }, { band.cells[2], band.cells[3] })
        assert.are.equal(66, boots.indent)
        assert.are.same({ "28", "2", "", "" }, { boots.cells[2], boots.cells[3], boots.cells[4], boots.cells[5] })
        -- Current value: 3 Soul Dust x 10s 00c x 0.95 / 2; avg value (EMV): (1800 + 1000) / 2.
        assert.are.equal(plain(ns.Money(1425, "column")), plain(boots.cells[6]))
        assert.are.equal(plain(ns.Money(1400, "column")), plain(boots.cells[7]))
        -- The band's: 4 units over 3 disenchants; (1800 + 1000 + 900) / 3.
        assert.are.equal(plain(ns.Money(1267, "column")), plain(band.cells[6]))
        assert.are.equal(plain(ns.Money(1233, "column")), plain(band.cells[7]))
        -- The first gear is picked; its chart is its band's, under its name.
        local _, picked = ns.Market.Rows()
        assert.are.equal(boots.key, picked)
        local _, title = ns.Market.VIEWS.value.Chart(picked)
        assert.are.equal("Alpha Boots", plain(title))
        -- A click on the band closes it.
        band.onClick()
        assert.is_nil(rowsByName()["[Alpha Boots]"])
        rowsByName()["26-30"].onClick()
        assert.is_not_nil(rowsByName()["[Alpha Boots]"])
    end)

    it("filters by gear type, quality and band, and searches the gear's names", function()
        ns.Market.ShowView("value")
        ns.Market.gearFilter.classes[4] = nil
        assert.is_nil(rowsByName()["26-30"])
        ns.Market.gearFilter.classes[4] = true
        ns.Market.gearFilter.qualities[2] = nil
        assert.is_nil(rowsByName()["26-30"])
        ns.Market.gearFilter.qualities[2] = true
        ns.Market.gearFilter.bandsOff[30] = true
        assert.is_nil(rowsByName()["26-30"])
        ns.Market.gearFilter.bandsOff[30] = nil
        assert.is_not_nil(rowsByName()["26-30"])
        ns.Market.search.value = "hood"
        local by = rowsByName()
        assert.is_not_nil(by["[Beta Hood]"])
        assert.is_nil(by["[Alpha Boots]"])
        ns.Market.search.value = nil
        -- Min disenchants: the gear with fewer go, the band stays.
        ns.db.settings.minDisenchants = 2
        by = rowsByName()
        assert.is_not_nil(by["[Alpha Boots]"])
        assert.is_nil(by["[Beta Hood]"])
        ns.db.settings.minDisenchants = 0
        -- The filters show on a row of their own on the Gear tab only: Item type, Quality, Bands.
        ns.Market.Refresh()
        assert.is_true(ns.Market.gearBar:IsShown())
        local labels = {}
        for _, c in ipairs({ ns.Market.gearBar:GetRegions() }) do
            if c.GetText and c:GetText() then labels[#labels + 1] = (tostring(c:GetText()):gsub(":$", "")) end
        end
        for _, want in ipairs({ "Item type", "Quality", "Bands" }) do
            local found = false
            for _, l in ipairs(labels) do if l == want then found = true end end
            assert.is_true(found, want .. " in " .. table.concat(labels, ", "))
        end
        ns.Market.ShowView("material")
        assert.is_false(ns.Market.gearBar:IsShown())
    end)

    it("has Disenchanted after the material's name in Materials and Time of day", function()
        ns.History.Add(ns.db.history, SOUL, env.clock - 60, 1000, 1000, 10)
        for _, view in ipairs({ "material", "hour" }) do
            assert.are.equal("Disenchanted", ns.Market.VIEWS[view].columns[2][1])
            ns.Market.ShowView(view)
            local row
            for _, r in ipairs(ns.Market.Rows()) do if r.key == SOUL then row = r end end
            assert.are.equal("3", row.cells[2])
        end
    end)
end)
