-- Every money text in full (the user, 2026-11-30: "every price, everywhere, complete: gold, silver and copper"):
-- records each text the addon draws (font strings, buttons, tooltip lines, chat lines) while a spec walks its windows,
-- and lists each one with a coin icon that is not part of a full amount: gold icon -> " 00<silver> 00<copper>"
-- after it, silver icon -> " 00<copper>" after it.
local wow = require("spec.wow")

local M = {}

local function esc(s) return (s:gsub("%p", "%%%0")) end

--- The money parts of `text` that are not in full ("12g 34s" without its copper), as plain text; {} when none.
function M.incomplete(text, coin)
    local out = {}
    if type(text) ~= "string" then return out end
    local G, S, C = esc(coin.g), esc(coin.s), esc(coin.c)
    -- Take out every full amount, then any coin icon left is a cut one.
    local rest = text:gsub("%d+" .. G .. " %d%d" .. S .. " %d%d" .. C, "#"):gsub("%d+" .. S .. " %d%d" .. C, "#")
        :gsub("%d+" .. C, "#")
    rest = rest:gsub("|TInterface\\MoneyFrame\\UI%-(%a)%a+Icon[^|]*|t", function(k) return "\1" .. k:lower() end)
    for bad in rest:gmatch("%d+\1%a[%d \1gsc]*") do
        out[#out + 1] = (bad:gsub("\1", ""):gsub("%s+$", ""))
    end
    return out
end

--- Starts recording. Returns a function that stops it and returns the problems ("text: part"), at most `max`.
function M.watch(ns, env, max)
    local coin = ns.Util.COIN
    local seen, problems = {}, {}
    local function see(text)
        if type(text) ~= "string" or seen[text] or not text:find("MoneyFrame", 1, true) then return end
        seen[text] = true
        for _, part in ipairs(M.incomplete(text, coin)) do
            if #problems < (max or 20) then
                problems[#problems + 1] = ns.Util.PlainMoney(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                    .. "  <- " .. part
            end
        end
    end
    local methods = getmetatable(wow.widget("FontString")).__index
    local saved = {}
    for _, name in ipairs({ "SetText", "AddLine", "AddDoubleLine", "SetFormattedText" }) do
        saved[name] = rawget(methods, name)
        local before = saved[name]
        methods[name] = function(self, a, b, ...)
            see(a)
            if name == "AddDoubleLine" then see(b) end
            if before then return before(self, a, b, ...) end
        end
    end
    local chatBefore = #(env.chat or {})
    return function()
        for name, fn in pairs(saved) do methods[name] = fn end
        for i = chatBefore + 1, #(env.chat or {}) do see(env.chat[i]) end
        return problems
    end
end

--- Hovers every row on show of the window's tables (their tooltips draw their money), then leaves it.
function M.hover(win)
    local function walk(x)
        if not x:IsVisible() then return end
        local rows = rawget(x, "rows")
        if type(rows) == "table" and rawget(x, "headers") then
            for _, row in ipairs(rows) do
                local enter, leave = row.scripts and row.scripts.OnEnter, row.scripts and row.scripts.OnLeave
                if row:IsVisible() and enter then
                    pcall(enter, row)
                    if leave then pcall(leave, row) end
                end
            end
        end
        for _, c in ipairs(rawget(x, "_children") or {}) do walk(c) end
    end
    walk(win)
end

return M
