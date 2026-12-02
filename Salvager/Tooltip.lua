-- Salvager: tooltip lines for gear (disenchant value, buy limit) and materials (price, stock, break-even).
local _, ns = ...

local Data, Ledger = ns.Data, ns.Ledger

local COLOR = "|cff9370db"

-- Min disenchants (SDD 171): one grey line where the numbers above rest on fewer of your disenchants than the minimum.
local function minDeLine(tooltip, count, what)
    local why = ns.MinDe.MarkNote(count or 0, ns.MinDisenchants(), what)
    if why then tooltip:AddLine("Salvager: " .. why, 0.5, 0.5, 0.5, true) end
end

local function addLines(tooltip, link)
    if not ns.db or not link then return end
    if ns.db.settings.tooltipInfo == false then return end   -- (Options, UI, "Salvager info in item tooltips")
    local id = ns.ItemID(link)
    if not id then return end
    if Data.MATERIAL_BY_ID[id] then
        local info = ns.PriceInfo(id)
        local price = info and info.p
        local age = info and info.t and math.floor((time() - info.t) / 60)   -- (of the price shown)
        local mark = ns.PriceMark(info)
        local when = string.format("%s min ago", age or "?")
        tooltip:AddDoubleLine(COLOR .. "Salvager average price|r",
            price and string.format("%s%s (%s)", mark or "", ns.Money(price, "average"),
                when)
                or "not scanned", 1, 1, 1, 1, 1, 1)
        local note = ns.PriceNote(info)
        if note then tooltip:AddLine(note, 0.6, 0.6, 0.6, true) end
        -- (The material's own medians, as the Materials show them; the forecast's blend is not shown here.)
        local function own(value, x)
            return string.format("%s, %d %s (weighted %s)%s", value, x.count, x.count == 1 and "sale" or "sales",
                ns.WeightText(x.n), x.few and " (few sales)" or "")
        end
        local ratio, r = ns.OwnSellRatio(id)
        tooltip:AddDoubleLine(COLOR .. "Salvager median sell price ratio|r",
            ratio and own(string.format("%.1f%%", ratio * 100), r) or "no sale yet", 1, 1, 1, 1, 1, 1)
        local seconds, tts = ns.OwnTimeToSell(id)
        tooltip:AddDoubleLine(COLOR .. "Salvager median time to sell|r",
            seconds and own(ns.DurationText(seconds), tts) or "no sale yet", 1, 1, 1, 1, 1, 1)
        local perUnit = ns.DepositPerUnit(id)
        tooltip:AddDoubleLine(COLOR .. "Salvager calculated deposits lost per unit sold|r",
            string.format("%.2f copper", perUnit), 1, 1, 1, 1, 1, 1)
        local s = ns.db.ledger.stock[id]
        if s and s.qty > 0 then
            local avg = Ledger.AvgCost(ns.db.ledger, id)
            local be = Ledger.BreakEven(ns.db.ledger, id, ns.Cut())
            tooltip:AddDoubleLine(COLOR .. "Salvager stock|r", avg
                and string.format("%d at %s avg cost, calculated break-even %s", s.qty, ns.Money(avg, "average"),
                    ns.Money(be, "calculated"))
                or string.format("%d, cost unknown", s.qty), 1, 1, 1, 1, 1, 1)
        end
        minDeLine(tooltip, ns.DisenchantCounts().mats[id], "gave this material")
        return
    end
    local classID = ns.ClassOf(link)
    if classID ~= Data.CLASS_WEAPON and classID ~= Data.CLASS_ARMOR then return end
    if ns.NoDisenchant(id) then
        tooltip:AddLine(COLOR .. "Salvager:|r cannot be disenchanted", 1, 1, 1)
        return
    end
    local v, outcomes = ns.ItemValue(link)
    if not v then return end
    local label = COLOR .. "Salvager expected disenchant value (EDV)|r"
    local text = ns.Money(v.net, "estimate")
    if #v.missing > 0 then text = text .. " (some prices missing)" end
    tooltip:AddDoubleLine(label, text, 1, 1, 1, 1, 1, 1)
    -- The range of one disenchant: two real outcomes in whole units (SDD 116).
    local sp = outcomes and ns.Spread(outcomes)
    if sp and sp.low and sp.high and sp.low.id == sp.high.id and sp.low.qty == sp.high.qty then
        -- (One possible outcome, one material in one count: one value, not a range of two equal ones, UI.md Tables 1.)
        tooltip:AddDoubleLine(COLOR .. "Salvager only outcome|r", string.format("%s %s%s", ns.OutcomeWhat(sp.low),
            ns.Money(sp.low.value, "estimate"), sp.unproven and (" (" .. ns.NOT_PROVEN .. ")") or ""), 1, 1, 1, 1, 1, 1)
    elseif sp and sp.low and sp.high then
        tooltip:AddDoubleLine(COLOR .. "Salvager pessimistic - optimistic|r", string.format("%s %s - %s %s%s",
            ns.OutcomeWhat(sp.low), ns.Money(sp.low.value, "estimate"), ns.OutcomeWhat(sp.high),
            ns.Money(sp.high.value, "estimate"),
            sp.unproven and (" (" .. ns.NOT_PROVEN .. ")") or ""), 1, 1, 1, 1, 1, 1)
    end
    local basis = ns.LimitBasis(v, outcomes)
    local limit, manual = ns.BuyLimit(ns.QualityOf(link), classID, outcomes and outcomes.band, basis)
    tooltip:AddDoubleLine(COLOR .. (manual and "Salvager buy below|r" or "Salvager calculated buy below|r"),
        (manual and ns.Money(limit, "raw") or ns.Money(limit, "calculated")) .. (manual and " (set by hand)" or "")
        .. (ns.SalvagerForBuy() and " (Arcane Salvager bonus)" or ""), 1, 1, 1, 1, 1, 1)
    if outcomes and outcomes.band then
        minDeLine(tooltip, ns.DisenchantCounts().bands[Ledger.BandKey(ns.QualityOf(link), classID, outcomes.band)],
            "of this band")
    end
    if outcomes and IsShiftKeyDown() then
        if sp and sp.list and #sp.list > 0 then
            tooltip:AddLine(COLOR .. "Salvager estimated chance and expected value of each outcome|r", 1, 1, 1)
        end
        for _, x in ipairs(sp and sp.list or {}) do
            tooltip:AddDoubleLine("   " .. math.floor(x.chance * 100 + 0.5) .. "% " .. ns.OutcomeWhat(x),
                ns.Money(x.value, "estimate"), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        end
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
        local link = data and data.hyperlink
        if not link and tooltip.GetItem then link = select(2, tooltip:GetItem()) end
        local ok, err = pcall(addLines, tooltip, link)
        if not ok and not ns.tooltipErrorShown then
            ns.tooltipErrorShown = true
            ns.Print("tooltip error: %s", tostring(err))
        end
    end)
end
