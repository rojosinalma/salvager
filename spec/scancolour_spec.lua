-- The colours of a last-scan table's cells (UI.md Tables 7: grey = not known): "Unknown seller" grey in every row, a
-- known seller's name and every number white, "You" gold, whatever the reused font string drew before. The sim showed
-- the Breakdown's first row in grey: its font string had drawn the grey empty note, and the plain cells after it had
-- no colour code of their own (SDD 132). The Buy tab has no Seller column (0.4.14).
-- Both ways: the note first, then scanned lines; scanned lines, then the note.
local wow = require("spec.wow")

describe("Last-scan table colours (SDD 132)", function()
    local env, ns
    local DUST = 11083
    local WHITE, GREY, GOLD = "ffffffff", "ff808080", "ffffd100"

    setup(function()
        env = wow.install({ layout = true })
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    local function first(fs) return (tostring(fs:GetText() or ""):match("^|c(%x%x%x%x%x%x%x%x)") or "own"):lower() end
    local function lines()
        return {
            { p = 480, q = 20, mine = 0, who = { "" }, n = 1 },
            { p = 500, q = 6, mine = 3, who = { "Thrallbank" }, n = 2 },
            { p = 520, q = 9, mine = 0, who = { "Grimbeard", "" }, n = 3 },
        }
    end
    --- Every shown row of `list` (a last-scan table with lines): its cells' colours.
    -- `noSeller`: the Buy tab (0.4.14, no Seller column): every cell is a white number, the first one too.
    local function checkLines(list, where, noSeller)
        local seen = 0
        for r, row in ipairs(list.rows) do
            if row:IsShown() and row.data and not row.data.span then
                seen = seen + 1
                local seller = tostring(row.cells[1]:GetText())
                for _, part in ipairs({ "Unknown seller", "Thrallbank", "Grimbeard", "You" }) do
                    local at = seller:find(part, 1, true)
                    if at then
                        local code = seller:sub(1, at - 1):match("|c(%x%x%x%x%x%x%x%x)$")
                        local want = part == "Unknown seller" and GREY or (part == "You" and GOLD or WHITE)
                        assert.are.equal(want, code and code:lower(), where .. " row " .. r .. " " .. part)
                    end
                end
                if noSeller then
                    local text = tostring(row.cells[1]:GetText())
                    assert.are.equal(WHITE, first(row.cells[1]), where .. " row " .. r .. " cell 1")
                    for _, part in ipairs({ "seller", "Thrallbank", "Grimbeard", "You" }) do
                        assert.is_nil(text:find(part, 1, true), where .. " row " .. r .. ": " .. part)
                    end
                end
                for i = 2, #list.columns do
                    -- (An empty cell draws nothing: the Buy tab's Yours where you list none.)
                    if (row.cells[i]:GetText() or "") ~= "" then
                        assert.are.equal(WHITE, first(row.cells[i]), where .. " row " .. r .. " cell " .. i)
                    end
                end
            end
        end
        assert.is_true(seen >= 3, where .. ": rows shown")
    end
    local function checkNote(list, where)
        local row = list.rows[1]
        assert.is_true(row.data and row.data.span or false, where .. ": the note")
        assert.are.equal(GREY, first(row.cells[1]), where)
    end
    local function both(list, refresh, where, noSeller)
        -- The grey note first, then the scanned lines.
        ns.db.lastScan = {}
        refresh()
        checkNote(list, where .. " never scanned")
        ns.LastScan.Put(DUST, lines(), env.clock - 60)
        refresh()
        checkLines(list, where .. " after the note", noSeller)
        -- And the other way round.
        ns.db.lastScan = {}
        refresh()
        checkNote(list, where .. " after the lines")
    end

    it("draws its own colour in every cell of the Breakdown window's table", function()
        ns.Breakdown.Open(DUST)
        both(ns.Breakdown.scanParts.list, function() ns.Breakdown.Refresh() end, "Breakdown")
    end)

    it("draws its own colour in every cell of the Auction window's Buy tab", function()
        ns.Auction.Open(DUST, "buy")
        both(_G.SalvagerBuyPanel.list, function() ns.Auction.Refresh() end, "Buy", true)
    end)
end)
