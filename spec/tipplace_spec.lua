local wow = require("spec.wow")

-- Where the addon's tooltips show (SDD 151): Window edge (the default), Free floating (the place set with the
-- placer), At mouse; every tooltip of the addon goes through Widgets.TipOwner.

local function load()
    local env = wow.install({ layout = true })
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    local tip = _G.GameTooltip
    local base = tip.SetOwner
    tip.SetOwner = function(self, owner, anchor, x, y)
        self.owner = { owner = owner, anchor = anchor, x = x, y = y }
        return base(self, owner, anchor, x, y)
    end
    return env, ns, tip
end

-- A window on UIParent with a row in it (inside a frame of its own) and a button on that row.
local function window(point, x, y)
    local win = CreateFrame("Frame", nil, UIParent)
    win:SetSize(300, 400)
    win:SetPoint(point, UIParent, point, x, y)
    local row = CreateFrame("Frame", nil, win)
    row:SetSize(280, 20)
    row:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -150)
    local b = CreateFrame("Button", nil, row)
    b:SetSize(60, 20)
    b:SetPoint("LEFT", row, "LEFT", 100, 0)
    return win, b
end

local function near(a, b) return math.abs(a - b) < 0.5 end

describe("Tooltips at the window's edge (SDD 151, the default)", function()
    local ns, tip
    before_each(function() local _ _, ns, tip = load() end)

    it("is the default", function()
        assert.are.equal("edge", ns.db.settings.tipPlace)
        assert.are.equal("edge", ns.TipPlace.Mode())
    end)

    it("shows right of the window, level with the hovered row", function()
        local win, b = window("TOPLEFT", 100, -100)
        ns.Widgets.TipOwner(b, "ANCHOR_TOP")
        assert.are.equal("ANCHOR_NONE", tip.owner.anchor)
        assert.are.equal(b, tip.owner.owner)
        assert.is_true(near(tip:GetLeft(), win:GetRight() + 2), tip:GetLeft() .. " vs " .. win:GetRight())
        assert.is_true(near(tip:GetTop(), b:GetTop()))
    end)

    it("shows left of a window near the right edge of the screen", function()
        local win, b = window("TOPRIGHT", -40, -100)
        ns.Widgets.TipOwner(b, "ANCHOR_RIGHT")
        assert.is_true(near(tip:GetRight(), win:GetLeft() - 2), tip:GetRight() .. " vs " .. win:GetLeft())
        assert.is_true(near(tip:GetTop(), b:GetTop()))
    end)

    it("a help made with Widgets.Tooltip goes there too", function()
        local win, b = window("TOPLEFT", 100, -100)
        ns.Widgets.Tooltip(b, "Title", "Help")
        b.scripts.OnEnter(b)
        assert.is_true(near(tip:GetLeft(), win:GetRight() + 2))
    end)

    it("a control not placed yet keeps its own anchor", function()
        local loose = CreateFrame("Button", nil, CreateFrame("Frame", nil, UIParent))
        ns.Widgets.TipOwner(loose, "ANCHOR_TOP")
        assert.are.equal("ANCHOR_TOP", tip.owner.anchor)
    end)

    it("finds the window: the last parent under UIParent", function()
        local win, b = window("TOPLEFT", 100, -100)
        assert.are.equal(win, ns.TipPlace.WindowOf(b))
        assert.are.equal(win, ns.TipPlace.WindowOf(win))
    end)
end)

describe("Tooltips at mouse (SDD 151)", function()
    it("follow the cursor, right of it", function()
        local _, ns, tip = load()
        ns.db.settings.tipPlace = "mouse"
        local _, b = window("TOPLEFT", 100, -100)
        ns.Widgets.TipOwner(b, "ANCHOR_TOP")
        assert.are.equal("ANCHOR_CURSOR_RIGHT", tip.owner.anchor)
        assert.are.equal(b, tip.owner.owner)
        assert.is_true(tip.owner.x > 0)
    end)
end)

