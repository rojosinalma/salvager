-- Salvager: the camp planner view, the Reports' Camp tab (SDD 135). Its plan comes from Camp.lua (pure); this file
-- reads what it needs from the game and the addon (bag slots, gold, Salvagers in the bags, the gear scan's deals, the
-- pieces bought and not disenchanted yet) and makes the rows of its two tables: what the camp can take, and per band
-- the pieces and gold, ordered by Avg profit per bag slot.
local _, ns = ...

local View = {}
ns.CampView = View

local GREY, GREEN, RED, ORANGE = "|cff808080", "|cff40ff40", "|cffff4040", "|cffff8000"

View.COLUMNS = {
    -- A statement (UI.md Statements): labels at the left, the values flush right.
    summary = { { "What", 260 }, { "Now", 90, "RIGHT", help = { "Now", "Counted now: your bags, your gold, "
            .. "the last gear scan." } }, statement = true },
    bands = { { "Band", 170, help = { "Band", "Quality, gear type and item level band: gear that disenchants into the "
            .. "same materials." } },
        { "On offer", 60, "RIGHT", help = { "On offer", "Pieces of this band the last gear scan found under your buy "
            .. "limits (the main window's Gear list), not counting what is being bought." } },
        { "Avg profit per bag slot", 90, "RIGHT", help = { "Avg profit per bag slot", "The average profit of one piece "
            .. "on offer, as the Gear list shows it (the average over many disenchants: one disenchant gives one of its "
            .. "outcomes). A piece of gear takes one bag slot: it does not stack.", "The bands are in this order, the "
            .. "best first.", "Next camp: the average over every piece on offer, of all bands (each band counts by its "
            .. "pieces on offer), whatever the camp takes." } },
        { "Pieces to buy", 70, "RIGHT", help = { "Pieces to buy", "How many of them the camp can take: the best Avg "
            .. "profit first, of all bands, while there are bag slots, gold, time in the camp and listings." } },
        { "Gold to pay", 84, "RIGHT", help = { "Gold to pay", "The buyouts of those pieces." } },
        { "Avg profit", 84, "RIGHT", help = { "Avg profit", "The average profit of those pieces, added up: a sum of "
            .. "averages is an average too. What the camp really makes depends on each disenchant's outcome." } } },
}

local LIMITS = {
    salvagers = { "Arcane Salvagers", "No Arcane Salvager in your bags: no camp until you make or buy one (the Arcane "
        .. "Salvager tab). The plan shows what one would take." },
    slots = { "Bag slots", "Every free bag slot is taken (after the purchases still in the mail). Free slots, or sell or "
        .. "bank what is in them, to take more." },
    time = { "Time in the camp", "The camp lasts %d minutes: at your pace it disenchants no more than this. More pieces "
        .. "wait for the next camp." },
    gold = { "Gold", "Not enough gold for more of the pieces on offer: %d more would fit the bags and the time." },
    listings = { "Listings on offer", "Every piece on offer under your buy limits is in the plan: a new gear scan may find "
        .. "more." },
}
View.LIMITS = LIMITS

local function money(c) return ns.MoneyColumn(math.floor((c or 0) + 0.5)) end
local function signed(c)
    c = math.floor((c or 0) + 0.5)
    if c == 0 then return ns.MoneyColumn(0) end
    return (c > 0 and (GREEN .. "+") or RED) .. ns.MoneyColumn(c) .. "|r"
end
local function note(text) return { cells = { GREY .. text .. "|r" }, span = true } end
local function line(label, value, tip, extra)
    local r = { cells = { label, value }, tip = tip, indent = 14 }
    for k, v in pairs(extra or {}) do r[k] = v end
    return r
end

--- The band's name in full: "Uncommon Armor 26-30".
function View.BandName(quality, classID, band)
    return ns.QualityText(quality) .. " " .. (ns.CLASS_LABEL[classID] or "?") .. " " .. ns.BandRange(quality, band)
end

--- The plan's input, read now: the deals on offer (each with its band), bag slots, the pieces bought, gold,
--- Salvagers in the bags, the pace.
function View.Input()
    local offers = {}
    for _, d in ipairs(ns.Scanner.deals or {}) do
        if not ns.Scanner.InHand(d) and d.buyout and d.profit then
            local o = ns.Model.Outcomes(d.quality, d.classID, d.ilvl)
            if o then
                offers[#offers + 1] = { quality = d.quality, classID = d.classID, band = o.band, buyout = d.buyout,
                    profit = d.profit }
            end
        end
    end
    local free = ns.Items.BagSpace()
    local pieces, batch = ns.DisenchantPanel.Pieces()
    local pace, gaps = ns.Camp.Pace(ns.db.ledger.disenchants)
    return { offers = offers, free = free or 0, mail = #batch.mail, held = #pieces, gold = GetMoney() or 0,
        salvagers = ns.HeldCount(ns.Data.SALVAGER_ITEM) or 0, pace = pace, gaps = gaps, minutes = ns.Camp.MINUTES }
end

