-- The Scan tab keeps its width while a scan runs (the user, 2026-12-01: "The scan tab should not resize when the scan
-- is running, calculate column width to make it so"): its columns are as wide as the widest text each can hold
-- (UI.DealSamples), with no deal, while the scan finds deals, and after it; a name longer than the Gear column's room
-- does not widen it.
local P = require("spec.player")

describe("The Scan tab's width", function()
    local w, ns

    -- The window's width and where each column title starts.
    local function shape()
        local out = { math.floor(ns.UI.Frame():GetWidth() + 0.5) }
        for i = 1, #ns.UI.VIEWS.deals.header do out[#out + 1] = math.floor(ns.UI.headers[i]:GetLeft() + 0.5) end
        out[#out + 1] = math.floor(ns.UI.actionHeader:GetLeft() + 0.5)
        return table.concat(out, " ")
    end

    before_each(function()
        w = P.world({ seed = 21 })
        ns = w.ns
        ns.UI.ShowView("deals")
        ns.UI.Refresh()
        w:run(0.5)
    end)

    it("is the same with no deal, at every moment of a scan, and with its deals", function()
        assert.are.equal(0, #ns.Scanner.deals)
        local empty = shape()
        w:click(ns.UI.playButton)
        local most = 0
        for _ = 1, 600 do
            w:run(0.1)
            most = math.max(most, #ns.Scanner.deals)
            assert.are.equal(empty, shape(), "the Scan tab changed its shape with " .. #ns.Scanner.deals .. " deals")
        end
        assert.is_true(most > 0, "the scan found no deal")
    end)

    it("does not widen for a name longer than the Gear column's room, or narrow for short ones", function()
        local empty = shape()
        assert.is_true(w:scanOnce(200))
        assert.is_true(#ns.Scanner.deals > 0, "the scan found no deal")
        assert.are.equal(empty, shape())
        local d = ns.Scanner.deals[1]
        d.link = "|cff1eff00|Hitem:" .. d.itemID .. "::::::::60:::::|h[" .. ("A very long name of gear "):rep(4) .. "]|h|r"
        ns.UI.Refresh()
        w:run(0.5)
        assert.are.equal(empty, shape())
    end)

    it("has a sample for every column, as wide as its widest text or wider", function()
        local samples = ns.UI.DealSamples()
        assert.is_true(samples.fixed)
        for i = 1, #ns.UI.VIEWS.deals.header do assert.is_string(samples[i]) end
        assert.is_true(w:scanOnce(200))
        local W = ns.Widgets
        for _, row in ipairs(ns.UI.Rows("deals")) do
            for i = 2, #row.cells do
                assert.is_true(W.TextWidth(W.CellText(row.cells[i]), W.CELL_FONT) <= W.TextWidth(samples[i], W.CELL_FONT) + 0.01,
                    "column " .. i .. ": \"" .. tostring(row.cells[i]) .. "\" is wider than its sample")
            end
        end
    end)
end)
