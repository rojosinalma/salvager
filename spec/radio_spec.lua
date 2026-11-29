local wow = require("spec.wow")

-- The Sell tab's Duration: a row of radio buttons, as the game's auction house had it (the user, 2026-11-29; UI.md
-- Controls 2, SDD 132j).
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

describe("The Sell tab's Duration radio buttons (SDD 132j)", function()
    local env, ns, sell
    local DUST = 11083

    local function answer()
        for _ = 1, 10 do
            wow.tick(ns, 0.2)
            local c = ns.Queue.current
            if c and c.commodity then wow.fire(ns, "COMMODITY_SEARCH_RESULTS_UPDATED", c.commodity) end
        end
    end
    local function load(saved, open)
        env = wow.install({ layout = true })
        env.items[DUST] = { name = "Soul Dust", quality = 1, ilvl = 1, classID = 7, commodity = true }
        env.bags[DUST] = 5
        env.bagSlots = { [2] = DUST }
        _G.SalvagerDB = saved
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        -- A deposit that grows with the duration, as the game's does.
        _G.C_AuctionHouse.CalculateCommodityDeposit = function(_, duration, quantity) return quantity * duration * 100 end
        ns.db.prices[DUST] = { p = 1832, lo = 1832, t = env.clock - 60 }
        if open then
            wow.fire(ns, "AUCTION_HOUSE_SHOW")
            env.ah.commodities[DUST] = { { unitPrice = 1900, quantity = 8, numOwnerItems = 0 } }
        end
        ns.Auction.Open(DUST, "sell")
        answer()
        sell = _G.SalvagerPostFrame
        return sell.duration
    end
    local function checked(r)
        local out = {}
        for i, b in ipairs(r.buttons) do if b:GetChecked() then out[#out + 1] = i end end
        return out
    end
    local function deposit() return plain(sell.lines[5]:GetText()) end

    it("shows the game's three choices in its order, a radio each, its label at its right, the setting checked",
        function()
            local r = load(nil, true)
            assert.are.equal(3, #r.buttons)
            for i, b in ipairs(r.buttons) do
                assert.are.equal("radio", rawget(b, "uiKind"))
                assert.are.equal("CheckButton", b.kind)
                assert.are.equal("UIRadioButtonTemplate", b._template)
                assert.are.equal(i, b.value)
                assert.are.equal(({ "Short", "Medium", "Long" })[i], b.label:GetText())
                local p, rel, rp = b.label:GetPoint(1)
                assert.are.same({ "LEFT", b, "RIGHT" }, { p, rel, rp })
                if i > 1 then
                    local _, prev = b:GetPoint(1)
                    assert.are.equal(r, prev)
                end
            end
            assert.are.same({ 2 }, checked(r))   -- (the default: Medium)
            assert.is_true(r.buttons[1]:IsEnabled())
        end)

    it("picks the clicked one, one at a time, and the deposit follows at once", function()
        local r = load(nil, true)
        assert.is_truthy(deposit():find(ns.Money(5 * 2 * 100), 1, true))
        r.buttons[3]:SetChecked(true)   -- (the client checks it first, then runs OnClick)
        r.buttons[3]:Click()
        assert.are.equal(3, ns.db.settings.postDuration)
        assert.are.same({ 3 }, checked(r))
        assert.is_truthy(deposit():find(ns.Money(5 * 3 * 100), 1, true))
        r.buttons[1]:SetChecked(true)
        r.buttons[1]:Click()
        assert.are.same({ 1 }, checked(r))
        assert.is_truthy(deposit():find(ns.Money(5 * 1 * 100), 1, true))
        -- A click on the checked one leaves it checked.
        r.buttons[1]:SetChecked(false)
        r.buttons[1]:Click()
        assert.are.same({ 1 }, checked(r))
        assert.are.equal(1, ns.db.settings.postDuration)
    end)

    it("is remembered over a /reload", function()
        local r = load(nil, true)
        r.buttons[3]:SetChecked(true)
        r.buttons[3]:Click()
        local saved = _G.SalvagerDB
        r = load(saved, true)
        assert.are.equal(3, ns.db.settings.postDuration)
        assert.are.same({ 3 }, checked(r))
    end)

    it("is off where Post is, with the reason in its tooltip (UI.md Actions 3)", function()
        local r = load(nil, false)   -- (the auction house is closed)
        assert.is_false(sell.post:IsEnabled())
        for _, b in ipairs(r.buttons) do
            assert.is_false(b:IsEnabled())
            assert.is_table(rawget(b, "disabledTexture"), "an off radio button without its circle")
        end
        assert.are.same({ 2 }, checked(r))   -- (the setting still shows)
        assert.are.equal("The auction house is closed.", rawget(r, "reason"))
        local tip = _G.GameTooltip
        local lines = {}
        local addLine, setText = tip.AddLine, tip.SetText
        tip.AddLine = function(_, t) lines[#lines + 1] = t end
        tip.SetText = function(_, t) lines = { t } end
        r.buttons[1].scripts.OnEnter(r.buttons[1])
        tip.AddLine, tip.SetText = addLine, setText
        local text = table.concat(lines, "\n")
        assert.truthy(text:find("auction house is closed", 1, true), text)
        -- Open: back on.
        wow.fire(ns, "AUCTION_HOUSE_SHOW")
        env.ah.commodities[DUST] = { { unitPrice = 1900, quantity = 8, numOwnerItems = 0 } }
        ns.Auction.Open(DUST, "sell")
        answer()
        for _, b in ipairs(r.buttons) do assert.is_true(b:IsEnabled()) end
        assert.is_nil(rawget(r, "reason"))
        -- A quantity being typed leaves it on.
        sell.qty:SetText("99")
        sell.qty.scripts.OnTextChanged(sell.qty, true)
        assert.is_false(sell.post:IsEnabled())
        assert.is_true(r.buttons[2]:IsEnabled())
    end)
end)
