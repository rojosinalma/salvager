-- Salvager: the Odds view (SDD 114). Per gear type, quality and item level band: what the game's table says each
-- disenchant gives, against what your disenchants gave, with or without the Arcane Salvager. A tab of the Reports
-- window, and a window of its own when popped out from there ("Salvager Odds").
local _, ns = ...

local Ledger, Data, Model, W = ns.Ledger, ns.Data, ns.Model, ns.Widgets

local Odds = {}
ns.Odds = Odds

local GREY, RED = "|cff808080", "|cffff4040"
-- Each level of the cards (gear type, quality, band) sits one step (22 px) right of its heading card's title: a heading
-- card's title is 28 px in (its arrow first), a band card's 8 (the user, 2026-12-02: "Expanded items should always be
-- indented from their parent header"; Widgets.IndentProblem checks it).
local INDENT = 22
local BAND_SHIFT = 20   -- (a band card's title 8 px in, a heading card's 28: the band card that much further in)

--- The filters (saved with the Odds window: Gear, Quality, Bands, "Filter salvager results", "Only bands with my
--- data", "Show salvager columns", the closed headings). Before 0.3.148 they were kept with the Ledger window.
function Odds.Filter()
    ns.db.windows.odds = ns.db.windows.odds or {}
    local saved = ns.db.windows.odds
    if not saved.filter then
        local old = ns.db.windows.ledger or {}
        saved.filter = old.oddsFilter or { qualities = old.oddsQuality, bandsOff = old.oddsBandsOff,
            dataOnly = old.oddsDataOnly }
        old.oddsFilter, old.oddsQuality, old.oddsBandsOff, old.oddsDataOnly, old.oddsTab = nil, nil, nil, nil, nil
    end
    return ns.LedgerWindow.FilterSet(saved.filter)
end

--- Is a band of item levels lo..up inside one of the ticked item level ranges? The ranges are the
--- scan's level bands; a rare or epic band, which is wider, shows when it overlaps a ticked one.
local function levelShown(lo, up, off)
    local from = 1
    for _, range in ipairs(ns.LevelBands()) do
        if not off[range.up] and lo <= range.up and up >= from then return true end
        from = range.up + 1
    end
    return false
end

local function pct(x) return math.floor(x * 100 + 0.5) .. "%" end
local function grey(t) return GREY .. t .. "|r" end
-- A value with the Salvager in its color; grey ("none", "too few") stays grey.
local SALV = ns.SALVAGER_COLOR
local function salv(t) return (t == "" or t:find(GREY, 1, true) == 1) and t or (SALV .. t .. "|r") end

-- One material's observed cells from a band of Ledger.Report: hits, rate, average quantity. `few`: they rest on too
-- few results (the weight under Model.FEW_RESULTS): grey with "*" (UI.md Tables 2, Data 2).
local function seen(band, id, few)
    local n = band and band.n or 0
    local m = band and band.mats[id]
    if n == 0 then return grey("0"), grey("-"), grey("-") end
    local rate, qty = pct((m and m.hits or 0) / n), m and string.format("%.2f", m.qty / m.hits) or nil
    if few then return m and tostring(m.hits) or grey("0"), grey(rate .. "*"), qty and grey(qty .. "*") or grey("-") end
    return m and tostring(m.hits) or grey("0"), rate, qty or grey("-")
end
Odds.FEW_NOTE = "* = few results: the weight of your disenchants of this band is under " .. Model.FEW_RESULTS
    .. ", so one lucky result moves the rate a lot."

--- The learned Salvager shape a material of the band starts from with the Salvager (SDD 118): dust and essence. On
--- that material's row hover (it left the card's "?", the user 2026-12-02). nil for a material without one.
local function shapeLine(r)
    if not (r and r.bonus and not r.unexpected) then return nil end
    local dist, shape = ns.SalvagerShape(r)
    if not dist then return nil end
    local parts = {}
    for q = r.min, r.max + 1 do
        if (dist[q] or 0) > 0 then parts[#parts + 1] = q .. ": " .. pct(dist[q]) end
    end
    return "Estimated Salvager shape, " .. ns.MaterialName(r.id) .. ": " .. table.concat(parts, ", ")
        .. " (its kind in all bands: " .. ns.WeightedResultsText(shape.n, shape.few) .. "; the band's own results refine it)"
end

--- Every item level band of every quality and gear type that the filters show: the game's table and what your
--- disenchants gave. With "Show salvager columns" on, the observed columns are the disenchants
--- without it, and the materials it adds to (dust, essence) have the rate and quantity with it too.
--- @return table bands  { quality, classID, band, n, nWith, both, value, limit, lose, average, outcomes, rows }
--- `x`: another filter than the Reports' Odds tab's (Odds.BandFilter: one band, for the Band Odds window).
function Odds.Bands(x)
    x = x or Odds.Filter()
    local both = x.both and true or false
        -- Two passes over the records (without and with the Salvager); the filter's view and all of them are their sums.
    -- (Four passes made the view twice as slow, 0.4.0.)
    local without = Ledger.Report(ns.db.ledger, nil, function(r) return not r.salvager end)
    local with = Ledger.Report(ns.db.ledger, nil, function(r) return r.salvager and true or false end)
    -- The disenchants the facts count (Results, Disenchants without / with): as "Filter salvager results" says; both while
    -- "Show salvager columns" is on.
    local passWithout = ns.LedgerWindow.FilterPasses(x, nil, nil, nil, false)
    local passWith = ns.LedgerWindow.FilterPasses(x, nil, nil, nil, true)
    local countWithout, countWith = both or passWithout, both or passWith
    local function merged(a, b)
        local out = {}
        for _, part in ipairs({ a or {}, b or {} }) do
            for key, p in pairs(part) do
                local o = out[key]
                if not o then o = { n = 0, value = 0, mats = {} } out[key] = o end
                o.n, o.value = o.n + p.n, o.value + p.value
                for id, m in pairs(p.mats) do
                    local om = o.mats[id] or { hits = 0, qty = 0 }
                    o.mats[id] = om
                    om.hits, om.qty = om.hits + m.hits, om.qty + m.qty
                end
            end
        end
        return out
    end
    local filtered = merged(passWithout and without or nil, passWith and with or nil)
    local all = merged(without, with)
    local function results(part)
        local sum = 0
        for _, m in pairs(part and part.mats or {}) do sum = sum + (m.hits or 0) end
        return sum
    end
    local opts = ns.ValueOptions()
    local bands = {}
    for _, q in ipairs({ { 2, Data.GREEN }, { 3, Data.BLUE }, { 4, Data.PURPLE } }) do
        for _, classID in ipairs({ Data.CLASS_ARMOR, Data.CLASS_WEAPON }) do
            local lo = 1
            for _, b in ipairs((x.qualities[q[1]] and x.classes[classID]) and q[2] or {}) do
                local quality, up = q[1], b.up
                local inRange = levelShown(lo, up, x.bandsOff)
                lo = up + 1
                local key = Ledger.BandKey(quality, classID, up)
                local mine, mineWith = filtered[key], nil
                if both then mine, mineWith = without[key], with[key] end
                local n, nWith = mine and mine.n or 0, mineWith and mineWith.n or 0
                if inRange and (x.only == nil or x.only == up) and (n + nWith > 0 or not x.dataOnly) then
                    -- The rates used (SDD 99): the table blended with your results of the band, with or without the
                    -- Salvager as buying counts it (not the filter's): Buy below and the loss chance rest on them.
                    local outcomes = ns.Outcomes(quality, classID, up, opts.salvager)
                    local v = Model.Value(outcomes, ns.PriceOf, opts)
                    local limit = ns.BuyLimit(quality, classID, up, (ns.LimitBasis(v, outcomes)))
                    local everything = all[key]
                    local entry = { quality = quality, classID = classID, band = up, n = n, nWith = nWith, both = both,
                        value = v, limit = limit, outcomes = outcomes, rows = {},
                        lose = limit > 0 and Model.LossChance(outcomes, ns.PriceOf, opts, limit) or nil,
                        average = everything and everything.n > 0 and everything.value / everything.n or nil,
                        allN = everything and everything.n or 0,
                        -- The facts: disenchants without and with the Salvager, and the results they gave.
                        dWithout = countWithout and without[key] and without[key].n or 0,
                        dWith = countWith and with[key] and with[key].n or 0,
                        results = (countWithout and results(without[key]) or 0) + (countWith and results(with[key]) or 0) }
                    -- Few results (UI.md Data 2): the weight of the disenchants the columns rest on, against the floor.
                    local wWithout = (ns.Outcomes(quality, classID, up, false) or {}).n or 0
                    local wWith = (ns.Outcomes(quality, classID, up, true) or {}).n or 0
                    local mineW = both and wWithout or ((passWithout and wWithout or 0) + (passWith and wWith or 0))
                    entry.few, entry.fewWith = mineW < Model.FEW_RESULTS, wWith < Model.FEW_RESULTS
                    entry.wWithout, entry.wWith = wWithout, wWith   -- (the card's Weighted fact shows both)
                    local inTable = {}
                    local function row(id, r)
                        local hits, rate, qty = seen(mine, id, entry.few)
                        local expected = r and not r.unexpected
                        local cells = { ns.MaterialText(id),
                            expected and pct(r.tableChance) or (RED .. "not expected|r"),
                            expected and (r.min == r.max and tostring(r.min) or (r.min .. "-" .. r.max)) or "",
                            rate, qty }
                        local m = mine and mine.mats[id]
                        -- The values it sorts by (Widgets.List / CardList: a click on a title): numbers, not texts.
                        -- (The Material column by its name: a click sorts by name, Widgets.SortClick; none, the
                        -- materials' order the rows come in.)
                        local sort = { nil, expected and r.tableChance or nil,
                            expected and (r.min + r.max) / 2 or nil, n > 0 and (m and m.hits or 0) / n or nil,
                            m and m.hits > 0 and m.qty / m.hits or nil }
                        -- Its results (how many of your disenchants gave it) on the row's hover (they left the table).
                        local lines = { "Results: " .. tostring(m and m.hits or 0) .. " of your " .. n .. " disenchants "
                            .. "of this band gave it" .. (both and " (without the Salvager)" or "") .. "." }
                        if both then
                            -- Every material, shards too: most disenchants are with the Salvager, so without these
                            -- columns their shards showed nowhere (the user, 2026-12-01). The game has no table of it.
                            local _, wRate, wQty = seen(mineWith, id, entry.fewWith)
                            cells[6], cells[7] = salv(wRate), salv(wQty)
                            local w = mineWith and mineWith.mats[id]
                            sort[6] = nWith > 0 and (w and w.hits or 0) / nWith or nil
                            sort[7] = w and w.hits > 0 and w.qty / w.hits or nil
                            lines[#lines + 1] = "Results with the Salvager: " .. tostring(w and w.hits or 0) .. " of "
                                .. nWith .. "."
                        end
                        -- (The note only when a cell of the row has the "*": a band with no results has none.)
                        for i = 4, 7 do
                            if cells[i] and tostring(cells[i]):find("*", 1, true) then
                                lines[#lines + 1] = Odds.FEW_NOTE
                                break
                            end
                        end
                        lines[#lines + 1] = shapeLine(r)
                        entry.rows[#entry.rows + 1] = { itemID = id, cells = cells, price = ns.PriceOf(id), sort = sort,
                            hits = hits, lines = lines }
                    end
                    for _, r in ipairs(outcomes.results) do
                        inTable[r.id] = true
                        row(r.id, r)
                    end
                    -- What came that the table does not have for this band.
                    for _, part in ipairs({ mine, mineWith }) do
                        for id in pairs(part and part.mats or {}) do
                            if not inTable[id] then
                                inTable[id] = true
                                row(id, nil)
                            end
                        end
                    end
                    -- (In the materials' one order, UI.md Tables 16: a click on Material sorts by name.)
                    Data.SortMaterials(entry.rows, function(e) return e.itemID end)
                    bands[#bands + 1] = entry
                end
            end
        end
    end
    return bands
end

local function note()
    return Odds.Filter().dataOnly and "No disenchants yet in the selected bands. Untick \"Only bands with my data\" "
        .. "to see the tables." or "Nothing selected: pick a quality and an item level band above."
end

--- The columns, in groups, each after a line and under a heading of its own (UI.md Tables 17): the game's table
--- ("Game rates": Rate, Qty), yours ("Your rates": Rate, Avg qty), and with "Show salvager columns" on the
--- Salvager's ("Salvager rates", light blue). Each group is Rate, then the quantity. The three "Rate" titles have keys
--- of their own for the column chooser. How many of your disenchants gave a material (its results) is on the row's
--- hover; the band's total is the card's first fact.
-- (Short titles, the user, 0.4.0: the cards were as wide as their titles. The group headings say whose rates.)
local FEW_HELP = "Grey with *: few results, the weight of the disenchants the column rests on is under "
    .. Model.FEW_RESULTS .. ": too few to trust. The card's Weighted fact shows it: Your rates rest on the first "
    .. "number (without the Salvager) while \"Show salvager columns\" is on, else on the results \"Filter salvager "
    .. "results\" keeps; Salvager rates on the second (with it)."
local TABLE_HELP = "By the game's disenchant table the addon uses (Classic's table; not confirmed for Forever)."
local COLUMNS = {
    { "Material", 150, kind = "raw", help = { "Material", "What a disenchant in this band can give: the game's table, and what came "
        .. "in yours that the table does not have (\"not expected\"). Hover a row: how many of your disenchants gave it. "
        .. "Click one: where yours came from." } },
    { "Rate", 60, sep = true, group = "Game rates", key = "Result rate (table)", kind = "raw", help = {
        "Rate: result rate (Game rates)", "How often this material comes from one disenchant in this band. " .. TABLE_HELP } },
    { "Units", 56, key = "Quantity (table)", kind = "raw", help = { "Units (Game rates)",
        "How many come when a disenchant gives it. " .. TABLE_HELP } },
    { "Rate", 60, sep = true, group = "Your rates", key = "Result rate (yours)", kind = "calculated",
        formula = "your disenchants of the band that gave it / your disenchants of the band x 100", help = {
        "Rate: result rate (Your rates)", "How often it came in your disenchants in this band: the disenchants that gave it ÷ "
        .. "Disenchants (as \"Filter salvager results\" says; without the Salvager while \"Show salvager columns\" "
        .. "is on).", FEW_HELP } },
    { "Avg units", 70, key = "Avg quantity", kind = "average",
        formula = "the units it gave in your disenchants / the disenchants that gave it",
        help = { "Avg units: average units (Your rates)", "How many came "
        .. "on average when a disenchant of yours gave it: an average of whole units (one disenchant gives a whole number).",
        FEW_HELP } },
}
-- The Salvager's columns: after a line of their own, in the Salvager's color (heading, titles and values; grey still
-- says "too few" or "none"). Their keys stay the plain titles (the column chooser's saved choices).
local COLOR_HELP = "In the Salvager's color (light blue): with the Salvager, observed only."
local SALVAGER_COLUMNS = {
    { SALV .. "Rate|r", 70, key = "Rate with Salvager", sep = true, group = SALV .. "Salvager rates|r", kind = "calculated",
        formula = "your disenchants with the Salvager that gave it / your disenchants with the Salvager x 100", help = {
        "Rate: rate with the Salvager (Salvager rates, light blue)", "How often it came in your disenchants with the "
        .. "Arcane Salvager's bonus, every material (the Salvager adds to dust and essence, not to shards). The game "
        .. "has no table of it.", FEW_HELP, COLOR_HELP } },
    { SALV .. "Avg units|r", 80, key = "Quantity with Salvager", kind = "average",
        formula = "the units it gave in your disenchants with the Salvager / those disenchants that gave it", help = {
        "Avg units: average units with the Salvager (Salvager rates, light blue)",
        "How many came on average with the Salvager's bonus, when a disenchant gave it (an average of whole units).",
        FEW_HELP, COLOR_HELP } },
}
Odds.SALVAGER_COLUMNS = SALVAGER_COLUMNS
function Odds.Columns()
    local cols = {}
    for i, c in ipairs(COLUMNS) do cols[i] = c end
    if Odds.Filter().both then for _, c in ipairs(SALVAGER_COLUMNS) do cols[#cols + 1] = c end end
    return cols
end

local RESULTS_HELP = { "Materials",
    "How many materials those disenchants gave: one per material a disenchant gave (dust and an essence from one "
        .. "disenchant count two).",
    "As \"Filter salvager results\" says (both while \"Show salvager columns\" is on).",
    "Hover a material's row: its own count." }
local DISENCHANTS_HELP = { "Disenchants: total / without / with the Arcane Salvager",
    "How many of your disenchants are in this band, three numbers: all of them, then those without the Salvager's "
        .. "bonus, then those with it (light blue). The first is the sum of the other two.",
    "With the Salvager: the disenchant had the Arcane Salvager's bonus, as recorded with each disenchant.",
    "As \"Filter salvager results\" says (both while \"Show salvager columns\" is on)." }
local WEIGHT_HELP = { "Weighted results",
    "The weight of your disenchants of this band that the rates, the range and Estimated loss risk rest on (with or without the "
        .. "Salvager as buying counts it, SDD 118).",
    "Recent ones weigh more: each counts 0.5^(its age in days / 30), a half-life of 30 days, so today's count 1 and a "
        .. "month old 0.5.",
    "\"(few)\" under " .. Model.FEW_RESULTS .. ": too few, the game's table weighs more, and your rates show grey with *." }
local HEADING_HELP = { "All the bands under this heading",
    "Materials: how many materials the disenchants of these bands gave (one per material a disenchant gave).",
    "Disenchants total / without / with the Arcane Salvager: all the disenchants of these bands, then those without "
        .. "it, then those with it (light blue).",
    "As \"Filter salvager results\" says. Click the heading: open or close it." }
local LABEL = "|cffc0c0c0"   -- (the facts' labels on the gold title band: see Odds.ResultsText)
local DOT = LABEL .. "· |r"
Odds.HELP = { results = RESULTS_HELP, disenchants = DISENCHANTS_HELP, weighted = WEIGHT_HELP, heading = HEADING_HELP }

--- The facts' texts (a band's card and each heading, UI.md Words 2): "Results N", "Disenchants t/a/b" (t all of them,
--- a without the Salvager, b with it in its light blue; SDD 152), "Weighted W" with "(few)" under the floor. They
--- stand on the gold title band: the labels in a light grey and the values white, for a contrast of 4.5:1 there
--- (UI.md Controls 12); a count has no color of gain or loss (Tables 7: those are for signed numbers), the word
--- "(few)" says it.
Odds.LABEL = LABEL
local function factLabel(t) return LABEL .. t .. "|r" end
local function value(t) return "|cffffffff" .. t .. "|r" end   -- (a colour of its own: SDD 132h)
function Odds.ResultsText(n) return factLabel("Materials") .. " " .. value(tostring(n or 0)) end
function Odds.DisenchantsText(a, b)
    a, b = a or 0, b or 0
    return factLabel("Disenchants") .. " " .. value(tostring(a + b)) .. factLabel("/") .. value(tostring(a))
        .. factLabel("/") .. SALV .. tostring(b) .. "|r"
end
--- `wWithout`, `wWith` (a band's card): the two weights, without / with the Salvager (the second in its light blue),
--- as the Disenchants fact; "(few)" for the weight buying counts (`o`). Without them: `o`'s weight alone.
function Odds.WeightedText(o, wWithout, wWith)
    local w = value(ns.WeightText(o and o.n or 0))
    if wWithout then
        w = value(ns.WeightText(wWithout)) .. factLabel("/") .. SALV .. ns.WeightText(wWith or 0) .. "|r"
    end
    return factLabel("Weighted") .. " " .. w .. ((o and o.few) and factLabel(" (few)") or "")
end
local LOSS_HELP = { "Estimated loss risk", "The chance that one disenchant is worth less than Buy below (the most the addon "
    .. "lets you pay), so the risk when you pay the full limit. \"-\" when the limit is 0. The \"?\" has the rest." }

--- The range of one disenchant of the band at today's prices: its pessimistic and optimistic outcomes (SDD 116).
local function rangeLine(band)
    local sp = ns.Spread(band.outcomes)
    if not (sp.low and sp.high) then return "Range now: -" end
    return string.format("Range now: %s %s (pessimistic: 9 in 10 get this or more) to %s %s (optimistic: 1 in 10)%s.",
        ns.OutcomeWhat(sp.low), ns.Money(sp.low.value, "estimate"), ns.OutcomeWhat(sp.high), ns.Money(sp.high.value, "estimate"),
        sp.unproven and (", " .. ns.NOT_PROVEN) or "")
end

--- The "?" of a band's card: its money, one line each (the user, 2026-12-02: "the odds tab should only show money
--- related info"). Its rule and the rates it rests on are on the hover of its Weighted fact, a material's Salvager
--- shape on that material's row, the rest in the general "?" of the Odds tab (Odds.HelpLines).
local function moreLines(band)
    local v = band.value
    local lines = { ns.QualityText(band.quality) .. " " .. (ns.CLASS_LABEL[band.classID] or "") .. " "
        .. ns.BandRange(band.quality, band.band) .. ": money",
        "EDV now: " .. ns.Money(v.net, "estimate") .. (#v.missing > 0 and grey(" (a material has no price)") or "")
            .. ". What one disenchant is worth on average over many pieces at today's prices, after the cut; one "
            .. "disenchant gives one of its outcomes.",
        rangeLine(band),
        "Buy below (calculated): " .. ns.Money(band.limit, "calculated") .. ". EDV now minus your minimum profit (the pessimistic value "
            .. "for a rule not measured on Forever), or the limit you set in the Limits window.",
        "Your average: " .. (band.average and ns.Money(band.average, "average") or "-") .. ". What your " .. band.allN
            .. " disenchants of this band gave on average, at the prices of the moment." }
    for _, r in ipairs(band.rows) do
        lines[#lines + 1] = "Average price now, " .. tostring(r.cells[1]) .. ": "
            .. (r.price and ns.Money(r.price, "average") or "no price")
    end
    return lines
end

--- The help of a band's Weighted fact: what the weight is, then this band's: the rates it rests on and its rule.
local function weightHelp(band)
    local o = band.outcomes
    local help = {}
    for i, line in ipairs(WEIGHT_HELP) do help[i] = line end
    help[#help + 1] = "This band: " .. ns.WeightedResultsText(o.n, o.few) .. " from " .. (o.count or 0)
        .. (o.salvager and " disenchants with the Salvager" or " disenchants without the Salvager")
        .. ", as buying counts it. EDV now, Buy below and Estimated loss risk rest on the table blended with them."
    help[#help + 1] = "Weighted shows two: without the Salvager / with it (light blue). " .. FEW_HELP
    help[#help + 1] = "Rule: " .. ns.EVIDENCE_TEXT[Model.Evidence(o)] .. "."
    return help
end

--- One band's card: its title, its facts with their help, its material rows, its money behind its "?".
function Odds.BandCard(band, title, indent)
    return { title = title, indent = indent, pair = true, rows = band.rows, band = band,
        facts = { { Odds.ResultsText(band.results), help = RESULTS_HELP },
            { DOT .. Odds.DisenchantsText(band.dWithout, band.dWith), help = DISENCHANTS_HELP },
            { DOT .. Odds.WeightedText(band.outcomes, band.wWithout, band.wWith), help = weightHelp(band) },
            { DOT .. factLabel("Estimated loss risk") .. " " .. value(band.lose and pct(band.lose) or "-"), help = LOSS_HELP } },
        more = function() return moreLines(band) end }
end

--- The general "?" of the Odds tab (at the right end of its first filter row): what the cards show and how the
--- rates learn, said once for every card (the card's "?" has its money only). The band window has none.
function Odds.HelpLines()
    local E = ns.EVIDENCE_TEXT
    local function rule(key) return (E[key]:gsub(": ", " = ", 1)) end
    return {
        "Per gear type, quality and item level band: what the game's table says a disenchant gives (Game rates), what "
            .. "your disenchants gave (Your rates), and what they gave with the Arcane Salvager (Salvager rates, light "
            .. "blue, observed only).",
        "Game rates: " .. (TABLE_HELP:gsub("^By", "by")),
        ns.LEARNING_LINES[1], ns.LEARNING_LINES[2],
        "Weighted: the weight of your disenchants of a band. \"(few)\" under " .. Model.FEW_RESULTS .. ": too few, the "
            .. "game's table weighs more, and your rates show grey with *.",
        "Rule (on the hover of a card's Weighted): " .. rule("observed") .. "; " .. rule("documented") .. "; "
            .. rule("inferred") .. ".",
        "Estimated Salvager shape (on the hover of a dust or essence row): how the Salvager's extra unit falls, learned "
            .. "per material kind from all your bands; the band's own results refine it.",
        "Money: the \"?\" on a band's card has its EDV now, range, Buy below, your average and the prices used.",
        "Click a material: where yours came from. Click a heading: open or close it." }
end

--- The cards: a heading per gear type, a heading per quality under it (both open and close, remembered), and a
--- card per band under those, two per row where they fit, titled with the band's range.
function Odds.Cards()
    local x = Odds.Filter()
    -- Min disenchants (SDD 171): a band's card stays with at least that many Disenchants (the first number of its
    -- fact); a heading stays while one card under it stays, and sums the cards shown.
    local min = ns.MinDisenchants()
    local bands, hidden = ns.MinDe.Keep(Odds.Bands(), min, function(band) return band.dWithout + band.dWith end)
    ns.MinDe.SetHidden("odds", hidden)
    local headingHelp = HEADING_HELP
    if min > 0 then
        headingHelp = {}
        for i, line in ipairs(HEADING_HELP) do headingHelp[i] = line end
        headingHelp[#headingHelp + 1] = ns.MinDe.TotalNote(min, hidden)
    end
    local byKey = {}
    for _, band in ipairs(bands) do byKey[Ledger.BandKey(band.quality, band.classID, band.band)] = band end
    -- Each heading (gear type, quality) sums up the bands under it: Results, Disenchants total / without / with.
    local function head(of, label)
        local res, a, b = 0, 0, 0
        for _, band in ipairs(of) do res, a, b = res + band.results, a + band.dWithout, b + band.dWith end
        return { cells = { label }, summary = Odds.ResultsText(res) .. "  " .. DOT .. Odds.DisenchantsText(a, b),
            results = res, dWithout = a, dWith = b }
    end
    local rows = ns.GroupedRows(bands, function(band)
        return { key = Ledger.BandKey(band.quality, band.classID, band.band), cells = { "" } }
    end, head, INDENT, { collapsed = x.collapsed, changed = function() Odds.Refresh() end })
    local cards = {}
    for _, r in ipairs(rows) do
        if r.head then
            cards[#cards + 1] = { heading = true, title = r.cells[1], open = r.open, onClick = r.onClick, indent = r.indent,
                summary = r.summary, help = headingHelp, results = r.results, dWithout = r.dWithout, dWith = r.dWith }
        else
            cards[#cards + 1] = Odds.BandCard(byKey[r.key], r.cells[1], (r.indent or 0) + BAND_SHIFT)
        end
    end
    if #cards == 0 then
        cards[1] = { title = grey(hidden > 0 and ns.MinDe.Empty("band", min) or note()), rows = {} }
    end
    return cards
end

--- The same as one flat list (the specs read it): each band's facts, then its material rows.
function Odds.Rows()
    local rows = {}
    for _, band in ipairs(Odds.Bands()) do
        rows[#rows + 1] = { band = band, cells = { ns.QualityText(band.quality) .. " " .. ns.BandRange(band.quality, band.band),
            tostring(band.n), band.lose and pct(band.lose) or "-" } }
        for _, r in ipairs(band.rows) do rows[#rows + 1] = r end
    end
    return rows
end

------------------------------------------------------------------ the view

local views = {}         -- every Odds view (the Reports' tab, and its pop-out's)

--- Is the Odds tab in its window of its own now (the Reports' pop-out, SDD 138)?
function Odds.PoppedOut() return ns.Reports.pops.IsOut("odds") end

--- An Odds view on `parent`: its filter row(s) and the stack of cards. `bar`: its filter row; `checkBar`: a second
--- filter row for the two checks where the first is full (nil: they end the first).
function Odds.NewView(parent, bar, checkBar)
    local view = { bar = bar, checkBar = checkBar }
    local x = Odds.Filter()
    local function changed()
        view.stack.offset = 0
        Odds.Refresh()
    end
    -- The filter row, as everywhere: Gear, Quality, Bands, "Filter salvager results"; then the two checks. (The pop-out is in the
    -- window's title bar, SDD 138.)
    view.controls = ns.LedgerWindow.FilterRow(bar, x, changed, true)
    view.salvagerDrop = view.controls[#view.controls]
    W.ReasonTip(view.salvagerDrop)
    -- The general "?" at the right end of the first filter row (the cards' "?" have their money only, 2026-12-02).
    view.help = W.HelpButton(bar, "Breakdown, Odds", Odds.HelpLines, { tooltip = { "Help",
        "Click to see what the cards show and how their rates learn. A card's \"?\" has its money." } })
    bar:AddRight(view.help, 22)
    local row = checkBar or bar
    view.dataOnly = W.Check(row, "Only bands with my data",
        "Lists only the item level bands you have disenchanted in. Untick it to see the table of every band.",
        function(on)
            Odds.Filter().dataOnly = on or nil
            changed()
        end)
    row:AddCheck(view.dataOnly)
    view.both = W.Check(row, "Show salvager columns",
        "Your results without the Arcane Salvager in the usual columns, and two columns more for every material "
            .. "with it: Rate with Salvager and Avg quantity with Salvager. \"Filter salvager results\" has no effect meanwhile.",
        function(on)
            Odds.Filter().both = on or nil
            changed()
        end)
    row:AddCheck(view.both)
    view.minDe = ns.MinDeBox(row, { view = "odds", count = "the band card's Disenchants, its first number (all of "
        .. "them; with or without the Salvager as \"Filter salvager results\" says)." })
    view.stack = W.CardList(parent)
    -- The cards' column chooser once, at the right end of the second filter row: the cards share their columns (the
    -- user, 2026-12-02).
    view.stack:ChooserOn(row)
    -- The cards' Collapse all / Expand all (SDD 149): the + / - at the left end of the first card's title band.
    view.groupAll = W.GroupAllButton(view.stack)
    view.stack.groupAll = view.groupAll
    view.stack.onColumnsChanged = function() Odds.Refresh() end
    view.stack.sortId = "odds"   -- (one order with and without the Salvager columns)
    function view:SetShown(on)
        self.bar:SetShown(on)
        if self.checkBar then self.checkBar:SetShown(on) end
        self.stack:SetShown(on)
    end
    function view:Refresh()
        local f0 = Odds.Filter()
        self.dataOnly:SetChecked(f0.dataOnly and true or false)
        self.both:SetChecked(f0.both and true or false)
        for _, c in ipairs(self.controls) do if c.Update then c:Update() end end
        -- (While both show, "Filter salvager results" does nothing: off, with the reason, UI.md Actions 3.)
        self.salvagerDrop:SetEnabled(not f0.both)
        self.salvagerDrop.reason = f0.both and "\"Show salvager columns\" is on: the columns show both."
            or nil
        self.stack:SetColumns(Odds.Columns(), f0.both and "odds.salvager" or "odds")
        local cards = Odds.Cards()
        self.stack:SetCards(cards)
        self.minDe:Update()
        local any, open = W.HeadingsOf(cards)
        self.groupAll:Sync(any, open, { f0.collapsed }, Odds.Refresh)   -- (before the cards: the first one makes room)
        self.stack:Refresh()
    end
    views[#views + 1] = view
    return view
end

--- Draws every Odds view on show: the Reports' tab and its pop-out (the Reports draw both).
function Odds.Refresh()
    if ns.Reports and ns.Reports.Refresh then ns.Reports.Refresh() end
end

--- Moves the odds to their own window (the Reports' pop-out of the Odds tab, SDD 138).
function Odds.PopOut() ns.Reports.pops.PopOut("odds") end

--- Puts the odds back in the Reports' Odds tab, and shows it.
function Odds.PutBack() ns.Reports.pops.PutBack("odds") end

------------------------------------------------------------------ one band's odds, in a window of its own

-- "Salvager Disenchant Odds" (the user, 2026-12-01: "when clicking a band range another window should open displaying the
-- odds for that specific item/rarity/band. This applies from any table displaying a band range"): the Odds card of
-- one gear type, quality and item level band, with and without the Salvager, whatever the Reports' filters say. A
-- band row without a gear type (the Limits: Armor and Weapons in one row) shows both cards.
local bandWin = {}
Odds.bandWin = bandWin   -- (the specs read it)

--- Is this a band the window can show? `ref` = { quality, classID or nil, band }.
function Odds.IsBand(ref)
    return type(ref) == "table" and ns.QUALITY_NAME[ref.quality] ~= nil and type(ref.band) == "number"
end

--- The filter that shows one band alone: every Salvager state, both sets of rates.
function Odds.BandFilter(ref)
    local x = ns.LedgerWindow.FilterSet({})
    x.qualities = { [ref.quality] = true }
    if ref.classID then x.classes = { [ref.classID] = true } end
    x.both, x.only = true, ref.band
    return x
end

--- The cards of the band on show: one, or Armor's and Weapons' where the row had no gear type.
function Odds.BandCards(ref)
    local cards = {}
    for _, band in ipairs(Odds.Bands(Odds.BandFilter(ref))) do
        cards[#cards + 1] = Odds.BandCard(band, ns.BandShort(band.quality, band.classID, band.band))
    end
    -- (One card alone is as wide as it needs: no room kept for a second one beside it.)
    if #cards == 1 then cards[1].pair = nil end
    if #cards == 0 then cards[1] = { title = grey("The game has no disenchant table for this band."), rows = {} } end
    return cards
end

-- The band window's room around its cards: the title bar over them, the margin under them and at the sides.
local BAND_TOP, BAND_BOTTOM, BAND_SIDE = 32, 14, 12

--- Draws the band window, sized to its cards both ways (the user, 2026-12-02: "the window should be sized to fit"):
--- as wide as they need and as tall, no strip left empty; a scroll bar only when they are taller than the screen.
function Odds.RefreshBand()
    local f = bandWin.f
    if not (f and f:IsShown() and bandWin.ref) or bandWin.fitting then return end
    bandWin.fitting = true   -- (its own size change comes back here: once is enough)
    local cols = {}
    for _, c in ipairs(COLUMNS) do cols[#cols + 1] = c end
    for _, c in ipairs(SALVAGER_COLUMNS) do cols[#cols + 1] = c end
    local stack, ref = bandWin.stack, bandWin.ref
    local view = ref.quality .. ":" .. tostring(ref.classID) .. ":" .. ref.band
    stack:SetColumns(cols, "odds.salvager")
    stack:SetCards(Odds.BandCards(ref))
    local maxH = math.floor((tonumber((UIParent:GetHeight())) or 768) - 40)
    -- (Twice at most: without a scroll bar first, then with one where the cards are taller than the screen.)
    stack.barOff = true
    for _ = 1, 2 do
        stack:Refresh()
        W.FitTables(f, { stack }, view)
        local h = BAND_TOP + (stack.contentHeight or 0) + BAND_BOTTOM
        if h <= maxH or not stack.barOff then
            f:SetHeight(math.min(h, maxH))
            break
        end
        stack.barOff = false
    end
    stack:Refresh()
    bandWin.fitting = nil
    W.CheckLayout(f, { stack }, view)
end

--- Opens the Band Odds window on one band.
function Odds.OpenBand(ref)
    if not Odds.IsBand(ref) then return end
    if not bandWin.f then
        -- (Fixed: its size is its cards', Odds.RefreshBand; the player does not size it.)
        local f = W.Window("SalvagerBandOddsFrame", "Salvager Disenchant Odds", "bandodds", 560, 260, 300, 200, true)
        f.layoutName = "bandodds"
        f.checkLater = true   -- (the self-check after the height too, Odds.RefreshBand)
        bandWin.f = f
        local stack = W.CardList(f)
        bandWin.stack = stack
        stack:SetPoint("TOPLEFT", f, "TOPLEFT", BAND_SIDE, -BAND_TOP)
        stack:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -BAND_SIDE, BAND_BOTTOM)
        stack.widthOf = function() return (tonumber((f:GetWidth())) or 0) - 2 * BAND_SIDE end
        stack.margin = 2 * BAND_SIDE
        stack.sortId = "odds"
        -- The ⋮ and the "?" in the card's title band (the user, 2026-12-02): no column kept right of the card for them.
        stack:ChooserInCard()
        stack.onColumnsChanged = Odds.RefreshBand
        f.onResize = Odds.RefreshBand   -- (a size set from outside, a saved layout: fitted again)
        f:HookScript("OnShow", Odds.RefreshBand)
    end
    bandWin.ref = { quality = ref.quality, classID = ref.classID, band = ref.band }
    bandWin.stack.offset = 0
    bandWin.f:Show()
    if bandWin.f.Raise then bandWin.f:Raise() end
    Odds.RefreshBand()
end

for _, e in ipairs({ "SALVAGER_LEDGER", "SALVAGER_PRICES_DONE", "SALVAGER_SETTINGS" }) do
    ns.On(e, function() Odds.RefreshBand() end)
end
