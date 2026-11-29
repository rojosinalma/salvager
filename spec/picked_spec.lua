-- A picked row (the Charts' picked one, the Disenchant panel's next piece) has the band only: it is no heading, so a
-- sort moves it with the others, and a click on a row never re-sorts the list (until SDD 131a: the picked row was a `group`
-- row, which the sort keeps in place, so the rows around it sorted in runs before and after it). SDD 131a.
local wow = require("spec.wow")

describe("Picked rows", function()
    local env, ns

    setup(function()
        env = wow.install()
        ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
    end)

    it("sort with the other rows; headings and totals stay in place", function()
        local W = ns.Widgets
        local rows = {
            { cells = { "c", "3" } }, { cells = { "a", "1" }, picked = true }, { cells = { "b", "2" } },
            { cells = { "Total", "6" }, rule = "total", bold = true },
        }
        local out = W.SortRows(rows, 2, false)
        assert.are.same({ "a", "b", "c", "Total" }, { out[1].cells[1], out[2].cells[1], out[3].cells[1], out[4].cells[1] })
        out = W.SortRows(rows, 2, true)
        assert.are.same({ "c", "b", "a", "Total" }, { out[1].cells[1], out[2].cells[1], out[3].cells[1], out[4].cells[1] })
        assert.is_falsy(W.FixedRow({ picked = true }))
        assert.is_truthy(W.FixedRow({ group = true }))
        assert.is_falsy(W.FixedRow({ group = true, item = true }))   -- (a competitor that opens: it sorts)
    end)

    it("the Disenchant panel's next piece has the band, not a heading", function()
        local p = { itemID = 6001, link = "[Test Bracers]", each = 500, ev = 600, t = env.clock }
        local top = ns.DisenchantPanel.Rows({ { p = p, link = p.link }, { p = p, link = p.link } },
            { done = {}, mail = {} })
        -- (Under the heading of their name since 0.4.14: the heading, then the two pieces.)
        assert.is_true(top[1].group and top[1].item)
        assert.is_falsy(top[1].picked)
        assert.is_true(top[2].picked)
        assert.is_falsy(top[2].group)
        assert.is_falsy(top[3].picked)
    end)

    it("the Charts' picked row: a click never changes the order, in every view and sort", function()
        -- Six materials, their prices and changes in another order than the materials' own, so a row kept in place
        -- splits the others into runs that each sort alone.
        local PRICE = { 700, 200, 900, 100, 500, 300 }
        for k = 1, 6 do
            local id = ns.Data.MATERIALS[k].id
            for i = 1, 30 do
                ns.History.Add(ns.db.history, id, env.clock - i * 3600, PRICE[k] + ((i * k) % 7) * 10, PRICE[k] - 10, 10 + i)
            end
            ns.db.prices[id] = { p = PRICE[k], t = env.clock }
        end
        local M = ns.Market
        local clicks = 0
        for view in pairs(M.VIEWS) do
            M.view = view
            for col = 1, #M.VIEWS[view].columns do
                for _, desc in ipairs({ false, true }) do
                    M.sort[view] = { col = col, desc = desc }
                    local function order()
                        local keys = {}
                        for _, r in ipairs(M.Rows()) do keys[#keys + 1] = tostring(r.key) .. ":" .. tostring(r.cells[1]) end
                        return table.concat(keys, ",")
                    end
                    local before = order()
                    for _, r in ipairs(M.Rows()) do
                        if r.key ~= nil and r.onClick then   -- (a heading's click opens or closes it)
                            r.onClick()
                            clicks = clicks + 1
                            assert.are.equal(before, order(), view .. " sorted by " .. col .. " after a click")
                            local picked = 0
                            for _, x in ipairs(M.Rows()) do if x.picked then picked = picked + 1 end end
                            assert.are.equal(1, picked)
                        end
                    end
                end
            end
            M.sort[view] = nil
        end
        assert.is_true(clicks > 0)
    end)
end)
