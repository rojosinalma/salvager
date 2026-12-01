-- Salvager: the "Min disenchants" filter (SDD 171), its rules. One number for every window: a table that shows data
-- about gear or materials shows only the rows that rest on at least that many of your disenchants. The count is the
-- raw one the row shows, in the view's Period and filters; never the weighted count (that one keeps "(few)").
-- Pure: no game API (the specs load it alone).
local _, ns = ...

local MinDe = {}
ns.MinDe = MinDe

MinDe.MAX = 9999      -- the largest minimum the box takes (four digits)
MinDe.NAME = "Min disenchants"
local GREY = "|cff808080"

--- The minimum a text or a saved value stands for: a whole number from 0 (off) to MinDe.MAX. Anything else is 0.
function MinDe.Parse(value)
    local n = tonumber(value)
    if not n or n ~= n or n < 1 then return 0 end
    return math.min(MinDe.MAX, math.floor(n))
end

--- Is the filter on?
function MinDe.On(min) return MinDe.Parse(min) > 0 end

--- Does a row with `count` disenchants stay? (At least `min`; off: every row.)
function MinDe.Passes(count, min)
    min = MinDe.Parse(min)
    return min == 0 or (tonumber(count) or 0) >= min
end

--- The rows of `list` that stay, in their order, and how many went. `countOf(row)` gives the row's disenchants.
function MinDe.Keep(list, min, countOf)
    min = MinDe.Parse(min)
    if min == 0 then return list, 0 end
    local kept, hidden = {}, 0
    for _, row in ipairs(list) do
        if (tonumber(countOf(row)) or 0) >= min then kept[#kept + 1] = row else hidden = hidden + 1 end
    end
    return kept, hidden
end

-- How many rows the filter hid in each view (its key: "reports.gear.history", "materials", ...), written by the view's
-- rows and read by its control.
MinDe.hidden = {}
function MinDe.SetHidden(view, n) MinDe.hidden[view] = n or 0 end
function MinDe.Hidden(view) return MinDe.hidden[view] or 0 end

--- What stands right of the box: grey "All" while it is off, orange "N hidden" while it hides rows, nothing else.
--- @return string text, string tone ("off" | "hidden" | "none")
function MinDe.State(min, hidden)
    if not MinDe.On(min) then return "All", "off" end
    if (hidden or 0) > 0 then return hidden .. " hidden", "hidden" end
    return "", "none"
end

--- The empty table's note (UI.md Tables 6): `what` = "gear", "band", "material".
function MinDe.Empty(what, min)
    return string.format("No %s with at least %d %s. Clear \"%s\" to see all.", what, MinDe.Parse(min),
        MinDe.Parse(min) == 1 and "disenchant" or "disenchants", MinDe.NAME)
end

--- The line a totals row or a group heading adds to its hover while the filter is on (they sum only the rows shown);
--- nil while it is off.
function MinDe.TotalNote(min, hidden)
    min = MinDe.Parse(min)
    if min == 0 then return nil end
    local gone = (hidden or 0) > 0 and string.format(" (%d hidden)", hidden) or ""
    return string.format("%s %d is on: this sums only the rows shown%s. Clear it to count every row.", MinDe.NAME, min,
        gone)
end

--- The label of a totals row: "Total" (or `label`), "Total shown" while the filter is on.
function MinDe.TotalLabel(min, label)
    label = label or "Total"
    return MinDe.On(min) and (label .. " shown") or label
end

--- The grey mark after a value that rests on fewer disenchants than the minimum, where rows are not hidden (the
--- Limits tab, Gear Details): " (<20)"; "" where it does not apply.
function MinDe.Mark(count, min)
    min = MinDe.Parse(min)
    if min == 0 or (tonumber(count) or 0) >= min then return "" end
    return GREY .. " (<" .. min .. ")|r"
end

--- What the mark means, in words (a hover line, a tooltip's grey line); nil where the mark does not apply.
--- `what`: "of this band", "of this gear", "that gave this material".
function MinDe.MarkNote(count, min, what)
    min = MinDe.Parse(min)
    count = tonumber(count) or 0
    if min == 0 or count >= min then return nil end
    return string.format("%d %s %s: under your %s (%d).", count, count == 1 and "disenchant" or "disenchants", what,
        MinDe.NAME, min)
end

--- The control's help (UI.md Words 4): `count` says which count this view filters on.
function MinDe.Help(count)
    return { "Shows only the rows that rest on at least this many of your disenchants.",
        "The count here: " .. count,
        "It is the raw count, not the weighted one. Totals and headings sum only the rows shown.",
        "One value for every Salvager window. Empty or 0: all rows. The X or Escape clears it." }
end

--- Says on a totals row or a group heading that it sums only the rows shown (its hover's last line; `title`: the
--- hover's title where the row has no help of its own). Nothing while the filter is off. Returns the row.
function MinDe.NoteRow(row, title, min, hidden)
    local note = MinDe.TotalNote(min, hidden)
    if not note then return row end
    local plain = tostring(title or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    row.tip = row.tip or { plain }
    row.tip[#row.tip + 1] = note
    return row
end
