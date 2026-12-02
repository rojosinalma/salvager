-- Columns of 2026-11-29 (SDD 153, the user): one justification rule (the first column left, every other centred),
-- a range's parts on a second line under its title, the Accuracy's full names on two lines, a totals row's line
-- across the whole table, a line under the Odds' column titles, room right of a chart's last point.
local wow = require("spec.wow")

local function load()
    wow.install({ layout = true })
    _G.SalvagerDB = nil
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    return ns
end

describe("The tables' columns (SDD 153)", function()
    local ns, W
    setup(function()
        ns = load()
        W = ns.Widgets
    end)

    local function list(cols, rows, opts)
        local l = W.List(_G.UIParent, opts)
        l:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 0, 0)
        l:SetSize(900, 300)
        l:SetColumns(cols)
        l:SetSource(#rows, function(i) return rows[i] end)
        l:Refresh()
        return l
    end

    it("justifies by one rule: the first column left, every other centred, whatever a definition says", function()
        local l = list({ { "Name", 100 }, { "Paid", 80, "RIGHT" }, { "When", 80, "LEFT" }, { "Rate", 50, "CENTER" } },
            { { cells = { "Boots", "1g 20s", "2026-11-29", "50%" } } })
        assert.are.same({ "LEFT", "CENTER", "CENTER", "CENTER" }, { l.headers[1]:GetJustifyH(), l.headers[2]:GetJustifyH(),
            l.headers[3]:GetJustifyH(), l.headers[4]:GetJustifyH() })
        local cells = l.rows[1].cells
        assert.are.same({ "LEFT", "CENTER", "CENTER", "CENTER" }, { cells[1]:GetJustifyH(), cells[2]:GetJustifyH(),
            cells[3]:GetJustifyH(), cells[4]:GetJustifyH() })
        -- Any table (the user, 2026-12-01): a statement's amounts and the Log's Message are centred too.
        assert.are.equal("CENTER", W.ColumnJustify(2, { { "What" }, { "Amount" }, statement = true }))
        assert.are.equal("LEFT", W.ColumnJustify(1, { { "What" }, { "Amount" }, statement = true }))
        for i = 2, #ns.LogView.COLUMNS do assert.are.equal("CENTER", W.ColumnJustify(i, ns.LogView.COLUMNS)) end
        assert.are.equal("LEFT", W.ColumnJustify(1, ns.LogView.COLUMNS))
    end)

    it("draws a title's second line under it, grey, in a taller title band, the column as wide as the wider line", function()
        local l = list({ { "Name", 100 }, { "Profit", 80, sub = "low - avg - high" }, { "Paid", 80 } },
            { { cells = { "Boots", "1s", "2s" } } })
        assert.are.equal(22 + W.SUB_H, l.headHeight)
        local sub = l.subs[2]
        assert.is_true(sub:IsShown())
        assert.are.equal("low - avg - high", sub:GetText())
        assert.is_false(l.subs[3]:IsShown())
        assert.is_false(wow.isCut(sub))
        assert.is_true(l.headers[2]:GetWidth() >= W.TextWidth("low - avg - high", W.SUB_FONT))
        -- The rows start under it.
        local _, _, _, _, y = l.rows[1]:GetPoint(1)
        assert.are.equal(-(22 + W.SUB_H), y)
        -- Without such a column the band is one line again.
        l:SetColumns({ { "Name", 100 }, { "Paid", 80 } })
        l:Refresh()
        assert.are.equal(22, l.headHeight)
        assert.is_false(l.subs[2]:IsShown())
    end)

    it("wraps a title wider than its values to their width, its abbreviation on the grey line (SDD 159)", function()
        -- Fits its values: one line, "Name (ABBR)".
        assert.are.same({ "Purchase price (PP)", nil, 1 }, { W.TitleLayout("Purchase price (PP)", nil, 1000) })
        -- Wider than its values: the name wrapped word by word, the abbreviation under it.
        local t, sub, n = W.TitleLayout("Purchase price (PP)", nil, 10)
        assert.are.same({ "Purchase\nprice", "PP", 2 }, { t, sub, n })
        -- A range: the abbreviation leads its parts on the grey line.
        assert.are.same({ "Expected profit", "EP: low - avg - high", 1 },
            { W.TitleLayout("Expected profit (EP)", "low - avg - high", 2000) })
        -- The first column never wraps.
        assert.are.same({ "Expected return (ER %)", nil, 1 }, { W.TitleLayout("Expected return (ER %)", nil, 0, true) })
        -- At most three lines, never inside a word.
        local long = "Average expected disenchant value deviation of the band now"
        t, sub, n = W.TitleLayout(long .. " (X %)", nil, 0)
        assert.is_true(n <= W.TITLE_LINES)
        assert.are.equal("X %", sub)
        assert.are.equal(long, (t:gsub("\n", " ")))
        -- In a table: the band as tall as its tallest title, the column as wide as its widest word.
        local l = list({ { "Band", 100 }, { "Purchase price (PP)", 80 }, { "Gear profit", 80 } },
            { { cells = { "26-30", "7", "a long value here" } } })
        assert.are.equal(22 + W.TITLE_LINE_H + W.SUB_H, l.headHeight)
        assert.are.equal("Purchase\nprice", l.headers[2]:GetText())
        assert.are.equal("PP", l.subs[2]:GetText())
        assert.are.equal("Gear profit", l.headers[3]:GetText())   -- (fits its values)
        assert.is_false(l.subs[3]:IsShown())
        assert.is_true(l.headers[2]:GetWidth() >= W.TextWidth("Purchase"))
        assert.is_false(wow.isCut(l.headers[2]))
    end)

    it("starts the first column's title, its top-level rows and its totals at one x, one step in under each heading", function()
        local l = list({ { "Band", 200 }, { "Paid", 80 } }, {
            { cells = { "Total", "3s" }, bold = true, pinned = true, rule = "under" },
            { cells = { "Armor", "3s" }, group = true, open = true },
            { cells = { "Uncommon", "3s" }, group = true, open = true, indent = 22 },
            { cells = { "26-30", "3s" }, indent = 44 } })
        local x = l.headers[1]:GetLeft()
        local function textX(r) return l.rows[r].cells[1]:GetLeft() end
        assert.are.equal(x, textX(1))
        assert.are.equal(x, textX(2))
        assert.are.equal(x + 22, textX(3))
        -- (Under its heading Uncommon one step further: the user, 2026-12-02, "Expanded items should always be indented
        -- from their parent header"; until then no deeper than one step.)
        assert.are.equal(x + 44, textX(4))
        -- Date groups (`depth`, the user 2026-11-30): each level one step right of its parent heading's text.
        local dated = list({ { "Material", 200 }, { "Paid", 80 } }, {
            { cells = { "Total", "3s" }, bold = true, pinned = true, rule = "under" },
            { cells = { "2026", "3s" }, group = true, open = true },
            { cells = { "Nov", "3s" }, group = true, open = true, indent = 22, depth = 1 },
            { cells = { "30", "3s" }, group = true, open = true, indent = 44, depth = 2 },
            { cells = { "2x Soul Dust", "3s" }, indent = 66, depth = 3 } })
        local dx = dated.headers[1]:GetLeft()
        for r, step in ipairs({ 0, 0, 1, 2, 3 }) do
            assert.are.equal(dx + 22 * step, dated.rows[r].cells[1]:GetLeft(), "row " .. r)
        end
        -- Rows with an item icon: the title starts after the icon, where their text does.
        local items = list({ { "Material", 200 }, { "Paid", 80 } }, { { cells = { "Soul Dust", "3s" }, itemID = 11083 } })
        assert.are.equal(items.headers[1]:GetLeft(), items.rows[1].cells[1]:GetLeft())
        assert.is_true(items.headers[1]:GetLeft() > items:GetLeft() + 20)
        -- A table without headings has no indent.
        local flat = list({ { "What", 200 }, { "Amount", 80 } }, { { cells = { "Buyout", "3s" }, indent = 14 } })
        assert.are.equal(flat.headers[1]:GetLeft(), flat.rows[1].cells[1]:GetLeft())
    end)

    it("draws a totals row's line under the whole table, its first column too", function()
        local l = list({ { "Name", 100 }, { "Paid", 80 }, { "Profit", 80 } },
            { { cells = { "Total", "3s", "1s" }, rule = "under", pinned = true, bold = true }, { cells = { "Boots", "3s", "1s" } } })
        local rule = l.rows[1].rules[1]
        assert.is_true(rule:IsShown())
        assert.are.equal(l:GetLeft() + 1, rule:GetLeft())
        assert.are.equal(l:GetRight() - 1, rule:GetRight())
    end)

    it("the Accuracy's titles: the full names with their abbreviations (SDD 159)", function()
        local keys = {}
        for i, col in ipairs(ns.Reports.COLUMNS.accuracy) do keys[i] = col[1] end
        assert.are.same({ "Band", "Item level", "Disenchanted", "Average purchase price (APP)", "Average expected disenchant value (EDV)",
            "Average actual disenchant value (ADV)", "Average disenchant value deviation (EDV/ADV %)", "Average expected loss (EL)",
            "Average actual loss (AL)", "Average loss deviation (EL/AL %)", "Average expected return (ER %)",
            "Average actual return (AR %)", "Average return deviation (ER/AR %)", "Average expected profit (EP)",
            "Average actual profit (AP)", "Average profit deviation (EP/AP %)",
            "Total actual profit (TAP)" }, keys)
    end)
end)

describe("The Odds' cards (SDD 153)", function()
    it("have a line under their column titles", function()
        local ns = load()
        local stack = ns.Widgets.CardList(_G.UIParent)
        stack:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 0, 0)
        stack:SetSize(600, 400)
        stack:SetColumns({ { "Material", 150 }, { "Rate", 60 } })
        stack:SetCards({ { title = "26-30", rows = { { cells = { "Soul Dust", "75%" } } } } })
        stack:Refresh()
        local card = stack.cards[1]
        assert.is_true(card.heads:IsShown())
        assert.is_true(card.headRule:IsVisible())
        assert.are.equal(card.heads:GetBottom(), card.headRule:GetBottom())
        assert.are.equal("CENTER", card.headTexts[2]:GetJustifyH())
        assert.are.equal("CENTER", card.rows[1].cells[2]:GetJustifyH())
    end)
end)

describe("A chart (SDD 153)", function()
    it("keeps room right of its last point, so the mouse finds it inside the plot", function()
        local ns = load()
        local chart = ns.Widgets.Chart(_G.UIParent)
        chart:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 0, 0)
        chart:SetSize(500, 300)
        chart:SetData({ from = 0, to = 100, lines = { { points = { { 0, 1 }, { 100, 2 } }, color = { 1, 1, 1 }, label = "Price" } } })
        chart:Refresh()
        assert.are.equal(0, chart.xOf(0))
        assert.are.equal(chart.plotWidth - 12, chart.xOf(100))
    end)
end)
