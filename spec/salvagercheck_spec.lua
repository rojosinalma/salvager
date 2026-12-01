-- "Arcane Salvager Buff Protection" in the Disenchant panel (the user, 2026-11-29; SDD 144): "When checked it checks for the boost
-- before disenchanting; if the boost is not there it doesn't allow to disenchant, and only in this case the
-- disenchant button shows a tooltip saying the boost is not active and you should disable the check before
-- continuing."
local wow = require("spec.wow")

describe("The Disenchant panel's Arcane Salvager Buff Protection", function()
    local env, ns, P, tip, b
    local BRACERS, DUST = 6001, 10940
    local BOOST = { name = "Boosted Disenchanting", spellId = 1283701, applications = 1 }
    local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::::::30:::::|h[" .. env.items[id].name .. "]|h|r" end

    setup(function()
        env = wow.install({ layout = true })
        env.items[BRACERS] = { name = "Test Bracers", quality = 2, ilvl = 25, req = 20, classID = 4 }
        env.items[DUST] = { name = "Strange Dust", quality = 1, ilvl = 1, classID = 7 }
        env.bagSize = { [0] = 8 }
        env.bagItems = { ["0:2"] = BRACERS, ["0:5"] = BRACERS }
        env.bagLinks = { ["0:2"] = nil, ["0:5"] = nil }
        env.bags[BRACERS] = 2
        tip = _G.GameTooltip
        tip.lines = {}
        tip.SetOwner = function() tip.lines, tip.shown = {}, false end
        tip.SetText = function(_, t) tip.lines = { tostring(t) } end
        tip.AddLine = function(_, t) table.insert(tip.lines, tostring(t)) end
        tip.Show = function() tip.shown = true end
        tip.Hide = function() tip.shown = false end
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        env.bagLinks["0:2"], env.bagLinks["0:5"] = link(BRACERS), link(BRACERS)
        P = ns.DisenchantPanel
        ns.db.prices[DUST] = { p = 100, t = env.clock }
        ns.Ledger.AddPurchase(ns.db.ledger, BRACERS, 2, 1000, 900, env.clock, link(BRACERS))
        wow.fire(ns, "BAG_UPDATE_DELAYED")
        wow.tick(ns, 0.5)
        P.Show()
        b = P.button
    end)

    local function hover()
        tip.lines, tip.shown = {}, false
        b.scripts.OnEnter(b)
        local out = { shown = tip.shown, lines = tip.lines }
        b.scripts.OnLeave(b)
        return out
    end
    local function aimed() return b:GetAttribute("type") == "spell" and b:GetAttribute("target-slot") ~= nil end
    local function aura(on)
        env.auras = on and { BOOST } or {}
        wow.fire(ns, "UNIT_AURA", "player")
    end

    it("is a check box in the panel's footer, off by default, saved in the settings", function()
        local c = P.boostCheck
        assert.are.equal("check", c.uiKind)
        assert.are.equal("Arcane Salvager Buff Protection", c.label:GetText())
        assert.is_false(ns.db.settings.disenchantSalvagerCheck)
        assert.is_false(c:GetChecked())
        local inFooter = false
        for _, r in ipairs(P.bars.footer.items) do if r == c then inFooter = true end end
        assert.is_true(inFooter)
    end)

    it("off: Disenchant casts with or without the boost, and has no tooltip", function()
        aura(false)
        P.Update()
        assert.is_true(b:IsEnabled())
        assert.is_true(aimed())
        assert.is_false(hover().shown)
    end)

    it("on and the boost missing: no cast, the button's one tooltip says why; the boost back: it casts", function()
        aura(false)
        P.boostCheck:SetChecked(true)
        P.boostCheck.scripts.OnClick(P.boostCheck)
        assert.is_true(ns.db.settings.disenchantSalvagerCheck)
        assert.is_false(b:IsEnabled())
        assert.is_false(aimed())
        local casts = #env.casts
        b:Click("LeftButton")
        assert.are.equal(casts, #env.casts)
        local t = hover()
        assert.is_true(t.shown)
        assert.are.same({ "The Arcane Salvager's boost (Boosted Disenchanting) is not active. Untick \"Arcane Salvager Buff "
            .. "Protection\" to disenchant without it." }, t.lines)
        assert.truthy(P.nextLabel:GetText():find("No Salvager boost", 1, true))
        -- The boost comes (UNIT_AURA for the player): it casts, no tooltip.
        aura(true)
        assert.is_true(b:IsEnabled())
        assert.is_true(aimed())
        assert.is_false(hover().shown)
        b:Click("LeftButton")
        assert.are.equal(casts + 1, #env.casts)
        -- Another unit's aura change is not read.
        env.auras = {}
        wow.fire(ns, "UNIT_AURA", "target")
        assert.is_true(b:IsEnabled())
        -- The boost ended between two updates: the click reads it again and does not cast.
        casts = #env.casts
        b:Click("LeftButton")
        assert.are.equal(casts, #env.casts)
        assert.is_false(b:IsEnabled())
        assert.is_true(hover().shown)
    end)

    it("found by name too, when the game gives the buff another ID", function()
        env.auras = { { name = "Boosted Disenchanting", spellId = 999 } }
        wow.fire(ns, "UNIT_AURA", "player")
        assert.is_true(b:IsEnabled())
        aura(false)
        assert.is_false(b:IsEnabled())
    end)

    it("shows no tooltip for the other reasons the button is off", function()
        aura(false)
        P.boostCheck:SetChecked(false)
        P.boostCheck.scripts.OnClick(P.boostCheck)
        assert.is_false(ns.db.settings.disenchantSalvagerCheck)
        assert.is_true(b:IsEnabled())
        P.state.loot = true
        P.Update()
        assert.is_false(b:IsEnabled())
        assert.truthy(b.reason:find("loot window", 1, true))   -- (the reason stays with the button)
        assert.is_false(hover().shown)
        -- With the check on and no boost, the loot window open still wins: no tooltip.
        P.boostCheck:SetChecked(true)
        P.boostCheck.scripts.OnClick(P.boostCheck)
        assert.is_false(hover().shown)
        P.state.loot = false
        P.Update()
        assert.is_true(hover().shown)
    end)

    it("keeps its aim in a fight and sets it after it (the client locks the button)", function()
        aura(true)
        assert.is_true(aimed())
        wow.fire(ns, "PLAYER_REGEN_DISABLED")
        env.combat = true
        aura(false)
        assert.is_false(aimed())                                 -- (let go of at the fight's start)
        env.combat = false
        wow.fire(ns, "PLAYER_REGEN_ENABLED")
        assert.is_false(aimed())                                 -- (no boost: still no cast)
        assert.is_false(b:IsEnabled())
        aura(true)
        assert.is_true(aimed())
        ns.db.settings.disenchantSalvagerCheck = false
    end)
end)
