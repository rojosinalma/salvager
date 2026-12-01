-- The Disenchant panel in the states the simulator's pictures of 0.4.16 showed (the user's review, 2026-11-29): pieces
-- of two names with one group closed and the results of the batch (their totals pinned first), and the panel with no
-- piece left; at its default and its smallest size. No text cut, nothing overlaps, the self-check silent; at its own
-- width no column left out; at its smallest a column left out shows unticked in the chooser with a reason that is true
-- there ("too narrow"; up to 0.4.16 it said the window was as wide as the screen). And the self-check logs a column
-- left out at a window's own width (the width did not count it), which it did not up to 0.4.16.
local wow = require("spec.wow")
local check = require("spec.layoutcheck")

describe("The Disenchant panel at its default and smallest size, grouped, with results and empty", function()
    local env, ns, P, win
    local HOOD, PANTS = 6101, 6102

    local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::::::30:::::|h[" .. env.items[id].name .. "]|h|r" end
    local function sized(f)
        local function fire(x)
            local fn = x.scripts.OnSizeChanged
            if fn then fn(x, x:GetWidth(), x:GetHeight()) end
            for _, c in ipairs(x._children) do fire(c) end
        end
        fire(f)
    end
    local function smallest()
        local b = rawget(win, "_bounds")
        rawset(win, "userW", b[1])
        win:SetSize(b[1], b[2])
        sized(win)
    end
    local function default()
        rawset(win, "userW", nil)
        win:SetSize(rawget(win, "_firstW"), rawget(win, "_firstH"))
        sized(win)
    end
    local function selfCheck(from)
        local out = {}
        for i = from + 1, #ns.db.log do
            local line = ns.LogText(ns.db.log[i])
            if line:find("layout: ", 1, true) then out[#out + 1] = line end
        end
        return out
    end
    -- One state at both sizes: what each finds, as lines.
    local function look(label)
        local found = {}
        for _, size in ipairs({ "default", "smallest" }) do
            for k in pairs(ns.Widgets.layoutLogged) do ns.Widgets.layoutLogged[k] = nil end
            for k in pairs(ns.Widgets.cutChecked) do ns.Widgets.cutChecked[k] = nil end
            local before = #ns.db.log
            if size == "smallest" then smallest() else default() end
            P.Refresh()
            local where = label .. " " .. size
            for _, t in ipairs(ns.Widgets.CutTexts(win)) do found[#found + 1] = where .. " cut: " .. t end
            check.problems(win, where, found, size == "default", ns)
            for _, line in ipairs(selfCheck(before)) do found[#found + 1] = where .. " self-check: " .. line end
            for _, l in ipairs({ P.bags, P.results }) do
                local out = rawget(l, "leftOut") or {}
                if size == "default" and #out > 0 then
                    found[#found + 1] = where .. ": left out at its own width: " .. table.concat(out, ", ")
                end
                -- (Left out at the smallest size: unticked in the chooser, its reason true there.)
                if #out > 0 then
                    l.chooser.Update()
                    for _, c in ipairs(l.chooser.checks) do
                        local key = rawget(c, "key")
                        for _, k in ipairs(out) do
                            if c:IsShown() and key == k and (c:GetChecked() or rawget(c, "reason") ~= ns.Widgets.LEFT_OUT_REASON) then
                                found[#found + 1] = where .. ": " .. k .. " left out, not unticked with its reason"
                            end
                        end
                    end
                    if not ns.Widgets.LEFT_OUT_REASON:find("too narrow", 1, true) then
                        found[#found + 1] = where .. ": the left-out reason says: " .. ns.Widgets.LEFT_OUT_REASON
                    end
                end
            end
        end
        return found
    end

    setup(function()
        env = wow.install({ layout = true })
        env.items[HOOD] = { name = "Azure Silk Hood", quality = 2, ilvl = 27, req = 22, classID = 4 }
        env.items[PANTS] = { name = "Sage's Pants", quality = 2, ilvl = 28, req = 23, classID = 4 }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        P = ns.DisenchantPanel
        for i, m in ipairs(ns.Data.MATERIALS) do
            env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 }
            ns.db.prices[m.id] = { p = 450 + i * 37, t = env.clock }
        end
        env.bagSize = { [0] = 8, [1] = 8 }
        env.bagItems, env.bagLinks = {}, {}
        local L = ns.db.ledger
        ns.Ledger.AddPurchase(L, HOOD, 4, 4 * 1199, 4 * 1580, env.clock - 600, link(HOOD))
        ns.Ledger.AddPurchase(L, PANTS, 3, 3 * 1500, 3 * 2120, env.clock - 300, link(PANTS))
        -- Two disenchants of the batch (their materials kept: the Results rows and their totals).
        for i = 1, 2 do
            local m = ns.Data.MATERIALS[i]
            env.bagItems["1:8"], env.bagLinks["1:8"] = HOOD, link(HOOD)
            wow.fire(ns, "UNIT_SPELLCAST_SENT", "player", nil, "cast-guid", 13262)
            wow.fire(ns, "ITEM_LOCK_CHANGED", 1, 8)
            env.loot = { { id = m.id, qty = 2 + i } }
            env.bags[m.id] = 2 + i
            wow.fire(ns, "LOOT_READY")
        end
        env.bagItems["1:8"], env.bagLinks["1:8"] = nil, nil
        -- Two pieces of each name in the bags; the Pants' group closed.
        for slot, id in pairs({ [2] = HOOD, [3] = PANTS, [5] = HOOD, [6] = PANTS }) do
            env.bagItems["0:" .. slot], env.bagLinks["0:" .. slot] = id, link(id)
        end
        env.bags[HOOD], env.bags[PANTS] = 2, 2
        ns.GroupState("disenchant.bags")["Sage's Pants"] = true
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
        P.Show()
        win = _G.SalvagerDisenchantFrame
    end)

    it("draws two names, one group closed, and the results: nothing cut, no column left out at its own width", function()
        local top, bottom = P.Rows()
        local heads, closed = 0, 0
        for _, r in ipairs(top) do
            if r.group then heads = heads + 1 if r.open == false then closed = closed + 1 end end
        end
        assert.are.same({ 0, 0, 4 }, { heads, closed, #top })   -- (never grouped: SDD 173)
        assert.is_true(bottom[1].pinned)                      -- (the totals, first)
        assert.is_true(#bottom >= 3)
        assert.are.equal("", table.concat(look("grouped"), "\n"))
    end)

    it("draws the panel with no piece left the same way", function()
        local bags = env.bagItems
        env.bagItems = {}
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
        assert.are.equal(0, #P.Pieces())
        assert.are.equal("", table.concat(look("empty"), "\n"))
        env.bagItems = bags
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
    end)

    it("logs a column left out at the window's own width (the self-check, Widgets.CheckLayout)", function()
        smallest()
        -- (Narrower than its smallest: its titles wrap since SDD 159, so the smallest width fits every column.)
        rawset(win, "userW", 300)
        win:SetSize(300, rawget(win, "_bounds")[2])
        sized(win)
        P.Refresh()
        local out = rawget(P.results, "leftOut") or {}
        assert.is_true(#out > 0)                              -- (the smallest width leaves some out: allowed there)
        -- The same layout taken as the window's own width (a width that did not count a column): logged.
        rawset(win, "userW", nil)
        local view = "leftout-spec"
        ns.Widgets.layoutLogged["disenchant/" .. view] = nil
        local before = #ns.db.log
        ns.Widgets.CheckLayout(win, { P.bags, P.results }, view)
        local text = table.concat(selfCheck(before), "\n")
        assert.is_truthy(text:find("columns left out at its own width: " .. out[1], 1, true), text)
        default()
        P.Refresh()
    end)
end)