--- The plan now (Camp.Plan on View.Input), with its input.
function View.Plan()
    local x = View.Input()
    return ns.Camp.Plan(x), x
end

--- The statement over the bands: what the camp has and what limits it.
function View.SummaryRows(plan, x)
    if not plan then plan, x = View.Plan() end
    local rows = {}
    rows[1] = { cells = { "The next Arcane Salvager camp", "" }, bold = true, tip = { "The next Arcane Salvager camp",
        string.format("It lasts %d minutes, then about %d minutes of cooldown, so the gear for it is bought before and "
            .. "waits in your bags.", ns.Camp.MINUTES, ns.Camp.COOLDOWN_MINUTES),
        "The plan takes the pieces on offer the best Avg profit first while there are bag slots, gold, time in the "
            .. "camp and listings." } }
    rows[2] = { cells = { GREY .. string.format("%d minutes, then about an hour of cooldown", ns.Camp.MINUTES) .. "|r",
        "" } }
    -- (None: the warning's orange, as on "What limits the camp" below: one color for one thing, UI.md Controls 12.)
    local salv = x.salvagers > 0 and tostring(x.salvagers) or (ORANGE .. "0|r")
    rows[#rows + 1] = line("Arcane Salvagers in your bags", salv, { "Arcane Salvagers in your bags", "One makes a "
        .. "camp. The bank does not count: take one with you." })
    rows[#rows + 1] = line("Free bag slots", tostring(x.free), { "Free bag slots", "Of your backpack and bags; "
        .. "profession bags are left out: they do not hold gear." })
    if x.mail > 0 then
        rows[#rows + 1] = line("Pieces bought, still in the mail", tostring(x.mail), { "Pieces still in the mail",
            "Gear you bought whose \"Auction won\" mail you have not taken yet: each takes a free slot when you do." })
    end
    if x.held > 0 then
        rows[#rows + 1] = line("Pieces bought, in your bags", tostring(x.held), { "Pieces in your bags", "Gear you "
            .. "bought and have not disenchanted yet: the camp disenchants it too." })
    end
    local paceText = x.gaps > 0 and string.format("your median over %d disenchants with the Salvager", x.gaps)
        or "the first camp's, measured: you have too few disenchants with the Salvager yet"
    rows[#rows + 1] = line("Pieces a camp can disenchant", tostring(plan.capacity), { "Pieces a camp can disenchant",
        string.format("%d minutes at %.1f seconds a disenchant (%s).", ns.Camp.MINUTES, x.pace, paceText) })
    rows[#rows + 1] = line("Gold at hand", money(x.gold), { "Gold at hand", "The gold this character carries." })
    rows[#rows + 1] = line("Valued with the Salvager's bonus", ns.SalvagerForBuy() and "Yes" or "No", {
        "Valued with the Salvager's bonus", "Whether the Avg profit of the gear on offer counts the Arcane Salvager's "
            .. "bonus: the main window's Arcane Salvager box. Check it for a camp." })
    local lim = LIMITS[plan.limit]
    local why = lim[2]:format(plan.limit == "gold" and plan.short or ns.Camp.MINUTES)
    rows[#rows + 1] = { cells = { "What limits the camp", (plan.limit == "listings" and "" or ORANGE)
        .. lim[1] .. (plan.limit == "listings" and "" or "|r") }, bold = true, rule = "total",
        tip = { "What limits the camp", why } }
    return rows
end

--- The bands on offer, the best Avg profit per bag slot first, and the camp's totals last.
function View.BandRows(plan)
    plan = plan or View.Plan()
    if #plan.bands == 0 then
        return { note("No gear on offer under your buy limits. Run a gear scan in the main window (Play): the deals it "
            .. "finds fill this plan, the best Avg profit per bag slot first.") }
    end
    local rows = {}
    for _, b in ipairs(plan.bands) do
        rows[#rows + 1] = { cells = { View.BandName(b.quality, b.classID, b.band), tostring(b.offered), signed(b.avg),
            tostring(b.take), money(b.gold), signed(b.profit) },
            tip = { View.BandName(b.quality, b.classID, b.band), string.format("%d on offer for %s in all; the camp "
                .. "takes %d of them, the best first.", b.offered, ns.Money(b.offeredGold), b.take) } }
    end
    local t = plan.total
    rows[#rows + 1] = { bold = true, rule = "total", cells = { "Next camp", tostring(t.offered), signed(t.avg),
        tostring(t.take), money(t.gold), signed(t.profit) },
        tip = { "Next camp", string.format("Avg profit per bag slot: the average over all %d pieces on offer, of "
            .. "every band (%s in all), not only the ones the camp takes.", t.offered, ns.Money(math.floor(
                t.offeredProfit + 0.5))),
            string.format("Pieces to buy, Gold to pay and Avg profit: the %d pieces the camp takes (Avg profit: a sum "
                .. "of averages, an average too).", t.take),
            string.format("With the %d pieces bought already, the camp disenchants %d.", plan.pieces - t.take,
                plan.pieces) } }
    return rows
end
