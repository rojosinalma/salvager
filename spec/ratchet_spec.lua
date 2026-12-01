-- The ratchet works (SDD 121, 158): a column made wider on purpose is found and reported, never a gate; a cut text
-- fails the check; the baseline takes the new widths, and a gating number only gets better unless a looser one is
-- allowed with a reason.
local wow = require("spec.wow")
local check = require("spec.layoutcheck")
local R = dofile("scripts/ratchet.lua")

local function materials()
    local env = wow.install({ layout = true })
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    wow.fire(ns, "AUCTION_HOUSE_SHOW")
    for _, m in ipairs(ns.Data.MATERIALS) do
        env.items[m.id] = { name = m.name, quality = 1, ilvl = 1, classID = 7 }
        ns.db.prices[m.id] = { p = 509, lo = 509, t = env.clock - 60 }
    end
    ns.db.settings.materialsDataOnly = false
    ns.Materials.PopOut()
    return ns, _G.SalvagerMaterialsFrame
end

local function numbers(ns, win)
    local m = check.measure(win, ns)
    local _, gap = check.badGaps(m)
    return { ["layout-typical"] = { ["materials/-/default"] = { width = math.floor(m.width + 0.5),
        gap = math.floor(gap + 0.5), cut = 0, overlap = 0 } } }
end

describe("The ratchet (scripts/ratchet.lua, SDD 121)", function()
    local base, wider

    it("finds a column made wider on purpose", function()
        local ns, win = materials()
        base = numbers(ns, win)
        assert.are.same({}, (R.compare(base, base)))
        -- The bug the ratchet is for: a column wider than its text (here the fourth, Age, 40 px too wide).
        local real = ns.Widgets.FitColumns
        ns.Widgets.FitColumns = function(...)
            local need = real(...)
            if need and need[4] then need[4] = need[4] + 40 end
            return need
        end
        ns.Materials.Refresh()
        wider = numbers(ns, win)
        ns.Widgets.FitColumns = real
        local worse, _, changed = R.compare(base, wider)
        assert.are.same({}, worse)
        local fields = {}
        for _, w in ipairs(changed) do fields[w[3]] = w[5] - w[4] end
        assert.is_true((fields.width or 0) > 1, R.report(changed, {}))
    end)

    it("reports a wider column and passes; fails on a cut text and says what got worse", function()
        os.execute("mkdir -p .ratchet/test/now")
        R.write(".ratchet/test/base.json", base)
        R.write(".ratchet/test/now/layout-typical.json", wider["layout-typical"])
        local cmd = "RATCHET_BASE=.ratchet/test/base.json RATCHET_DIR=.ratchet/test/now lua scripts/ratchet.lua check"
        local function run()
            local code = os.execute(cmd .. " > .ratchet/test/out.txt 2>&1")
            local f = io.open(".ratchet/test/out.txt")
            local out = f:read("*a")
            f:close()
            return code, out
        end
        local code, out = run()
        assert.are.equal(0, code, out)
        assert.is_truthy(out:find("ratchet-summary changed=width1", 1, true), out)
        local f = io.open(".ratchet/test/now/ratchet-report.txt")
        local rep = f:read("*a")
        f:close()
        assert.is_truthy(rep:find("materials/-/default", 1, true), rep)
        -- A cut text is a gate.
        local cut = { ["materials/-/default"] = { width = wider["layout-typical"]["materials/-/default"].width, gap = 0,
            cut = 1, overlap = 0 } }
        R.write(".ratchet/test/now/layout-typical.json", cut)
        code, out = run()
        assert.are_not.equal(0, code)
        assert.is_truthy(out:find("materials/-/default", 1, true), out)
        assert.is_truthy(out:find("cut", 1, true), out)
        -- The same numbers again pass, with nothing to report.
        R.write(".ratchet/test/now/layout-typical.json", base["layout-typical"])
        code, out = run()
        assert.are.equal(0, code, out)
        assert.is_truthy(out:find("ratchet-summary changed=none", 1, true), out)
    end)

    it("takes the new widths; a gating number only better, a looser one only when allowed, with its reason", function()
        local key = "materials/-/default"
        local out, changes = R.tighten(base, wider)
        assert.are.equal(wider["layout-typical"][key].width, out["layout-typical"][key].width)
        assert.is_truthy(changes[1]:find("changed", 1, true))
        local cut = { ["layout-typical"] = { [key] = { width = 100, gap = 0, cut = 2, overlap = 0 } } }
        out = R.tighten(base, cut)
        assert.are.equal(0, out["layout-typical"][key].cut)
        local took
        out, changes, took = R.tighten(base, cut, { "^layout%-typical:materials/.*:cut" }, "a cut on purpose", "2026-11-28")
        assert.is_truthy(changes[1]:find("LOOSER", 1, true) or changes[2]:find("LOOSER", 1, true))
        assert.are.equal(2, out["layout-typical"][key].cut)
        assert.is_true(#took > 0)
        assert.is_truthy(out.reasons[#out.reasons]:find("a cut on purpose", 1, true))
        -- A key no longer measured leaves the baseline.
        out = R.tighten(base, { ["layout-typical"] = {} })
        assert.is_nil(out["layout-typical"][key])
        -- Timings: reported only when over 1.5 times the baseline AND over it by the noise band (10 ms); never a gate;
        local function changed(b, n) return #select(3, R.compare({ perf = { x = b } }, { perf = { x = n } })) end
        assert.are.equal(0, changed(10, 14.9))
        assert.are.equal(0, changed(10, 19.9))   -- 2x, but within 10 ms
        assert.are.equal(1, changed(10, 20.1))
        assert.are.equal(1, changed(40, 60.1))   -- 1.5x and 20 ms over
        assert.are.same({}, (R.compare({ perf = { x = 10 } }, { perf = { x = 99 } })))
        -- the baseline takes a new timing past that noise only, so a run's jitter does not move the file.
        assert.are.equal(10, R.tighten({ perf = { x = 10 } }, { perf = { x = 9 } }).perf.x)
        assert.are.equal(99, R.tighten({ perf = { x = 10 } }, { perf = { x = 99 } }).perf.x)
        -- The suite: fewer specs or a luacheck warning is worse (a gate).
        assert.are.equal(2, #R.compare({ suite = { all = { specs = 300, luacheck = 0 } } },
            { suite = { all = { specs = 299, luacheck = 1 } } }))
    end)

    it("merges the sets of the test jobs, key by key", function()
        os.execute("rm -rf .ratchet/test/jobs .ratchet/test/merged && mkdir -p .ratchet/test/jobs/a/.ratchet "
            .. ".ratchet/test/jobs/b/.ratchet .ratchet/test/merged")
        R.write(".ratchet/test/jobs/a/.ratchet/layout-typical.json", { x = { width = 1 } })
        R.write(".ratchet/test/jobs/b/.ratchet/layout-typical.json", { y = { width = 2 } })
        R.write(".ratchet/test/jobs/b/.ratchet/perf.json", { t = 3 })
        R.write(".ratchet/test/merged/layout-empty.json", { stale = { width = 1 } })
        local counts = R.merge(".ratchet/test/jobs", ".ratchet/test/merged")
        assert.are.same({ ["layout-typical"] = 2, perf = 1 }, counts)
        assert.are.same({ x = { width = 1 }, y = { width = 2 } }, R.read(".ratchet/test/merged/layout-typical.json"))
        assert.is_nil(R.read(".ratchet/test/merged/layout-empty.json"))
    end)
end)
