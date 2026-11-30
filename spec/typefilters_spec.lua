-- The scan's filters per gear type (SDD 163): the shared settings of 0.4.44 moved into Armor and Weapons once, the
-- scan plan and the Live scan's targets per type, each type's buy rules (Min price too) in the limits, the main
-- window's Armor | Weapons subtabs, and the slash commands with a gear type.
local wow = require("spec.wow")

local function load(db)
    local env = wow.install()
    _G.SalvagerDB = db
    local ns = wow.loadAddon()
    for _, m in ipairs(ns.Data.MATERIALS) do env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 } end
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    for _, m in ipairs(ns.Data.MATERIALS) do ns.db.prices[m.id] = { p = 2000, units = 20, t = env.clock } end
    return env, ns
end

describe("The shared scan filters of 0.4.44", function()
    it("are copied into both gear types once, and the old keys go", function()
        local _, ns = load({ settings = { qualities = { [2] = true, [3] = true, [4] = false }, levelBandsOff = { [30] = true },
            ilvlMin = 20, ilvlMax = 50, minProfit = 2500, minReturn = 15, maxPrice = 90000, gearClasses = "weapons" } })
        local s = ns.db.settings
        for _, k in ipairs({ "qualities", "levelBandsOff", "ilvlMin", "ilvlMax", "minProfit", "minReturn", "maxPrice",
            "gearClasses" }) do
            assert.is_nil(s[k], k)
        end
        for _, kind in ipairs({ "armor", "weapons" }) do
            local t = s.typeFilters[kind]
            assert.are.same({ [2] = true, [3] = true, [4] = false }, t.qualities)
            assert.are.same({ [30] = true }, t.levelBandsOff)
            assert.are.same({ 20, 50, 2500, 15, 90000, 0 }, { t.ilvlMin, t.ilvlMax, t.minProfit, t.minReturn, t.maxPrice,
                t.minPrice })
        end
        assert.is_false(s.typeFilters.armor.on)            -- gearClasses "weapons": armor was not scanned
        assert.is_true(s.typeFilters.weapons.on)
        -- Each its own table: a change of one type leaves the other alone.
        s.typeFilters.armor.qualities[4] = true
        assert.is_false(s.typeFilters.weapons.qualities[4])
        local moved
        for _, r in ipairs(ns.db.log) do if r.msg:find("copied into Armor and Weapons", 1, true) then moved = r end end
        assert.is_table(moved)
        assert.is_truthy(moved.msg:find("25s 00c", 1, true))   -- (money in full)
    end)

    it("never run again once the types have their own", function()
        local s = { typeFilters = { armor = { minProfit = 7 } }, minProfit = 99 }
        local _, ns = load({})
        ns.MigrateSettings(s)
        assert.are.equal(7, s.typeFilters.armor.minProfit)
        assert.is_nil(s.minProfit)                             -- (a stray old key goes all the same)
    end)

    it("start a new player with the defaults in both types", function()
        local _, ns = load(nil)
        for _, kind in ipairs({ "armor", "weapons" }) do
            local t = ns.TypeFilter(kind)
            assert.are.same({ true, 1000, 0, 0, 0, 0, 0 }, { t.on, t.minProfit, t.minReturn, t.minPrice, t.maxPrice,
                t.ilvlMin, t.ilvlMax })
        end
        assert.are_not.equal(ns.TypeFilter("armor").qualities, ns.TypeFilter("weapons").qualities)
    end)
end)

