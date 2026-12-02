# Salvager — design decisions

## Scope

Public WoW Forever addon (interface 16001), on CurseForge under the MIT license (89). Buying and selling at the auction house only; vendor
flipping is out of scope for now.

## Decisions

1. **Disenchant table by item level** (Classic table). Required level is only a rough guide; the auction
   house's level filter uses required level, but every item key carries its item level, which picks the band.
2. **Arcane Salvager rule:** 50% chance of one extra dust or essence; never on shards or single fixed
   results. Source: a community spreadsheet with 7000+ disenchants. Configurable (`salvagerChance`, Options
   "Starting odds of one extra dust or essence (%)"). Since 0.4.0 it is the prior of the learned Salvager shape
   (118), not the rule itself: your results with the Salvager take over as they grow.
   Applied to buy prices when the main window's "Arcane Salvager" box is checked (127b; until 0.4.0 when the player
   could use it, recipe spell 1263056 or item 279985, or by `/salv salvager on|off`, which now sets the box).
3. **Material price and what a unit sells for** (rewritten 0.3.122, the user, 2026-11-26). The material's price
   (its value) = average unit price of the cheapest 20 units, own listings excluded; when the most expensive of those
   units costs more than 1.5 × the cheapest (a thin scan), their units-weighted median instead (`Prices.PriceOfLines`,
   134a). When a scan finds none, the
   last price stays in use (marked `*`) for one day at most (67). A missing essence price is filled from the other
   form (3 lesser = 1 greater, marked `~`). The price itself stays the market's; what the forecast counts a unit at
   is price × the material's **sell price ratio** (`ns.SellRatio`, `Ledger.SellRatios`): what one unit of it
   really sold for (the sale price each, before the cut) against its price when that auction was posted. Per
   material, the median of its sales weighted by units × the sale's weight by age (118; until 0.4.0: the sales of
   the last 30 days, by units) (`Model.WeightedMedian`); n = the weight of its sales; under 5 it is pulled toward
   the median of all materials, (n × own + (5 − n) × all) ÷ 5 (`Model.Blend`), and the median
   of all toward 1 the same way; no sales at all = 1. The price at the post is recorded from 0.3.122 on
   (`SalvagerDB.posted[].val`, copied to the sale as `val`); older sales take the price history (57) at the
   post of that material at that price each made before the sale, else at the sale. Used in the Average value of
   gear (`Model.Value`, `ns.ValueOptions`; with the result rates of 99) and in each whole-unit outcome's value (116),
   so in buy limits (`Model.MaxBuy`), the Scan List, Lose %, Odds, the
   Market's disenchant value, the `planned` value of a disenchant and the value of what is held and listed (Reports, Materials view; the
   statement's stock, 97b).
   Not in the Disenchant value (`vals`, `value` of a disenchant: the market at the disenchant), nor in the cost
   shares (4). Measured 2026-11-26 on the user's data (96 sales): 0.998 for all materials together (1 copper under
   the lowest listing is about the average of the cheapest 20 when posting), 0.963 to 1.000 per material.
4. **Cost of disenchanted gear, shared per band** (0.3.120, the user, 2026-11-26; replaces the split of each
   item's price over what that one disenchant gave, which put the whole price on a lone dust and almost none on
   a shard). A band is quality, gear type and item level band (`Ledger.BandKey`). Each band has a pool
   (`ledger.pools`): the cost of its disenchants with a known cost, less what sales and conversions took, and per
   material its unsold units and their value at the disenchants (`vals`, after the cut). The pool's cost is
   shared over its materials by that value (largest remainder, so the parts add up to the copper); by units when
   none has a value. So every material of a band has the same cost per copper of value, and a new disenchant
   shares the band's cost again over all its unsold units. Units with a known cost outside the pools (opening
   stock, conversions, units given back) keep their own cost: the stock's cost minus the pools' parts. A sale or
   conversion takes its known units from each source in proportion to its units (whole units) and its cost at the
   average (in proportion to each source's cost), so the cost per value of a band stays the same; a source that
   gives up its last unit gives up all its cost. Sum of booked sale costs + cost of unsold units = what the known
   disenchants cost (plus opening stock), to the copper. Opening stock set by hand replaces what the pools held of
   that material, with its part of their cost. Breakdown and the Ledger's per-material share use the same rule over
   the band's whole record (paid × value ÷ the band's value); the breakdowns' gear rows over the gear's own record
   since SDD 178 (paid × value ÷ the gear's value). Ledgers from before 0.3.120 are recalculated once at
   load (`Ledger.Recost`, flag `ledger.jointCost`), after a backup (88): disenchants and sales replayed in time
   order; each sale's known units from the pools at that moment's average, units the pools do not hold (no record:
   opening stock, conversions) at their old cost; then units the pools hold beyond the stock go with their cost,
   and known units outside the pools keep the old average cost; since 0.4.0 the books are kept: those units (the sales'
   rest, the stock outside the pools) carry what the books held beyond the pools, to the copper (125). One log line says
   it was done. A restored backup
   from before 0.3.120 is recalculated the same way. Booked sales are booked again only in such a one-time repair: this one, and
   the purchases restored in 0.4.0 (124).
5. **Stock valuation:** weighted average cost per material over its known-cost units, in every band pool and
   outside them (4). Break-even = ceil(average ÷ (1 − cut)). A sale is booked at that average and never changes
   afterwards.
6. **Purchases** are recorded when Salvager's Buy succeeds, and from the "Auction won" mail invoice (purchases
   from any addon). A mail that matches a purchase already recorded is not counted again. Matched to
   disenchants first in, first out per item ID. A disenchant with no recorded purchase adds its materials as
   units of unknown cost; they stay out of the average cost and break-even.
   Every purchase is kept until it is disenchanted or 30 days old (`Ledger.Expire`); the only other bound is
   `Ledger.MAX_RECORDS` over all items, oldest first, with a Log line (124; up to 0.4.0 a bound of 50 per item dropped
   the older ones without a word).
7. **Sales** are recorded from the "Auction successful" invoice: net = sale − cut (replaced by 40: a sale is booked
   when your auctions list shows it sold, and the invoice marks it paid and books only units never seen). Deposits
   lost on expired or cancelled auctions are tracked (70d) and counted in the forecast (96).
8. **Opening stock** is entered by hand (`/salv stock`).
9. **Buying** needs one click per auction (`PlaceBid` needs a hardware event). Nothing buys on its own.
10. **Search pacing:** (Replaced 2026-11-28 by 137, Requests.) Kept fact: an item the client already holds results
    for is refreshed, never searched again (a second search never answers).
11. **Gear scan:** one browse pass per quality and gear type (so both are known without asking the game),
    every page read. The auction house does **not** return browse results in price order on Forever
    (measured 2026-11-25: stops triggered at random pages), so there is no early stop by price. Each row is
    judged when its page arrives, from the listing's price and item level against a band table built once
    per scan: no per-item game lookups. Later pages are read from the event's payload, not by re-reading the
    whole list. Item searches follow only for items under their buy limit, best margin first, at most 60.
    Since 0.4.1 this is Scan once: Gear and Play's fallback; Play runs the Live scan (122).
12. **Item levels:** `SalvagerDB.ilvl` (learned from `GetItemInfo`, kept between sessions) first, else the
    listing's item level. Unknown items are requested in the background (5 per tick, 20 when a scan had to
    skip items), never in a burst. The scan log reports listings whose level differs from the game's data.
12a. **Not disenchantable:** gear with the client's "no disenchant" item flag (ItemSparse Flags_0 0x8000) is
    never valued or listed. `Salvager/NoDisenchant.lua` is generated by `scripts/make_item_data.py` from
    wago.tools: Forever's table, plus Classic Era's for items Forever's client table lacks (Forever's client
    holds only part of its items). Rerun after each Forever patch.
13. **Buy limits** per band and type can be set by hand (Limits window, 101; a tab before 0.3.128); the recommended limit stays visible.
    A hand-set limit is never above the band's value (67).
14. **Posting materials:** Post (Materials tab) first searches the material for its price now, then opens a
    window: price = 1 copper under the lowest listing that is not yours, quantity = what is in the bags.
    The post itself needs the player's click (`PostCommodity` is hardware-event restricted); when the game
    asks to confirm a low price, a second click calls `ConfirmPostCommodity`. A warning shows when the price
    is below the break-even (average cost ÷ 0.95); posting stays allowed.
15. **UI redraws** from events are limited to four per second; the log panel is not rebuilt during a scan.

16. **Ledger and Log** (`LedgerWindow.lua`, `LogWindow.lua`) are windows of their own (`Widgets.Window`: movable, resizable, place and size in
    `SalvagerDB.windows`). The Ledger window is built from `Ledger.History`: one entry per item (waiting purchases from
    the FIFO, finished ones from the disenchant records, which keep the purchase time and each material's value
    then; each material's part of the cost follows the band's rule, 4).
17. **Material price cadence:** while Play runs, the material prices are scanned again before a gear scan when
    the oldest is older than `priceRescan` (default 10 min, 0 = never). Basis, measured 2026-11-25 over about
    75 minutes (4 scans): all 24 materials moved under 3% in 7 minutes; over an hour several moved 5-12%; one
    thin market (Large Glimmering Shard) dropped 32% in 14 minutes. A material scan costs about 20 seconds.
18. **Searches wait for the browse:** a search sent while browse pages load made the auction house drop a
    page (seen 2026-11-25: a pass ended at 2500 of ~9000 items). The queue holds searches during a browse
    (except one the player asked for), and a page that does not come is asked for again twice (4 s each).
    The same during the Live scan's looks (122).
19. **Mail is booked by count, not by identity.** Mails have no ID, and two purchases (or sales) of the same
    item at the same price are identical mails. Until 0.3.4 a mail was skipped when one with the same sender,
    subject, money and days left had been booked: 4 of 5 Azure Silk Hoods bought together were lost
    (2026-11-25). Now a take starts a watch on that kind of mail, and one mail is booked for each that no
    longer holds its item or money at the next `MAIL_INBOX_UPDATE`, never more than the takes asked for.
    Known limit: with more than 50 mails, an identical one can slide into view and hide a take.
20. **Materials pop-out:** the materials list is one row builder (`Materials.Rows`) shown either in the main
    window's tab or in its own window, never both. Closing the window puts it back. Scans are not touched.
21. **Options open in the addon's own window.** The game's Settings panel closes other windows when it
    opens (it closed the main window, 2026-11-25), so the Options button, the minimap right-click and
    `/salv config` open `SalvagerOptionsFrame`. The same controls are also registered under the game's
    AddOns settings (`populate` fills both).
22. **Dropped requests:** the auction house takes one request at a time from all addons together and reports
    a dropped one with `AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED`, without saying whose. A search or page
    request of ours sent in the last 2 s is sent again at once (at most 3 times); otherwise the 3 s wait and
    one retry apply.
23. **Clear history** (Ledger window until 0.3.106; in the Options since, 88; with a confirmation) removes disenchants, sales and the purchase record.
    Stock and its costs stay; purchases not disenchanted yet stay, except items that can never be disenchanted.
24. **Layout is remembered.** `SalvagerDB.windows[key].open` is set only by deliberate actions (the addon's
    buttons and commands, a window's X). Escape and the auction house closing hide every window at once and
    do not change it. When the auction house opens (and `autoOpen`, `restoreWindows` are on) the Ledger, Log
    and Materials windows that were open are shown again (now every window that was open: also Market, Reports, the
    Odds pop-out and Limits, `UI.RestoreWindows`, 78). The main window's tab and the Ledger's view are
    kept too.
25. **Searches that get no answer** (measured 2026-11-25, 0.3.3 to 0.3.8): about one item search in four got
    no answer on its first try and none of them reported a drop; every second try worked. Cause not known
    (another addon sharing the one-request lock is the main suspect). Since 0.3.9: the wait is 2 s, a search
    is tried up to 3 times and stays next in line, the `_ADDED` result events also count as answers, and at
    the timeout the results are used if the game holds them. A refresh with no new answer uses the held
    results and logs it. Each round logs its check time and both counts. Since 0.3.142 the wait is 3 s (measured
    2026-11-27 04:00–04:16: of 20 searches sent again after 2 s, 14 were answered within 1 s of that, mostly items
    with 100+ auctions, so the second request was waste), and an answer that comes while the search waits to be sent
    again is used ("came late, not sent again").
26. **Buying first.** Purchases on their way are kept per auction ID (a fast run of Buy clicks used to
    overwrite the one being tracked, so 2 of 19 purchases were recorded only from their mail, 2026-11-25).
    While a purchase is on its way, or Buy was clicked in the last second, the search queue waits and a
    reported drop is not answered with a resend: the dropped request may be the purchase. (Since 0.3.134 also while
    a click waits: 105. The hold for the mouse position of 0.3.134–0.3.141 is gone, 105b.)
27. **The Post window** is a window of its own (`Widgets.Window`, fixed size), not pinned to the main window.
28. **Value is an average; Lose % is the chance for one item** (since 0.3.152 the average is labelled as one and
    the deal shows its whole-unit outcomes and range, 116). Deals show `Model.LossChance`: the chance that
    one disenchant is worth less than the price (quantities equally likely, Salvager bonus included when on, a
    material without a price worth nothing). Example measured 2026-11-25: Azure Silk Hood at 11s 46c, value
    12s 57c, lose chance 75% (every dust result loses). The Odds (the Ledger's view until 0.3.148, a Reports tab since, 114) list every band of every
    quality and gear type with the table, today's value and the player's own results where there are any.
29. **Your auctions** (`Listings.lua`). Read on every `OWNED_AUCTIONS_UPDATED` (whoever asked), asked for at
    auction house open and after a post or cancel, kept in `SalvagerDB.listings` so the Ledger shows them
    with the auction house closed ("as of"). A sold auction's `timeLeftSeconds` is the wait for its money.
    Price each: the unit price of a post made through Salvager is known for sure (`SalvagerDB.posted`, kept 30 days,
    at most `Ledger.MAX_FULL`, 126; up to 0.4.0 the last 300 only, dropped without a word); if a
    listing's reported price equals that times its quantity, this client reports totals and the rest are
    divided. Undercut = the lowest listing that is not yours is below your price each (one commodity search
    per listed material). Cancel needs a click per auction (`CancelAuction` is hardware-event restricted) and
    loses the deposit; searches wait while a cancel is on its way (not the read of your auctions, which tells the
    cancel: 0.3.138; before, it waited the cancel's 8 s and the cancel cost was lost from its record). Not verified in
    the game yet.
30. **Odds filters:** quality and gear type, kept with the Ledger window (with the Odds window since 0.3.148, 114).
31. **Odds columns:** each band row shows Buy below (`ns.BuyLimit`: the hand-set limit, else value minus the
    minimum profit) and Lose % at that limit (`Model.LossChance` with the limit as the price: the risk when you
    pay the full limit; "-" when the limit is 0). Titles: Expected (the table), You got, Value now, Buy below,
    Lose %, Your average. `Widgets.List` columns take `help = { title, text }`, shown over the column title.
    0.3.125: each material row also has Rate used and Quantity used (the blend of 99, grey with "(few results)" under
    50 of yours), and the card's facts end with "Rates used from" (your disenchants the blend rests on, with or
    without the Salvager as buying counts it; the filters do not change it). Buy below and Loss chance use the
    blend. `Widgets.CardList` makes 10 cells a row (was 8).
    The lose colors are in one place (`ns.LoseText`), shared with the Scan List.
    (Replaced: the columns and facts of 114d-e (0.3.148) and the average names of 116g (0.3.152).)
32. **The Scan List empties only for a scan started by a click** (Play, Scan gear, Scan both), and is then
    filled again. A round that Play starts by itself keeps the list: when the round has read the gear, rows of
    items no longer under their limit go, and the others are replaced as they are checked. (0.3.16 cleared at
    every round; the user meant clicks only, 2026-11-26.)
33. **Max price** (`maxPrice`, 0 = no limit): the most to pay for one item, whatever it is worth. The scan uses
    min(buy limit, max price) per band. It also keeps expensive items from taking the candidate checks.
34. **Main window layout** (rewritten 0.3.128, 101; the tab Deals is named Gear since 0.3.129): the tabs (Gear,
    Materials); the Gear view's "Scan settings"
    block (Scan, Buy, Levels rows) or the Materials view's filter row; the list in its own dark bordered panel with
    a title band and striped rows (`Widgets.Panel`); the footer.
35. **Materials list columns:** Material, Price, Age, Bags, Listed, Sold, Avg cost, Break-even, Profit, Sell price
    ratio (0.3.122, 3: in percent, grey with "(few sales)" under 5 sales), Time to sell (0.3.125, 100: grey with
    "(few sales)" under 5 sales; the main window makes 11 cells a row, was 10). "Units" is gone
    (the user found it useless). "Stock" (the ledger's count) is gone too: it confused, because it still
    counted what was posted or sold but not paid. Listed and Sold come from the last read of the player's
    auctions. Every material has a Post button, switched off when none is in the bags; the button column
    has a title.
36. **Cautious pricing** (`cautious`): the buy limit is measured from `Model.Value(...).low` (every material at
    its lowest amount, no Salvager bonus) and not from the average. Value, Profit and Lose % are unchanged.
    Since 0.4.56 (the user, 2026-12-01: "Cautious mode should count the lowest materials, but not without salvager,
    thats taken care of by the check beside it"): with or without the Salvager is the "Arcane Salvager" box alone.
    Box checked, `low` counts each material at its lowest amount plus the Salvager's average extra units (the learned
    shape's mean less the table's middle, `extra` of Model.Blended; the 50% rule without results; never on shards
    and crystals); unchecked, the lowest amount alone, as before. Measured on the user's data at the saved prices,
    box checked: Uncommon bands +17% to +48% (Armor 26-30 10s 26c to 13s 80c, average 17s 36c); Rare and Epic the same.
37. **Level filter** (main window, "Levels" row): tick boxes for the 11 item level bands of uncommon gear
    (`levelBandsOff`) and a custom item level range (`ilvlMin`, `ilvlMax`, 0 = none). An item must pass both.
    It is applied to each listing as its page arrives, by item level. It does not narrow what the auction house
    sends (that query filters by required level, which does not map exactly to item level), so it does not
    shorten the loading of the gear list; the required-level range in the options does that.
38. **Tables look the same everywhere** (`Widgets.List`, unless `plain`): a sunken dark panel with a thin
    border, a title band, every second row shaded (zebra striping), the scroll bar inside. A row with
    `group = true` (an item with its materials under it, a band with its materials) gets a gold band. A view
    with sections is one table per section: the Ledger's Sales view is "On the auction house" and "Paid", each
    with its own title, columns and scroll bar (Open auctions and Sold since 0.3.108, 64). The Log stays a plain text list.
39. **Odds view: one table per band** (`Widgets.CardList`): a scrolling stack of cards, each a sunken panel
    with a gold title band (the band, then its facts: disenchants, value now, buy below, lose, your average),
    column titles and one striped row per material. Cards and rows are created as needed and reused. 0.3.148: two
    per row, the facts and columns of 114.
40. **Sales are booked when seen sold** (own-auctions list), not when the mail is taken: a sold part is known by
    (auction ID, quantity, time the money is due ±20 s) in `ledger.seenSold`; the later mail marks those units
    paid (`Ledger.SalePaid`) and books only units never seen.
41. **Breakdown window**: a click on a material row opens where it came from, by item and by band, with cost per
    unit against the price now and the source's result as a whole (`Ledger.Breakdown`).
42. **Help text** sits behind a "?" button (one line per explanation); the footer keeps only scan results.
43. **Materials window fits its content**: fixed width, height = its rows (capped by the screen, then the list
    scrolls); no resize corner.
44. **Ledger tabs**: Sales, Purchases, Accuracy, Odds (Sales is the default). The Odds view can pop out to a window of its
    own (`SalvagerOddsFrame`), as the Materials list does; both share the filters saved under `windows.ledger`.
    0.3.148: Sales, Purchases, Accuracy; the Odds are a Reports tab and pop out from there (114).
45. **Searches for the same thing are merged** (`Queue.Add`): one search goes out and every caller gets its
    answer; an urgent one (a click) takes the queued one's place at the front. Stop keeps urgent searches and
    ends a running undercut check. A buy and a cancel never run together (one error message, no sender).
46. **Play never stalls on a material scan:** a round that finds one running waits and tries again. "Scan
    owned" is let in during a gear scan; the full material scan is not.
47. **Clear history keeps what later mails need:** auction house purchases whose mail has not come, and sales
    whose money is due. A sold part is known by its auction ID and quantity; the time its money is due only
    tells two parts of the same size apart (measured 2026-11-26: that time moved by 36 s between two reads,
    which booked a sale twice). A missed part is booked from its mail.
48. **Quality names and colors** live in `Core.lua` (`ns.QUALITY_NAME`, `ns.QUALITY_COLOR`, `ns.BandName`).
    The tables (`Widgets.List`, `Widgets.CardList`) live in `Tables.lua`.
49. **One place per setting:** what the main window sets (gear, quality, min profit, max price, cautious
    pricing, item levels, Show top: the gear searches per scan, "Gear checks" until 0.4.0) is not in the options window.
50. **(Replaced 0.3.99 by 83: the Gear filter; 0.3.148 Armor and Weapons headings, 114c.) Odds subtabs:** Armor and Weapons, one at a time (`windows.ledger.oddsTab`); they replace the gear type
    filter. Band names are written "Uncommon Armor", "Rare Weapons".
51. **Odds band filter:** the scan's item level bands as ranges (`windows.ledger.oddsBandsOff`; with the Odds'
    other filters in `windows.odds.filter` since 0.3.148, 114b); a rare or epic band shows when it overlaps a ticked range.
52. **Sales tables share their height by a draggable bar** (`windows.ledger.salesSplit`, 0.1 to 0.9, default
    0.45; right-click resets). Since 0.3.147 the same bar (`Widgets.SplitBar`) is in every view with two tables (113d).
53. **The Post window shows the other sellers** (`Post.Market`, `Post.MarketRows`): their listings cheapest
    first, read from the search Post just made, with "Your price" and "Your break-even" in their place, the
    units ahead of your price and the units under your break-even. Two buttons set the price: Undercut lowest,
    Break-even. The game gives one line per price, not per auction.
54. **Combine or split** (`Post.Convert`): for an essence, the Post window says which form is the better one
    to sell (3 lesser = 1 greater, both ways, free). It compares the undercut price in each form and the units
    listed within 10% of the lowest price in each form: a gain under 3% = keep; a gain under 20% into a market
    more than twice as full (and over 60 lesser) = keep, "far more is listed there"; else convert. Combining is
    only advised with three or more in the bags. Classic's rule; not confirmed for Forever.
55. **Conversions are followed** (`Convert.lua`, `Ledger.Convert`): one form down and the other up by the
    matching amount in one bag update = a conversion; the cost moves to the new form. Units with no recorded
    cost count as zero in it.
    - a. A conversion only moves (the user, 2026-12-02: "they were just transformed so the cost and profit should not
       be counted as new items"): the new form gets units only for the old units the ledger held (rounded up);
       old units with no record make none, so no unit, cost or value comes from nothing. The stock's value
       (`Model.StockUnitValue`: the statement, the Reports' Expected value) counts an essence at the better of its two
       forms, so a conversion moves no total. On the user's data of 2026-12-01: 65 conversions, of which 3 combines
       of 9 lesser with no record made 3 Greater Eternal Essence of no known cost (10g 30s 16c of value from nothing);
       `Ledger.FixConversions` takes such units out once at load (from the conversions the Log still holds, only units
       of no known cost) and lowers the stock snapshots since by their value.
56. **Cancel is the last button** of any group of buttons, everywhere (the user's rule).
57. **Market window** (`MarketWindow.lua`, `Chart.lua`, `History.lua`): every material scan adds a point to
    `SalvagerDB.history` (price, lowest listing, units listed; one point per minute, `History.SLOT`, at most 1000 per
    material, `History.MAX_POINTS`: past it the older half keeps every second point; it was one per 10 minutes, 600).
    The window charts one material: price and lowest listing as lines, your break-even as a level, units
    listed as bars; ranges 6 hours, 24 hours, 7 days, all.
58. **Window sizing:** Ledger and popped-out Odds have a fixed width and a free height (`Widgets.Window`,
    `fixed = "vertical"`); Materials fits its content; the main, Log, Breakdown and Market windows are free. Each
    view sets the width again (113).
59. **A round only removes what it has read.** Deals leave the list when their quality and gear type was
    browsed in full and the item is no longer under its limit. A browse that did not load in full (measured
    2026-11-26: "0 items in 0 pages, no page for 4s, given up") leaves that pass's deals as they are. A browse
    with no first page is sent again (twice) before it is given up.
60. **Market views:** Materials, Disenchant value (the band's value at each moment a material price was seen,
    with the last known price of each material, against the buy limit now), Profit (sales with a known cost,
    added up, and per day), Essences (3 lesser against 1 greater), By hour (average price per hour of the day; "Time of day" since 81).
    The history is filled once from older data (`Prices.SeedHistory`): last scans, log, disenchants, posts.
61. **Accuracy view** (Ledger, `Ledger.Accuracy`; since 143 a Reports tab with other columns): per band and in total, over disenchants with a recorded
    purchase: Paid, Promised (value shown when bought), Got (value at the disenchant), Sold for (the same
    materials at the average price each really sold for; at the disenchant's price where none sold yet), and
    the planned and real profit. A second table per material: valued each against sold each. Sales are not
    tied to items (pooled stock), so "Sold for" per band is an estimate. Column names (0.3.117, the user: the
    window was too wide; abbreviations, UI.md Words 2): By band `Band | Disenchanted | Paid | Expected value (EV) |
    Disenchant value (DV) | DV/EV % | Sold value (SV) | SV/DV % | Expected profit (EP) | Actual profit (AP) | AP/EP %`;
    By material `Material | Units | Disenchant value each (DV) | Sold value each (SV) | SV - DV | SV/DV % | Units sold`.
    (0.3.152: Expected value (EV) and Expected profit (EP) are Average value (EV) and Average profit (EP), 116g.)
    DV/EV % = Disenchant value against Expected value, SV/DV % = Sold value against Disenchant value (the same name
    in both tables), AP/EP % = (Actual profit − Expected profit) / |Expected profit|, "-" where Expected profit is 0;
    all in percent, green above and red below with "+" or "-" (0.3.133; 0.3.123 to 0.3.132 grey: a gap from a forecast was not counted as gold gained or lost;
    Expected profit and SV - DV too; Actual profit stays green or red). SV - DV is in coins, with a plain hyphen: the game
    font's minus sign (U+2212) is not confirmed. The help on each comparison names both values in full. Purchases
    (Expected value, Disenchant value, Profit) has no comparison column, so it keeps its titles without
    abbreviations; so does the Scan List. From 0.3.122 the Expected value of a purchase counts each unit at its price
    × sell price ratio, less the deposits lost per unit sold (3, 96); purchases from before keep the value they were
    shown with. Disenchant value stays at the market price, so SV/DV % still shows the sell price ratio and the
    price moves between the disenchant and the sale.
62. **(Replaced 2026-11-26 by 65.) A Buy click while the auction house is busy is not sent** (`IsThrottledMessageSystemReady` false): it
    would be thrown away without an answer (measured 2026-11-26: four clicks during a browse, none answered).
    Everything else is held for 3 s and the player clicks again. A "request dropped" within 2 s of a Buy
    click frees the row at once; a late "purchase completed" for it is still booked.
63. **Columns fit their content** (`Widgets.FitColumns`, `Widgets.TextWidth`): in every table (`Widgets.List`,
    `Widgets.CardList`, the main window's list) a column is as wide as its widest title or cell over all rows,
    plus 10 px; spare room stays at the right, except in a statement (`cols.statement`, 0.3.126, UI.md Statements 2):
    there the label column takes the spare room and the amounts end at the table's right edge. The title is measured as it shows: with the sort arrow on the
    sorted column (0.3.124: the main window's Deals measured "Return" without its arrow, which then ran into "Loss
    chance"). A column of live values has a `sample`, its widest possible value with every digit the widest one, so
    it keeps its width while the value changes: the Sales tables' Time ("00:00:00"), the Materials list's Age ("00m",
    also in the main window's Materials tab). The widths written in the code
    are the fallback where text cannot be measured, and the width of columns with input boxes. The Log is left out.
64. **Sales view:** two subtabs (a third, Competition, since 0.3.138, 109). "Open and sold" has two tables: Open auctions (only what is still for sale)
    and Sold (sales whose money is not collected yet, with a countdown). "History" lists the sales whose mail
    was taken. The game keeps a sold auction in its own list until the money is mailed; the addon shows it
    as a sale, not as an auction.
65. **A Buy click always buys** (the user's rule: a deal is lost if it waits). (The sending part replaced 2026-11-28
    by 137d, Requests: every purchase goes out in its click through the gate, only with the lock open.) Kept facts:
    a purchase sent while the auction house is busy (`IsThrottledMessageSystemReady` false) is lost with no answer and
    no event (measured 2026-11-26 03:17: five such clicks, "no answer in 10s"); `PlaceBid` is restricted: on
    `ADDON_ACTION_BLOCKED`/`FORBIDDEN` for Salvager `SalvagerDB.buyResendBlocked` is set and nothing is sent again
    without a click.
66. **An item's own quality decides its value, not the browse it came in.** Measured 2026-11-26 03:15: the
    uncommon browse stalled, the rare pass started, and late uncommon pages were judged as rare (an uncommon
    headband valued at one Large Radiant Shard, 2g 23s instead of 72s). `judge` drops an item whose known
    quality or gear type differs from the pass; `readAuctions` drops an auction whose own link gives another
    quality, gear type or item level band than the one it was valued with. A search answer is matched to
    its task by item ID and suffix. Rule: data that arrives later (pages, search answers) is checked
    against the thing it is used for, never trusted for the context it arrives in.
67. **Fail closed on what is not known** (0.3.79, after the review of 2026-11-26).
    - a. `readAuctions` lists an auction only when its own link gives quality, gear type and item level band
       (unknown = left out, logged). The quality comes from the link first (`ns.LinkQuality`: Forever's
       `|cnIQ<q>:` or the quality color). `judge` reads quality from `SalvagerDB.quality` (learned with the item
       level, `Items.Quality`), never from `GetItemInfo`, so a page sends no burst of item requests.
    - b. Thin markets: each scanned price gets a ceiling from the history of the last 24 h before the scan
       (`History.Ceiling`: 1.25 × median with 3+ points; the median itself when fewer units than the price's units
       (`priceUnits`, 20) are listed; under 5 until 0.4.1, 134b).
       `ns.PriceOf` never goes over it. One silly listing cannot raise a band's value.
    - c. A last price (scan found none) is used for one day at most; then the material counts as missing.
    - d. A hand-set buy limit is capped at the value (a falling market never buys at a loss).
    - e. The auction house's single error event is taken only by the module that sent the last request
       (`ns.NoteRequest` / `ns.ErrorIs`: buy, post, cancel). A purchase given up (error or no answer) stays
       in `dropped`, so a late `PURCHASE_COMPLETED` is still booked.
    - f. An auction being bought is never listed twice; a group row shows the auction its Buy button buys.
       A recheck and a settings change use the limits of now.
68. **Gold journal** (`Journal.lua` pure, `Gold.lua` glue; `SalvagerDB.money`): every change of a
    character's gold (`PLAYER_MONEY`), with its balance and kind, at most 20 000 entries. Kinds come from
    what the addon itself did (purchase −buyout, deposit, cancel fee, mail money taken: auction sale or
    other mail) matched by exact amount, else from the window open (vendor, merchant, repair, trade, mail,
    flight, training, auction house), else "other". A change found at login is "unseen" (the addon was off).
    The window is the one opened last (opening one closes the others): the client does not always send
    MAIL_CLOSED (measured 2026-11-26: every auction house purchase after a mailbox visit was booked as mail),
    so the interaction manager's events (`PLAYER_INTERACTION_MANAGER_FRAME_SHOW/HIDE`) count too. The gold
    is never read at logout (the game reports 0 then). The character is "Name-Realm" once the game tells the
    realm (it can be empty at login: records kept as "Name-" move to the full name).
    `/salv gold <hours>`: start, now, money in the mail (unpaid sales), after pickup, by kind, and the buys
    that lost, marking those that were valued as something they were not. Each purchase keeps its judgment
    (`j` = quality, gear type, band, item level, version), copied to the disenchant as `judged`.
69. **Activity log:** 5000 records; session lines at login and logout (character, gold, version). Structured
    records, levels, categories and the Log window's table since 0.4.1: 129.
70. **Books, after the review of 2026-11-26** (0.3.79):
    - a. `PostCommodity` and `CancelAuction` are restricted (they need the click): they cannot wait for a
       purchase and go out later, so Post and Cancel undercut are off while a purchase is on its way, with
       the reason in the tooltip.
    - b. A sale's profit counts only units with a known cost; the net of the others is `netUntracked`
       (old records are split at load). The mail's real cut replaces the estimate when the sale is paid.
    - c. (Withdrawn 2026-11-26, 0.3.85: 47 holds again.) A due-time limit of 120 s on the match of a sold
       part booked 6 sales twice within the hour: the read just after a post gave due times 130–150 s later
       than the read before it. The due time only tells parts of one size apart, never decides that a part
       is new. `Ledger.DropDoubleSales` runs once more (`doubleSalesFixed = 2`) and gives the units back.
    - d. A lost deposit (auction cancelled or expired) is a `sales` record with `lost`, `count = 0`, `qty`,
       and the deposit as its loss: in the profit and totals, not in Accuracy or Breakdown. The deposit of
       each post is kept in `SalvagerDB.posted`. An expiry is seen on `AUCTION_HOUSE_AUCTIONS_EXPIRED`, or
       between two reads less than 1 h apart.
    - e. Cancel undercut is offered only when the undercut gap × quantity covers the cancel cost plus the
       new deposit; lowest prices older than 2 min are ignored.
    - f. Post's suggested price skips a thin outlier: a listing under 70% of the average of the cheapest
       N units with fewer than 10% of N units. Selling below break-even stays allowed (14), with its warning.
    - g. A conversion is not read within 2 s of loot, mail or a post; the new units keep the known-cost
       share (rounded up), the rest stay unknown. A disenchant books materials only; the loot source is
       checked when the client gives it (`GetLootSourceInfo`).
    - h. Records waiting more than 30 days (an unmatched purchase mail, a purchase never disenchanted, a sale
       never paid) are dropped or counted as paid at load. A reset keeps `seenSold`; a new ledger starts
       with `doubleSalesFixed`.
71. **A click that cannot run now runs by itself** (`ns.Defer`): a gear scan clicked during a material scan,
    a material scan during a gear scan or an undercut check, and an undercut check during a material scan
    start when the other is done (dropped if the auction house closes). The chat says when it starts.
72. **Gold view** (Reports window, 79; subtabs, order and names since 0.4.22: 152b, c; rewritten 0.3.123: the user found the old one very hard to understand; 0.3.126:
    the Sessions subtab became a choice of the period, the user, 2026-11-26): two subtabs on the subtab row, kept with
    the window (`goldTab`; a saved "sessions" falls back to Statement). "Statement" first (97). "All gold changes":
    every change of gold in the period picked, newest first (What, Time, Change, Kind, Gold after). A session is picked
    in the Period filter (79); a period longer than one session (the last hours or days, All time) ends the statement
    with a Sessions part: one line per session of this character in it, newest first (its start and length, "(now)"
    for the open one; amount: its Total; tooltip: Trading profit and Total), a click shows its statement. One amount
    column, not four: the statement keeps its two columns (label, amount) and the trading profit is in the tooltip.
    The old sums (start, now, mail, by kind, the buys that lost and the part valued wrong) left the view: the statement
    says it better; `/salv gold <hours>` keeps them.
73. **Min return** (`minReturn`, percent, 0 = off) next to the min profit: the recommended limit is the lower
    of value − min profit and value ÷ (1 + min return) (`Model.MaxBuy`, which also says which rule set it; the
    value is the forecast's: price × sell price ratio after the cut, less deposits lost, 3 and 96; the
    Limits tab marks a limit set by the return with "%"; for an inferred band the value is the pessimistic one, 116d).
    Deals have a Return column (Avg return since 0.3.152, 116e) (expected profit ÷
    buyout; Return per day is in the row's tooltip, 100); a click on Expected profit or Return orders the list (`dealSort`, remembered), and the item
    checks of a scan go in the same order. Reason: with more supply than gold, return on each gold paid is
    what grows the gain (measured 2026-11-26: 82 of 361 Azure Silk Hoods under the limit in one check).
74. **Measured 2026-11-26, first session with the Arcane Salvager** (36 Uncommon armor, item level 26–30):
    - a. The bonus is real: Soul Dust came as 1 / 2 / 3 units 11 / 5 / 10 times (never 3 in the 41 dust
       results before). Mean 1.96 against 1.44 before: +0.52 per dust result, as the 50% model says (2.0).
       The shape is not "+1 half of the time" (that gives 7 / 13 / 6); more data needed. Essences: 5 results,
       none above 2, too few to say if they get the bonus.
       0.3.125, on the saved data of 2026-11-26 (378 disenchants, 266 with the Salvager: 200 by the effect, 36 by
       the player, 20 by the setting, 10 by a result above the table): **essences get the bonus, but less than
       dust.** With the Salvager, 54 essence results came as 1 / 2 / 3 units 24 / 18 / 12 times (mean 1.78; 12 above
       the table's 2); without it, 14 came as 7 / 7 / 0 (mean 1.50, the table's). So about +0.28 per essence result
       (± 0.11), against +0.5 in the model and +0.60 for Soul Dust (2.04 with, 1.44 without). Neither material has the
       shape of "+1 half of the time". The blend (99) answers it per band: Greater Astral Essence in Uncommon Armor
       26-30 with the Salvager (51 results) is counted at 1.82 each (table with the bonus: 2.00), Soul Dust at 2.04.
       0.4.0 (118): the shape is learned per material kind from every band; on the saved data of 2026-11-27 Soul
       Dust and the other dusts 1-2 with the Salvager come as 1 / 2 / 3 about a third each (35.9 / 30.1 / 34.0% of
       454), essences 39.1 / 37.4 / 23.5% (115), shards always 1 (31).
    - b. No Salvager effect was found on the player by name, and the snapshots were full (they kept the
       first 30). The buff is **Boosted Disenchanting, spell 1283701** (wowhead.com/forever/spell=1283701):
       "Disenchanting boosted from time spent near Arcane Salvager. While near Arcane Salvager, chance of
       bonus disenchanting output is increased." It is matched by ID (and by name); its stacks are kept with
       each disenchant (`salvagerStacks`), in case the bonus grows with the time spent near the Salvager.
       The first batch (06:14:42–06:17:12) is marked as with the Salvager once (`salvagerBy = "player"`). Now the newest 30 stay, and a disenchant counts as "with Salvager" when the effect is seen,
       when a result has more units than the table allows, or when the setting is `on` (`salvagerBy`).
    - c. `PlaceBid` without a click is blocked by the game (`buyResendBlocked` set at 03:26): a purchase
       cannot be resent by the addon (65).
    - d. A "request dropped" event just after a Buy click, with a search just sent, is about the search: 23
       such drops in 36 purchases, and every purchase went through. The purchase is freed only when no
       search was sent in the last 2 s.
75. **Measured 2026-11-26 06:21:** (a) the game sends `AUCTION_CANCELED` when an auction sells too: each sale
    was first booked as a cancel with its deposit lost. It is a cancel only when `CancelAuction` was called
    for that auction in the last 30 s (hooked, so other windows count); else your auctions are read again.
    The false records of 0.3.79–0.3.83 are removed once. (b) `GetRealmName` gives nothing on this client:
    the character is its name alone, after a 3 s wait; a change of gold never waits for it.
76. **The Arcane Salvager camp: 15 minutes, then about 1 hour of cooldown** (the user, 2026-11-26). So it limits
    the disenchants with the bonus to one batch per hour or so. Bought gear waits in the bags for the next camp.
77. **Measured 2026-11-26 13:30 (second Salvager batch, 30 Azure Silk Hoods):**
    - a. A real cancel gets no event in this client (03:15, 06:28 and before), while a sale gets
       `AUCTION_CANCELED` (75a). A cancel is now known from the next read of your auctions: an auction a
       cancel was asked for (`CancelAuction` hooked, any window) that is gone unsold. The read is asked 1 s
       after the call.
    - b. With resends blocked by the game (`buyResendBlocked`), "request dropped" never frees a purchase:
       it waits for its answer or for 10 s (3 s since 0.3.134, and said in the chat: 105). (06:31: every purchase was freed with "click Buy again" and
       went through; the extra clicks then gave "could not buy".)
    - c. An "open all" takes several mails before the gold is read: one change of gold is matched to the
       first expectations, in order, that add up to it (8g 40s 75c from 5 sales mails at 13:28).
    - d. `make install` checks the version on the gaming PC after the copy (0.3.86 did not arrive the first time).
78. **The main window leads** (2026-11-26, the user): when it closes, every Salvager window closes with it
    (hidden, not marked closed: `UI.HideOthers`; since 0.3.137 only the windows it opened, 108c), and they come back with it (`UI.RestoreWindows` on its
    OnShow and on `AUCTION_HOUSE_SHOW`). The "Auction house" button (top row, off while the auction house is
    closed) closes the Salvager windows and leaves the game's auction house showing; scans and checks go on.
    A "Salvager" button opens and closes them again. It sits above the top right corner of the auction house
    window: under it are the game's tabs and ForeverForge's "ForeverForge AH" button (0.3.89 put it there and
    they overlapped). It is on the game's window and on ForeverForge's (`ForeverForgeAuctionFrame`, which
    keeps the game's one shown but invisible), can be dragged, and keeps its place (`windows.ahButton`).
    The "Auction house" button only hides the Salvager windows: it never shows the game's window, since
    ForeverForge hides that one on purpose. Facts read from ForeverForge Auction (no code taken): its
    "ForeverForge AH" button hangs below the game's window, bottom right, and can be dragged (kept in its own
    saved data), so its overlaps can be fixed by dragging it, with no patch.
79. **Reports window** (tabs since 0.4.22: 152a; `ReportsWindow.lua`, the main window's Reports button, `/salv reports`): one period for all
    views, remembered (`range`), picked in the "Period" filter (0.3.126, UI.md Controls 1-5: it left the tab row, where it
    read "Time", for the filter row of every view): This session (0.3.123, 97), each past session of this character
    ("11-26 18:49, 1 h 10 min", newest first, the newest 15 (`Reports.MENU_SESSIONS`); older ones are picked from the
    Sessions part of All time, 72), Last 24 hours, Last 7 days, Last 30 days, All time (`range = "s:<start>"` for a
    session; that time has an end too: `Ledger.Profits(state, from, keep, to)`). The rows from the top: the view tabs,
    the Gold or Gear subtabs, the filter row (Period, then Gear, Quality, Bands, Salvager on Gear), the
    table. The line that repeated the period and the view's help left: the period shows in its filter and in the
    statement's first line, the help is on the tab. Width at least 890 (was 760), so the longest filter row fits
    (1050 since 0.3.145, with the search, 111).
    Views (tabs, 0.3.129: Gold, Gear, Materials; Competition since 0.3.138, 109): Gold (72, 97);
    Gear (tab named Profit until 0.3.127, the user), with two subtabs (0.3.129, the user; the Items tab is gone):
    Bands first, the profit by quality and gear type with its bands under it (`Ledger.Profits`: disenchants with a known
    cost; Sold value = the materials at what one unit really sold for, at their disenchant value while that
    material has not sold; Profit = Sold value − Paid; grey under 20 disenchants; its headings open and close, 103),
    then History, every piece of gear, best first (the old Items view); a saved view "profit" or "items" moves to
    Gear with that subtab, the column sets keep their names (`reports.profit`, `reports.items`). Materials (got,
    sold, sold for, cost of sold, deposits lost, profit, held and listed now and their value).
    Bands groups by gear type, then quality, then band (the range only, "26-30"). Both Gear subtabs have
    filters on their filter row (under the subtabs) after the period (gear type, quality, item level band, with or without the Salvager;
    remembered; at least one ticked). Materials: Held = bags and bank (`GetItemCount(id, true)`), Listed = your
    unsold auctions as last read; the ledger's stock counts both and is not shown as "in stock".
80. **One grouping for every list of bands** (the user, 2026-11-26): gear type (Armor, then Weapons), quality
    under it, then each band by its range only ("26-30", never "item level 26-30"). `ns.GroupedRows` builds
    it, with totals on the headings where the table has totals: Market's Disenchant value, Ledger's
    Accuracy, Reports' Gear, Breakdown's bands. Odds cards sit under the Armor/Weapons subtab and are titled
    "Uncommon 26-30" (until 0.3.148: since, under the gear type and quality headings, titled "26-30", 114c). A sorted grouped list sorts inside each group (`section`, `head`). `/salv report` too
    (Armor, Uncommon 26-30: ...). The main window's Limits tab (the Limits window since 0.3.128, 101b) is a table of two halves instead (the user,
    0.3.97): an Armor title over its Recommended and Override price threshold columns, a Weapons title over
    its two; the rows are the bands of every quality (whatever the scan looks at; grey where it does not),
    under a heading per quality, the range only. Vertical lines after the Item level column and between the
    halves (`groupHeader`, `dividers` of a main window view).
82. **Ledger Purchases** (0.3.96): one row per item (newest first) with its count and totals; a click opens it
    to show each purchase with what it gave (`purchaseFilter().open`). A search box (any part of the name,
    any case) and filters by gear type, quality and item level band sit on the row under the tabs; all kept
    in `SalvagerDB.windows.ledger.purchaseFilter`. (0.3.98) The open / close sign comes first on the row,
    18 px, before the item's icon (`data.open` of a `Widgets.List` row); a "Not disenchanted" check box showed
    or hid what is bought and not disenchanted yet (the Show dropdown since 0.3.136, 107); a click on a column title orders the items by it (again
    turns the order round), by Profit, the best first, until then.
81. **Charts:** the mouse over a chart shows the values at the nearest moment that has one (a mark, a dot per
    line, a tooltip with the time, each line, the units listed and each level; `chart.Nearest`). Market's
    "By hour" is now "Time of day", with a mark at every hour and a label every 3 hours (`xTicks`).
83. **Filters as usual, headings that close** (0.3.99): one filter row (`filterRow` in LedgerWindow.lua:
    Gear, Quality, Bands, and Salvager where the data says it) on the row under the Ledger's tabs, in
    Purchases, Accuracy and Odds; each view keeps its own (`purchaseFilter`, `accuracyFilter`,
    `oddsFilter` in `SalvagerDB.windows.ledger`). Odds lost its Armor/Weapons subtabs (the Gear filter does
    it; old settings move over once). Every heading of a grouped list opens and closes (`ns.GroupedRows`
    `opts.collapsed`; one implementation and look since 0.3.129, 103); Odds cards too, each band on its own (`Widgets.CardList`: `heading`, `open`,
    `onClick`, `indent`). Accuracy has an AP/EP % column in percent (SDD 61), on the headings
    too, after Actual profit (0.3.115, the user; it replaces the gold Profit difference of 0.3.99/0.3.110). The odds window is 740 wide (0.3.101): "Only bands with my data" on a row of its own under
    the filter row; the Odds cards sit in 12 px per level (22 in the other tables).
84. **The Materials window fits its list** (0.3.100): as wide as its columns need, the Post column ending
    with its button (`list.neededWidth` from `Widgets.List`), at least 620 for the row above the list (help
    and check box from the right, the status cut before them).
85. **Main window list** (0.3.102): the column the Scan List is sorted by has the arrow icon (as in the
    Market and the Ledger), not "v"; the "?" help is the first thing on the row of column titles, and its
    first line says what the list is sorted by and how to change it. Limits' and the Gear tab's help say the column
    names in use (Recommended / Override price threshold; Expected value, Expected profit, Return; since 0.3.152 "Profit:
    low - avg - high" and Avg return, 116e).
86. **Where a listing stands** (`StandWindow.lua`, 0.3.104): a click on an auction of yours for sale (Ledger,
    Sales, Open auctions) searches its material and shows the other sellers' price lines (`Post.MarketRows`,
    with your price and your break-even in their place), and above them: your listing, the units ahead of
    it, and what being first again costs (the gap × your units, against the deposit lost and the new one,
    `Listings.RepostCost`), with a hint: under break-even (wait), few units ahead (wait), many ahead (a
    repost sells sooner if the gap pays its deposits).
87. **Main window status at the bottom** (0.3.105; moved 0.3.111, 93): the spinner and the status text (what the
    addon is doing now) sit at the bottom right under the list, left of the "Buy Top" button, as wide as the text
    and at most half the room left of the button. The footer takes the room on their left, in two lines, each one
    line cut at the spinner: line 1 is what the last scan found (deals, items, limits, max price), line 2 the
    item closest to its buy limit ("Closest: ..."). The list's bottom is one line higher for it. (0.3.128, 101: the
    two lines sit over the footer's row of buttons; the status and the gold at the right of line 1. 0.3.134: the gold
    moved to the row of buttons, left of Play, 101a.)
88. **Clear history lives in the options, with backups** (0.3.106, the user): Options, Data has Clear history,
    Restore backup (with the date of the last copy; off when there is none) and the size of the saved data
    (`Util.SavedSize`: within 0.3% of the real file, measured 2026-11-26). The confirmation says what is lost
    (every purchase, disenchant and sale record; the Ledger, Reports, Accuracy and Odds start empty) and what
    stays (stock and its costs, purchases not disenchanted yet). Before a clear or `/salv reset ledger`, the
    whole ledger is copied into `SalvagerBackup`, a saved variable of its own (the game writes it into the same
    file; an addon cannot write other files), last 3 kept. Restore (`/salv restore`, it asks) puts the last
    copy back and keeps what it replaces as a backup, so it can be undone too.
89. **Published on CurseForge** (2026-11-26, the user): MIT license (`LICENSE`, also in the zip). `make release`
    (`scripts/release.py`, Python standard library only) zips the `Salvager` folder, uploads it through the
    CurseForge upload API for the game version named after the TOC's interface (16001 = 1.60.1, Forever),
    tags `v<version>` and pushes the tag to GitHub (`origin`); the changelog is the version's section of
    `CHANGELOG.md` (written for players; since 0.4.0), else the commit subjects since the last tag. Each upload is a new
    version: it refuses a dirty tree or a version already tagged. Local settings (install host, AddOns
    folder, CurseForge token and project) live in `.env`, never in the repo. Forever only: the file gets one
    game version, of the Forever type (`CURSEFORGE_GAME_VERSION_TYPE=88568`), and the TOC has only interface
    16001, so other clients do not load it. Blizzard's own Forever TOCs have no flavor suffix, so neither does ours.
90. **Purchases view: two subtabs and the bag space** (0.3.108, the user; a third, Current batch, since 0.3.136,
    107). "All purchases" (first) is the list as before (by day and status since 0.3.136, 107), with its search and filters on the filter row under the subtabs. "Not picked up (n)" lists the
    purchases made with Buy whose "Auction won" mail is not taken yet (`Ledger.NotPickedUp`: `ledger.bought`
    without `mail`, with link, expected value and item level from the matching purchase record), oldest
    first: its mail came first and runs out first. A heading row has the count, the total paid and the total
    expected value. Purchases known only from their mail (other addons) are not in it: the addon sees them
    when they are taken. No arrival countdown: the delay of a buyer's mail on Forever is not measured. In the
    footer, at the right (the subtab row until 0.3.128, 101), for both subtabs: bag space, free of total slots of the backpack and the
    bags of family 0 (`Items.BagSpace`, `C_Container.GetContainerNumFreeSlots`; profession bags left out),
    live on `BAG_UPDATE_DELAYED`. Shown as a bag icon and free/total, no words (0.3.109, the user). While
    items wait in the mail, an arrow (the game's `ChatFrameExpandArrow` texture: its fonts have no "→") and
    the free/total after taking them all, one slot each (gear does not stack): `12/26 → 4/26` (0.3.110, the
    user). Below 0 it is the slots missing as a negative (`-3/26`), red with the alert sign after it.
91. **Tables show every column; the Ledger fits its tables** (0.3.110). `Widgets.List` made 10 cells a row,
    so the 11th column of Accuracy, By band (then Profit difference) was never drawn, while its width still counted
    and squeezed the first column ("Uncom..."). It now has 12, and `SetColumns` refuses more than it has (so
    does `Widgets.CardList`) instead of cutting them. `list.neededWidth` counts the first column at its full
    width even where the list cut it. The Ledger window is as wide as the tables on show need, at least 860
    (`f.FitWidth` of `Widgets.Window`: width and resize bounds); its height stays the player's. 0.3.114: the
    bounds are set first, then the width. 0.3.110 to 0.3.113 set the width first, while the bounds made at
    build still held it at 860; a client that keeps a frame inside its bounds on `SetWidth` leaves it there,
    and the last columns of By band (then Profit difference, Actual profit) do not fit and are left out. The
    stand-in did not model the bounds. Not yet measured in the client: the layout dump (94) shows it. 0.3.124: each width
    change also makes the window's clamp rect again (98), so a wider Ledger still keeps 40 px on the screen.
    0.3.136: at most the screen's width (`Widgets.ScreenWidth`, UIParent's width); the other windows fit too (107).
92. **The version in the title bar** (0.3.110, the user): every window made by `Widgets.Window`, and the main
    window, shows `v<version>` (`ns.VERSION`, from the TOC through `C_AddOns.GetAddOnMetadata`) at the left
    end of its title bar (`f.TitleBg`), small and dim (`GameFontDisableSmall`). Where it would come within
    12 px of the centered title at the window's smallest width, it is left out (`Widgets.TitleVersion`).
93. **Buy Top** (0.3.111, the user; 0.3.112; "Buy Top" since 0.3.129): a button at the bottom right of the main
    window, left of the resize grip, on every tab. One click buys the single best auction of the Scan List by the
    active sort, from any row
    (`UI.TopDeal`): of every auction not being bought, the one with the highest Average profit (profit sort) or
    Avg return (return sort; named Expected profit and Return until 0.3.152, 116), each auction's own (`d.profit`, `Scanner.Return`); ties go to the other number, then the
    lower buyout, then the auction ID. Not the top row: after the best auction of a row of several is bought, the
    next click can buy another item's auction before that row's dearer ones (0.3.111 followed the row, a fix of
    the user's intent in 0.3.112). The list does not move. When the gold is short for the best auction, the click
    buys the best one the gold covers, and the tooltip names the skipped one. It goes through `Scanner.Buy`, as a
    row's Buy: the click is the hardware event, the scan holds, a busy auction house gets it as soon as it is
    ready (65); while it is busy, "..." and off, the click does nothing (105j). Off, with the reason in its tooltip: auction house
    closed, no gear scan yet, the list empty, every deal being bought, not enough gold for any (the best one is
    named). Its tooltip shows the gear and the deal's lines of what the click buys (`UI.AddDealLines`, as a Gear
    row's: Item level, Buyout, Expected value, Expected profit, Return, Loss chance, Time to sell, Return per day;
    since 0.3.152 the outcomes and averages of 116f),
    (0.3.134, 105: while a click waits for the auction house, Buy Top is for that auction, "..." and off with the
    reason, then "Buy now", lit; 0.3.142: "..." with the reason while the auction house is busy, 105j),
    and follows the list while it shows. Above the button, right-aligned to it (0.3.112, the user): the icon and the
    link of the gear the next click buys, one line, at most half the room left of the button, cut there; empty
    while the button is off; the mouse on it shows the game's tooltip of the gear and the same deal lines (0.3.129,
    the user: one function for the row and for this, so both always match). It sits between the button's top and the
    list's bottom (37 to 51 px above the window's bottom, over the footer's first line), so the list keeps its
    place.
94. **Layout dump for the agent** (0.3.114; complete enough to draw in 0.3.119): on `PLAYER_LOGOUT` (logout and
    /reload; the game writes the saved variables right after) `Layout.lua` walks every Salvager window that exists into
    `SalvagerDB.layout`, replaced each time: `{ version, time, entries, size, full, screen = { w, h, scale, eff },
    hidden, windows = { [name] = { shown, w, h, x, y, scale, eff, view, regions, lists, dropped, rowsDropped } } }`
    (`screen`: `GetScreenWidth/Height`, UIParent's scale and effective scale; a window's `x`, `y` are its left and
    top; all sizes 0.1 px, as strings).
    A region is one tab-separated line: path key (parent key + the field name, the frame name, or `c<i>` / `r<i>`),
    type, flags (S shown, V visible, T text cut, D disabled control, C checked, K clips its children), left,bottom,width,height, text (in
    full while visible, else 80 characters), then `k=v` fields where they apply: `f` font size, `j` justification
    (L C R), `c` text color (FontString, when not white) or vertex color (Texture, when not white) as `rrggbbaa`, `sw`
    the text's own width as the client measures it (`GetUnboundedStringWidth`), `d` draw layer (BG BD A O H), `ct` a
    color texture's color, `tex` the texture's atlas or file name (last part, 40 characters), `a` alpha below 1,
    `fl` frame level, `bg` and `bd` backdrop and border color. The client has no getter for a color texture: a
    `hooksecurefunc` on the shared texture methods' `SetColorTexture` keeps it in a weak table.
    Each `Widgets.List` also has its own record: `w`, `needed` (`neededWidth`), `offset`, `count`, columns as set
    (title, width), `set` and `hidden` (95), `cells`, `rowsShown`, each title (text, shown, width, cut), and `rows`:
    every row on screen (not hidden, not scrolled away), `{ n = data index, rect, cells, parts }`; a cell is flags,
    width, text, rect, then the `k=v` fields (the first three as the 0.3.114 `row1`, which `rows` replaces); `parts`
    are region lines of the row's open sign, icon, warning sign and button. The list's own regions and children are
    walked, its rows and title help areas are not. Hidden frames are not opened; depth 8, 3000 regions, windows on
    show first. Past 600 KB the regions go, from the last window, then the lists' rows, from the last window. Each
    window in `pcall`: a failure is `{ error = msg }`. No chat output, no option.
    `make layout` (`scripts/layout.py`, Python standard library): finds the newest
    `<ADDONS_DIR>/../../WTF/Account/*/SavedVariables/Salvager.lua` on `INSTALL_HOST` (PowerShell over SSH), copies it
    to `.agents/tmp/layout/` (mode 0600), draws each window that was on show as `<window>.svg` and `.png`
    (`rsvg-convert` with DejaVu in Docker, image `salvager-layout` from `scripts/layout/Dockerfile`; texts at the
    client's measured width, WoW color codes, coins as colored dots, other inline textures as squares) and prints per
    window: texts cut, texts wider than their box or cell, regions outside the window, the window partly off the
    screen (allowed, 98) or past its clamp, controls and texts that overlap (a text button counts by its frame, a button without text by its art outside the
    highlight layer), lists narrower than their columns need. `--file <path>` draws a local copy. It is the way to
    see a window: /reload, `make layout`, read the PNG, instead of asking the user for a screenshot.
95. **Column chooser** (0.3.117, the user): every table with column titles (`Widgets.List`, the Odds cards of
    `Widgets.CardList`, the main window's Gear and Materials tabs) has a small button at the right end of its title
    band, over the scroll bar, where the titles end (`Widgets.ColumnChooser`): three gold squares stacked (the game
    fonts have no vertical ellipsis). Tooltip "Columns". A click opens a menu under it in the drop-down look: one
    check row per column (its title, without the sort arrow, `col.key`), ticked = shown; a click shows or hides the
    column at once and the menu stays open; it closes on a click outside, on Escape (the keyboard is not taken in
    combat), or on the button. Last row: Show all (off when nothing is hidden). The first column and the buttons'
    column (Buy, Post) are ticked and greyed, the reason in their tooltip. Saved in `SalvagerDB.columns[setId][title]
    = false`, per column set (`SetColumns(cols, setId)`: the COLUMNS key in the Ledger, `market.<view>`,
    `reports.<table>`, `breakdown.item/band`, `stand`, `post.market`, `odds`; `deals` and `materials` in the main window,
    `materials` shared with the Materials window), by title, so a reorder keeps it; unknown titles are ignored. A
    hidden column takes no width: `neededWidth`, the Ledger's `FitWidth` and the Materials window follow the visible
    columns; rows, headings and grouped rows hide the same cells. A hidden sort column keeps the sort; its arrow is
    not shown. Not covered: Limits (its columns go in pairs under Armor and Weapons, two hold input boxes) and the
    Log (no titles). The layout dump (94) has per list `set` and `hidden`, and `hidden[set]` as saved for every set.
    No option and no slash command: Show all is the reset.
96. **Deposits lost in the forecast** (0.3.122, the user, 2026-11-26). The Expected value of gear is net of the
    deposits the auction house keeps on expired and cancelled auctions (70d): per material, deposits lost ÷ units
    sold over the last 30 days (since 0.4.0 every sale, weighted by age, 118a), as a share `k` of the deposit of one unit in one post (`Ledger.DepositRates`;
    one unit's deposit = your posts of it, deposit ÷ units, else `CalculateCommodityDeposit` for one unit at your
    post duration, `ns.UnitDeposit`). Under 5 sales `k` is pulled toward all materials together, and that toward 1,
    as the sell price ratio is (3); with no data `k` = 1: one post's deposit lost per unit sold. Each result
    costs chance × units × `k` × the unit deposit (`Model.Value` `deposit`, `ns.DepositPerUnit`); Lose % uses the
    same. The material's tooltip shows its sell price ratio with its sales count ("few sales" under 5) and the
    deposits lost per unit sold. Measured 2026-11-26 on the user's data: 16 copper lost over 94 sales (Soul Dust
    0.016 c, Greater Astral Essence 0.125 c per unit sold). With the sell price ratio, it lowers the Expected
    profit of the 377 disenchants in Accuracy by 1.2% (165 236 to 163 187 copper) against an Actual profit of
    123 128: the forecast's gap to Actual profit (−25.5%) is mostly Disenchant value against Expected value
    (EV 719 040, DV 687 939) and price moves between the disenchant and the sale (SV 676 932), not the undercut
    or the deposits.

97. **Sessions and the statement** (0.3.123, the user, 2026-11-26; `Statement.lua` pure, `Gold.lua` glue,
    `SalvagerDB.sessions`).
    - a. A session runs from login to logout. `PLAYER_ENTERING_WORLD` with `isReloadingUi` keeps the open session
       (`sessions.open`, saved); any other load closes it and starts one. `PLAYER_LOGOUT` (logout and /reload; the
       client does not say which) keeps the time as the session's last; every change of gold or of the ledger does
       too. So a session whose logout was never seen (a crash) is closed at the next login at its last known time.
       Another character's login closes it as well. At most 200 closed sessions.
    - b. Stock snapshots (`sessions.snaps`, at most 1000): `{ t, v, c }` at each session start and at each
       `PLAYER_LOGOUT`. Stock value (`Statement.StockValue`): every unit in the ledger's stock (bags, bank, listed) at
       what one unit is worth to the forecast (0.3.124, `Model.UnitValue`, `ns.UnitValue`: price × sell price ratio ×
       (1 − cut) − deposits lost per unit sold, never below 0; 3, 96), as the Reports' Materials view values what is held
       and listed, so every report agrees (0.3.123 counted price × (1 − cut)); gear bought and not disenchanted yet at its
       expected value at purchase (`ev`). Without a price or an expected value, at its cost (no gain, no loss). Cost:
       the stock's known cost plus what the gear cost; units with no recorded cost count at no cost.
    - c. A sale made while you were away (`away = true` on the sale record): a sale first known from its mail when
       that mail was sent before the session started (sent = now − (30 − days left) days), or a sale seen sold at the
       first read of your auctions since the session started whose money is due less than an hour after the start
       (the money comes about an hour after the sale, `Gold.MAIL_DELAY`; not measured on Forever).
    - d. The deposit given back: a sale's mail money beyond the sale after the cut is kept on the sale (`back`,
       `backAt`, `Ledger.SalePaid`), measured from the mail, not assumed.
    - e. The statement (`Statement.Compute`) for a time `from`..`to` (both included) of one character:
       Sales = Σ net (after the cut) of sale records booked in the time, not away; Cost of what you sold = Σ their
       booked cost; Deposits lost = Σ deposits of the lost records (expired, cancelled); Cancel fees = the journal's
       "cancel" kind. Trading profit = Sales − Cost − Deposits lost + Cancel fees (which are negative). Sold while
       you were away = Σ (net − cost) of the away sales. Stock change = (v − c) at the end − (v − c) at the start:
       the end is the stock now while the time runs to now, else the last snapshot at or before `to`; the start is
       the last snapshot at or before `from`, else the first one in the time ("since <date>": the start is not
       known), else none ("not known"). Total = Trading profit + Sold while you were away + Stock change. Gold not
       from trading = the journal's kinds other than buy, sale, deposit, cancel and other auction house, by kind.
    - f. Check against your gold: gold at the start (`Journal.Summary` start) + money in the mail at the start →
       gold at the end + money in the mail at the end. Money in the mail just before a time t (`Statement.MailAt`) =
       Σ net of sales booked before t and paid at or after t (unpaid ones: their unpaid units). Change in gold and
       mail = (gold + mail at the end) − (gold + mail at the start). Explained = all sales of the time (away ones
       too) + deposits given back + gear bought + deposits paid + cancel fees + other auction house + gold not from
       trading (the last five from the journal). Not explained = change − explained; 1s or less counts as none
       (grey), else it shows in orange with "!" and a tooltip: a record is probably missing. The brief named "sales
       collected"; with the mail on both sides that would count the money in the mail twice, so the sales booked are
       used (they go into the gold or the mail).
    - g. Words and colors: no trading jargon in the statement; every line has its help on hover (`row.tip` of
       `Widgets.List`) and reads without it. Green or red only for real gold (Trading profit, Total, Gold not from
       trading, Change in gold and mail, each change of gold); the stock's change is green or red too (0.3.133; it was grey as it rests on today's prices).
    - h. (No heading rows since 0.4.22, 152c.) Layout (0.3.126, the user: "align the table to the right like a regular statement"; UI.md Statements, from
       established practice): a two-line heading, what it is and for whom ("Gold statement of <character>"), then the
       period ("This session: 11-26 18:49 to now (1 h 10 min)", a past session, a range, or "All time: every record
       kept"). The label column takes the free width and the amount column ends at the table's right edge
       (`cols.statement` in `Widgets.List`; `list.amountsRight`). Sections are heading rows with the gold band and no
       amount: Trading; How much richer you are; Gold not from trading; Check against your gold; What your records
       explain; Not explained; Sessions (72). Their lines are one step in (14 px); each total is at the heading's level,
       in bold (12 pt, `row.bold`; its width measured at 12/10 of the small font), with a rule over the amount
       (`row.rule = "total"`); the bottom lines (Total: how much richer you are, the statement's; Not explained, the
       check's) have a double rule under them too (`"final"`). No "=" lines (0.3.123 had them). Every total is the sum
       of the lines above it since its heading, so a total used again is carried down as a line ("Trading profit, from
       above"; "Change in gold and mail, from above", "Less explained by the records"), and the balances of the check
       are signed lines (gold and mail at the end +, "Less gold at the start" -). One sign rule on every amount: + came
       in, - went out (zero has none). Amounts show every coin under the largest one with two digits
       (`ns.MoneyColumn`, `Util.FormatMoney(c, icons, true)`: "12g 05s 00c"), so the coins line up; the other Reports
       tables use the same form (UI.md Tables 9). The hyphen is the minus sign: the game font's U+2212 is not known to
       exist. The Reports tables' totals row (Profit, Materials: "Total", was "All" at the top) is the last row with a
       line over it, in bold (Tables 13); all Reports rows are 22 px, as the other tables (was 20).
    - i. Limits: the ledger is account-wide and the gold journal per character, so another character's sales show
       as Not explained; a sold auction's mail delay is a guess; Clear history removes the records older statements
       are built from (the closed sessions keep their Trading profit and Total once shown).
98. **Windows can go partly off the screen** (0.3.124, the user, 2026-11-26), to get them out of the way. Every
    movable window (`Widgets.Window` and the main window) stays clamped to the screen, but its clamp rect
    (`Widgets.ClampToTitle`, `SetClampRectInsets`) is turned inside out: its left edge 40 px left of the window's
    right edge, its right edge 40 px right of the window's left edge (`Widgets.ON_SCREEN`), its top the window's top,
    its bottom 24 px under it (`Widgets.TITLE_H`). So a window goes off the left or the right side until 40 px of its
    title bar are left, never above the top, and down until only its title bar is left. Made again on every size
    change (`OnSizeChanged`, the width fit of 91 included). Places are kept as before. `/salv windows reset` puts
    every window at its default place (`Widgets.ResetWindows`: the center, the main window 200 px right of it where
    the screen has room), built or not, and says so in the chat; the "Salvager" button on the auction house is not
    a window and keeps its place. Not yet seen in the client: the client clamping an inside-out rect edge by edge is
    assumed (the frame API documents the insets, not this case).

99. **Result rates from your own disenchants** (0.3.125, the user, 2026-11-26). Per band (quality, gear type, item
    level band) and Salvager state (`salvager` of the disenchant record), the forecast blends your results with the
    table as a prior (`Model.Blended`, `Ledger.Results`, `ns.Outcomes`): the table counts as `Model.RESULT_PRIOR` = 50
    disenchants. Each (material, quantity) gets the weight K × the table's chance of the material × the table's chance
    of that quantity (min..max equally likely; with the Salvager, dust and essence one more with `salvagerChance`),
    plus the times you got it. A material's rate = (K × table rate + your hits) ÷ (K + your disenchants); its
    quantities follow the same counts (a Dirichlet with the table as its mean); a material the table does not have
    comes in with your hits only. With no results the blend is the table, to the copper. Average value
    (`Model.Value`: chance × mean quantity × unit value; the mean quantity is an average, never shown as an outcome:
    the outcomes are whole units, 116), buy limits, Deals, Loss chance (`Model.LossChance`: each
    quantity's own chance), the Odds, the Market's disenchant value and a disenchant's `planned` value use it, with
    your results with the Salvager when buying counts its bonus and without it otherwise. Cautious pricing still
    takes the table's lowest amount. "few results" under `Model.FEW_RESULTS` = 50 of yours (the table still weighs
    more). Since 0.4.0 (118): your results are weighted by age (n, hits and quantities are weights, `count` the
    disenchants), and with the Salvager the table's quantities of each result follow the learned Salvager shape of
    its material kind in place of "+1 with `salvagerChance`"; "few results" and observed (116c) use the weight. Measured 2026-11-26 on the user's data, at the saved prices, Expected value table → blend: Uncommon Armor
    26-30 with the Salvager (251) 1631 → 1634 c; without (50) 1292 → 1233 c (−4.6%: essence 10% of the time, table
    20%); 31-35 without (31) 1437 → 1459 c; the other bands under 15 disenchants move 0.3% to 2.5%. Loss chance at
    the buy limit moves at most 3 points. Limits: results are not judged for their Salvager state beyond the record
    (a result above the table marks it "with Salvager", 74b, which leans that side up a little: 10 of 266).
100. **Time to sell and Return per day** (0.3.125, the user, 2026-11-26). Time to sell of a material
    (`Ledger.TimesToSell`, `ns.TimeToSell`): from the post to the sale, the median by units × weight by age of its
    sales (118; until 0.4.0 the sales of the last 30 days), pulled toward all materials under 5 (weighted) sales (as
    the sell price ratio, 3). The deposits lost per unit sold (96, `Ledger.DepositRates`) weigh the same way. The post is the sale's
    `postedAt` (kept from 0.3.125 when a sale is seen sold, from `SalvagerDB.posted`), else the last post of that
    material at that price each before the sale; sales of posts not made through Salvager do not count. The sale is
    at its money's due time less `Ledger.MAIL_DELAY` (1 h) when known, else when it was booked (a sale known from its
    mail only counts late). Unsold posts do not count, so it is the time of what sold. Shown in the Materials list
    (35) and the material's tooltip. Return per day of a deal (`Model.DaysToSell`, `Model.ReturnPerDay`,
    `Scanner.ReturnPerDay`): Return ÷ days, days = the time to sell of the band's materials weighted by their part of
    the Expected value, at least 1 day. In the deal's tooltip with that time, not a column: on the user's data
    (2026-11-26, 91 of 98 sales matched to a post) materials sell in minutes (median 1.4 min over all, Soul Dust 1.4 min
    over 36 sales, Large Glimmering Shard 3.3 min over 7; the slowest sales took 1 to 4 h), so every deal counts 1 day and
    Return per day equals Return; a column would repeat Return (UI.md Tables 1). The deal sort stays as it is (73).
101. **One order and one look for every window** (0.3.128, the user, 2026-11-26: "Menu tabs first, then subtabs,
    then filters"; UI.md Controls). From the top: title bar with the close button; tabs (`Widgets.Tab`: the game's
    `PanelTopTabButtonTemplate` where the client has it, else a flat tab, the selected one lighter with gold edges
    and joined to the content); subtabs (`Widgets.Subtab`: segments of a segmented control, a box with a grey edge and dark fill, the selected one gold fill and edge, a lighter fill under the pointer; until 0.3.134 text with a gold line, which the user found did not read as clickable); the
    view's filter row (`Widgets.Dropdown`: `WowStyle1DropdownTemplate` where the client has it, else a dark field
    with the game's dropdown arrow; each with its label at its left); the content; the footer (status left,
    actions right, Cancel last). Rows are `Widgets.Bar`s; every control carries `uiKind`, which the layout dump
    writes (`k=`) and `make layout` checks (UI.md Controls 14). Per window:
    a. Main: tabs Gear and Materials (Deals until 0.3.129; Limits is a window now). Gear: a "Scan settings" block
       (heading, the Scan, Buy and Levels rows; Scan once: Gear, Materials, Both from 0.3.129), then the list. Materials: a filter row ("Only materials with my data"; Scan owned and
       Pop out at its right end), then the list. (Since 0.4.0, 127d: no window buttons in the footer, they are on the
       always-on mini panel; Options is a gear in the title bar; the texts wrap.) Footer: two lines of text (the last scan and the closest item at
       the left; the status (the gold until 0.3.133) at the right of line 1, the next item to buy at the right of line 2), and
       a row of buttons: Auction house, Ledger, Reports, Market, Limits, Log, Options at the left (Disenchant after Market
       since 0.3.146, 112); Play, Stop and
       Buy Top at the right (Play and Stop one toggle since 0.3.137, 108b). 0.3.134 (the user): left of Play, two readouts (text, not buttons): the gold (coins,
       moved from the footer's upper line) and the bag space (`LedgerWindow.BagText`, the Purchases view's, with its
       help), each as wide as its widest value, live on `PLAYER_MONEY` and `BAG_UPDATE_DELAYED`. The smallest width
       is 940 (880 in 0.3.134, 800 before; 0.3.135: the gold readout sized for the gold cap, 214748g 36s 47c, and the bag space for three digits) so the row fits (`bar.used`). Nothing on the tab row but the tabs (the gold, the pop-out and the window buttons left
       it).
    b. Limits window (`LimitsWindow.lua`, new): the table of the old Limits tab (columns "Armor: recommended",
       "Armor: limit used", "Weapons: recommended", "Weapons: limit used"; the limit boxes over the "limit used"
       cells); footer: cautious pricing note at the left, "?" at the right. Kept open with the others (24).
    c. Ledger: tabs; subtabs (Sales: Open and sold, History, Competition (0.3.138, 109); Purchases: All purchases, Not picked up, Current batch); the filter
       row (Purchases' first subtab: Search, Gear, Quality, Bands, Show (the "Not disenchanted" check box until
       0.3.136); the third subtab, Current batch, since 0.3.136, 107; Accuracy and Odds: Gear,
       Quality, Bands, Salvager; Odds also "Only bands with my data"); the tables; footer, two lines (0.3.130: one line
       cut the totals in Sales): the totals line with its chart button, the whole width; under it, at the right, the
       view's part: Check undercuts and Cancel undercut (Sales), the bag
       space (Purchases), Pop out (Odds; the Odds left the Ledger in 0.3.148, 114a). The totals line was above the tabs, the pop-out next to the Odds tab, the
       undercut buttons and the bag space on the subtab row.
    d. Odds window: two filter rows under the title bar (the filters; "Only bands with my data"), then the cards.
    e. Materials window: filter row ("Only materials with my data", "?" at its right end); footer: status at the
       left, Scan owned and Scan materials at the right (they were on the top row).
    f. Market: tabs; filter row "Time"; the list and the chart (the Time dropdown was on the tab row).
    g. Reports: its tabs, Gold subtabs and filter row on the same widgets (the order was already right, 0.3.126).
    h. Log: filter row "Lines" (a dropdown; it was a button that cycled); footer: the count at the left, Clear at the
       right.
    i. Post: footer: Undercut lowest and Break-even at the left (under the price), Post then Cancel at the right end.
    j. Breakdown, Stand, Options: no tabs or filters; unchanged. Every window closes with Escape (`UISpecialFrames`)
       and has the close button at its top right.
102. **Gear details window** (0.3.129, the user; `GearWindow.lua`, "Salvager Gear Details"): a click on an auction's
    row in the main window's Gear tab (a single auction, or a row inside an opened group; a group heading still
    opens and closes) shows that auction; a click on another row replaces it. Fixed width (620), the height is the
    player's, its place remembered, Escape closes it, it closes with the main window. Content, a report from the top:
    the heading (icon, the link with the game's tooltip on hover; quality, gear type, item level, band; "this
    auction, as of the last scan"); "The deal" as a statement (Expected value of one disenchant +, Buyout -, Expected
    profit as the bold total, green or red like every signed amount, 0.3.133); "Return and risk", one row (Return, Loss chance, Buy limit, Limit set
    by: Min profit, Min return, You (Limits) or Max price; Time to sell, Return per day); "How the Expected value is
    built" (`Model.ValueBuild`: one row per result with Rate used, Quantity used, Value each = price × sell price
    ratio after the cut less the deposits lost per unit sold, Part of the value = their product; the total "Expected
    value, now" last; the title says how many of your disenchants of the band the rates rest on, "few results", with
    or without the Salvager, and when prices moved since the scan); "Your history with this gear and its band"
    (`Ledger.Profits`, all time: Disenchanted, Paid, Sold value, Profit, Return); "Other auctions of this gear in
    the list" (Buyout, Expected profit, Under the limit by, State). Footer: Buy (the row's path, `Scanner.Buy`; off with the reason: being bought, gone from the list, auction house closed, not
    enough gold) at the right, Close last. When a scan replaces the auction's row, the window follows it by auction
    ID; when the auction leaves the list, the window keeps showing it (UI.md Actions 4) and Buy says why it is off.
    0.3.136: at least 620 wide, wider where its tables' columns need it (107; the Return of "Your history" was left
    out at 620 with long amounts). 0.3.152: "The deal" says Average value and Average profit, and "What one disenchant
    gives" (the whole-unit outcomes) replaces "How the Expected value is built" (116f).
103. **Headings that open and close, one way** (0.3.129, the user; UI.md Tables 15): every table with groupings:
    the main window's gear groups (they start closed), Reports' Gear Bands, Market's Disenchant value, Breakdown's
    bands, the Limits window's qualities, Ledger Purchases (start closed), Accuracy and the Odds cards. An arrow at
    the left of the heading (`Widgets.GroupArrow`: the game's gold arrow, right = closed, down = open; it was a plus
    or minus sign), the whole heading row is the click target with the hover highlight (a heading card's whole
    title band), a closed heading keeps its totals. `ns.HeadingToggle(row, state, key, changed, closedFirst)` sets
    the row's `open` and `onClick`; `ns.GroupedRows` uses it; the state is saved per table in
    `SalvagerDB.groups[<table>]` (`ns.GroupState`: "main.gear", "reports.bands", "market.value", "breakdown.bands",
    "limits"; Accuracy, Odds and Purchases keep theirs in their filters, as before). 0.3.136: Purchases' day and
    status headings (open first, `purchaseFilter().collapsed`) and Current batch's status headings ("ledger.batch",
    open first), 107.
104. **Gear and materials** (0.3.129, the user; UI.md Words 1): what the player buys and disenchants is "gear"
    everywhere he reads it (window titles, tabs, columns, help, tooltips, chat, slash help, README); "item" stays
    for a game item in general and in "item level"; what a disenchant gives is "materials". Window titles are
    "Salvager <Name>", the name capitalized (UI.md Layout 10): Salvager Ledger, Reports, Materials, Market, Log, Odds,
    Options, Breakdown, Limits, Post, Stand, Gear Details. The log keeps "item <ID>" in its lines (the Log window
    shows the name in its place). Expected profit and Return in the Scan List (the profit range and Avg return since
    0.3.152, 116e): the one the list is sorted by
    (it drives Buy Top and the order) is green when it gains, red when it loses; since 0.3.133 the other too (0.3.132, the
    user: 0.3.129 made both grey). The same in the row's and Buy Top's tooltips. A click on the gear above Buy Top
    opens its Gear Details, as a click on its row does.
106. **Specs that see a cut text** (0.3.135; UI.md Layout 6, Tables 2). The stand-in (`spec/wow.lua`, layout mode:
    `wow.install({ layout = true })`) models sizes, anchors, rects and text widths: a character is a share of the
    font size (Friz Quadrata, fitted to texts the client sized to their own text in the layout dump: 12 and 10 pt,
    within 8 %, each class rounded up about 4 %); color and link codes take no room, an inline texture is as wide as
    its size. `spec/fit_spec.lua` opens every window, clicks every tab and subtab, at the smallest and the default
    size with long data (9999g 99s 99c a unit, long gear names, every material, a full log), and fails on a cut text,
    two controls of a row that overlap, a text or a control outside its window, and a table (or an Odds card) whose
    last column does not end at its right edge (default size). A text that may be cut says so: `fs.canCut = true`
    (the first column of a table, "..." and the full text on hover; the main window's two status lines, cut at the
    next control). A table keeps its first column at least as wide as its text, up to 90 px: a column that would
    leave it less is left out, from the right (was: the first column down to 40 px, its text unreadable).
    `FIT_DEBUG=1` lists the columns left out. 0.3.136 (107): at the default size no table leaves a column out (on a
    1920 wide screen); at the smallest size one may, and then its note must show.

105. **Purchases during a scan** (0.3.134, the user, after nine lost clicks on 2026-11-26 23:29–23:30). (Its
    sending and holding rules are part of 137, Requests, since 2026-11-28; the measured facts and the rules a, c–h,
    j–n stay as written; b and i are replaced by 137h.) Measured in
    the log of that day: 1 purchase of 147 went through when clicked after a gear scan had sent its browse and
    before the item was searched again; the clicks of 23:29:14–23:30:06 (during the Rare Weapons browse, and after
    it before Azure Silk Hood was searched again) got no answer, and every click after the hood's search at
    23:30:16 went through. So **a browse makes the item searches held so far stale: a purchase of an auction found
    before it gets no answer, no event.** (The client keeps a search per item: other items' searches do not.) A
    purchase sent while the auction house is busy is lost too (65). The game needs a click per purchase
    (`buyResendBlocked`, 74c), so nothing can be sent again for the player. The rules:
    - a. Every browse, ours or another window's (`SendBrowseQuery` hooked), adds one to `Scanner.browseEpoch`;
       each deal keeps the count of its search (`epoch`).
    - b. Where the mouse is holds nothing (0.3.142, the user: "Don't stop the scan while my mouse is over it").
       0.3.134–0.3.141 held every request while the mouse was over the Scan List, Buy Top or Gear Details
       (`Scanner.Aim`, 1 s after it left); measured in his log of 2026-11-27: Uncommon Armor 45 s (was 36),
       Uncommon Weapons 33 s (was 4.5), Epic Armor, one page, 29 s and 19 s, a browse of 658 listings 87 s, the 20
       gear checks 81 s (were 27–29). Now a new pass (`nextPass`), the next page, the stall watcher's resends,
       searches (gear, materials, your auctions, undercut checks), cancels and posts wait for `Scanner.Buying()`
       only: a click a moment ago (1 s; 3 s while Play runs the Live scan, 122e), a click that waits for the auction
       house or its search, "Buy now"
       offered (20 s at most), a purchase on its way (g). A click during a browse buys through c–e.
    - c. A click with the auction house ready and the search current sends the purchase in the click.
    - d. A click on a stale deal does not send it: its item is searched first (`Scanner.Recheck(deal, true)`:
       first in line and past every hold); with the answer, its Buy says "Buy now" (lit) and the chat says
       "auction house ready: click Buy now for <gear>"; that click sends at once. Gone from the answer: the row
       goes, and the chat says so.
    - e. A click with the auction house busy (`IsThrottledMessageSystemReady` false) does not send it: the row
       says "...", everything holds, and at `AUCTION_HOUSE_THROTTLED_SYSTEM_READY` (or a check each tick) its Buy
       says "Buy now", as in d. Without `buyResendBlocked` the old automatic send stays (65).
    - f. The same on the row (a group's Buy is for its waiting auction), Buy Top (it is for the waiting auction
       first) and Gear Details. A wait is said in the chat when it starts; after 10 s without the auction house
       it is dropped and said; a "Buy now" nobody clicks lapses after 20 s, so the scan goes on.
    - g. A purchase sent with no answer in 3 s (was 10 s, without a word for that long) is said: "no answer yet
       for <gear>: click Buy again if it is still listed"; its row is free again and a late answer is still booked
       (`dropped`). Since 0.3.142 the auction house answers them in order, so only the oldest one's clock runs, from
       its click or the answer to the one before it, whichever is later (purchases answered 1 s apart are not called
       lost; until then one fresh purchase kept older ones from being given up at all, up to 11 "on their way"). An
       auction on its way is not sent a second time.
    - h. Every click is logged: ready or busy, aiming or not, search current or stale, and what is in flight (the
       search sent and its age, the browse pass and its pages, the last browse's age, purchases on their way), so
       the next failure can be measured. Not yet measured in the game.
    - i. Search on hover (0.3.140, the user: Buy Top cycled between "Buy now" and "Buy Top"): every click on a deal
       whose search a browse made stale needed two clicks (the search, then "Buy now", which lapses after 20 s
       back to the plain label). Now the deal under the mouse (its Gear row, Buy Top or the gear above it, Gear
       Details) is searched again the moment the mouse is there (`Scanner.Prefetch`, once per gear and browse, first
       in line past the hold), so the click that follows is on a current search and buys at once. "Buy now" stays
       only for a click faster than that search, or one while the auction house is busy. The search goes for the
       deal under the mouse anywhere over its row, Buy Top or Gear Details; it holds no scan (b).
    - j. Never sent while busy (0.3.142, measured 2026-11-27 04:00–04:16: 224 Buy clicks, 106 bought, 132 on a busy
       auction house, 30 of them on "Buy now" while it was busy again, and those were sent and lost). A "Buy now"
       click while busy sends nothing and stays "Buy now". Buy Top while busy (`Scanner.BuyBusy`) says "..." and is
       off, its tooltip "The auction house is still answering your last purchase" (or busy with another request),
       and a click then does nothing: no wait, no chat line, one log line per busy spell. Back the moment it is
       ready, so clicking Buy Top again and again buys one auction per answered purchase. A row's Buy keeps e.
    - k. Each scan's end (its gear checks done, or Stop) logs the time it waited for purchases by reason: "scan held
       for purchases: 4.2s (purchase 3.0s, waiting 0.2s, click 1.0s)" or "not at all" (`Scanner.holds`, counted
       each tick while a material or gear scan runs).
    - l. No search right after a purchase (0.3.144, the user: the checks after buying made more delays than they
       solved). Measured 2026-11-27 04:00-04:16: 110 such searches for 106 purchases; 111 of the 132 clicks that
       found the auction house busy came within 2 s after one. The bought auction leaves the list at once; its gear
       is searched again once, when no Buy was clicked for 8 s and nothing is on its way (also after a failed
       purchase).

    - m. One click (0.4.0, the user: "I don't like having to click twice"; measured: 251 of 576 clicks found the
       auction house busy, 153 of them answering the player's own last purchase): there is no "Buy now" any more.
       Every Buy (row, Buy Top, Gear Details) is off, with the reason and its name kept, while the auction house
       answers a request (`Scanner.Ready`, checked each tick), and on again the moment it is ready; a Buy that is on
       buys with one click. A click in the very instant it turned busy sends nothing and leaves nothing waiting. A
       stale search (rare since 105i) shows "..." while its gear is searched again, then a plain Buy.
    - n. Stale against current purchases, measured 2026-11-28 (the user's log of 15:39–21:01, the purchase lines
       of 0.4.1 that name their search): 23 purchases sent, all on a current search (20 bought, 3 "could not buy");
       of 98 Buy clicks, 92 found the search current, 4 stale (each searched again first, none sent on the stale
       search), 2 the auction house busy. No purchase on a stale search since 0.4.1, so the 2026-11-26 fact above
       (1 of 147 went through) still decides: the epoch rule stays, narrowed to the click (d); the search on hover
       (i) is gone (137e). With no look while deals wait (137d) a deal's search stays current while it waits.
107. **Purchases by day, the Current batch, windows that fit their columns** (0.3.136, the user, 2026-11-26).
    - a. All purchases: a "Show" dropdown on the filter row (after Bands) replaces the "Not disenchanted" check box:
       All gear (first), Disenchanted, Not disenchanted (`purchaseFilter().show`: "all", "done", "waiting"; a saved
       `hideWaiting = true` becomes "done" once). The empty table says why for the choice (nothing bought yet;
       nothing disenchanted yet; every piece disenchanted; nothing matches the search and the filters).
    - b. All purchases is grouped by the day the gear was bought (the disenchant's day where no purchase is
       recorded), newest first: a heading "Thu 11-26  12 pieces" with Paid and Expected value (Avg value since
       0.3.152, 116g) of all, Disenchant
       value and Profit of the pieces disenchanted. Under it a heading per status with its count and totals: "Not
       disenchanted" first (what the player acts on, UI.md Tables 4), then "Disenchanted"; one only shows when it has
       rows under Show and the filters. Under those the rows as before: one per item name (ordered by the column
       picked) that opens to each purchase with what it gave. Day and status headings start open, item rows closed
       (per day and status); all in `purchaseFilter()` (`collapsed`, `open`).
    - c. Current batch, the Purchases view's third subtab ("Current batch (n)"): the gear you bought and picked
       up and have not disenchanted, then the disenchants of bought gear whose materials are not all posted
       (`Ledger.Batch`). Purchases still in the mail are in Not picked up only (until 0.3.152; since 0.3.153 in
       the batch too, under "In the mail", 117). The rule: every post made through
       Salvager (`SalvagerDB.posted`: material, units, time) and every sale that came from no such post (posted
       another way: at the sale's time), in time order, takes that material's units of the disenchants made at or
       before it, first in, first out (a post before a disenchant is not its). Then what you hold caps it
       (`ns.HeldCount`: `GetItemCount`, bags and bank, less what the character wears, 0.3.141: worn gear is not in the batch): a material's units left, newest disenchant first, are at most what you hold
       (units converted, mailed or posted another way and not sold yet are gone with it); a gear's purchases left,
       newest first, at most the pieces you hold. A disenchant leaves when none of its units is left; a post that
       expires or is cancelled stays posted (its units come back as stock from elsewhere). Records older than 30 days
       are rolled up (126): their units no post or sale took yet are `archive.head`, taken first. Disenchants without a
       recorded purchase take part in the first in, first out but are not listed.
       Columns: Gear, Item level, Paid, Expected value (EV, at purchase), Expected profit (since 0.3.152: Avg value
       (EV) and "Profit: low - avg - high", 116g), Materials got,
       Disenchant value (DV), DV/EV %, Profit so far (DV - Paid), Not posted yet (units per material), Value now
       (those units at `ns.UnitValue`). Before the disenchant, Materials got says "not disenchanted yet" in grey
       and the other cells after it "-" (not known). Status headings "Not disenchanted" (first) and
       "Disenchanted, not posted" (newest first) with their count and totals, open and close
       (`ns.GroupState("ledger.batch")`); no totals row since 2026-12-02 (the user: "The last row of the pending
       subtab is repeating the info of the group header. Remove the last row."; each heading has its group's totals,
       UI.md Tables 13). Until then the last row was the batch's totals (bold, a line above): pieces and how
       many disenchanted, Paid, EV, Expected profit of all; DV, DV/EV % and Profit so far of the disenchanted part
       against its own EV; the units not posted and their value now. Empty: "No batch: every purchase you made is
       picked up and disenchanted, and its materials are posted." (0.3.153) No new action: the totals' help says to post from the
       Materials window.
    - d. Every window with tables is as wide as its shown columns need, up to the screen width
       (`Widgets.FitTables`, `Widgets.ScreenWidth`): `list.fitWidth` is the narrowest width that leaves no column
       out (the first column with room for its text up to 90 px; a longer first text ends with "..."). Reports
       (at least 890; 1050 since 0.3.145, 111), Gear Details (at least 620), Market (its list at least 370, the window 900 plus what the list
       grew), Materials (as wide as its columns, 84) and the Ledger (91) widen to it. `f.FitWidth` of
       `Widgets.Window`: a window sized only up and down gets exactly the width; a window sized both ways gets it
       as its smallest width (bounds first) and widens when narrower; a fixed one gets the width, and fits again
       after a size change from elsewhere (`onResize`). Measured with the fit spec's long data, 0.3.135 left out:
       Reports Bands Profit, Return, Profit each; Reports Materials Value; the Materials window Sell price ratio and
       Time to sell; Gear Details Return; Market Essences Greater. Only where the screen is too narrow does a table
       leave columns out (from the right), and then a grey note at the right end of its titles says "2 columns
       left out", with the columns and what to do in its tooltip (UI.md Tables 2).

108. **Windows of 0.3.137** (the user, 2026-11-27).
    - a. One toggle for start and stop (UI.md Controls 15, `Widgets.PlayToggle`): the play arrow while off, the stop
       square while on, the tooltip says what the click does.
    - b. The main window's Play and Stop are one toggle, left of Buy Top: stop while a scan runs (`UI.Running`:
       Play's auto scan, paused or not, or a scan once), else play. Pause left the window
       (`Scanner.Pause` stays in the code). With the auction house closed it is off, and so are the Scan once buttons and
       the Post buttons, each with the reason in its tooltip (`Widgets.ReasonTip`, `Widgets.AH_CLOSED`).
    - c. Who opened a window (`Widgets.Window`: `owner`, set when it shows, cleared when it hides; `Widgets.Opener`):
       "main" while the main window shows, "panel" from the mini panel or while the main window is closed. The main
       window's X, Escape and the Auction house button hide the windows it opened (`UI.HideOthers`: every
       `Widgets.windows` frame but the mini panel, each in `pcall`, logged with the count); they come back with it
       (24, 78). The bug the user saw (closing it left the others open) was not reproduced in the stand-in: the
       old code hid a fixed list of names in one loop, so an error in one window's OnHide kept the rest open; the
       log line says the count now. The windows' OnShow and OnHide are hooks (`HookScript`), so the owner hooks stay.
    - d. Minimize (the title bar, left of the close button: the game's "RedButton-Condense" art where the client has
       the atlas, else a "_" button; tooltip "Minimize"): the main window hides alone (`UI.Minimize`), the other
       windows stay, and the **mini panel** shows (`MiniPanel.lua`, "Salvager", fixed size, place remembered): one
       footer row with Salvager, Ledger, Reports, Market, Log (Disenchant before Log since 0.3.146, 112; two columns
       since 0.3.148, 114g). Each opens or closes its window with owner "panel",
       at the auction house or away from it; Salvager opens the main window (at the auction house its full view,
       elsewhere what it can show: the last lists, the settings, scans off with the reason). The mini panel closes
       with its own X and when the main window shows (the main window leads again); Escape leaves it (it is a
       launcher, like the minimap button, not in `UISpecialFrames`).
    - e. The minimap button: away from the auction house a left-click opens or closes the mini panel; at the auction
       house it opens or closes the main window, as before.
    - f. Away from the auction house every window opens and every tab and subtab draws without an error (spec); what
       needs the auction house is off with the reason (UI.md Actions 3).
    - g. The Ledger's Sales footer: a toggle left of Check undercuts repeats the undercut check every
       `Listings.AUTO_INTERVAL` = 60 s (from the end of one check to the start of the next) while the auction house
       is open, so the listings keep being checked after everything is posted. A check starts only when none runs,
       no cancel is on its way, no material scan runs (SDD 71) and no purchase is on its way or aimed at
       (`Scanner.Buying`); else it waits for the next tick. A repeated check says nothing in the chat unless the
       number of undercut listings changed. Off when the auction house closes and not remembered: each visit starts
       with it off (no searches the player did not ask for at this visit). Cancel undercut stays a click.
    - h. The main window's own table (Gear and Materials tabs, not `Widgets.List`): its first column takes the spare
       width, so the buttons' column ends at the list's right edge (UI.md Tables 2; measured in the layout dump of
       0.3.136: about 450 px empty at the right at 985 px). Where the columns need more than the list has, the
       window's smallest width grows to them, up to the screen; past that the first column gives way down to 90 px,
       its text cut with "..." (the full name on hover). The fit spec checks the main window's table too.
       0.3.143 (the user: the window took the whole screen on the Materials tab): the width around the list is a
       constant (`LIST_MARGIN`, 42 px), not the window's width less the list's read live: just after a tab change the
       list's width lags its new anchors, so the old sum added the whole window to the columns' need.

109. **Who undercuts you** (0.3.138, the user, 2026-11-27; `Competition.lua` pure, glue in `Listings.lua`,
    `SalvagerDB.competition`).
    - a. What the client gives (`Gethe/wow-ui-source`, branch `forever`, `AuctionHouseDocumentation.lua`,
       `CommoditySearchResultInfo`): per price line `unitPrice`, `quantity`, `numOwnerItems`, `owners` (a table of
       strings, not nilable), `totalNumberOfOwners`, `containsOwnerItem`, `containsAccountItem`. The game's own UI
       (`Blizzard_AuctionHouseUtil.lua`) shows `owners[1] == "player"` as "You", lists the names, and says "and N more"
       when `totalNumberOfOwners` is above the names given: the list can be shorter than the owners. A name can be
       "" (or "...") until the client knows it. Not measured on Forever yet: how often names are missing, and whether
       one line of many units names every owner. Your other characters' auctions (`containsAccountItem`) come with
       their names and count as competitors (the addon cannot tell them from others).
    - b. Every material search (Check undercuts, the Post window's and Stand's search, a material scan) ends in
       `Prices.Store`, which calls `Listings.Observe`: each line of others (`quantity - numOwnerItems` > 0) under the
       price of one of your live auctions of that material is an undercut. One event per owner of the line (yours left
       out: "player" and your name; "", "..." and owners beyond the names are "Unknown seller", grouped as one
       name), with the time, material, their price each, your price each (the lowest of yours above theirs), the gap,
       their units and your units above them. Not again while the same line (price, units, owner) was in the last
       search of that material.
    - c. Ledger, Sales, third subtab "Competition": one row per name, the most seen first (Name, Times seen, Last seen,
       Materials, Typical gap and Typical gap % (medians), Lowest price seen, Profit lost to them), a heading that
       opens (closed first, `ns.GroupState("ledger.competition")`) to its newest 30 events; a totals row last. Times
       seen and Last seen are the name's all-time count (`names`), which outlives the event cap.
    - d. Bounded: the newest 5000 events and 5000 loss records; names kept with their counts; posts followed 30 days.
       Clear history (88) and `/salv reset ledger` clear it; the backup does not keep it.
    - e. Profit lost to competitors: a post (`Listings.NotePost`) is followed by auction ID with its units in chunks
       { units, first price, competitors }. A cancel (`cancelDone`: known from the read of your auctions, 77a) of an
       auction whose material's last search (30 minutes at most before) had others under its price is an undercut
       cancel: its fee (the cancel cost the game named, a cancel through Cancel undercut) and its deposit lost go to
       the names under it, and its units wait an hour for a post of the same material. That post replaces them, first
       in, first out: its deposit for those units goes to the names that caused that cancel, and its units keep the
       first price of the chain (the price before any undercut) and every competitor of the chain. Units of a
       followed post that sell (`Listings.Read`, seen sold) below their first price lose (first price − sale price) ×
       units to the chain's competitors. Each record is split evenly over its names (Unknown seller gets its share).
       Not counted: units not sold (they are "at stake"), cancels and price moves with no undercut seen, cancels the player chose (Cancel selected, 155), sales known
       only from mail, posts not made through Salvager. Shown red with "-" (UI.md Tables 7).
    - f. (Since 0.4.22 the Sales tab's Competition subtab, no title rows: 152a, d.) Reports, fourth tab "Competition", over the Period filter, with a Material filter (All, then each material
       seen undercut) in the place of the Gear filters: a statement (Undercuts: seen, competitors, material most
       undercut; Profit lost to competitors: cancel fees and deposits, deposits of the reposts, lower sale prices, the
       total; At stake now: undercut auctions (units × gap to the cheapest line of the last search) and reposted units
       under their first price; How you answered: undercut auctions cancelled, reposted after an undercut "n of m",
       the median time from the first undercut of the auction to its repost); a table per competitor (Name,
       Undercuts, Share, Materials, Typical gap, %, Lowest price, First seen, Last seen, Active hours (the two hours
       of the day with most undercuts), Trend (against the period before of the same length: green when fewer, "-"
       for All time), Profit lost to them), each opening to its materials; a table per material (Material,
       Undercuts, Competitors, Main competitor, Typical gap, %), each opening to its competitors. Three tables, one
       inset each (UI.md Tables 3): the statement as tall as its rows up to 45% of the room, then 60/40.
    - g. Not in the books: the statement (97) already counts the deposits and fees; this splits a part of them by
       competitor, plus the lower sale prices, which no statement line shows.

110. **Times in local or server time** (0.3.139, the user, 2026-11-27; `Util.Date` and `Util.ServerOffset` pure,
    glue in `Core.lua`: `ns.Date`, `ns.Clock`, `ns.TimesName`, `ns.TimesNote`, `ns.TimeHelp`).
    - a. Options, "Prices and window": "Times shown in" (a one-choice dropdown: Local time (your computer), Server
       time (the realm)), `settings.timeZone` = "local" (default) | "server". (Since 143: a third choice, "clock",
       Follow clock settings, the default.) A change fires `SALVAGER_SETTINGS`, so
       the open windows draw again.
    - b. Every shown time goes through `ns.Date(fmt, t)`: the windows' times and day headings, the Purchases days,
       the Market's Profit days and its Time of day view, the charts' times, the Competition's Active hours, the
       statements' periods and session names, the chat lines, the backup times and the activity log (its lines
       are text, written on the clock of that moment). Saved times stay Unix time. Periods ("Last 24 hours") are
       rolling, so they do not depend on the clock. A spec (`spec/times_spec.lua`) fails on any other `date(` in
       the addon; the only one left (`Prices.SeedHistory`, which reads back, once, the log of versions before
       0.3.139) is marked "not shown".
    - c. Local time is the game's `date(fmt, t)` (the computer's rules, daylight saving included, for each `t`).
       Server time is `date("!" .. fmt, t + offset)`, with offset = the realm's clock minus UTC: read from
       `C_DateAndTime.GetCurrentCalendarTime()` (year, month, monthDay, hour, minute; in `Gethe/wow-ui-source`
       branch `forever`, `DateAndTimeDocumentation.lua`), as days since 1970 × 86400 + hour × 3600 + minute × 60
       − `time()`; where it is missing, `GetGameTime()` (hours, minutes; `SystemTimeDocumentation.lua`), the
       nearest day (within 12 hours of UTC). Rounded to the nearest 15 minutes (the clock gives no seconds; every
       time zone is whole quarter hours); more than 14 hours away from UTC is not a reading. Read at
       `PLAYER_ENTERING_WORLD` and every hour after (`C_Timer`), so the realm's daylight saving change shows within
       the hour; a change is logged ("server time: UTC+2 (was UTC+1)") and draws the windows again. One offset
       for every time: a time from before the realm's last daylight saving change shows one hour off in server
       time (the client does not give the realm's rules). Until the first reading succeeds, times are local and
       say so.
    - d. Which clock: the help on time titles (Bought, Sold, Collected, Last seen, First seen, Time, Active hours,
       Day) ends with "Times in server time (the realm's clock, UTC+1): Options, Times shown in." (or local time),
       read when the help shows (`ns.TimeHelp`; a title's help text can be a function, `Tables.lua`); a statement's
       period line ends with "times in server time"; a Purchases day heading's tooltip says "Days in server time".
    - e. Day boundaries (the Purchases days, the Market's Profit days, the log's day lines) follow the clock. The
       heading states of the Purchases days are saved per day of that clock.

111. **One material order, and a search on every filter row of Reports and Market** (0.3.145, the user, 2026-11-27).
    - a. Every list of materials is in the Materials window's order: dust, then essences, then shards, each from the
       lowest level up (the order of `Data.MATERIALS`). One rule for all: `Data.MaterialRank(id)` and
       `Data.SortMaterials(list, idOf)` (pure). It orders the Market's Materials, Time of day and Essences views
       (with no column clicked: they started by Change, the biggest rise first; a click on the Material or Essence
       title sorts by that order; a sort saved before is dropped once, `windows.market.materialOrder`), the Reports'
       Materials tab (was: by sale money), the Competition tab's per-material table and the materials under a
       competitor (were: the most undercut first), and the Ledger's Accuracy materials (were: by value). The
       Competition's "Materials" cell (the three most undercut, as text) and "Material most undercut" stay by count.
    - b. A search box (`Widgets.Search`, UI.md Controls 6) is the first control of the filter row: a text box with an
       X at its right end (shown while it holds text) that clears it; Escape clears it too; Enter leaves it. Live (each
       letter), any case (`Widgets.Matches`: color, link and icon codes left out). An empty result says
       "Nothing matches "<text>". Clear the search (the X in the box, or Escape) to see every row."
       (`Widgets.NoMatch`). The Ledger's Purchases search uses the same widget (it had no X and Escape only left it).
    - c. Reports, per view (`windows.reports.search[key]`): All gold changes (what changed the gold), Gear Bands and
       History (the gear's name: the bands add up only the matching disenchants), Materials (the material's name),
       Competition (the competitor table by name, the material table by material name; the statement on top stays
       whole; the competitor totals are those of the rows shown). The Gold statement has none: a statement reads as
       a whole. Where a view has none, the Period is first. The filter row of Gear (Search, Period, Gear, Quality,
       Bands, Salvager) needs 1030 px: the Reports' smallest width is 1050 (was 890).
    - d. Market, per view (`windows.market.search[view]`): Materials and Time of day (the material's name),
       Disenchant value (the band's name, "Uncommon Armor 26-30"), Essences (either essence's name). Profit has none:
       its rows are days, which the Time filter picks.

112. **The Disenchant panel** (0.3.146, the user, 2026-11-27, after TSM's Destroy window; `DisenchantWindow.lua`,
    `Bindings.xml`, "Salvager Disenchant"). The Current batch (107c) in a small window that disenchants it.
    - a. Facts from `Gethe/wow-ui-source`, branch `forever` (read 2026-11-27): `SecureActionButtonTemplate`
       (`Blizzard_FrameXML/SecureTemplates.xml`) has only `OnClick = SecureActionButton_OnClick`. Type "spell" calls
       `CastSpellByID(spell)` for a number (`CastSpellByName` for a name); after any action, when
       `SpellCanTargetItem()` or `SpellCanTargetItemID()`, the attributes `target-bag` and `target-slot` give the
       target: `C_Container.UseContainerItem(bag, slot)` (`target-slot` alone: `UseInventoryItem`; `target-item`:
       `SpellTargetItem`). So type "spell", spell 13262 (`Data.DISENCHANT_SPELL`, the same ID the booking of
       disenchants reads from `UNIT_SPELLCAST_SENT`), target-bag, target-slot: no macro text (no spell name, which
       is localised). The click fires on key down or up after the cvar `ActionButtonUseKeyDown`: the button
       registers "AnyUp" and "AnyDown", so a mouse click and a key both cast once. `UIPanelButtonTemplate` adds
       only OnEnter and OnLeave, so "SecureActionButtonTemplate,UIPanelButtonTemplate" keeps the red button's look
       and the secure click. `C_Container` (`ContainerDocumentation.lua`): `GetContainerNumSlots(bag)`,
       `GetContainerItemID(bag, slot)`, `GetContainerItemLink(bag, slot)`, `GetContainerItemInfo` (`isLocked`,
       `itemID`, `hyperlink`), `UseContainerItem`. Auto Loot: the cvar `autoLootDefault` (`GetCVarBool`);
       `C_AutoLoot` has only `SetUseAutoLootToggle`. Not measured on Forever yet: the cast itself (whether the
       client asks for a target in between); the user checks it in the game.
    - b. In your bags (the top table): the pieces of `Ledger.Batch`'s `waiting` that are in the bags (bags 0 to
       `NUM_BAG_SLOTS`: not the bank, not worn), each slot whose item is a purchase of the batch, at most as many
       per gear as the batch has, armor or weapons of Uncommon to Epic, not `ns.NoDisenchant`. In bag order: the
       first row (with the highlight band) is the next piece. Each piece is paired with the batch's purchases of
       that gear, the oldest first (the one `Ledger.TakePurchase` books). Columns (the Current batch's, one name
       and one help): Gear (icon, name, the item's tooltip), Item level, Paid, Avg value, "Profit: low - avg - high"
       (Expected value and Expected profit until 0.3.152, 116g).
       Gear you did not buy with Salvager is never in it, so a repeated click never aims at your own gear (a copy
       of the same item as a purchase counts as that purchase).
    - c. Results (the bottom table): `Ledger.Batch`'s `done` (disenchants of the batch whose materials are not all
       posted), the last one at the top: Gear, Paid, Materials got, Disenchant value (DV), Profit so far, DV/EV %;
       the totals last (pieces, Paid, DV, Profit so far, DV/EV %). Both tables come from the Ledger's row builders
       (`LedgerWindow.BatchWaitingRow`, `BatchDoneRow`, `BatchTotals`), so the panel and the Current batch agree.
    - d. Footer: the next piece's name ("Next: ...", cut at the count) and "N left" at the left; Disenchant (the
       main action, with the next piece's icon), then Close. Disenchant is the secure button
       `SalvagerDisenchantButton`: after each bag change (`BAG_UPDATE_DELAYED`), a booked purchase
       (`SALVAGER_LEDGER`), a cast and the loot window, it aims at the next piece (out of combat only). Off, with
       the reason in its tooltip and in the footer: while Disenchant casts (`UNIT_SPELLCAST_START` to its STOP,
       FAILED, INTERRUPTED or SUCCEEDED), while the loot window is open (`LOOT_OPENED` to `LOOT_CLOSED`), with
       nothing left (no aim at all), in combat. Before each click (`PreClick`) it checks that the slot still holds
       the piece; else it aims again. Whether the character knows Disenchant is not checked (the game says it).
    - e. Combat: the client locks a secure button and every window that holds one. At `PLAYER_REGEN_DISABLED` (just
       before the lock) the button lets go of its aim and turns off, and the panel closes; at `PLAYER_REGEN_ENABLED`
       it aims again and the panel comes back if it was open (or asked for in the fight).
    - f. Opens by itself: since 0.4.1 only when a batch arrives, and closed by hand it stays closed for the batch
       (130; up to 0.4.0 on every piece more than last seen, `SalvagerDB.disenchantSeen`), not in combat (then
       when the fight ends), owner "panel" (it stays when the main window closes). The first check waits for the
       first bag update after a load, so a /reload does not reopen it. Also: the main window's footer (Disenchant, after Market), the mini panel (before Log), `/salv
       disenchant`.
    - g. A key: `Bindings.xml`, `CLICK SalvagerDisenchantButton:LeftButton` (Key Bindings, AddOns, Salvager,
       "Disenchant next piece"; a mouse wheel notch can be bound too); each press is one cast. The button exists
       from the load (built hidden), so the key works with the panel closed. The help ("?") and the button's tooltip
       say it.
    - h. Auto Loot off: a grey one-line note at the top says the loot window will need a click (the setting is not
       changed).
    - i. Size: 640 × 440 by default, at least 520 × 320, place and size remembered; as wide as its tables need
       (`Widgets.FitTables`). The top table is as tall as its rows up to 45% of the room. A size change and the bar
       only lay the tables out again (`Panel.Layout`); the rows are built on a bag change, a cast or a booked
       purchase (`Panel.Refresh`) (115b).
    - j. Filter (0.3.150, the user): Options, "Disenchant panel": Quality (Uncommon, Rare, Epic), Gear (Armor,
       Weapons), Item level from / to (0 = no limit), in `settings.disenchantFilter`; at least one quality and one
       gear type stay ticked. The panel (and so its auto-open and its button) offers only the bought gear that
       passes (`DisenchantPanel.Passes`: the link's quality, type and item level, else the purchase's judgment);
       it still never offers gear you did not buy. The Current batch in the Ledger is not filtered.
    - k. 2026-11-29 (0.4.14, the user: "group items in that window by name and make them collapsible"; "In the
       disenchant window keep the bottom line totals of the results as the first line fixed"). In your bags (the
       pieces to disenchant; Results lists disenchants done, not grouped): a heading per name, "Test Bracers  3
       pieces", with Paid, Avg value and Avg profit summed and the item level when every piece has the same (UI.md
       Tables 3), a heading for one piece too (one look, and every name opens and closes the same way); under it each
       piece by where it is ("Backpack, slot 2", "Bag 1, slot 4"). Headings open and close (`ns.HeadingToggle`,
       `ns.GroupState("disenchant.bags")`, by name, saved), the whole row the click target; a closed one keeps its
       totals. The groups show in bag order (the first piece of each); a sort sorts the headings by their totals and
       the pieces inside each (`item` headings, `Widgets.SortRows`). The next piece (`Panel.Order`): the first piece
       of the first open group in bag order, so its row shows, with the band; with every group closed, the first
       group's first piece, its heading banded and the footer naming it. Results: the totals are the first row,
       pinned under the titles while the rows scroll (`row.pinned`, `Widgets.List`), a line under them
       (`rule = "under"`), never sorted (bold: fixed). `spec/disenchantgroups_spec.lua`.

113. **Window widths and heights per view** (0.3.147, the user, 2026-11-27: the Ledger was too wide on the Odds tab).
    - a. A window is as wide as the widest table of the view on show needs, at least its smallest width, up to the
       screen, and no wider. A view change (a tab, a subtab, another material in the Breakdown, another auction in
       Gear Details) gives the window that view's width: it shrinks back where the new view needs less, down to its
       smallest width (`Widgets.FitTables(f, base, lists, view)`, `f.FitWidth(width, view)`). Before, a window sized
       both ways only widened, and the Ledger on Odds kept the width of the view before (Odds had no list it read).
    - b. A window sized both ways (Reports, Breakdown, Disenchant): the view's width is also its widest width; the
       player can make it narrower, down to its smallest width (a table then leaves columns out with its note, 107d),
       and that width (`f.userW`) holds until the next view change. While the corner is dragged only the bounds
       change. Windows sized up and down only (Ledger, Gear Details, the Odds pop-out until 0.3.148, Stand, Limits)
       are exactly that wide. The Ledger keeps the first column at its full width (`list.neededWidth`, 91); the
       others give the first column room for its text up to 90 px (`list.fitWidth`, 107d). The room around a table
       is a constant 24 px (`list.margin`), not read live (0.3.143).
    - c. Windows with more than a table: the Market (`f.fitGrows`: the view's width is its smallest, the chart takes
       more; a width the player chose stays, one that came only from another view's list shrinks back) and the main
       window (0.3.149, the user: a fixed width, as wide as the view's table needs, at least 940 and at most the
       screen; it follows the view on show, wider or narrower; only its height can be dragged; the saved width is
       dropped).
    - d. Two or more tables in a view share the window's height, each at least `Widgets.TABLE_MIN` (66 px: the
       titles and two rows): the Ledger's Sales (Open and sold) and Accuracy, the Breakdown, the Disenchant panel, the
       Reports' Competition (per competitor and per material; the summary as tall as its rows up to 45%), Gear Details
       (the upper four as tall as their rows; where the window is too low they give way in proportion, each keeping
       TABLE_MIN or its rows, and the last keeps TABLE_MIN). A bar between two tables moves the border
       (`Widgets.SplitBar`, `Widgets.SplitHeight`; 52 generalised): the share is saved per window (`salesSplit`, one
       for Sales and Accuracy, `split` for Breakdown and Disenchant, `compSplit` for Competition), 0.1 to 0.9, a
       right-click resets it. The Disenchant panel's top table stays as tall as its rows (up to 45%) until the bar
       is moved. Smallest heights: Ledger 330 (was 260: the Sales tables overlapped), Reports 352 (was 300).
       Smallest widths since 0.3.151 (115a): the Ledger 890 (was 860), the main window at least its footer.
    - e. Checked by the fit spec: no two tables of a window overlap and each is at least its titles and two rows
       high (one row where it has one); at the default size no window is wider than its view needs, and each view
       comes back at its own width after the other tabs (every tab twice); at the smallest size every view is
       checked at the smallest width (the spec sizes it down again after each tab, as the player would); the main
       window, the Ledger, the Reports and the Market shrink back after a wider tab. The stand-in found a bug of
       its own: `Widgets.CardList` kept its column flags in `stack.shown`, the field the stand-in's `IsShown` reads,
       so a hidden stack counted as shown (renamed `colShown`).

114. **The Odds in the Reports, redesigned; the mini panel in two columns** (0.3.148, the user, 2026-11-27;
    `OddsWindow.lua`, new).
    - a. The Odds view is a tab of the Reports, the last one (Gold, Gear, Materials, Competition, Odds): it is a report
       of your disenchants against the game's table, like the others, and the last place keeps the tabs the player
       uses most where they were. It left the Ledger (tabs Sales, Purchases, Accuracy; a saved view "odds" opens on
       Sales). The button at the right end of its filter row pops it out into "Salvager Odds" (`SalvagerOddsFrame`,
       place, size and open remembered, `windows.odds`); there the same button puts it back and shows the Reports on
       the Odds tab, and so does the Reports' Odds tab while it is out. While it is out the Reports show the Gold view
       in its place (not remembered). The mini panel's Reports button opens the Reports on the tab seen last (the
       Odds too). `/salv reports`.
    - b. No search and no Period on the Odds tab: the rates rest on every disenchant, all time (the tab's tooltip says
       so). Its filter rows: Gear, Quality, Bands, Salvager, the pop-out button at the right; under them (the row of
       1065 px did not fit the Reports' 1050) "Only bands with my data" and "Show salvager columns". The
       filters are kept with the Odds window (`windows.odds.filter`; from `windows.ledger.oddsFilter` and the older
       keys once).
    - c. A heading per gear type (Armor, Weapons), a heading per quality under it (Uncommon, Rare, Epic), both open
       and close, remembered (`filter.collapsed`, keys as `ns.GroupedRows`); the bands have no toggle of their own
       any more. Under each quality one card per band, titled with the item level range only ("26-30"), two per
       row where both fit (each half the row), else one (`Widgets.CardList`: `pair`, `perRow`, `fitWidth` = two per
       row, `leastWidth` = one; a window that fits it gets two per row by default and can be made narrower down to
       one per row, 113). The Reports: 1266 px on Odds with the fit spec's long data (1798 with the Salvager columns);
       the pop-out the same, at least 760 (928 with the Salvager columns: one card).
    - d. (Since 0.4.0 the columns are in headed groups, Rate then the quantity, and Results is a fact: 127a.)
       Columns: the game's table, Material, Result rate, Quantity; a vertical line (`sep`); yours, Results (how many
       of your disenchants gave it), Result rate (Results ÷ Disenchants), Result quantity (the average units when it
       came; "Avg quantity" since 0.3.152, 116g). The two "Result rate" titles have keys of their own for the column chooser ("Result rate (table)",
       "Result rate (yours)"). Every title has help. Rate used, Quantity used and Price now left the columns.
    - e. The card's facts line: Disenchants and Loss chance (at the buy limit), each with its own help on hover
       (`facts` as parts). A "?" at the card's top right shows the rest on hover: Value now, Buy below, Your average
       (your average value per disenchant, all of the band's disenchants), Rates used from (99), and Price now per
       material (a tooltip, not the help panel: the cards scroll in a clipped frame).
    - f. "Show salvager columns" (`filter.both`; named "Show with and without the Salvager" and its Salvager filter "Salvager" until the user renamed them, 2026-12-02): the observed columns show the disenchants without the
       Salvager, and two columns follow, Rate with Salvager and Quantity with Salvager ("Avg quantity with Salvager"
       since 0.3.152), for the materials the
       Salvager adds to (the table's dust and essence, `bonus`; empty for shards and for what the table does not
       have; since 0.4.46 every material, shards too: the user's shards were nearly all with the Salvager, 106 of
       112 on 2026-12-01, and showed in no column). Observed only: the game has no table of it. Disenchants then says "n without, m with the Salvager".
       "Filter salvager results" (the Salvager filter) is off meanwhile, with the reason (UI.md Actions 3); off, the observed columns follow it
       as before. Its own column set (`odds.salvager`).
    - g. (Since 0.4.0 four rows, Limits and Options added, always on: 127c.) The mini panel: two columns of buttons in three rows, Salvager, Ledger, Materials at the left, Reports,
       Market, Log at the right, and "Disenchant" across both under them (92 px each, the panel 216 × 162). Materials
       opens or closes the materials list in its window (20). The minimap button opens the panel away from the
       auction house, as before (108e).
    - h. Specs: the Odds rows and cards (the columns, the facts and their help, the "?", the headings, with and without
       the Salvager on a band with both, the filters, the old settings), the pop-out from the Reports and back, the
       Ledger's tabs, the Reports' tabs, the fit spec: two cards per row at the default width and one at the smallest
       (the Reports' tab and the pop-out, with and without the Salvager columns), the mini panel's columns and rows,
       its Reports button on the Odds tab.

115. **No cut text, smooth resizing** (0.3.151, the user, 2026-11-27: "check no panel is truncating text"; "the
    Disenchant panel behaves weird when resizing"; the Odds the same; the gold in the main window's footer cut).
    - a. The pass: every window, tab and subtab at the default and the smallest size, in the fit spec (106) and in
       wow-ui-sim with the game's fonts and art (`.agents/tools/wow-ui-sim/render.sh`, `SIM_ALL=1`: a cut scan per
       view; dev tool, not in git). Found and fixed: (1) an empty table's note sat in the first column and was cut
       ("No undercut in this period. Check undercuts, the Post win", Reports Competition; both Disenchant tables):
       a row with `span = true` (the note helpers of Ledger, Reports, Disenchant, Breakdown, Market, Post) spans the
       whole row, sets no column's width, and may not be cut (the fit spec checks it); the Disenchant notes are
       shorter. (2) Dropdown values cut in the game's 12 pt font (the stand-in drew the fallback's 10 pt): Quality
       "Uncommon, Rare" (Ledger, Odds, Reports: 140, was 120; the main window's "Uncommon, Rare, Epic": 180, was 160),
       Bands with three names (120, was 110, and "n bands" from three names, was four), the Reports' Material
       (200, was 150; the Period 140, was 170, its widest value 124 px), the Ledger's Show (150, was 130), the Options'
       Disenchant Gear (140, was 130). The Ledger's smallest width is 890 (was 860) for its Purchases filter row.
       (3) The main window at 940 with no data: the gold readout overlapped Log: its least width covers the footer
       (`footerBar.used` + 34, `UI.leastWidth`). (4) The Disenchant footer's reason was cut at the count: it shows a
       short one ("Nothing left to disenchant"), the full one is in the button's tooltip. (5) The gold readout
       (the user): sized from the small font's meter, which the client's coin icons outgrew, it was cut, in a fixed
       box far from the bag space. It sits right next to the bag space (8 px: gold, bags, Play), both boxes as wide
       as the text they show, measured by their own font strings (icons at their real size) each refresh; the
       footer keeps room for their widest values. (6) The Odds cards: a column after a line lost the line's 12 px, so
       it overlapped the column before by 4 px. Allowed and left: the Log's first column ends with "..." at the
       smallest width (its line in full on hover).
    - b. Resizing (the Disenchant panel, the Odds in the Reports and popped out). Causes found in the code (not seen
       in the client): each size event and each step of the bar built every row again (the Disenchant panel read
       the bags and the whole batch, `Ledger.Batch`, twice; the Odds every card from every disenchant), so the
       corner and the bar lagged the pointer; the bar's border jumped by the pointer's place in the bar at the grab;
       the cards chose one or two per row from the stack's own width, which lags the window's for a frame while it
       is sized, and a window at exactly the width two need could be a fraction short at the game's UI scale. Now:
       a size change only lays out (`Panel.Layout`, `Reports.Resized`, the pop-out's own), the bar moves the border
       from where it was grabbed and only when the pointer moves, the cards read the window's width
       (`stack.widthOf`, constant 12 px margins) with 1 px of slack. No hysteresis: with the width read from the
       window nothing feeds back into the choice. Specs: the panel and both Odds windows are dragged step by step
       both ways (each step the size asked for, bounds unchanged, the tables share the height, monotonic, no
       overlap, no rows built during the drag, one or two cards per row exactly where two fit, two switches), and
       the bar's grab moves nothing.
    - c. The Odds' Salvager columns (the user): with "Show salvager columns" on, Rate with Salvager and
       Quantity with Salvager have a line before them, like Results, and their titles and values are in the
       Salvager's color, `ns.SALVAGER_COLOR` light blue (#66e0ff, about 12:1 on the panels; not the green of a gain,
       not the Rare blue); grey ("-", none) stays grey; their help says what the color means. Their chooser keys stay
       the plain titles. The main window's "Arcane Salvager bonus included" takes the same color (was the gain green).

116. **Whole-unit outcomes, the range, labelled averages, the high-return highlight** (0.3.152, the user, 2026-11-27:
    "You're calculating averages for materials that will never be output. We never get 1.5 materials, we get round
    numbers, so giving me prices based on average is misleading." and "It's ok to show the range and an average, but
    never show average numbers without reflecting that they are averages." Changes 3, 28, 99 and UI.md Words 2).
    - a. Outcomes (`Model.Results`, pure): one disenchant gives whole units of one material. For a band (the blended
       outcomes of 99: the table, the Salvager rule, your results) every (material, quantity) with its chance
       (result chance × quantity chance) and its value = quantity × (price × sell price ratio × (1 − cut) − deposits
       lost per unit), rounded to the copper; lowest value first; a material without a price is worth 0
       (`missing`); `seen` = you got exactly that in the band. Never a fraction of a unit. The chances add up to 1.
    - b. The range (`Model.Spread`, `ns.Spread`): pessimistic = the 10th percentile outcome (the best outcome with at
       most 10% of the chance below it: in 9 of 10 disenchants you get it or more), optimistic = the 90th (the worst
       with at most 10% above it). Both are real outcomes, named with their units ("1 Nexus Crystal: 59g 66s"). Two
       outcomes half and half: low and high. The average = Σ chance × value (`Model.Value`'s net before rounding).
       A deal keeps `spread`, `low`, `high` (values); its profits are each minus the buyout.
    - c. Evidence (`Model.Evidence`): observed (at least `Model.OBSERVED` = 50 of your disenchants of the band in the
       Salvager state buying uses: the blend's K), inferred (the rule is marked `inferred` in `Data.lua` and yours are
       fewer: Epic 56+, Classic's Nexus Crystal rule, not measured on Forever), else documented (the table). Where
       the rule is inferred and you never got the optimistic outcome, it is "not proven on Forever" (`unproven`):
       a grey "?" after it in the Scan List, a grey note in the tooltip, Gear Details and the Odds' "?". The user's
       Ironfeather Leggings disenchant (Epic Armor 61, 1 Nexus Crystal, with the Salvager) is in the blend and marks
       1 Nexus Crystal seen; 2 is not.
    - d. Buy limits (`ns.LimitBasis(v, outcomes)`): the rule of 73 on the average, but for an inferred band on the
       pessimistic value when lower (no unproven upside in the limit); `ns.Limits` rows say `fromLow`, Gear Details'
       "Limit set by" adds "(low value)". A hand-set limit is capped at that value too (67d). On the saved data of
       2026-11-27: Epic Armor 61+ recommended 49g 72s (1 Nexus Crystal 59g 66s, min return 20%) where the average
       was 88g 91s.
    - e. Scan List (the user's decision): one profit column "Profit: low - avg - high" (help in full), each cell one
       text "-4g 33s - +24g 92s - +55g 33s" (`ns.RangeText`, short money `Util.MoneyShort`: gold and silver from 1g,
       else silver and copper; replaced by 162: each part in full), each part green or red by its sign. Columns: Gear, Type, Item level, Buyout, Profit
       range, Loss chance, Avg return, Buy (0.4.0, the user, 2026-11-28: Loss chance next to the range; until then
       Avg return came first); Expected value left the list (its value is in the tooltip). The column
       sorts by the average (`dealSort` "profit"), Avg return by the average return; Buy Top as before. Width: the
       widest of its titles and cells now (0.4.0, 119; was the `sample` `ns.RANGE_SAMPLE`, 4-digit gold). Hovering the cell
       (`row.rangeArea`, a click passes to the row) shows the breakdown tooltip; the rest of the row the item's.
       UI.md Tables 1 has the exception.
    - f. The deal's tooltip (`UI.AddDealLines`: row, profit cell, Buy Top, the gear above it): Item level, Buyout,
       then every outcome (chance, units + material, value, profit against the buyout, lowest first), Pessimistic
       and Optimistic with their outcome, Average value and Average profit "(over many pieces)", Avg return, Loss
       chance, Time to sell, Avg return per day, the rule's evidence and "An average is over many pieces; one
       disenchant gives one of the outcomes listed." Gear Details: "How the Expected value is built" became "What
       one disenchant gives" (Outcome, Chance, Value, Profit; the pessimistic and optimistic rows say so; the
       average the last row); the deal statement says Average value and Average profit. Its default height is 780
       (was 700) so the outcomes show.
    - g. Every average says so (UI.md Words 2): Scan List, tooltips, Gear Details, Odds (Avg quantity, Avg quantity
       with Salvager, Avg value now, the range and the rule in the "?"), Market (Avg value now), Ledger (Purchases
       and Not picked up: Avg value; Current batch: Avg value (EV), and "Profit: low - avg - high", the range kept
       with the purchase, `j.lo`, `j.hi`, else the average; Accuracy: Average value (EV), Average profit (EP)),
       Reports (the stock's gear at its average value), the Disenchant panel (Avg value), the item tooltip (Salvager
       avg disenchant value, low - high), the chat ("avg profit"). A spec scans every string of the addon for
       "Expected", "expected value/profit", "Rate used", "Quantity used", "Result quantity" without "avg" or
       "average".
    - h. High returns (the user: "show any prices that are above 50% return or profit highlighted"): a deal whose
       average return is `settings.highlightReturn` percent or more (default `ns.HIGH_RETURN` = 0.5 → 50; Options,
       "Prices and window", "Highlight returns from (%)", 0 = off; `UI.HighReturn`) gets an orange row tint and an
       orange "!" after its buyout; the "!" has its help on hover ("Unusually high return (50% or more): check the
       gear, its item level and the rule behind its value before you buy (see the outcomes)."). A group heading has
       it when any auction under it has it; Buy Top's tooltip and the row's say it too. The Options window is 706
       high (was 680).
    - i. Measured 2026-11-27 on the saved data (prices of 22:07): Ironfeather Leggings (Epic Armor 61, bought at
       63g 99s 67c): 1 Nexus Crystal 51% (59g 66s, seen), 2 Nexus Crystals 49% (119g 33s, not proven); profit
       -4g 33s - +24g 92s - +55g 33s?; it would no longer be listed (over the 49g 72s limit). Azure Silk Hood
       (Uncommon Armor 26-30, 539 of your disenchants with the Salvager: observed) at 11s 99c: -7s 17c - +3s 69c -
       +35s 49c (1 Soul Dust 4s 82c; average 15s 68c; 1 Large Glimmering Shard 47s 48c).

117. **The Current batch shows the purchases in the mail** (0.3.153, the user, 2026-11-27). `Ledger.Batch` returns
    them too (`mail`: the purchases made with Buy whose "Auction won" mail is not taken, newest first; the same
    entries as Not picked up), as their own group: status headings "In the mail" first, then "Not disenchanted",
    then "Disenchanted, not posted", each with its count and totals (pieces, Paid, Avg value (EV), the average profit;
    sums of averages, said in the heading's help). Their rows are built as the "Not disenchanted" rows
    (`LedgerWindow.BatchMailRow`: Gear, Item level, Paid, Avg value, Profit: low - avg - high from the purchase's
    `j.lo`, `j.hi`, 116), the Materials got cell "in the mail" in grey. "Current batch (n)" counts them, as its help
    says. The batch's totals row includes them: "Batch: N pieces: N in the mail, N waiting, N disenchanted". The
    Disenchant panel does not list them (they are not in the bags, 112b), and Not picked up stays as it is (90). Specs:
    a purchase in the mail shows under "In the mail", moves to "Not disenchanted" when picked up, the totals add up.

118. **The self-adjusting model** (0.4.0, the user, brief of 2026-11-27, approved). The forecast learns from all
    of your results and follows a change in the game within weeks. Pure: `Model.Decay`, `Model.PriorShape`,
    `Model.ShapeAt`, `Model.LearnedShape`, `Model.ShapeDist`, `Model.Blended` (`shapeOf`); `Ledger.Results` and
    `Ledger.Shapes` (weighted); glue `ns.SalvagerShape`, `ns.KindShape`, `ns.Outcomes` in `Core.lua`.
    - a. Recency: every observation weighs w = 0.5^(d / 30), d its age in whole days (`Model.HALF_LIFE_DAYS` = 30):
       today 1, a month 0.5, two months 0.25. In every learned number: band rates and quantities (99), the Salvager
       shape (b), the sell price ratio (3), time to sell (100) and deposits lost (96), which had a 30-day window
       before; the window is gone so all of them follow the same rule (a sale older than 30 days now counts at
       half or less, never at 0). Nothing is deleted. `n` of each is the weight ("weighted results", "weight"),
       `count` the records; the floors (`Model.FEW_RESULTS` 50, `Model.OBSERVED` 50, `Ledger.FORECAST_MIN_SALES` 5)
       compare the weight. Whole days, so today's results weigh exactly 1.
    - b. The Salvager shape, one rule for all bands: a table result with m values lo..hi can come at m + 1 positions
       with the Salvager (lo..hi and one more at the top; more than one more counts as one more). Per material kind
       (dust, essence, shard, crystal; `Data.MATERIALS` kind) your weighted results with the Salvager at their
       position are pooled over every band (`Ledger.Shapes`, `cells[m][position]`). A band of another width reads
       them stretched: a result at position j of width m0 covers [j, j + 1] ÷ (m0 + 1) of the stretch lo..hi + 1
       evenly, position k at width m takes its overlap with [k, k + 1] ÷ (m + 1) (`Model.ShapeAt`). The prior is the
       community rule (2) at that width, each value 1/m, one more with `salvagerChance` (dust and essence; 0 for
       shards and crystals: never on them), with K = `Model.SHAPE_PRIOR` = 50 results: shape = (K × rule + W ×
       yours) ÷ (K + W), W the weight of yours. No results: exactly the rule (a spec: the blend equals 0.3's).
       The pool includes the band's own results; their part in the band's prior is at most K × the table's chance.
    - c. The band's blend (99) uses that shape as the table's quantities for the Salvager case (`shapeOf`): weight of
       (material, quantity) = 50 × the table's chance of the material × the shape's chance of that quantity, plus
       the band's own weighted results. So a band with 5 results starts from the shape learned in all bands (a spec:
       Strange Dust 1-2 with 5 of its own takes the thirds learned on Soul and Vision Dust). Without the Salvager:
       the table as before (min..max equally likely). The whole-unit outcomes, the range, Loss chance and the
       averages (116) read the blend, so they use the learned shape.
    - d. Options: `salvagerChance` stays, as the prior's chance ("Starting odds of one extra dust or essence
       (%)", 50), its help says that your results take over. Decision: kept rather than removed, so the prior can
       be set where the community data changes; the shape itself is learned.
    - e. Confidence (UI.md Data 2): the Odds cards have a fact "Weighted" (the weight the band's rates rest on, in
       the Salvager state buying uses, grey "few results" under 50, with its help); a card's "?" has "Rates used
       from: N weighted results (M disenchants ...)", the two learning lines (`ns.LEARNING_LINES`) and per dust or
       essence the Salvager shape it starts from ("Salvager shape, Soul Dust: 1: 35%, 2: 32%, 3: 33% (its kind in
       all bands: 451.5 weighted results ...)"). The deal tooltip says "Rests on N weighted results of this band",
       Gear Details' line the same; the material tooltip "N sales (weight x)".
    - f. Measured on the saved data of 2026-11-27 (713 disenchants, 2026-11-25 to 27, so weights 0.95 to 1; prices
       and sell price ratios of the save, no deposits): learned shapes with the Salvager at width 2: dust 34.8 /
       32.1 / 33.1% (W 451.5; yours alone 35.9 / 30.1 / 34.0%), essence 34.8 / 41.3 / 23.9% (W 114.3), shards 100%
       at 1 (W 30.7), crystal 51 / 49 / 0% (1 result). Average value old → new with the Salvager: Uncommon Armor
       1-15 (33) 2.56 → 2.53s; 21-25 (2) 7.07 → 6.97s; 26-30 (539) 15.68 → 15.64s; 31-35 (9) 17.77 → 17.57s,
       its range 2 Soul Dust 9.65s - 5 Soul Dust 24.12s → 1 Small Glowing Shard 9.47s - 6 Soul Dust 28.94s (Soul
       Dust 2-5 reads the thirds stretched: about a fifth on each of 2..6); 36-40 (15) 20.13 → 19.70s; 46-50 (2)
       83.06 → 80.16s; Epic Armor 61+ (1) 88.91 → 88.34g. Without the Salvager every band moves under 0.1%.
       Every other range is unchanged.

119. **Refreshes measured, the slow ones fixed** (0.4.0, the user's brief of 2026-11-27). Timed with `os.clock` in
    the stand-in (`spec/wow.lua`, the whole addon through its events) on the user's saved data (713 disenchants, 177
    sale records, 755 gold changes, 5000 log lines) and on a copy grown to the code's caps (5000 disenchants,
    purchases and sale records, `Ledger.MAX_RECORDS`; 20 000 gold changes, `Journal.MAX`). Targets: a refresh the
    player triggers under 50 ms (saved data) and 150 ms (caps); per tick under 1 ms; one listing of a gear scan
    under 20 µs. Before, on the caps: a settings change with every window open 441 ms, the Disenchant panel 217 ms,
    the Current batch 132 ms, Accuracy 133 ms, All purchases 127 ms; on the saved data the settings change 129-184
    ms. Causes and fixes (the results are the same, checked against the old code on the saved data):
    - a. `Ledger.Batch` walked each material's disenchants from the first for every post and sale (quadratic): the
       used-up ones are always first (first in, first out), so each material keeps its next one; a sale's post is
       looked up among that material's posts only (`postsByItem`, also in `Ledger.TimesToSell`).
    - b. A settings change checked each deal of the Scan List against `ns.Limits()` made anew per deal; one table
       for all of them now. The Options' saved data size (`Util.SavedSize` of the whole saved data, 88) is measured
       when the options show, not on every settings change.
    - c. The Ledger's summary line built and sorted `Ledger.History` (every record, with the cost shares) on every
       refresh; it reads `Ledger.HistoryTotals`. The Accuracy filter is read once per table, not per record.
    - d. Made once and kept: `ns.LevelBands` (a fixed table), `Ledger.BandKey` texts, `Model.Decay` per whole day,
       each band's table in `Ledger.Shapes`, the money texts of `Util.FormatMoney` (at most 4096, then emptied).
       The Disenchant panel reads the bags and the batch once per refresh (it read them twice, 115b).
    - e. The forecast cache (`forecastData` in `Core.lua`: sell price ratios, deposits, times to sell, results,
       shapes and each band's blend) is kept until `SALVAGER_LEDGER`, `SALVAGER_PRICES_DONE` or `SALVAGER_SETTINGS`
       (a spec: the same table until the event, a new one after it, none on other events).
    - f. After, on the caps: every refresh under 55 ms (All purchases, the slowest), one ledger, price or settings
       change with every window open about 70-115 ms, the forecast's first build 26-30 ms, a tick 0.004 ms (the
       Ledger's Sales view draws again once a second for its countdowns: 2.4 ms), a listing of a gear scan 0.7 µs,
       the load 20 ms; on the saved data every refresh under 7 ms, a change with every window open about 15 ms.
       The layout dump at logout with every window open: about 210 KB (bound 600 KB, 94) in about 22 ms. Left: the
       Market's Profit chart draws one segment per sale (5000 at the caps: 91-152 ms in the stand-in, most of it the
       stand-in's own anchor check, about 11 ms the addon's); not changed, as it is drawing code.

147. **Reports of 2026-11-29: Accuracy in the Reports, no pricing fault, totals in the title rows** (stream B; the
    user's brief of 2026-11-29).
    - a. No "Bought under a pricing fault" (replaces 135c, d): `Fault.lua` is gone; every disenchant counts like every
       other one in every report, its materials too. Old saved data loads unchanged: `pricingFault` and a `judged`
       that names other gear are read by nothing (`Gold.Losses` has no `misjudged`, the `/salv gold` lines no "valued
       wrong"); the Ledger's saved `accuracyFilter` is left unread.
    - b. Accuracy moves from the Ledger to the Reports' sixth tab (the Ledger keeps Sales and Purchases; a saved view
       "accuracy" opens on Sales). The bug of 2026-11-29 ("average value of a 26-30 item shows 88g 57s"): the old
       By band table showed in "Average value (EV)", Paid, DV and SV the sums of the row's pieces (`Ledger.Accuracy`
       returns sums; its help said "summed over the row's pieces"), so a band of 30 pieces showed 30 pieces' value
       under an "average" title. Now every value is the sum divided by the row's pieces: the average of one piece; the
       headings and the totals likewise over their section.
    - c. Columns (`Reports.COLUMNS.accuracy`): `Band | Disenchanted | APP | Avg EDV: low - avg - high | Avg DV | EDV/DV
       % | Avg EL | Avg AL | EL/AL % | Avg EP: low - avg - high | Avg AP | EP/AP %` (the titles since 153: the full
       names with the abbreviations, the ranges' parts on a second line). APP = paid ÷ pieces. EDV = the
       value when bought (`evAtBuy`), the range from `judged.lo`/`hi` (the pessimistic and optimistic value of the
       purchase, 116); a piece without them (before 0.3.152, rolled up) counts its average in all three parts. DV =
       the results at what each material's units really sold for on average after the cut, at the disenchant's value
       where none sold yet (61's Sold value). EP = EDV − APP part by part; AP = DV − APP. X/Y % = (Y − X) ÷ |X|, green
       where good, red where bad (EL/AL %: more loss than expected is red), grey with "*" under 20 pieces or (DV, AP)
       when more than half of the row's units are not sold yet. The two range columns sort by their average.
    - d. Loss, defined: a piece's actual loss = APP − DV of that piece when its DV is under its price, else 0; Avg AL =
       the sum over the row ÷ all its pieces (comparable with the expected one; the row's hover says how many lost). A
       rolled-up day (126) has only sums: it counts as losing when its sums lost, all its pieces. Expected loss of a
       piece = Σ chance × max(0, price − value) over the outcomes of one disenchant of its band as the forecast counts
       them now (`ns.Outcomes` with the piece's Salvager state, `ns.Spread`), each value scaled by the piece's
       `evAtBuy` ÷ the spread's average (the distribution of then is not kept; its shape now, its level then). Cached
       per band and Salvager state per refresh. `Ledger.Accuracy(state, keep, { lossOf })` keeps `lo`, `hi`, `el`,
       `loss`, `losers` with the old sums.
    - e. Filters: the Period (by the disenchant's time; a rolled-up day by its average time) and a "Salvager" check box
       (UI.md Controls 2b; `Reports.filter.accSalvager`, false = off): ticked, the disenchants with the Arcane
       Salvager's bonus count too; unticked, only those without. No search. The old By material table is gone (DV
       holds what the materials sold for).
    - f. Totals: the Gold statement's sections carry their total in the heading row (bold, no total row; UI.md
       Statements 3, 4), the Competition summary likewise; every heading opens and closes (`ns.GroupState`
       "reports.statement", "reports.compSummary"). All gold changes: a heading per year, month and day (`ns.Date`
       "%Y", "%Y-%m", "%Y-%m-%d"), each with the sum and count of its changes, open at first ("reports.goldLog"); a
       change shows its time of day. Gear Bands and History (History's new totals: pieces, the average paid and sold value each, the profit), Materials,
       Competition per competitor and Accuracy: the totals row
       first, pinned under the titles with a line under it (UI.md Tables 13).
    - g. The Camp tab is gone (`Camp.lua`, `CampView.lua`, `spec/camp_spec.lua`; reverses 135e). A saved view "camp"
       opens on Gold.
    - h. Specs: `spec/accuracy_spec.lua` (b-f), the gates click the Accuracy tab and its pop-out
       (`SalvagerReportsAccuracyPopOut`).

## Files

The TOC's order: pure modules first (no game API, the specs load them alone: `Util`, `Data`, `NoDisenchant`,
`Model`, `Ledger`, `History`, `Craft` the recipe in money (128), `Journal`, `Statement`, `Competition`, `Depth` market depth (139)), then `Core` (namespace, saved data, events,
the forecast glue, slash commands), `Log` (the activity log, 129), the game glue (`Queue` searches, `Items` item levels, `Prices`, `Scanner` the
gear scan and buying, `Buy` buying from a price list (128), `Live` Play's Live scan (122), `Disenchant`, `Mail`, `Gold`
the journal's glue, `Report` the chat report, `Backup`,
`Tooltip`, `Listings` your auctions, `Convert` essences), the widgets (`Widgets`, `TipPlace` where tooltips show (151), `Slider` (133), `Tables`, `Chart`), and the
windows (`Post` the Auction window's Sell tab, `MaterialsWindow`, `LimitsWindow`, `UI` the main window, `LedgerWindow`, `StandWindow`,
`BreakdownWindow`, `GearWindow` Gear Details, `MarketWindow`, `OddsWindow`, `ReportsWindow`, `DisenchantWindow`,
`LogView` the Log's table and filters, `LogWindow`, `Options`, `Macros` the two macros (127k), `TrackerWindow` (150), `MiniPanel`, `Minimap`, `Layout` the layout dump, 94); last `LastScan` (the last scan per item), `AuctionWindow` (Sell, Buy) and
`Crafted` (crafting booked), 132.
`Bindings.xml`: the Disenchant key (112g).

## Data

`SalvagerBackup` (account-wide): `list` of ledger copies (88). `SalvagerDB` (account-wide): `settings` (`timeZone`, 110, `highlightReturn`, 116h, `liveInterval`, 122, `disenchantAutoOpen`, 130, `logLines` and `fullDays`, 133, `tsmPrices` and `tsmRealm`, 134), `prices`, `ledger` (`purchases`, `stock`, `pools`, `disenchants`, `sales`),
`money` (gold journal), `sessions` (97), `competition` (109), `quality` and `ilvl` (learned item data), `auraSeen` and `auraSnapshots` (to learn the Salvager's aura spell ID; matched by name until then),
`posted` and `listings` (29), `history` (57), `log` (records, 129; `logDay` up to 0.4.0), `logExport` (129), `windows` and `window` (places, sizes, views and
filters; `windows.mini.open`, 127c; `windows.options.tab`, 133), `groups` (103), `columns` (95), `sorts` (127f), `layout` (94), and one-time flags (`historySeeded`, `buyResendBlocked`, 65,
`falseCancelsDropped`, 75, `firstSalvagerBatchFixed`, 74b, `purchasesRestored`, 124, `recostFixed`, 125, `macrosMade`,
127k), `disenchantAuto` (`had`, `dismissed`: the Disenchant panel's opening by itself, 130; `disenchantSeen` up to
0.4.0). `settings.salvagerBuy`: the main window's Arcane Salvager box (127b; `settings.salvager` until it is settled). In
`ledger`: `other` (the books' carried-in cost, 125), `matBuys` and `matBuysOld` (materials bought, 128) and `archive` (`d`, `s`, `head`, `upTo`: the records rolled up, 126).

## Open

1. Whether Boosted Disenchanting (1283701) stacks with the time spent near the Salvager, and whether the
   bonus grows with it: read `salvagerStacks` and the results after the next batches (74b).
2. Whether Forever's disenchant results match the Classic table in the bands with few results: the Reports' Odds
   compare them per band (114). Epic 56+ rests on Classic's rule (inferred, 116c): one Epic Armor 61 disenchant so far
   (1 Nexus Crystal, with the Salvager); 2 Nexus Crystals not proven.
3. Whether a band of four values (Soul Dust 2-5) gets the stretched Salvager shape (118b; 9 results so far) or one more
   half of the time: check with about 50 disenchants with the Salvager in 31-35 or 41-45.
4. Whether the Blueprint is sold as single auctions and the Arcane Salvager as a commodity (128b: the game's answer is
   logged when it differs), and whether the recipe's tool is the Runed Golden Rod (128a).
5. Whether required levels 8 under the item level reach the gear of each band (122a). (The browse sorted by Price
   then Name comes back in price order: measured 2026-11-28, 122c.)

Answered: essences get the Salvager bonus, about half the dust's (74a, 0.3.125), and the shape is learned per material
kind from all bands (118).

120. **One width authority; windows and columns as tight as their content** (0.4.0, the user, 2026-11-28: "Why is
    controlling the size of columns so damn hard, I've told you many times to keep windows tight and it keeps getting
    bigger. Are you even testing?"; "set up guardrails in code and don't rely on prose"). Measured in his layout dump of
    0.3.151: the empty Current batch spread its 11 titles over 940 px (gaps of 53 to 80 px), the Materials window was
    1092 px with 170 px of spare in its first column, the main window's empty Scan List 986 px. The causes found in the
    code: every window held a raised constant as its smallest width (Reports 1050, Ledger 890, main 940, Odds 760,
    Breakdown 720, Gear Details 620, Disenchant 520, Market 900 with its list at 370, Materials 520), sized for the fit
    spec's extreme data or its longest filter row with every filter shown; the gold readout kept room for the gold cap;
    the range column a 4-digit-gold sample; every column 10 px of padding and 6 px gaps, so texts sat 6 to 26 px apart
    by their justification; the first column took whatever the window had over that; and no spec tested that a window
    is no wider than its content needs.
    - a. The width authority (`Widgets.lua`, "the width authority"): a column is `ceil(widest text now) + CELL_PAD`
       (2) — its title with its sort arrow, the rows of the data (up to 400), a total in its larger font, a control's
       width where the column holds one (`least`: the Limits' money boxes); `sample` only for a live column (the
       countdowns, the Age) and only while it has rows. Two columns' boxes are `Widgets.ColumnGap(a, b)` apart so their
       texts are NORMAL_GAP (16 px) apart whatever their justification. `Widgets.FitColumns` (every table: List,
       CardList, the main window's own) and `Widgets.FitTables(f, lists, view, extra)` (every window with a table) are
       the only places that size them. A window is as wide as its widest row of content now: a table's columns with the
       first one in full (`list.neededWidth`), an empty table's note (never cut, UI.md Tables 6), a row of controls
       (`bar:Need()`: the regions on show, measured where they are drawn, `bar.parts` with their side), the title, and
       `f.extraNeed` (the main window's settings block, the Breakdown's and Gear Details' headings, the Competition
       titles, the Post's market lines, the Stand's facts). No window keeps a constant smallest width: the smallest is
       its controls' (and notes', and one card per row). The first column takes only what the window has over its
       columns (a few px, or what the controls force). The gold and bag readouts are their text now.
    - b. (Replaced by 162: money in full everywhere.) Cells: money of 1 gold or more shows gold and silver (`Util.ShortMoneyText` through `Widgets.CellText`, in
       every table cell, measured and drawn alike), the full amount on the row's hover (`Widgets.AddExactLines`).
       "(few sales)" became a grey value with "*", explained in the column's help and the row's hover
       (`ns.FEW_SALES_NOTE`, `row.notes`).
    - c. The self-check (`Widgets.CheckLayout`, always on, after each fit): the window no wider than its content's
       need + 8 px (`SLACK`), every column gap within NORMAL_GAP + 4 (the first one may be what the controls give it).
       One Log line per window and view per session: "layout: <window>/<view> wider than its content by N px", or
       "column gaps over 16 px: <title>><title> <px>". `make layout` lists them with the dump.
    - d. The gates: (1) `spec/tight_spec.lua` with typical data (the shapes of the user's own: its material prices,
       its most bought gear, a few gold): every window, view and size, measured from the stand-in's rects
       (`spec/layoutcheck.lua`: tables, rows of controls, the settings, headings, notes): no window wider than its
       tightest row + 8 px, every gap 16 ± 2 px, nothing cut; the same with no data; a window shrinks when its table
       empties; no width change over 10 refreshes or a round of the tabs; the countdowns draw only their cells. On the
       code before this change it found 113 too-wide views and 96 gaps. The extreme-data checks of `fit_spec` stay
       (nothing cut, at most the screen). (2) The real-font gate, `make sim-check` (`.agents/tools/wow-ui-sim/check.sh`,
       a local dev tool, not in git; skipped with a message where it is missing): every window and view with the
       game's fonts, the same rules, a table, exit 1 on a problem; on the old code 63 of 64 views were too wide (the
       Reports' Gold by 646 px). `make install` runs `check` and `sim-check`. (3) `make layout` adds the same rules on
       the client's dump and the self-check's Log lines.
    - e. The Ledger's countdowns draw only their cells each second (`list:RefreshLive`, `row.live`): the whole table
       each second took 2.4 ms at ten times the data. Options' "and reopen the windows that were open last time" (all
       come back since 0.3.137). The Market drops a width saved before this change once (`saved.tightW`).

121. **Ratchets** (0.4.0, the user, 2026-11-28: "Have ratchets so we don't fuck up things again"). Numbers that may only
    get better, in git: `spec/ratchet.json`. The specs write what they measure to `.ratchet/` (gitignored):
    `layout-typical` and `layout-empty` (tight_spec: per window, view and size the width, the largest gap, cut texts,
    overlaps), `layout-extreme` (fit_spec: cut texts, the width up to the screen), `perf` (`spec/perf_spec.lua`:
    synthetic data at the caps, 5000 purchases, disenchants and sales; each window and view's refresh, best of 3, the
    countdown tick, the scan's judge per listing) and `suite` (the specs passed, luacheck's warnings).
    `scripts/ratchet.lua` (Lua 5.1, run in the test image) compares: a width larger by more than 1 px, a larger gap, a
    cut text or an overlap, fewer specs, a luacheck warning, a timing over 1.5 times its baseline and 10 ms over it (2 ms floor; best of 7 runs; 0.4.0: one run in three saw 12 -> 19 ms on the same code) is
    worse; `make check` fails with a table of what got worse and by how much. `make ratchet` moves the baseline to the
    better numbers only (a timing only when 20 % better, so a lucky run does not set it) and adds new ones; a looser one
    needs `make ratchet ALLOW_WORSE=<Lua patterns on set:key:field> REASON="why"`, and the reason goes into the file's
    `reasons`. `spec/ratchet_spec.lua` proves it: a column made 40 px wider fails the check, the baseline does not move
    to it without ALLOW_WORSE. The sim gate keeps its own baseline beside the tool (`ratchet.json` there, local).

122. **The Live scan: Play keeps scanning and a Buy click goes through at once** (0.4.1; its requests, b, d's "3 in
    flight" and e's holds are part of 137, Requests, since 2026-11-28; the user, 2026-11-28: "scans
    run continuously AND a Buy click goes through at once, as with ForeverForge Auction"). Before: a round of Play read
    every page of up to 6 browses (Uncommon Armor alone about 20 800 listings, 42–48 pages, 33–45 s), then up to 60 item
    searches (about 50 s); the auction house was busy almost all the time (251 of 576 Buy clicks found it busy), every
    Buy was off while it was busy (105m), and each browse made every listed deal stale (105). Facts read from FFA 2.8.19
    and TSM 4.15.9 (facts only, no code): the lock reopens 0.69–0.74 s after each message (about 81 a minute), answers
    come in about 0.23 s; FFA's sniper never pages the whole house: per target one browse sorted by Price then Name,
    page 1 only, round-robin; it searches an item only when it is new, cheaper or has more quantity than at its last
    look; up to 4 searches in flight, each given up after 2 s on its own clock; on a drop it resends only the newest
    search, at most twice, not after a browse; and nothing is looked at while a find waits or a purchase is out, so the
    auction house is idle when the player clicks. `Live.lua`; Play runs it, Scan once: Gear keeps the full browse (11).
    - a. Targets: per selected quality and gear type first one look over all its selected bands (no required-level
       floor, so gear without a required level is in it); when that look has more than a page under its highest buy
       limit, the session looks at that quality and gear type per selected item level band from then on (`Live.split`,
       one log line), plus one look for gear with no required level (required level up to 1, at the highest limit).
       A band's look asks for required levels from its lowest item level minus 8 (`REQ_BELOW`) up to its highest (none
       above 60); the row's own item level decides its band, client-side, as in the full scan (`Scanner.Judge`, the
       level filter). Gear whose required level is more than 8 under its item level is not seen by a band's look (a
       risk; the merged look and the full rounds see it). The options' required-level filter narrows every look.
    - b. A look: `SendBrowseQuery` with that quality and gear type, sorts {Price asc, Name asc}; page 1, and the next
       page only while the page's last row is at or under the target's buy limit and the page was in price order, at
       most 3 pages (`LOOK_PAGES`). A look with no page in 3 s is sent again (twice at most), a dropped one too, then
       given up for the round. Another addon's browse ends the round's looks.
    - c. The guard (in code): each page's price-order breaks are counted (`judge`); more than 3 or 1 % of its rows
       (`SORT_MIN_BREAKS`, `SORT_TOLERANCE`) logs "live: browse not price-sorted (<target>: N breaks in N rows, N
       allowed): Play runs full rounds for the rest of this session", says it in the chat, and starts the full round at
       once; Play then runs full rounds every `autoInterval` seconds. Measured with Price only until 0.4.0: not in price
       order (Uncommon Armor 11 122 breaks in 23 968 listings, 2026-11-28 02:36). With Price then Name: **in price
       order** (measured 2026-11-28, the user's log of 19:04–21:01: 275 Live rounds, 1 106 pages, 379 799 gear
       listings, 0 breaks in every round; the fallback never ran).
    - d. Search only what changed: `Live.seen[keyString] = { minPrice, quantity, t }` from the look the key was last
       searched after; a key under its limit is searched when new, cheaper, with more quantity, or its search is older
       than 60 s (`SEEN_MAX_AGE`); the others' rows stay. A look that shows a listed key dearer drops its rows under that
       price (they are sold). The best first, at most the item checks setting. Emptying the Scan List and any settings
       change forget `seen` (since 137: a settings change resets only the keys it concerns). The searches do not wait
       for each other: when the lock opens the next one goes, up to 3 in flight (`Queue.MAX_IN_FLIGHT`), each on its
       own 3 s clock; a late answer is used; on a drop only the newest is sent again, at most twice, and not when a
       browse went out after it. Other searches still go one at a time. A reply without the suffix for a suffixed key is not taken: the log of 2026-11-28 has no "answered without its
       event" line.
    - e. Idle for buying: a round is its looks (4 a round, `LOOKS_PER_ROUND`, round-robin over the targets), the
       changed keys' searches and the top-3 refresh; then it rests `liveInterval` seconds (default 8, Options), and at
       least twice the round's length (`REST_PER_ROUND`), so the auction house is free about two thirds of the time
       whatever a round costs (live_spec: 69 % of a simulated minute with 18 targets). No look goes out while buying
       (`Scanner.Buying()`), while a search is in flight, or for 3 s after a search for the deal under the mouse (so no
       browse comes between an item's search and its click); while Play runs the Live scan the quiet after a Buy click
       is 3 s instead of 1 s (`LIVE_BUY_QUIET`: a buying streak keeps the auction house).
    - f. Staleness (105): each look is a browse and makes the listed deals stale; the epoch logic and the search on
       hover (105i) stay, and after each round the top 3 deals of the active sort (`TOP_REFRESH`) whose search a look
       made stale are searched again, so Buy Top's next ones buy with one click.
    - g. Measured in the log: per round "live round N: L looks of T targets, P pages, R gear listings, B breaks, U
       under their limit, S searched, K unchanged (not searched), F top deals searched again, D sold rows gone, 2.1s;
       held for purchases 0.0s; auction house free 68% of the 13s since the last round" (free: the lock open and no
       request of ours on its way); per purchase "bought ... ; answered 0.31s after the click, its search was current
       (4s old)" (also on "could not buy"). The Buy click's line names the Live round and the searches in flight.
    - h. UI: the status says "Live: 18 targets, round 2.1 s, next in 6 s" (or "looking 2/4", "searching 3"; "Full
       rounds: browse not price-sorted" after the fallback); Play's tooltip explains Live and the fallback; Options has
       "Play, Live: rest between rounds (seconds)" next to the full rounds' interval. No new window.

123. **Widths the client agrees with** (0.4.0, the user, 2026-11-28: the client logged gaps the stand-in and the sim
    did not: "main/materials ... Material>Price 91", "ledger/purchases/batch ... Gear>Item level 227, Item level>Paid
    27", "ledger/accuracy ... Material>Units 359"). Measured in the layout dump (02:46, the code then installed): the
    10 pt measure matched what the client drew (Materials window: Price box 55 for a widest drawn 52.1, Break-even 61
    for 59.0, Time to sell 63 for 60.3: each ceil + 2). The causes: (1) the self-check read only the rows on screen,
    the width authority every row of the data, so a column as wide as a row scrolled away read as a hole: the batch's
    Paid 63 for 50.7 on screen came from its total row at the end; (2) a total was measured in 10 pt times 1.2, the
    client draws 12 pt 1.17 to 1.20 times as wide ("Gear" 26.1 and 30.9, "Materials" 49.4 and 57.6); (3) the
    batch's total label ("Batch: 126 pieces: 124 in the mail, 2 waiting, 0 disenchanted", 12 pt) made the Gear column
    349 px for names of 115; (4) in a view of two tables the narrower one's first column took the other one's width
    (Accuracy's By material: 359); (5) the main window's Minimize lay 4 px over its close button.
    - a. One measure per font object (`Widgets.TextWidth(text, font)`: a font string of that very font object per
       font, `Widgets.TITLE_FONT`, `CELL_FONT`, `BOLD_FONT`, the ones the tables draw with); `FitColumns` measures each
       row in its own font (a total in BOLD_FONT) and returns the widest text per column (`list.textNeed`,
       `UI.textNeed`; in the dump, the 5th field of each title).
    - b. (Replaced by 127e, the user 2026-11-28: every table spans its window, the narrower one's first column takes
       the room.) Two or more tables on show (`Widgets.TrimTables` in `FitTables`): each as wide as it needs
       (`neededWidth`), at the left (its right anchors moved in); a statement keeps the window's width. One table alone
       spans the window, its first column takes what the controls give (UI.md Tables 2).
    - c. The self-check (`Widgets.CheckLayout`): a column's span is its texts on show and its widest text of the data
       in its box; the first column may take what the table's note needs over its columns, and, alone in its view or a
       statement, what the controls give; a table that leaves columns out, what it got. And every text on show
       measured as the authority measures it against what the client drew (`Widgets.MeasureDrift`, over 1 px: "measured
       N px, drawn M px: <title> "<text>""). `scripts/layout.py` reads the same: cells by column, the 5th field, the
       first gap checked in a view of two or more tables.
    - d. The batch's total reads "Batch  N pieces" (grey count, as the headings); what is where is in its hover.
    - e. Gates: the stand-in's widths per font size fitted to the client (`spec/wow.lua`: least squares on 143 texts at
       10 pt and 30 at 12 pt of the dump, within 2 px each; the old one share for every size was 12 % off);
       `spec/fixtures/text_widths.lua` (123 measured facts: font object, text, width; game texts only) and
       `spec/textwidth_spec.lua` (the stand-in, `TextWidth` per font and `FitColumns` against them); `tight_spec`
       fails on any self-check Log line; `make sim-check` counts the self-check's Log lines in the sim (CHECKSELF):
       on the code before this change it found 19 (the client's batch line among them), on this one none. The
       ratchet moved on purpose for the calibrated widths (`reasons` in `spec/ratchet.json`).

124. **No bound drops records without a word; the purchases the old bound dropped, restored once** (0.4.0, found
    2026-11-28 in the user's saved data). `Ledger.AddPurchase` kept at most 50 purchases per item
    (`MAX_PURCHASES_PER_ITEM`, since 0.1.0) and dropped the older ones silently. The user bought 108 Hillman's
    Shoulders (4251) before disenchanting them on 2026-11-28 and 52 on 2026-11-27: 58 and 2 purchase records were
    dropped, so the Disenchant panel and the Current batch listed only 50, 59 disenchants were booked with no cost
    (the Log's "gave ..., worth ..." with no "(paid ...)"), their materials entered stock at unknown cost and the
    profits were overstated. `ledger.bought` still held every auction-house purchase.
    - a. Bounds: no bound per item. Purchases are bounded by `Ledger.MAX_RECORDS` (5000) over all items, the oldest
       first (`Ledger.CapPurchases`), and by `Ledger.Expire`'s 30 days. Every `Util.Cap` of the books (Ledger:
       purchases, auction-house purchases seen, sales, disenchants; Journal: gold changes, expected changes; Statement:
       stock snapshots, sessions; Competition: undercut events, profit-lost records, cancels and reposts after an
       undercut) names what it keeps and reports a drop (`Util.Dropped` -> `Util.OnDrop`, set by Core): one Log line
       "bound: N oldest <what> dropped (M kept)", at most one a minute per kind, the drops between counted into the
       next line or into one at logout. `spec/purchases_spec.lua` fails on a cap in those files with no name. (Since
       126 disenchants, sales and posts are rolled up, not dropped; auction-house purchases seen go after 30 days.)
    - b. The repair, once at load (`SalvagerDB.purchasesRestored`), after a backup, with one Log line of what it did
       (`Ledger.DroppedPurchases`, `Ledger.RestorePurchases`): per item, the auction-house purchases of the last 30 days
       (`ledger.bought`) less those still in `purchases` (same time and price each) and those taken by a disenchant
       with a known cost (its `boughtAt` and price; one with neither takes the oldest left bought at or before it).
       Those pay the item's disenchants of no known cost made after them, oldest purchase first (as
       `Ledger.TakePurchase` would have): `cost`, `costKnown`, `boughtAt`, `costRestored`. The ones left go back into
       `purchases`. Items `ns.NoDisenchant` drops on Clear history are left out. Their units become units of known
       cost: a later sale that sold units of no known cost of that material sold these first (its untracked units
       become tracked, oldest first); the rest leave the unknown count. Then the costs are shared per band again
       (`Ledger.Recost`, 4), as a difference: each sale's cost and each material's stock cost move by what the replay
       with the repair books more than the replay of the books as they were, so what the replay does not reproduce of
       the live books stays as booked (on the user's data one sale of 2026-11-26, booked by the 0.3.120 rule, 975
       copper off in the replay alone). `Ledger.Recost` keeps the units outside the pools at the cost they had outside
       them (the old average when there are no pools yet: no change for 0.3.120's case).
    - c. On a copy of the user's data (2026-11-28 03:55): 60 purchases of Hillman's Shoulders restored, 59
       disenchants given their cost (6g 30s 07c), 1 back as not disenchanted, 5 units sold now of known cost, 37 sales
       booked again (none before the first repaired disenchant, 2026-11-27 03:33 UTC), stock cost 68g 60s -> 74g 86s,
       booked profit 24g 43s -> 25g 44s; the cost added (63 007 copper) is the change of booked sale cost and stock
       cost, to the copper. A second run restores nothing.

125. **The books' check** (0.4.0, 2026-11-28, the user's data). What was paid for the gear disenchanted, plus `other`,
    is the cost of every booked sale plus the cost of the stock, to the copper (`Ledger.Books`; SDD 4's identity made
    explicit). `other` (`ledger.other`) is the cost of known units that came or went outside the records: opening
    stock (`Ledger.SetStock`: the change of that material's cost), stock kept by Clear history (what was paid less the
    cost of the sales cleared), units gone with no record in a one-time repair; 0 on a new ledger, opened once on an
    older one with what it holds beyond what was paid (`Ledger.OpenBooks`, one Log line). At load a books check that is
    off writes "books: off by ..." to the Log; the Reports' statement ends with "Books check, every record": paid,
    carried in, less the sales' cost, less the stock's cost, "Books: in balance" or "Books: off" in red.
    - a. Found on the user's data: 54s 98c of cost beyond what was paid. 41s 47c of it are units of known cost no
       record explains, there before the records (4 Vision Dust, 3 Soul Dust; the backup of 2026-11-26 19:49,
       0.3.124, already held them): kept as carried in. 13s 51c were made by the 0.3.120 replay (`Ledger.Recost`), a
       bug: it booked the sales' units the pools did not hold at the sale's old average cost and the stock outside the
       pools at the material's old average, which do not add up to what the books held for them (2 sales of
       2026-11-26, 00:11 and 00:27: 7s 92c and 5s 59c too much). `Ledger.Recost` now keeps the books: those units carry
       what the books held beyond the pools (or `target`), shared by their cost, largest remainder; what finds no unit
       goes to `other`. Repaired once at load (`SalvagerDB.recostFixed`, `Ledger.FixRecost`): the fixed replay on a
       copy of the backup made before 0.3.120's, and each sale it moves that is still as that replay left it moves the
       same; one Log line. On a copy of the user's data the books are then in balance with 41s 47c carried in.
    - b. Not in the books' check: conversions (their cost moves with them), lost deposits (no cost), units sold with no
       known cost (no cost). `spec/archive_spec.lua` follows the identity through every flow on data shaped like the
       user's (opening stock, a pre-0.3.120 ledger, conversions, untracked sales, the purchases restored, the archive,
       Clear history).

126. **The archive: records rolled up, not dropped** (0.4.0, 2026-11-28). The user disenchants about 300 a day: 5000
    disenchants (the old bound) were 17 days, and the reports (30 days, all time) lost their history; posts were the
    last 300. `Ledger.Archive`, at load (after `Ledger.Expire`) and every hour (`ns.RollUp`, one Log line when it did
    something):
    - a. Disenchants, sales and posts are kept in full for 30 days (`Ledger.FULL_DAYS`; the Options' Days kept in full
       since 133), at most `Ledger.MAX_FULL`
       (10 000) of each kind: past it the oldest of all three kinds are rolled up early (one time `archive.upTo` for
       all). Sales whose money is still due wait. Older disenchants go into one bucket per UTC day, band, Salvager or
       not and item (`archive.d`: counts, paid, values, planned and promised, per material units, hits, known units and
       values, results per quantity); sales into one per day, material and kind (`archive.s`: units, gross, cut, net,
       cost, untracked, profit, away, deposits given back, deposits lost, and the sell price ratios to 0.001 and times to
       sell, to the second under 10 minutes, 10 s under an hour, a minute under a day, as samples with their units and
       count). Past 60 days (`DAY_DAYS`) the buckets merge per 30 days and band (no item: the old gear shows as one
       entry in item lists), past 365 days (`PERIOD_KEEP`) into one per band.
    - b. The weight by age (Model.Decay, 118) is kept as `e` = 2^((t - 1.7e9) / half-life) per sample: times
       2^(-(now - 1.7e9) / half-life) it is the weight now, so buckets merge without losing it; continuous with half a
       day added, it is within 1.2 % of the whole-day rule.
    - c. Everything that reads the records reads the archive too: `Ledger.Profits` (a bucket at its average time),
       `Accuracy`, `Report` (Odds), `Breakdown`, the cost shares, `HistoryTotals` (the Ledger's summary), `Results`,
       `Shapes`, `SellRatios`, `DepositRates`, `TimesToSell`, `Statement.Compute`, `Report.Totals`, the Market's
       Profit, the Breakdown's sold line, the Materials' "with my data". The lists of records (All purchases, the
       sales history) show the full records only. A report from a time inside a rolled-up day counts that day by its
       average time; past 60 days by its 30 days.
    - d. The Current batch: the units of the disenchants rolled up that no post or sale before `upTo` took (first in,
       first out) are `archive.head`; Ledger.Batch takes them first, before the full records, from what went after
       `upTo`. A sale kept whose post goes keeps its time (`postedAt`).
    - e. Measured: on a copy of the user's data rolled up 40 days later, Profits, Accuracy, Report, Breakdown, the
       books and the Current batch are the same, to the copper; results' weights within 1 %, ratios within 0.001; the
       ledger 615 KB -> 162 KB. Rolled up early at 300 and 100 records: the Current batch the same. The saved ledger
       (`Util.SavedSize`) at the user's pace (290 disenchants, 67 sales, 28 posts a day): 5.1 MB at 30 days (the
       full records), 6.0 MB at 120 days, 6.4 MB at a year and flat after (the archive 1.3 MB); at 10 times that pace:
       10.5 MB from 60 days on, flat (10 000 full records, 3.4 days of them; the archive 4.7 MB). The backups
       (`SalvagerBackup`, 88) keep up to 3 copies of the ledger on top. `spec/archive_spec.lua`: totals the same
       before and after, the learning within rounding, the batch with 1500 posts and an early roll-up, a bounded size.

127. **One change of 2026-11-28 (0.4.0, the user): Odds groups, the Salvager box, the mini panel always on, no window
    buttons in the main footer, full-width tables, sorting everywhere, one help layout, macros, no cut text.**
    - a. The Odds cards (114d, e): per group Rate, then the quantity: Material | Game rates: Rate, Qty | Your rates:
       Rate, Avg qty | (with "Show salvager columns") Salvager rates: Rate, Avg qty, light blue. A line
       after Material and before each group (`sep`); a heading row over the titles (`col.group` on a group's first
       column, `Widgets.CardList`: centred over its columns; a group too narrow for its heading widens, its columns
       share the room, `stack.groupWide`, and the gap checks allow those gaps). Results left the table: each row's
       hover says how many of your disenchants gave it; the facts row reads "Results N · Disenchants a/b · Weighted W
       · Loss chance", each with its help: Results = the results those disenchants gave (one per material a disenchant
       gave), Disenchants a/b = without / with the Salvager (b light blue), both as "Filter salvager results" says (both
       while "Show salvager columns" is on); Weighted red with "(few)" under `Model.FEW_RESULTS`, green at it or more
       (UI.md Tables 7), the help names the floor and the 30-day half-life. Every gear-type and quality heading sums
       up its bands ("Results N · Disenchants a/b", hover: what they are). A card is as wide as its facts in a row
       (`factsNeed`): they are never cut.
    - b. The Arcane Salvager box (2): a check box "Arcane Salvager" on the main window's Scan settings (the Levels
       row, left of Show top (was "Gear checks", 127n): the row with room), checked = buys valued with the bonus (`settings.salvagerBuy`). It
       replaces the Options' "Bonus in buy prices" (Auto/On/Off) and the footer's "Arcane Salvager bonus included".
       Migration once (`ns.SettleSalvager`, when the auction house opens or the main window shows: the bags are known
       then): "on" checked, "off" unchecked, "auto" checked when the recipe is known or one is in the bags; then
       `settings.salvager` goes. `/salv salvager on|off` sets the box. A disenchant counts as with the Salvager by its
       effect (Boosted Disenchanting, by ID) or a result over the table only: the setting "on" no longer marks every
       disenchant (the box is about buy prices). The Options keep "Starting odds" (the learning's prior).
    - c. (Order and buttons since 143a.) The mini panel (108d, 114g) is where the other windows open from: always on (at the auction house and away,
       with the main window or without; the main window no longer hides it), shown or hidden as the player left it
       (`windows.mini.open`, its X; Shift + left click on the minimap button), restored at login. Its buttons:
       Salvager, Ledger, Materials, Limits | Reports, Charts, Log, Options, Disenchant across. The minimap button:
       left click the main window (open or close) everywhere, Shift + left click the panel, right click Options; its
       tooltip lists them.
    - d. The main window's footer (101a) has no window buttons: the status texts, the gold, the bags, Play/Stop, Buy
       Top. Options is a gear icon in the title bar left of Minimize. The Auction house button went with no
       replacement: the window's X leaves only the auction house, and the Salvager button on the auction house brings
       it back. Its two texts (last scan, closest) wrap in the room left of the status and the gear Buy Top buys (both
       as wide as their text, never cut), and the list's bottom moves up for their lines (`layoutFooter`).
    - e. Every table spans its window (replaces 123b, the user: "No inset table should be shorter than the total size
       of the window where it is"): in a view of two or more tables each inset is as wide as the window's content, the
       narrower one's first column takes the spare room. That first column's room is the only gap allowed over 16 px:
       the self-check gives it to every table (the window's widest row less its columns), `layoutcheck` and the sim
       count the ratchet's gap without the first one (the window's slack holds it). `Widgets.TrimTables` only puts back
       an older trim.
    - f. Sorting (UI.md Tables 10), one implementation in `Tables.lua`: a click on a title sorts by it, again the other
       way round (numbers start highest first, text A to Z); the arrow is on the sorted title only and counts in its
       width; saved per table in `SalvagerDB.sorts[id]` (`{ key, desc }`, id = `list.sortId` or the column set). A row
       sorts by `row.sort[i]`, else by its cell's full text (`Util.SortValue`: money with coin icons in copper,
       percents and numbers as numbers, "MM-DD HH:MM" and "3h 5m" in time order, a range "low - avg - high" by its
       average; "-" and "" unknown, last both ways; ties keep the previous order). `Widgets.SortRows` keeps headings
       (`head`, `group`), totals (`rule`, `bold`) and notes (`span`) in their places and sorts the rows between them,
       each with the rows indented under it. Not sortable: a statement, a column of controls (`least`), `sort = false`,
       the Post window's and the Stand's price ladders (their order is what they show). The Purchases and the Charts
       keep their own grouping sort (`list.presorted`, the state through `list.sortState`). The main window: every
       column of Gear and Materials; a Gear group sorts by its best auction with its auctions under it; Profit and Avg
       return also set the scan's order (`dealSort`: what each scan checks first and Buy Top buys first), another
       column only re-orders the list. The Odds sort the rows inside each card, one order for every card.
    - g. Left-out columns: no "N columns left out" note any more (0.3.136, 107): the column chooser shows them unticked
       with the reason on hover (`Widgets.LEFT_OUT_REASON`), its own tooltip names them.
    - h. Help (UI.md Words 4): one builder, `Widgets.AddHelp` / `Widgets.Explanations`: a title, then each explanation
       on its own line, one empty line between, none after the last; a text is cut into its paragraphs and its
       sentences (". " before a capital letter). Widgets.Tooltip, HelpArea, HelpButton (the "?" panels: lines joined
       with an empty line), the tables' and cards' titles, rows' tips and the main window's titles use it.
    - i. Charts (Chart.lua): the scale's labels are measured in their font; the plot starts at the widest + 16 px, the
       labels right-aligned against the axis; the time labels stay inside the plot. The Market window is "Salvager
       Charts" (its frame `SalvagerMarketFrame` and its saved key stay, so its place stays); tabs Profit, Materials,
       Bands (was "Disenchant value"), Time of day; the Essences tab went (a saved view of it opens Materials; the Post
       window's combine-or-split line has its own prices). `/salv charts`, `/salv market` too.
    - j. Names: the Purchases subtabs "Mail (n)" (was "Not picked up") and "Pending (n)" (was "Current batch"), their
       total row "Pending N pieces", the empty note "Nothing pending: ..."; code and saved keys keep "mail" and
       "batch". The Limits' titles "Armor: Recommended price", "Armor: Override", "Weapons: ..." centred over their
       columns (`col.titleJustify`; the cells keep theirs; gaps and checks place the data by the cells').
    - k. Macros (`Macros.lua`): "Salvager Buy" (`/click SalvagerBuyTopButton`, Buy Top's global name) and "Salvager
       DE" (`/click SalvagerDisenchantButton LeftButton`), account macros (`CreateMacro(name, icon, body, false)`, icons
       INV_Misc_Coin_01 and INV_Enchant_Disenchant), made once at the first login with this version
       (`SalvagerDB.macrosMade`), out of combat (else at `PLAYER_REGEN_ENABLED`), only where `GetMacroIndexByName` finds
       none (one the player edited is left, one Log line), only with free slots (`GetNumMacros` against
       `Constants.MacroConsts.MAX_ACCOUNT_MACROS`, 120 on Forever; else one chat line with how many to free); one chat
       line when made. Options: "Create the macros again" (and `/salv macros`) makes a deleted one. Facts (Gethe
       wow-ui-source, branch forever): `C_AuctionHouse.PlaceBid` has `HasRestrictions = true` (a hardware event, not a
       protected call); `/click` (Blizzard_ChatFrameBase/Shared/SlashCommands.lua) calls `button:Click(mouseButton,
       down)` in the key press's event, so the click Buy Top gets is the hardware event; `CreateMacro` and
       `MacroConsts` from Blizzard_MacroUI and MacroConstantsDocumentation. Buy Top's click does nothing with the main
       window hidden or the button off. The Disenchant button keeps its attributes in combat (the client allows no
       change): its help and the macro's say so.
    - l. No cut text. The cause of the one that got past the gates (the main window's "Auction house closed · Arcane
       Salvager bonus included", cut in the client): the status was clamped to half the room left of Buy Top, which the
       tight windows (120) made small, and no gate ever showed that state: the stand-in and the sim have no Salvager
       recipe or item, so `SalvagerForBuy()` was false there and the text never drew. Now: (1) `canCut` only on a
       table's first cells (their text on hover); the main footer's texts, the Disenchant panel's Auto Loot note (it
       wraps), its bags' title and its next piece (the footer makes room), the List's first title, Gear Details' titles
       (anchored top and sides, laid out again after a width change) and the chart's labels are content. (2) The
       self-check (`Widgets.CheckLayout`) checks every FontString of the window (`Widgets.CutTexts`): one line drawn
       wider than its box, more lines than its height, outside the window (not under a frame that clips): "layout:
       <window>/<view> cut text: <first 40 characters>"; the Charts run it after the chart is drawn (`f.checkLater`).
       `spec/tight_spec.lua` fails on any such line and checks the states that change texts (the Salvager box on and
       off, Play, a purchase on its way, the auction house closed and open, the Disenchant panel with pieces and
       empty, the mini panel). (3) `make sim-check` draws those states too (`SIM_STATES`, SimDeals.lua's `/salvsim
       state`), the mini panel, and counts the self-check's lines; cut = 0 in every view.
    - m. The ratchet moved on purpose (reasons in `spec/ratchet.json` and the sim's): the Reports' smallest widths are
       their view's width (fixed width), the Limits wider by its longer titles, the Odds' line gaps 1 px (rounding of
       centred columns after a line), the empty Breakdown's smallest a normal gap where one column was; keys renamed
       (Mail, Pending, Bands) or gone (Essences; the empty Post, which only passed on a window an earlier test left
       open).
    - n. "Show top" (was "Gear checks", `settings.maxChecks` stays): the main window's box of how many of the best gear
       candidates each scan searches and shows (the best by the sort first); its help, the "?" line and the scan's Log
       line ("show top done: ...") say so.
    - o. Choices (UI.md Controls 2): `Widgets.Dropdown(..., single)`: a one-choice list of plain rows (a tint and a gold
       ">" on the current one, a click picks and closes); every one-choice call site sets it (Period, Show, Lines, Time,
       Times shown in, Salvager all/with/without, the Competition's Material, the Post's Duration, which was a row of
       three check boxes, `Widgets.Choice`, gone). The list is as wide as its widest option. `spec/tight_spec.lua`
       opens every dropdown of every window and the Options: a one-choice list has no check box, a pick closes it, a
       list of many stays open (one whose pick closes it without `single` fails), no on/off dropdown of two, no
       `W.Choice` in the source.
    - p. The Ledger's Sales buttons read "Check undercuts" and "Cancel undercut" (no count; "Checking n/m" and
       "Cancelling..." stay); the counts are in their tooltips ("N of your auctions are still for sale", "N are
       undercut: each click cancels the next one"); each as wide as its longest label in the button's font (was 150).

128. **Arcane Salvager core: the recipe in money, prices, buying from a price list, best times** (0.4.1, the user's
    brief of 2026-11-28, approved; the windows on top come later: the tab, the Buy/Sell market window, the two columns).
    - a. Facts (2026-11-28; wowhead.com/forever, foreverdb.net, icy-veins, the API docs of `Gethe/wow-ui-source`
       branch `forever`): Blueprint: Arcane Salvager is item 273103 (Uncommon Enchanting formula, item level 25, needs
       Enchanting 140, sells to vendors for 3s 75c; drops from Rath'mael, Shade of the Archmage, Charlga Razorflank,
       and foreverdb lists Happy Camper, Durotar, at 15s; traded at the auction house, about 5-10g). It teaches spell
       1263056 (10 s cast, tool Runed Golden Rod, reagents 2 Vision Dust 11137 and 1 Lesser Nether Essence 11174),
       which makes one Arcane Salvager 279985 (item level 28, stack 20, about 90s). Runed Golden Rod is item 11130 and
       **binds when picked up**: it is never at the auction house (its row has no price and no Buy). One wowhead comment
       says the recipe needs a Runed Truesilver Rod; the tooltip says Golden: not checked in the game.
    - b. Commodity or not: the API tells it per item (`C_AuctionHouse.GetItemKeyInfo(itemKey).isCommodity`;
       `GetItemCommodityStatus` takes a bag slot only). Vision Dust and Lesser Nether Essence are commodities (the
       material scan has searched them as commodities since 0.1; the user's data has their price lists). The Arcane
       Salvager stacks to 20: taken as a commodity. The Blueprint is a recipe of stack 1: taken as single auctions.
       Not seen in the user's data (no search of either yet): `Prices.IsCommodity` asks the game first and logs once
       when it says otherwise ("auction house: X is a commodity, not single auctions as the addon had it").
    - c. `Craft.lua` (pure): `Craft.Cost` (each reagent at the stock's average cost when you hold as many known-cost
       units as the craft needs, else at its price now; each part and the whole say "stock", "price" or "mixed"; no
       total when a reagent has neither), `Craft.Cheaper` (craft or buy, by how much), `Craft.Profit` (the sale price
       after the cut less the cost; no deposit), `Craft.Payback` (crafts that pay back the Blueprint, rounded up; none
       when a craft makes no profit), `Craft.Summary` (all of it, and per stack of 20). Glue: `Prices.Salvager()`
       (`IsPlayerSpell(1263056)` for "You know the recipe").
    - d. Prices: the full material scan also searches the Arcane Salvager tab's items that are not materials (the
       Arcane Salvager as a commodity, the Blueprint as an item search: its price is the cheapest buyout each, your
       own left out), into `prices` and `history` like a material; `Prices.ScanSalvager()` searches the tab's four
       items only (its Scan button). The age of the oldest material price (Play's rescan) still counts materials only.
    - e. `Buy.lua`, buying from a price list. One purchase at a time; `Scanner.HoldReason` says "purchase" while it is
       on its way, so the scan, searches, posts and cancels wait (SDD 105b), and `Buy.Can` is off while a gear purchase
       is on its way or the auction house answers a request (`Scanner.Ready`, the one-click rule 105m), with the reason.
       Commodities: `StartCommoditiesPurchase` in the click; the quote (`COMMODITY_PRICE_UPDATED`) is confirmed
       (`ConfirmCommoditiesPurchase`) only when it comes within `Buy.QUOTE_WAIT` (2 s) and its total is not over the
       ceiling, the total of the last search + `Buy.CEILING` (5 %); else `CancelCommoditiesPurchase` with a chat and a
       Log line; no quote in 2 s is cancelled the same way. `COMMODITY_PURCHASE_SUCCEEDED` books it,
       `COMMODITY_PURCHASE_FAILED`, `COMMODITY_PRICE_UNAVAILABLE` and the error event end it; no answer in 10 s is said
       and let go (a late success within 60 s is still booked). Single auctions (the Blueprint): `PlaceBid` in the
       click on the cheapest auction of a current item search (no browse since, `Scanner.browseEpoch`, and younger than
       `Buy.FRESH`, 60 s); else the click searches it first, past every hold, and Buy is on again with its answer
       (`Buy.Prefetch` on show or hover makes that rare, as 105i). No answer in 3 s: said, freed.
    - f. Books: a material bought enters stock at what it cost, outside the band pools (`Ledger.BuyMaterial`, the
       record in `ledger.matBuys` for 30 days, older ones as one sum, `matBuysOld`). The books' check (125) is now paid
       + materials bought + carried in = sales' cost + stock (`Ledger.Books().bought`); Clear history and the cost
       replay keep it. The Blueprint and the Arcane Salvager are no materials: no stock, only the gold journal (as
       "Other auction house") and the Log. Crafting is not booked yet: the reagents a craft uses stay in stock.
    - g. "Highest at" / "Lowest at" (`History.BestTime`, pure; glue `Prices.BestTime(id, "high" | "low")` on the Times
       option's clock, 110): the last 14 days of an item's history; each point counts as its price against its own
       day's average (a price that rises over the days does not make the late hours look high); the 3 hours from a
       whole hour on (past midnight too, 22:00-01:00) with the highest (lowest) average share, each window needing 3
       points from 2 days. "few" = fewer than 3 days or fewer than 12 hours of the day with points; "none" (no clear
       time) = the best window is less than 3 % from the day's average. It returns the window, its share against the
       day's average (the tooltip's "8 % higher"), the points and days; `History.WindowText` gives "18:00-21:00".
    - h. Specs: `spec/craft_spec.lua`, `spec/besttime_spec.lua` (synthetic history), `spec/buy_spec.lua` (the books,
       and the stand-in's auction house, which now records commodity purchases in `ah.commodityBuys` and tells
       `isCommodity` from `env.items[id].commodity`).

129. **The structured log** (0.4.1, the user's approved brief of 2026-11-28, branch log). Was: text lines
    "HH:MM:SS text" with a "== <date> ==" line per day, IDs in the text, one filter (all, trades and gold, errors).
    - a. A record is `{ t, lvl, cat, msg, kv }` in `SalvagerDB.log`: Unix time; ERROR (a Lua error, a failed action),
       WARN (something dropped, limited, given up, a fallback, no answer), INFO (what the player did and what the
       addon did for him), DEBUG (the detail of each search and page); one category word (session, scan, search,
       buy, mail, disenchant, post, sale, ledger, books, gold, competition, layout, ui, options); `msg` one short
       sentence in the player's terms (names, money as coins, written as g s c); `kv` the data for the agent (item
       and auction IDs, band, copper amounts, seconds, counts, flags; a table inside is one level of keys).
    - b. One API, `ns.Log(lvl, cat, msg, kv)` (`Log.lua`). The old form `ns.Log(fmt, ...)` goes through a shim:
       INFO and `ui`, ERROR where the text starts with "ERROR", the category word it starts with ("ledger: ...").
       Every call site of the addon is on the new form since the merge of 0.4.1 (Live, Buy, Macros and the window
       files moved last; a layout self-check line is WARN `layout`, a setting INFO `options`); `spec/log_spec.lua`
       fails on a call without a level and a category of the lists (its SHIM list is empty). The shim stays for
       old saved lines and for the specs.
    - c. Bounded at `LogBook.MAX` (5000; the Options' Log lines kept since 133), oldest first (`Util.Cap`, "log records"): its drop line is DEBUG (the
       log's rotation is how it works); every other bound's drop line is WARN.
    - d. The old text lines become records at the first read: their time from "HH:MM:SS" and the day line before
       them (lines before the first day line: the day before it; none: today), on the shown clock; level and
       category as the shim gives them. `Prices.SeedHistory` reads the records.
    - e. Text for the agent, logfmt: `2026-11-28T03:49:03+01:00 INFO disenchant "<msg>" item=4251 got.11083=2`
       (ISO time on the shown clock with its offset, level, category, the message quoted without color codes or
       links, then key=value sorted by key; a value with spaces or quotes is quoted). `/salv log export` writes the
       whole log as such lines to `SalvagerDB.logExport` (replaced each time; on disk after /reload); the layout
       dump (94) keeps `log` = the count of records per level and the 200 newest ERROR and WARN lines. `make layout`
       prints the counts, the ERROR and WARN lines, the layout self-check lines, and writes the export to
       `.agents/tmp/layout/log.txt`.
    - f. The Log window (`LogView.lua`): Time | Level | Category | Message, oldest first, a heading row per day;
       the level's word in its color (ERROR red, WARN orange, INFO white, DEBUG grey; the message in that color but
       for INFO); filters Search (the message), Level (the least level shown, Info and up at first; the old Errors
       filter becomes ERROR) and Category (any of them, at least one). The Message column is last: Widgets.List lets
       only its first column take the spare width and cut, so the message is cut to the room the other three columns
       leave (their widest words, measured) with "...", and its hover shows the level, category and time, the whole
       message, then its data, one field per line. (Since 0.4.26 the message wraps instead of the cut: SDD 156.) The window's smallest width is 560 (its filter row: Search, Level, Category).

130. **The Disenchant panel opens by itself only when a batch arrives** (0.4.1, the user, 2026-11-28: "The disenchant
    window opens seemingly random after I close it"). Cause: it opened whenever a gear's count of purchased pieces in
    the bags was higher than last seen (112f), so each piece taken from the mail, and each recount (a ledger event,
    the batch's pairing, the filter) that raised a count, opened it again after the player closed it. The rule now:
    - a. It opens by itself only when a batch arrives: the pieces of your purchases in the bags (`Panel.Pieces`) go
       from none to some, not on each further piece; not in combat (then when the fight ends, with its own log line).
    - b. Closed by the player while pieces are in the bags (its X, Close, Escape, the mini panel, the main window
       closing it): it stays closed until the count has been 0 again (the batch is done); then the next arrival may
       open it. `SalvagerDB.disenchantAuto = { had, dismissed }` keeps that over a /reload. The first check after a
       load (after the first bag update) only notes what is there: a /reload with pieces in the bags never opens it.
       The fight's own hide is not a close.
    - c. By hand it always opens (the mini panel, `/salv disenchant`); the Salvager DE macro clicks the button,
       which works with the panel closed.
    - d. After a fight it comes back only if it was open when the fight started, or a batch arrived during it.
    - e. Options, Disenchant panel: "Open the Disenchant panel when bought gear arrives in your bags"
       (`settings.disenchantAutoOpen`, on by default; since 133 the Disenchant tab's "Open by itself").
    - f. Each opening by itself is one INFO `disenchant` record, "panel opened: a batch arrived (N pieces)"
       (`kv.pieces`). `spec/disenchant_spec.lua`: 5 pieces from the mail one by one open it once; closed by hand
       it stays closed through more pieces and ledger events; a new batch after the last one opens it again; a
       /reload with pieces does not; the Options box off never opens it.

131. **Picked rows, Highest at / Lowest at, the Arcane Salvager tab** (the user's brief of 2026-11-28,
    brief-salvager-tab.md points 1, 1a, 1b, 3, 4; the AH button and the market window come later).
    - a. Picked rows are no headings. The Charts' picked row and the Disenchant panel's next piece were `group` rows
       for their band, and `Widgets.SortRows` keeps a group row in place: the rows around it sorted in runs before and
       after it, so a click on a row re-sorted the list (0.4.0's sort). Now `row.picked` draws the band only and sorts;
       `group` stays a heading. A group row with `item = true` (a competitor, a material that opens to its events)
       sorts with its rows under it (`Widgets.FixedRow`). `spec/picked_spec.lua`: every Charts view and column, both
       ways, a click on each row leaves the order as it was, one picked row; the old code fails it.
    - b. "Highest at" and "Lowest at" (SDD 128g) are columns 12 and 13 of the Materials tab and window
       (`Materials.BestCell`): the window's hours, `Prices.BestTime` cached per item and mode until the prices, the
       settings (the Times option) or the hour change; grey "few data" / "no clear time", sorted last both ways (the
       sort value is the start hour); the row's hover says how much higher or lower than the day's average, on how
       many prices and days, on which clock; the titles' help ends with the clock (`ns.TimesNote`, UI.md Data 3). The
       Materials tables get 139 px wider (the ratchet's Materials widths, on purpose). `Widgets.List` makes 14 cells a
       row (was 12), the main window 13. `spec/besttimecols_spec.lua`.
    - c. The main window's third tab, "Arcane Salvager" (`SalvagerTab.lua`, view `salvager` of `UI.lua`): a table of
       `Data.SALVAGER_ITEMS` in its order (Blueprint, Arcane Salvager, Vision Dust, Lesser Nether Essence, Runed Golden
       Rod) with Item | Price now (`ns.PriceOf`: the cheapest-N average of a commodity, the cheapest buyout of the
       Blueprint; "not scanned" / "none listed" in grey, * and ~ as the Materials' price; the rod "a tool: not used up", no price, its hover says it
       binds when picked up) | Age of the price | Highest at | Lowest at; every column sorts, the column chooser and
       the titles' help as the other tabs. Under it a statement (a `Widgets.List`, `statement`) of one craft from
       `Prices.Salvager()` (Craft.Summary, nothing computed again): You know the recipe; Craft one (each reagent at
       your Avg cost or at the price now, which one in its label; the cost to craft one as its total); Price to buy
       one crafted; Cheaper: craft or buy, by how much (green when crafting saves, red when buying is cheaper); Craft
       and sell one (the sale price after the cut, less the cost: the profit per craft, the last total) and the profit
       per stack of 20; without the recipe, the Blueprint's price and the crafts sold to pay it back ("never at these
       prices" when a craft makes no profit). A cost from the stock's average cost labels it and what uses it "Avg".
       The statement's title names the character and "at the prices now". The table is as tall as its rows, the
       statement takes the rest; on this tab the window is at least as tall as the whole statement needs (its
       least height, up to the screen), so no line is scrolled away. The window's width: the table's, the
       statement's or the controls', the widest.
       2026-11-29 (0.4.14, the user: "Remove the runed golden rod from the list of arcane salvager"): the table has
       four rows (`SalvagerTab.Items()`: the items the auction house sells), no Rod row, no "a tool: not used up", no
       Rod sentence in the Price now help. The Rod stays in `Data` as the recipe's tool (`auction = false`); the
       statement keeps what it said before (the recipe's tooltip names the tool, Craft one's says it is not used up):
       no new line for it.
    - d. Its Scan is at the right end of the tab's filter row (no filter there): `Prices.ScanSalvager()`, the four
       items the auction house sells; off with the reason away from the auction house, and while a material scan runs
       (it searches them too). `SPELLS_CHANGED` / `LEARNED_SPELL_IN_TAB` redraw "You know the recipe".
    - e. Gates: the tab is in every tight / fit / sim view by its tab; `spec/tight_spec.lua` also draws it in four
       states (prices or none, the recipe known or not) at both sizes; the sim's `check.sh` runs the same four states
       (`SimDeals.lua`, `salvtab-<prices|none>-<known|unknown>`). `spec/salvagertab_spec.lua`: the tab order, the rows
       with and without prices, the statement's lines from Craft.Summary (known, not known, stock costs as Avg, a
       losing craft in red), Scan off away from the auction house and its four items.
       2026-11-29: also that the Rod has no row and Scan does not search it.
    - f. Craft Cost and Craft Profit (0.4.17, the user, 2026-11-29: "The cost to craft one salvager goes in the title
       of its section, not as a new row ... rename the section Craft Cost"; the same for "Craft and sell one", renamed
       Craft Profit; "two separate inset tables"; the profits per craft and per stack "the same font size"; "sections
       with totals in their title are collapsible"). The statement is two `Widgets.List` insets under the items'
       table (`SalvagerTab.Statement`: `cost` and `profit`, each its title, total, help and rows). Each inset's title
       band is its section: the name in the first title ("Craft Cost", "Craft Profit"; "Avg" before it when it rests
       on the stock's average cost), the total in the amount column's title (gold and silver as a cell, the copper on
       its hover; the profit green or red with its sign). No total row and no bold font left: the profit per craft (a
       title) and per stack (a row) are both in the small font. Craft Cost holds the reagents (indented, they sum to
       its total), Price to buy one crafted, Cheaper and You know the recipe; Craft Profit the sale price after the cut
       and the Craft Cost (indented), the profit per stack, and without the recipe the Blueprint heading with its price
       and payback. What, for whom and at which time (Statements 1) is the first line of each title's help.
       A title band opens and closes its table (`list.titleOpen`, `list.onTitleClick` in `Tables.lua`: the arrow
       before the first title, the whole band the click target, its help areas too; the state `ns.HeadingToggle` in
       `ns.GroupState("salvager.statement")`, both start open). A closed inset is its title band (22 px); the window's
       least height on this tab follows both. Craft Cost is as tall as its rows, Craft Profit takes the rest. The
       layout check (`spec/layoutcheck.lua`) lets a closed table be as tall as its titles. `Layout.lua`'s dump cuts the
       titles of a list not on show (a title counted as shown by its own flag while its list was hidden: the second
       inset's 14 titles in full pushed the Log's regions out of the size bound in the dump spec). `spec/salvagertab_spec.lua`: titles hold the totals, no row repeats
       them, no bold row, a click on the band or a title closes and opens each, the state is saved.
132. **The last scan per material, the Salvager Auction window (Sell, Buy), crafting booked** (0.4.2, the user's briefs
    of 2026-11-28: brief-salvager-tab 2, brief-popout 4; open requests 4 and 5).
    - a. `LastScan.lua`: every commodity search answer (`COMMODITY_SEARCH_RESULTS_UPDATED` / `_ADDED`: the material
       scan, Post, Stand, the undercut check, the Breakdown's Scan, a Buy search) of a material or an Arcane Salvager
       tab item, and every item search of the Blueprint, leaves its price lines in `SalvagerDB.lastScan[itemID] = { t,
       lines, partial }`: the cheapest `LastScan.MAX` (30), each `{ p = unit price, q = others' units, mine = yours, who
       = the sellers' names the client gave (at most 3, "player" left out), n = its count of sellers }`; `partial` when
       the client held only the first results or lines were left out. The next search replaces it. Not in the ledger,
       so a backup does not carry it (market data). It listens from its own file: Prices.lua is unchanged.
    - b. The Breakdown window: at its top "Auction house  last scan 3 min ago" (live) and its table Seller | Price each
       | Units ("+N yours") | Units up to here (others' units at or under the price), sortable, the full inset width;
       never scanned: "No scan of <material> yet: click Scan <material> at the auction house." The three tables share
       the height (the scan's share 0.3 at first, `saved.scanSplit`; a bar under it moves it; each at least TABLE_MIN);
       the window's smallest height is 410. Footer: Auction (opens the Auction window for the material), then Scan
       <material>: one urgent commodity search through the Queue (`Prices.Refresh`, so the price follows); while a
       purchase is on its way the Queue holds it and the button says so ("Scanning...", the reason on hover); off
       away from the auction house with the reason.
    - c. The Salvager Auction window (`AuctionWindow.lua`, `SalvagerAuctionFrame`): tabs Sell and Buy for one item,
       `ns.Auction.Open(itemID, "sell" | "buy")` (no tab: Sell when you hold some and it is a commodity, else Buy). It
       replaces the Post window: Sell is the Post form as it was (Post.lua builds it into the window, `Post.BuildPanel`;
       its frame keeps the name `SalvagerPostFrame`), its Cancel now Close; Post.Open opens the Sell tab, away from the
       auction house or with none in the bags at once with the last price and Post off with the reason (until 0.4.1 it
       printed and did nothing). The Blueprint cannot be posted (PostCommodity): its Sell tab says so. The window stays
       open when the auction house closes (Post, Buy, Search again off, with the reason).
    - d. Buy: the left form as Post's (Quantity, of N listed by others; Cost of the cheapest N; Avg price each and the
       dearest; Price now; In your stock; Your gold; the 5 % ceiling note), the last scan's table at the right (a click
       on a line sets the quantity to its Units up to here), the footer Search again | Buy cheapest N | Close. Buy is
       `Buy.Click` (SDD 128e): one click buys; off with `Buy.Can`'s reason while the auction house answers, another
       purchase is on its way, too few are listed, or gold is short, and on again the moment it can (checked each tick
       while it shows). The Blueprint: "Buy cheapest" on its cheapest auction by the single-auction path (the mouse on
       Buy searches it again when its search is not current). After a purchase is answered the item is searched again.
    - e. Crafting booked (`Crafted.lua`): `UNIT_SPELLCAST_SUCCEEDED` of the player with spell 1263056, once per cast GUID,
       takes the reagents out of stock at their cost (`Ledger.Take`, known-cost units first, as a sale) and adds that
       cost to `ledger.crafted`; each craft is a record in `ledger.crafts` (the newest 500, `Util.Cap`). The Arcane
       Salvager gets no stock of its own (it is no material). The books' check: paid + materials bought + carried in =
       sales' cost + stock + crafted (`Ledger.Books().crafted`). Reports, Books check: the lines "Materials bought" and
       "Less the reagents of your crafts". An INFO `ledger` line "crafted 1x Arcane Salvager: ...".
    - f. Specs: `spec/lastscan_spec.lua`, `spec/auction_spec.lua`, `spec/crafted_spec.lua`; tight and fit open the
       Auction window (both tabs) where they opened Post; tight checks the Breakdown and the Auction window scanned, never
       scanned, with a purchase on its way and with the auction house closed; the sim draws the window `auction` and the
       states `lastscan-never`, `lastscan-some`, `lastscan-closed` (where the source has the files).
    - g. The AH button (0.4.5): a last column "AH" in the Materials tab, the Materials window (it replaced Post) and the
       Arcane Salvager tab, `ns.Auction.Open(itemID)` (Sell when you hold some, else Buy; its tooltip says which), off
       for Runed Golden Rod with the reason (`Auction.ButtonState`). `spec/ahbutton_spec.lua`.
       2026-11-29 (0.4.14, the user: "Replace the AH button with buy or sell correspondingly", then "In materials the
       default tab that opens in the window is sell, in arcane salvager is buy"): the place decides, not the bags. The
       Materials tab and window say "Sell" and open the Sell tab; the Arcane Salvager tab says "Buy" and opens Buy (`ns.Auction.Open(id, "sell"|"buy")`,
       `Materials.AhState(id, tab)`, the text is the tab that opens). The tooltip names the tab and says how many you
       hold. "..." while the price loads, with its reason; Runed Golden Rod reads "Bound", off with "binds when picked
       up" (no action word on a button that can never act). The column title is "Auction" (`Materials.ACTION_TITLE`):
       UI.md Words 3 wants a noun that says what the column holds, no verb; it does not sort (Tables 10).
       `spec/ahbutton_spec.lua` (text and tab agree in each place, before and after the bags change).
       2026-11-29, later (the user: "The button for sell should be disabled for materials we dont have and enabled
       for the ones we do, like it used to be"): Sell is off with none in the bags, "You hold no <material>: nothing
       to sell." (`Auction.ButtonState`), on with some; it follows the bags at the next refresh (BAG_UPDATE_DELAYED).
       This replaces "with none held too" above. Buy (Arcane Salvager tab) is on whatever the bags hold.
    - h. Every cell of a last-scan table has its own colour code: the client's reused font string drew a plain cell in
       the colour of the text it had before (the grey empty note), so the first row read grey. Unknown seller grey,
       names and numbers white, You gold. `spec/scancolour_spec.lua` (the note first, then lines, and back).
       2026-11-29 (0.4.14, the user: "In the buy tab we dont care about the seller name, remove that column"): the Buy
       tab's table is Price each | Yours | Units | Units up to here (`LastScan.Columns({ yours = true })`); Price each
       is its first column, right-aligned money, the one that takes the spare width (Tables 2); a saved sort on Seller
       falls back to Price each, cheapest first. Yours stays: you cannot buy your own. The Breakdown's table keeps its
       Seller column. The Buy tab opens with a quantity of 1 (the user: "The default amount to buy is 1.") from a row's
       Buy, the Breakdown's Auction and a tab change to Buy (`Auction.Select(key, fresh)`); typing or a click on a
       price line changes it. "Avg price each of these N" follows the quantity; "Price now (avg of the cheapest 20)"
       stays the stored price of the material scan. `spec/buyquantity_spec.lua`, `spec/auctionfix_spec.lua`.
    - i. After the picture review (0.4.8): the Sell tab's listings and its "Lowest listing" line come from one search
       (`Post.ShownMarket`): the client's when it holds one ("now"); else the last scan's lines or the stored price,
       whichever is newer, "at the last scan, <age>"; with neither, "Not searched: open the auction house." (never
       "Nobody else lists it" without a search). Undercut lowest takes that lowest. The Your price and Your break-even
       lines carry their price under Price each and their name after it. The counts read "N units in M price lines"
       (Sell and Buy), one count a line. Undercut lowest and Break-even are off with the reason when there is nothing to
       set. Buy: "Avg price each of these N" (the last scan's units it would buy) and "Price now (avg of the cheapest
       20, scanned <age>)"; yours in a column "Yours"; the ceiling and books paragraph behind its "?"
       (`Auction.BuyHelp`). The window is as tall as its tab's form or table needs (3 to 14 rows, then it scrolls;
       `Auction.FitHeight`). `spec/auctionfix_spec.lua`.
    - j. The Sell tab's Duration is a row of radio buttons (2026-11-29, the user: "as the original auction"), until
       0.4.13 a one-choice dropdown. `Widgets.Radio` (`Radio.lua`, uiKind "radio"): the game's
       `UIRadioButtonTemplate` (`Blizzard_SharedXML/Shared/Button/CheckButtonTemplates.xml`, branch `forever`) where
       the client has it, else its art `Interface\Buttons\UI-RadioButton` drawn; the label at its right, a click on
       the label picks too. The labels and their order are the game's `AUCTION_DURATION_ONE`, `_TWO`, `_THREE`
       ("2 Hours", "8 Hours", "24 Hours" on Forever, as the sim draws them with the game's strings; Short, Medium,
       Long where the client has none). Off, each keeps its circle and its choice, grey (disabled art, as 133's check
       boxes). Fact: the game's own sell frame on `forever`
       (`Blizzard_AuctionHouseSellFrame.lua`, `AuctionHouseAlignedDurationMixin`) shows them as a dropdown whose
       entries are radio buttons (`CreateRadio`); the row matches the older auction house the user asked for. One is
       checked (`settings.postDuration`, kept over a /reload), the deposit follows a click at once. Off with Post's
       reason where Post is off for a reason outside the form (the auction house closed, a purchase or a post on its
       way, not sold by the unit, none in the bags); a quantity or a price being typed leaves it on.
       `spec/radio_spec.lua`.
    - k. A material nobody else lists (2026-11-29, the user: "I can't choose a price in the sell tab"): the price
       stayed 0 0 0 with Post off ("Type a price.") where no price was stored. Now its starting price is the first
       known of: the last scan's cheapest line, Salvager's price (`ns.PriceInfo`, the Materials Price, with its age:
       "the last price seen, 2 h ago"), the break-even + the cut ("your break-even + 5 %") (`Post.Start`); the
       form's first line says which. None known: the boxes are empty and Post says "Set a price.". The boxes always
       take a price, Break-even is on wherever a break-even is known, Undercut lowest is off with its reason, Post is
       on with a quantity and a price. `spec/nobodylists_spec.lua`.
    - l. A table not placed yet (2026-11-29, the client's self-check: "auction/sell cut text: Price each" at 03:56,
       the Sell tab clicked after Buy; "materials/materials cut text: Material" at 04:37): a panel shown in this frame
       has width 0 until the client places it; the table's Refresh then left every column but the first out and gave
       the first 10 px, and the self-check read that before the table's OnSizeChanged laid it out again. The sim and
       the stand-in place at once, so they never saw it. Now a table of width 0 lays out as wide as its columns need
       (`Tables.lua`, `list:Refresh`). `spec/unplaced_spec.lua`.
133. **The Options in tabs, sliders, the log's and the archive's bounds set there** (0.4.x, the user, 2026-11-28,
    brief-options.md, branch options). Was: one long panel under a line "Disenchant trading: what gear to buy, and what
    your materials cost you." (gone, in the window and in the game's panel), number boxes for every number, the
    log's bound (5000) and the full records' 30 days fixed.
    - a. (Since 166 six tabs: Integrations gone. Since 143 seven tabs: Macros and Integrations added, the TSM rows and the macros moved there.) Five tabs (`Widgets.Tab`, the tab seen last remembered, `windows.options.tab`): Scanning (Required level,
       Rest between Live rounds, Full round every, Scan prices again after, Price from the cheapest, the two TSM rows
       of h), Buying
       (Starting odds, Highlight returns from, Macros), Disenchant (Quality, Gear, Item level, Open by itself: the
       Disenchant panel's filter, 112b, 130), Windows (Times shown in, Open with the auction house, Reopen windows,
       Minimap button, Mini panel), Data (Log lines kept, Days kept in full, Size, Backup: Restore backup, History:
       Clear history, on a row of its own under it, apart from the frequent action, UI.md Controls 7). Counts are
       digits only ("5000"), as everywhere in the addon. The game's AddOns panel shows the same tabs, one at a time (its title "Salvager" and Open Salvager
       above them); its smallest width is what its widest tab needs.
    - b. A row per setting (UI.md Controls 16): the name at the left, one column of names per tab, the control in the
       next column (a check box there has no text of its own, as in the game's settings), a grey line under it with
       what it does; the help on hover of the name and the control. A heading per group. Number boxes only for exact
       values (required and item levels); other numbers are sliders. The window is as wide and as tall as the tab on
       show (its widest row, measured; the game's dropdown measured as the client draws it).
    - c. `Widgets.Slider` (`Slider.lua`): the game's `MinimalSliderTemplate` where the client has it, else a bar and
       the game's knob drawn; a list of steps; the value next to it in words ("8 s", "5000", "Unlimited"); saved once
       when the mouse lets go (a drag through the steps is not a setting each, and does not drop log lines on the
       way). A 0 at the end of the steps is Unlimited (Never for Scan prices again after), a 0 first is Off (Highlight
       returns from). A value saved off the steps shows as it is, the knob on the nearest step.
    - d. Log lines kept (`settings.logLines`): 500, 1000, 2000, 3000, 5000 (default), 7500, 10000, 15000, 20000,
       Unlimited (0). `Log.Max()`; the oldest go at the next line (Util.Cap, its DEBUG drop line, 129c).
    - e. Days kept in full (`settings.fullDays`): 7, 14, 30 (default), 60, 90, 180, 365, Unlimited (0: never rolled
       up). `Ledger.FullBounds(days)` gives Ledger.Archive its `fullDays` and `maxFull`: the count bound (MAX_FULL,
       10000 a kind) grows with the days (10000 per 30 days, never less), so at the same pace the count does not
       roll up what the days keep; Unlimited has neither. `ns.RollUp` passes them, and runs when the setting is saved
       (a shorter time rolls up now, as the hourly roll-up would; nothing rolled up comes back). The roll-up keeps
       every total and what the forecasts learn (126). `Ledger.EXPIRE_AFTER` stays 30 days: it drops what waits for
       something that will not come (a purchase whose mail never matched or never disenchanted, a sale never paid),
       not history, so keeping more days of records does not need it; posts follow the setting (they are rolled up
       with the records). The materials bought (`matBuys`, 128) keep 30 days too (their cost stays in `matBuysOld`).
       The row says it in a grey line of its own: "Unmatched purchases still go after 30 days." (from EXPIRE_AFTER).
    - f. Sizes: under each of the two sliders the size now and at the setting, from what the saved data holds when the
       Options show (`Options.Measure`: the log's bytes per line, the full records' bytes per day over the days they
       span; `Util.SavedSize`): "Now 874.7 KB (5000 lines). At 10000 lines: about 1.71 MB.", Unlimited: "it grows
       about X a day". A grey line under it where the whole saved data would pass 20 MB ("Saved data about N: the game
       loads all of it at every login"; Unlimited: in a year); it takes room only while it shows. The Size row: the
       saved data and the backups, the log's lines and the gold journal's changes.
    - g. `spec/options_spec.lua`: every setting in its tab, a grey line under each row, one column of controls; no top
       text; the tab remembered, the window as wide and tall as the tab; the sliders' ends (Unlimited, Never, Off), a
       drag saved once; a value off the steps; the log's bound and Unlimited; the roll-up at 14 days and none at
       Unlimited, `Ledger.FullBounds`; the size lines and the warning; the mini panel's box; the game's panel with the
       same tabs; the TSM rows off with the reason without TSM, their defaults, the one-choice list; the macros
       button. The fit, tight and sim gates walk each tab at both sizes (the sim's `check.sh` adds the Options where
       the source has `Slider.lua`; Scanning 465 px, Buying, Disenchant and Windows 399, Data 480; nothing cut).
    - h. (Removed by 166; before that replaced by 143c: one row "Material prices from TSM" on the Integrations tab.) TradeSkillMaster rows on the Scanning tab, the settings of the price sanity (134d, 134h, which reads them):
       "Check and fill material prices with TSM" (check box, `settings.tsmPrices`, on by default) and "TSM prices from" (one-choice dropdown, `settings.tsmRealm`: `auto` Automatic (nil), `realm`
       Your realm, `alt` TSM's other realm, `region` Region; `Options.TSM_REALMS`). Both are off, with "TradeSkillMaster
       is not loaded." on hover (UI.md Actions 3), unless `TSM_API` exists (what 134 reads; `Options.TsmLoaded`,
       checked each time the Options show). A row is one `page:Row` call, so a tab takes a new
       setting in one place.
    - i. The game's AddOns panel shows one tab at a time, not stacked: its canvas has a fixed height that the five
       tabs stacked (about 1300 px) would overflow without a scroll frame, and one page at a time is the same
       control as the window's.

134. **Price sanity: thin markets and TSM as a second source** (c to h, the TSM part, removed by 166; a and b stay) (0.4.2, the agent's brief of 2026-11-28 on the user's
    standing order, branch prices; open request 7). Measured: the user's prices against TSM's AppHelper data of that
    day, most within 10-20 %; two far over Normal-Horde's: Large Glimmering Shard and Small Radiant Shard. The saved
    scans keep no price lines, only price, lowest and units listed; the history of 2026-11-28 shows what happened:
    Large Glimmering Shard's cheapest listing jumped from 54.00s to 98.33s (308 units, then 703 at 92.20s; valued at
    the ceiling, 62.48s); Small Radiant Shard had 8 units listed in all, at 1g99s99c (valued 1g04s63c, 1.25 × the
    24 h median). In both scans the 20 units came from one line, so the cut inside a scan (a) changes neither; the
    ceiling (b) and TSM (c-e) do. TSM's data of that day (copper): Large Glimmering Shard market value 3998
    Normal-Horde, 5659 PvP-Horde; Small Radiant Shard minimum buyout 7235 / 8699, market 7570 / 8712; Soul Dust market
    425 / 460. The user's last scans (4900, 8699, 437) match PvP-Horde's minimum buyouts almost to the copper: his
    realm is PvP-Horde.
    - a. A thin scan (3): the cheapest `priceUnits` units' average, unless the most expensive unit taken costs more
       than `Prices.THIN_SPAN` (1.5) × the cheapest: then the units-weighted lower median of those units
       (`Prices.PriceOfLines`). The median, not "the lines up to a cut": a cut at 1.5 × the cheapest lets one cheap
       unit (1 at 10s, 19 at 80s) set the price; the median gives 80s there, and 80s for 6 at 72.35s, 6 at 80s, 8 at
       1g99s99c (average 1g22s). Logged as INFO `scan` with the average it replaced (`kv.average`). Dust (one line of
       20 at 4.37s, or lines within 1.5 ×): unchanged.
    - b. The ceiling's thin market (67b): fewer units listed than `priceUnits` (was: under 5) caps the price at the
       24 h median. Small Radiant Shard's scan of 8 units: 1g04s63c → 83.70s. A scan of 20 units or more: unchanged
       (1.25 × the median).
    - c. (Removed by 166.) `Tsm.lua` (pure, the API passed in): TSM's values only through its public `TSM_API.GetCustomPriceValue(source,
       "i:<id>")` with AuctionDB's sources `DBMinBuyout`, `DBRecent`, `DBMarket` (TSM's realm), `DBAltMinBuyout`,
       `DBAltRecent`, `DBAltMarket` (the "alt realm" set in TSM's own settings) and `DBRegionMarketAvg`; each call in
       pcall, a missing value or an error counts as none; cached 5 min per item, 30 s when TSM had nothing (it may not
       have loaded its data yet). No TSM_API (TSM not installed): nothing, prices as before; no dependency.
       Facts read from TSM 4.15 (no code taken): on Forever TSM names its realm from the game rules (PvP rules →
       "PvP", else "Normal", plus the faction: "PvP-Horde"), as `GetRealmName` gives nothing (75b); it loads that
       realm's data, its alt realm's and the region's, and no other realm's.
    - d. (Removed by 166; before that replaced by 143d: always your realm, the region's where it has none; `tsmRealm` and `Tsm.Choose` gone.)
       The realm (`settings.tsmRealm`): "auto" (default): TSM's realm, that is the player's, when TSM has values of
       it; else of the alt realm and the region the one whose market values lie closest to the last scans (the
       median of |ln(TSM ÷ ours)| over the materials scanned in the last day, `Tsm.Choose`, `Tsm.Gap`); worked out
       again every 5 minutes, a change logged as INFO `scan` "TSM prices: your realm's values (...)". "realm", "alt",
       "region": that one. The Options row (a one-choice dropdown "TSM prices from": Automatic, Your realm, TSM's
       other realm, Region) is on the Options' Scanning tab (133h).
    - e. (Removed by 166.) Outlier guard: our price (after the ceiling) over `Tsm.GUARD` (1.5) × TSM's market value of that kind (the
       region's when it has none) takes that value. `ns.PriceInfo` src "guard", marked `~` (`ns.PriceMark`), its note
       "TSM's market value N, yours M: the lower is used" (`ns.PriceNote`; the material tooltip shows it); a WARN
       `scan` record at the scan. Large Glimmering Shard at the ceiling 62.48s: 39.98s with Normal-Horde's data,
       unchanged with PvP-Horde's (1.5 × 56.59s = 84.89s).
    - f. (Removed by 166.) Gap filler: no price of ours fresher than a day (own, then the other essence form) → TSM's pessimistic
       value: the lowest of that kind's minimum buyout, recent and market value, else the region's market value (src
       "tsm", marked "TSM" in grey; the age cell `ns.PriceAgeText`: "TSM, 3 h old"). As the lowest of TSM's values,
       a buy limit never rests on more than it. No TSM value: the old price (older than a day) or the other form's,
       as before. Order: own fresh, pair fresh, TSM, own old, pair old (until 0.4.1 an old own price came before a
       fresh pair).
    - g. (Removed by 166.) The age of TSM's data: TSM_API gives none. The TOC loads Salvager after TSM (`OptionalDeps:
       TradeSkillMaster`) and so before its AppHelper, whose data file hands each data set to TSM's global
       `TSM_APPHELPER_LOAD_DATA(tag, realm, text)`: `Tsm.Hook` wraps it once, notes the text's `downloadTime` (its
       first 64 characters only) and passes every call on unchanged. Age = now − the newest
       `AUCTIONDB_NON_COMMODITY_DATA` (realm, alt) or `AUCTIONDB_REGION_STAT` (region) download; not known → "TSM".
    - h. (Removed by 166; before that replaced by 143c: `settings.tsmData`.) `settings.tsmPrices` (on): off = TSM is not asked. Its Options box (133h), and the marks in the tables
       (`ns.PriceMark(ns.PriceInfo(id))` before the price, `ns.PriceAgeText` in the age cell, `ns.PriceNote` on the
       row's hover), are wired at the merge: the window files are not in this branch. `spec/prices_spec.lua` (the
       scans of 2026-11-28 as fixtures: game prices only).
135. **Reports of 2026-11-28: Sales titles each or total, SV/EV %, gear bought under a pricing fault, the camp
    planner** (stream F; open requests 9-12 of 2026-11-28).
    - a. Sales tables (the Ledger's Open auctions, Sold, History): `Material | Status or Sold | Time or Collected |
       Price each | Price total | You get (You got) | Cost | Profit total | Profit each`, each money title with its
       help. Profit each = Profit total ÷ the units with a known cost ("not known" where none); empty for an auction
       that expired or was cancelled (no unit sold). It is at the right of Profit total, the column it comes from.
    - b. Accuracy, By band: `SV/EV %` after `AP/EP %` = (Sold value − Average value) ÷ Average value, in percent;
       green above, red below, with its sign; grey with "*" under 20 disenchants or when more than half of the row's
       materials are not sold yet; "-" with no Average value. Why: the profit is a small part of the value, so 3 %
       less value reads as about 15 % less profit in AP/EP %; the two side by side tell a value error from a
       profit error.
    - c. (Removed by 147a, 2026-11-29: no pricing fault apart.) Gear bought under a pricing fault (`Fault.lua`, pure; `Fault.Find(disenchants)`), a disenchant with a known
       cost that is (1) marked `pricingFault` (a one-time repair may set it: none does yet), or (2) judged at the
       purchase as other gear (`judged` q/cls/band not the record's own: the fault of 66, the test of
       `Gold.Losses`), or (3) without `judged` (bought before it was kept, or a restored or mail purchase), its
       Average value when bought nearer (as a ratio) to the median Average value when bought of another quality of
       the same gear type and band than to its own band's, where the two medians are at least `Fault.APART` (1.5)
       times apart, each from at least `Fault.PEERS` (2) records judged right. On a copy of the user's data
       (2026-11-28 03:55): 871 disenchants, 712 with `judged`, none judged wrong; rule (3) finds exactly the two Red
       Mageweave Headbands of 2026-11-26 02:22 UTC (Uncommon Armor 46-50, valued at 2g 23s 28c each, the Rare 46-50
       median 2g 17s 53c, their own band's 84s 94c). No name or item is written in the code.
    - d. (Removed by 147a.) The Accuracy view: they leave All bands and the bands (their own `keep` on `Ledger.Accuracy`), and come last
       as a section "Bought under a pricing fault  N pieces" with its own totals (a heading that opens and closes,
       `fault` in the view's closed headings), one row per piece under it, newest first, its hover says why (the
       band it was valued as, or the two medians). All bands' hover says how many are left out. By material keeps
       them: their materials were valued at the right prices. Rolled-up days (126) are not told apart: after 30 days
       the pieces are in the archive's sums with the others.
    - e. (Removed by 147g, 2026-11-29: the Camp tab is gone.) The camp planner, the Reports' sixth tab "Camp" (`Camp.lua` pure, `CampView.lua` the rows, `ReportsWindow`
       the layout; no filter row: it is for now, not a period). `Camp.Plan`: room for gear to buy = the least of
       the free bag slots less the pieces still in the mail, and the pieces a camp can disenchant
       (`Camp.MINUTES` 15, 76, ÷ the pace) less the pieces bought in the bags and in the mail; the listings on offer
       (`Scanner.deals`, not those being bought; their Avg profit as the scan computed it, with or without the
       Salvager's bonus as the main window's box says, a statement line says which) are taken the best Avg profit
       first (a tie: the cheaper), one slot each, skipping what the gold left does not pay; a piece of no profit is
       never taken. What limits it: no Arcane Salvager in the bags, else bag slots or time (the one that filled),
       else gold (pieces skipped for it), else the listings. `Camp.Pace`: the median gap of two disenchants with the
       Salvager within 30 s, from 10 gaps; before that the first camp's 150 s for 36 (74). Materials need no slot
       of their own: each disenchant frees its piece's slot first. Its tables: a statement (Salvagers in the bags,
       free bag slots, pieces in the mail and in the bags, pieces a camp can disenchant, gold at hand, valued with
       the bonus, what limits the camp) and the bands (`Band | On offer | Avg profit per bag slot | Pieces to buy |
       Gold to pay | Avg profit`, by Avg profit per bag slot of the pieces on offer, the best first; the band named in
       full, "Uncommon Armor 26-30", as the list is a buy order and not the grouping of 80; "Next camp" totals last).
       An empty table says to run a gear scan.
    - f. Specs: `spec/reports_spec.lua` (a-d), `spec/camp_spec.lua` (e); the tight, fit and sim gates click the new
       tab and columns like every other.
136. **The macros' icons: a file ID or the bare texture name, never a path** (the user, 2026-11-28: "You didn't
    give the macro an icon, so I can't assign it to any bars"). Cause: 0.4.1 called `CreateMacro` with a full path
    (`Interface\Icons\INV_Misc_Coin_01`), and the macros got no icon.
    - a. The fact, from `Gethe/wow-ui-source`, branch `forever`: `Blizzard_FrameXMLBase/IconDataProvider.lua`,
       `IconDataProviderMixin:GetIconForSaving`, strips `INTERFACE\ICONS\` from a string icon before it is saved, and
       keeps a number (a file ID) as it is; the list the macro frame offers (`GetMacroIcons`, `GetLooseMacroIcons`)
       holds file IDs or bare names. `Blizzard_APIDocumentationGenerated/UIMacrosDocumentation.lua`:
       `C_Macro.GetSelectedMacroIcon` returns a `fileID`; `SpellDocumentation.lua`: `C_Spell.GetSpellTexture`
       returns `iconID` (a `fileID`). The question mark is file ID 134400 (`QuestionMarkIconFileDataID`,
       IconDataProvider.lua). Not settled by the source: the generated docs have no entry for `CreateMacro` or
       `EditMacro` (they are not in a documented namespace), so that a path fails is the user's report, not the
       source; that a bare name and a file ID work is what the game's own frame saves.
    - b. The icon (`Macros.Icon`): Salvager DE, the Disenchant spell's (13262) file ID from `C_Spell.GetSpellTexture`
       (or the old global `GetSpellTexture`); else, and for Salvager Buy, the file ID from `GetFileIDFromPath` where
       the client has it, else the bare name (`INV_Enchant_Disenchant`, `INV_Misc_Coin_01`); last
       `INV_MISC_QUESTIONMARK`. Never a path.
    - c. The repair (`Macros.Repair`): at each load, and in "Create the macros again" (`Macros.Create(true)`), a
       macro named Salvager Buy or Salvager DE whose text is still the addon's and whose icon is none, 0, 134400,
       a question-mark name, or a path gets `EditMacro(index, nil, icon)`; one INFO `ui` log line each ("macro
       <name>: had no icon (<old>): icon <new> set"). A macro whose text the player changed is never touched. In a
       fight it waits for `PLAYER_REGEN_ENABLED`; the repair after a fight never makes a deleted macro again.
    - d. `spec/macros_spec.lua`: the icons made (a file ID, a bare name, never a path), the fallbacks, the 0.4.1
       macros repaired at load (and only once), a path and a question-mark name repaired by "Create the macros
       again", the player's edited macro untouched, the fight case.

137. **Requests: one gate, as TSM and ForeverForge Auction do it; the filter hides deals, it never deletes them** (the
    user, 2026-11-28: "I wanna make requests the same way they do, theirs actually work, ours is just shit"; first,
    "I was searching with 0% return and I got some results at 16 and 17, now I switched it to 15% and I get 0
    results, explain"). His log of 20:20–21:01:
    min return 0 % filled the Scan List (633 deals); 20 % at 20:56:58 deleted all 633 ("left out, they are over their
    buy limit now"), the 16–17 % ones too; 15 % at 21:01:10 brought nothing back: the deleted auctions were gone,
    `seen` was wiped but a key is searched only when a look reaches it, and from 20:58:55 every Live round sat on one
    look that got no page ("1 looks of 16 targets, 0 pages, 40.1s (took over 40s, ended)", rounds 258 and 259; the
    auction house free 0 % of those 196 s). The same log, 19:04–21:01 (about 800 gear searches, 275 Live rounds):
    12 searches dropped by the auction house, 20 answered without their event, 98 browse and look lines without a page
    (15 Live looks, 67 "no first page" and 16 "no page" of the full scan's browses), and 85 searches on hover ("the
    mouse is on its Buy and a browse came after its search"), up to 4 in one second and 13 in ten seconds: every Live
    look is a browse, so every listed deal was stale after each round, and each row the mouse passed sent a search
    ahead of every hold. Facts of FFA 2.8.19 and TSM 4.15.9 (behaviour only, no code):
    `.agents/handoff/brief-requests.md`.
    - a. Hidden, not deleted (`Scanner.Refilter`, on `SALVAGER_SETTINGS`: min profit, min return, max price, bands,
       qualities, gear type, the Arcane Salvager box, limit overrides, the item-level filter). `Scanner.deals` holds
       only the deals the filter shows now (every reader, the Scan List, Gear Details, Buy Top, takes that list, so
       the windows did not change); the others move to `Scanner.hidden` with their numbers (`d.hidden`), kept 15 min
       from their search (`HIDDEN_KEEP`). A looser filter shows a hidden deal again at once when its search is current
       (no browse since, 105a); a stale one is searched first (c), then shown. A search answered after a settings
       change sorts its new rows the same way. A row being bought is never hidden. A search of a key, a sold row,
       emptying the list and closing the auction house drop its hidden rows as they drop the shown ones.
    - b. Never bought: `Scanner.Buy` sends nothing for a hidden deal (one INFO line), `Scanner.Cheapest` and
       `Scanner.Prefetch` skip it.
    - c. Searched first: `Live.seen` keeps per key the buy limit of its last search and its band. A filter change
       (its signature: the band limits and values, gear type, item-level filter, max price) moves to `Live.first` the
       keys whose last search may have left out what is let through now (its cheapest listing is under the new limit
       and the limit is higher than that search's, or the key has no shown deal) and the gear of the stale hidden
       deals now let through; the next round searches them before the changed ones (best first, within the item
       checks setting), and starts at once (no rest; one running ends first, then the next starts at once). The same
       event without a filter change (a window opened) only re-sorts the rows.
    - d. `spec/live_spec.lua`: 0 → 20 → 15 % shows the 16.5 % deal again with no request; the stale case searched
       first in a round that starts at once; a hidden deal never bought by any button.
    - d0. One sender (phase 3): `Queue.lua` is the only file that names a C_AuctionHouse send function
       (`spec/requests_spec.lua` scans the source for the client's 26 of them, AuctionHouseDocumentation.lua). What the
       player clicks goes through the gate's own functions, sent in the click (the game needs its hardware event, so
       none is ever held for a later tick), and only with the lock open, else refused with one reason (`Queue.BUSY`;
       the buttons follow the lock, UI.md Actions 2): `Queue.PlaceBid` (Gear Buy, Buy Top, Gear Details, the Auction
       window's Buy), `Queue.StartCommoditiesPurchase`, `Queue.ConfirmCommoditiesPurchase` (in its price event),
       `Queue.CancelCommoditiesPurchase`, `Queue.PostCommodity` (and its confirmation), `Queue.CancelAuction`
       (`Queue.OnCancelAuction` hooks every cancel). Each is counted, and until its answer (PURCHASE_COMPLETED,
       COMMODITY_PRICE_UPDATED/UNAVAILABLE, COMMODITY_PURCHASE_SUCCEEDED/FAILED, AUCTION_CREATED, SHOW_ERROR) or its
       clock (3 s; a commodity price 2 s) the scan's messages wait. Only the old automatic resend of a purchase (65,
       when the game allows it) is sent whatever the lock says.
    - e. The gate (`Queue.lua`): every scan message goes through it: item and commodity searches, your auctions, the
       browses (the Live looks, the full scan's passes) and their next pages. One message in flight (`MAX_IN_FLIGHT`
       1; only the search a Buy click waits for may go past one in flight). The next one goes when the one before is
       answered or its clock ran out, and the lock is open (`IsThrottledMessageSystemReady`); a lock shut 1.2 s while
       something waits lets one message go anyway, then 2 s, then 4 s, until it is seen open (`LOCK_FORCE`, FFA's rule).
       Order: what the player clicked (urgent, a Post price; the search of a Buy click), the scan's searches, then
       looks and browses. Each message completes on its answer event (a browse: RESULTS_UPDATED; its next page:
       RESULTS_ADDED or a longer list; a search: its item key or commodity; your auctions: OWNED_AUCTIONS_UPDATED) or
       on its own clock: a search 3 s, tried 3 times; a Live look or page 2.5 s, asked again once; a full-scan browse
       or page 4 s, asked again twice. A search whose results the client holds 1 s after it went out is answered
       (`RESULTS_SEEN`, was 3 s). A late answer is used and not sent again. A refresh answered under 0.1 s is the
       client's cache. A browse given up holds the next browse 1.5 s (`BROWSE_QUIET`), so its late page is not read
       as the next one's; a page is read only once its look or page went out. A drop (THROTTLED_MESSAGE_DROPPED) within
       2 s of ours sends it again first in its line, at most twice, not while a purchase is on its way. The buying
       holds (105 b–m, `Scanner.Buying`) stay: nothing but the search of a Buy click goes while a purchase is out.
    - f. Said once, never as an error: a retry, a drop, an answer without its event and a refresh from the cache are
       DEBUG, never in the chat. A search given up: one INFO line with its kind and gear. A Live look given up: DEBUG
       "no listings, skipped this round"; the round's line counts "N looks not answered", and when more than one was,
       one INFO line names them. The full scan's browse given up: one INFO line per scan ("the auction house did not
       answer the browse of X (asked again): skipped this round"). Counted per kind (`Queue.Count`: sent, answered,
       timed out, asked again, dropped, given up, late, sent with the lock shut): each Live round's line ends with
       "requests: browse 4 sent, 4 answered; search 10 sent, ..." (and as fields), and closing the auction house logs
       the session's counts.
    - g. Deals waiting, no new looks (FFA's find life): a Live round that found new deals (shown now, not when it
       started) holds the next look while the Scan List shows deals, for the find life (`settings.findLife`, 30 s;
       `Live.Waiting`); no look and no search goes out then, so their searches stay current and a click buys at once.
       The status says "Live: 12 deals waiting, next look in 24 s" (live, twice a second). When the list is empty
       (bought) the plain rest starts from then. A settings change still starts a round at once. Where the mouse is
       plays no part (UI.md Actions 2; the user rejected "the scan stops under the mouse" on 2026-11-27).
    - h. No search on hover (`Scanner.Prefetch` and its call in UI.lua removed). A click on a deal whose search a
       browse made stale searches it first (105d; measured 105n).
    - i. A look with no listings three times in a row (`EMPTY_RUN`) is looked at every 4th of its turns
       (`EMPTY_EVERY`), never dropped. A round ends when its looks and searches are answered or given up: a look with
       no page ends in under 7 s (2 x 2.5 s and the 1.5 s quiet); the 40 s guard stays as a net.
    - j. Specs: `spec/live_spec.lua` (a simulated lock that shuts 0.7 s at each message, every 4th dropped: nothing
       sent into a shut lock, no WARN and no chat line, the round ends with its deals; one search at a time; an
       answer without its event taken after 1 s; no look while deals wait and the status says it; a click while they
       wait buys at once and the next look comes after the plain rest; a look not answered ends within two timeouts
       and the next target's look follows within 7 s; a lock that stays shut: a look goes anyway after 1.2 s and the
       round never reaches 40 s; the empty target); `spec/buyscan_spec.lua` (the mouse over 20 rows in 2 s sends no
       search and holds no page).
    - k. The player's click window (2026-11-28, BUG-12 and BUG-04: since 0.4.8 the gate sent the next scan message in
       the very THROTTLED_SYSTEM_READY that opened the lock, so no Buy was ever on during a Live round or a full
       scan's gear checks, up to ~40 s). While Buy Top's deal can be bought at once (`Scanner.BuyTopDeal`: the main
       window's pick, within the gold, its search current), the scan's messages wait `CLICK_GAP` 0.5 s after the lock
       opens (`Queue.ClickGap`); only the player's own (urgent, forBuy) go in it. Why 0.5 s: the lock reopens
       0.69-0.74 s after a message, and a click on a button that just lit takes a person about 0.25 s: twice that.
       A look makes every search stale (105a) and no search may go between a look and its pages, so a Live round
       searches Buy Top's gear again (urgent) after each look and in its searches when it is stale (at most
       `TOP_CHECKS` = looks + top refresh per round); until then Buy Top is off with the reason
       (`Live.TopStale`, `Scanner.BuyBusy`), so a lit Buy Top always buys in one click. The window's time does not
       count toward the round's 40 s net nor toward the rest after it (`Live.last.busy`). Measured on the lock model
       (`spec/clickgap_spec.lua`, seed 21, 180 s of Play): with no deal to buy, 74.7 messages per minute of round
       time before and after (no message waits); with deals shown 74.7 before, 47.5 after; Buy Top lit at most 1.6 s
       after a look started and 0.1 s into the searches; every lit click sent PlaceBid. FFA's rule "no look while a
       find waits" stays the one of g (between rounds).
    - l. Show top in Play (2026-11-29, BUG-02: each Live round added its gear, 49 gear at Show top 20): after each
       Live round and each settings change, `Scanner.CapTop` keeps the deals of the best `maxChecks` gear by the active
       sort, as a fresh scan holds; the others are hidden as in a (`d.overTop`), and a higher Show top shows them again
       (a stale one is searched first, c). Rows in hand stay.
    - m. Scan once during a scan (2026-11-29, BUG-11: Both and Gear were on and their click did nothing, without a
       word): Gear while the gear scan runs says that scan goes on; Gear during a Live round, and Both during any
       scan, wait and start by themselves when it is done (`ns.Defer`: a chat line and an INFO line say so).
    - n. Reads of your auctions (2026-11-29, the user's session 04:37-04:45 posting 8 materials: "owned 51 sent, 45
       answered, 6 dropped, 26 sent with the lock shut", while "search 69 sent, 68 answered"; the Live session at
       04:08-04:18 had "owned 1/1"). The cause: each sale comes as an AUCTION_CANCELED of an auction that is gone, and
       each asked for a read at once (37 sales in those 8 minutes), on top of one per post. Now: one read of your
       auctions at a time (`Queue.Add`: a second request joins the read on its way, or the one in line); one after a
       post's AUCTION_CREATED and a cancel (`fresh`: it goes after the one on its way); a sale's read waits
       `Listings.SOON` 10 s after the last sale event and is not sent when any read came meanwhile
       (`Listings.Soon`); no timer while nothing changes. `spec/ownedreads_spec.lua` (the 0.7 s lock model, 8 posts
       with 4 sales each: 16 reads before, at most 9 now, at most 2 in flight or in line, none sent with the lock
       shut but the gate's own forced ones, none in the 2 minutes after).

138. **Every tab pops out, one mechanism** (the user's brief of 2026-11-28, open request 8; branch popout).
    Was: two pop-outs of their own, the Odds' (a second Odds view, its button at the right end of its filter row,
    resizable sideways, SDD 114) and the main window's Materials (the Materials window, its button on the tab's filter
    row).
    - a. The mechanism (`Widgets.lua`): `Widgets.Instances(save, load)` keeps a window module's widgets per instance
       (the module's file locals saved into and loaded from a table; `With`, `On` and `Each` run code with one
       instance's widgets and load the window's own again after, so events, hovers and timers outside always see the
       window itself); `Widgets.PopOuts(o)` pops a tab out, puts it back, dims the tab, makes the title-bar icon and
       opens the remembered ones again (`Restore`, from `UI.RestoreWindows`). A pop-out is a second instance of its
       window, locked to the tab, without its row of tabs (its view 30 px higher); the Materials tab's is the
       Materials window (its W.List view, its name and place from before, `ns.Materials.Build`).
    - b. Windows: main (Gear, Materials, Arcane Salvager), Ledger (Sales, Purchases; Accuracy until 143), Reports (Gold,
       Gear, Materials, Competition, Odds, Accuracy; Camp until 143), Charts (Profit, Materials, Bands, Time of day). Names: "Salvager<Window>
       <Tab>PopOut" (`SalvagerLedgerSalesPopOut`, `SalvagerChartsHourPopOut`; the Gear's `SalvagerGearPopOut`, the
       Arcane Salvager's `SalvagerSalvagerPopOut`); the Odds' keeps `SalvagerOddsFrame` and its saved key `odds`, the
       Materials' `SalvagerMaterialsFrame` and `materials`; the others' saved keys "<window>.<tab>" (`main.deals`,
       `reports.camp`, `market.hour`). Title "Salvager <Window> – <Tab>", "Salvager – Gear" for the main window's.
    - c. The icon's place: the title bar, left of the close button (the main window: left of Options), for every
       window and tab. The brief asked for the filter row's right end, or the subtab row without one; UI.md Controls 3
       keeps a row of tabs or subtabs for tabs only, four views have no filter row (Ledger Sales, Purchases' Mail and
       Pending, Reports Camp, main Gear), and an icon that sat on the filter row of one subtab and elsewhere on the
       next would jump while the player clicks through. In the parent it pops out the tab on show ("Pop out <Tab>"),
       off with the reason while only one tab is left in the window; in a pop-out it puts its tab back ("Put back
       <Tab>"). Its X does the same; a click on the dimmed tab in the parent too ("(popped out)" on its hover).
    - d. State: what a tab shows is the window's one state object, read by both instances (Reports: `Reports.*` and
       its saved table; Ledger: its saved table's subtabs and filters; Charts: `Market.*`; main: the settings, the
       sorts). The scroll of each tab and subtab is kept in the window's saved data (`scroll`, per view key), so a tab
       away and back (BUG-07) and a tab moved between the window and its pop-out keep it.
    - e. Width: a pop-out has its parent's width rules (Ledger and Reports fixed, fitted to the view; Charts grows;
       main fixed). So the Odds' pop-out is no longer resizable sideways (SDD 114's one-card-per-row width is gone):
       the brief's "fixed width where its parent window has a fixed width".
    - f. Popped = its window shows. Escape hides it without changing what is remembered (the tab is back in the
       window meanwhile) and `UI.RestoreWindows` brings it back with the others; the X and Put back forget it.
    - g. The main window's pop-outs (Gear, Arcane Salvager) have the window's footer (status, gold, bags, Play, Buy
       Top); the pop-out's Buy Top has no global name: the "Salvager Buy" macro clicks the window's.
    - h. `/salv popout <main|ledger|reports|charts> <tab>` toggles one (the sim's views use it).
    - k. 2026-11-29 (0.4.14, the user: "The only tab that cant be popped out is gear, thats the main window and
       tab"): the main window's Gear never pops out (`Widgets.PopOuts` `fixed`, `UI.GEAR_STAYS`). Its pop-out icon
       stays in its place, off with the reason "Gear is the main window's own tab: it stays here." (UI.md Actions 3: a
       control that cannot act is off with its reason; Layout 13: the icon does not jump). `/salv popout main deals`
       prints that reason. A Gear pop-out saved open by 0.4.12 or 0.4.13 is put back at load (`PopOuts.Settle`, one
       INFO `ui` line). The `SalvagerGearPopOut` window is gone; the Arcane Salvager pop-out keeps its copy of the
       footer and its Buy Top without a global name (g). The last-tab rule stays for the other windows (in the main
       window Gear is always the one left). `spec/popout_spec.lua`, `spec/popouts.lua`, the sim's view list.
    - i. Specs: `spec/popout_spec.lua` (every tab pops out and back with its title, the dimmed tab and its click, the
       X, the state one object, several at once, the last tab, Restore; the Gear pop-out's settings, list, footer and
       Buy Top); the gates (`spec/tight_spec.lua`, `spec/fit_spec.lua`) open every pop-out with its subtabs
       (`spec/popouts.lua`); the sim's view list has them.
    - j. With it (the scenario stream's faults, `spec/faults_spec.lua`): BUG-05 every row of a table is measured
       (`Widgets.MEASURE_ROWS`, 20000; was the first 400), BUG-07 the scroll above, BUG-10 a "?" box is never wider
       than its window and opens to the side with room; a filter's label ends with a colon (UI.md Controls 5,
       "Period:"); the Log's smallest width is its filter row's, measured.

139. **Price marks and market depth in the Materials table; the picture review's cell faults** (stream M, open request
    14, 2026-11-28; the review of the sim pictures, `.agents/handoff/review-pictures.md` items 7, 8, 10, 15, 17, 18,
    20, 21, 40).
    - a. (Since 166 the marks are "*" and "~" the other essence form only; no TSM mark, age or guard.) Price marks (the hooks of 134h): the Materials tab and window and the Arcane Salvager tab show the one mark of
       `ns.PriceMark(ns.PriceInfo(id))` before the price (`Materials.PriceCell`): "*" the last price seen, "~" the
       other essence form or the TSM guard, grey "TSM" a TSM gap fill (the price white after it); the age cell
       `Materials.AgeCell`: grey `ns.PriceAgeText` ("TSM, 3 h old", "TSM") for a TSM fill, else the scan's age, white,
       orange past `ns.PriceOldAfter`, grey "-" when not known; the row's hover adds `ns.PriceNote`. The price sorts
       by its copper, the TSM age by TSM's. Until 0.4.6 the cell guessed "*" or "~" from the saved entry and knew
       nothing of TSM. The Arcane Salvager tab's statement says the mark in a line's label ("1 Lesser Nether Essence,
       at the price now (from the other essence form)", `SalvagerTab.MarkWords`); its amounts carry no mark.
       `spec/pricemark_spec.lua` (TSM's AppHelper values of 2026-11-28 as stand-ins: each mark, none without TSM or
       with it turned off, each cell's colour after another table's red text).
    - b. Market depth (`Depth.lua`, pure): from the last scan of each material (132a), the other sellers' units at
       most 5 % and 10 % over the cheapest of their price lines (whole copper: a line counts when price × 100 ≤
       cheapest × (100 + step)); your own units never count. Grey with "*" when the scan is older than a day
       (`Depth.OLD`) or has fewer than 3 price lines of others (`Depth.FEW_LINES`); "N+" when the scan kept only its
       cheapest lines (`partial`) and the dearest kept line is still within the step; "0*" when nobody else listed
       it; "-" with no scan. Shown (1) as the Materials tab's and window's last two columns before AH, "Units within
       5%" and "Units within 10%" (Words 3: the brief's "Units to -5 %" named a price move, the column holds a count
       of units within a band over the cheapest), sortable by the count (no scan last), help on the titles, the row's
       hover "Units within 5% / 10%: 920 / 1288 units listed by others at most 5% / 10% over the cheapest (4s 37c),
       at the last scan, 3 min ago (9 price lines)."; appended after Lowest at so the saved sorts and the other
       columns' indices stay; (2) as a line under the Breakdown window's last-scan table ("Units within 5% 920
       Within 10% 1288   of the cheapest 4s 37c", "* over a day old" or "* 2 price lines"; the heading above says
       the scan's age), 20 px between the table and the next title, under the split bar's handle; the window's
       smallest height 430 (was 410: each of the three tables keeps TABLE_MIN). The Materials window refreshes on
       `SALVAGER_LASTSCAN`. `Widgets.List` makes 16 cells a row (was 14), the main window 15 (was 13).
       `spec/depth_spec.lua` (price lines shaped as the scans of 2026-11-28: Soul Dust from 4.37s, Small Radiant
       Shard 6 + 6 + 8, Large Glimmering Shard 308 in one line), `spec/depthui_spec.lua`; the sim state `depth`
       (every material scanned: deep, thin, a day old, cut) in the main window, the Materials and Breakdown windows.
       2026-11-29 (0.4.14, the user: "We dont need the units within 5% and units within 10% columns either, remove
       them"): (1) is gone: the Materials tab and window end with Lowest at, the row's hover has no depth line; a
       saved sort on a removed column falls back to the default order, a saved column choice of one is ignored
       (the chooser lists the columns there are). `Widgets.List` makes 14 cells a row again, the main window 13.
       (2), the Breakdown's line, and `Depth.lua` stay (the user named the columns). `spec/depthui_spec.lua`.
    - c. The review's cell faults: every cell of the Materials rows and the Arcane Salvager rows has its own colour
       code (`Materials.OwnColours`: "-" grey, a text without one white): the client's reused font string drew a 10
       minute age and an unknown "-" in the orange of the stale age it drew before (review 18). Profit is "+" green,
       "-" red, 0 white (Tables 7; review 10). Sold is white like Listed (gold is the titles' colour; review 20). A
       price under the break-even is white: a price is no signed number and the Profit says the loss in red with its
       "-" (review 21). "Scan owned" and "Scan materials" are off with the reason (`Materials.ScanReason`: the auction
       house closed, a material scan running, no material in the bags for Scan owned), as the Arcane Salvager tab's
       Scan (Actions 3; until 0.4.6 a click printed "open the auction house first"; review 15). The Breakdown's
       tables hold one value per cell (Tables 1, Words 3; review 17): "Disenchants" (all of the source's) and
       "Results" (those that gave this material) where one cell said "2 of 2", and "Gear profit" / "Band profit"
       where "Source profit" said "-1 33 (2)"; the count of disenchants with a recorded purchase moved to the row's
       hover; signed amounts there carry "+" too. `spec/materialcells_spec.lua` (each fails on the code before).
    - d. Not faults: review 7 (the Breakdown at its smallest width cuts its first cells: only a first cell may be cut,
       Tables 2; the gate counts column gaps at the default size only; the sim draws a cut without the "..." the
       client adds); review 8 (Break-even > Profit 20 px, now 23 with the "+", at the main window's Materials tab at its
       smallest height: the widest Profit, "+54 26", is in a row not on show there; rows not on show count as
       measured, Tables 2, and the sim's gate reads only the main window's rows on show; at the default size, all
       rows on show, no gap is off).
    - e. BUG-08 (the scenario stream): the AH button of the Materials tab and window was off with "..." while its
       price search ran, with no reason; `Materials.AhState` gives both its state and reason ("Its price is being
       searched: ..."), and UI.lua's Materials tab uses it too. `spec/offreason_spec.lua`: every button on show in
       the Materials tab and window, the Arcane Salvager tab and the Breakdown window that is off has a reason, with
       the auction house open and closed, no price, a material scan running, a price search and the Breakdown's scan
       on their way.

140. **TSM's gear prices as a hint for the Live scan's order of work** (removed by 166: `TsmGear.lua` is gone, the Live scan's order is its own) (the coordinator's brief of 2026-11-28, open
    request 13, branch tsmgear; after 134). `TsmGear.lua` (pure: TSM's API passed in, read through `Tsm.lua`; the state
    is the caller's, `TsmGear.New()`). A TSM price is a hint for the order, never a reason to skip gear or a target:
    every gear under its limit is still searched and every target still looked at. Without TSM, with `tsmPrices` off,
    or with TSM's data of the kind in use older than 48 h (`MAX_AGE`, age as in 134g) the order is the Live scan's own.
    Whether it finds more deals in the client is not measured.
    - a. Far over: TSM's market value of the gear's item ("i:<itemID>"), of the kind in use (134d: `ns.TsmKind()`, the
       region's when the kind has none), over `FAR` (3) × the candidate's buy limit (`TsmGear.Far`).
    - b. Searches (`TsmGear.Searches(state, list, max, valueOf, keep)`): the first `keep` stay in place (the keys a
       settings change made worth a search, 137); then the gear the item checks cut in an earlier round
       (`state.deferred`); then the gear not far over; then the far-over gear; each group in the order given (by margin
       or return); cut to `max`. A far-over (or deferred) gear the cut leaves out is deferred: first in the next round
       it is in. Returns the list, the number put last and the number deferred. No `valueOf`: only the cut.
    - c. Looks (`TsmGear.Looked(state, target, round, candidates, valueOf)` after each look; `TsmGear.Slice(state,
       targets, n, round)` before a round): a target whose last look showed gear under its limit that is all far over
       it at TSM is "cold". `Slice` returns nil when no target is cold (the caller's round-robin, unchanged); else the
       `n` targets looked at longest ago, a cold one counting `COLD_DELAY` (2) rounds younger, ties in the order
       given: a cold target waits at most `COLD_DELAY` rounds longer than its round-robin turn (8 targets, 4 a round:
       every target within 4 rounds, `spec/tsmgear_spec.lua`). A target is known by its `name`.
    - d. Glue: `ns.TsmGearValueOf()` (Core) gives `valueOf`, or nil without TSM or with it off. `Tsm.Values` keeps at
       most 5000 items (`CACHE_MAX`, gear too), then starts again.
    - e. The hook for the Live scan (Live.lua is the requests stream's; it plugs in with these calls): (1) at the
       session start and in `Live.Forget`: `Live.tsm = ns.TsmGear.New()` / `ns.TsmGear.Forget(Live.tsm)`; (2) in
       `Live.Round`, where the slice is taken: `local valueOf = ns.TsmGearValueOf()` (kept in `round.valueOf`), then
       `local slice = ns.TsmGear.Slice(Live.tsm, targets, LOOKS_PER_ROUND, Live.rounds + 1)`, and only when it is
       nil the cursor's round-robin as now; (3) in `endLook` (every look's end, also given up or failed):
       `ns.TsmGear.Looked(Live.tsm, round.look.target, round.n, <the candidates this look added to
       round.ctx.candidates: note #round.ctx.candidates when the look starts>, round.valueOf)`; (4) in
       `startSearches`, in place of the cut `for i = #list, maxChecks + 1, -1 do list[i] = nil end`: `local far,
       deferred; list, far, deferred = ns.TsmGear.Searches(Live.tsm, list, ns.db.settings.maxChecks, round.valueOf,
       #firsts)`, and the round's log line gets "; F put last on TSM's price, D to come first next round" when F or D
       is above 0 (`kv.tsmLast`, `kv.tsmDeferred`).

141. **Polish from the picture review** (0.4.8, stream P, 2026-11-28; the review of the simulator pictures,
    `.agents/handoff/review-pictures.md`, and two bugs of the scenario stream).
    - a. Money: a coin after a larger one has two digits in every text (`Util.FormatMoney`: "8g 08s", "130g 00s 64c",
       "8s 07c"; a zero coin at the end is still left out), so the Ledger's footer, the Charts' scale and every cell
       of `ns.Money` read right (UI.md Tables 9). The column form (`ns.MoneyColumn`) is unchanged.
    - b. Signs and colours (UI.md Tables 7): the Ledger's profits (`signed`) and Actual profit have their "+"; the
       Charts' day profit and its total too; a 0 % change is plain white, not grey (Charts, Reports); Gear Details: Avg
       return and its per day green or red with the sign (grey with "*" only on few sales), Loss chance plain (no
       green: a risk is no gain), the Buyout red with "-", "Under the limit by" green "+" or red "-"; the Camp's 0
       Salvagers in the warning's orange, as its "What limits the camp" line. A plain value has a colour code of its
       own where a reused cell could draw it in the colour before (SDD 132h): the Ledger's countdowns (white, no longer
       the titles' gold), its 0 gaps, Accuracy's value each columns, Gear's plain cells, the Odds' fact values.
    - c. Odds (UI.md Data 2, Tables 2): Your rates and Salvager rates are grey with "*" when the weight of the
       disenchants they rest on is under `Model.FEW_RESULTS` (`ns.Outcomes(..., false/true).n`, as the Salvager filter
       counts them), the column help and the row's hover say so; a shard's Salvager cells "-" (blank before). The
       facts on the gold band: labels light grey (`|cffc0c0c0`), values white (contrast 4.5:1 there, Controls 12); no
       red or green on Weighted ("(few)" says it); "Disenchants a, with b" (b, with the Salvager, light blue) names
       which count is which. The cards are 26 px wider for it.
    - d. Ledger: SV - DV (and SV/DV %) from the values as shown, rounded to the copper, so the cells subtract as read;
       the Accuracy view has no actions line: its totals are the bottom line; titles "Time left" (was "Time"),
       "Results" (was "Materials got", the Disenchant panel's too), their saved keys kept.
    - e. Gear Details: "Other auctions" has State first ("For sale", "Being bought"; it was an empty last column and a
       money column alone at the left); "Value now" (was "Value"); too low for every table, the history gives way
       first, then the outcomes, then the deal: the deal's total stays in view.
    - f. Charts: "Price change" and "Value change" (was "Change", keys kept); on opening and on a tab change the picked
       row is scrolled into view (the Time of day chart showed a material whose row was out of view); not on a
       refresh (Actions 4).
    - g. Disenchant panel: no "0 left" next to "Nothing left to disenchant"; closed with the main window it is not
       dismissed (the next batch may open it, Layout 11). Log texts of the panel and the Odds pop-out as sentences.
    - h. BUG-06: the Reports' main table fits the window again after a sort click (`onColumnsChanged`). BUG-09: an
       empty chart hides the time marks and labels of the chart before. The chart draws again when its plot's size
       changes (the client may resolve it a pass later).
    - i. Specs: `spec/polish_spec.lua` (each case failed on 0.4.7), and the changed expectations in
       `addon_spec`, `reports_spec`, `camp_spec`, `disenchant_spec`, `util_spec`, `cache_spec`.

142. **The last small open items** (0.4.13, branch final, 2026-11-29).
    - a. BUG-08, its last part: a table row's action button (`Widgets.List` with `actionWidth`) carries the row's
       `action.reason` while it is off and shows it on hover (`Widgets.ReasonTip`), with the row's `action.tip`; the
       Materials window's AH "..." while its price loads says why (UI.md Actions 3). The random player's check is a
       pass (`spec/monkey_spec.lua`), `spec/offreason_spec.lua` reads the button's own reason.
    - b. `Widgets.Dropdown`: the list opens inside its window (the frame under UIParent): from the field's left end
       where it fits, else leftwards from its right end, at the window's left edge when it is wider than that room.
       The Ledger's Show list had its own fix (0.4.11): out. `spec/dropdownplace_spec.lua`. 0.4.21 (the merge of
       0.4.19-0.4.21, the random player's seed 101): a window that fits its tables (`Widgets.FitTables`) places the
       open lists of its dropdowns again (`Widgets.PlaceOpenLists`): a list opened while the window was wide stood out
       past its edge after the window got narrower. `spec/groupall_spec.lua`.
    - c. Every plain table cell (a list's, a live cell's, a card's) gets its own white colour code in Tables.lua
       (`Widgets.OwnColour`): a reused font string never draws it in the colour of the text before (SDD 132h, 139c).
       Kept where they add something: a grey "-" (`Materials.OwnColours`), a value after a coloured label (the Odds'
       facts), the last-scan tables' gold "You". Out: the Ledger's white countdowns and Accuracy values, Gear Details'
       Loss chance and auction state. `spec/owncolour_spec.lua`.
    - d. Options, Scanning: "Play, Live: deals wait before the next look (seconds)" (`findLife`, 10 to 120 s by 5,
       default 30 in DEFAULTS; Live.lua read 30 when it was nil). `spec/options_spec.lua`.
    - e. The Log's load line as a sentence: "Salvager <version> loaded; buys count the Arcane Salvager: yes." (UI.md
       Tables 18). `ns.LoseText` stays (the Scan List and Gear Details use it). `spec/loadline_spec.lua`.
    - f. Depth, Camp, Fault and TsmGear use no game API (TsmGear gets TSM's API passed in): pure modules.
       Tables 18). `ns.LoseText` stays (the Gear list and Gear Details use it). `spec/loadline_spec.lua`.
    - f. Depth uses no game API (Camp and Fault went with 143, TsmGear with 166): a pure module.
    - g. 2026-11-29 (0.4.14; the real client's self-check in the user's saved data of 04:45, which the stand-in and
       the sim missed): "materials/materials cut text: Material", "... cut text: Price: the average of the cheapest
       20 un", "main/deals column gaps over 16 px: Gear>Type 26", "main/salvager cut text: One Arcane Salvager, at the
       prices now, ". Causes: (1) the client resolves anchors on the next frame, so a list's GetWidth() lags its window
       for a frame after the window is sized (0 at a pop-out's first show, the old width after a tab change); the
       layout and the self-check read that width (the first column 40 px: the title cut; or the old room: a 26 px gap;
       the statement's title cut). `Widgets.SettledWidth` follows the list's left and right anchors up to its window,
       whose own width is current at once; `Widgets.List` and the main window's table lay out from it. (2) The "?"
       box's text had no height of its own: the client keeps such a box one line high and calls the rest cut; it gets
       the height of its lines (`Widgets.HelpButton`). `spec/settledwidth_spec.lua` (a stand-in that lags as the client
       does: each case fails on the old code).
    - h. 2026-11-29 (0.4.16, the user: "when I first open materials or arcane salvager tab only one row shows"): the
       main window read the rows that fit from its list's GetHeight(), which the client gives as 0 before it first
       places the list (and the old anchors' height for a frame after a tab change); nothing drew it again until a
       scroll. `Widgets.SettledHeight` follows the top and bottom anchors up to the window, as `Widgets.SettledWidth`
       does; the main window's `fitRows` and `Widgets.List` read it. `spec/onerow_spec.lua`.
    - i. 2026-11-29 (0.4.16, the user: "remove the red explanation text from the buy button when an auction is being
       processed"): while a purchase or a request is on its way (it ends by itself), a Buy is off and its tooltip has
       no red line: Buy Top keeps the gear the next click buys, a Gear row's Buy and Gear Details' Buy show no tooltip,
       the Auction window's Buy cheapest N its help only. The reason stays with the button (`b.reason`, the gates'
       "off with a reason"; `b.quiet` marks it); a reason that does not end by itself (no gold, the auction house
       closed) stays red. Buy Top and a row's Buy say "..." until the last purchase is answered (a scan's request keeps
       the name, a fraction of a second); a click meanwhile sends nothing and logs INFO "Buy Top clicked while the
       auction house was still answering (the last purchase): nothing sent ..." (was WARN; the real client logged it
       five times at 06:34, each next click bought). `spec/busytip_spec.lua`.
    - j. 2026-11-29 (0.4.16, the user): the Disenchant panel's piece rows show the item (icon, link) again, their bag
       place on the row's hover ("In your bags: Backpack, slot 2", `row.hover`); a name of one piece is a plain row
       among the headings, no heading to open; the Disenchant button has no tooltip while it casts and only its
       reason while off. `spec/disenchantpieces_spec.lua`.
    - k. 2026-11-29 (0.4.16, the client's self-check at 06:29: "auction/sell cut text: Better: combine 3 into 1
       Greater Nether "): the Sell tab's form lines and its convert hint get the height of their wrapped lines (as
       the Buy tab's form); the client kept the hint one line high and cut it. `spec/converthint_spec.lua`.
143. **Mini panel order, Options tabs Macros and Integrations, TSM data, renames, the game clock, one date format**
    (the user's requests of 2026-11-29, stream E, branch r1129-options).
    - a. Mini panel (`MiniPanel.lua`): left Scan, Materials, Salvager, Ledger; right Charts, Reports, Log, Options;
       Disenchant across both. "Scan" is the old "Salvager" button (the main window, `ns.UI.Show`); the main window's
       title is "Salvager Scan". "Salvager" toggles the main window's Arcane Salvager tab in its own window (its
       pop-out, `ns.UI.pops` "salvager", `SalvagerSalvagerPopOut`), as Materials does with its tab. Limits has no
       button (the user's list has none): `/salv limits`, and the window is restored as before. The auction house
       button keeps "Salvager" (it names the addon on another window). The pop-outs keep "Salvager – <Tab>".
    - b. Options tabs (`Options.TABS`): Scanning, Buying, Disenchant, Windows, Macros (Create the macros again),
       Integrations, Data: seven, an exception to UI.md Controls 9 by the user's request. `page:Heading(text, true)`
       gives a heading a status text at its right, measured with it.
    - c. (Removed by 166: no Integrations tab, six tabs.) Integrations: heading "TradeSkillMaster" with "Loaded" (green) or "Not loaded" (red), from `TSM_API`
       (`Options.TsmLoaded`), read each time the Options draw. One row, "Material prices from TSM" (one-choice
       dropdown, `settings.tsmData`, `Options.TSM_DATA`): "none" No data (TSM not asked, gear hints of 140 off too);
       "missing" Only missing data (default; what `tsmPrices` on did: a price missing or older than a day takes TSM's
       lowest value, "TSM"; a price over 1.5 × TSM's market value counts as wrong and takes it, "~"); "all" All data
       (override Salvager data): every material price TSM has is TSM's lowest value (src "tsm", mark "TSM", its note
       says the options take all data), ours only where TSM has none. Off with "TradeSkillMaster is not loaded."
       without TSM. Migration once at load (`ns.MigrateSettings`, before the defaults): `tsmPrices` false → "none",
       else "missing"; `tsmPrices` and `tsmRealm` removed; logged INFO `options`.
    - d. (Removed by 166.) No "TSM prices from": `ns.TsmKind()` is "realm" while TSM is on; `Tsm.Reference` and `Tsm.Fill` fall back to
       the region's values. `Tsm.Choose`, `Tsm.Gap` and the DBAlt sources are gone (fewer TSM calls).
    - e. Renames in the UI, help and docs (no saved key changes): "Starting chance" → "Starting odds"
       (`salvagerChance`); "Gear list" → "Scan List" (texts the player reads; code comments in other files left).
    - f. Times shown in (`Options.TIME_ZONES`): "clock" Follow clock settings (default), "local", "server". "clock"
       reads the game clock's CVars each time a time is drawn, as the game's own clock does (wow-ui-source `forever`,
       `Blizzard_FrameXMLUtil/GameTimeUtil.lua`, `Blizzard_TimeManager`): `GetCVarBool("timeMgrUseLocalTime")`
       (local, else the realm's time, 110c) and `GetCVarBool("timeMgrUseMilitaryTime")` (24 hours, else 12: "2:05
       PM"). 12 hours only under "clock". No `GetCVarBool`: local, 24 hours. Migration once (`settings.timeClock`):
       "local", the old default, → "clock"; "server" stays. `ns.TimesNote` adds "as the game clock shows".
    - g. One date format (the user: "Dates everywhere are YYYY-MM-DD"): `Util.FormatDate(t)` → "2026-11-29" on the
       Times option's clock (`Util.ClockOffset`, `Util.Clock12`, set by Core; pure modules in the tests: local, 24 h);
       `Util.FormatTime(t, seconds)` (= `ns.Clock`) and `Util.FormatDateTime(t, seconds)`. Every shown date uses them:
       the Ledger's times and day headings (no weekday now), the Log's lines, day headings and hover, the Reports'
       times and session names, the charts' ends and hover, backups, chat lines. `ns.Date` stays for counting (hour
       of day, day keys). `spec/times_spec.lua` fails on any other `Date("<format>")` in the addon. The stand-in
       (`spec/wow.lua`) sets the clock CVars to local, 24 hours. Not changed: the "Highest at" hour windows
       ("18:00-21:00", History.lua) stay 24 hours.

144. **"Arcane Salvager Buff Protection" in the Disenchant panel** (stream F; named "Arcane Salvager Check"
    until 0.4.50: the user, 2026-12-01, "Rename the Arcane Salvager Check to \"Arcane Salvager Buff Protection\""; the user, 2026-11-29: "add a checkbox to check
    for salvager bonus ... When checked it checks for the boost before disenchanting; if the boost is not there it
    doesn't allow to disenchant, and only in this case the disenchant button shows a tooltip").
    - a. A check box at the left end of the panel's footer, before "Next: ...": `settings.disenchantSalvagerCheck`,
       off by default (the panel works as before until the player turns it on), saved with the other panel
       settings (account-wide `SalvagerDB.settings`). A toggle logs one INFO line.
    - b. The boost is the Salvager's buff Boosted Disenchanting, spell 1283701 (`Data.SALVAGER_AURA`, 74b), read with
       `C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")` through `Disenchant.SalvagerActive` (by ID, by its
       name, or a name with "Salvager"). Proven on the real client: the user's saved data has `auraSeen[1283701] =
       "Boosted Disenchanting"` and 30 aura snapshots with it.
    - c. On and no boost: `Panel.Reason` gives the reason last (after combat, a cast, the loot window, nothing
       left), so the button is off and not aimed (the secure attributes cleared, out of combat only as before); the
       footer says "No Salvager boost". `UNIT_AURA` for the player updates the button when the boost comes or goes
       (only on a change: the event fires often); the PreClick reads the boost again and lets go of the aim, so a
       click right after the boost ended does not cast. After a fight, `PLAYER_REGEN_ENABLED` sets it as usual.
    - d. The button's only tooltip is that reason: "The Arcane Salvager's boost (Boosted Disenchanting) is not
       active. Untick "Arcane Salvager Buff Protection" to disenchant without it." Every other reason stays with the button
       (`b.reason`) with `b.quiet` and shows in the footer only (142j's "off, its reason" went: the user's "only in
       this case"). `spec/salvagercheck_spec.lua`.
    - e. With no piece left the count is hidden and "Next" ends at Disenchant: the footer's need no longer counts
       the empty count's gap (the footer is now the panel's widest row when empty).

145. **Buying during the background scan, the Gear tab's footer, the Materials tab as its window** (stream D, the
    user 2026-11-29: "Buy top after a press flickers active/inactive a few times before it stays active"; "the user
    can always click Buy; Buy is never visually disabled by background scanning"; TSM: selecting an item searches it
    and stops the auto scan). Replaces 105m's "every Buy is off while the auction house answers a request" and 137k's
    "Buy Top is off while a look made its search stale"; 137k's click window, 137g's find life and every hold of
    105 b-l stay.
    - a. A Buy (Buy Top, a Gear row's, Gear Details') never follows the lock or the scan. It is off only for the
       player's own last click while it settles (`Scanner.Settling`, `Scanner.BuyBusy`): from the click until its
       purchase is answered or given up (3 s), the search it waits for is answered, and the lock is open again; then
       on, once. The scan's messages wait meanwhile (`HoldReason` "click"; Live 3 s after the click), so the lock stays
       open after it lights. The flicker came from 105m: after the answer the lock was still shut (off, "Buy Top"),
       then open (on), then each scan message shut it again for 0.7 s (off), the click window (on) and a stale look
       (off). Measured on the lock model (`spec/scanbuy_spec.lua`, seed 21): 60 s of Play, 47 scan messages, Buy Top
       off 0 of 566 ticks without a click; 6 clicks, each "off:..." then on again once, at most 0.9 s after it.
    - b. A click while the lock is shut by the scan's one message in flight sends nothing (a purchase sent into a shut
       lock is lost with no answer, 65; one sent later needs a click, 74c). The click settles as in a: the scan holds
       at once, Buy says "..." until the lock opens (under 0.7 s), a chat line says to click again, and the next click
       buys. A click on Buy Top whose search a Live look made stale searches it first (105d) and settles the same way;
       a busy click on a stale one starts that search too, so the click after it buys. Measured on the lock model
       (`spec/scenario_spec.lua`, a Live round's looks and a full scan's checks): 2 lit clicks of 4 sent nothing (a
       busy or stale moment), each try bought within 3 clicks; before, Buy Top was off in those moments instead.
    - c. Selecting a gear (a click on its Gear row, or on the gear above Buy Top) while Play runs stops the auto scan
       (`Scanner.Select`: the toggle shows Play; the list and `Live.seen` stay), and its gear is searched again first
       in line, as TSM searches a selected row. Play continues from there without emptying the list
       (`Scanner.resumable`). Opening Gear Details is that select.
    - d. While Play runs, the status says how many auctions are ready to buy ("Live: 18 targets, looking 2/4  ·  6
       ready to buy"), as ForeverForge Auction counts its finds; "Live: 12 deals waiting" says it already.
    - e. The status (and its spinner after it) is at the left end of the footer's row of buttons (was above Buy Top at
       the right). Play shows only on the Gear tab; the bag space moves next to Buy Top where Play is not shown.
    - f. Buy Top has no tooltip while it can buy; off for a reason that does not end by itself (no deal, no gold, the
       auction house closed) it shows that reason (UI.md Actions 3). The gear above it shows our tooltip (why it is
       the one, the skipped best one, its deal lines, "Click: Gear Details"), never the game's item tooltip.
    - g. The Materials tab looks as the Materials window (its pop-out): the help "?" at the filter row's right end (not
       in the title row), the first title over the icons, the footer as the window's (the status at the left, Scan
       owned and Scan materials at the right; no gold, bags, Play or Buy Top). `Materials.ScanAllButton`,
       `Materials.StatusText` serve both.
    - h. How ForeverForge Auction 2.8.19 does it (facts of the 2026-11-27 study, `.agents/handoff/brief-requests.md`,
       no code): it sends only when the lock is ready, one purchase at a time; while a find waits, or a purchase or a
       buy search is out, its sniper sends no look, so the auction house is idle when the player clicks; a find lives
       30 s. The game's own Buyout calls PlaceBid without a throttle check and waits for PURCHASE_COMPLETED or
       SHOW_ERROR (Blizzard_AuctionHouseFrame.lua, branch forever).
146. **Sales, History and Competition of 2026-11-29** (stream A, the user's requests of 2026-11-29; branch
    r1129-sales).
    - a. Why Time left showed "?": the Sold table showed the sales whose money was not collected (`unpaid` > 0) with
       a countdown to `s.due`, and with no `due` and no sold auction on screen to read it from, "?". In the user's
       saved data of 2026-11-29 18:44: 12 sales waited, all sold on 2026-11-26 between 03:00 and 03:35. Five were
       booked by a build before 0.3.66 (it kept no due time): "?". Seven had a due time three days past: "0:00".
       None was ever matched to an "Auction successful" mail: their takes were not seen (the mailbox closed before
       the take showed, Mail.lua logs it as WARN; or a take by another computer), so they stayed "on their way"
       until the 30-day expiry (SDD Ledger.Expire), and counted in the money waiting. Fixes: (1) every sale has a
       money due time, `Ledger.MoneyDue` (its due time, else its booking time + MAIL_DELAY); a sold auction the game
       gives no seconds for is due MAIL_DELAY after the read (was at once). (2) Once the mailbox has shown its mail
       (2 s after MAIL_SHOW, every mail of the inbox on show, no take on its way, every seller mail's material
       known), a sale due by GONE_GRACE (10 min) or more whose material has no "Auction successful" mail holding
       money is marked collected: `unpaid` 0, `goneAt` now, no `paidAt` (no take was seen); one INFO line per sale,
       one chat line (`Ledger.MarkGoneFromMail`, `Mail.CheckGone`). A sale keeps the character it was sold by (`c`,
       from 0.4.17); only that character's mailbox closes it; a sale with no character counts as anyone's. (3)
       Time left is never "?": the countdown; "in the mail" once due; "collected"; "collected unseen" (`goneAt`).
       An open auction with no seconds from the game shows its band ("2 h - 12 h", `info.timeLeft`), else "no time
       given". History's Collected: the time, "collected unseen", or "not seen in 30 days" (`unpaidExpired`).
    - b. The Sold table keeps a collected sale 12 hours (`COLLECTED_SHOWN`), Time left "collected"; an expired or
       cancelled auction is in History only.
    - c. Columns: Sold: Material, Sold, Time left, Cost, Price total, Price each, Profit total, Profit each; History
       the same with Collected for Time left. You get / You got are out (the user's list of columns had none; the
       money waiting is the footer's Waiting).
    - d. Group by (a one-choice dropdown in the filter row; the Sold table's "Group sold by" on the first subtab,
       the History's own): Item (the default: a heading per material in the materials' order, sorting with each
       other by their totals, its sales under it as "5 units") or Date (a heading per year, month and day, newest
       first; the Sold column the time of day; the rows "5x Soul Dust"). Every heading has its group's Cost, Price
       total and Profit total (no each: they would be averages) and opens and closes (`ledger.sold`,
       `ledger.history`); the History starts with materials and days closed, the Sold table open. The totals of the
       whole table are its first row, pinned under the titles, a line under it (the totals first, 2026-11-29).
    - e. The History's search (the material's name, any case, live: `Widgets.Search`) and filters Show (All, Sold,
       Expired or cancelled) and Period (All, Last 24 hours, Last 7 days, Last 30 days, by the sale's time), kept
       in `windows.ledger.historyFilter`; the groups and the totals follow them. A sale has no Salvager or gear
       data: no such filter.
    - f. The Sales view's footer line ends with "Waiting <money>": what is sold and not collected, after the cut
       (`Ledger.Waiting`); the totals' list has it in full.
    - g. Competition, the Ledger's subtab and the Reports' tab: the Unknown seller is left out of the lists and of
       the totals (its share of the profit lost too; the Reports' summary still counts every undercut seen), the
       totals are the first row, pinned. The Reports' Competition summary has a bar under it like the other tables
       (`compSumSplit`; right-click: as tall as its rows up to 45% again).
    - h. Dates in the Ledger's Sales and Competition: YYYY-MM-DD HH:MM through `Util.FormatDateTime` (143g).
    - i. The Ledger's least height adds a subtab row: the Sales view's first subtab has subtabs and a filter row.
       `spec/sales_spec.lua`.

148. **Rows that fit a height allow the client's rounding** (0.4.18, the user, 2026-11-29: "The materials popped out
    window is not sized to fit all items without scrolling"). The Materials window sets its height to its rows
    exactly (title + 24 px per row); the client gives that height back a little short at a UI scale like 0.7 (his:
    0.7, 625.9999 for 626), and `Widgets.List` floored its rows from it, so the last row went to the scroll bar.
    The list (and the Market's own list) now counts its rows with `Widgets.FIT_SLACK` (0.5 px) added: a row is
    never 0.5 px short of fitting, so no list shows a row less. `spec/materialsfit_spec.lua`.

149. **Collapse all / Expand all above every table with headings** (0.4.19, the user, 2026-11-29: "Add a
    collapse/expand all button above any inset table that has collapsible/expansible groups").
    - a. One button per table (`Widgets.GroupAllButton`, an action button): "Collapse all" while any heading of the
       table is open, else "Expand all"; its tooltip says what the click does and that a click on one heading still
       opens or closes it alone. It shows only while the table has a heading that opens and closes (a row with
       `open` ~= nil, or a title band that does, `list.titleOpen`). A `Widgets.List` keeps it in step at each Refresh
       (`list:SetGroupAll(button, states, changed)`); the main window's own table, the Odds' cards and the Arcane
       Salvager tab's two insets call `button:Sync` with their rows.
    - b. The state: a click sets `state.__all = { mode = "closed" | "open", done = {} }` in each `ns.GroupState`
       table of that table (`ns.GroupAll`; the Ledger's Purchases has two: its days and statuses, and its items).
       `ns.GroupOpen`, the one reader of a heading's state (`ns.HeadingToggle` and `ns.GroupedRows` through it, the
       Disenchant panel's order too), applies the mode to a heading the first time it is drawn after the click and
       marks it done: headings under a closed one follow it when they show, headings that start closed open too
       (History's days, the competitors), and a later click on one heading flips it as before and is kept. The next
       Collapse all / Expand all starts again. Saved data from before has no `__all` and reads as before. The
       History by item and by date are one table (one state): an Expand all of one opens the other's headings too.
    - c. Where it is: at the right end of the filter row over the table where the view has one (Reports, the
       Ledger's All purchases and History, the Odds' second row); on the table's title line, at its right end, where
       the table has a title of its own (the Ledger's Sold, the Reports' Per competitor and Per material, the
       Breakdown's bands, the Disenchant panel's In your bags, left of its "?"; the title and the button are content:
       the window is as wide as both); a row of its own where the table had none over it (the Limits, the Ledger's
       Pending and Competition, the main window's Gear tab under its settings); the Charts' Bands: in the filter row
       at the list's right end, the list as wide as the filters and the button (`list.controlsWidth`, which the
       self-check lets the first column take).
    - d. The Arcane Salvager tab: one button for Craft Cost and Craft Profit, on a line over Craft Cost: the two
       insets are one statement with one saved state (`salvager.statement`), and a button over each would split the
       tab's height for no gain.
    - e. 0.4.74 (the user, 2026-12-02: "Move the expand/collapse as a small icon (+ or -) ... to the left of the first
       column title. Leftmost aligned. It should align with the top most expand/collapse marker without it being
       another column on its own"): the button is a 14 px + / - icon of plain textures (no game art), no longer an
       action button, and c's places are gone: it sits in the table's title band, in the first column's title cell
       before its title, centred on the x of the topmost heading's arrow (`list.groupAllX`, placed by
       `list:SyncGroupAll` with `b:At`); the first title starts after it (`lead` at least one step). A title band that
       opens and closes (the Arcane Salvager tab's insets: `groupAllSlot` on both, so they line up) and the first Odds
       card keep their arrow one step right of it. The main window's Scan List: at x 4 over its arrows. The rows that held only the button are gone (the Limits window's, the Ledger's Pending), and so is the
       room windows kept for it (Breakdown titles, Charts' `controlsWidth`, the Scan settings' right end).
    - f. `spec/groupall_spec.lua`: for each of the 19 tables (the History in both groupings), the + / - in its
       table's title band at its left end, centred over the topmost arrow (or left of it in the same band), over no
       text or control; a click closes every heading, the next opens every one (and the ones
       under them), one heading still flips alone, the state is the same after a /reload of the saved data; old
       saved data reads unchanged.
150. **The Tracker window and the mini panel's Auctions** (0.4.20, branch tracker; the user, 2026-11-29: "Add another
    button to the mini panel called Tracker ... When collapsed it shows how much gold is coming in the mail and the
    time left to pick it up. When expanded it shows the materials that were sold that are bringing this gold, grouped
    per material"; and "Column 1 Auctions, Column 2 Tracker" above Disenchant).
    - a. Mini panel: a row of two directly above Disenchant, Auctions (left) and Tracker (right); the other rows as
       they were (UI.md Controls 13).
    - b. Auctions = `LedgerWindow.ToggleOpenAndSold`: the Ledger on Sales, subtab Open and sold. While Sales is popped
       out (138) its pop-out takes it (the subtab set to Open and sold, raised). A click while that view shows closes
       its window (the pop-out closed is the tab put back, the mechanism's rule); on another view or subtab it
       switches to Open and sold.
    - c. The Tracker window (`TrackerWindow.lua`, `SalvagerTrackerFrame`, `windows.tracker`): fixed, its width the
       content's (`Widgets.FitTables`), its height its rows'. Two insets. The top one, always: its title band "Gold to
       collect" with the sum in the amount title: `Ledger.Waiting` (the Sales footer's Waiting, after the cut, not
       collected); its rows "In the mail now" (the sales whose money is due: ready to take), "Next arrives in" and
       "Last arrives in" (one sale or one time left: "Arrives in"); with nothing waiting one line, "No gold is on its
       way: no sale waits for its mail." Under it the table Sold materials | Units | Gold | Time left, whose title
       band opens and closes it (`list.titleOpen`, UI.md Tables 15; closed at first, `ns.GroupState("tracker.window")`):
       closed, the window is the summary and that band (the collapsed view); open, the totals row first (pinned), a
       heading per material in the materials' order (its units, gold, the time to its last arrival; opens and closes,
       `ns.GroupState("tracker")`), its sales under it (when sold, units, gold, time left or "in the mail"), the first
       to arrive first. Not sortable: the order is the arrival order, and a click on the band opens and closes.
    - d. One sum: `Ledger.WaitingShare(s)` is a sale's part of `Ledger.Waiting` (its unpaid units' share of the
       net); the Tracker sums it per material. Times from `Ledger.MoneyDue` (146a), counted down with the Ledger's
       countdown (`LedgerWindow.Countdown`, sample "00:00:00"), once a second while it shows, their cells only
       (`RefreshLive`); one at 0 draws the window again. It draws again on `SALVAGER_LEDGER` (a sale seen, paid or
       gone from the mailbox) and `SALVAGER_LISTINGS`.
    - e. It opens from the mini panel or `/salv tracker`, comes back with the other windows (`UI.RestoreWindows`),
       closes with Escape, is in the layout dump (94, "tracker") and in the gates (tight, fit, perf, the monkey's
       windows). A new file in the .toc: the game needs a restart.
    - f. The gates' layout check places a first column's rows from the column's left where a title band opens and
       closes (its first title starts after the arrow); the monkey counts a Disenchant panel that opens during a tick
       from that tick's start (the timer of the event just before it).
    - g. `spec/tracker_spec.lua`.
151. **Where the addon's tooltips show: Window edge, Free floating, At mouse** (0.4.21, branch tipplace, the user,
    2026-11-29: "Add an option to configure where the tooltips for our addon will be").
    - a. One way in: `Widgets.TipOwner(owner, anchor)` (`TipPlace.lua`) owns GameTooltip for every tooltip the addon
       opens (the 36 `GameTooltip:SetOwner` calls of 0.4.18, the game's item tooltips our rows show with
       `SetHyperlink` too). `anchor` (the control's old one) is used only while the window has no place yet.
       `spec/tipplace_spec.lua` fails on any other `SetOwner` in the addon, so new code is caught. The game's own
       tooltips and other addons' are not touched; the game puts its comparison tooltips next to GameTooltip itself.
    - b. `settings.tipPlace`: "edge" (Window edge, the default), "free" (Free floating), "mouse" (At mouse).
       Default "edge": nearly every old call anchored the tooltip right of or over the control, and a table row
       spans its window, so right of the window is where most of them already showed.
    - c. Window edge: the window is the control's last parent under UIParent (`TipPlace.WindowOf`: a Salvager window,
       the mini panel, the minimap's frame for its button, the game's settings for the AddOns page). The tooltip
       sits 2 px outside its right edge, or its left edge where the left of the screen has more room; its top level
       with the control's top (the hovered row); the client keeps it on the screen (the tooltip template is clamped).
    - d. Free floating: `settings.tipSpot` = `{ point, x, y }`, a corner of UIParent and the offsets of the tooltip's
       same corner from it, so the tooltip grows away from that corner and the place keeps its corner when the
       resolution or the UI scale changes. Until one is set: bottom right, -100, 120 (near the game's own default
       place). The placer (`TipPlace.Open`, `SalvagerTipPlacer`): a sample in the tooltip's look, "Drag me where the
       tooltips should show", Done; on drop and on hide (Done, Escape) it saves the corner nearest its center
       (`TipPlace.SpotOf`). Picking Free floating opens it; "Set place" next to the dropdown opens it again.
    - e. At mouse: `ANCHOR_CURSOR_RIGHT`, 16 px right of the cursor, following it.
    - f. Options, Windows tab, heading "Tooltips": "Tooltips show", a one-choice dropdown (Window edge, Free
       floating, At mouse) with its help; "Set place" (a red button, an action) only while Free floating is picked.
152. **Reports of 2026-11-29, round 2: tabs Purchases and Sales, Sessions a subtab, the statement reordered, the
    main window's Scan tab** (0.4.22, branch reports2, the user's requests of 2026-11-29).
    - a. Reports tabs: Gold, Purchases (was Gear), Sales (was Materials), Accuracy, Odds. The keys stay ("gear",
       "materials"): the saved tab, the column sets, the searches, the scrolls and the pop-outs' names
       (`SalvagerReportsGearPopOut`, `SalvagerReportsMaterialsPopOut`) are those of before. Competition is no tab:
       it is the Sales tab's second subtab (`Reports.salesTab` "materials" | "competition", saved as `salesTab`);
       the first is "Materials" (the materials' table of before). A saved view "competition" (and
       `Reports.ShowView("competition")`) opens Sales, Competition; its search keeps its key "competition". Its
       pop-out is gone with the tab (a saved one is not opened: `PopOuts.Restore` reads the tabs there are). The
       window's least height adds the Sales subtab row under the Competition view's three tables (SDD 113).
    - b. Gold subtabs: Statement, Sessions, All (was "All gold changes", key "changes"). Sessions left the statement
       (it was its last section for a period longer than a session): a table of its own (`Reports.SessionRows`,
       `COLUMNS.sessions`: Session | Trading profit | Total), the sessions of the period newest first, its totals
       first (pinned, UI.md Tables 13); a click on a session picks it as the period and shows its Statement (the
       row's `showsView`: the scenario's "a click never reorders" walk skips such a row). No search (a session is a
       time). A saved `goldTab` "sessions" opens it (before 0.4.22 it fell back to Statement, 72).
    - c. The Statement has no title rows (the user: no "Gold statement of <char>" line and no period line under it):
       who and which time (with the clock, UI.md Data 3) are the last line of the first heading's hover
       (`Reports.SpanText`). Its sections in order: Trading profit; Explained by the records (moved up from the
       check; only with gold recorded in the period); Other sources (was "Gold not from trading"); Total (was
       "Total: how much richer you are", the same sum: trading profit, sold while away, the stock's change; other
       sources are not in it); then Check against your gold, Not explained, Books check. Each section's total stays
       in its heading, its first row (UI.md Statements 3). Every help names the new names ("The total of the Other
       sources section below").
    - d. The Competition summary has no title rows either ("Undercuts of your auctions..." and its period line): the
       period, the character and the material picked are on the Undercuts heading's hover.
    - e. Why Purchases (Gear) was not sized to fit: every other Reports tab is as wide as its table (the sim:
       tight=table), Purchases was as wide as its filter row (Search, Period, Gear, Quality, Bands, Salvager: 791 px
       in the sim, 840 in the stand-in), wider than both its tables, so the first column (Band, Gear) took 100-200 px
       of room no text needs. Its four filters of the gear now stand on a second filter row under Search and Period
       (`bars.gearFilters`, UI.md Layout 6: a full filter row wraps to a second one): Bands 840 -> 794 px, History
       840 -> 646, empty 840 -> 703 / 508 (stand-in numbers; the ratchet keeps them).
    - f. The Odds' Disenchants fact (cards and headings): "Disenchants t/a/b": all of them, without the Arcane
       Salvager, with it (the last in the Salvager's light blue). The split is recorded: each disenchant has
       `salvager` true when the Salvager's bonus was on (`Ledger.Report` passes without / with); t = a + b. Its
       help says the three numbers (`Odds.HELP.disenchants`).
    - g. The main window's Gear tab is "Scan" (tab, its tooltip, its "?" title, the pop-outs' list; its key stays
       "deals"; it never pops out: "Scan is the main window's own tab: it stays here."). The Gear column, the Scan
       once button "Gear" and the word gear for what you buy stay. Help texts of other windows that say "the Gear
       tab" are left to a later sweep (they share lines with column titles another stream changes).
    - h. Specs: `spec/reports2_spec.lua`; the gates walk the new tabs and subtabs; the ratchet dropped the old views'
       keys (reports/Gear, reports/Materials, reports/Competition, Gold/All gold changes, main/Gear, the Competition
       pop-out) and took the Sales pop-out's first view as its saved subtab (Competition, wider).
153. **Columns: one justification rule, a range's parts under its title, full names in Accuracy, the totals line, the
    Odds' title line, room after a chart's last point** (0.4.23, the user's requests of 2026-11-29; branch columns).
    - a. Justification: one rule, `Widgets.ColumnJustify(i, cols)`, read by `Widgets.List`, `Widgets.CardList` and the
       main window's own table for titles and cells alike: the first column left, every other column centred
       (money, numbers, percentages, times, dates, names). Two kinds keep theirs: a statement (`cols.statement`) its
       amounts flush right (UI.md Statements 2: amounts in one column at the panel's edge), a column of running text
       cut to the room (`col.prose`: the Log's Message) left. Was: each column's third field ("RIGHT", "LEFT",
       "CENTER") and the Limits' `titleJustify`; `titleJustify` is gone, the third field is left in the definitions
       and read by nothing (removed later in one sweep, so the parallel branches merge without conflicts). The gaps
       follow from the rule (`Widgets.ColumnGap`), so two texts stay 16 px apart.
    - b. A range's parts: a column that holds "low - avg - high" has its plain title ("Profit") and the parts as a
       second line in grey under it (`col.sub`, `Widgets.SUB_FONT` = GameFontDisableSmall), never "Profit: low - avg -
       high". The title band grows by `Widgets.SUB_H` (12 px) while such a column shows (`list.headHeight`; the rows,
       the scroll bar, the help areas move with it); `Widgets.FitColumns` makes the column as wide as the wider of
       its title and its second line. The Scan List (`view.subs`), the Ledger's Current batch and the Disenchant
       panel's bags (its "ep" column), the Accuracy's EDV and EP.
    - c. The Accuracy's titles: the full name with the abbreviation in parentheses, as their helps named them:
       Average purchase price (APP), Average expected disenchant value (EDV), Average disenchant value (DV),
       Average expected loss (EL), Average actual loss (AL), Average expected profit (EP), Average actual profit
       (AP). On one line they made the table 1706 px wide with typical data (it left EP/AP % out at 1920 px), so
       each takes two lines (`col.wrap`: `Widgets.WrapTitle` breaks at the space that keeps the wider line
       narrowest; the band grows by `Widgets.TITLE_LINE_H`, 12 px): 1403 px (was 1252). The comparisons keep their
       abbreviations: EDV/DV %, EL/AL %, EP/AP % (Accuracy) and DV/EV % (the Ledger's Current batch) are the
       columns computed from others; no other window has one (Return and Avg return are trading terms of their own,
       UI.md Words 2, over columns without abbreviations).
    - d. A totals row's line (`rule = "under"`) spans the whole table, from the list's left edge to its right one,
       its first column too (was: from the second column on).
    - e. The Odds' cards: a line under the column titles (gold, as the group separators), in every card.
    - f. A chart's plot keeps `PAD` = 12 px free right of its last moment (`to` at the plot's width - 12; the hover
       maps back the same way; the end label moves with it): the last point is easy to mouse over.
    - g. With it: the Sell tab runs its self-check after its height fit (it ran inside `FitTables`, before the
       convert hint's new height moved the window's bottom: a cut text in the monkey's seed 202).
    - h. Specs: `spec/columns_spec.lua`; the gates (`spec/layoutcheck.lua`, the self-check's `Widgets.ListColumns`)
       count a title's second line as text of its column.
154. **A date picker in the three time filters** (0.4.24, the user, 2026-11-29: the draft approved with one change,
    All time first). Reports' Period, the Ledger History's Period and the Charts' Time are one widget,
    `Widgets.DatePicker` (`Salvager/DatePicker.lua`): a one-choice dropdown (`Widgets.Dropdown` with `single`,
    UI.md Controls 2) whose list has All time first (UI.md Controls 5 stays), then the presets (the Charts' 16 in
    three columns), then a calendar of one month. It replaces the Reports' 15 past-session rows and 146e's Period
    list; "All" is "All time" in all three.
    - a. The calendar: month and year arrows ("<<", "<", ">", ">>"), never past the month of today nor before 2004;
       the week starts on Monday; today has a grey edge; a day with entries shows their number in gold, a day with
       none is grey and off (its reason on hover; in a range every past day is on). Days on the Times option's
       clock (`Util.DayStart`, `Util.DaySpan`: 00:00 to the day's last second). The month heading and the weekday
       initials are the one place a month name and weekday show (UI.md Data 3); a picked value reads YYYY-MM-DD.
    - b. A day with one entry is picked at once as the whole day; a day with more opens its entries at the right of
       the calendar (at its left where the screen has no room): "Whole day" first, then each entry with its time on
       the addon's clock. Many entries take more columns, up to the screen; the oldest that do not fit are left
       out with a line saying how many ("Whole day" takes them in).
    - c. "Range (from - to)": a check box under the calendar; the first click is From, the second To (either
       order; the same day twice is that day).
    - d. Entries: Reports and the Ledger History, a session of this character (`Statement.Sessions`; Reports: its
       Total, the History: its sales, expiries and cancels); the Charts, a material scan (`History.Scans`: points of
       the materials less than 5 min apart).
    - e. Values (saved as before, one string): "all", a preset's key, "day:YYYY-MM-DD",
       "range:YYYY-MM-DD:YYYY-MM-DD", a session "s:<start>" (the open one: "session", This session), a scan
       "scan:<from>:<to>". The old saved values keep working: the Reports' past-session rows were "s:<start>"
       already, the presets keep their keys; a session no longer kept reads All time.
    - f. What they cover: Reports, a day or range from its first 00:00 to its last second (to now while that is to
       come); the History, the entries in that time; the Charts, a day, a range or a scan is ONLY that time, a
       preset still from then to now (`History.Points` and `History.Times` take an end).
    - g. Field text: "2026-11-26", "2026-11-26 18:49, 1 h 10 min", "2026-11-18 to 2026-11-26", "All time"; the
       field is as wide as its text, at most 250 px (a session on a 12-hour clock). The list opens as every
       dropdown's (inside its window, SDD 142b), then is kept on the screen (upwards where there is no room under
       it); a click outside it and its entries, or Escape (its window closes), closes it.
    `spec/datepicker_spec.lua`.
155. **Cancel selected in Open and sold** (0.4.25, branch cancelsel, the user, 2026-11-30: "We need to add a Cancel
    selected to the Open and sold window so we can cancel auctions when we want to, not just when it's undercut.").
    - a. Selection: the Ledger's Open auctions (Sales, Open and sold, and its pop-out) lists only auctions still for
       sale, so only those can be selected (`Listings.Select` refuses a sold or missing auction). A plain click selects
       that auction alone and shows where it stands (the Stand window, as before); a plain click on the only one
       selected clears it; Ctrl-click adds or removes it; Shift-click adds every auction from the last one clicked to
       it, in the order the table shows. Selected rows have the picked band (UI.md Tables 21); the title of Open
       auctions says "N selected" (else the grey hint "click to select, Ctrl-click for more"); each row's hover has
       the three clicks. No check box column (UI.md Controls 2 keeps check boxes for dropdowns and lone settings);
       the table has no material headings, so there is no "select a heading".
    - b. The selection is `Listings.selected` (memory only): [auctionID] = the item, units and price each when picked.
       `Listings.Selected()` returns the selected rows of the last read that still match all three, in the list's
       order, and drops the rest: an auction that sold, ended, was cancelled, or had a part sold leaves the selection,
       so a cancel never takes an auction that is not the one the player picked. The auction house closing clears it;
       a subtab change keeps it (the window and its pop-out share it).
    - c. The footer button "Cancel selected", left of "Cancel undercut" (Cancel undercut stays the last, UI.md
       Actions 5), as wide as its longest label. One cancel per click: `C_AuctionHouse.CancelAuction` has
       `HasRestrictions = true` in `Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua` (branch
       forever), a hardware event each. It takes the owned auction's ID (`ownedAuctionID`), not an index into the
       owner list, so a shifted list cannot move a cancel to another auction; the match of item, units and price (b)
       guards a changed one. `Listings.CancelSelected` shares the send with `CancelNext` (`sendCancel`: the cancel
       cost, the Gold journal's expected fee, the log line, `Listings.pending`). While its cancel is on its way it
       reads "Cancelling..." and Cancel undercut is off ("A cancel is on its way."), and the other way round; what is
       left shows as "N selected" in the title and the tooltip. Off with the reason: the auction house closed, a
       purchase on its way, a cancel on its way, nothing selected. No confirmation: the selection is the choice, each
       click is one cancel, and the tooltip says the cost.
    - d. Its tooltip: "N selected: each click cancels the next one."; "Deposits lost: <sum>" (the deposits recorded
       at the posts of the selection, in proportion to the units; the auctions posted without Salvager counted as
       not known; the cancel fees the game names added when there are any); and how it is booked.
    - e. Books: a cancel by Cancel selected is booked as Cancel undercut's (`cancelDone`: the deposit lost, a Ledger
       record with `lost = "cancelled"`, the chat and log lines). It is never counted as caused by a competitor
       (`Competition.NoteCancel` with `chosen`: no "cancel" loss, no undercut cancel in "How you answered", the post
       no longer followed, so its repost is not counted either), even when the material was undercut at the time.
       A cancel by Cancel undercut, or from the game's own window, is counted as before (109e).
    `spec/cancelselected_spec.lua`.
156. **The Log's Message wraps at the column's width** (0.4.26, branch logwrap; the user, 2026-11-30: "Add word wrap to
    the log to whatever its size is"). A message too long for the Message column takes more lines instead of the
    "..." cut of 129f; its row is as tall as its text. The width is the room the other three columns leave
    (`View.MessageRoom`), read at every redraw, so the wrap follows the window's width live (its OnSizeChanged).
    - a. `Widgets.List` has variable row heights for one kind of column: `col.room = function(list) -> px` (with
       `col.prose`). The column is as wide as its widest text, at most the room; `textNeed` too, so the self-check
       places it in its box. Each row is `ROW_H + Widgets.WrapExtra(text, font, width)`: the height a hidden font
       string of the cells' font gives the text at that width, less one line, rounded up (never short: the client
       drops a line that does not fit). Cached per font, width and text (20000 texts, emptied past it). A heading or
       a note (`span`) and a row with the column left out are ROW_H. Every other table keeps one height and its code
       path; `View.Cut` and its memo are gone.
    - b. The offset still counts rows; the wheel moves 3 rows, the scroll bar runs from 0 to `list.maxOffset`: the
       first row of the last screen that fits in full, found by walking back from the last row. So the last row is
       whole at the bottom (a gap under it is less than a row). Only the rows on screen and that last screen are
       measured (at most 2 x 60 rows a redraw, whatever the count: the 5000-line log stays as fast as before).
       Rows on screen are whole too: a row that does not fit under the others waits for the next scroll. A row taller
       than the whole list shows alone, cut by the list's edge (its hover has the whole line).
    - c. Following: `atBottom` as before (the Log sets its offset to the end while it is true). At the end before (the
       offset not moved since the last redraw), a redraw stays at the end, so a resize keeps a log that follows its
       last line there. Scrolled up, a resize keeps the first row on screen (the offset), only clamped to the new end.
    - d. Time, Level and Category stay one line at the row's top; the message's box starts (ROW_H - line height) / 2
       under the row's top, its text at the top of the box (`JustifyV` TOP), so its first line is level with them.
       Rows are anchored TOPLEFT and TOPRIGHT (a RIGHT anchor would give them the height to the list's middle).
       Rows and cells are placed again only where their place or height changed.
    - e. The hover is unchanged (level, category and time, the whole message, its data); the help of the Message
       title says it wraps. Other columns are as before (only the first may still cut, UI.md Tables 2).
    - f. The sim (wow-ui-sim 0.1.41) gives a wrapped text about 15 px a line in `GetStringHeight` but draws 12, so
       there the wrapped rows have room to spare under their last line; its one-line height is right (12) and its
       cut and gap checks pass. The game measures what it draws.
    - g. Specs: `spec/log_spec.lua` (two widths give different line counts and heights, nothing cut, the
       bottom-follow, the wheel, a resize keeps the first row, a 5000-line log measures at most two screens);
       `spec/perf_spec.lua` times a 5000-line log: a redraw, a step of the wheel and a resize.

157. **Crafting reagents are reinvested at cost, not lost** (0.4.28, branch reinvest; the user, 2026-11-30, option 1
    "neutral at cost" of the reinvestment proposal: "we take them as reinvestment ... we shouldn't also count these as
    lost profit"). A craft of the Arcane Salvager stays a transfer at cost (SDD 132): no sale, no new column.
    - a. Each `ledger.crafts` record gets `value`: the reagents' worth at the craft (`ns.UnitValue` x units, as the
       statement counts the stock; a reagent with no price at its cost). The Gold statement's stock change adds back
       value - cost of the crafts between its two snapshots (`Statement.Reinvested`), so a craft does not lower the
       Total. A grey line under it, "Reinvested in N Arcane Salvager crafts: reagents worth X, cost Y", shows only
       when there were crafts and is not added. Crafts older than the 500 records kept are not known there.
    - b. Old records are valued once (`craftsValued`, `Crafted.ValueOld`): the price before the craft (`db.history`),
       else now, through `Model.UnitValue`; no price at all: value = cost (neutral). `ledger.craftedUnits[id]`
       counts every unit used (filled from the records then, added at each craft).
    - c. Reports, Sales, Materials: the material's hover says "N used in Arcane Salvager crafts" (in the time picked;
       all time from `craftedUnits`). No column; the numbers are unchanged.
    - d. Ledger, Batch: a craft's reagents are a gone event, first in, first out, as a post (`goneEvents`, also in the
       roll-up's head).
    - e. Accuracy and Profit by band keep their numbers (crafted units are valued like the others); their help says
       so. The Arcane Salvager tab's "Reagents if sold instead" line (proposal 3) is not built: left for the user.
158. **Limits a tab of the main window again; best hours on the game clock** (0.4.27, branch limitstab, the user,
    2026-11-30: "Put Limits back to the main window as a tab."; "Highest at and Lowest at follow the in-game clock
    setup").
    - a. Limits is the main window's fourth tab, after Arcane Salvager (`UI.TABS`). The tab shows the Limits table
       itself (`LimitsWindow.Content`: its filter row with the status at the left, Collapse all / Expand all and the
       help at the right end, the table with its money boxes under it), not a copy in the window's own rows: the
       boxes are the table's. `LimitsWindow.Fill` fills both places. The Limits window is now the tab's pop-out
       (`ns.UI.pops` "limits", `SalvagerLimitsFrame`, its saved key "limits" as before), as the Materials window is
       the Materials tab's. The tab's footer is the Arcane Salvager tab's (status, gold, bags, Buy Top; no Play).
       `/salv limits` opens the main window on the tab (`UI.ShowView`; popped out, its window comes to the front).
       Reverses 0.3.128 (Limits a window) and the "no button" of 143a: the tab is the way in.
    - b. "Highest at" / "Lowest at" (128g, 131): the hours were on the Times option's clock already; their text now
       follows its 12 or 24 hours too, `Util.FormatHour` ("04:00", or "4 AM": the minutes are always 00, so the
       short form), in the cells, the row hovers and the Arcane Salvager tab. They still sort by the hour.
    `spec/limitstab_spec.lua`.
159. **Column names: Expected / Actual, abbreviations, titles that wrap, one left edge** (0.4.29, branch naming; the
    user, 2026-11-30: the draft renders approved as drawn, with the draft defaults).
    - a. Names (UI.md Words 2): "Expected" = not realized yet, "Actual" = realized; prices paid, costs and counts
       plain. Purchase price (PP) for Buyout and Paid; Expected disenchant value (EDV) for Avg value; Expected
       materials value (EMV) and Expected materials profit (EMP) for the Ledger's Disenchant value and Profit so
       far; Actual disenchant value (ADV) for Sold value; Expected / Actual profit (EP, AP), Expected / Actual return
       (ER %, AR %), Expected return per day (ER/day %), Loss risk (was Loss chance); the percent columns by full
       name with their parts' abbreviations (Expected materials deviation EDV/EMV %, the Accuracy's Average
       disenchant value / loss / profit deviation EDV/ADV %, EL/AL %, EP/AP %). Results -> Materials where it means
       what a disenchant gave; "reagents" -> "materials" in every text; the Charts' Cheapest at / Dearest at ->
       Lowest at / Highest at (the hour format unchanged). "Gear tab" -> "Scan tab" in the helps. Every help's first
       line is the full name; a percent's help gives its formula. The Ledger's Open auctions: their money in grey,
       "expected" on the row's hover (option 3a). Column keys stay where the code had `key =`; the main window's
       Scan and Materials columns are keyed by title, so their saved sort and hidden columns reset once.
    - b. Titles (UI.md Tables 12, `Widgets.TitleLayout`, `Widgets.FitTitled`): the values are measured first; a title
       wider than them wraps its name to their width (greedy word wrap; over 3 lines, the narrowest 3-line split),
       its abbreviation on the grey line, with a range's parts ("EP: low - avg - high"). One that fits stays "Name
       (ABBR)". The first column and statements never wrap. The band is HEAD_H + (lines - 1) x TITLE_LINE_H (+ SUB_H),
       the titles bottom-aligned so their last lines line up. `col.wrap` and `Widgets.WrapTitle` are gone. Windows
       that size a table by its band follow it (`list.onHeadChanged`: Materials window, Disenchant panel; the Gear
       details, Tracker and Arcane Salvager tab read the band drawn and lay out once more). The Gear details open
       880 px tall (was 780): with the taller bands its five tables need it. The Disenchant panel 470 (was 440).
    - c. One left edge (UI.md Tables 27): `list.textX(row)` = the top-level rows' lead (icon, arrow) + one STEP (22
       px) under a heading, never deeper; no indent in a table without headings; the first title starts at the lead.
       The cards' first title starts where their rows' text does; the main window's Materials tab no longer puts it
       over the icons. The self-check and spec/layoutcheck place the first column's texts from there.
    - d. The columns' third field ("RIGHT", "LEFT", "CENTER", SDD 153a) is removed: nothing read it.
    `spec/columns_spec.lua`.

160. **The pipeline: code first, test after** (branch pipeline, the user, 2026-11-30: "Code first, test after, correct
    after the results"). Measured on 0.4.25 (eeafe86), host of 32 cores: `make check` 464 s, `make sim-check` 7-19 min
    (1143 s while another stream held the sim's lock), `make install` = both + the copy. Now:
    - a. `make test` (`scripts/test.sh`): one job per spec file, one per monkey seed, the two slow files in parts by
       test name (`SPLITS`: tight_spec's first block in four window parts, each with the tests it needs before it;
       scenario_spec by journey), spread over 12 containers by the last run's times (`.ratchet/times.txt`); the draw
       times (perf_spec) alone after them (beside the busy containers they measured twice as long). Each job has its
       own folder (`.ratchet/jobs/<job>/`, links to the tree) and writes its sets there; `ratchet.lua merge` joins them
       key by key. One line per shard, the first three failing jobs in full. 808 specs (784 before: the four summary
       tests of the monkey run once per seed, tight's slow test in four parts), 65 s.
    - b. The ratchet (121) gates only cut text, overlaps, the spec count going down and luacheck warnings; widths,
       gaps and timings are a report (`.ratchet/ratchet-report.txt`, "ratchet-summary changed=..."). `tighten` takes
       a report number past its noise (a width 1 px, a timing 1.5x and 10 ms) and a gating one only when better;
       ALLOW_WORSE/REASON still loosen a gating one. A key no longer measured leaves the baseline (a report).
    - c. The sim (local tool): `render.sh` has a work folder per run and no global lock (a shared hold on
       `.assets.lock` with `wow-local/`, the local asset copy; one at a time only over a mount); `WOW_SIM_MAX_CORES=0`,
       because the sim pins itself to cores 0 and 1 and parallel sims shared those two. `check.sh` = `check-par.sh`:
       8 draws at once, one sim run per draw (no crop), 186 views in 36 s, the same numbers as the serial run. Its
       gate: cut text, the addon's self-check, errors; wider than the content and gaps off normal are a report.
    - d. `make quick` (`scripts/quick.sh`): luacheck and the specs of the files changed since the branch base
       (`QUICK_BASE`, default main) and in the tree; jobs slower than 20 s last time left out and listed; 5-20 s.
    - e. `make check-all` (`scripts/check-all.sh`): test, luacheck and sim-check at once, then the ratchet; one line
       ("0.4.25: 808 specs ok, lint ok, sim 186 views ok, 77 s" or the first failure), also in
       `.ratchet/last-check.txt` with the commit and a hash of the files checked (all but `spec/ratchet.json`); log
       in `.ratchet/check-all.log`, report in `.ratchet/report.txt`. Green: both baselines take the new numbers.
       75-80 s.
    - f. `make install`: quick, the copy, then check-all in the background (the result in `.ratchet/last-check.txt`).
       `make install-gated`: check-all first, the copy only when green. `make release` needs a green check-all whose
       file hash is HEAD's, on a clean tree (`make release-ready`).

161. **"This session" = since the game client started** (the user, 2026-11-30: "Any datepicker should also add the
    option to filter for this session; we define 'this session' everywhere as since the client launched.").
    - a. Every date picker (Reports' Period, the Ledger History's and Competition's Period, the Charts' Time) has
       This session (key `session`) right after All time; `Widgets.DatePicker` adds it where the caller has none.
    - b. One helper, `ns.SessionStart()`: `time() - GetSessionTime()`. `GetSessionTime()` is in the Forever API
       (`SystemTimeDocumentation.lua`) and gives the seconds since the client was opened (Warcraft Wiki); the
       game's own use is the Battle.net "time played" alert. `GetTime()` is not it: that is the computer's uptime.
       A client without `GetSessionTime`: the start of the login session (97), else now.
    - c. The gold sessions of 97 (login to logout, a /reload keeps one) stay as they are: the Sessions subtab and the
       calendars list them, the open one now with its own `s:<start>` key like the closed ones.

162. **Money in full everywhere** (the user, 2026-11-30: "Every price, everywhere, should be complete, gold silver and
    copper. [...] This applies anywhere we show currency.").
    - a. One form, `Util.FormatMoney` (`ns.Money`, `ns.MoneyColumn` alike): every coin from the largest one down, two
       digits after a larger coin: `2g 07s 29c`, `1g 00s 00c`, `5s 00c`, `7c`, `0c`. Exact, never rounded to the
       silver. A signed amount: `Util.SignedMoney` (`ns.SignedProfit`, the ranges of `ns.RangeText`).
    - b. Gone: the short forms of 116e and 120b (`Util.MoneyShort`, `Util.ShortMoneyText`); `Widgets.CellText`
       shows a cell as it is, so the row's hover has no "full amount" lines any more (its notes stay).
    - c. Guards: `spec/fullmoney_spec.lua` (the formatter, and no other file builds coin text) and
       `spec/moneycheck.lua` in fit_spec (largest amounts, every row hovered) and tight_spec (typical data): every
       money text drawn, in a cell, a tooltip or the chat, has its copper.
    - d. A range (low, avg, high) stands on three lines, one value per line, no " - " (`ns.StackText`; the user,
       2026-11-30: "the columns with ranges show one value per line"): in the Scan list, Ledger Purchases (and the
       Disenchant panel, its columns), Reports Accuracy (EDV, EP). One line where the three are equal (one possible
       outcome: the value alone, the user 2026-11-30); three lines with a grey "-" for a low or high that was not
       saved (SDD 180). A
       column of them (`col.stack`) is as wide as its widest value; its row is as tall as its lines (Widgets.List: rows
       of their own heights, as the Log's; the main window's list: `UI.RowHeights`). The sort reads the middle line.
    - e. Every cell of every table row is as tall as its row and centred in it ("center lines in rows vertically too.
       The vertical align applies to any row."); the Log's one-line cells too, no longer at the top. Guard:
       `layoutcheck.rowCentres` in tight_spec (every window and view) and its own spec for Accuracy, Purchases, Scan
       and the Materials window.


163. **Search and buy filters per gear type** (the user, 2026-11-30: "We need to adjust the search filters then so we
    can find different bands per armor and per weapons"; "make the buy filters apply separately to weapons and armor
    too"; draft 5 approved 2026-12-01). The best buys differ by gear type (Uncommon Armor 41-45, Uncommon Weapons 46-50
    and 56-60), so every filter of the scan is set per type.
    - a. Settings: `settings.typeFilters.armor` and `.weapons`, each { on, qualities, levelBandsOff, ilvlMin, ilvlMax,
       minPrice, maxPrice, minProfit, minReturn }; `ns.TypeFilter(kind or classID)`. Shared stay: Show top, Arcane
       Salvager, Cautious, the required level (Options), the limits set by hand (already per type and band).
    - b. Min price is new: a piece whose buyout is under its type's Min price is no deal (0 = none). The browse skips
       it (`sum.underMin`: a cheap key would take the searches with its large margin), an item search lists no auction
       under it, `Scanner.Shows` hides a shown one.
    - c. Migration (`ns.MigrateSettings`, once, before the defaults): the shared keys of 0.4.44 (qualities,
       levelBandsOff, ilvlMin, ilvlMax, minProfit, minReturn, maxPrice) are copied into both types, `gearClasses`
       becomes the two `on` flags ("both": both on); Min price starts at 0; then the old keys go. One Log line says
       what was copied.
    - d. Use: `ns.LevelAllowed(ilvl, classID)`; `ns.GearClasses()` from the two flags; `ns.RecommendedLimit(net,
       classID)` with the type's Min profit and Min return; `ns.Limits()` leaves out the side of a type that skips the
       quality; the scan plan's passes, the Live scan's targets, `Scanner.CurrentBand` (its `min`) and the filter key
       read each type. Slash commands take an optional `armor|weapons` first (`minprofit`, `minreturn`, `minprice`,
       `maxprice`, `quality`, `ilvl`; none: both); `/salv levels` (the required level) stays shared.
    - e. UI: in the main window's Scan settings, the shared Scan row, then the subtabs Armor | Weapons (the last one
       saved, `window.scanFilterTab`), then the chosen type's two lines: Scan <type> (on or off), Quality, Bands, Item
       level range, Min return; Min price, Max price, Min profit. Every control at the same place on both subtabs; a
       type that is off has a grey subtab name and says so on hover. The Scan List shows both types, whichever subtab
       is on. Box 140 px high (was 108), window about the old width.
    - f. Specs: `spec/typefilters_spec.lua` (migration, plan and Live targets per type, limits and Min price per type,
       slash commands, the subtabs); the per-type cases in `addon_spec` and the settings journey of `scenario_spec`.

164. **Every value says what it is** (the user, 2026-12-01: "No value, doesn't matter if it's a price or WHATEVER IT IS,
     IN ANY WINDOW, MUST say whether it's an average or a calculated product in its title to not give the impression
     that this is factual data"; UI.md Words 2). 0.4.49.
    - a. Kinds: raw, average, estimate, calculated, and "label" for a statement's amounts (each named by its line's
       label). Words per kind in `Widgets.VALUE_WORDS`; a title or label carries one, whole word, any case.
    - b. Columns: `kind` and, unless raw or label, `formula`; `Widgets.ColumnHelp` shows it last in the title's hover
       ("How it is made: ..."). `Widgets.KindProblem` runs in the self-check (`Widgets.CheckLayout`): a miss is a
       "layout:" Log line, so `tight_spec`'s window walks and `make sim-check` fail on it.
    - c. Money texts: `ns.Money(c, kind)` / `ns.MoneyColumn(c, kind)`, kind a literal ("column" for a cell); the static
       scan in `spec/valuekinds_spec.lua` fails on a call without one, and on a non-raw one without its word in a text
       on its line or the 3 before. Counts, % and times outside tables have no static gate: the pass of 0.4.49 named
       them.
    - d. The column chooser shows each column's title (`label`); a renamed column keeps its old `key` for its saved
       sort and choice.
    - e. Materials (tab and window): "Cheapest at" (raw: the lowest listing not yours at the last scan, `prices.lo`)
       before "Average Price Each" (the user's names and capitals).

165. **The mini panel's order** (the user, 2026-12-01: "Column 1: Scan, Ledger, Auctions, Materials Column 2: Reports,
     Charts, Log, Options One row for Disenchant and one row for Tracker"). It replaces the order of 150a. 0.4.51.
    - a. Four rows of two, then one full-width row each: Disenchant, Tracker.
    - b. Salvager (the Arcane Salvager pop-out) was not in his list: removed (the user, 2026-12-01: "Remove it",
       0.4.57). The tab still pops out by the pop-out icon in the main window's title bar (138).

166. **No TradeSkillMaster: Salvager's own scans are the only price source** (the user, 2026-12-01: "Remove all TSM
     integration and traces of it, we won't rely on it."). 0.4.52. Replaces 134c-h, 140 and 143c-d.
    - a. Gone: `Tsm.lua`, `TsmGear.lua`, the TOC's `OptionalDeps`, the Options' Integrations tab (six tabs: Scanning,
       Buying, Disenchant, Windows, Macros, Data; UI.md Controls 9 needs no exception), `settings.tsmData`, the
       "guard" and "tsm" price sources with the grey "TSM" mark and age, the WARN line of the guard, the Live scan's
       hints (far-over gear last, cold targets later) and their part of the round's log line.
    - b. What stands in their place: nothing new. A material price (`ns.PriceInfo`) is a scan's ("scan"), the last one
       seen for a day ("last", `*`) or the other essence form's ("pair", `~`); a fresh one (a day) before an old one;
       none: no price ("-", "not scanned"). The outlier protection is our own: the thin-scan median (134a) and the
       ceiling (134b). The Live round searches the best gear first, cut at the item checks setting, and takes its
       targets round-robin (122, 137), as it did without TSM.
    - c. Saved settings: `ns.MigrateSettings` drops `tsmData`, `tsmPrices` and `tsmRealm` (the one place the addon
       still names them).
    - d. Specs: `spec/prices_spec.lua` "no second price source" (a `TSM_API` in the client is asked nothing; the old
       settings go; no addon file names TSM but that one line); `spec/tsmgear_spec.lua` gone.
    - e. Kept as they are: the measured facts about how TSM and ForeverForge Auction pace their requests (118, 137,
       145) and the Disenchant panel's model (112): behaviour we measured, no reading of TSM. Old CHANGELOG entries
       stay: they say what those versions did.

167. **Breakdown windows for materials and gear, one band's odds** (the user, 2026-12-01: "Clicking on a row of a table
     that displays Gear should open a window ... similar to the salvager breakdown for materials, but for the gear.
     These windows should open any time we click on a piece of material/gear anywhere"). 0.4.54.
    - a. One click rule, `ns.RowClick` / `ns.RowKind` (BreakdownWindow.lua): material -> `ns.Breakdown.Open`, band
       (`row.bandRef` = { quality, classID or nil, band }) -> `ns.Odds.OpenBand`, gear (`ns.GearBreakdown.Is`: armor
       or a weapon, or anything disenchanted; never a material or a Salvager item) -> `ns.GearBreakdown.Open`. A row
       with `onClick` keeps its own click (headings, the Scan tab's auctions -> Gear Details, selections, the Charts'
       picks). `ns.GroupedRows` sets `bandRef` on every band row; the Limits' rows have no gear type (both cards).
    - b. "Salvager Materials Breakdown" (was "Salvager Breakdown") and "Salvager Gear Breakdown"
       (GearBreakdownWindow.lua, `Ledger.GearBreakdown`: a gear's disenchants per material and per band, live and
       archived). Tables, in his order: By gear / By material, By item level band, Auction house; one layout,
       `Breakdown.Stack` (three tables share the height, two bars, each at least its title band and two rows).
    - c. Auction house, no sellers: the material's last scan as the Buy tab shows it (Price each | Yours | Units |
       Total units up to here); the gear's is its auctions in the Scan list now (`Scanner.deals`: the ones under the
       buy limits; no store of all gear auctions exists), a click on one opens its Gear Details.
    - d. "Salvager Disenchant Odds" (`Odds.OpenBand`, OddsWindow.lua): the Odds card of one band, Game, Your and
       Salvager rates, whatever the Reports' filters say (`Odds.BandFilter`, `Odds.Bands(x)` with `x.only`).
    - e. "Calculated actual return" is "Actual Return (AR %)" everywhere; "return" joined the calculated words
       (`Widgets.VALUE_WORDS`), so the kind gate of SDD 164 holds.
    - f. `/salv gearbreakdown <gear>`, `/salv bandodds <quality> <band> [armor|weapons]` (the sim draws them).

168. **Table lines and justification: the title row alone has a line, any table justifies by one rule** (the user,
     2026-12-01: "Remove the bottom border from group headers, only the title row should have it."; "Remove the
     border surrounding the group headers in disenchant odds."; "Make the first column in any table be left aligned
     including its title, every other column and title is centered").
    - a. Lines: a group heading has no line under it (`Widgets.HEAD_RULE` and the rows' `headRule` are gone; the levels
       differ by their strip). The title row has it: `Widgets.TitleRule(frame, band, inset)`, one thin gold line under
       the column titles in `Widgets.List` (`list.titleRule`), `Widgets.CardList` (`card.headRule`) and the main
       window's table (`UI.titleRule`); before, only the cards had one. The totals row keeps its line (Tables 13: it
       is no group heading).
    - b. The Odds' heading cards (Armor, Uncommon): no border (`Widgets.SetEdges(card, false)`; `Widgets.Skin` keeps
       its edges in `skinEdges`) and no line under the strip. A band's card keeps its border.
    - c. Justification: `Widgets.ColumnJustify(i)` is "LEFT" for 1, else "CENTER", with no exception. Replaces 153a's
       two: a statement's amounts (were flush right; the column still ends at the panel's right edge) and the Log's
       Message (was left; `col.prose` is gone, `col.room` alone makes it wrap). Chosen reading of "any table": his
       words name no exception, so none is kept.

169. **Tables of gear: the item level right after the gear's name** (the user, 2026-12-01: "Any table showing gear
     should have an item level column after the gear name"; UI.md Tables 30). 0.4.59.
    - a. Shared: `Widgets.ItemLevelColumn(note)` (the one definition, raw), `Widgets.IsGearColumn(col)` (title "Gear",
       one that starts with it, or `col.gear`), `Widgets.GearProblem(cols)` in the self-check (`Widgets.CheckLayout`:
       a "gear table:" Log line fails `tight_spec` and `make sim-check`), `ns.GearLevel(record)` /
       `ns.GearLevelText` (recorded, else the link's, else the learned one; 0 and a band's bound are not a level).
    - b. Tables changed: the Scan tab (Gear | Item level | Type, was Gear | Type | Item level), the Ledger's All
       purchases (new column; its saved order by column number moves one right once, `sort.v = 2`), the Disenchant
       panel's Results, the Materials Breakdown's By gear, the Gear Details' history (the gear's row; none on its
       band's). Already there: Mail, Pending, the Reports' gear tables, the panel's bags.
    - c. Not tables of gear: the Gear Breakdown's and the Gear Details' auctions of one gear (no name column).
    - d. With it: the title row's line (168a) sits 1 px higher in `Widgets.List` and the main window (`lift`): the
       strip of a heading in the first row covered it.

170. **Options: five tabs, no required level, the item tooltip lines can be off** (the user, 2026-12-01: "Add an option
     to show/hide the salvager tooltip info in the options panel", "the buying tab should in the scanning tab", "the
     arcane salvager section should be named Arcane Salvager Default Odds", "Scan List section should be named
     Appearance", "Remove required level, this is taken care of in the scan tab in the main window", "The Windows tab
     should me named UI"; 0.4.61).
    - a. Tabs: Scanning, Disenchant, UI, Macros, Data. Scanning holds Buying's rows under its headings "Arcane Salvager
       Default Odds" (Starting odds) and "Appearance" (Highlight returns from). Windows is "UI" (key `ui`); a tab
       saved as `buying` or `windows` opens Scanning or UI.
    - b. The required-level filter is gone, not only its row: `settings.minLevel` / `maxLevel`, `/salv levels` and their
       use in the gear scan's and the Live scan's queries. A hidden filter nobody can see or change would narrow the
       scans; a saved non-zero range is removed at load with one Log line (`ns.MigrateSettings`). The Scan tab's item
       levels and bands per gear type (163) set what is scanned.
    - c. `settings.tooltipInfo` (default on; Options, UI, Tooltips, "Salvager info in item tooltips"): off, `Tooltip.lua`
       adds no line to the game's item tooltips. The addon's own windows and their tooltips do not follow it.

171. **Min disenchants: one filter for every table of gear and materials** (the user, 2026-12-01: "We need a filter to
     show only data with more than X amount of disenchants anywhere we display data about items or materials"; his
     picks on the draft, the same day). 0.4.63.
    - a. One shared value, `settings.minDisenchants` (0 = off, up to 9999); the control is repeated in each affected
       filter row (`ns.MinDeBox`): label "Min disenchants:", a number box built from the Search widget (the X and
       Escape clear it), gold edge and number while on, right of it grey "All" (off) or orange "N hidden". Typed in
       one window, every window follows (`SALVAGER_MINDE`).
    - b. "At least X": a row stays with X or more. Default off: empty or 0 shows all rows.
    - c. The count is the raw one the row shows, in the view's Period and filters; never the weighted count, which
       keeps its "(few)" marks. Where the table has no such column (the Materials views, the Charts' lists, the
       Ledger's purchases) the filter still counts, no column is added ("No column"), and the control's help says
       which count the view uses (`MinDe.Help`).
    - d. Totals and group headings sum only the rows shown ("Only the rows shown"): the totals row is "Total shown",
       and it and each heading say so on their hover (`MinDe.NoteRow`). A heading stays while one row under it stays.
    - e. Rows hidden: Reports > Purchases > Bands and History, Bands Breakdown, Disenchant Odds (cards), Sales > Gear,
       Sales > Materials (the disenchants of the Period that gave the material); the Materials tab and window (the
       disenchants that gave it, all time); Charts > Materials, Bands, Time of day (all time); the Materials
       Breakdown's By gear and By item level band and the Gear Breakdown's By material and By item level band (the
       row's Disenchants; a filter row of their own under the heading); Ledger > Purchases > All purchases (the
       disenchants of the purchase's gear, all time; on a second filter row).
    - f. A grey mark only, no row hidden: the Limits tab ("(<N)" after a recommended price whose band and gear type
       has fewer), Gear Details (its history rows' counts, the facts of "What one disenchant gives"), the item
       tooltips (one grey line). A limit is a setting and a tooltip is one item: hiding them would hide the thing asked
       for.
    - g. Not affected: the Scan tab's deals (the user: "This field is not needed in the scan tab"), Reports > Gold and
       Sales > Competition, Ledger > Sales, Purchases > Mail and Pending, Charts > Profit, the Arcane Salvager tab,
       Auction, Tracker, the Disenchant panel, one band's odds, Log, Options.
    - h. Code: `MinDe.lua` (pure: Parse, Keep, State, Empty, TotalNote, Mark), `MinDeBox.lua` (the value, the control,
       `ns.DisenchantCounts()` = `Ledger.Counts` over all time, kept until the ledger changes). Specs:
       `spec/minde_spec.lua`.
    - i. Not in the main window, on any tab (the user, 2026-12-02: "The main window doesnt get affected by the min
       disenchants filter, remove it from every tab there currently its still in the materials tab"). The
       Materials tab and its pop-out ("Salvager – Materials", the same view) lost the box and their rows are never
       hidden; the Limits tab lost its "(<N)" marks (e and f before). Every other window keeps it.

172. **The Disenchant panel keeps its size** (the user, 2026-12-01: "The disenchant window should also not resize
     after every disenchant, calculate column width to make it so, since this window is freely sizeable by the user,
     if the window was resized by the user dont resize it, add a button next to the close button to reset to default
     size, which is sized to fit all columns. Add also an options icon that opens directly in the disenchant tab of
     options."). 0.4.64. An exception to 120 (a column as wide as its texts now).
    - a. Calculated widths (`Panel.keep`, built in `Panel.Rows`): per column the widest value it holds or can still
       hold in this batch, in px, given to the tables as each column's `sample` (a number: a floor in px, kept with
       no rows too, `Widgets.FitColumns`). In your bags: every piece, under a closed heading too, and every heading.
       Results, before the disenchants happen: each piece's name and price, the widest "Nx material" its band can
       give (`Model.Outcomes`, one more with the Salvager's boost on), its value and profit as wide as the expected
       ones, the totals of the whole batch in their larger font. Values are measured with the font's widest digit, so
       another price of as many digits is never wider. The footer keeps room for the longest "Next: ..." of the
       batch and its reasons.
    - b. Widths only grow while the panel is open (`keep.window`, the widest content since it opened, is the fit's
       `extra`); each opening, Reset size and a change of the columns on show start again. A value wider than
       calculated (a result worth far more than expected) still widens it once: no text is cut.
    - c. Freely sized (`f.fitFree`, `Widgets.Window`): a width set with the corner stays (`f.userW`, saved as
       `windows.disenchant.userW`, over a /reload), from the controls' smallest width to the screen's, whatever the
       content does; the height was never changed by the addon.
    - d. Title bar, from the close button leftwards: Reset size (the width back to the content's, the height to its
       first 470 px; off at the default size, "The panel has its default size.") and a gear icon,
       `Options.Open("disenchant")` (it opens, or stays open, on that tab; without a tab `Options.Open` still toggles).
    - e. `spec/disenchantsize_spec.lua`.

173. **The Disenchant panel: no groups, Expected profit on one line** (the user, 2026-12-01: "Dont group items in the
     disenchant window and make the column for expected profit be just one line with all three ranges"). 0.4.64. It
     replaces the grouping of 0.4.14 (112) and, for this panel, the three lines of a range (UI.md Tables 1).
    - a. In your bags: one row per piece in bag order, the item itself; no headings, no Collapse all, nothing opens
       or closes (`Panel.Order` and the "disenchant.bags" group state are no longer read). The next piece is the
       first row, with the band.
    - b. Expected profit (EP): the three values are the pessimistic (what 9 in 10 disenchants reach), the average and
       the optimistic (1 in 10) profit, each EDV's outcome - PP, as the Scan tab showed them at the purchase. One
       cell, one line: "low / avg / high", each green or red by its sign, a grey " / " between them (not " - ": the
       values carry signs); the three equal: the value alone. The title's grey line says "EP: low / avg / high"; the
       column stays an estimate with its formula on hover. The Ledger's and the other tables' ranges keep three lines.
    - c. The kept widths (172) measure the one-line cell; a result's profit is seeded with its widest part.

174. **The Disenchant button acts on the up click** (the user approved, 2026-12-02). 0.4.65. The macro "Salvager DE"
     is `/click SalvagerDisenchantButton LeftButton`; a `/click` sends only an up click (down = false), and
     `SecureActionButton_OnClick` acts only when `down` equals "cast on key down" (the attribute `useOnKeyDown`, else
     the CVar `ActionButtonUseKeyDown`). With the CVar at 1 the macro did nothing, while the PreClick still logged
     "Disenchanting ... from the panel.". Fix: `button:SetAttribute("useOnKeyDown", false)` after `RegisterForClicks`:
     a mouse click, the key binding (down and up) and the macro each cast once, on the up click, whatever the CVar
     is. It corrects 112's "a mouse click and a key both cast once" for the macro. The stand-in's secure button
     honours the attribute and the CVar; `spec/disenchant_spec.lua`.
175. **The Scan tab keeps its width while a scan runs** (the user, 2026-12-01: "The scan tab should not resize when
     the scan is running, calculate column width to make it so"). 0.4.66. An exception to 120's "as wide as the widest
     text it shows now", for the main window's Scan List only.
    - a. Each column is as wide as the widest text it can hold, measured in the cells' font with the client's widest
       digit (`UI.DealSamples`, `UI.SCAN_WIDEST`): purchase prices and profits to 9999g 99s 99c (with the "!" and the
       "?"), item levels of 3 digits, the wider gear type, 100%, returns to +9999%, and for the Gear column a long
       name with its count. With rows and with none, so the titles wrap the same way too.
    - b. `Widgets.FitColumns` with `samples.fixed`: the samples are the texts as given, they hold with no rows, and the
       first column is not measured from its rows: a longer name ends with "..." (in full on hover, UI.md Tables 2).
       A number wider than its sample still widens its column: no text but a name is ever cut.
    - c. Known cost: a row's text narrower than its column's sample ("Armor" in the room of "Weapon") stands up to
       21 px from the next column's text (16 + 4 is the normal most); sim-check reports it, it is no gate.
    - d. `spec/scanwidth_spec.lua`: one width and the same column places with no deal, at every tick of a scan and
       with a name longer than the room; no shown cell wider than its sample.
176. **Reports, Sales: Gear, Materials, Auctions, Competition** (the user, 2026-12-01: "Within the sales tab, the subtab
    order: Gear, Materials, Competition. Add a subtab called Auctions before Competition, should list our auctions and
    their relevant info"). The words name the Reports' subtabs (the Ledger's Sales had Auctions, History, Competition).
    - a. Gear is the first subtab, so the one a new install opens on; a saved subtab stays.
    - b. Auctions (`Reports.AuctionRows`, set "reports.auctions", search key "sales.auctions"): one row per auction.
       The posts made through Salvager in the period (`SalvagerDB.posted`, by post time), each with what became of
       it: for sale (as your auctions were last read, with the undercut check's word and the units left), sold (its
       listing shows as sold, or a booked sale keeps that post's time), expired or cancelled (`posted.lost`, its
       deposit lost), else grey "ended" (the addon saw neither). While the period runs to now: also every auction
       still for sale posted before it, and the listed ones posted another way (no post time, no deposit).
    - c. For sale first, then sold, then lost; the newest first; the totals first. Ends is a time (the last read + the
       seconds left), not a countdown: the Reports have no tick. The money of an auction not sold yet is grey
       (expected); Cost total is the material's average cost now x the units, as the Ledger's Open auctions.
    - d. Group by (the user, 2026-12-01: "In sales, materials and gear subtabs should have the option to group by date
       or item"; "In purchases tab rename history to gear and move it to be the first subtab, bands second. Make the
       gear subtab groupable by item or date"): a one-choice filter after the Period on Sales' Gear and Materials and
       Purchases' Gear (`Reports.GroupKey`, `Reports.Group`, saved per view in `windows.reports.group`). Item = the
       table as it was. Date = year, month and day headings as the Ledger's (Tables 27; years and months open, days
       closed, their own group states "reports.<set>.date"), each with the sums of its rows; under a day one row per
       gear or material (`Ledger.Profits` and `Ledger.GearSales` take `dayOf` and key by day and item). Gear counts
       at the day of its disenchant (what the Period counts); a material's units got at their disenchant's day, its
       sales at the sale's; Held, Listed and Expected value are of now, so only the totals have them.
    - e. Purchases: Gear (History before; its key stays "history": the saved subtab, the search "gear.history", the
       set "reports.items") first, so the one a new install opens on, then Bands.
177. **Max loss risk: a filter of the Scan tab** (the user, 2026-12-02: "We need a filter in the scan tab for max loss";
     his picks: it limits "Loss risk %", and "Hide, and Buy Top skips them"). 0.4.68.
    - a. `settings.maxLossRisk` (percent, default 0): a number box "Max loss risk" on the Scan settings' first line,
       after Cautious, for armor and weapons alike. Empty, 0 or 100 = off (`ns.MaxLossRisk()` is nil).
    - b. A deal whose Estimated loss risk (`d.lose`, in the whole percent the list shows, `ns.LosePercent`) is over it
       is not listed (`Scanner.TooRisky`, in `Scanner.Shows`): it waits in `Scanner.hidden` as every deal the filter
       hides (137), at each search answer and at each change of the box, and comes back when the box allows it. A
       deal at the limit shows; a deal whose risk is not known shows.
    - c. Buy Top takes the best of `Scanner.deals`, so it never picks a hidden deal, and `Scanner.Buy` sends nothing
       for one (137). Rows in hand (being bought) stay, as with every filter.
    - d. The footer says it while it is on, with the number hidden now (UI.md Controls 5); the label's hover says what
       loss risk is and that Buy Top skips hidden gear.
    - e. `spec/maxloss_spec.lua`: off shows all (empty, 0, 100), the filter hides and keeps, a fresh scan too, Buy Top
       skips, the setting is saved.
178. **A breakdown's gear rows cost from that gear's own purchases** (0.4.79, the user, 2026-12-02: "Own
   purchases"; values audit finding 6; changes SDD 4 for these rows only). In the Materials Breakdown's "By gear"
   table and the Gear Breakdown's "By material" table, a gear's cost of a material is that gear's own purchase
   prices (its disenchants with a known cost), shared over all the materials they gave by their value at the
   disenchants (by units when none had a value), not the band's share (SDD 4: the paid of all gear of the band over
   the band's value). So the material costs of one gear add up to what the gear cost (to the copper, each rounded),
   and Average cost each and Expected profit each agree with the EMP of the same row (until now 46 of 186 gear rows
   showed the other sign, and the Magus Long Staff of Defense's costs added up to 11g 89s 18c of its 15g 22s 00c).
   - a. Band rows (By item level band) and the material's own Average cost line keep the band's share: they are the
     band, and they match the books.
   - b. The books do not change: the pools, `Ledger.AvgCost`, the stock's cost, sale costs, the Gold statement and
     the Materials tab's Avg cost each stay on SDD 4. Only these two tables' gear rows read the gear's own share.
   - c. Code: `Ledger.lua` `sharesBy(state, keyOf)` (the one rule, grouped by band in `bandShares` or by gear in
     `gearShares`); `Ledger.Breakdown` items use `gearShares`, bands `bandShares`; `Ledger.GearBreakdown` mats use
     `gearShares`. The Average cost each formula and help of each table say whose prices they share.
   - d. `spec/jointcost_spec.lua` (two gear of one band: gear rows on their own prices, band rows and the books on
     the band's share), `spec/breakdowns_spec.lua` (a gear's material costs by value, adding up to its PP).
179. **Reports, Breakdown Overview: the returns are per piece** (the user, 2026-12-02: "Do a wide pass to
     check all values are well represented"; measured on his data, 1626 pieces: ER +28%, ER/AR -4%, AR shown +8%).
     The three returns are per piece: Average expected return, Average actual return (AR %, was "Actual Return",
     (Average ADV - APP) / APP, which weighs each piece by its price) and their deviation, each the sum of the
     pieces' own ratios / the pieces with a price (`Ledger.Accuracy`: `er`, `rd`, `rn`; AR = (er + rd) / rn). So
     ER + deviation = AR in every row (+28 - 4 = +24% on his data). The money columns (APP, EDV, ADV, EP, AP) and
     their deviations stay averages of gold and ratios of those averages. Purchases, Bands and Gear keep the
     pooled "Actual Return (AR %)" (AP / PP of the totals they show; here that is the Total actual profit over
     what the pieces cost); the hover says which one it is. 0.4.82.
180. **A range is made of saved data only** (the user, 2026-12-02: "If a band that should have multiple values doesnt
     have enough data, then show dashes to keep row height consistancy"; "Dont estimate, just show dashes as
     mentioned"; replaces 147c's "counts its average in all three parts"). 776 of his 1626 pieces were bought before
     0.4.0 and have no `judged.lo`/`hi`: 6 bands showed one value, 3 a range too narrow (Uncommon Armor 26-30: 14s
     46c / 15s 92c / 20s 29c; its 100 pieces with a range: 4s 49c / 15s 34c / 48s 03c). Now a piece has a range when
     one was saved, or when its band has one possible outcome (`Ledger.OneOutcome`: one result, one quantity, no
     Salvager unit: its value is its range). `Ledger.Accuracy` sums `lo` and `hi` over those pieces only (`rangeN`,
     `rangeOne`, `rangePaid`, `rangeEv`), per band, per gear and in the total. A row's low and high are the
     averages of its pieces with a range, its expected profit's against what those pieces cost; its average stays
     the one of all its pieces (the other columns are made from it). No piece with a saved range
     (`Reports.HasRange`; pieces of one outcome alone do not speak for a row's other pieces): a grey "-" for low
     and high on their lines (`ns.StackText` with nil, `ns.RangeText(..., due)`), so the row keeps three lines; one
     possible outcome: one value, as before. The row's hover: "N of M pieces had a saved range", and where N < M
     the average value of those N (`rangeEv`), since they are not all the row (`Reports.RangeNote`; a gear's row:
     its `hover` line). The same in the Ledger's Pending and the Disenchant panel (`LedgerWindow.ProfitRange`): a
     purchase without a saved range shows "-", its average, "-" (the panel: "- / avg / -"), a disenchanted piece
     its saved range. 0.4.82.
181. **One actual disenchant value: the traced sales of the pieces sold in full** (the user, 2026-12-02: "Do a wide
     pass to check all values are well represented"; "Dont estimate, just show dashes as mentioned"; he approved
     the fix of audit finding 4; replaces 147's "a material not sold yet at its value when you disenchanted" and
     the two rules of before). Until now Reports > Breakdown > Overview (`Ledger.Accuracy`), Purchases > Bands and
     Gear and Gear Details' history (`Ledger.Profits`) valued every unit at its material's all-time average net sale,
     sold or not, and at its value when disenchanted where the material never sold; Sales > Gear (`Ledger.GearSales`)
     traced the sales first in, first out but counted the units left at their value then. On his data 29 Greater
     Eternal Essence not sold were 96g 83s 83c of the 1426g 03s 31c ADV. Now one trace, `Ledger.Trace(state)`: the
     first in, first out trace of SDD 157 (`GearSales`' of before, moved), per disenchant record or rolled-up day:
     its units (lesser), those sales and crafts took, what they brought (`adv` = the nets - the deposits lost per unit
     sold + the crafts at the material's average sale), and `full` (every unit taken; a craft unit of a material that
     never sold has no value, so not full). Only a piece sold in full has an actual value: Accuracy (`an`, `apaid`,
     `aev`, `adv`, `ael`, `loss`, `losers`, `arn`, `aer`, `rd`), Profits (`an`, `apaid`, `sold`) and GearSales (`an`,
     `apaid`, `adv`) sum the actual values over those pieces only; units and units taken over all (`units`,
     `soldUnits`). The rule that invents no value: no share of a piece's price is put on its sold units (a unit is
     not worth its share of the price), and a partly sold piece waits. ADV, AL, AR %, AP, TAP and every deviation
     from them are of those pieces, each against those pieces' own price and expected values (so ER + deviation = AR
     on the same pieces); the price, the expected values and EMV stay of all the row's pieces. A row with none: a grey
     "-" (AL two of them, to keep its two lines). The row's hover (`Reports.SoldNote`): "K of N pieces had every unit
     of their materials sold or used in a craft (first in, first out); U of V units sold". Grey with "*" on every
     value made from the ADV (`Reports.ActualFew`): fewer than 20 pieces sold in full, or less than half of the row's
     units taken. A rolled-up day (SDD 126) keeps no piece apart: it has an actual value only when all its units
     sold, so rolling up may move pieces in or out of the actual values (archive_spec checks them apart). On his data,
     All time: 1602 of 1626 pieces sold in full, ADV 1310g 92s 67c, actual profit +80g 20s 94c (was +111g 07s 67c).
     A row's hover now shows on a band's row too (Tables: `row.hover` on any row). 0.4.82.
182. **One rule for units sold with no known cost** (the user, 2026-12-02: "Do a wide pass to check all values are well represented"; he approved the audit's fix of finding 7; 0.4.82). A unit sold with no known cost has no profit (SDD 5) in every view. Reports > Sales > Materials: Net you got is the net of the units with a known cost, so Net you got - Cost total - Deposits lost total = Actual profit total on every row; the net of the others is on the row's hover ("N units sold with no known cost: net X"), and a material with no such unit sold shows "-". Gold > Statement: "Total sales of units with a known cost, after the cut" in the Net trading profit, and the line "Net of units sold with no known cost" in the Total, so the Total and the check against the gold do not change; Net trading profit plus the away line equals the Materials table's Actual profit total. Closed sessions' saved sums carry the rule's number (`Statement.SUMS_RULE`) and are made again when it changes. Rolled-up sale days keep no away part of that net: all of it comes off the sales line.
183. **Materials: a material's own median sell price ratio and time to sell** (the user, 2026-12-02: "Dont
     estimate, just show dashes as mentioned"; values audit finding 9, 20b). The Materials tab and window and the item
     tooltip show the material's own weighted median (`measured` of `Ledger.SellRatios` / `Ledger.TimesToSell`,
     through `ns.OwnSellRatio` / `ns.OwnTimeToSell`): each sale weighs its units x 0.5^(its age in whole days / 30);
     the ratio's denominator is the Average Price Each when it was posted. Grey with "*" while its sales weigh under
     `Ledger.FORECAST_MIN_SALES` (5); no sale of it: a grey "-" (tooltip "no sale yet"). The blend with the median of
     all materials (SDD 3, 96, 100) stays inside the forecast only (`ns.SellRatio`, `ns.TimeToSell`, `ns.UnitValue`,
     the EDV, days to sell): unchanged. On his data 11 of 24 rows change; Nexus Crystal 100.4%* / 1 h 52 min* ->
     102.8%* / 9 h 42 min*; the 3 materials with no sale 99.9%* / 1 min* -> - / -.
184. **Highest avg at / Lowest avg at: a floor per window, its own count** (the user, 2026-12-02: "Do a wide pass to
     check all values are well represented"; values audit finding 16; changes SDD 128g). `History.BestTime` counts a
     3-hour window only with `BEST_MIN_POINTS` = 8 prices on `BEST_MIN_WINDOW_DAYS` = 3 days of its own (was 3 prices
     from 2 days: one odd scan made Lesser Mystic Essence 05:00-08:00 "47% higher" on 3 prices from 2 days). A window
     under the floor is never the highest or lowest; with no window over it the cell is the grey "few data"
     (`thin`). It returns the window's `winPoints` and `winDays`; the row's hover gives them, then the 14 days' count.
     Charts > Time of day: an hour with fewer than `History.HOUR_MIN_POINTS` = 3 prices is no lowest or highest hour
     (fewer than 2 such hours: "few data"); each hour's count is a bar under the line, on the hover
     (`History.ByHour` gives it as the third value).
185. **The Charts: one picked material, a Disenchanted column, the Gear tab** (the user, 2026-12-02: "if a material has
     been selected, the same material selection should persist in other windows of the charts"; "add a disenchanted
     column to all tables that refer to materials or gear ... Rename the bands tab to Gear. This tab groups by item
     type, quality, band and the bands group the respective items. Add filters for item type, quality, bands. The
     columns there should be the ones already there, plus what I mentioned, current value and avg value"). 0.4.71 (a), 0.4.82 (b-e).
    - a. Materials and Time of day keep one pick ("material", `Market.PickSlot`); a tab whose search hides it shows its
       first row and leaves the pick to the other tab.
    - b. Disenchanted (raw, all time, `Ledger.Counts`, the count Min disenchants filters on) right after the name:
       Materials and Time of day (the disenchants that gave the material), Gear (after Item level, UI.md Tables 30).
    - c. Gear (view key "value"): gear type > quality > band (`ns.GroupedRows`, `opts.children`); a band with gear you
       disenchanted is a sortable heading of it (`group`, `item`), one row per gear (`Ledger.Counts().gear`), the most
       disenchanted first; a band without gear is a row that picks its chart. A gear's row picks its band's chart,
       under the gear's name.
    - d. Read of "current value and avg value": the gear's own, per disenchant, on the gear's and the band's rows:
       Average materials value now each (the units its disenchants gave at the prices now, after the cut) and Average
       expected materials value each (EMV at the prices then). EDV now and its change are the band's (UI.md Tables 3:
       the same for every gear in the band, so on the band's row only).
    - e. Filters on a second filter row: Item type (the user's word; the Reports' same filter is "Gear"), Quality, Bands, dropdowns of check boxes as the
       Reports' (UI.md Controls 2), at least one ticked each; saved in `windows.market.gearFilter`.

186. **Salvager Day Details: one day of the Charts' Profit** (the user, 2026-12-02: "In the profit tab of the charts,
     when clicking on a day, open a window with the details of that particular day"; "The profit chart tracks the gold
     that was actually gotten that day, regardless if the item was bought on a different day. The window we open shows
     what was sold through auctions in materials and the gear they were obtained from. Give Gear and Materials subtabs
     in that window."). `DayWindow.lua`, `Ledger.Day(state, day, dayOf)`.
    - a. A click on a day's row of the Charts' Profit table opens it (`ns.Day.Open`, `/salv day [YYYY-MM-DD]`); the row
       has the picked band while it shows. Days are cut on the Times option's clock (`Util.FormatDate`).
    - b. Sales are real sales ("if a sale was cancelled then it wasnt sold"): a deposit lost is counted apart and only
       lowers the profit. Units with no recorded cost are left out, as in the Profit view.
    - c. Materials: per material its sales, units, net, booked cost, deposits lost and profit; the totals first.
    - d. Gear: the trace of `Ledger.Trace` (first in, first out, an estimate; its `onTake` hook), each gear with
       its share of every sale's net and booked cost by the units it gave to it, and of a material's deposits lost by
       its units of it sold on the day. The cost is the one the sale was booked with (the band's average), not the
       piece's own price, so Gear, Materials and the Charts' row show one profit, to the copper (largest remainder).
       Units no disenchant explains, and deposits of a material with no sale, are one last row, "No gear on record".
       Flat, the most pieces first. No traced gear: a note in its place.
    - e. A day with rolled-up sales (126; Options, Days kept in full) shows its sums and a note: the single sales and
       their gear are gone.
    - f. `spec/day_spec.lua`; the window is in the fit, tight and monkey gates and in the sim (`day`).
