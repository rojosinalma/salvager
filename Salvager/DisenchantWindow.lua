-- Salvager: the Disenchant panel ("Salvager Disenchant", SDD 112). The Current batch in a small window: the gear you
-- bought and picked up that is in your bags, the next piece first, and the disenchants of the batch, the newest first.
-- Its Disenchant button (a secure action button: the game casts only from a click or a key) casts Disenchant on the
-- next piece; each click or key press is one cast. It opens by itself when a batch arrives (SDD 130).
-- Only purchased gear is ever aimed at: the player's own gear is never in the list.
local _, ns = ...

local Data, W = ns.Data, ns.Widgets

local Panel = {}
ns.DisenchantPanel = Panel

local GREY, GOLD = "|cff808080", "|cffffd100"
local BUTTON = "SalvagerDisenchantButton"
local W0, H0, MIN_W, MIN_H = 640, 470, 520, 320   -- the size it opens with (Widgets.FitTables sets the width)
local TOP, TITLE_H, FOOT = 28, 20, 44              -- under the title bar; a table's title; over the footer
local BUTTON_W, CLOSE_W = 120, 64
local CHECK_LABEL = "Arcane Salvager Buff Protection"
-- The button's only tooltip (the user, 2026-11-29): Disenchant is off because the check found no boost.
local BOOST_REASON = "The Arcane Salvager's boost (Boosted Disenchanting) is not active. Untick \"" .. CHECK_LABEL
    .. "\" to disenchant without it."

-- The key binding (Bindings.xml): Key Bindings, AddOns, Salvager.
_G.BINDING_HEADER_SALVAGER = "Salvager"
_G["BINDING_NAME_CLICK " .. BUTTON .. ":LeftButton"] = "Disenchant next piece"

local f, button, bags, results, bagsTitle, resultsTitle, lootNote, nextLabel, leftLabel, boostCheck
local state = { casting = false, loot = false, wasOpen = false, pendingOpen = false, bagsKnown = false,
    fightHide = false }
Panel.state = state

local function combat() return InCombatLockdown and InCombatLockdown() or false end

------------------------------------------------------------------ the pieces

--- Is this gear one the game disenchants? (Armor or weapons, Uncommon to Epic, not in the "no disenchant" list.)
local function disenchantable(itemID, link)
    if ns.NoDisenchant(itemID) then return false end
    local classID = ns.ClassOf(link or itemID)
    if classID and classID ~= Data.CLASS_ARMOR and classID ~= Data.CLASS_WEAPON then return false end
    local q = ns.QualityOf(link or itemID)
    return q == nil or (q >= 2 and q <= 4)
end

--- Does the Options' Disenchant panel filter let this gear in? (Quality, gear type, item level; what is not known
--- passes.) SDD 112b.
function Panel.Passes(itemID, link, p)
    local x = ns.db.settings.disenchantFilter
    if not x then return true end
    local j = p and p.j or {}
    local q = ns.QualityOf(link or itemID) or j.q
    if q and x.qualities and not x.qualities[q] then return false end
    local cls = ns.ClassOf(link or itemID) or j.cls
    if cls and x.classes and not x.classes[cls] then return false end
    local ilvl = ns.ItemLevelOf(link or itemID) or j.ilvl
    if ilvl then
        if (x.minIlvl or 0) > 0 and ilvl < x.minIlvl then return false end
        if (x.maxIlvl or 0) > 0 and ilvl > x.maxIlvl then return false end
    end
    return true
end

