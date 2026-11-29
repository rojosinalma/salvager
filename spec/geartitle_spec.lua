-- Gear Details' section titles wrap and push their tables down (UI.md Tables 2: no text is cut; Layout 6). A title's
-- box was its text's own height, which the client gives as it lays out; with the runs of spaces of "gives  rates" a
-- title took a line more than its box (monkey seed 404, 0.4.12). Each title's box is now its measured height.
local wow = require("spec.wow")

describe("Gear Details' wrapped section titles", function()
    local ns
    setup(function()
        wow.closer = true   -- (the client's line count with runs of spaces, as the scenario specs draw it)
        wow.install({ layout = true })
        _G.SalvagerDB = nil
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)
    teardown(function() wow.closer = nil end)

    it("are never cut, at any width the window gets", function()
        -- Its value at the scan differs from now: the outcomes' title says "prices moved since the scan (...)".
        local cut = {}
        for _, q in ipairs({ 2, 3, 4 }) do
            for ilvl = 5, 65, 3 do
                for _, value in ipairs({ 1, 17917, 1234567 }) do
                    local d = { auctionID = ilvl * 10 + q, itemID = 5001, quality = q, classID = 4, ilvl = ilvl,
                        buyout = 10000, value = value, profit = value - 10000, lose = 0.27,
                        link = "|cff1eff00|Hitem:5001::|h[Alpha Boots]|h|r" }
                    ns.Scanner.deals = { d }
                    ns.GearWindow.Open(d)
                    for _, text in ipairs(ns.Widgets.CutTexts(ns.GearWindow.Frame())) do
                        cut[#cut + 1] = q .. "/" .. ilvl .. "/" .. value .. ": " .. text:sub(1, 60)
                    end
                end
            end
        end
        assert.are.same({}, cut)
    end)
end)
