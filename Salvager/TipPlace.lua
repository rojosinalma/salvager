-- Salvager: where the addon's tooltips show (SDD 151, the user, 2026-11-29). Every tooltip the addon opens goes
-- through Widgets.TipOwner (a spec fails on any other GameTooltip:SetOwner), which places it as the Options say
-- (settings.tipPlace):
--   "edge"  Window edge (the default): outside the window the hovered control is in, on the side with more room on
--           the screen, its top at the control's top; the client keeps it on the screen.
--   "free"  Free floating: always at the place the player chose with the placer (settings.tipSpot: a corner of the
--           screen and the offsets from it, so it grows away from that corner).
--   "mouse" At mouse: at the cursor, following it.
-- Only the tooltips the addon opens move: the game's own and other addons' are left as they are. The game puts its
-- comparison tooltips next to GameTooltip wherever it is.
local _, ns = ...

local W = ns.Widgets

local TipPlace = {}
ns.TipPlace = TipPlace

TipPlace.MODES = { { "edge", "Window edge" }, { "free", "Free floating" }, { "mouse", "At mouse" } }
TipPlace.DEFAULT = "edge"
-- Where a free tooltip shows until the player picks a place: near the game's own default place (bottom right).
TipPlace.DEFAULT_SPOT = { point = "BOTTOMRIGHT", x = -100, y = 120 }
local GAP = 2               -- between the window's edge and the tooltip
local CURSOR_X = 16         -- the tooltip at the mouse: this far right of the cursor, clear of the pointer

function TipPlace.Mode()
    local m = ns.db and ns.db.settings.tipPlace
    if m == "free" or m == "mouse" or m == "edge" then return m end
    return TipPlace.DEFAULT
end

function TipPlace.Spot()
    local s = ns.db and ns.db.settings.tipSpot
    if type(s) == "table" and type(s.point) == "string" and tonumber(s.x) and tonumber(s.y) then return s end
    return TipPlace.DEFAULT_SPOT
end

--- The window `frame` is in: its last parent under UIParent (the mini panel, the minimap's frame, the game's
--- settings, a list on UIParent). `frame` itself when it is on UIParent.
function TipPlace.WindowOf(frame)
    local f = frame
    for _ = 1, 64 do
        local up = f.GetParent and f:GetParent()
        if type(up) ~= "table" or up == UIParent then return f end
        f = up
    end
    return f
end

--- The free spot of a box (left, bottom, right, top in UIParent's units, the screen `sw` x `sh`): the corner of the
--- screen nearest its center, and the offsets of the box's same corner from it (pure).
function TipPlace.SpotOf(l, b, r, t, sw, sh)
    local right = (l + r) / 2 >= sw / 2
    local top = (b + t) / 2 >= sh / 2
    local function round(v) return math.floor(v + 0.5) end
    return { point = (top and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT"),
        x = round(right and (r - sw) or l), y = round(top and (t - sh) or b) }
end

local function scaleOf(f) return (f.GetEffectiveScale and f:GetEffectiveScale()) or 1 end

-- Window edge: outside the window, on the side with more room, its top at the owner's top. False when the frames
-- have no place yet (the caller's anchor then).
local function atEdge(tip, owner)
    local win = TipPlace.WindowOf(owner)
    local wl, wr, wt, ot = win:GetLeft(), win:GetRight(), win:GetTop(), owner:GetTop()
    if not (wl and wr and wt and ot) then return false end
    local ws, ts = scaleOf(win), scaleOf(tip)
    local screen = (UIParent:GetRight() or GetScreenWidth()) * scaleOf(UIParent)
    local right = screen - wr * ws >= wl * ws
    local dy = (math.min(ot * scaleOf(owner), wt * ws) - wt * ws) / ts
    tip:SetOwner(owner, "ANCHOR_NONE")
    tip:ClearAllPoints()
    if right then tip:SetPoint("TOPLEFT", win, "TOPRIGHT", GAP, dy)
    else tip:SetPoint("TOPRIGHT", win, "TOPLEFT", -GAP, dy) end
    return true
end

--- The one way the addon opens a tooltip: GameTooltip owned by `owner`, placed as the Options say. `anchor` (the
--- control's own, "ANCHOR_RIGHT" by default): where it goes while the window has no place yet.
function W.TipOwner(owner, anchor)
    local tip = GameTooltip
    local mode = TipPlace.Mode()
    if mode == "mouse" then
        tip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT", CURSOR_X, 0)
        return tip
    end
    if mode == "free" then
        local s = TipPlace.Spot()
        local k = scaleOf(UIParent) / scaleOf(tip)
        tip:SetOwner(owner, "ANCHOR_NONE")
        tip:ClearAllPoints()
        tip:SetPoint(s.point, UIParent, s.point, s.x * k, s.y * k)
        return tip
    end
    if not atEdge(tip, owner) then tip:SetOwner(owner, anchor or "ANCHOR_RIGHT") end
    return tip
end

------------------------------------------------------------------ the placer: where a free tooltip shows

local placer

local function saveSpot(f)
    local l, b, r, t = f:GetLeft(), f:GetBottom(), f:GetRight(), f:GetTop()
    if not (l and b and r and t) then return end
    local spot = TipPlace.SpotOf(l, b, r, t, UIParent:GetWidth(), UIParent:GetHeight())
    ns.db.settings.tipSpot = spot
    f:ClearAllPoints()
    f:SetPoint(spot.point, UIParent, spot.point, spot.x, spot.y)
    ns.Log("INFO", "options", string.format("tooltip place %s %d %d", spot.point, spot.x, spot.y), spot)
end

local function build()
    local f = CreateFrame("Frame", "SalvagerTipPlacer", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(250, 92)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    if f.SetBackdrop then
        -- The game's tooltip look, as a sample of the tooltip that will show here.
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0, 0, 0, 0.92)
        f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    end
    local title = W.Label(f, "Salvager tooltips", "GameFontHighlight")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
    local line = W.Label(f, "Drag me where the tooltips should show.", "GameFontNormalSmall")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    local hint = W.Label(f, "They grow away from the nearest corner.", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -4)
    local done = W.Button(f, "Done", 70, function() f:Hide() end)
    done:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
    f.done, f.title, f.line = done, title, line   -- (the specs reach them)
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        saveSpot(f)
    end)
    f:SetScript("OnHide", function() saveSpot(f) end)
    tinsert(UISpecialFrames, "SalvagerTipPlacer")
    f:Hide()
    return f
end

--- Shows the placer at the free tooltip's place: drag it, Done (or Escape) keeps where it is.
function TipPlace.Open()
    placer = placer or build()
    local s = TipPlace.Spot()
    placer:ClearAllPoints()
    placer:SetPoint(s.point, UIParent, s.point, s.x, s.y)
    placer:Show()
    if placer.Raise then placer:Raise() end
    return placer
end

function TipPlace.Frame() return placer end
