-- Every row under a heading is indented from that heading, each level further (the user, 2026-12-02: "Expanded items
-- should always be indented from their parent header. Check everywhere this is true."; UI.md Tables 27). The levels
-- come from the rows as they show (Widgets.IndentLevels); the self-check (Widgets.IndentProblem) logs any row whose
-- text is not right of its heading's, in every window the specs and the sim draw.
local wow = require("spec.wow")

describe("Rows under a heading are indented from it, each level further", function()
    local ns
    setup(function()
        wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    local function rowsOf()
        return {
            { cells = { "Armor" }, open = true, group = true },
            { cells = { "Uncommon" }, open = true, group = true, indent = 22 },
            { cells = { "1-15" }, indent = 22 },            -- (as indented as its heading: under it all the same)
            { cells = { "16-20" }, indent = 44 },
            { cells = { "Rare" }, open = true, group = true, indent = 22 },
            { cells = { "1-25" }, indent = 44 },
            { cells = { "Weapons" }, open = true, group = true },
            { cells = { "Total" }, bold = true },
        }
    end

    it("counts the headings each row is under", function()
        local rows = rowsOf()
        local lv = ns.Widgets.IndentLevels(#rows, function(r) return rows[r] end)
        local got = {}
        for i, r in ipairs(rows) do got[i] = lv[r] end
        assert.are.same({ 0, 1, 2, 2, 1, 2, 0, 0 }, got)
    end)

    it("draws each level one step right of its heading's text in a table", function()
        local rows = rowsOf()
        local list = ns.Widgets.List(_G.UIParent, {})
        list:SetSize(400, 400)
        list:SetColumns({ { "Band", 150, kind = "raw" }, { "Count", 60, kind = "raw" } })
        list:SetSource(#rows, function(i) return rows[i] end)
        list:Refresh()
        local x = {}
        for i, r in ipairs(rows) do x[i] = list.textX(r) end
        assert.is_true(x[2] > x[1] and x[3] > x[2] and x[4] > x[2] and x[6] > x[5] and x[5] > x[1])
        assert.are.equal(x[3], x[4])
        assert.are.equal(x[1], x[7])
        assert.is_nil(ns.Widgets.IndentProblem(#rows, function(r) return rows[r] end, list.textX))
    end)

    it("names a row that is not right of its heading", function()
        local rows = rowsOf()
        local bad = ns.Widgets.IndentProblem(#rows, function(r) return rows[r] end, function(d) return d.indent or 0 end)
        assert.is_truthy(bad and bad:find("1-15", 1, true) and bad:find("Uncommon", 1, true))
    end)
end)
