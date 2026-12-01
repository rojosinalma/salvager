-- Every shown time follows the Times option (0.4.32): the Charts' Time of day view (its Lowest at / Highest at, the
-- hour axis and its hover), the Reports' Active hours, and a change of the game clock redraws the windows.
local wow = require("spec.wow")

local T = 1700000000          -- 2023-11-14 22:13:20 UTC
local H = 3600

describe("Times follow the option everywhere (0.4.32)", function()
    local env, ns
    before_each(function()
        env = wow.install()
        env.clock = T
        local c = os.date("!*t", T + H)              -- the realm runs on UTC+1
        _G.C_DateAndTime = { GetCurrentCalendarTime = function()
            return { year = c.year, month = c.month, monthDay = c.day, hour = c.hour, minute = c.min }
        end }
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        wow.fire(ns, "PLAYER_ENTERING_WORLD", false, false)
        env.cvars.timeMgrUseLocalTime = false        -- the game clock shows the realm's time
    end)
    after_each(function() _G.C_DateAndTime = nil end)

    local MAT = 11083
    -- Prices at 22:13 UTC (23:13 on the realm) and 02:13 UTC (03:13): low late, high early.
    local function prices()
        ns.History.Add(ns.db.history, MAT, T - 24 * H, 500, 500, 10)
        ns.History.Add(ns.db.history, MAT, T - 20 * H, 900, 900, 10)
    end

    it("the Charts' Time of day: Lowest at / Highest at, the axis and the hover in 24 or 12 hours", function()
        prices()
        ns.Market.range = "all"
        local chart, _, text = ns.Market.VIEWS.hour.Chart(MAT)
        assert.is_truthy(text:find("Lowest avg at|r 23:00", 1, true), text)
        assert.is_truthy(text:find("Highest avg at|r 03:00", 1, true), text)
        assert.are.equal("03:00", chart.xTicks[4][2])
        assert.are.equal("21:00", chart.xTicks[22][2])
        assert.are.equal("23:00", chart.xFormat(23))                 -- the hover and the axis ends
        env.cvars.timeMgrUseMilitaryTime = false                     -- the game clock: 12 hours
        chart, _, text = ns.Market.VIEWS.hour.Chart(MAT)
        assert.is_truthy(text:find("Lowest avg at|r 11 PM", 1, true), text)
        assert.is_truthy(text:find("Highest avg at|r 3 AM", 1, true), text)
        assert.are.same({ "12 AM", "3 AM", "12 PM", "9 PM" },
            { chart.xTicks[1][2], chart.xTicks[4][2], chart.xTicks[13][2], chart.xTicks[22][2] })
        assert.are.equal("11 PM", chart.xFormat(23))
        -- Local time on the option: 24 hours, the computer's hours.
        ns.db.settings.timeZone = "local"
        chart, _, text = ns.Market.VIEWS.hour.Chart(MAT)
        local lowH = tonumber(os.date("%H", T - 24 * H))
        assert.is_truthy(text:find(string.format("Lowest avg at|r %02d:00", lowH), 1, true), text)
        assert.are.equal("00:00", chart.xTicks[1][2])
    end)

    it("the Reports' Active hours of a competitor", function()
        local CS = ns.db.competition
        CS.events = CS.events or {}
        CS.events[#CS.events + 1] = { t = T, id = MAT, p = 90, my = 100, g = 10, q = 1, u = 1, o = "Bob" }
        ns.Reports.range = "all"
        local function hours()
            for _, r in ipairs(ns.Reports.CompetitorRows()) do
                if r.cells and r.cells[1] == "Bob" then return r.cells[10] end
            end
        end
        assert.are.equal("23:00", hours())
        env.cvars.timeMgrUseMilitaryTime = false
        assert.are.equal("11 PM", hours())
    end)

    it("a change of the game clock draws the windows again while the times follow it", function()
        local drawn = 0
        ns.On("SALVAGER_SETTINGS", function() drawn = drawn + 1 end)
        wow.fire(ns, "CVAR_UPDATE", "timeMgrUseMilitaryTime", "0")
        wow.fire(ns, "CVAR_UPDATE", "timeMgrUseLocalTime", "1")
        assert.are.equal(2, drawn)
        wow.fire(ns, "CVAR_UPDATE", "autoLootDefault", "1")          -- another setting: nothing
        assert.are.equal(2, drawn)
        ns.db.settings.timeZone = "server"                            -- the times do not follow the game clock
        wow.fire(ns, "CVAR_UPDATE", "timeMgrUseMilitaryTime", "1")
        assert.are.equal(2, drawn)
    end)
end)
