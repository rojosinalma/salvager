-- Market depth per material (SDD 139b): the units other sellers list at most 5 % and 10 % over the cheapest of their
-- listings, from the last scan's price lines. Game facts only: price lines shaped as the auction house gave them on
-- 2026-11-28 (SDD 134: Small Radiant Shard 6 at 72.35s, 6 at 80s, 8 at 1g99s99c; Large Glimmering Shard 308 at
-- 98.33s; Soul Dust 1388 units from 4.37s), in copper.
describe("Market depth (Depth.lua)", function()
    local ns, Depth
    local NOW = 1764300000
    local function money(c) return c .. "c" end
    local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function colour(t) return (tostring(t):match("^|c(%x%x%x%x%x%x%x%x)") or "own"):lower() end

    setup(function()
        ns = {}
        assert(loadfile("Salvager/Depth.lua"))("Salvager", ns)
        Depth = ns.Depth
    end)

    -- Soul Dust: a deep market, lines a copper or two apart; your own 40 units at 4.39s do not count.
    local function dust()
        return { t = NOW - 180, lines = {
            { p = 437, q = 20 }, { p = 438, q = 200 }, { p = 440, q = 140, mine = 40 }, { p = 445, q = 300 },
            { p = 458, q = 260 }, { p = 459, q = 100 }, { p = 470, q = 150 }, { p = 480, q = 118 },
            { p = 482, q = 100 }, { p = 500, q = 0, mine = 60 } } }
    end

    it("counts the others' units at most 5% and 10% over the cheapest", function()
        local d = Depth.Of(dust(), NOW)
        -- 5%: 437 x 1.05 = 458.85 -> lines up to 4.58s; 10%: 480.7 -> up to 4.80s (4.82s is over).
        assert.are.same({ 437, 920, 1288, 9, 180 }, { d.cheapest, d.units[5], d.units[10], d.lines, d.age })
        assert.is_false(d.old)
        assert.is_false(d.few)
        local text, v = Depth.Cell(d, 5)
        assert.are.same({ "920", 920, "ffffffff" }, { plain(text), v, colour(text) })
        assert.are.equal("1288", plain((Depth.Cell(d, 10))))
    end)

    it("counts a line exactly at the step and leaves the copper over it out", function()
        local d = Depth.Of({ t = NOW, lines = { { p = 1000, q = 5 }, { p = 1050, q = 7 }, { p = 1051, q = 9 },
            { p = 1100, q = 11 }, { p = 1101, q = 13 } } }, NOW)
        assert.are.same({ 12, 32 }, { d.units[5], d.units[10] })
    end)

    it("greys a thin market with * (few price lines): Small Radiant Shard's 6 + 6 + 8", function()
        local d = Depth.Of({ t = NOW - 600, lines = { { p = 7235, q = 6 }, { p = 8000, q = 6 }, { p = 19999, q = 8 } } },
            NOW)
        assert.are.same({ 6, 6 }, { d.units[5], d.units[10] })   -- 80s is 10.6 % over 72.35s
        assert.is_false(d.few)
        d = Depth.Of({ t = NOW - 600, lines = { { p = 9833, q = 308 } } }, NOW)   -- Large Glimmering Shard: one line
        assert.is_true(d.few)
        local text = Depth.Cell(d, 5)
        assert.are.same({ "308*", "ff808080" }, { plain(text), colour(text) })
        assert.truthy(Depth.Note(d, "10 min ago", money):find("only 1 price line", 1, true))
    end)

    it("greys a scan older than a day with *, and says its age on the hover", function()
        local s = dust()
        s.t = NOW - 25 * 3600
        local d = Depth.Of(s, NOW)
        assert.is_true(d.old)
        assert.are.equal("920*", plain((Depth.Cell(d, 5))))
        local note = Depth.Note(d, "1 day ago", money)
        assert.truthy(note:find("920 / 1288 units", 1, true), note)
        assert.truthy(note:find("over the cheapest (437c), at the last scan, 1 day ago", 1, true), note)
        assert.truthy(note:find("older than a day", 1, true), note)
    end)

    it("says at least ('+') when the scan kept only its cheapest lines and all of them are within the step", function()
        local s = { t = NOW, partial = true, lines = { { p = 437, q = 20 }, { p = 440, q = 30 }, { p = 450, q = 50 },
            { p = 470, q = 60 } } }
        local d = Depth.Of(s, NOW)
        assert.are.same({ 100, 160 }, { d.units[5], d.units[10] })
        assert.is_nil(d.more[5])                       -- 4.70s is over 5 %: the count is whole
        assert.is_true(d.more[10])                     -- every kept line within 10 %: more may follow
        assert.are.equal("160+", plain((Depth.Cell(d, 10))))
        assert.truthy(Depth.Note(d, "now", money):find("160 or more", 1, true))
    end)

    it("shows '-' with no scan and 0 when nobody else lists it, sorted last", function()
        local text, v = Depth.Cell(nil, 5)
        assert.are.same({ "-", false, "ff808080" }, { plain(text), v, colour(text) })
        assert.is_nil(Depth.Of(nil, NOW))
        local d = Depth.Of({ t = NOW, lines = { { p = 500, q = 0, mine = 60 } } }, NOW)
        assert.are.same({ nil, 0, true }, { d.cheapest, d.units[5], d.few })
        assert.are.equal("0*", plain((Depth.Cell(d, 5))))
        assert.truthy(Depth.Note(d, "now", money):find("nobody else listed it", 1, true))
        assert.truthy(plain(Depth.Line(nil, money)):find("no scan yet", 1, true))
    end)

    it("draws the Breakdown's line: both counts and the cheapest price", function()
        local line = plain(Depth.Line(Depth.Of(dust(), NOW), money))
        assert.are.equal("Total units within 5% 920   Total within 10% 1288   of the cheapest 437c", line)
        local s = dust()
        s.t = NOW - 25 * 3600
        assert.are.equal("Total units within 5% 920*   Total within 10% 1288*   of the cheapest 437c   * over a day old",
            plain(Depth.Line(Depth.Of(s, NOW), money)))
    end)
end)
