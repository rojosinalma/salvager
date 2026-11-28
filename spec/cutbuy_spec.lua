local wow = require("spec.wow")

-- (The random player's seed 303: the Buy tab's "Price now" line one day old wrapped in its one-line box, cut.)
describe("The Buy tab's lines that grow (UI.md Tables 2: no text is cut)", function()
    it("wraps a line wider than the form and moves the lines under it down", function()
        wow.closer = true   -- (the runs of spaces counted as the client draws them, as in spec/player.lua)
        local env = wow.install({ layout = true })
        wow.closer = nil
        env.items[11137] = { name = "Vision Dust", quality = 1, ilvl = 40, classID = 7, commodity = true }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "PLAYER_LOGIN")
        ns.db.prices[11137] = { p = 20817, units = 20, listings = 3, t = time() - 30 * 3600 }
        ns.Auction.Open(11137, "buy")
        wow.tick(ns, 0.2)
        local d = _G.SalvagerBuyPanel
        local line = d.lines[3]
        assert.matches("1 day ago", line:GetText(), 1, true)
        assert.is_true(line:GetNumLines() > 1)
        assert.are.same({}, ns.Widgets.CutTexts(d:GetParent()))
        assert.is_true(d.lines[4]:GetTop() <= line:GetBottom() - 3)
    end)
end)
