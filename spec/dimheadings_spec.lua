-- Group headings, style "Dim headings" (the user, 2026-11-30, UI.md Tables 21): a heading row is a dark strip with no
-- gold fill, its numbers grey with their own colour codes taken out; the rows under it lie on light stripes; the
-- totals keep their look; three levels differ; an open heading's arrow points down (turned, so wow-ui-sim draws it).
local wow = require("spec.wow")

describe("Dim headings (UI.md Tables 21)", function()
    local ns, W

    setup(function()
        wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        W = ns.Widgets
    end)

    local GREEN, RED, GOLD = "|cff40ff40", "|cffff4040", "|cffffd100"
    local function draw(rows)
        local list = W.List(_G.UIParent, {})
        list:SetColumns({ { "Band", 100 }, { "Profit", 60 }, { "Units", 40 } })
        list:SetSource(#rows, function(i) return rows[i] end)
        list.GetWidth = function() return 400 end
        list:Refresh()
        return list
    end
    local function same(c, want) return math.abs(c[1] - want[1]) < 1e-6 and math.abs(c[2] - want[2]) < 1e-6
        and math.abs(c[3] - want[3]) < 1e-6 end
    local function sum(c) return c[1] + c[2] + c[3] end

    local rows
    local list
    before_each(function()
        rows = {
            { cells = { "Total", GREEN .. "+5g|r", "9" }, bold = true, pinned = true, rule = "under" },
            { cells = { GOLD .. "Armor|r", GREEN .. "+3g 20s|r", "9" }, group = true, open = true, onClick = function() end },
            { cells = { "|cff1eff00Uncommon|r", RED .. "-12s|r", "|cffa335ee7|r" }, group = true, indent = 22,
                open = true, onClick = function() end },
            { cells = { "26", "+1g", "2" }, group = true, indent = 44, depth = 2, open = false, onClick = function() end },
            { cells = { "1-15", GREEN .. "+66c|r", "4" }, indent = 44 },
            { cells = { "16-20", RED .. "-3c|r", "3" }, indent = 44 },
        }
        list = draw(rows)
    end)

    it("a heading row: the dark strip, no gold fill; its first cell keeps its colour", function()
        for r = 2, 4 do
            local row = list.rows[r]
            assert.is_true(row.headStrip:IsShown(), "row " .. r)
            assert.is_false(row.groupBand:IsShown(), "row " .. r .. ": the gold band")
            local c = row.headStrip.color
            assert.are.equal(1, c[4])
            assert.is_true(c[1] - c[3] < 0.05 and c[2] - c[3] < 0.05, "row " .. r .. ": a yellowish strip")
        end
        assert.are.equal(GOLD .. "Armor|r", list.rows[2].cells[1]:GetText())
    end)

    it("a heading's numbers are grey, their own colour codes taken out", function()
        for r = 2, 4 do
            for i = 2, 3 do
                local t = list.rows[r].cells[i]:GetText()
                assert.are.equal(W.HEAD_GREY, t:sub(1, 10), "row " .. r .. " cell " .. i .. ": " .. t)
                assert.is_nil(t:sub(11):find("|c", 1, true), "row " .. r .. " cell " .. i .. ": " .. t)
            end
        end
        assert.are.equal(W.HEAD_GREY .. "+3g 20s|r", list.rows[2].cells[2]:GetText())
        assert.are.equal(W.HEAD_GREY .. "7|r", list.rows[3].cells[3]:GetText())
        assert.are.equal(W.HEAD_GREY .. "-12s|r", W.GreyText(RED .. "-12s|r"))
    end)

    it("the rows under a heading: light stripes, their numbers bright", function()
        for r = 5, 6 do
            local row = list.rows[r]
            assert.is_false(row.headStrip:IsShown())
            assert.is_true(row.childBg:IsShown(), "row " .. r)
            assert.is_true(same(row.childBg.color, W.CHILD_BG[r % 2 == 0 and 2 or 1]))
            assert.is_true(sum(row.childBg.color) > sum(W.HEAD_BG[3]), "a stripe as dark as a heading")
        end
        assert.are.equal(GREEN .. "+66c|r", list.rows[5].cells[2]:GetText())
    end)

    it("the totals row keeps its look", function()
        local row = list.rows[1]
        assert.is_false(row.headStrip:IsShown())
        assert.is_false(row.childBg:IsShown())
        assert.are.equal(GREEN .. "+5g|r", row.cells[2]:GetText())
    end)

    it("three levels differ by their strip; no heading has a line under it, only the title row", function()
        assert.are.same({ 1, 2, 3 }, { W.HeadingLevel(rows[2]), W.HeadingLevel(rows[3]), W.HeadingLevel(rows[4]) })
        local s1, s2, s3 = list.rows[2].headStrip.color, list.rows[3].headStrip.color, list.rows[4].headStrip.color
        assert.is_true(sum(s1) < sum(s2) and sum(s2) < sum(s3))
        -- (The user, 2026-12-01: "Remove the bottom border from group headers, only the title row should have it".)
        for r = 2, 4 do assert.is_nil(rawget(list.rows[r], "headRule")) end
        assert.is_nil(W.HEAD_RULE)
        assert.is_true(list.titleRule:IsShown())
        -- (A heading under a heading without depth: level 2; a date's month (depth 1) 2, its day (depth 2) 3.)
        assert.are.equal(2, W.HeadingLevel({ group = true, indent = 22, depth = 1 }))
        assert.are.equal(1, W.HeadingLevel({ group = true }))
    end)

    it("a picked row keeps the gold band and is no heading", function()
        list = draw({ { cells = { "a", "1" }, group = true, open = true }, { cells = { "b", "2" }, picked = true } })
        assert.is_true(list.rows[2].groupBand:IsShown())
        assert.is_false(list.rows[2].headStrip:IsShown())
    end)

    it("an open heading's arrow points down by a turn, a closed one right", function()
        local open, closed = list.rows[2].toggle, list.rows[4].toggle
        assert.is_true(open:IsShown() and closed:IsShown())
        assert.are.same({ 0, 1, 0, 1 }, open.texCoord)
        assert.is_true(math.abs(open.rotation + math.pi / 2) < 1e-6)
        assert.are.equal(0, closed.rotation)
    end)

    it("the Log's day heading is a heading", function()
        local e = ns.LogView.Entry({ day = 1795000000 })
        assert.is_true(W.IsHeading(e))
        assert.are.equal(1, W.HeadingLevel(e))
    end)
end)