describe("Free floating tooltips and the placer (SDD 151)", function()
    local ns, tip
    before_each(function()
        local _
        _, ns, tip = load()
        ns.db.settings.tipPlace = "free"
    end)

    it("the corner nearest the box, its offsets from that corner (pure)", function()
        local S = ns.TipPlace.SpotOf
        assert.are.same({ point = "BOTTOMLEFT", x = 10, y = 20 }, S(10, 20, 260, 112, 1920, 1080))
        assert.are.same({ point = "TOPRIGHT", x = -30, y = -40 }, S(1640, 948, 1890, 1040, 1920, 1080))
        assert.are.same({ point = "TOPLEFT", x = 100, y = -80 }, S(100, 908, 350, 1000, 1920, 1080))
        assert.are.same({ point = "BOTTOMRIGHT", x = -100, y = 120 }, S(1570, 120, 1820, 212, 1920, 1080))
    end)

    it("shows at the default place until one is set, then at that one, the same corner", function()
        local _, b = window("TOPLEFT", 100, -100)
        ns.Widgets.TipOwner(b, "ANCHOR_RIGHT")
        assert.are.equal("ANCHOR_NONE", tip.owner.anchor)
        assert.are.same({ "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -100, 120 }, { tip:GetPoint(1) })
        ns.db.settings.tipSpot = { point = "TOPLEFT", x = 50, y = -60 }
        ns.Widgets.TipOwner(b, "ANCHOR_RIGHT")
        assert.are.equal(1, tip:GetNumPoints())
        assert.is_true(near(tip:GetLeft(), 50) and near(tip:GetTop(), 1080 - 60))
    end)

    it("the placer shows at the place, saves where it is dragged, and opens there again", function()
        local f = ns.TipPlace.Open()
        assert.is_true(f:IsShown())
        assert.is_true(near(f:GetRight(), 1920 - 100) and near(f:GetBottom(), 120))
        -- Dragged to the top left part of the screen.
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 200, 900)
        f.scripts.OnDragStop(f)
        assert.are.same({ point = "TOPLEFT", x = 200, y = -180 }, ns.db.settings.tipSpot)
        f.done:Click()
        assert.is_false(f:IsShown())
        assert.are.same({ point = "TOPLEFT", x = 200, y = -180 }, ns.db.settings.tipSpot)
        -- The tooltip shows where the placer was.
        local _, b = window("TOPLEFT", 100, -100)
        ns.Widgets.TipOwner(b)
        assert.is_true(near(tip:GetLeft(), 200) and near(tip:GetTop(), 900))
        -- Opened again: where it was left.
        ns.TipPlace.Open()
        assert.is_true(near(f:GetLeft(), 200) and near(f:GetTop(), 900))
        assert.are.same({ "TOPLEFT", UIParent, "TOPLEFT", 200, -180 }, { f:GetPoint(1) })
    end)

    it("a wrong saved place falls back to the default one", function()
        ns.db.settings.tipSpot = { point = "TOPLEFT" }
        assert.are.equal(ns.TipPlace.DEFAULT_SPOT, ns.TipPlace.Spot())
    end)
end)

describe("Options, Windows tab: Tooltips show (SDD 151)", function()
    it("one choice of three; Set place only for Free floating, and picking it opens the placer", function()
        local _, ns = load()
        ns.Options.Open()
        local win = _G.SalvagerOptionsFrame
        win.tabs.windows:Click()
        local drop, set = win.tipsDrop, win.tipPlaceButton
        assert.is_true(drop.single)
        local names = {}
        for _, m in ipairs(ns.TipPlace.MODES) do names[#names + 1] = m[2] end
        assert.are.same({ "Window edge", "Free floating", "At mouse" }, names)
        assert.is_false(set:IsVisible())
        drop.checks[2]:Click()
        assert.are.equal("free", ns.db.settings.tipPlace)
        assert.is_true(ns.TipPlace.Frame():IsShown())
        assert.is_true(set:IsVisible())
        ns.TipPlace.Frame():Hide()
        set:Click()
        assert.is_true(ns.TipPlace.Frame():IsShown())
        drop.checks[3]:Click()
        assert.are.equal("mouse", ns.db.settings.tipPlace)
        assert.is_false(set:IsVisible())
        drop.checks[1]:Click()
        assert.are.equal("edge", ns.db.settings.tipPlace)
    end)
end)

describe("Every tooltip of the addon goes through Widgets.TipOwner (SDD 151)", function()
    it("no GameTooltip:SetOwner outside TipPlace.lua", function()
        local stray, files = {}, 0
        for line in io.lines("Salvager/Salvager.toc") do
            local file = line:match("^([%w_]+)%.lua$")
            if file then
                files = files + 1
                local n = 0
                for text in io.lines("Salvager/" .. file .. ".lua") do
                    n = n + 1
                    local code = text:gsub("%-%-.*$", "")
                    if code:find("SetOwner") and (file ~= "TipPlace" or code:find("GameTooltip")) then
                        stray[#stray + 1] = file .. ".lua:" .. n
                    end
                end
            end
        end
        assert.is_true(files > 40)
        assert.are.same({}, stray)
    end)
end)
