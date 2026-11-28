-- The pop-outs of every main tab (SDD 138), for the gates (tight_spec, fit_spec): each pop-out window's global name,
-- its window and tab, how to open it and how to put it back. Each is a window of its own, checked with its subtabs.
local M = {}

M.LIST = {
    { "SalvagerGearPopOut", "main", "deals" },
    { "SalvagerSalvagerPopOut", "main", "salvager" },
    { "SalvagerLedgerSalesPopOut", "ledger", "sales" },
    { "SalvagerLedgerPurchasesPopOut", "ledger", "purchases" },
    { "SalvagerLedgerAccuracyPopOut", "ledger", "accuracy" },
    { "SalvagerReportsGoldPopOut", "reports", "gold" },
    { "SalvagerReportsGearPopOut", "reports", "gear" },
    { "SalvagerReportsMaterialsPopOut", "reports", "materials" },
    { "SalvagerReportsCompetitionPopOut", "reports", "competition" },
    { "SalvagerReportsCampPopOut", "reports", "camp" },
    { "SalvagerChartsProfitPopOut", "charts", "profit" },
    { "SalvagerChartsMaterialPopOut", "charts", "material" },
    { "SalvagerChartsValuePopOut", "charts", "value" },
    { "SalvagerChartsHourPopOut", "charts", "hour" },
}

local function popsOf(ns, window)
    return ({ main = ns.UI.pops, ledger = ns.LedgerWindow.pops, reports = ns.Reports.pops, charts = ns.Market.pops })[window]
end

--- Adds the pop-outs to a gate's lists: `windows` (global names), `short` (global -> short name, optional) and
--- `open` (global -> opener, optional).
function M.Add(ns, windows, short, open)
    for _, p in ipairs(M.LIST) do
        if windows then windows[#windows + 1] = p[1] end
        if short then short[p[1]] = "pop." .. p[2] .. "." .. p[3] end
        if open then open[p[1]] = function() popsOf(ns(), p[2]).PopOut(p[3]) end end
    end
end

--- Puts a pop-out back (after its checks), so the next window sees its tab at home again; nothing for the others.
function M.Close(ns, global)
    for _, p in ipairs(M.LIST) do
        if p[1] == global then popsOf(ns, p[2]).PutBack(p[3], true) end
    end
end

return M
