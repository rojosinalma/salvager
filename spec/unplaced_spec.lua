local wow = require("spec.wow")

-- A table refreshed before the client has placed it (a panel shown in this very frame: its width reads 0 until the
-- client lays it out) keeps its first column's title whole. The client's self-check logged "auction/sell cut text:
-- Price each" (2026-11-29 03:56, the Sell tab clicked after Buy) and "materials/materials cut text: Material": with
-- a width of 0 every other column was left out and the first squeezed to 10 px for that frame (SDD 132l).
describe("A table not placed yet keeps its titles whole (SDD 132l)", function()
    local function cutLogged(ns)
        local out = {}
        for _, rec in ipairs(ns.LogBook.Records()) do
            if rec.cat == "layout" and tostring(rec.msg):find("cut text", 1, true) then out[#out + 1] = rec.msg end
        end
        return table.concat(out, "\n")
    end

    it("the Sell tab clicked after Buy, its table's width 0 in that frame", function()
        local env = wow.install({ layout = true })
        local DUST = 10940
        env.items[DUST] = { name = "Strange Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.db.prices[DUST] = { p = 143, lo = 140, t = env.clock - 60 }
        ns.db.lastScan = ns.db.lastScan or {}
        ns.db.lastScan[DUST] = { t = env.clock - 30, lines = { { p = 140, q = 20 }, { p = 150, q = 40 } } }
        ns.Auction.Open(DUST, "buy")                 -- (none in the bags: Buy)
        local list = _G.SalvagerPostFrame.list
        -- The client: not placed yet in the frame the panel shows.
        rawset(list, "GetWidth", function() return 0 end)
        ns.Auction.Select("sell")
        local h = list.headers[1]
        assert.are.equal("Price each", h:GetText())
        assert.is_true(h:GetWidth() >= h:GetUnboundedStringWidth(), "the title's box is narrower than its text")
        assert.are.equal("", cutLogged(ns))
        -- The next frame: placed, laid out again at its width.
        rawset(list, "GetWidth", nil)
        list.scripts.OnSizeChanged(list)
        assert.is_true(h:GetWidth() >= h:GetUnboundedStringWidth())
        assert.is_true(list.headers[2]:IsShown())
        assert.are.equal("", cutLogged(ns))
    end)
end)
