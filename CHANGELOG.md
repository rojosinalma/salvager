# Changelog

## Salvager 0.4.82

Restart the game for this update: it adds a file (a /reload does not load it).

- Charts: Materials and Time of day have a Disenchanted column after the material. The Bands tab is now Gear: gear type, quality, band, and under each band the gear you disenchanted in it, with Item level, Disenchanted, and each gear's average materials value now and average expected materials value (EMV) per disenchant; new Item type, Quality and Bands filters.
- Charts, Profit: a click on a day opens "Salvager Day Details": what sold on that day, in two subtabs, Materials and Gear (the gear the units sold came from, whenever you bought it), each adding up to the day's profit. Only real sales count; a deposit lost only lowers the profit. A click on a material or a gear opens its breakdown. Also /salv day.
- Every table of materials starts in one new order: by the item level band a material first comes from, then dust, lesser essence, greater essence, small shard, large shard, crystal. A click on the Material column sorts by name, a second click the other way round, a third click brings the order back.
- Every table: rows under a heading are indented one step from that heading, each level further (the bands under Uncommon, Rare, Epic; the Scan List's auctions under their gear; the Disenchant Odds' cards under their headings).
- Fix: the rows of every table stay inside its border: their stripes and dark heading strips no longer cover its left and bottom edge, which made rows look outside the table (Ledger Sales, Reports, Charts and the other tables). The layout self-check now fails on any row over a table's border.
- Fix: when a settings change hides deals, its Log line says why, with a count per reason ("1 over Max loss risk 30%", "2 over their buy limit now"); before, it said "over their buy limit now" for every hidden deal.
- Fix: Ledger, Purchases, Pending: the last row (the batch's totals) is gone, because it repeated the group heading's numbers. Each heading keeps its group's totals, and its hover says what they mean.
- Reports, Breakdown, Overview: Average actual return (AR %) is now the average of each piece's own return, so Average expected return + Average return deviation = Average actual return. The profit of all pieces over all they cost stays in Purchases, Bands as Actual Return.
- Breakdown Overview, Ledger Pending and the Disenchant panel: the low and high of an expected value or profit come only from gear bought with a saved range (since 0.4.0). Where none was saved they show "-" with the average between them, so rows keep their height; gear with one possible outcome keeps its one value; the hover says how many pieces had a saved range.
- Reports, Sales > Auctions: a sold auction shows the net, cost and profit of its booked sales, not today's average cost; ended, expired and cancelled auctions show "-", and the Total adds the same rows.
- Reports and Gear Details: the actual disenchant value counts only gear whose materials all sold; gear with unsold materials is left out (a grey - where none sold), and the hover says how many pieces count.
- Reports: units sold with no known cost no longer count as profit anywhere; Sales > Materials shows their net on the hover, so Net - Cost - Deposits = Profit, and the Gold statement shows them on their own line in the Total.
- Ledger, Reports and the Disenchant panel: gear with no expected value saved when bought shows - instead of the value at its disenchant, and is left out of the sums and averages.
- Materials and the item tooltip: Median sell price ratio and Median time to sell show the material's own sales only: grey with * when it has few sales, a grey - when it has none.
- Disenchant Odds and Scan: the Estimated loss risk of gear with one possible outcome no longer jumps to 100% when the price equals its value.
- Reports, Gold > Sessions: a session's Total is always the same as its statement's, also after its records change.
- Reports, Gold > Statement: the check against your gold starts at the first record of your gold, so sales from before it no longer show as Not explained.
- Reports, Gold > Sessions: the sessions are grouped by year, month and day, each heading with the sums of its sessions.
- Charts, Profit: Sales counts only real sales; a lost deposit counts only as a loss in the profit, and the summary says how many.
- Ledger, Sales > Auctions: the Open auctions table shows Expected profit total and Avg expected profit each, not Actual: those auctions have not sold yet.
- Ledger, Purchases: Pending adds up only the pieces that have a value and marks a total that leaves some out with a grey ?; All purchases shows a dash, not 0c, for the profit of gear not disenchanted, marks pieces with no recorded price with +1?, and shows only the purchase time under Bought.
- Highest avg at / Lowest avg at: 3 hours count only with 8 prices on 3 days, and the hover gives their own prices and days; Charts > Time of day: an hour with fewer than 3 prices is not the lowest or highest, and each hour's prices show as a bar.
- Limits: the recommended price's help says that a band whose rule is not measured on Forever uses its pessimistic value, marked (low), and that 0c means no price pays.
- Competition: the Reports Total is "Total, named sellers", with the unnamed sellers' part on hover; a row over more than one material shows "-" for the gap in coins and the lowest price; a tiny gap shows 0.0%, not -0.0%.
- The optimistic value is the best outcome that 1 in 10 disenchants get, also when an outcome ends exactly at 90%.
- The EDV formulas name the sell price ratio and the deposits lost; Avg cost each no longer claims to cover sold units.
- A price held at its ceiling shows "^" and a thin market's median shows "m", in every window that shows a material price; the Age is the age of the price shown; the Blueprint line shows its real cheapest buyout.
- Small value fixes: both weights on the Odds card, one tooltip value for one-outcome gear, "not known" in place of a 0c stand-in, and the time of the Breakdown's price.
- Fix: the main window comes to the front when you click it, as every other Salvager window does.
- Material names show in their item quality's colour in every table, as gear names do (dust white, essences green, shards blue, Nexus Crystal purple): Materials tab and window, Reports, Ledger, Charts, Day Details, Disenchant Odds, the breakdowns and the Auction window.
- Dev: make quick creates .ratchet/ before its lint starts, so its first run in a fresh worktree no longer fails.

## Salvager 0.4.81

A /reload is enough for this update.

- Arcane Salvager tab: the profit per stack of 20 and the crafts to pay the Blueprint back use your stock's average cost only for the materials you hold, and the price now for the rest; the line says how many come from your stock.

## Salvager 0.4.80

A /reload is enough for this update.

- Reports: "Bands Breakdown" is now "Breakdown" with the subtabs Overview and Odds (was the Disenchant Odds tab); each band is a group of the gear seen in it (closed at first, one row per gear, each level indented) with a "?" for its odds; new Item level and Total actual profit (TAP) columns; EL and AL show their loss risk "(NN%)" under the money.

## Salvager 0.4.79

A /reload is enough for this update.

- Breakdowns: in the Materials Breakdown's By gear table and the Gear Breakdown's By material table, a gear's Average cost each and Expected profit each now come from what you paid for that gear, so its material costs add up to its purchase price and agree with its EMP. Band rows and your stock's average cost are unchanged.

## Salvager 0.4.78

A /reload is enough for this update.

- Fix: splitting or combining essences no longer counts as new materials: only the units the ledger holds change form, with their cost; essences with no record make none, and the stock's value counts an essence at the better of its two forms, so a conversion changes no total. Once at load, the Greater or Lesser essences earlier conversions made out of nothing leave the stock (no cost moves).

## Salvager 0.4.77

A /reload is enough for this update.

- Fix: the main window has no Min disenchants on any tab: the Materials tab and its pop-out ("Salvager – Materials") lost the box and hide no material, the Limits tab lost its "(<N)" marks. Every other window keeps it.

## Salvager 0.4.76

A /reload is enough for this update.

- Reports, Sales: the Auctions subtab has its own Period, This session (since the game client started) until you pick another; the other views keep the shared Period.

## Salvager 0.4.75

A /reload is enough for this update.

- Reports, Disenchant Odds: the check box "Show with and without the Salvager" is now "Show salvager columns", and the Salvager filter is now "Filter salvager results" (their hovers say the new names).

## Salvager 0.4.74

A /reload is enough for this update.

- Every table with headings that open and close: the "Collapse all / Expand all" button is now a small + / - icon in the table's title row, at the left end before the first column's title, right over the topmost heading's arrow; its tooltip still says what a click does.

## Salvager 0.4.73

A /reload is enough for this update.

- Scan tab: the "?" button (what the Scan List's columns and marks mean) is right of the "Scan settings" heading, no longer on the row of column titles.

## Salvager 0.4.72

A /reload is enough for this update.

- Odds: a band's "?" shows only its money; the rule and the rates used are on the Weighted hover, a material's Salvager shape on its row, the general text in a new "?" at the right of the Odds tab's first filter row; the ⋮ is once, at the right of the second row; the band window has its "?" and ⋮ inside the card and fits its content.

## Salvager 0.4.71

A /reload is enough for this update.

- Charts: a material picked on Materials or Time of day is the picked material on the other tab too, and stays when you switch tabs.

## Salvager 0.4.70

A /reload is enough for this update.

- The mini panel's buttons are 2 px apart instead of 10: the panel is 40 px shorter.

## Salvager 0.4.69

A /reload is enough for this update.

- Fix: the Scan tab's Purchase price and Expected profit columns keep their full width too (0.4.66 measured them from a price of 0 where the font's widest digit is "0", so they still followed the rows).

## Salvager 0.4.68

A /reload is enough for this update.

- Scan tab: a new "Max loss risk" box in the Scan settings (percent; empty, 0 or 100 = off): gear whose Estimated loss risk is above it is hidden from the Scan List and Buy Top never buys it; the footer says how many deals it hides.

## Salvager 0.4.67

A /reload is enough for this update.

- Reports, Sales: the subtabs are Gear, Materials, Auctions, Competition. The new Auctions subtab lists your auctions, one row each: the ones for sale first, then the sold ones and the ones that expired or were cancelled, with their units, status, post and end times, prices, deposit, cost and calculated profit.
- Reports, Sales: Gear and Materials have a new Group by filter, Item (the table as before) or Date: a heading per year, month and day, newest first, each with its sums, and under a day its gear or materials with that day's numbers.
- Reports, Purchases: the History subtab is now called Gear and comes first, Bands second (your saved subtab stays); Gear has the same Group by, Item or Date.

## Salvager 0.4.66

A /reload is enough for this update.

- The Scan tab keeps its width while a scan runs: each column of the Scan List is as wide as the widest text it can hold (prices and profits to 9999g 99s 99c, returns to +9999%, a long gear name), with deals and with none; a longer name ends with "..." and shows in full on hover.

## Salvager 0.4.65

A /reload is enough for this update.

- Fix: the "Salvager DE" macro disenchants also with the game's "cast on key down" on (it did nothing there, while the Log said "Disenchanting ...").

## Salvager 0.4.64

A /reload is enough for this update.

- The Disenchant panel keeps its width over every disenchant: its columns are calculated for the whole batch when it opens. A size you set with the corner stays; the new Reset size button next to the close button gives the default size again (as wide as all columns need), and the gear icon next to it opens the Options on their Disenchant tab.
- The Disenchant panel lists each piece as its own row, no groups; its Expected profit is one line: pessimistic / average / optimistic.

## Salvager 0.4.63

A /reload is enough for this update.

- New filter "Min disenchants" in every table of gear, bands or materials (Reports, Materials, Charts, the breakdown windows, the Ledger's purchases): type a number and only the rows with at least that many of your disenchants show, with "N hidden" next to it; one value for all windows, the X or Escape clears it, totals count only the rows shown. Limits, Gear Details and the item tooltips get a grey mark instead; the Scan tab is not filtered.

## Salvager 0.4.62

A /reload is enough for this update.

- Scan tab: no empty row between the Scan settings and the Scan List; Collapse all / Expand all is at the right end of the settings' last line.

## Salvager 0.4.61

A /reload is enough for this update.

- Options: the new "Salvager info in item tooltips" box (UI tab) shows or hides Salvager's lines in the game's item tooltips; the Buying tab's settings are in the Scanning tab, under "Arcane Salvager Default Odds" and "Appearance"; the Windows tab is named "UI"; "Required level" is gone with its filter and `/salv levels` (the Scan tab sets what is scanned).

## Salvager 0.4.60

A /reload is enough for this update.

- The Arcane Salvager and Limits tabs of the main window have no Buy Top button (and no gear name above it): it shows on the Scan tab only; the gold and the bag space stay.

## Salvager 0.4.59

A /reload is enough for this update.

- Every table that shows gear has "Item level" right after the gear's name: the Scan tab (Gear, Item level, Type), the Ledger's All purchases, the Disenchant panel's Results, a material's By gear breakdown and the Gear Details' history have it now; the line under the title row also shows over a table that starts with a group heading.

## Salvager 0.4.58

A /reload is enough for this update.

- Fix: Scan owned and Scan materials (the Materials tab of the main window) take a click anywhere on them; the hidden hover areas of the gold and the bag space lay over their middle and took the click.

## Salvager 0.4.57

A /reload is enough for this update.

- Mini panel: the Salvager button is gone; the Arcane Salvager tab still opens in its own window by the pop-out icon in the main window's title bar.

## Salvager 0.4.56

A /reload is enough for this update.

- Cautious pricing counts every material at its lowest amount, with or without the Arcane Salvager as the "Arcane Salvager" box beside it says: box checked, the Salvager's average extra units count on top of the lowest amount (before, Cautious always priced without the Salvager); box unchecked, nothing changes.

## Salvager 0.4.55

A /reload is enough for this update.

- Tables: group headings have no line under them, only the title row has one (in every table); the Disenchant Odds' group headings (Armor, Uncommon) have no border; in any table the first column and its title are left-aligned and every other column and title is centred, a statement's amounts and the Log's Message too.

## Salvager 0.4.54

A /reload is enough for this update.

- A click on a gear's row anywhere opens the new Salvager Gear Breakdown (By material, By item level band, Auction house); the material one is now Salvager Materials Breakdown, its tables in the order By gear, By item level band, Auction house, without sellers; a click on a band's range in any table opens that band's Disenchant Odds in a window of its own; "Calculated actual return" is "Actual Return".

## Salvager 0.4.53

A /reload is enough for this update.

- Fix: a waiting click that makes another click wait no longer stops the other waiting clicks with a Lua error ("invalid key to 'next'").

## Salvager 0.4.52

A /reload is enough for this update.

- TradeSkillMaster is no longer read: every material price is from your own scans (marks "*" the last price seen and "~" from the other essence form stay; the "~" check against TSM and the grey "TSM" fill are gone), Play's Live scan keeps its own order, and the Options have no Integrations tab.

## Salvager 0.4.51

A /reload is enough for this update.

- Mini panel: Scan, Ledger, Auctions, Materials at the left; Reports, Charts, Log, Options at the right; then one row each for Disenchant, Tracker and Salvager.

## Salvager 0.4.50

A /reload is enough for this update.

- The Disenchant panel's "Arcane Salvager Check" box is now "Arcane Salvager Buff Protection" (the same setting, kept as it was).

## Salvager 0.4.49

A /reload is enough for this update.

- Every value that is an average, an estimate or a calculation says so in its title or label ("Average Price Each", "Calculated break-even", "Median time to sell", "Net you get", "Total ..."), and its hover says how it is made; the Materials tab and window have a new "Cheapest at" column (the cheapest unit others list, at the last scan).

## Salvager 0.4.48

A /reload is enough for this update.

- Breakdown: the gear's and band's profit is called Expected materials profit (EMP), the materials at the prices of the disenchant minus what you paid (it was "Gear profit" / "Band profit"), and one unit reads "1 unit".

## Salvager 0.4.47

A /reload is enough for this update.

- Scan tab: the group headings ("Gear x3") look like the other rows again: no line under them, no dark strip, their numbers in their colours; every other table keeps its dim headings.

## Salvager 0.4.46

A /reload is enough for this update.

- Disenchant Odds: with "Show with and without the Salvager" on, the Salvager rates now show every material, shards included; before, the shards you got with the Salvager showed in no column.

## Salvager 0.4.45

A /reload is enough for this update.

- Scan settings per gear type: Armor and Weapons subtabs under the Scan row, each with its own on/off, Quality, Bands, item level range, Min return, Min price (new: gear with a lower buyout is no deal), Max price and Min profit; your old settings are copied into both, and the Scan List still shows both types.

## Salvager 0.4.44

A /reload is enough for this update.

- Reports, Sales: a new Gear subtab after Materials shows which gear pays out best: per gear, what its materials really sold for (each sale traced back to the oldest disenchants first, an estimate), its price, the average actual profit per piece (the best first) and the return, under gear type and quality headings, with the Purchases filters and the period.

## Salvager 0.4.43

A /reload is enough for this update.

- Group headings are easier to tell from their rows, in every table: each heading is a dark strip with no gold fill (a gold line under the top level, a dimmer one under the next, a day under its month a little lighter with no line), its numbers grey; the rows under it lie on lighter stripes and keep their colours. The totals row is unchanged.

## Salvager 0.4.42

A /reload is enough for this update.

- Reports: the Accuracy tab is now called Bands Breakdown (its tab, pop-out, help and the slash help); your open tab and pop-out stay.

## Salvager 0.4.41

A /reload is enough for this update.

- Reports, Purchases, History: an Item level column right after the gear's name, sortable; "-" where the level is not known.

## Salvager 0.4.40

A /reload is enough for this update.

- The game's item tooltip shows only over an item's name in every table and list, no longer over the whole row. The other cells keep their own tooltips (a range's outcomes, an auction's facts, where a piece is in your bags).

## Salvager 0.4.39

A /reload is enough for this update.

- A range whose low, average and high are equal (one possible outcome, as Rare gear's one shard) shows that one value on one line, in a one-line row (Scan list, Ledger Purchases, Disenchant panel, Reports Accuracy). One material in a varying count (1-2 dust) keeps its range.

## Salvager 0.4.38

A /reload is enough for this update.

- Every amount of money shows in full, gold, silver and copper (`2g 07s 29c`, `5s 00c`), in every table, statement, range, chart, tooltip and chat line. Nothing is rounded to the silver any more.
- Every low - avg - high range (Scan list, Ledger Purchases, Disenchant panel, Reports Accuracy) shows its three values one under the other, one per line; the column is as narrow as its widest value.
- Every cell is centred vertically in its row, in every table: a three-line row has its one-line cells in the middle.

## Salvager 0.4.37

A /reload is enough for this update.

- Ledger, Sales, Competition: new Group by: Competitor (as before), Material or Date (year, month, day; the sellers of each day under it), each heading with its group's numbers.
- Charts: on Bands after Profit, Expand all no longer covers the Search and Time filters.
- Ledger, Sales, Competition: a Period filter (the same date picker as History and Reports); the rows, headings and totals follow it.
- Every date picker (Reports, Ledger History and Competition, Charts) has This session: since the game client started. Reports' This session used to start at login.
- An open "?" help box fits its window again when the window gets narrower (columns hidden); it no longer stands past the window's edge.

## Salvager 0.4.36

A /reload is enough for this update.

- Reports: the tabs are now Gold, Sales, Purchases, Accuracy, Disenchant Odds (Odds renamed); your open tab and pop-outs stay.

## Salvager 0.4.35

A /reload is enough for this update.

- Tables grouped by date (Ledger Sold and History, Reports Gold All): a heading shows only its own part of the date (2026, Nov, 30; the full date on hover), and each level sits one step right of the one above it.

## Salvager 0.4.34

A /reload is enough for this update.

- Ledger, Sales: the subtab Open and sold is now called Auctions (your saved tab, sort and columns stay).
## Salvager 0.4.33

A /reload is enough for this update.

- Reports, Accuracy: three new columns before the profit columns: Average expected return (ER %), Actual return (AR %)
  and Average return deviation (ER/AR %).

## Salvager 0.4.32

A /reload is enough for this update.

- Times: the Charts' Time of day view (Lowest at, Highest at, the hour axis and its hover) and the Reports' Active hours follow the Times option's 12 or 24 hours, and a change of the game clock's settings shows at once.

## Salvager 0.4.30

A /reload is enough for this update.

- Limits tab and window: Weapons: Override no longer drops out at some UI scales, and the window fits the table again (the same fix keeps the last column in other tables too).

## Salvager 0.4.29

A /reload is enough for this update.

- New column names in every window: Expected for what is not sold yet, Actual for what is, with short forms (PP
  purchase price, EDV, EMV, ADV, EP, AP, ER %, AR %). Loss chance is now Loss risk; Charts say Lowest at / Highest
  at; "materials" everywhere instead of "reagents" and "results".
- A title wider than its values wraps onto up to three lines, its short form in grey under it. Every tooltip starts
  with the full name; a percent's tooltip gives its formula.
- The first column of every table starts at one edge: its title, its rows and its total line up; rows under a
  heading are one step in.
- Ledger, Open and sold: the money of auctions not sold yet is grey ("expected" on hover).
- The saved sort and hidden columns of the main window's Scan and Materials tabs may reset once.

## Salvager 0.4.28

- Crafting Arcane Salvagers counts as reinvestment, not lost profit: the Gold statement's stock change no longer drops for the materials, a grey line says what went into crafts, the Materials hover says how many units were used, and the Batch counts crafted materials as gone.

## Salvager 0.4.27

A /reload is enough for this update.

- Limits is a tab of the main window again, after Arcane Salvager. It pops out into the Limits window as the other
  tabs do; /salv limits opens it.
- Highest at and Lowest at show their hours as your game clock does: "4 AM-7 AM" on a 12-hour clock.

## Salvager 0.4.26

- Reports, Gold, Statement: "Explained by the records" is now "Summary" (the user's rename of 2026-11-29).

- Log: a long message wraps at the Message column's width (it follows the window while you resize it), no longer cut with "...".

## Salvager 0.4.25

A /reload is enough for this update.

- Ledger, Sales, Open and sold: select your open auctions and cancel them with the new "Cancel selected", undercut or
  not. Click an auction to select it alone (it still shows where it stands), Ctrl-click to add or remove one,
  Shift-click to add every auction from the last one you clicked. The title of Open auctions says how many are
  selected.
- Cancel selected cancels one auction per click (the game wants a click for each) and says "Cancelling..." while one
  is on its way. Its tooltip shows the deposits you lose.
- These cancels are booked as cancelled in the Ledger, as the ones of Cancel undercut, but never as profit lost to
  competitors: you chose them.

## Salvager 0.4.24

Restart the game for this update: it adds a file (a /reload does not load it).

- Reports (Period), Ledger, Sales, History (Period) and Charts (Time) have a calendar in their list. All time is
  first, then the presets, then the month. A gold number on a day is how many sessions (Reports, Ledger) or material
  scans (Charts) it has.
- Click a day with one entry to pick that day. A day with more opens its entries at the right: Whole day, or one
  session or scan.
- Tick "Range (from - to)", then click the first and the last day to pick the days between them.
- The 15 past sessions are no longer rows of the Reports' Period list: find each one on its day. A session you
  picked before stays picked.
- In Charts, a day, a range or a scan shows only that time. The presets still go from then to now.
- "All" is now "All time" in the Ledger and in Charts.

## Salvager 0.4.23

A /reload is enough for this update.

### Tables
- Every table aligns its columns the same way: the first column (the names) at the left, every other column centred,
  its title and its values. A statement keeps its amounts at the right; the Log's messages stay at the left.
- A column that shows a range has its title alone ("Profit") and "low - avg - high" in grey on a line under it.
- Reports, Accuracy: each value's title is its full name with its short form, on two lines: "Average expected
  disenchant value (EDV)", "Average purchase price (APP)" and so on. The comparisons keep their short names
  ("EDV/DV %").
- The line under a totals row now runs across the whole table.
- Odds: a line under the column titles of every band.
- If you had hidden or sorted by a renamed column (the profit range, the Accuracy columns), choose it again once.

### Charts
- The last point of a chart sits 12 px in from the right edge of the plot, so it is easy to point at.

## Salvager 0.4.22

A /reload is enough for this update.

### Reports
- The tabs are Gold, Purchases (was Gear), Sales (was Materials), Accuracy and Odds. Competition is now a subtab of
  Sales, next to Materials. The tab you had open is the one you get.
- Gold has three subtabs: Statement, Sessions and All (was "All gold changes"). Sessions is its own table now: each
  session of the period with its trading profit and Total, the totals first. Click a session to see its statement.
- The Statement starts right away with Trading profit, then Explained by the records, Other sources (was "Gold not
  from trading") and Total (was "Total: how much richer you are"), then the check against your gold. The character
  and the period are on the hover of Trading profit.
- Competition starts with its first section too: the "Undercuts of your auctions" line is gone.
- Purchases fits its tables: its Gear, Quality, Bands and Salvager filters moved to a second row, so the window is
  no longer wider than the table.
- Odds: Disenchants shows three numbers, all of them / without the Arcane Salvager / with it.

### Main window
- The Gear tab is now called Scan.

## Salvager 0.4.21

A /reload is enough for this update.

- Options, Windows: "Tooltips show" picks where Salvager's tooltips open. Window edge (the default): beside the
  window you point at, level with the row. Free floating: always at one place; "Set place" shows a sample tooltip to
  drag there. At mouse: at the mouse pointer. The game's tooltips and other addons' stay where they are.
- An open dropdown list stays inside its window when the window gets narrower (the Ledger's Show list after a
  search).

## Salvager 0.4.20

This update adds a new file: restart the game (a /reload is not enough).

- Mini panel: a new row above Disenchant, Auctions and Tracker.
- Auctions opens the Ledger on Sales, Open and sold (or that tab's own window when you popped it out). Click it
  again to close it; on another Ledger view it switches to Open and sold.
- Tracker is a new small window: the gold on its way in the mail (after the cut), what is in the mail already, and
  the time until the next and the last money arrive. Click its table's title row to see each sold material with its
  units, gold and time left, and each sale under it. It remembers whether the table is open, and it opens again
  with your other windows if you left it open. Also `/salv tracker`.

## Salvager 0.4.19

A /reload is enough for this update.

- Every table with headings that open and close has a Collapse all / Expand all button above it, at its right end:
  the Scan window's Gear and Arcane Salvager tabs, the Ledger, the Reports (Odds too), Limits, Charts (Bands),
  Breakdown and Disenchant. It says "Collapse all" while any heading is open, else "Expand all". Expand all opens
  the headings that start closed too (History's days, the competitors) and those under them. A click on one heading
  still opens or closes it alone, and Salvager remembers it all.

## Salvager 0.4.18

A /reload is enough for this update.

- The Materials window is as tall as its rows again: at some UI scales its last row needed the scroll bar. Every
  table that is sized to its rows had the same rounding.

## Salvager 0.4.17

A /reload is enough for this update.

### Mini panel and Options
- Mini panel: Scan, Materials, Salvager, Ledger at the left; Charts, Reports, Log, Options at the right; Disenchant
  under them. Scan opens the main window (now titled Salvager Scan); Salvager opens the Arcane Salvager tab in its
  own window. Limits has no button any more: type /salv limits.
- Options: two new tabs, Macros and Integrations. Integrations holds the TradeSkillMaster setting, with "Loaded"
  (green) or "Not loaded" (red) next to its heading.
- "Material prices from TSM" replaces "Check and fill material prices with TSM": No data, Only missing data (the
  default, as before), or All data (override Salvager data). Your old choice carries over.
- "TSM prices from" is gone: TSM's values are always your own realm's (the region's where your realm has none).
- "Starting chance" is now "Starting odds", and the "Gear list" is the "Scan List".
- Times shown in: a new choice, Follow clock settings (the default): the game clock's local or server time and its
  12 or 24 hours. If you had Local time (the old default), it moves to this once; Server time stays.
- Every date reads YYYY-MM-DD, everywhere (log, ledger, reports, charts, backups).
### Arcane Salvager
- The cost to craft one is in the title of its own table, "Craft Cost"; the profit of crafting and selling one is in
  the title of a second table, "Craft Profit". No extra row repeats them.
- Click a table's title to close or open it. Salvager remembers which ones you closed.
- The profit per craft and the profit per stack have the same font size.
### Disenchant panel
- New "Arcane Salvager Check" box in the footer. When it is on, Disenchant works only while you have the Arcane
  Salvager's boost (Boosted Disenchanting); without it the button is off and its tooltip says so. Off by default.
- The Disenchant button has no tooltip in any other case; the footer says why it is off.
### Scan
- Buy and Buy Top stay on while Play scans. After a click Buy Top shows "..." once and comes back once, when your
  purchase is done: no more flicker. A click in the very moment the scan talks to the auction house buys nothing;
  the chat says so and the next click buys.
- Clicking a gear's row (or the gear above Buy Top) stops the auto scan and searches that gear again. Play continues.
- While Play runs, the status says how many auctions are ready to buy. The status is now at the left of the footer.
- Play shows only on the Gear tab.
- Buy Top has no tooltip any more; hover the gear above it for its numbers.
- The Materials tab looks like the Materials window: "?" at the right of its filter row, Scan owned and Scan
  materials at the bottom right.
### Ledger
- Ledger, Sales: the footer shows "Waiting" with the gold sold and not collected yet.
- No "?" in Time left any more: a sale shows its countdown, "in the mail", "collected" (kept 12 hours) or
  "collected unseen". Sales whose mail was taken without the addon seeing it are marked collected the next time
  you open the mailbox.
- Sold and History: group by item (the default) or by date (year, month, day, each opens and closes); the totals are
  the first row. New column order: Material, Sold, Time left, Cost, Price total, Price each, Profit total, Profit each.
- History: a search box and Show and Period filters.
- Competition (Ledger and Reports): no Unknown seller; the totals are the first row; the Reports' summary can be
  resized with its bar.
### Reports
- Reports has an Accuracy tab (it was in the Ledger): per item level band, the average price paid, the disenchant
  value, loss and profit expected when you bought, against what the disenchants really made, each as the average of
  one piece of gear, with the difference in percent. Its averages were sums of the band's pieces before.
  A "Salvager" check box leaves out the disenchants with the Arcane Salvager's bonus when unticked.
- No "Bought under a pricing fault" section any more: those purchases count like all others.
- The Camp tab is gone.
- The Gold statement shows each total in its section's title row; every section opens and closes.
- All gold changes are grouped by year, month and day, each with its sum, and open and close.
- The totals of Gear, Materials, Competition and Accuracy are the first row.

## Salvager 0.4.16

A /reload is enough for this update.

- The Materials and Arcane Salvager tabs show every row when you first open them, not one row until you scroll.
- No red text on Buy while your purchase is still going through; Buy Top shows "..." until it is done, and the next
  click buys.
- The Disenchant panel shows your items again, not "Backpack, slot X"; an item with one piece is a single row, and
  only items with two or more pieces have a heading that opens and closes.
- No tooltip on the Disenchant button.
- The Sell tab's "Better: combine..." hint is no longer cut.
- A column a table has no room for says in its column menu that the window is too narrow (it said the window
  was as wide as the screen, also at the window's smallest size).

## Salvager 0.4.15

A /reload is enough for this update.

### Materials and Arcane Salvager
- Materials rows have a Sell button: it opens the Sell tab, and it is off when you hold none of that material (the
  reason is on its hover). It follows your bags.
- Arcane Salvager rows have a Buy button: it opens the Buy tab. The Runed Golden Rod row is gone.
- The "Units within 5%" and "Units within 10%" columns are gone (the Breakdown window keeps its line).

### Buy tab
- No Seller column. The quantity starts at 1.

### Disenchant panel
- Your pieces are grouped by name, under headings that open and close (remembered), each with its count, Paid, Avg
  value and Avg profit.
- The Results totals are the first row, fixed under the titles.

### Pop-out
- The Gear tab stays in the main window: it never pops out. A Gear pop-out that was open goes back.

### Fixes
- Texts that were cut and a gap that was too wide in the game (the Materials window, the Gear list, the Arcane
  Salvager statement): the game reports a window's width one frame late, and Salvager now reads it from its anchors.

## Salvager 0.4.14

Restart the game after this update (a /reload does not load the new file).

### Sell tab
- Duration is a row of radio buttons, as in the game's auction house.
- A material that nobody else lists starts at a known price: the last price seen, Salvager's price for it, or your
  break-even plus the 5 % cut, with where it comes from. With none known, the boxes are empty and Post says "Set a
  price". Break-even works whenever your break-even is known, and Post works as soon as a price is typed.
- The "Price each" title of the price table is no longer cut.

### Requests
- Far fewer reads of your auctions while you post: one after each post, and one after a run of sales, never more
  than one at a time. Your last posting session asked 51 times for 8 posts.

## Salvager 0.4.13

A /reload is enough for this update.

- New option on the Scanning tab: how long Live waits on the deals it found before it looks again (10 to 120
  seconds, 30 by default).
- A table row's button that is off now says why when you point at it (the Materials "..." while its price loads).
- Dropdown lists always open inside their window.
- Table cells no longer take the colour of the text that was there before.
- The Log's load line reads as a sentence.

## Salvager 0.4.12

A /reload is enough for this update.

### Pop-out
- Every tab of every window can pop out into a window of its own: click the icon next to the X. Click the dimmed tab,
  the X or the icon to put it back. Several can be out at once; they stay out after a /reload, with the same filters,
  sort and scroll.
- Each tab keeps its scroll when you switch tabs and come back.
- Filter labels end with a colon ("Period:").

### Numbers and colours
- Gold, silver and copper always show two digits after a larger coin ("8g 08s"), also on the charts and in the Ledger
  footer.
- Every profit shows its + or -, in green or red; a 0 is plain.
- Gear Details: Avg return in green or red, the buyout in red, Loss chance plain, the room under your limit signed,
  each auction's state first. The deal and its total stay in view when the window is small, and no title is cut.
- Odds: rates from few disenchants are grey with "*"; the facts on the headings are easier to read and name the
  disenchants with the Salvager.
- Ledger: SV - DV matches the numbers shown; countdowns are white; in Accuracy the totals line is at the bottom.

### Fixes
- Long tables no longer cut rows past the 400th.
- A help box no longer opens past the edge of a narrow window.
- Charts: the picked material's row is in view when you open the window; an empty chart no longer keeps old labels;
  titles "Price change" and "Value change".
- Reports: a click on a column title fits the window again.
- Disenchant panel: no "0 left"; closing the main window no longer stops the panel from opening for the next batch.

## Salvager 0.4.11

A /reload is enough for this update.

### Buying
- Buy Top and the Buy buttons come on again during scans, and one click buys. Since 0.4.8 they stayed off for a
  whole Live round or gear check.
- While the list holds a deal you can buy, the scan waits half a second each time the auction house is ready, so you
  have time to click. With deals in the list, scans are a little slower; without, the pace is the same.
- After each Live look, the Buy Top deal is searched again first, so it is current when you click.

### Scanning
- Play's Gear list no longer grows past Show top. The other rows are hidden, and a higher Show top shows them again.
- A click on Scan once: Both or Gear while a scan runs is no longer lost: it starts when the scan ends, and the chat
  says so.

### Fixes
- The Auction window's Buy tab: a long "Price now" line wraps instead of being cut.
- The Ledger's Purchases view: the Show list opens inside the window.

### Tests
- New test runs play the addon like a player, and a random player clicks everything, before every release.

## Salvager 0.4.10

Restart the game after this update (a /reload does not load the new file).

### Requests
- Buy, Post and Cancel now go through the same gate as the scans: sent in your click when the auction house is
  ready; when it is not, the button says why. A click is never held to send later.
- Every auction house request of the addon now goes through this one gate.

### Materials
- Two new columns, "Units within 5%" and "Units within 10%": how many units other sellers list at most 5 % and 10 %
  over the cheapest, from the last scan. Grey with "*" when the scan is over a day old or has few price lines. The
  Breakdown window shows the same under its last scan.
- Prices show one mark: "*" the last price seen, "~" from the other essence form or TSM's check, grey "TSM" for a
  price filled in from TSM, with its age.
- Profit has its "+". Ages are white, orange only when the price is old, grey when not known. A price is never red.
- The scan buttons and the AH button say why they are off.
- The Breakdown window has one value per cell: Disenchants, Results, Gear profit.

### Salvager Auction window
- The Sell tab says how old its lowest listing and its price lines are when the auction house was not searched just
  now. Undercut lowest and Break-even are off, with the reason, when there is nothing to set.
- The Buy tab names its two averages apart and shows your own units in their own column. Its explanation is behind
  the "?", and the window is no taller than it needs.

## Salvager 0.4.9

Restart the game after this update (a /reload does not load the new file).

### Options
- The Options are in tabs now: Scanning, Buying, Disenchant, Windows, Data. One setting per row, with a short grey
  line under it that says what it does.
- The line "Disenchant trading: ..." at the top of the Options is gone, also in the game's AddOns panel.
- Sliders for the log lines kept and the days of full records kept, up to Unlimited, with the saved size now and at
  your setting, and a warning when it gets large. Unmatched purchases still go after 30 days.
- TSM settings on the Scanning tab: check and fill material prices with TSM, and which TSM prices to use. They are
  off when TradeSkillMaster is not loaded.
- "Restore backup" and "Clear history" are on rows of their own, apart from each other. A setting that is off says
  why on hover.

## Salvager 0.4.8

Restart the game after this update (a /reload does not load the new file).

### Scanning and buying
- Every scan request now goes through one gate, the way TradeSkillMaster and ForeverForge Auction do it: one request
  at a time, sent only when the auction house is ready. A request with no answer is asked again; a late answer is
  used.
- No more warnings such as "no first page ... sending the browse again" for a request that was asked again. A look
  the auction house never answers is "no listings, skipped this round" in the log.
- While the deals of the last round wait in the Gear list, the Live scan sends no new looks, for 30 seconds or until
  you bought them. The status line says it: "Live: 12 deals waiting, next look in 24 s". This depends only on the
  deals waiting, never on where your mouse is.
- No search goes out any more when the mouse is over a row or Buy Top (that flooded the auction house). One click
  buys a deal whose search is current; a deal with an older search is searched first, then bought.
- A Live round never sits for 40 seconds: a look with no answer ends in under 7 seconds and the round goes on.
- With TradeSkillMaster installed, the Live scan searches gear that TSM values far over its buy limit after the
  other gear, and never leaves it out.
- Purchases, posts and the material scans move to the same gate in a later version.
- Your first Play session's log will be read to confirm that no request is dropped.

## Salvager 0.4.7

Restart the game after this update (a /reload does not load the new files).

### Salvager Auction window
- The Post window is now the Sell tab of a new window, Salvager Auction. Its Buy tab buys the cheapest units of an
  item in one click, from the price lines of the last scan: set the quantity (or click a price line), then "Buy
  cheapest N" with the total cost. Buy is off, with the reason on hover, while the auction house is busy or another
  purchase is on its way.
- The window stays open when you leave the auction house; its buttons are off there, with the reason.
- Materials rows and Arcane Salvager rows have an AH button. It opens the Auction window on Sell when you hold some,
  else on Buy. It replaces the Post button. The Runed Golden Rod has none: it cannot be bought or sold.

### Material window (Breakdown)
- At its top, the last auction house scan of the material: seller, price each, units, and units up to that price,
  with the age of the scan. "Scan <material>" in the footer reads it again at the auction house; "Auction" opens the
  Auction window for it.

### Books
- Crafting an Arcane Salvager takes its Vision Dust and Lesser Nether Essence out of your stock at their cost. The
  Reports books check shows it, and the materials you bought.

## Salvager 0.4.6

A /reload is enough for this update.

### Gear list
- A change of the filters (min profit, min return, max price, bands, qualities, gear type, the Arcane Salvager box,
  buy limits) no longer deletes deals: it hides the ones over the new limits. Loosen the filter again and they come
  back at once, if no scan came since their search; otherwise their gear is searched first and they come back then.
  Before, min return 0 %, then 20 %, then 15 % left the list empty.
- A filter change starts a Live round at once, and that round searches first the gear the new filter lets through.
- A hidden deal can never be bought: no Buy button, Buy Top or Gear Details buys it.

### Not in this version yet
- The dropped requests, the "no first page ... sending the browse again" lines and the stalled Live rounds are not
  fixed here. They are fixed by the new request layer, which is in work.

## Salvager 0.4.5

Restart the game after this update (a /reload does not load the new file).

### Prices
- Materials with few listings are no longer priced too high. When fewer than 20 units are listed, the price is at
  most the median of the last day. Large Glimmering Shard and Small Radiant Shard were priced about twice too high.
- With TradeSkillMaster installed, Salvager checks its material prices against TSM's. A price far over TSM's market
  value uses TSM's value and shows "~". A price that is missing or older than a day uses TSM's lowest value and
  shows "TSM" with its age. Without TSM nothing changes.
- For now the marks show in the item tooltip. The Materials table and two Options settings for it come in a later
  version.

## Salvager 0.4.4

Restart the game after this update (a /reload does not load the new files).

### Ledger
- The Sales tables say whether a number is for one unit or for the whole row: Price each, Price total, Profit
  total, and a new column, Profit each.
- Accuracy has a new column, SV/EV %, next to AP/EP %: what the materials sold for against their average value. A
  small error in value can be a big error in profit; now you see both.
- Gear bought while the scan priced it wrongly (the two Red Mageweave Headbands that were valued as Rare) is in its
  own section in Accuracy, "Bought under a pricing fault", and is left out of the other numbers.

### Reports
- New tab, Camp: how many pieces of gear and how much gold your next Arcane Salvager camp can take, band by band,
  the best average profit per bag slot first, and what limits the camp (Salvagers, bag slots, gold, time or the
  gear on offer).

## Salvager 0.4.3

Restart the game after this update (a /reload does not load the new file).

### Arcane Salvager
- New main window tab, Arcane Salvager: the prices, their age and the best hours for the Blueprint, the Arcane
  Salvager, Vision Dust and Lesser Nether Essence; what one craft costs; whether it is cheaper to craft or to buy,
  and by how much; the profit of crafting and selling one, and a stack of 20; how many crafts pay back the
  Blueprint when you do not know the recipe yet. A Scan button reads these prices at the auction house.

### Materials
- Two new columns in the Materials tab and the Materials window, Highest at and Lowest at: the three hours of the
  day when a material's price is highest (sell then) and lowest (buy then), from the last 14 days. With too little
  data the cell says "few data" or "no clear time" in grey. Hover a time to see how far it is from the day's average.

### Fixes
- Clicking a row in Charts or in the Disenchant panel no longer re-sorts the list.

## Salvager 0.4.2

### Macros
- The two macros, Salvager Buy and Salvager DE, have their icons now, so you can drag them from `/macro` to your
  bars. 0.4.1 made them without an icon.
- The macros you already have are repaired when you log in: a macro that still has Salvager's text and no icon gets
  its icon. A macro whose text you changed is never touched.
- Options, "Create the macros again", repairs the icons too.

## Salvager 0.4.1

### Buying
- Play runs a live scan: short rounds that look only at the cheapest listings of each quality, gear type and item
  level band, search only the gear that is new, cheaper or more since its last search, and make the top three deals
  current again. Between rounds the scan rests (8 seconds by default, Options), so the auction house is free when you
  click Buy, and a Buy click goes through at once. Nothing is sent for 3 seconds after a Buy click, so a buying
  streak keeps the auction house.
- The status line says what the live scan does: "Live: 18 targets, round 2.1 s, next in 6 s".
- If the auction house does not return the listings in price order, Play falls back to the full rounds (every page)
  for the rest of the session and says so. Scan once: Gear always reads every page.
- The log has one line per round and per purchase (time from click to answer), so the timing can be checked.

### Disenchant panel
- The panel opens by itself only once, when a batch of gear you bought arrives in your bags, not again for each
  piece you take from the mail. Close it and it stays closed until that batch is done, also after a /reload.
- A new option, "Open the Disenchant panel when bought gear arrives in your bags" (on by default). The mini panel
  and `/salv disenchant` open it any time.

### Log
- Every line has a level (ERROR, WARN, INFO, DEBUG) and a category (scan, search, buy, mail, disenchant, post,
  ledger, gold and more). The Log window shows Time, Level, Category and Message, with Search, Level and Category
  filters; point at a line for its details. Your old lines are kept and converted.
- `/salv log export` writes the whole log as text to the saved data (after /reload), for bug reports.
- Lua errors of the addon are logged as errors with where they happened.

### Other
- Groundwork for Arcane Salvager crafting and material buying (not visible yet).

## Salvager 0.4.0

The biggest update since 0.3.113: a new forecast, honest books, and a new interface.

### Buying
- Profit as a range: every deal shows its pessimistic, average and optimistic profit from real, whole-unit results
  (one disenchant gives 1 or 2 crystals, never 1.5). Hover the profit to see every possible result and its chance.
- Every average is labelled as an average. Rules that were never measured on Forever (for example Epic 61+) are
  marked, and their buy limit uses the pessimistic value.
- The forecast learns from your own disenchants, per band, and learns the Arcane Salvager bonus from all of them;
  recent results count more, so a game change shows within weeks.
- Unusually high returns (50%+ by default) are highlighted as a warning.
- Purchases during a scan: a click is never lost in silence; Buy Top keeps buying one auction per click.

### Books and reports
- Material costs are shared per band, so every material's cost, break-even and profit is faithful.
- Every purchase is kept until you disenchant it: older versions kept only the last 50 purchases of one item, so
  in a big batch the rest were disenchanted at no cost and the profit looked higher than it was. At the first load
  of 0.4.0 those purchases are rebuilt once from the auction house record (after a backup, with a line in the Log),
  and the costs and profits that follow are booked again. When a list of records is full, the Log now says so.
- Your history is kept: records older than 30 days are rolled up per day instead of dropped, so the Reports, the
  Accuracy, the Odds and the forecast keep everything they learned, and the saved file stays small.
- A books check at the end of the gold statement: what you paid, plus stock from before your records, equals what
  your sales and your stock cost, to the copper. The cost sharing of 0.3.120, which could book a few silver too much
  on stock from before your records, is repaired once.
- Reports: a gold statement per session or period (trading profit, stock change, a check against your gold),
  Gear (Bands, History), Materials, Competition (who undercuts you and what it cost you) and Odds.
- Ledger: purchases grouped by day and status, Mail and Pending (from the mailbox to the last post), Accuracy with
  labelled averages.
- Times in local or server time (Options).

### Windows
- One order everywhere: tabs, subtabs, a filter row, the content, a footer; real game tabs and dropdowns.
- A mini panel, always on (Shift + click the minimap button to hide or show it), with a button for every window;
  the main window's footer keeps only the status, gold, bags, Play and Buy Top, and its options are a gear icon in
  the title bar. A Disenchant panel with a one-key disenchant button and a filter in Options.
- Two macros made for you: Salvager Buy (Buy Top) and Salvager DE (the Disenchant button), for your bars or keys.
- The Arcane Salvager bonus is a check box in the Scan settings (was Options' Auto/On/Off; your choice carries over).
- Every column sorts by a click on its title, and remembers it; grouped tables sort inside their groups.
- The Odds cards: Game rates, Your rates and Salvager rates as headed groups (Rate, then quantity), and a facts row
  with Results, Disenchants without/with the Salvager, Weighted (red when too few) and Loss chance; the headings sum
  up their bands.
- The Market window is now Charts (Profit, Materials, Bands, Time of day); the Ledger's Purchases subtabs are Mail
  and Pending.
- No cut text: long status lines wrap, every help shows one point per line, and chart labels stay inside the chart.
- Windows and columns as tight as what they show: every column as wide as its text, the same small gap between
  columns, a window no wider than its widest table or row of controls, narrower again when a table empties. Amounts
  of 1 gold or more show gold and silver in tables (the copper on hover); "few sales" is a grey value with "*".
    Every table spans its window; where a view has two tables, the narrower one's first column takes the room.
- The Gear list shows Loss chance next to the profit range, before Avg return.
- Windows resize smoothly, can be dragged partly off the screen (/salv windows reset), and remember their place.
  Search boxes in Reports and Charts.
- Faster with a long history: a settings change, the Ledger's Pending, Accuracy and purchases, and the
  Disenchant panel redraw several times faster with thousands of records.
