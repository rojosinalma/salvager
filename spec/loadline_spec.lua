local wow = require("spec.wow")

-- The load line of the Log as a sentence in the player's words (UI.md Tables 18, SDD 142e).
describe("The load line (SDD 142e)", function()
    local function loadLine(salvager)
        wow.install({})
        local ns = wow.loadAddon()
        _G.SalvagerDB = { settings = { salvagerBuy = salvager } }
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        for _, e in ipairs(ns.db.log) do
            if e.cat == "session" and tostring(e.msg):find("loaded", 1, true) then return e end
        end
    end

    it("says the version and whether buys count the Arcane Salvager, yes or no", function()
        local on = loadLine(true)
        assert.is_table(on, "no load line")
        assert.are.equal("Salvager " .. on.kv.version .. " loaded; buys count the Arcane Salvager: yes.", on.msg)
        assert.are.equal("Salvager " .. on.kv.version .. " loaded; buys count the Arcane Salvager: no.", loadLine(false).msg)
    end)
end)
