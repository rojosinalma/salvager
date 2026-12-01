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

    it("keeps the money samples at their full length where the widest digit is 0 (the game's font)", function()
        local W = ns.Widgets
        local real = W.WidestDigits
        W.WidestDigits = function(sample) return (sample:gsub("%d", "0")) end
        local ok, samples = pcall(ns.UI.DealSamples)
        W.WidestDigits = real
        assert.is_true(ok, tostring(samples))
        local plain = samples[4]:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        assert.are.equal("0000 00 00 !", plain)
        assert.is_truthy(samples[4]:find("|T", 1, true))                       -- (its coin icons are whole)
        for line in (samples[5] .. "\n"):gmatch("([^\n]*)\n") do
            local text = line:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            assert.is_truthy(text:match("^[+-]0000 00 00%?$"), text)
        end
        ns.UI.DealSamples()   -- (the real digit again for the specs after this one)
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
