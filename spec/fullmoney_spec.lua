-- Money in full everywhere (the user, 2026-11-30: "Every price, everywhere, should be complete, gold silver and
-- copper"): the one formatter, the check the window walks use (spec/moneycheck.lua, in fit_spec and tight_spec), and
-- no money text built anywhere else.
local helper = require("spec.helper")
local moneycheck = require("spec.moneycheck")

describe("Money in full", function()
    local Util
    before_each(function() Util = helper.load().Util end)

    it("shows every coin from the largest one down, with icons and letters alike, never rounded", function()
        for _, c in ipairs({ 0, 1, 99, 100, 101, 9999, 10000, 10001, 999999, 1000000, 123456789, 2147483647, -1,
            -10000, -123456789 }) do
            local letters, icons = Util.FormatMoney(c), Util.FormatMoney(c, true)
            assert.are.equal(letters, Util.PlainMoney(icons))
            assert.are.same({}, moneycheck.incomplete(icons, Util.COIN), icons)
            -- Exact: the text reads back as the amount.
            assert.are.equal(c, (letters:sub(1, 1) == "-" and -1 or 1) * Util.ParseMoney((letters:gsub("^%-", ""))))
            local g = math.floor(math.abs(c) / 10000)
            if g > 0 then assert.is_truthy(letters:find("^%-?%d+g %d%ds %d%dc$"), letters) end
        end
    end)

    it("finds a money text without its copper, and passes full ones", function()
        local C = Util.COIN
        local function bad(t) return #moneycheck.incomplete(t, C) end
        assert.are.equal(1, bad("12" .. C.g .. " 34" .. C.s))
        assert.are.equal(1, bad("|cffffffff5" .. C.s .. "|r"))
        assert.are.equal(1, bad("+3" .. C.g))
        assert.are.equal(0, bad("12" .. C.g .. " 34" .. C.s .. " 05" .. C.c .. " - 7" .. C.c))
        assert.are.equal(0, bad("|cff40ff40+1" .. C.s .. " 00" .. C.c .. "|r of profit"))
        assert.are.equal(0, bad("no money here, 15s ago"))
    end)

    it("is built by Util.FormatMoney only: no other file makes coin texts", function()
        local found = {}
        local files = {}
        for line in io.lines("Salvager/Salvager.toc") do
            local name = line:match("^([%w_]+)%.lua%s*$")
            if name then files[#files + 1] = name end
        end
        assert.is_true(#files > 40)
        for _, file in ipairs(files) do
          if file ~= "Util" then   -- (the formatter itself)
            local f = io.open("Salvager/" .. file .. ".lua")
            if f then
                local n = 0
                for line in f:lines() do
                    n = n + 1
                    local code = line:gsub("%-%-.*$", "")
                    -- (A coin texture, as Widgets.Money's beside its input boxes, is no text.)
                    local icon = code:find("MoneyFrame", 1, true) and not code:find(":SetTexture(", 1, true)
                    if icon or code:find("COIN%.") or code:find("GetCoinTextureString") or code:find("GetMoneyString")
                        or code:find("GetCoinText") then
                        found[#found + 1] = file .. ".lua:" .. n .. ": " .. line
                    end
                end
                f:close()
            end
          end
        end
        assert.are.equal("", table.concat(found, "\n"))
    end)
end)

describe("A cell of parts (low - avg - high) on more lines where its table does not fit", function()
    local wow = require("spec.wow")
    local ns
    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    it("packs whole parts into lines, never splits an amount, and keeps a text that fits on one line", function()
        local W, M = ns.Widgets, ns.Money
        local sep = "|cff808080 - |r"
        local text = M(123456789) .. sep .. M(234567890) .. sep .. M(345678901)
        local one = W.TextWidth(text, W.CELL_FONT)
        assert.are.equal(text, W.PackParts(text, one + 1, W.CELL_FONT))
        local widest = W.WidestPart(1, function() return text, W.CELL_FONT end)
        local packed = W.PackParts(text, widest, W.CELL_FONT)
        local lines = {}
        for line in (packed .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
        assert.are.equal(3, #lines)
        assert.are.equal(M(123456789) .. "|cff808080 -|r", lines[1])
        assert.are.equal(M(345678901), lines[3])
        for _, line in ipairs(lines) do assert.is_true(W.TextWidth(line, W.CELL_FONT) <= widest + 0.5) end
        -- Two parts fit a line: "low - avg -" then "high".
        local two = W.TextWidth(M(123456789) .. sep .. M(234567890) .. "|cff808080 -|r", W.CELL_FONT)
        local _, n = W.PackParts(text, two, W.CELL_FONT):gsub("\n", "")
        assert.are.equal(1, n)
        assert.are.equal("plain", W.PackParts("plain", 10, W.CELL_FONT))
    end)
end)