--- The pieces of the Current batch in the bags (not the bank, not worn), in bag order: the next one first. Each is
--- paired with a purchase of the batch of the same gear, the oldest first (the one a disenchant books, Ledger.TakePurchase).
--- @return table { { bag, slot, itemID, link, p = the batch's purchase entry }, ... }, table batch (Ledger.Batch)
function Panel.Pieces()
    local batch = ns.LedgerWindow.Batch()
    local byItem = {}
    for i = #batch.waiting, 1, -1 do   -- (waiting is newest first)
        local p = batch.waiting[i]
        byItem[p.itemID] = byItem[p.itemID] or {}
        table.insert(byItem[p.itemID], p)
    end
    local out = {}
    if not next(byItem) then return out, batch end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local id = C_Container.GetContainerItemID(bag, slot)
            local list = id and byItem[id]
            if list and #list > 0 then
                local link = C_Container.GetContainerItemLink(bag, slot)
                if disenchantable(id, link) and Panel.Passes(id, link, list[1]) then
                    local p = table.remove(list, 1)
                    out[#out + 1] = { bag = bag, slot = slot, itemID = id, link = link or p.link, p = p }
                end
            end
        end
    end
    return out, batch
end

--- A piece's name.
function Panel.NameOf(piece)
    local link = piece.link or (piece.p and piece.p.link)
    return (link and link:match("%[(.-)%]")) or ns.GetItemInfo(piece.itemID) or ("item " .. tostring(piece.itemID))
end

--- Why the Disenchant button is off now, or nil when it casts on the next piece; and the same in a few words, for
--- the footer (the full reason is in the button's tooltip; the long one was cut at the count, 0.3.151).
function Panel.Reason(pieces)
    if combat() then return "In combat: Disenchant waits until the fight ends.", "In combat" end
    if state.casting then return "Disenchanting...", "Disenchanting..." end
    if state.loot then return "The loot window is open: take the loot first.", "Take the loot first" end
    if #pieces == 0 then return "Nothing left to disenchant: no gear of your purchases is in your bags.",
        "Nothing left to disenchant" end
    if Panel.BoostMissing() then return BOOST_REASON, "No Salvager boost" end
    return nil
end

--- "Arcane Salvager Buff Protection" is on and the Arcane Salvager's boost (Boosted Disenchanting, Data.SALVAGER_AURA) is not
--- on the player: Disenchant does not cast (SDD 144). Notes the boost's state for UNIT_AURA.
function Panel.BoostMissing()
    if not ns.db.settings.disenchantSalvagerCheck then
        state.boost = nil
        return false
    end
    state.boost = ns.Disenchant.SalvagerActive() and true or false
    return not state.boost
end

------------------------------------------------------------------ the secure button

--- Points the button at the next piece (type "spell", spell 13262, target-bag and target-slot: the game casts the
--- spell, then uses the bag slot as its target, SecureTemplates.lua), or at nothing. Only out of combat: the client
--- refuses attribute changes in combat.
function Panel.Aim(piece)
    if not button or combat() then return false end
    if piece then
        button:SetAttribute("type", "spell")
        button:SetAttribute("spell", Data.DISENCHANT_SPELL)
        button:SetAttribute("target-bag", piece.bag)
        button:SetAttribute("target-slot", piece.slot)
    else
        button:SetAttribute("type", nil)
        button:SetAttribute("spell", nil)
        button:SetAttribute("target-bag", nil)
        button:SetAttribute("target-slot", nil)
    end
    button.piece = piece
    return true
end

local function buttonText(piece)
    local icon = piece and W.IconOf(piece.itemID)
    return (icon and ("|T" .. icon .. ":16:16|t ") or "") .. "Disenchant"
end

--- The button's state after a bag change, a cast, the loot window or the end of a fight. `pieces`: Panel.Pieces()
--- when the caller has it (else read now). @return table|nil the pieces
function Panel.Update(pieces)
    if not button then return end
    pieces = pieces or Panel.Pieces()
    local reason, short = Panel.Reason(pieces)
    button.reason = reason
    -- (Only the missing boost shows on hover; every other reason is in the footer only, the user 2026-11-29.)
    button.quiet = reason ~= nil and reason ~= BOOST_REASON or nil
    if not combat() then
        Panel.Aim(not reason and pieces[1] or nil)
        button:SetEnabled(reason == nil)
        button:SetText(buttonText(pieces[1]))
    end
    if nextLabel then
        local p = pieces[1]
        nextLabel:SetText(reason and (GREY .. short .. "|r")
            or ("Next: " .. (p.link or ns.GetItemInfo(p.itemID) or ("item " .. p.itemID))))
        -- (None left: the reason at its left says so already, UI.md Words 2: once.)
        leftLabel:SetText(#pieces > 0 and (#pieces .. " left") or "")
        -- (Hidden while empty, the reason ending at the button: the footer's need does not count its gap then.)
        leftLabel:SetShown(#pieces > 0)
        local to = #pieces > 0 and leftLabel or button
        if state.nextTo ~= to then
            state.nextTo = to
            nextLabel:ClearAllPoints()
            nextLabel:SetPoint("LEFT", boostCheck.label, "RIGHT", 8, 0)
            nextLabel:SetPoint("RIGHT", to, "LEFT", to == button and -12 or -8, 0)
        end
        -- (As wide as its text: the name left of it ends there, and the footer's need is measured from the texts.)
        leftLabel:SetWidth(math.ceil(tonumber((leftLabel:GetStringWidth())) or 40) + 2)
        if Panel.sizeReset then Panel.UpdateTitleButtons() end
    end
    return pieces
end

local function buildButton(parent)
    button = CreateFrame("Button", BUTTON, parent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    button.uiKind = "button"
    button:SetSize(BUTTON_W, 22)
    button:SetText("Disenchant")
    -- A click on the mouse and a key press both cast, whichever way the game's "cast on key down" is set.
    button:RegisterForClicks("AnyUp", "AnyDown")
    -- It acts on the up click, whatever "cast on key down" is (SDD 174): the macro's /click sends only an up click,
    -- and with the game's setting on, the secure click acted on a down click only, so the macro did nothing.
    button:SetAttribute("useOnKeyDown", false)
    -- Before the secure click: the slot must still hold the piece it aims at (bags can change between two updates).
    -- Out of combat the aim can still change here; in combat the click does nothing (no aim), and says why.
    button:SetScript("PreClick", function(self)
        local piece = rawget(self, "piece")
        if combat() then
            ns.Print("in combat: Disenchant waits until the fight ends")
            return
        end
        -- (The boost may have ended since the last update: the check reads it again here, SDD 144.)
        if piece and (Panel.BoostMissing() or C_Container.GetContainerItemID(piece.bag, piece.slot) ~= piece.itemID) then
            local pieces = Panel.Pieces()
            Panel.Aim(not Panel.Reason(pieces) and pieces[1] or nil)
            if not rawget(self, "piece") then Panel.Update(pieces) end
        end
        local aim = rawget(self, "piece")
        if aim then
            ns.Log("INFO", "disenchant", "Disenchanting " .. ns.LogItem(aim.itemID, aim.link) .. " from the panel.",
                { item = aim.itemID, bag = aim.bag, slot = aim.slot })
        end
    end)
    -- No tooltip (the user, 2026-11-29: "not needed"), but while "Arcane Salvager Buff Protection" finds no boost: that reason
    -- only (UI.md Actions 3; the other reasons are in the footer).
    button:SetScript("OnEnter", function(self)
        local reason = rawget(self, "reason")
        if not reason or rawget(self, "quiet") then return end
        W.TipOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(reason, 1, 0.3, 0.3, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
    Panel.button = button
    return button
end

------------------------------------------------------------------ the tables

-- The columns: those of the Ledger's Current batch (one name, one help), picked by name.
local function columns(names, titles)
    local LW = ns.LedgerWindow
    local out = {}
    for i, key in ipairs(names) do
        local c = LW.BATCH_COLUMNS[LW.BATCH[key]]
        out[i] = { (titles and titles[key]) or c[1], c[2], key = key, sub = c.sub, stack = c.stack, kind = c.kind,
            formula = c.formula, help = c.help and { (titles and titles[key])
            or c.help[1], c.help[2] } or nil }
    end
    return out, names
end
local BAG_COLS, BAG_KEYS = columns({ "gear", "ilvl", "paid", "ev", "ep" })
-- Expected profit on one line here (the user, 2026-12-01: "make the column for expected profit be just one line with
-- all three ranges"; SDD 173): pessimistic / average / optimistic, where the other tables set them on three lines.
local RANGE_SEP = GREY .. " / |r"
BAG_COLS[5].stack, BAG_COLS[5].sub = nil, "low / avg / high"
local function oneLine(range) return (range:gsub("\n", RANGE_SEP)) end
Panel.RANGE_SEP = RANGE_SEP
local RESULT_COLS, RESULT_KEYS = columns({ "gear", "ilvl", "paid", "got", "dv", "profit", "dvev" })
Panel.BAG_COLS, Panel.RESULT_COLS = BAG_COLS, RESULT_COLS

local function pick(cells, keys)
    local LW, out = ns.LedgerWindow, {}
    for i, key in ipairs(keys) do out[i] = cells[LW.BATCH[key]] end
    return out
end
local function note(text, n)
    local cells = { GREY .. text .. "|r" }
    for i = 2, n do cells[i] = "" end
    return { cells = cells, span = true }
end


------------------------------------------------------------------ the kept widths (SDD 172)
-- The panel does not change its width after a disenchant (the user, 2026-12-01: "should also not resize after every
-- disenchant, calculate column width to make it so"). Each column is as wide as the widest value it holds or can
-- still hold in this batch, calculated from every piece in the bags and every result:
-- a piece that leaves the bags keeps its width, and Results has room for its disenchant before it happens (its name
-- and price, its widest material, its value and profit about as wide as the expected ones, the totals of the whole
-- batch). The footer keeps room for the longest "Next: ..." of the batch. Widths only grow while the panel is open;
-- each opening and the reset button start again.
local keep = { bags = {}, results = {}, next = 0, footer = 0, window = 0 }
Panel.keep = keep
local ICON_W = 22   -- Widgets.List: a row's icon, before its text
local NEXT_FONT = "GameFontHighlightSmall"
local SHORT_REASONS = { "In combat", "Disenchanting...", "Take the loot first", "Nothing left to disenchant",
    "No Salvager boost" }

function Panel.ResetWidths()
    keep.bags, keep.results, keep.next, keep.footer, keep.window = {}, {}, 0, 0, 0
end

--- `text` with every digit it shows made the font's widest digit (not those of its color and texture codes): a
--- value of other digits, the next piece's price or a growing total, is never wider.
local widest = {}   -- per font, its widest digit
local function widestDigits(text, font)
    local digit = widest[font]
    if not digit then
        local most = -1
        for d = 0, 9 do
            local w = W.TextWidth(tostring(d), font)
            if not w then return text end
            if w > most then digit, most = tostring(d), w end
        end
        widest[font] = digit
    end
    local out, at = {}, 1
    while at <= #text do
        local a, b = text:find("|T.-|t", at)
        local c, d = text:find("|c%x%x%x%x%x%x%x%x", at)
        if c and (not a or c < a) then a, b = c, d end
        if not a then break end
        out[#out + 1] = (text:sub(at, a - 1):gsub("%d", digit))
        out[#out + 1] = text:sub(a, b)
        at = b + 1
    end
    out[#out + 1] = (text:sub(at):gsub("%d", digit))
    return table.concat(out)
end

local function widen(set, key, text, font, lead, digits)
    font = font or W.CELL_FONT
    text = W.CellText(text)
    if digits then text = widestDigits(text, font) end
    local w = W.TextWidth(text, font)
    if not w then return end
    w = w + (lead or 0)
    if w > (set[key] or 0) then set[key] = w end
end
-- (The first cell is a name, measured as it is; the values with the widest digits.)
local function widenCells(set, keys, cells, font, lead)
    for i, key in ipairs(keys) do widen(set, key, cells[i], font, i == 1 and lead or 0, i > 1) end
end

--- The widest "Nx material" a disenchant of this piece can give (with the Salvager's extra unit while its boost is on).
local function widenGot(piece, salvager)
    local p = piece.p or {}
    local j = p.j or {}
    local link = piece.link or p.link
    local q, cls = ns.QualityOf(link or piece.itemID) or j.q, ns.ClassOf(link or piece.itemID) or j.cls
    local ilvl = j.ilvl or (link and ns.ItemLevelOf(link)) or ns.db.ilvl[piece.itemID]
    local o = q and cls and ilvl and ns.Model.Outcomes(q, cls, ilvl)
    for _, r in ipairs(o and o.results or {}) do
        widen(keep.results, "got", ((r.max or 1) + ((salvager and r.bonus) and 1 or 0)) .. "x " .. ns.MaterialName(r.id))
    end
end

local function applyKept()
    for i, col in ipairs(BAG_COLS) do col.sample = keep.bags[BAG_KEYS[i]] end
    for i, col in ipairs(RESULT_COLS) do col.sample = keep.results[RESULT_KEYS[i]] end
end
local function bagText(piece)
    if not (piece.bag and piece.slot) then return "in your bags" end
    return (piece.bag == 0 and "Backpack" or ("Bag " .. piece.bag)) .. ", slot " .. piece.slot
end
Panel.BagText = bagText

--- The rows of the two tables: In your bags, one row per piece in bag order, never grouped (the user, 2026-12-01:
--- "Dont group items in the disenchant window"; SDD 173): the item itself (its icon and link; where it is in the bags
--- on its hover), the next piece's row with the band; and Results (the disenchants of the batch, the newest first,
--- their totals the first row, pinned under the titles: the user, 2026-11-29). Built with the Ledger's batch row
--- builders, so both always agree.
function Panel.Rows(pieces, batch)
    local LW = ns.LedgerWindow
    if not pieces then pieces, batch = Panel.Pieces() end
    local top = {}
    -- The kept widths (SDD 172). In your bags: every piece, its text after its icon. Results: what each piece's
    -- disenchant will show, as far as it is known now.
    local salvager = ns.Disenchant.SalvagerActive() and true or false
    local all = { n = #batch.done, paid = 0, ev = 0 }
    for i, piece in ipairs(pieces) do
        local name = Panel.NameOf(piece)
        local row = LW.BatchWaitingRow(piece.p)
        row.indent, row.link, row.itemID = nil, piece.link, piece.itemID
        row.cells = pick(row.cells, BAG_KEYS)
        if piece.link then row.cells[1] = piece.link end
        row.cells[5] = oneLine(row.cells[5])
        row.hover = "In your bags: " .. bagText(piece)
        row.sort = { name:lower() }
        if i == 1 then row.picked = true end   -- (the next piece: the highlight band, not a heading)
        widen(keep, "next", "Next: " .. (piece.link or name), NEXT_FONT)
        widenCells(keep.bags, BAG_KEYS, row.cells, nil, ICON_W)
        widen(keep.results, "gear", row.cells[1] .. (salvager and "  [Salvager]" or ""), nil, ICON_W)
        widen(keep.results, "ilvl", row.cells[2], nil, 0, true)
        widen(keep.results, "paid", row.cells[3], nil, 0, true)
        widen(keep.results, "dv", row.cells[4], nil, 0, true)
        -- (A result's profit is one amount: as wide as the widest of the three expected ones.)
        widen(keep.results, "profit", (row.cells[5]:gsub(RANGE_SEP:gsub("%p", "%%%0"), "\n")), nil, 0, true)
        widenGot(piece, salvager)
        all.n, all.paid, all.ev = all.n + 1, all.paid + row.paid, all.ev + row.ev
        top[#top + 1] = row
    end
    if #top == 0 then
        top[1] = note("No gear you bought is in your bags. Take its \"Auction won\" mail: it shows here.", #BAG_COLS)
    end
    local bottom = { false }   -- (the totals first: set below)
    -- (EDV, EP and EDV/EMV % of the pieces with a value saved when bought: `valued`, SDD NEXT.)
    local d = { n = 0, paid = 0, ev = 0, got = 0, valued = 0, evPaid = 0, evGot = 0 }
    for _, x in ipairs(batch.done) do
        local row = LW.BatchDoneRow(x)
        d.n, d.paid, d.ev, d.got = d.n + 1, d.paid + row.paid, d.ev + row.ev, d.got + row.got
        d.valued, d.evPaid, d.evGot = d.valued + row.valued, d.evPaid + row.evPaid, d.evGot + row.evGot
        row.indent = nil
        row.cells = pick(row.cells, RESULT_KEYS)
        widenCells(keep.results, RESULT_KEYS, row.cells, nil, ICON_W)
        all.paid, all.ev = all.paid + row.paid, all.ev + row.got
        bottom[#bottom + 1] = row
    end
    if all.n > 0 then
        -- (The totals when the whole batch is done: the pieces left counted at their expected value.)
        widen(keep.results, "dvev", "+000%", W.BOLD_FONT, 0, true)
        local cells = pick(LW.BatchTotals("Total: " .. all.n .. " pieces", { paid = 0, ev = 0 },
            { n = all.n, paid = all.paid, ev = all.ev, got = all.ev }), RESULT_KEYS)
        cells[3] = ns.Money(all.paid, "column")
        widenCells(keep.results, RESULT_KEYS, cells, W.BOLD_FONT, 0)
    end
    if #bottom == 1 then
        bottom[1] = note("No disenchant in this batch yet: each one shows here, the last one first.", #RESULT_COLS)
    else
        -- The totals: the first row, pinned under the titles, a line under it (the user, 2026-11-29: "keep the
        -- bottom line totals of the results as the first line fixed"; UI.md Tables 13's exception).
        local cells = pick(LW.BatchTotals("Total: " .. d.n .. (d.n == 1 and " piece" or " pieces"),
            { paid = 0, ev = 0 }, d), RESULT_KEYS)
        cells[3] = ns.Money(d.paid, "column")
        widenCells(keep.results, RESULT_KEYS, cells, W.BOLD_FONT, 0)
        bottom[1] = { bold = true, rule = "under", pinned = true, cells = cells, tip = { "Total", "The disenchants "
            .. "of the pending purchases (their materials not all posted yet): PP, EMV and EMP added up over all of them, "
            .. "and EDV/EMV % of the sums. The "
                .. "Ledger's Purchases, Pending has the rest.", LW.SavedNote(d.valued, d.n) } }
    end
    return top, bottom, pieces
end

local function autoLootOff()
    if not GetCVarBool then return false end
    local ok, on = pcall(GetCVarBool, "autoLootDefault")
    return ok and on == false
end

local shown = { top = {}, bottom = {}, pieces = {} }   -- the rows on show (Panel.Refresh), for Panel.Layout

--- Builds the rows again (the bags, the batch) and lays the panel out. After a bag change, a cast, a booked purchase.
function Panel.Refresh()
    -- (The bags and the batch read once, for the button and the rows.)
    local pieces, batch = Panel.Pieces()
    Panel.Update(pieces)
    if not f or not f:IsShown() then return end
    local top, bottom
    top, bottom, pieces = Panel.Rows(pieces, batch)
    shown.top, shown.bottom, shown.pieces = top, bottom, pieces
    applyKept()
    for _, x in ipairs({ { bags, BAG_COLS, top, "disenchant.bags" }, { results, RESULT_COLS, bottom, "disenchant.results" } }) do
        x[1]:SetColumns(x[2], x[4])
        x[1]:SetSource(#x[3], function(i) return x[3][i] end)
    end
    Panel.Layout()
end

--- Places the tables in the panel's size, from the rows on show: on every size change and while the bar is dragged.
--- No rows are built here (0.3.151: each step of a drag read the bags and the whole batch again, and the corner and
--- the bar lagged the pointer).
function Panel.Layout()
    if not f or not f:IsShown() then return end
    local top, pieces = shown.top, shown.pieces
    Panel.layouts = (Panel.layouts or 0) + 1   -- (the specs count them)
    -- From the top: the Auto Loot note (only while it is off), the bags table with its title, the results table.
    local y = TOP
    local off = autoLootOff()
    lootNote:SetShown(off)
    if off then
        lootNote:SetWidth(math.max(100, (tonumber((f:GetWidth())) or W0) - 14 - 40))
                local h = math.ceil(tonumber((lootNote:GetStringHeight())) or 12) + 1
        lootNote:SetHeight(h)   -- (as tall as its lines: never cut)
        y = y + h + 5
    end
    local room = math.max(0, (tonumber((f:GetHeight())) or H0) - y - FOOT - 2 * TITLE_H - 8)
    Panel.room = room
    -- The top table as tall as its rows, up to 45% of the room; the bar between the tables moves it (SDD 113).
    -- (Its rows as tall as their lines: a range on three lines, ns.StackText. At least its titles and two rows.)
    local head = tonumber(rawget(bags, "headHeight")) or 22
    local rowsH, least = 0, head
    for i, row in ipairs(top) do
        local h = W.RowHeightOf(row, 22)
        rowsH = rowsH + h
        if i <= 2 then least = least + h end
    end
    if #top < 2 then least = least + (2 - #top) * 22 end
    least = math.max(W.TABLE_MIN, least)
    local hTop = f.saved.split and W.SplitHeight(room, f.saved.split, least)
        or math.max(least, math.min(W.SplitHeight(room, 0.45, least), rowsH + head + 6))
    bagsTitle:SetText(GOLD .. "In your bags|r" .. GREY .. "  " .. #pieces .. (#pieces == 1 and " piece" or " pieces")
        .. ", the next one first|r")
    -- (Anchored again only where the Auto Loot note came or went: the anchors follow the size by themselves.)
    if Panel.anchoredY ~= y then
        Panel.anchoredY = y
        bagsTitle:ClearAllPoints()
        bagsTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -y)
        bagsTitle:SetPoint("RIGHT", f, "RIGHT", -40, 0)   -- (cut before the "?", which is level with the title)
        bags:ClearAllPoints()
        bags:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(y + TITLE_H))
        bags:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -(y + TITLE_H))
        resultsTitle:ClearAllPoints()
        resultsTitle:SetPoint("TOPLEFT", bags, "BOTTOMLEFT", 2, -6)
        results:ClearAllPoints()
        results:SetPoint("TOPLEFT", bags, "BOTTOMLEFT", 0, -6 - TITLE_H)
        results:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, FOOT)
    end
        bags:SetHeight(hTop)
    bags:Refresh()
    results:Refresh()
    -- (A new width wraps the Auto Loot note again: laid out once more in it, 0.4.0.)
    local changed = W.FitTables(f, { bags, results }, "disenchant", keep.window)
    keep.window = math.max(keep.window, tonumber(rawget(f, "contentNeed")) or 0)
    -- (The widest the content was since the panel opened is its width: it never gets narrower by itself.)
    Panel.UpdateTitleButtons()
    if changed and not Panel.relaying then
        Panel.relaying = true
        Panel.Layout()
        Panel.relaying = false
        return
    end
    -- The self-check once it is laid out in its final width (f.checkLater).
    W.CheckLayout(f, { bags, results }, "disenchant")
end

------------------------------------------------------------------ the window

local function build()
    f = W.Window("SalvagerDisenchantFrame", "Salvager Disenchant", "disenchant", W0, H0, MIN_W, MIN_H)
        f.layoutName = "disenchant"
    -- Freely sized (SDD 172): a width the player set with the corner stays, over a /reload too, until Reset size.
    f.fitFree = true
    if tonumber(f.saved.userW) then f.userW = f.saved.userW end
    -- The title bar, left of the close button: Reset size, then Options (the user, 2026-12-01).
    local reset = W.IconButton(f, 20, function() Panel.ResetSize() end)
    reset:SetIcon("Interface\\Buttons\\UI-RefreshButton", 14, 14)
    reset.uiKind = "titlebutton"
    if type(f.CloseButton) == "table" then
        reset:SetPoint("RIGHT", f.CloseButton, "LEFT", -2, 0)
    else
        reset:SetPoint("TOPRIGHT", f, "TOPRIGHT", -28, -2)
    end
    W.Tooltip(reset, "Reset size", "Gives the panel its default size again: as wide as all its columns need, and its "
        .. "first height. A size you set with the corner stays until you click this.")
    W.ReasonTip(reset)
    local options = W.IconButton(f, 20, function() ns.Options.Open("disenchant") end)
    options:SetIcon("Interface\\Buttons\\UI-OptionsButton", 14, 14)
    options:SetPoint("RIGHT", reset, "LEFT", -2, 0)
    options.uiKind = "titlebutton"
    W.Tooltip(options, "Disenchant options", "Opens the addon's options on their Disenchant tab.")
    if rawget(f, "titleNeed") then f.titleNeed = f.titleNeed + 2 * 2 * 22 end   -- (the title stays clear of both)
    Panel.sizeReset, Panel.optionsButton = reset, options
    f.checkLater = true   -- (Panel.Layout runs the self-check after its last layout)
    lootNote = W.Label(f, GREY .. "Auto Loot is off: after each disenchant, the loot window needs a click (Options, "
        .. "Controls, Auto Loot).|r", "GameFontHighlightSmall")
    lootNote:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -TOP)   -- (its width and height: Panel.Layout, as it wraps)
    lootNote:SetJustifyH("LEFT")
    -- (It wraps and pushes the tables down: never cut, UI.md Layout 6, 0.4.0.)
    lootNote:SetWordWrap(true)
    local help = W.HelpButton(f, "Disenchant", function()
        return { "Disenchant",
            "In your bags: the gear you bought with Salvager and picked up, in your bags (not the bank, not what you "
                .. "wear). Your own gear never shows here.",
            "Disenchant (bottom right): each click is one cast on the first piece; then it aims at the next one.",
            "A key: Key Bindings, AddOns, Salvager, Disenchant next piece. A mouse wheel notch works too. Each press is "
                .. "one cast.",
            "Results: what each disenchant of this batch gave, the last one at the top, against what you paid.",
            "It opens by itself when new gear of your purchases lands in your bags (not in a fight). Closed, it stays "
                .. "closed until more arrives.",
            "In a fight the panel closes (the game locks the button) and comes back after it." }
    end)
    help:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -(TOP - 2))
    bagsTitle = W.Label(f, "", "GameFontNormal")
    bagsTitle:SetJustifyH("LEFT")
    bagsTitle:SetWordWrap(false)   -- (content: the window is as wide as it needs, extraNeed)
    bags = W.List(f, { rowHeight = 22 })
    resultsTitle = W.Label(f, GOLD .. "Results|r" .. GREY .. "  the disenchants of this batch, the last one at the top|r",
        "GameFontNormal")
    results = W.List(f, { rowHeight = 22 })
    -- (A title band of another height, its titles wrapped (SDD 159): the tables laid out again.)
    bags.onHeadChanged = function() Panel.Refresh() end
    results.onHeadChanged = bags.onHeadChanged
    -- (A column hidden or shown with the chooser: the panel takes the width of the columns on show.)
    for _, l in ipairs({ bags, results }) do
        l.onColumnsChanged = function()
            keep.window = 0
            Panel.Refresh()
        end
    end
    Panel.splitBar = W.SplitBar(f, bags, function() return Panel.room or 0 end, function(part)
        f.saved.split = part
        Panel.Layout()
    end)
    -- The footer: the next piece and how many are left at the left; Disenchant (the main action), then Close.
    local footer = W.Bar(f, "footer"):PlaceBottom(10, 12, 24)
    local close = W.Button(footer, "Close", CLOSE_W, function() f.UserHide() end, "Closes the panel. It stays closed "
        .. "until this batch is done; the next batch that arrives in your bags opens it again (Options).")
    footer:AddRight(close, CLOSE_W)
    footer:AddRight(buildButton(footer), BUTTON_W)
    leftLabel = W.Label(footer, "", "GameFontHighlightSmall")
    leftLabel:SetJustifyH("RIGHT")
    local leftW = math.ceil(W.TextWidth("999 left") or 50) + 4   -- (as wide as its widest count: nothing moves)
    leftLabel:SetWidth(leftW)
    leftLabel.uiKind = "readout"
    footer:AddRight(leftLabel, leftW, 10)
    -- The footer's left end: "Arcane Salvager Buff Protection" (SDD 144), then the next piece.
    boostCheck = W.Check(footer, CHECK_LABEL, "On: before each disenchant, Salvager checks that the Arcane Salvager's "
        .. "boost (Boosted Disenchanting) is on you; without it, Disenchant is off. Off: Disenchant casts with or without "
        .. "the boost.", function(on)
            ns.db.settings.disenchantSalvagerCheck = on
            ns.Log("INFO", "disenchant", CHECK_LABEL .. (on and " on: Disenchant casts only with the Salvager's boost."
                or " off: Disenchant casts with or without the Salvager's boost."), { check = on })
            Panel.Update()
        end)
    boostCheck:SetChecked(ns.db.settings.disenchantSalvagerCheck and true or false)
    footer:AddCheck(boostCheck)
    nextLabel = W.Label(footer, "", "GameFontHighlightSmall")
    footer:Add(nextLabel, 120)   -- (its right end: at the count, or at Disenchant while there is none, Panel.Update)
    nextLabel:SetJustifyH("LEFT")
    nextLabel:SetWordWrap(false)   -- (never cut: the footer makes room for it, bar:Need)
    Panel.bars = { footer = footer }   -- (the specs read them)
    Panel.boostCheck = boostCheck
    -- The tables' titles are content too (SDD 120): the bags' one ends before the "?" (40 px). The Auto Loot note wraps.
    f.extraNeed = function()
        local function sw(fs) return tonumber((fs:GetStringWidth())) or 0 end
        -- The footer with the longest "Next: ..." of the batch (and each of its reasons), not the one on show now:
        -- the panel's width does not follow each piece (SDD 172).
        if footer:GetLeft() and nextLabel:IsShown() then
            for _, short in ipairs(SHORT_REASONS) do widen(keep, "next", short, NEXT_FONT) end
            local now = tonumber(((nextLabel.GetUnboundedStringWidth or nextLabel.GetStringWidth)(nextLabel))) or 0
            keep.footer = math.max(keep.footer, footer:Need() - now + keep.next + (rawget(footer, "inset") or 0))
        end
        return math.ceil(math.max(14 + sw(resultsTitle) + 14, 14 + sw(bagsTitle) + 40, keep.footer))
    end
    Panel.bags, Panel.results, Panel.lootNote, Panel.nextLabel, Panel.leftLabel = bags, results, lootNote, nextLabel,
        leftLabel
    f.onResize = Panel.Layout
    f:HookScript("OnShow", function()
        Panel.ResetWidths()   -- (each opening calculates its widths again)
        Panel.Refresh()
    end)
    -- Closed by the player (its X, Close, Escape, the mini panel) while a batch is in the bags: it stays closed until
    -- the batch is done (SDD 130). Not the fight's own hide.
    -- Closed with the main window (it opened there, UI.md Layout 5) is not the player closing the panel: the next
    -- batch may still open it by itself (UI.md Layout 11; it was taken as a close, a suspect of the scenario stream).
    f:HookScript("OnShow", function() state.owner = rawget(f, "owner") end)   -- (after Widgets.Window set it)
    f:HookScript("OnHide", function()
        local auto = Panel.Auto()
        local main = _G.SalvagerFrame
        local withMain = state.owner == "main" and main and not main:IsShown()
        if not state.fightHide and not withMain and auto.had then auto.dismissed = true end
    end)
end

--- Is the panel at a size the player set (its width with the corner, or another height than the first)?
function Panel.UserSized()
    if not f then return false end
    return rawget(f, "userW") ~= nil or math.abs((tonumber((f:GetHeight())) or H0) - H0) >= 1
end

--- Reset size (the title bar): the default size again, as wide as all the columns need, H0 high.
function Panel.ResetSize()
    if not f then return end
    f.userW, f.saved.userW, f.saved.w, f.saved.h = nil, nil, nil, nil
    Panel.ResetWidths()
    f:SetHeight(H0)
    Panel.Refresh()
    ns.Log("INFO", "disenchant", "Disenchant panel: back to its default size.")
end

function Panel.UpdateTitleButtons()
    local b = Panel.sizeReset
    if not b then return end
    local on = Panel.UserSized()
    b:SetEnabled(on)
    b.reason = not on and "The panel has its default size." or nil
end

--- Builds the panel (hidden) so its button and key binding work from the start. Out of combat only.
function Panel.Ensure()
    if not f and not combat() then build() end
    return f ~= nil
end

local function show(opener)
    if combat() then
        state.pendingOpen = true
        ns.Print("in combat: the Disenchant panel opens when the fight ends")
        return
    end
    if not Panel.Ensure() then return end
    W.opening = opener
    f.UserShow()
    W.opening = nil
end

function Panel.Show() show(nil) end

function Panel.Toggle()
    if f and f:IsShown() then f.UserHide() else show(nil) end
end

function Panel.Frame() return f end

------------------------------------------------------------------ opens by itself

--- The saved state of the opening by itself (SalvagerDB.disenchantAuto, SDD 130): `had` = pieces of a batch were in
--- the bags at the last check; `dismissed` = the player closed the panel since that batch arrived.
function Panel.Auto()
    local a = ns.db.disenchantAuto
    if type(a) ~= "table" then
        a = { had = false, dismissed = false }
        ns.db.disenchantAuto = a
    end
    return a
end

--- After a bag change or a booked purchase. It opens by itself only when a batch arrives: the pieces of your purchases
--- in the bags go from none to some (not on each further piece), the Options box is on, and the player did not close
--- it during this batch. The first check after login only notes what is there (a /reload never opens it). In combat
--- it opens when the fight ends.
function Panel.Check()
    local pieces = Panel.Update() or Panel.Pieces()
    local auto, n = Panel.Auto(), #pieces
    if not state.bagsKnown then
        -- (At load the bags may not be read yet: the first bag update tells what is there.)
        if f and f:IsShown() then Panel.Refresh() end
        return
    end
    local arrived = state.primed and n > 0 and not auto.had
    if n == 0 and state.primed then auto.dismissed = false end   -- (the batch is done: the next one may open it)
    auto.had = n > 0
    state.primed = true
    if arrived and ns.db.settings.disenchantAutoOpen ~= false and not auto.dismissed and not (f and f:IsShown()) then
        if combat() then
            state.pendingOpen, state.pendingArrival = true, n
        else
            ns.Log("INFO", "disenchant", string.format("Disenchant panel opened: a batch of %d %s arrived.", n,
                n == 1 and "piece" or "pieces"), { pieces = n })
            show("panel")
        end
    end
    if f and f:IsShown() then Panel.Refresh() end
end

local REFRESH_GAP = 0.2
local queued = false
local function later()
    if queued then return end
    queued = true
    C_Timer.After(REFRESH_GAP, function()
        queued = false
        Panel.Check()
    end)
end

-- (At load the bags may not be read yet: the first check waits for the first bag update, so a /reload does not
-- count what was in the bags as new.)
ns.On("SALVAGER_READY", function()
    ns.db.disenchantSeen = nil   -- (the counts per gear the panel opened on up to 0.4.0)
    Panel.Ensure()
    Panel.Update()
end)
ns.On("BAG_UPDATE_DELAYED", function()
    state.bagsKnown = true
    later()
end)
ns.On("SALVAGER_LEDGER", later)
ns.On("UNIT_SPELLCAST_START", function(unit, _, spellID)
    if unit ~= "player" or spellID ~= Data.DISENCHANT_SPELL then return end
    state.casting = true
    Panel.Update()
end)
local function castEnd(unit, _, spellID)
    if unit ~= "player" or spellID ~= Data.DISENCHANT_SPELL or not state.casting then return end
    state.casting = false
    Panel.Update()
end
for _, e in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_SUCCEEDED" }) do
    ns.On(e, castEnd)
end
-- The boost comes and goes (the player walks to or from the Salvager): with the check on, the button follows it. Only
-- a change of the boost updates it (UNIT_AURA fires often).
ns.On("UNIT_AURA", function(unit)
    if unit ~= "player" or not button or not ns.db.settings.disenchantSalvagerCheck then return end
    local now = ns.Disenchant.SalvagerActive() and true or false
    if now == state.boost then return end
    state.boost = now
    Panel.Update()
end)
ns.On("LOOT_OPENED", function() state.loot = true Panel.Update() end)
ns.On("LOOT_CLOSED", function()
    state.loot = false
    Panel.Update()
    if f and f:IsShown() then Panel.Refresh() end
end)
-- A fight: the game locks secure buttons (and the windows that hold one). Just before, the button lets go of its
-- aim and the panel closes; after it, the aim and the panel come back.
ns.On("PLAYER_REGEN_DISABLED", function()
    if not button then return end
    Panel.Aim(nil)
    button:SetEnabled(false)
    button.reason = "In combat: Disenchant waits until the fight ends."
    if f and f:IsShown() then
        state.wasOpen = true
        state.fightHide = true
        f:Hide()
        state.fightHide = false
    end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    Panel.Ensure()
    local reopen, arrival = state.wasOpen or state.pendingOpen, not state.wasOpen and state.pendingArrival
    state.wasOpen, state.pendingOpen, state.pendingArrival = false, false, nil
    if reopen and f and not f:IsShown() then
        if arrival then
            ns.Log("INFO", "disenchant", string.format("Disenchant panel opened after the fight: a batch of %d "
                .. "%s arrived during it.", arrival, arrival == 1 and "piece" or "pieces"), { pieces = arrival, combat = true })
        end
        show("panel")
    end
    Panel.Update()
    if f and f:IsShown() then Panel.Refresh() end
end)
ns.On("CVAR_UPDATE", function() if f and f:IsShown() then Panel.Refresh() end end)
