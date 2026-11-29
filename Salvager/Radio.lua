-- Salvager: Widgets.Radio, a row of radio buttons, one picked at a time (the Sell tab's Duration, as the game's own
-- auction house had it). The game's own look (UIRadioButtonTemplate, Blizzard_SharedXML) where the client has it,
-- else the same art (Interface\Buttons\UI-RadioButton) drawn here. Each button's label is at its right.
local _, ns = ...

local Widgets = ns.Widgets

local ART = "Interface\\Buttons\\UI-RadioButton"
local SIZE, LABEL_GAP, GAP = 16, 4, 14   -- (the template's 16 px button; the room between a label and the next one)

local function quarter(b, left, layer)
    local t = b:CreateTexture(nil, layer)
    t:SetTexture(ART)
    t:SetTexCoord(left, left + 0.25, 0, 1)
    t:SetAllPoints(b)
    return t
end

--- The template's art, drawn where the client has no template: normal, checked, highlight, a quarter of ART each.
local function draw(b)
    b:SetNormalTexture(quarter(b, 0, "ARTWORK"))
    b:SetCheckedTexture(quarter(b, 0.25, "OVERLAY"))
    local hl = quarter(b, 0.5, "HIGHLIGHT")
    hl:SetBlendMode("ADD")
    b:SetHighlightTexture(hl)
end

--- Off, the circle and the choice still show, grey: the template has no art for it, and a check button that is off
--- shows neither its normal nor its checked art without one (the Options' check boxes, SDD 133; the sim drew this
--- row off as bare labels, 2026-11-29).
local function drawDisabled(b)
    local off, offChecked = quarter(b, 0, "ARTWORK"), quarter(b, 0.25, "OVERLAY")
    off:SetDesaturated(true)
    offChecked:SetDesaturated(true)
    b:SetDisabledTexture(off)
    b:SetDisabledCheckedTexture(offChecked)
end

--- A row of radio buttons. `choices`: { { value, label }, ... } in their order; `get()`: the setting now;
--- `set(value)`: saves the one clicked. `tooltip`, `title`: the help on hover of each button. r:Update() checks the
--- one of the setting; r:SetEnabled(on, reason) switches them all, the reason in red under the tooltip (UI.md
--- Actions 3). r.buttons[i] (uiKind "radio", .value, .label): the specs' way to click one.
function Widgets.Radio(parent, choices, get, set, tooltip, title)
    local r = CreateFrame("Frame", nil, parent)
    r.buttons = {}
    local x = 0
    for i, ch in ipairs(choices) do
        local ok, b = pcall(CreateFrame, "CheckButton", nil, r, "UIRadioButtonTemplate")
        local template = ok and type(b) == "table" and type(rawget(b, "text")) == "table"
        if not (ok and type(b) == "table") then b = CreateFrame("CheckButton", nil, r) end
        if not template then draw(b) end
        drawDisabled(b)
        b.uiKind, b.value, b.template = "radio", ch[1], template or nil
        b:SetSize(SIZE, SIZE)
        b:SetPoint("LEFT", r, "LEFT", x, 0)
        local text = template and b.text or b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if template then text:SetFontObject("GameFontHighlightSmall") end
        text:ClearAllPoints()
        text:SetPoint("LEFT", b, "RIGHT", LABEL_GAP, 0)
        text:SetText(ch[2])
        b.label = text
        local w = math.ceil(Widgets.TextWidth(ch[2], "GameFontHighlightSmall") or Widgets.EstimateWidth(ch[2]))
        b:SetHitRectInsets(0, -(LABEL_GAP + w), 0, 0)   -- (a click on the label picks it too, as in the game)
        x = x + SIZE + LABEL_GAP + w + (i < #choices and GAP or 0)
        b:SetScript("OnClick", function(self)
            if get() ~= self.value then set(self.value) end
            r:Update()   -- (a click on the checked one leaves it checked)
        end)
        b:SetMotionScriptsWhileDisabled(true)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            Widgets.AddHelp(GameTooltip, title or ch[2], tooltip)
            if r.reason then GameTooltip:AddLine(r.reason, 1, 0.3, 0.3, true) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.buttons[i] = b
    end
    r:SetSize(x, SIZE)

    function r.Update()
        local now = get()
        for _, b in ipairs(r.buttons) do b:SetChecked(b.value == now) end
    end

    function r.SetEnabled(_, on, reason)
        r.reason = not on and reason or nil
        for _, b in ipairs(r.buttons) do
            b:SetEnabled(on and true or false)
            if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(0.5, 0.5, 0.5) end
        end
    end

    r:Update()
    return r
end
