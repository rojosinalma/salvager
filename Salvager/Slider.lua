-- Salvager: Widgets.Slider, a value picked by dragging along a bar (the Options, SDD 133). The game's own slider look
-- (MinimalSliderTemplate, as in its settings) where the client has it, else a bar and the game's slider knob drawn
-- here. Its value shows next to it.
local _, ns = ...

local Widgets = ns.Widgets

--- A slider over a list of steps. `values`: the steps in order (numbers; the last one may be 0 for "Unlimited" or
--- "Never", the first 0 for "Off": `format` says it). `get()`: the setting now; `set(value)`: saves a new one, once,
--- when the player lets go (a drag through the steps is not a setting each); `format(value)`: the text shown next
--- to the bar. `onMove(value)` (optional): each step while it moves (a preview). s:Update() shows the setting again.
--- s.valueText: the shown value (a text of `parent`, as wide as the widest step's text: it never moves the row).
--- s.values, s.StepOf(value) and s:Pick(i) (the specs' way to drag it).
function Widgets.Slider(parent, width, values, get, set, format, onMove, tooltip, title)
    local ok, s = pcall(CreateFrame, "Slider", nil, parent, "MinimalSliderTemplate")
    local template = ok and type(s) == "table" and rawget(s, "Thumb") ~= nil
    if not (ok and type(s) == "table") then s = CreateFrame("Slider", nil, parent) end
    s.uiKind = "slider"
    s.template = template or nil
    s:SetOrientation("HORIZONTAL")
    s:SetSize(width, template and 19 or 17)
    s:EnableMouse(true)
    if not template then
        local track = s:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT", s, "LEFT", 0, 0)
        track:SetPoint("RIGHT", s, "RIGHT", 0, 0)
        track:SetHeight(4)
        track:SetColorTexture(0.45, 0.45, 0.48, 0.9)
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    end
    s.values = values
    s:SetMinMaxValues(1, #values)
    s:SetValueStep(1)
    s:SetObeyStepOnDrag(true)

    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", s, "RIGHT", 10, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    local widest = 0
    for _, v in ipairs(values) do
        local t = format(v)
        widest = math.max(widest, Widgets.TextWidth(t, "GameFontHighlightSmall") or Widgets.EstimateWidth(t))
    end
    text:SetWidth(math.ceil(widest) + 2)
    s.valueText, s.valueWidth = text, math.ceil(widest) + 2

    --- The step that shows `value`: its own, else the nearest (a value saved before the steps; 0 only as itself).
    function s.StepOf(value)
        local best, gap
        for i, v in ipairs(values) do
            if v == value then return i end
            if v ~= 0 and value ~= 0 then
                local d = math.abs(v - value)
                if not gap or d < gap then best, gap = i, d end
            end
        end
        return best or #values
    end

    local updating, dragging, pending = false, false, nil
    local function commit()
        if pending ~= nil and pending ~= get() then set(pending) end
        pending = nil
    end
    s:SetScript("OnValueChanged", function(_, v)
        local i = math.max(1, math.min(#values, math.floor((v or 1) + 0.5)))
        if updating then return end
        pending = values[i]
        text:SetText(format(values[i]))
        if onMove then onMove(values[i]) end
        if not dragging then commit() end
    end)
    s:SetScript("OnMouseDown", function() dragging = true end)
    s:SetScript("OnMouseUp", function()
        dragging = false
        commit()
    end)
    s:HookScript("OnHide", function() dragging = false commit() end)

    function s.Update()
        if dragging then return end
        local value = get()
        updating = true
        s:SetValue(s.StepOf(value))
        updating = false
        -- (The text is the setting itself, also where it is not one of the steps.)
        text:SetText(format(value))
        if onMove then onMove(value) end
    end
    --- As the player: a press, a move to step `i`, and the release.
    function s.Pick(_, i)
        dragging = true
        s:SetValue(i)
        dragging = false
        commit()
    end
    if tooltip then Widgets.Tooltip(s, title, tooltip) end
    return s
end
