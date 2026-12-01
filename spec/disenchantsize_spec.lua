-- The Disenchant panel's size (the user, 2026-12-01; SDD 172): "should also not resize after every disenchant,
-- calculate column width to make it so, since this window is freely sizeable by the user, if the window was resized by
-- the user dont resize it, add a button next to the close button to reset to default size, which is sized to fit all
-- columns. Add also an options icon that opens directly in the disenchant tab of options."
local wow = require("spec.wow")

describe("The Disenchant panel's size", function()
    local env, ns, P, win
    local HOOD, PANTS, STAFF = 6201, 6202, 6203

    local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::::::30:::::|h[" .. env.items[id].name .. "]|h|r" end
    local function settle()
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
    end
    -- One disenchant of the piece in bag 0, `slot`: the cast, its loot, the piece gone.
    local function disenchant(slot, material, qty)
        local id = env.bagItems["0:" .. slot]
        wow.fire(ns, "UNIT_SPELLCAST_SENT", "player", nil, "cast-guid", 13262)
        wow.fire(ns, "ITEM_LOCK_CHANGED", 0, slot)
        env.loot = { { id = material.id, qty = qty } }
        env.bags[material.id] = (env.bags[material.id] or 0) + qty
        wow.fire(ns, "LOOT_READY")
        env.bagItems["0:" .. slot], env.bagLinks["0:" .. slot] = nil, nil
        env.bags[id] = env.bags[id] - 1
        settle()
    end
    local function grip()
        for _, c in ipairs(win._children) do
            if c.scripts.OnMouseDown and c.scripts.OnMouseUp then return c end
        end
    end
    local function drag(w, h)
        local g = grip()
        g.scripts.OnMouseDown(g)
        win:SetSize(w, h)
        g.scripts.OnMouseUp(g)
    end

    setup(function()
        env = wow.install({ layout = true })
        env.items[HOOD] = { name = "Azure Silk Hood", quality = 2, ilvl = 27, req = 22, classID = 4 }
        env.items[PANTS] = { name = "Sage's Pants", quality = 2, ilvl = 28, req = 23, classID = 4 }
        env.items[STAFF] = { name = "Resplendent Guardian Staff of the Whale", quality = 3, ilvl = 44, req = 39, classID = 2 }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        P = ns.DisenchantPanel
        for i, m in ipairs(ns.Data.MATERIALS) do
            env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 }
            ns.db.prices[m.id] = { p = 450 + i * 37, t = env.clock }
        end
        env.bagSize = { [0] = 8 }
        env.bagItems, env.bagLinks = {}, {}
        local L = ns.db.ledger
        ns.Ledger.AddPurchase(L, HOOD, 2, 2 * 1199, 2 * 1580, env.clock - 600, link(HOOD))
        ns.Ledger.AddPurchase(L, PANTS, 2, 2 * 1500, 2 * 2120, env.clock - 300, link(PANTS))
        ns.Ledger.AddPurchase(L, STAFF, 1, 123456, 250000, env.clock - 200, link(STAFF))
        -- The longest name and the highest prices first: the piece that leaves the bags first.
        for slot, id in pairs({ [1] = STAFF, [2] = HOOD, [3] = PANTS, [5] = HOOD, [6] = PANTS }) do
            env.bagItems["0:" .. slot], env.bagLinks["0:" .. slot] = id, link(id)
        end
        env.bags[HOOD], env.bags[PANTS], env.bags[STAFF] = 2, 2, 1
        settle()
        P.Show()
        win = _G.SalvagerDisenchantFrame
    end)

    it("keeps its width over every disenchant of the batch, the last one too", function()
        assert.are.equal(5, #P.Pieces())
        local w, h = win:GetWidth(), win:GetHeight()
        assert.are.equal(rawget(win, "contentNeed"), w)        -- (the default: as wide as all its columns need)
        local mats = ns.Data.MATERIALS
        local widths = {}
        for i, slot in ipairs({ 1, 2, 3, 5, 6 }) do
            disenchant(slot, mats[#mats - i], i)
            widths[#widths + 1] = win:GetWidth()
        end
        assert.are.equal(0, #P.Pieces())
        assert.are.same({ w, w, w, w, w }, widths)
        assert.are.equal(h, win:GetHeight())
        assert.is_nil(rawget(P.bags, "leftOut") and rawget(P.bags, "leftOut")[1])
        assert.is_nil(rawget(P.results, "leftOut") and rawget(P.results, "leftOut")[1])
    end)

    it("keeps the size the player set, wider or narrower, until Reset size; Reset size is off at the default size", function()
        local reset = P.sizeReset
        local w = win:GetWidth()
        assert.is_false(reset:IsEnabled())
        assert.are.equal("The panel has its default size.", rawget(reset, "reason"))
        drag(w + 150, 400)
        assert.are.equal(w + 150, win:GetWidth())
        assert.are.equal(w + 150, ns.db.windows.disenchant.userW)   -- (kept over a /reload)
        assert.is_true(reset:IsEnabled())
        -- New pieces arrive, one is disenchanted: the player's size stays.
        env.bagItems["0:2"], env.bagLinks["0:2"] = HOOD, link(HOOD)
        env.bags[HOOD] = 1
        ns.Ledger.AddPurchase(ns.db.ledger, HOOD, 1, 1199, 1580, env.clock, link(HOOD))
        settle()
        assert.are.equal(1, #P.Pieces())
        disenchant(2, ns.Data.MATERIALS[1], 2)
        assert.are.same({ w + 150, 400 }, { win:GetWidth(), win:GetHeight() })
        P.Refresh()
        assert.are.equal(w + 150, win:GetWidth())
        reset:Click("LeftButton")
        assert.are.equal(rawget(win, "contentNeed"), win:GetWidth())
        assert.are.equal(470, win:GetHeight())
        assert.is_nil(ns.db.windows.disenchant.userW)
        assert.is_false(reset:IsEnabled())
        -- Narrower than its columns too: it stays.
        local narrow = rawget(win, "_bounds")[1]
        drag(narrow, 470)
        P.Refresh()
        assert.are.equal(narrow, win:GetWidth())
        assert.is_true(reset:IsEnabled())
        reset:Click("LeftButton")
        assert.are.equal(rawget(win, "contentNeed"), win:GetWidth())
    end)

    it("has Reset size next to the close button and Options left of it, which opens the Options on Disenchant", function()
        local reset, options = P.sizeReset, P.optionsButton
        local _, rel = reset:GetPoint(1)
        assert.are.equal(win.CloseButton, rel)
        _, rel = options:GetPoint(1)
        assert.are.equal(reset, rel)
        ns.db.windows.options = { tab = "scanning" }
        options:Click("LeftButton")
        local own = ns.Options.Frames()
        assert.is_true(own:IsShown())
        assert.are.equal("disenchant", own.tab)
        options:Click("LeftButton")                          -- (a second click keeps it open, on Disenchant)
        assert.is_true(own:IsShown())
        assert.are.equal("disenchant", own.tab)
    end)
end)
