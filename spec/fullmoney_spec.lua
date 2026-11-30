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
