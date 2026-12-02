-- Reports, Sales > Auctions (the user, 2026-12-01: "Add a subtab called Auctions before Competition, should list our
-- auctions and their relevant info"): one row per auction of yours, for sale first, then sold, then lost.
local wow = require("spec.wow")

local DUST = 10940   -- Strange Dust

local function plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function load(range, auctionsRange)
    local env = wow.install()
    local now = time()
    _G.SalvagerDB = {
        posted = {
            { auctionID = 1, itemID = DUST, qty = 10, each = 100, t = now - 7200, deposit = 30 },   -- for sale, 4 left
            { auctionID = 2, itemID = DUST, qty = 5, each = 200, t = now - 3600, deposit = 20 },    -- sold (booked)
            { auctionID = 3, itemID = DUST, qty = 2, each = 300, t = now - 1800, deposit = 10, lost = "expired" },
            { auctionID = 4, itemID = DUST, qty = 1, each = 400, t = now - 900, deposit = 5 },      -- gone, not seen
            { auctionID = 5, itemID = DUST, qty = 3, each = 500, t = now - 10 * 86400, deposit = 7 },   -- old, for sale
        },
        listings = { t = now - 60, rows = {
            { auctionID = 1, itemID = DUST, qty = 4, each = 100, left = 3600 },
            { auctionID = 5, itemID = DUST, qty = 3, each = 500, band = 2 },
            { auctionID = 9, itemID = DUST, qty = 7, each = 150, left = 600 },                      -- posted another way
        } },
        ledger = { sales = { { t = now - 600, id = DUST, count = 5, gross = 1000, net = 950, cost = 0, profit = 950,
            untracked = 5, postedAt = now - 3600 } } },
        windows = { reports = { view = "materials", salesTab = "auctions", range = range or "24h",
            auctionsRange = auctionsRange or range or "24h" } },
    }
    local ns = wow.loadAddon()
    wow.fire(ns, "ADDON_LOADED", "Salvager")
    ns.Reports.Show()
    return env, ns, now
end

describe("The Reports' Sales > Auctions subtab", function()
    it("is the third subtab, with its own table, search and no Purchases filters", function()
        local _, ns = load()
        local R = ns.Reports
        assert.is_true(R.salesTabs.auctions.selected)
        assert.are.equal("reports.auctions", rawget(R.list, "columnSet"))
        assert.are.equal("sales.auctions", R.SearchKey())
        assert.is_false(R.bars.gearFilters:IsShown())
        local titles = {}
        for _, c in ipairs(R.COLUMNS.auctions) do titles[#titles + 1] = c[1] end
        assert.are.same({ "Auction", "Units", "Status", "Posted", "Ends", "Price each", "Price total", "Net you get",
            "Deposit", "Cost total", "Calculated profit total" }, titles)
    end)

    it("lists each auction once: for sale first (the newest first), then sold, then lost, the totals first", function()
        local _, ns = load()
        local rows = ns.Reports.AuctionRows()
        local got = {}
        for i, r in ipairs(rows) do got[i] = plain(r.cells[2]) .. " " .. plain(r.cells[3]) end
        assert.are.same({
            "28 ",                -- the totals: 7 + 10 + 3 + 1 + 5 + 2 units
            "7 listed",           -- posted another way: no post time, the last of the ones for sale
            "10 listed, 4 left",
            "3 listed",           -- posted before the period, still for sale: it shows
            "1 ended", "5 sold", "2 expired" }, { got[1], got[4], got[2], got[3], got[5], got[6], got[7] })
        assert.is_true(rows[1].pinned)
        assert.are.equal("Total  6 auctions", plain(rows[1].cells[1]))
        -- Posted another way: no post time, no deposit; its end from the last read.
        assert.are.equal("-", plain(rows[4].cells[4]))
        assert.are.equal("not known", plain(rows[4].cells[9]))
        assert.are.equal("2 h - 12 h", plain(rows[3].cells[5]))
        -- An auction not sold yet: its money values grey (expected), and the hover says so.
        assert.is_truthy(rows[2].cells[8]:find("^|cff808080"))
        assert.is_truthy(rows[2].hover:find("expected", 1, true))
        -- The expired one: no net, its deposit lost.
        assert.are.equal("-", plain(rows[7].cells[8]))
        assert.is_truthy(plain(rows[7].cells[9]):find("^%-"))
        assert.is_truthy(plain(rows[7].cells[11]):find("^%-"))
    end)

    it("follows the period and the search; an empty list says why", function()
        local _, ns, now = load("all")
        assert.are.equal(7, #ns.Reports.AuctionRows())
        -- A past day: only the posts of that day, nothing "for sale now".
        ns.Reports.auctionsRange = "day:" .. ns.Util.FormatDate(now - 10 * 86400)
        local rows = ns.Reports.AuctionRows()
        assert.are.equal(2, #rows)
        assert.are.equal("3", rows[2].cells[2])
        ns.Reports.auctionsRange = "all"
        ns.Reports.search["sales.auctions"] = "zzz"
        rows = ns.Reports.AuctionRows()
        assert.are.equal(1, #rows)
        assert.is_true(rows[1].span)
    end)

    -- Audit finding 3 (the user, 2026-12-02: "Dont estimate, just show dashes"): a sold auction's net, cost and
    -- profit are those booked on its sales; the units still for sale at the average cost now (grey); an ended,
    -- expired or cancelled one has "-" (profit: the deposit lost); the totals sum the same rows.
    it("takes a sold auction's money from its booked sales, dashes where none is known, totals of the same rows", function()
        wow.install()
        local now = time()
        local function sale(count, net, cost, untracked, postedAt)
            local tracked = count - untracked
            local netKnown = math.floor(net * tracked / count + 0.5)
            return { t = now - 300, id = DUST, count = count, gross = net, net = net, cost = cost, untracked = untracked,
                netUntracked = net - netKnown, profit = netKnown - cost, postedAt = postedAt }
        end
        _G.SalvagerDB = {
            posted = {
                { auctionID = 1, itemID = DUST, qty = 10, each = 100, t = now - 7200, deposit = 30 },   -- 6 sold, 4 left
                { auctionID = 2, itemID = DUST, qty = 5, each = 200, t = now - 3600, deposit = 20 },    -- sold
                { auctionID = 3, itemID = DUST, qty = 2, each = 300, t = now - 1800, deposit = 10, lost = "expired" },
                { auctionID = 4, itemID = DUST, qty = 1, each = 400, t = now - 900, deposit = 5 },      -- ended
            },
            listings = { t = now - 60, rows = { { auctionID = 1, itemID = DUST, qty = 4, each = 100, left = 3600 } } },
            ledger = { stock = { [DUST] = { qty = 10, cost = 1000, unknown = 0 } },
                sales = { sale(6, 570, 360, 0, now - 7200), sale(3, 570, 300, 0, now - 3600),
                    sale(2, 380, 0, 2, now - 3600) } },
            windows = { reports = { view = "materials", salesTab = "auctions", auctionsRange = "all" } },
        }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.Reports.Show()
        local function m(c) return plain(ns.MoneyColumn(c, "column")) end
        local rows = ns.Reports.AuctionRows()
        local function money(r) return { plain(r.cells[8]), plain(r.cells[10]), plain(r.cells[11]) } end
        assert.are.same({ "10 listed, 4 left", "1 ended", "5 sold", "2 expired" }, {
            plain(rows[2].cells[2] .. " " .. rows[2].cells[3]), plain(rows[3].cells[2] .. " " .. rows[3].cells[3]),
            plain(rows[4].cells[2] .. " " .. rows[4].cells[3]), plain(rows[5].cells[2] .. " " .. rows[5].cells[3]) })
        -- For sale: its 6 units booked (570 net, 360 cost, 210 profit) plus 4 left at 100 each after the cut (380),
        -- at the average cost now (400): grey, expected.
        assert.are.same({ m(950), m(760), "+" .. m(190) }, money(rows[2]))
        assert.is_truthy(rows[2].cells[10]:find("^|cff808080"))
        assert.is_truthy(rows[2].hover:find("6 of 10 units booked", 1, true))
        -- Ended: nothing known.
        assert.are.same({ "-", "-", "-" }, money(rows[3]))
        -- Sold: its sales as booked, not the average cost now; 2 units with no known cost are in no profit.
        assert.are.same({ m(950), m(300), "+" .. m(270) }, money(rows[4]))
        assert.is_falsy(rows[4].cells[8]:find("^|cff808080"))
        assert.is_truthy(rows[4].hover:find("2 units with no known cost", 1, true))
        -- Expired: no net, no cost, its deposit lost.
        assert.are.same({ "-", "-", m(-10) }, money(rows[5]))
        -- The totals: each column the sum of the same rows.
        assert.are.same({ m(1900), m(1060), "+" .. m(450) }, money(rows[1]))
        assert.is_truthy(rows[1].tip[3]:find("2 of 4 auctions", 1, true))
    end)

    -- The user, 2026-12-02: "Add a period filter to the auctions subtab, default is this session."
    it("has its own Period, This session until another is picked; the other views keep theirs", function()
        local env = wow.install()
        local now = time()
        env.launch = env.clock - 2400   -- (the game client started 40 min ago)
        _G.SalvagerDB = {
            posted = {
                { auctionID = 1, itemID = DUST, qty = 2, each = 100, t = now - 1200, deposit = 3, lost = "expired" },
                { auctionID = 2, itemID = DUST, qty = 4, each = 100, t = now - 3 * 3600, deposit = 3, lost = "expired" },
            },
            ledger = {},
            windows = { reports = { view = "materials", salesTab = "auctions", range = "7d" } },
        }
        local ns = wow.loadAddon()
        wow.fire(ns, "ADDON_LOADED", "Salvager")
        ns.Reports.Show()
        local R = ns.Reports
        assert.are.same({ "session", "7d" }, { R.auctionsRange, R.range })
        assert.are.equal("session", R.Range())
        assert.are.equal("This session", tostring(R.periodDrop.text))
        local rows = R.AuctionRows()
        assert.are.equal(2, #rows)   -- the totals and the post of this session
        assert.are.equal("2", rows[2].cells[2])
        -- A pick on Auctions is its own: the shared Period stays.
        R.periodDrop.checks[1]:Click()   -- All time
        assert.are.same({ "all", "7d" }, { R.auctionsRange, R.range })
        assert.are.equal(3, #R.AuctionRows())
        -- Saved with the window; the default (This session) saves as nothing.
        assert.are.equal("all", ns.db.windows.reports.auctionsRange)
        -- On Gear the picker shows and sets the shared one.
        R.salesTabs.gear.scripts.OnClick(R.salesTabs.gear)
        assert.are.equal("Last 7 days", tostring(R.periodDrop.text))
        R.periodDrop.checks[2]:Click()   -- This session
        assert.are.same({ "all", "session" }, { R.auctionsRange, R.range })
        R.salesTabs.auctions.scripts.OnClick(R.salesTabs.auctions)
        assert.are.equal("All time", tostring(R.periodDrop.text))
        R.periodDrop.checks[2]:Click()
        assert.is_nil(ns.db.windows.reports.auctionsRange)
    end)
end)
