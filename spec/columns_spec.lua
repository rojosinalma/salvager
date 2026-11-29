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
        -- A statement keeps its amounts flush right; running text cut to the room (the Log's Message) stays left.
        assert.are.equal("RIGHT", W.ColumnJustify(2, { { "What" }, { "Amount" }, statement = true }))
        assert.are.equal("LEFT", W.ColumnJustify(4, ns.LogView.COLUMNS))
        assert.are.equal("CENTER", W.ColumnJustify(2, ns.LogView.COLUMNS))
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

    it("wraps a long title (col.wrap) onto two lines at the space that keeps the wider line narrowest", function()
        assert.are.equal("Average expected\ndisenchant value (EDV)", W.WrapTitle("Average expected disenchant value (EDV)"))
        assert.are.equal("Band", W.WrapTitle("Band"))
        local l = list({ { "Band", 100 }, { "Average expected disenchant value (EDV)", 80, wrap = true, sub = "low - avg - high" } },
            { { cells = { "26-30", "1s - 2s - 3s" } } })
        assert.are.equal(22 + W.TITLE_LINE_H + W.SUB_H, l.headHeight)
        assert.is_truthy(l.headers[2]:GetText():find("\n", 1, true))
        assert.is_false(wow.isCut(l.headers[2]))
        assert.is_true(l.headers[2]:GetWidth() < W.TextWidth("Average expected disenchant value (EDV)"))
    end)

    it("draws a totals row's line under the whole table, its first column too", function()
        local l = list({ { "Name", 100 }, { "Paid", 80 }, { "Profit", 80 } },
            { { cells = { "Total", "3s", "1s" }, rule = "under", pinned = true, bold = true }, { cells = { "Boots", "3s", "1s" } } })
        local rule = l.rows[1].rules[1]
        assert.is_true(rule:IsShown())
        assert.are.equal(l:GetLeft() + 1, rule:GetLeft())
        assert.are.equal(l:GetRight() - 1, rule:GetRight())
    end)

    it("the Accuracy's titles: the full names with their abbreviations, the comparisons in abbreviations", function()
        local keys = {}
        for i, col in ipairs(ns.Reports.COLUMNS.accuracy) do keys[i] = col[1] end
        assert.are.same({ "Band", "Disenchanted", "Average purchase price (APP)", "Average expected disenchant value (EDV)",
            "Average disenchant value (DV)", "EDV/DV %", "Average expected loss (EL)", "Average actual loss (AL)", "EL/AL %",
            "Average expected profit (EP)", "Average actual profit (AP)", "EP/AP %" }, keys)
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
