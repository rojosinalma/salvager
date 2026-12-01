-- Every value says what it is (the user, 2026-12-01: "No value, doesn't matter if it's a price or WHATEVER IT IS, IN
-- ANY WINDOW, MUST say whether it's an average or a calculated product in its title to not give the impression that
-- this is factual data"; UI.md Words 2). Two gates:
--   1. every table column declares `kind` (raw | average | estimate | calculated); a non-raw one has a word of its
--      kind in its title and a `formula` its hover shows (Widgets.KindProblem; the self-check logs a miss, so the
--      window walks of tight_spec and the sim fail on it too);
--   2. every money text (ns.Money, ns.MoneyColumn) declares its kind as its last argument ("column": a table cell, its
--      column declares it); a non-raw one has a word of its kind in a text on its line or the 3 lines before.
local wow = require("spec.wow")

local KINDS = { raw = true, average = true, estimate = true, calculated = true, column = true }

-- The source files of the addon, in the .toc's order.
local function files()
    local out = {}
    for line in io.lines("Salvager/Salvager.toc") do
        local name = line:match("^([%w_]+)%.lua%s*$")
        if name then out[#out + 1] = name end
    end
    return out
end

-- The arguments of the call whose "(" is at `open` in `src`: their texts, split at top-level commas; and where it ends.
local function callArgs(src, open)
    local depth, i, start, args = 0, open, open + 1, {}
    while i <= #src do
        local ch = src:sub(i, i)
        if ch == '"' or ch == "'" then
            local j = i + 1
            while j <= #src do
                local c = src:sub(j, j)
                if c == "\\" then j = j + 1 elseif c == ch then break end
                j = j + 1
            end
            i = j
        elseif ch == "(" or ch == "{" or ch == "[" then depth = depth + 1
        elseif ch == ")" or ch == "}" or ch == "]" then
            depth = depth - 1
            if depth == 0 then args[#args + 1] = src:sub(start, i - 1) return args, i end
        elseif ch == "," and depth == 1 then
            args[#args + 1] = src:sub(start, i - 1)
            start = i + 1
        end
        i = i + 1
    end
    return args, #src
end

-- The string literals of a piece of code, joined.
local function literals(code)
    local out = {}
    for _, s in code:gmatch("([\"'])(.-)%1") do out[#out + 1] = s end
    return table.concat(out, " ")
end

--- Every money text of the addon that does not say what it is: "File.lua:line: why".
local function moneyProblems(W)
    local out = {}
    for _, file in ipairs(files()) do
        local fh = io.open("Salvager/" .. file .. ".lua")
        if fh then
            local src = fh:read("*a")
            fh:close()
            -- (Comments out, so a commented call or word does not count; strings keep their length.)
            local code = src:gsub("%-%-%[%[.-%]%]", function(c) return (c:gsub("[^\n]", " ")) end)
                :gsub("%-%-[^\n]*", function(c) return (" "):rep(#c) end)
            local lineStarts = { 1 }
            for pos in code:gmatch("()\n") do lineStarts[#lineStarts + 1] = pos + 1 end
            local function lineOf(pos)
                local n = 1
                while lineStarts[n + 1] and lineStarts[n + 1] <= pos do n = n + 1 end
                return n
            end
            for pos, name in code:gmatch("()ns%.(Money%a*)%f[^%w_]") do
                if name == "Money" or name == "MoneyColumn" then
                    local after = code:sub(pos + 3 + #name):match("^%s*()")
                    local open = pos + 3 + #name + after - 1
                    local line = lineOf(pos)
                    local where = file .. ".lua:" .. line .. ": "
                    if code:sub(open, open) ~= "(" then
                        out[#out + 1] = where .. "ns." .. name .. " passed on: wrap it in a call with its kind"
                    elseif not code:sub(pos - 9, pos - 1):find("function%s*$") then
                        local args, close = callArgs(code, open)
                        local last = args[#args] and args[#args]:match("^%s*[\"'](%a+)[\"']%s*$")
                        if #args < 2 or not last then
                            out[#out + 1] = where .. "no kind"
                        elseif not KINDS[last] then
                            out[#out + 1] = where .. "unknown kind " .. last
                        elseif last ~= "raw" and last ~= "column" then
                            local from = lineStarts[math.max(1, line - 3)]
                            local stop = code:find("\n", close) or #code
                            local near = literals(code:sub(from, stop))
                            if not W.HasKindWord(near, last) then
                                out[#out + 1] = string.format("%s%s, no %s in its label", where, last,
                                    table.concat(W.VALUE_WORDS[last], "/"))
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

describe("Value kinds (UI.md Words 2)", function()
    local ns, W

    setup(function()
        wow.install({ layout = true })
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        W = ns.Widgets
    end)

    it("knows a column without its kind, a non-raw one without its word or its formula", function()
        assert.is_truthy(W.KindProblem({ "Price each", 80 }):find("no kind", 1, true))
        assert.is_truthy(W.KindProblem({ "Price each", 80, kind = "average", formula = "x" }):find("lacks", 1, true))
        assert.is_truthy(W.KindProblem({ "Average price each", 80, kind = "average" }):find("no formula", 1, true))
        assert.is_truthy(W.KindProblem({ "Price", 80, kind = "guess" }):find("unknown kind", 1, true))
        assert.is_nil(W.KindProblem({ "Average price each", 80, kind = "average", formula = "sum / units" }))
        assert.is_nil(W.KindProblem({ "Cheapest at", 80, kind = "raw" }))
        assert.is_nil(W.KindProblem({ "Expected profit (EP)", 80, kind = "estimate", formula = "EDV - PP" }))
        -- (Whole words: "Netherweave" is no "net", "Rated" no "rate".)
        assert.is_false(W.HasKindWord("Netherweave cost", "calculated"))
        assert.is_true(W.HasKindWord("Calculated break-even", "calculated"))
    end)

    it("shows a non-raw column's formula last in its title's help", function()
        local help = W.ColumnHelp({ "Average price each", 80, kind = "average", formula = "the cheapest 20 units / 20",
            help = { "Average price each", "What one costs." } })
        assert.are.equal("Average price each", help[1])
        local last = help[#help]
        assert.are.equal("How it is made: the cheapest 20 units / 20", type(last) == "function" and last() or last)
    end)

    it("logs a column that does not say what it is (the self-check, so the window walks fail on it)", function()
        local f = CreateFrame("Frame", "SalvagerKindTest", UIParent)
        f:SetSize(400, 200)
        f.layoutName = "kindtest"
        local list = W.List(f, {})
        list:SetAllPoints(f)
        list:SetColumns({ { "Gear", 100, kind = "raw" }, { "Price each", 80 } }, nil)
        list:SetSource(0, function() return nil end)
        list:Refresh()
        f:Show()
        local problems = W.CheckLayout(f, { list }, "v") or {}
        assert.is_truthy(table.concat(problems, "; "):find("value kind: Price each: no kind", 1, true),
            table.concat(problems, "; "))
    end)

    it("finds every money text without its kind, and a non-raw one without its word", function()
        assert.are.equal("", table.concat(moneyProblems(W), "\n"))
    end)

    it("declares a kind on every column of every table definition the addon keeps", function()
        local bad = {}
        local function scan(where, cols)
            for _, c in ipairs(cols or {}) do
                if type(c) == "table" and type(c[1]) == "string" then
                    local p = W.KindProblem(c)
                    if p then bad[#bad + 1] = where .. ": " .. p end
                end
            end
        end
        scan("Materials", ns.Materials.COLUMNS)
        for _, v in pairs(ns.UI.VIEWS) do scan("main " .. tostring(v.id), ns.UI.ViewDefs and ns.UI.ViewDefs(v)) end
        assert.are.equal("", table.concat(bad, "\n"))
    end)

    it("Materials: Cheapest at (the lowest listing not yours) before Average Price Each", function()
        local cols = ns.Materials.COLUMNS
        assert.are.equal("Cheapest at", cols[2][1])
        assert.are.equal("raw", cols[2].kind)
        assert.are.equal("Average Price Each", cols[3][1])
        assert.are.equal("average", cols[3].kind)
        local DREAM = ns.Data.DUST.dream
        ns.db.settings.materialsDataOnly = false
        ns.db.prices[DREAM] = { p = 1200, lo = 1100, units = 20, t = time() - 60 }
        local row
        for _, r in ipairs(ns.Materials.Rows()) do if r.itemID == DREAM then row = r end end
        local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        assert.are.equal(plain(ns.Money(1100, "raw")), plain(row.cells[2]))
        assert.are.equal(plain(ns.Money(1200, "raw")), plain(row.cells[3]))
        assert.are.same({ 1100, 1200 }, { row.sort[2], row.sort[3] })
        -- The main window's Materials tab: the same titles.
        assert.are.same({ "Cheapest at", "Average Price Each" }, { ns.UI.VIEWS.materials.header[2],
            ns.UI.VIEWS.materials.header[3] })
    end)
end)
