-- Salvager: reports from the ledger (chat and the Log tab).
local _, ns = ...

local Ledger, Model = ns.Ledger, ns.Model

local Report = {}
ns.Report = Report


--- Lines for the band summary: planned vs actual, cost, and observed odds vs the table.
function Report.Lines()
    local lines = {}
    local by = Ledger.Report(ns.db.ledger)
    local keys = {}
    for k in pairs(by) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local qa, ca, ba = Ledger.BandOf(a)
        local qb, cb, bb = Ledger.BandOf(b)
        -- Gear type first, quality under it, then the band (the one grouping, SDD 80).
        if ca ~= cb then return ca > cb end
        if qa ~= qb then return qa < qb end
        return ba < bb
    end)
    for _, k in ipairs(keys) do
        local b = by[k]
        local q, classID, band = Ledger.BandOf(k)
        local head = string.format("%s, %s %s: %d disenchants (%d with Salvager). Average expected disenchant value "
            .. "(EDV) %s, average expected materials value (EMV) %s each",
            ns.CLASS_LABEL[classID] or "?", ns.QualityText(q), ns.BandRange(q, band),
            b.n, b.salvager, ns.Money(b.planned / b.n, "average"), ns.Money(b.value / b.n, "average"))
        if b.costKnown > 0 then head = head .. string.format(", average paid %s", ns.Money(b.cost / b.costKnown, "average")) end
        lines[#lines + 1] = head
        local outcomes = Model.Outcomes(q, classID, band)
        local expected = {}
        if outcomes then for _, r in ipairs(outcomes.results) do expected[r.id] = r end end
        for id, m in pairs(b.mats) do
            local e = expected[id]
            lines[#lines + 1] = string.format("   %s: rate %d%% of disenchants (table %s), average %.2f units each time",
                ns.MaterialName(id), math.floor(m.hits / b.n * 100 + 0.5),
                e and (math.floor(e.chance * 100 + 0.5) .. "%") or "not in table", m.qty / m.hits)
        end
    end
    return lines
end

--- Totals: disenchants, cost, value, and realised sales.
--- soldProfit counts only units with a known cost (and the deposits lost); the net of the other units
--- is in untrackedNet, the deposits lost in depositsLost.
function Report.Totals()
    local l = ns.db.ledger
    local t = { n = #l.disenchants, cost = 0, value = 0, sold = 0, soldNet = 0, soldProfit = 0, untracked = 0,
        untrackedNet = 0, depositsLost = 0 }
    for _, r in ipairs(l.disenchants) do
        t.cost = t.cost + (r.cost or 0)
        t.value = t.value + (r.value or 0)
    end
    for _, s in ipairs(l.sales) do
        if s.lost then
            t.depositsLost = t.depositsLost - s.net
        else
            t.sold = t.sold + s.count
            t.soldNet = t.soldNet + s.net
            t.untracked = t.untracked + (s.untracked or 0)
            t.untrackedNet = t.untrackedNet + (s.netUntracked or 0)
        end
        t.soldProfit = t.soldProfit + (s.profit or 0)
    end
    -- The rolled-up days (Ledger.Archive).
    for _, a in ipairs(l.archive and l.archive.d or {}) do
        t.n, t.cost, t.value = t.n + a.n, t.cost + a.paid, t.value + a.value
    end
    for _, s in ipairs(l.archive and l.archive.s or {}) do
        if s.lost then
            t.depositsLost = t.depositsLost - s.net
        else
            t.sold, t.soldNet = t.sold + s.count, t.soldNet + s.net
            t.untracked, t.untrackedNet = t.untracked + s.untracked, t.untrackedNet + s.netUntracked
        end
        t.soldProfit = t.soldProfit + s.profit
    end
    return t
end

function Report.Print()
    local t = Report.Totals()
    ns.Print("%d disenchants: total paid %s, total expected materials value (EMV) %s. Sold %d materials for a net "
        .. "total %s, net profit %s.", t.n, ns.Money(t.cost, "calculated"), ns.Money(t.value, "estimate"), t.sold,
        ns.Money(t.soldNet, "calculated"), ns.Money(t.soldProfit, "calculated"))
    if t.untracked > 0 then
        ns.Print("Not in the profit: %d sold with no recorded cost, net total %s after the cut.", t.untracked,
            ns.Money(t.untrackedNet, "calculated"))
    end
    if t.depositsLost > 0 then
        ns.Print("Total deposits lost (expired or cancelled): %s, in the profit.", ns.Money(t.depositsLost, "calculated"))
    end
    for _, line in ipairs(Report.Lines()) do ns.Print(line) end
end
