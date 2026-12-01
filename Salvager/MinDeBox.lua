-- Salvager: the "Min disenchants" filter (SDD 171), its saved value and its control. The rules are in MinDe.lua.
local _, ns = ...

local MinDe, W = ns.MinDe, ns.Widgets

local BOX_W = 46   -- four digits and the X
local STATE_FONT = "GameFontHighlightSmall"

--- The minimum now (0 = off): one saved setting for every window.
function ns.MinDisenchants()
    return MinDe.Parse(ns.db and ns.db.settings and ns.db.settings.minDisenchants)
end

--- Sets it (a text or a number); every window draws again.
function ns.SetMinDisenchants(value)
    local n = MinDe.Parse(value)
    if n == ns.MinDisenchants() then return end
    ns.db.settings.minDisenchants = n
    ns.Log("INFO", "options", "min disenchants " .. (n > 0 and tostring(n) or "off"), { min = n })
    ns.Fire("SALVAGER_MINDE")
end

-- Your disenchants per band, gear and material over all time (Ledger.Counts), kept until the ledger changes.
local counts
function ns.DisenchantCounts()
    if not counts then counts = ns.Ledger.Counts(ns.db.ledger) end
    return counts
end
ns.On("SALVAGER_LEDGER", function() counts = nil end)

-- A new minimum draws every window that shows it again (their own refreshes: nothing else changed).
ns.On("SALVAGER_MINDE", function()
    for _, w in ipairs({ { ns.UI, "RequestRefresh" }, { ns.Materials, "Refresh" }, { ns.Reports, "Refresh" },
        { ns.Market, "Refresh" }, { ns.LedgerWindow, "Refresh" }, { ns.Breakdown, "Refresh" },
        { ns.GearBreakdown, "Refresh" }, { ns.LimitsWindow, "Refresh" }, { ns.GearWindow, "Refresh" } }) do
        local fn = w[1] and w[1][w[2]]
        if fn then fn() end
    end
end)

--- Adds the filter to `bar` (a Widgets.Bar of filters): its label, the number box (the Search widget's parts: the X
--- and Escape clear it) and the state right of it (grey "All", orange "N hidden"). `opts.view`: the key the view's
--- rows count their hidden rows under (MinDe.SetHidden; a text, or a function that gives it);
--- `opts.count`: which count this view filters on, for the
--- help (a text, or a function that gives it). Returns the control: :Update() after the rows are made, :SetShown(on),
--- .label (to place it by hand), .edit, .state.
function ns.MinDeBox(bar, opts)
    local help = function()
        local count = opts.count
        if type(count) == "function" then count = count() end
        return MinDe.Help(count)
    end
    local edit = W.Search(bar, BOX_W, function()
        local n = ns.MinDisenchants()
        return n > 0 and tostring(n) or ""
    end, function(text) ns.SetMinDisenchants(text) end)
    edit.isSearch, edit.isMinDe = nil, true
    edit:SetNumeric(true)
    edit:SetMaxLetters(#tostring(MinDe.MAX))
    edit:SetJustifyH("RIGHT")
    W.Tooltip(edit, MinDe.NAME, help)
    W.Tooltip(edit.clear, "Clear " .. MinDe.NAME, "Shows every row again. Escape in the box does the same.")
    local label, area = bar:AddFilter(MinDe.NAME, edit, BOX_W, help)
    local state = W.Label(bar, "", STATE_FONT)
    bar:Add(state, 0, 6)
    local function viewKey()
        if type(opts.view) == "function" then return opts.view() end
        return opts.view
    end
    local box = { label = label, area = area, edit = edit, state = state, parts = { label, area, edit, state } }
    local searchUpdate = edit.Update
    function box.Update()
        searchUpdate(edit)
        local min = ns.MinDisenchants()
        local on = min > 0
        local text, tone = MinDe.State(min, MinDe.Hidden(viewKey() or ""))
        state:SetText(text)
        if tone == "hidden" then state:SetTextColor(1, 0.5, 0.25) else state:SetTextColor(0.5, 0.5, 0.5) end
        -- On: the box's edge and its number in gold.
        if on then edit:SetTextColor(1, 0.82, 0) else edit:SetTextColor(1, 1, 1) end
        for _, key in ipairs({ "Left", "Middle", "Right" }) do
            local art = rawget(edit, key)
            if type(art) == "table" and art.SetVertexColor then
                if on then art:SetVertexColor(1, 0.82, 0) else art:SetVertexColor(1, 1, 1) end
            end
        end
    end
    function box.SetShown(_, shown)
        for _, x in ipairs(box.parts) do x:SetShown(shown) end
    end
    --- The right end of the control as it shows now (its state, else its box).
    function box.RightOf()
        return (state:GetText() or "") ~= "" and state or edit
    end
    box:Update()
    return box
end
