local wow = require("spec.wow")

-- Every dropdown's list opens inside its window (SDD 142b): from the field's left end where there is room, else
-- leftwards from its right end (a dropdown at a row's right end, its list wider than the field).
describe("A dropdown's list stays inside its window (SDD 142b)", function()
    local ns, win

    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        win = CreateFrame("Frame", nil, UIParent)
        win:SetSize(300, 200)
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
    end)

    local LONG = { { 1, "A choice with a long name, wider than the field" }, { 2, "Short" } }

    local function dropdown(point, x)
        local value = 2
        local d = ns.Widgets.Dropdown(win, 80, LONG, function(v) return v == value end, function(v) value = v end,
            nil, "Test", nil, true)
        d:SetPoint(point, win, point, x, -10)
        d:Update()
        return d
    end

    local function open(d)
        d.scripts.OnClick(d)
        assert.is_true(d.list:IsShown())
        assert.is_true(d.list:GetWidth() > d:GetWidth())
    end

    it("at a row's right end: opens leftwards, inside the window", function()
        local d = dropdown("TOPRIGHT", -10)
        open(d)
        assert.is_true(d.list:GetRight() <= win:GetRight() + 0.5, d.list:GetRight() .. " > " .. win:GetRight())
        assert.is_true(d.list:GetLeft() >= win:GetLeft() - 0.5)
        assert.is_true(math.abs(d.list:GetRight() - d:GetRight()) < 0.5)
        d:Close()
    end)

    it("at a row's left end: opens from the field's left end", function()
        local d = dropdown("TOPLEFT", 10)
        open(d)
        assert.is_true(math.abs(d.list:GetLeft() - d:GetLeft()) < 0.5)
        d:Close()
    end)

    it("the Ledger's Show list too, with no fix of its own", function()
        local src = io.open("Salvager/LedgerWindow.lua"):read("*a")
        assert.is_nil(src:find("show.list:SetPoint", 1, true))
    end)
end)