describe("Each gear type's filters", function()
    local ns
    setup(function()
        local _
        _, ns = load(nil)
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
    end)
    local A, Wp
    before_each(function()
        A, Wp = ns.Data.CLASS_ARMOR, ns.Data.CLASS_WEAPON
        wow.filters(ns, { gear = "both", minProfit = 0, minReturn = 0, minPrice = 0, maxPrice = 0, ilvlMin = 0, ilvlMax = 0,
            levelBandsOff = {}, qualities = { [2] = true, [3] = false, [4] = false } })
    end)

    it("make the scan plan: each type's qualities", function()
        ns.TypeFilter("weapons").qualities = { [2] = false, [3] = true, [4] = false }
        local got = {}
        for _, p in ipairs(ns.Scanner.BuildPlan()) do got[#got + 1] = p.quality .. ":" .. p.classID end
        assert.are.same({ "2:" .. A, "3:" .. Wp }, got)
        ns.SetGearType("armor", false)
        assert.are.equal(1, #ns.Scanner.BuildPlan())
        ns.SetGearType("armor", true)
    end)

    it("set each type's limits: its min profit, min return and max price, and its min price on the pass", function()
        ns.TypeFilter("weapons").minProfit = 3000
        ns.TypeFilter("armor").maxPrice = 500
        ns.TypeFilter("weapons").minPrice = 1234
        local row = ns.Limits()[5]
        assert.are.equal(math.max(0, row.armor.value), row.armor.limit)
        assert.are.equal(math.max(0, row.weapon.value - 3000), row.weapon.limit)
        for _, p in ipairs(ns.Scanner.BuildPlan()) do
            for _, b in ipairs(p.bands) do
                if p.classID == A then assert.is_true(b.limit <= 500) end
            end
            assert.are.equal(p.classID == Wp and 1234 or 0, p.min)
        end
        local band = ns.Scanner.CurrentBand(2, Wp, 33)
        assert.are.equal(1234, band.min)
        assert.are.equal(0, ns.Scanner.CurrentBand(2, A, 33).min)
    end)

    it("give the Live scan's targets each type's bands and item levels", function()
        local off = {}
        for _, b in ipairs(ns.LevelBands()) do off[b.up] = b.up ~= 45 or nil end
        ns.TypeFilter("armor").levelBandsOff = off                          -- armor: 41-45 only
        ns.TypeFilter("weapons").ilvlMin, ns.TypeFilter("weapons").ilvlMax = 46, 60
        ns.Live.split = {}
        local by = {}
        for _, t in ipairs(ns.Live.BuildTargets()) do by[t.classID] = t end
        assert.is_table(by[A])
        assert.is_table(by[Wp])
        -- (A merged look asks for the required levels up to the highest band's top.)
        assert.is_true(ns.LevelAllowed(43, A) and not ns.LevelAllowed(50, A))
        assert.is_true(ns.LevelAllowed(50, Wp) and not ns.LevelAllowed(43, Wp))
        assert.are_not.equal(by[A].maxLevel, by[Wp].maxLevel)
        -- One look per band once split: armor's are 41-45 alone, the weapons' inside 46-60.
        ns.Live.split = { ["2:" .. A] = true, ["2:" .. Wp] = true }
        local names = {}
        for _, t in ipairs(ns.Live.BuildTargets()) do names[#names + 1] = t.name end
        local text = table.concat(names, "|")
        assert.is_truthy(text:find("Armor 41-45", 1, true))
        assert.is_falsy(text:find("Armor 46-50", 1, true))
        assert.is_truthy(text:find("Weapon 46-50", 1, true) or text:find("Weapons 46-50", 1, true))
        assert.is_falsy(text:find("Weapon 41-45", 1, true) or text:find("Weapons 41-45", 1, true))
        ns.Live.split = {}
    end)

    it("hide a shown deal of one type only: the Live scan's filter too", function()
        ns.TypeFilter("weapons").minPrice = 10000
        local f = ns.Scanner.FilterNow()
        local band = ns.Scanner.CurrentBand(2, A, 33)
        local price = math.max(1, math.min(band.limit, 5000))
        assert.is_true(ns.Scanner.Shows({ classID = A, quality = 2, ilvl = 33, buyout = price }, f))
        assert.is_false(ns.Scanner.Shows({ classID = Wp, quality = 2, ilvl = 33, buyout = price }, f))
        ns.TypeFilter("weapons").minPrice = 0
    end)

    it("are set by the slash commands, one type or both", function()
        SlashCmdList.SALVAGER("minprice weapons 10s")
        assert.are.same({ 0, 1000 }, { ns.TypeFilter("armor").minPrice, ns.TypeFilter("weapons").minPrice })
        SlashCmdList.SALVAGER("maxprice 4g 80s")
        assert.are.same({ 48000, 48000 }, { ns.TypeFilter("armor").maxPrice, ns.TypeFilter("weapons").maxPrice })
        SlashCmdList.SALVAGER("minprofit armor 5s")
        assert.are.same({ 500, 0 }, { ns.TypeFilter("armor").minProfit, ns.TypeFilter("weapons").minProfit })
        SlashCmdList.SALVAGER("quality weapons rare")
        assert.are.same({ [2] = true, [3] = false, [4] = false }, ns.TypeFilter("armor").qualities)
        assert.are.same({ [2] = false, [3] = true, [4] = false }, ns.TypeFilter("weapons").qualities)
        SlashCmdList.SALVAGER("ilvl armor 41 45")
        assert.are.same({ 41, 45, 0, 0 }, { ns.TypeFilter("armor").ilvlMin, ns.TypeFilter("armor").ilvlMax,
            ns.TypeFilter("weapons").ilvlMin, ns.TypeFilter("weapons").ilvlMax })
        SlashCmdList.SALVAGER("levels 20 60")                               -- the required level: shared
        assert.are.same({ 20, 60 }, { ns.db.settings.minLevel, ns.db.settings.maxLevel })
        ns.db.settings.minLevel, ns.db.settings.maxLevel = 0, 0
    end)
end)

describe("The main window's Armor | Weapons subtabs", function()
    local ns
    setup(function()
        wow.install({ layout = true })
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        ns.UI.Show()
    end)
    local function subtabs()
        local out = {}
        for _, kind in ipairs({ "armor", "weapons" }) do out[kind] = ns.UI.typeTabs[kind] end
        return out
    end

    it("show one type's filters at a time, Armor first, and remember the last one", function()
        local t = subtabs()
        assert.are.same({ "Armor", "Weapons" }, { tostring(t.armor.text), tostring(t.weapons.text) })
        local rows = ns.UI.typeRows
        assert.is_true(rows[1].panel:IsVisible())
        assert.is_false(rows[2].panel:IsVisible())
        t.weapons:Click()
        assert.are.equal("weapons", ns.db.window.scanFilterTab)
        assert.is_false(rows[1].panel:IsVisible())
        assert.is_true(rows[2].panel:IsVisible())
        assert.is_true(t.weapons.selected)
        assert.is_true(ns.UI.listArea:IsVisible())                 -- the deal list stays
        t.armor:Click()
    end)

    it("grey a type the scan skips, and say so on hover", function()
        ns.SetGearType("weapons", false)
        ns.UI.Refresh()
        local t = subtabs()
        local fs = t.weapons:GetFontString()
        assert.are.same({ 0.5, 0.5, 0.5 }, { fs.textColor[1], fs.textColor[2], fs.textColor[3] })
        local tip, said = _G.GameTooltip, false
        local add = tip.AddLine
        tip.AddLine = function(self, text, ...)
            if tostring(text):find("skips weapons", 1, true) then said = true end
            return add(self, text, ...)
        end
        t.weapons.scripts.OnEnter(t.weapons)
        tip.AddLine = add
        assert.is_true(said)
        ns.SetGearType("weapons", true)
        ns.UI.Refresh()
        assert.are_not.equal(0.5, t.weapons:GetFontString().textColor[1])
    end)

    it("line up: every control at the same place on both subtabs", function()
        local rows = ns.UI.typeRows
        local function x(r) return r:GetLeft() end
        assert.are.equal(x(rows[1].qLabel), x(rows[2].qLabel))
        assert.are.equal(x(rows[1].bLabel), x(rows[2].bLabel))
        assert.are.equal(x(rows[1].rLabel), x(rows[2].rLabel))
    end)
end)
