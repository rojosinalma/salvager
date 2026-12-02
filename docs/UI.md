# UI and UX rules

These hold for every window of the addon. A change that breaks one of them is a bug.
The agent cannot see the game: a layout change is unverified until the user confirms it, and the
reply must say so.

## Actions

1. An action the player clicks happens. It is never refused with "wait" or "try again".
   If it cannot run now, it runs as soon as it can, by itself, ahead of background work.
2. Buying comes before everything: a Buy click stops scans and searches at once, until its purchase is answered.
   Where the mouse is never stops a scan. When the game cannot take the purchase in that click (the auction house
   is busy, or a browse made its search stale), nothing is sent into the void: a row's Buy says "Buy now", lit, with
   a chat line, the moment it can, and that click buys. Never a silent wait. Buy never follows the background scan
   (the user, 2026-11-29, SDD 145): every Buy stays on while Play scans; after a click it is off once ("...") until its
   purchase is answered and the auction house is free, then on again once. A click in the moment the scan's request
   holds the auction house sends nothing (the game would lose it): the scan waits at once, Buy says "..." for that
   moment, the chat says to click again. A Buy off while a purchase or a request is on its way (it ends by itself)
   shows no red reason on hover (the user, 2026-11-29); the reason stays with it. Selecting a gear (its row, the gear
   above Buy Top) stops the auto scan and searches it; Play continues.
3. A control that cannot do anything is disabled, with the reason in its tooltip. It does not
   print an error when clicked. A table row's button too (`action.reason`, SDD 142a). One exception (the user,
   2026-11-29): the Disenchant panel's Disenchant has no tooltip but while "Arcane Salvager Buff Protection" finds no boost
   (SDD 144); its other reasons show in the footer.
4. Background work (scans, refreshes) never removes, moves or empties what the player is looking
   at. A list is emptied only by a click that asks for new content.
5. Cancel is the last button of its group. The main action comes before it.
6. Destructive actions ask first, and say what stays.

## Controls

1. A window from top to bottom: title bar and close button (top right); main tabs; the view's subtabs; the view's
   filter row; the content; the footer (totals, status, the window's actions). A view's summary line is with its
   content, under the tabs, never above them.
2. Each kind of control has one look, from one widget, and no other kind uses it: tab (`Widgets.Tab`), subtab
   (`Widgets.Subtab`), dropdown with its arrow (`Widgets.Dropdown`), check box (`Widgets.Check`), slider (`Widgets.Slider`,
   the Options' numbers), radio button (`Widgets.Radio`), action button (the red button, `Widgets.Button`). A tab or a dropdown is never a red button. Rows are made with `Widgets.Bar`.
   Choices (the user, 2026-11-28): a check box is only (a) a row of a dropdown of many choices (Gear, Quality, Bands,
   the Options' Disenchant filter) or (b) a lone on/off setting outside a dropdown ("Only materials with my data",
   "Cautious", "Arcane Salvager", the Options' check boxes). Picking one of several values is a one-choice dropdown
   (`Widgets.Dropdown` with `single`; every list opens inside its window, leftwards from the field's right end where
   the right has no room, SDD 142b): a plain list, the current value tinted with a gold marker, a click picks it
   and closes the list (Period, Show, Lines, Time, Times shown in, Filter salvager results (all/with/without), Material). The Sell
   tab's Duration is a row of radio buttons as in the game's auction house (`Widgets.Radio`, the user, 2026-11-29).
   Never a row of check boxes where one is on, never an on/off setting as a dropdown of two. A spec opens every
   dropdown and checks both.
3. A row of tabs or subtabs holds tabs only: no filter, no action, no readout.
4. A filter is in the filter row directly above the content it filters. Never next to a tab.
5. A filter has a label at its left that says what it filters ("Period:"), and shows its value in full (a dropdown is as wide as its widest value). "All" is the first
   option. A filter that hides rows shows it and clears in one click. A check box has its label at its right; one
   exception, a settings form (Controls 16): there its name is in the column of names at its left, as every
   setting's, so all names line up in one column and all controls in the next (the game's own settings do the same).
   A check box that is off keeps its box, greyed, with the reason on hover.
6. Filter row order: search, filters, then the table's actions at the right end.
   A search is one widget (`Widgets.Search`): a text box with an X at its right end that clears it in one click,
   Escape clears it too; it narrows the rows live, in any case, by the view's first column (its names); each view
   keeps its own text; a search that finds nothing says "Nothing matches <text>". A statement has no search.
7. Status (bag space, gold, progress) is in the footer. The window's main action is at the bottom right. A
   destructive action stands apart from the frequent ones and is never the default.
8. Tabs separate different content. A choice that only narrows or re-sorts the same content is a filter.
9. The selected tab shows it in two ways (shape and text color). Tab titles are nouns, one or two words; six at most.
   The Options have five (the user, 2026-12-01: Scanning, Disenchant, UI, Macros, Data; Buying is in Scanning,
   Windows is named UI).
10. What belongs together is close and aligned; what does not is apart by a clearly larger gap; a group of settings
    sits in its own inset with a heading (the main window's Scan settings), apart from the tabs and the list.
11. Text that cannot be clicked never looks like a control.
12. Text contrast 4.5:1 or more; control edges 3:1; one color means one thing everywhere.
13. Buttons that open other windows are one group, never where they read as tabs. The main window has none (the user,
    2026-11-28): they are on the mini panel, always on (shown or hidden as the player left it: its X, Shift + left
    click on the minimap button), only such buttons, two columns of four (Scan, Ledger, Auctions, Materials;
    Reports, Charts, Log, Options), then one row each across both: Disenchant, Tracker (the user, 2026-12-01, SDD
    165). No Salvager button (the user, 2026-12-01: "Remove it"): the Arcane Salvager tab pops out by the pop-out
    icon in the main window's title bar (Layout 13). Scan opens the
    main window, Auctions the Ledger's Sales on Open
    and sold (its pop-out while Sales is out), Tracker the Tracker window (SDD 150); Limits has no button (the main
    window's Limits tab, /salv limits, SDD 158). The main
    window's Options is a gear icon in its title bar, left of Minimize. The Disenchant panel's title bar has, from
    the close button leftwards, Reset size (off at the default size, with the reason) and a gear icon that opens the
    Options on their Disenchant tab (the user, 2026-12-01; SDD 172).
14. Checked by the specs (rows of tabs hold tabs only; filters under the subtabs; every row fits the smallest width;
    `spec/fit_spec.lua`: no cut text, no overlap in a row, nothing outside its window, at the smallest and the
    default size, SDD 106; the self-check: every text of a window, cut or outside it, logged, SDD 127l; no row's background over its table's border, left, right or bottom, `Widgets.RowsOverEdge` (the user, 2026-12-02: "Some tabes seem to have their rows outside of the table limits"); `spec/tight_spec.lua`: no window or column wider than its content, Tables 2, SDD 120)
    and by `make layout` (a row of tabs with another control; a statement's amounts not at the panel's right edge; a
    tab, subtab or dropdown with the red button's art).
15. Start and stop of one thing is one toggle button: the play arrow while it is off, the stop square while it runs;
    its tooltip says what the click does (the main window's scans, the Ledger's repeated undercut check).
16. Settings (the Options, the user 2026-11-28, SDD 133): in tabs by subject, a heading per group; one row per
    setting: its name at the left (one column of names per tab), its control in the next column (a check box there
    without a text of its own, as in the game's settings), and one grey line under it that says what it does; the
    rest is its help on hover (Words 4). A number is a slider (`Widgets.Slider`: its value in words next to it; the
    right end "Unlimited" or "Never" where none is a choice, the left end "Off"), or a one-choice dropdown; a number
    box only for an exact value (item levels, copper). No line about what the addon is.
17. A time filter (Reports' Period, the Ledger History's and Competition's Period, the Charts' Time) is the date
    picker (`Widgets.DatePicker`, SDD 154): All time first, then This session (since the game client started,
    `ns.SessionStart`, SDD 161; in every picker), then the presets, then a calendar of the month whose days show
    their number of entries (sessions, scans) in gold. One entry: a click picks the whole day; more: their list opens
    at the right ("Whole day" first). "Range (from - to)": two clicks. A picked day, scan or range is only that time.
    The calendar's month heading and weekday initials are the one exception to Data 3's "no month name, no weekday".
18. Min disenchants (SDD 171, the user 2026-12-01): one number for every window, in the filter row of every table of
    gear, bands or materials (`ns.MinDeBox`): the rows with at least that many of your disenchants show (the raw
    count the row shows, in the view's Period and filters), "N hidden" in orange next to the box, grey "All" while
    it is off (empty or 0, the default); the X or Escape clears it. Totals and headings sum only the rows shown and
    say so ("Total shown", the hover). Gear Details and the item tooltips only mark in grey ("(<N)"). The main
    window has neither, on every tab (the user, 2026-12-02: "The main window doesnt get affected by the min disenchants
    filter, remove it from every tab there"): Scan, Materials (and its pop-out "Salvager – Materials"), Arcane
    Salvager, Limits.

## Tables

1. One value per cell. A number and its percentage, or a rate and a quantity, are two columns. One exception (the
   user, 2026-11-27): the Scan List's profit is one range cell, pessimistic, average and optimistic on three lines, one
   value per line, no " - " (the user, 2026-11-30; every range alike: Bands Breakdown, Ledger Purchases). The Disenchant panel's
   Expected profit is the three on one line, "low / avg / high", a grey " / " between them (the user, 2026-12-01:
   "make the column for expected profit be just one line with all three ranges"; SDD 173), and its In your bags has
   one row per piece, never grouped ("Dont group items in the disenchant window").
   Where the three are equal (one possible outcome: one material, one quantity, as Rare gear's one shard) the cell is
   that value alone, on one line, its row one line high (the user, 2026-11-30: "Items that can only give one material
   as a result of a disenchant don't need a range"; `ns.StackText`); one material in a varying count (1-2 dust) keeps
   its range (title "Expected
   profit" with "EP: low - avg - high" on a grey line under it, Tables 12; its help in full), each part green or red by its
   sign; the column sorts by the average, and the cell's hover lists every outcome. A range is never a single number in
   disguise: its parts are real outcomes and the average, each named. A low or high that is due and was not saved (a
   purchase from before 0.4.0 has no range) is a grey "-" on its line, the average between them: no estimate stands
   in, and the row keeps its three lines (the user, 2026-12-02: "show dashes to keep row height consistancy", "Dont
   estimate"; SDD 180). A row of several pieces makes its low and high from the pieces that have a range, and its
   hover says how many ("N of M pieces had a saved range").
2. Tight, measured, never a constant (the user, 2026-11-28; SDD 120). A column is as wide as the widest text it shows
   now: its title (with its sort arrow) and its rows (on show and in the data), plus 2 px; an empty table is as wide as
   its titles (or its note, Tables 6). Only a live column (a countdown, an age) keeps the width of its widest possible
   value (`sample`), and only while it has rows; nothing else uses an extreme sample. One exception (the user, 2026-12-01:
   "The scan tab should not resize when the scan is running, calculate column width to make it so"): the main window's
   Scan List. Each of its columns is as wide as the widest text it can hold (`UI.DealSamples`, measured: prices and
   profits to 9999g 99s 99c, returns to +9999%, a long gear name with its count), with rows and with none, so the tab
   has one width before, during and after a scan; a longer name ends with "..." (in full on hover), a wider number
   still makes room. The texts of two columns next to
   each other are 16 px apart (± 2), whatever their justification. A window is as wide as its widest row of content
   needs now: the shown table's columns, or a row of its controls (filter row, footer, the main window's settings), or
   a heading, if wider; its smallest width is what its controls need, measured. No spare width: a table alone in its
   view lets its first column take only a remainder of a few pixels, or the width the controls force, so the last
   column ends at the table's right edge (in a stack of cards, at the cards' right edge, the columns lined up). Every
   table spans its window (the user, 2026-11-28: "No inset table should be shorter than the total size of the window
   where it is"; SDD 127e, it replaced SDD 123's rule): two or more tables in a view are each as wide as the window's
   content, the same margins as its other rows; the narrower one's first column (its row label) takes its spare room,
   the only gap allowed over the normal one.
   A statement keeps the window's width (its amounts end at the right edge, Statements 2). A text is measured in the font it is
   drawn in (titles, cells, a total's larger font), by a font string of that very font object, so the widths the
   tables get are the ones the client draws. In numbers: no window wider than its
   content needs + 8 px, no gap over 16 + 2 px (the self-check logs over 16 + 4; rows not on show count as measured,
   so a gap is a hole only where no row of the data fills it). No text is cut (the user, 2026-11-28): only a table's
   first cell may end with "...", and it shows in full on hover; a text that can grow wraps or its row makes room. A tab change gives the window the new view's width (narrower too); a window
   shrinks when its table empties. One exception, the Disenchant panel (the user, 2026-12-01: "should also not resize
   after every disenchant, calculate column width to make it so"; SDD 172): its columns are as wide as the widest value
   they hold or can still hold in the batch, calculated when it opens, so its width stays over every disenchant, the
   last one too; a width the player set with the corner (wider or narrower than its content) stays until Reset size.
   A column is never left out silently: where the screen (or a window the player made
   narrower) is too narrow, the column chooser (⋮) shows it unticked with the reason on hover, and its own tooltip
   names the ones left out (no note at the titles: it took room, the user 2026-11-28). Money shows in full everywhere: gold, silver and copper (SDD 162); a value that
   rests on few results or sales is grey with "*", the column's help and the row's hover say what it means.
   A material price has one mark before it, and its hover says what it means (SDD 139a, 166): "*" the last price seen
   (the last scan found none), "~" from the other essence form (3 lesser = 1 greater), "^" held at its calculated
   ceiling, "m" a thin market's median (values audit 21, 2026-12-02). The mark is the one of
   `ns.PriceMark` in every table (Materials tab and window, Arcane Salvager tab, Materials Breakdown, Charts; an EDV
   now: "?" when a material has no price, else its materials' first mark); a line that names the price's source says
   it with `ns.PriceSource` (the Auction window's Buy, the Breakdown's heading); an age is the age of the price
   shown, and "Cheapest at" is a grey "-" when the price is not from the material's own scan; a statement line that uses such a
   price says it in its label ("at the price now (from the other essence form)"), its amount has no mark. A price is
   no signed number: white, never red (the Profit next to it is red with its "-"); an age is white, orange only when
   older than twice the rescan setting, grey "-" when not known. Every cell carries its own colour code (SDD 139c): a
   plain one gets white where every table draws it (SDD 142c).
   Three gates hold this, and the numbers are ratcheted (they may only get better, `spec/ratchet.json`, `make
   ratchet`): `spec/tight_spec.lua` (typical data, every window, view and size, in `make check`, the addon's own
   self-check silent too; `spec/textwidth_spec.lua`: the stand-in and the width authority against widths the client
   measured, per font); `make sim-check` (the game's fonts in wow-ui-sim, before `make install`, the self-check's Log
   lines count as problems); `make layout` (the client's dump, and the addon's own self-check lines in the Log:
   "layout: <window>/<view> wider than its content by N px", "column gaps over 16 px: ...", "measured N px, drawn M
   px: ...").
3. A table with sections is one inset per section, or a heading row per section with its own
   totals. A value that is the same for every row of a section goes in the heading, not in the rows.
4. Rows the player acts on first come first (open before sold, newest before oldest).
5. A marker that belongs to a row (your price, your break-even) is on that row, not on a line
   next to it.
6. An empty table says why it is empty and what fills it, in full: the note spans the row, never cut.
7. Money has coin icons, centred as every value (Tables 8). An unusually high average return (Options, Scanning, Appearance, "Highlight returns from",
   default 50) tints the Gear row orange with "!" after its buyout and its reason on hover (orange: a warning, as
   everywhere). Every signed number (gold, a profit, a forecast, a gap from a forecast,
   a percent change) is green when it is good (a gain, more than planned) and red when it is bad, with its + or -
   (the user, 2026-11-26: grey forecasts read as "nothing there"). Grey is only for what is not known, rests on
   too few samples, or is a note. Color is never the only signal: the sign or a word says it too.
8. One justification rule for any table (the user, 2026-11-29, SDD 153, and 2026-12-01, SDD 168: "Make the first
   column in any table be left aligned including its title, every other column and title is centered"): the first
   column (the row's name) is left-aligned, its title too; every other column is centred, its title and its cells,
   whatever they hold (numbers, money, percentages, times, dates, names, running text). One place decides it,
   `Widgets.ColumnJustify(i)`; no column and no kind of table sets its own: a statement's amounts and the Log's
   Message are centred too (until 0.4.49 they were flush right and left). A new table gets the rule by being a
   `Widgets.List`, a `Widgets.CardList` or the main window's table.
9. The numbers of a column have the same decimals and unit. Money is always complete, every coin from the largest one
   down (`2g 07s 29c`, `5s 00c`, `7c`; never rounded to the silver: SDD 162). Silver and copper show two digits after a larger coin,
   so the amounts of a column read alike. A percentage keeps its "%".
10. Every column that can be sorted is sorted by a click on its title (the user, 2026-11-28), a second click reverses
    it; one sort arrow, on the sorted column (counted in its width). The sort is remembered per table. It sorts by the
    value, never the text (money in copper, percents as numbers, times in order; unknown last both ways; ties keep the
    order before); grouped tables sort inside each group, headings and totals stay in place, totals last. Not
    sortable: a statement, a column of controls or buttons, a list whose order is its meaning (the Post and Stand
    price ladders). The Scan List's profit range sorts by its average. One implementation: `Widgets.SortRows`.
11. Rows are told apart by space and a highlight under the pointer, faint stripes in wide tables. No grid.
12. The titles stay in view when the table scrolls. Rows have one height (one line), but a row with a range (three
    lines, Tables 1; one line where its three values are equal) or a wrapped Log message (Tables 18) is as tall as its lines. Every cell is centred vertically in its
    row, in every table and every row, totals and headings too (the user, 2026-11-30: "center lines in rows vertically
    too. The vertical align applies to any row."). One title rule, measured, in every table (the user, 2026-11-30, SDD
    159; `Widgets.TitleLayout`): a title that fits its column's widest value is one line, "Name (ABBR)"; a title wider
    than its values wraps its full name to their width (word wrap, up to 3 lines, never inside a word), and its
    abbreviation goes on a grey line under it (`Widgets.SUB_FONT`). A range's parts join it there: "EP: low - avg -
    high" (`col.sub`). The first column and a statement's titles never wrap. A column is as wide as the widest of its
    values, its title's widest line or word and its grey line, plus the pad; the title band is as tall as the tallest
    title on show (every title's last line at one height); no line is cut.
13. A totals row is the first row, right under the titles, fixed while the rows scroll, with a line under it across
    the whole table, its first column too (`row.pinned`, `rule = "under"`, bold; SDD 153); it does not sort (the user, 2026-11-29: "totals rows are always the first
    row"; the Disenchant panel's Results first). A table whose headings carry the totals (a statement, a grouped
    table) needs no totals row for them; every heading with totals opens and closes (Tables 15).
14. A column computed from others is at their right. While a table loads it says so, not "nothing".
15. A group heading opens and closes; its arrow shows the state; the state is remembered. The arrow is at the left
    of the heading and points right while closed, down while open (`Widgets.GroupArrow`); the whole heading row is
    the click target, with the hover highlight; a closed heading keeps its totals. One implementation for every table
    with groupings: `ns.HeadingToggle`, `ns.GroupedRows` with `ns.GroupState(<table>)` (saved data). A table with its
    totals in its title band opens and closes by that band the same way (`list.titleOpen`, the Arcane Salvager tab's
    insets); closed, it is its title band alone. Every table with such headings has one Collapse all / Expand all:
    a small + / - icon in its title row (the user, 2026-12-02: "Move the expand/collapse as a small icon (+ or -) in
    every window that has an expand/collapse button to the left of the first column title. Leftmost aligned. It
    should align with the top most expand/collapse marker without it being another column on its own"; SDD 149e,
    `Widgets.GroupAllButton`, `list:SetGroupAll`): at the left end of the first column's title cell, before its title,
    centred on the x of the topmost heading's arrow; where that arrow is in the same band (a title band that opens
    and closes, the first Odds card) it comes first and the arrow one step right of it. "-" while any heading is
    open (Collapse all), else "+" (Expand all); its tooltip says what the click does; shown only while the table has
    a heading that opens and closes. It closes or opens every heading, the ones that start closed and the ones under
    a closed one too; a click on one heading afterwards still flips it alone. The Arcane Salvager tab has one for
    both insets, in Craft Cost's title band. No filter row or title line holds it.
16. Every list of materials is in one order (the user, 2026-12-02: "Tables that list materials should start sorted by
    the material difficulty (respective to their item level band), clicking the material column sorts them by name,
    the third click restores the sorting"; "Just sort, no groups"): by the item level band a material first comes
    from (Data.GREEN, BLUE, PURPLE), then inside a band dust, lesser essence, greater essence, small shard, large
    shard, crystal; one flat list, no headings (Strange Dust, Lesser Magic Essence, Greater Magic Essence, Small
    Glimmering Shard, Lesser Astral Essence, Soul Dust ...): `Data.MATERIAL_ORDER`, `Data.SortMaterials`. Every table
    of materials starts in it (the Odds' cards too). A click on the Material column's title sorts by name (A to Z),
    the second the other way round, the third brings that order back (`Widgets.MaterialColumn`, `Widgets.SortClick`;
    its title's hover says so); a click on another column re-sorts as Tables 10.
17. A stack of small tables of the same kind (the Disenchant Odds' bands) sets two next to each other where both fit, each half
    the width, else one per row; a heading row stays across the whole width. Their columns line up in every card.
    Groups of columns (the Disenchant Odds: Game rates, Your rates, Salvager rates) have a line before them and a heading row
    over their titles, each heading centred over its group, the group as wide as its heading needs. A line under the
    column titles of every card sets them apart from the rows (the user, 2026-11-29, SDD 153). A heading card of
    the stack (Armor, Uncommon) is its dark strip alone: no line around it and none under it (the user, 2026-12-01:
    "Remove the border surrounding the group headers in disenchant odds"; `Widgets.SetEdges`); a band's card keeps
    its border.
18. The Log window (SDD 129f): Time | Level | Category | Message, oldest first, a heading row per day. The level's
    word in its color (ERROR red, WARN orange, INFO white, DEBUG grey; the message in that color but for INFO).
    Filters: Search (the message), Level (the least level shown, a one-choice list, Info and up at first),
    Category (tick or untick each, at least one stays). The message is the last column, as wide as the room the
    other three leave; a longer message wraps onto more lines at that width, never cut, and its row is as tall as
    its lines (the user, 2026-11-30: "Add word wrap to the log to whatever its size is"; SDD 156). The wrap follows
    the window's width while the player resizes it. Time, Level and Category stay one line, level with the
    message's first line. The last row is whole at the bottom; the list follows the last line unless the player
    scrolled up, and a resize keeps the row he looked at. The hover shows the level, category and time, the whole
    message and its data, one field per line. The Message is centred as every column but the first (Tables 8). Its smallest
    width is its filter row's, measured. A message is one short sentence in the player's words: names, never IDs
    (the IDs are in its data).
19. The main window's Arcane Salvager tab (SDD 131c): the items' table (Item | Price now | Age of the price | Highest
    at | Lowest at; the four items the auction house sells, no Runed Golden Rod: the user, 2026-11-29) as tall as its
    rows, the statement of one craft under it in two insets (the user, 2026-11-29): Craft Cost as tall as its rows,
    Craft Profit taking the rest of the height (the window is at least as tall as both on this tab). Each inset's
    title band is its section: its name, and its total in the amount column's title; the band opens and closes it
    (Tables 15); what, for whom and at which time is on its hover. No total row repeats it; the profit per craft (the
    title) and per stack (a row) are the same font size. Its Scan at the right end of the tab's filter row, off away
    from the auction house and while a material scan runs, with the reason. A value from the stock's average cost says
    "Avg" in its label. The profit per stack and the crafts to pay the Blueprint back take the stock's average cost
    only for the units the stock holds and the price now for the rest; their labels say how many units come from the
    stock ("6 of 60 from your stock"), their hovers how many of each reagent.
20. Highest at / Lowest at (Materials tab and window, Arcane Salvager tab): the window's hours ("18:00-21:00") on the
    Times option's clock, sorted by the start hour, grey "few data" or "no clear time" (sorted last); only 3 hours
    with 8 prices on 3 days or more of their own can be the window (SDD 184); the row's hover says how much higher or
    lower than the day's average, on how many prices and days in the window, then in the 14 days; the titles' help
    names the clock. Charts > Time of day: an hour with fewer than 3 prices is no lowest or highest hour; each hour's
    count of prices is a bar, on the hover.
21. A group heading row is a dark strip (the user, 2026-11-30, "Dim headings"), every level and every table, darker
    than any row under it and lighter than the totals, each level a little lighter (Armor or a year, Uncommon or a
    month, a day). No heading has a line under it or around it (the user, 2026-12-01, SDD 168: "Remove the bottom
    border from group headers, only the title row should have it"): the title row has the line, a thin gold one
    under the column titles of every table (`Widgets.TitleRule`: Widgets.List, Widgets.CardList, the main window's
    table); the totals row keeps its own (Tables 13). Its first cell keeps its colour
    and its arrow; its numbers are grey, so only the rows under it are bright. The rows of a table with headings lie
    on opaque light stripes; the totals row and the title bands (a statement inset's, an Odds band card's) keep their
    look. One place: `Widgets.List` (`Widgets.IsHeading`, `HeadingLevel`), the cards and the main window alike.
    One exception, the main window's Scan tab (the user, 2026-12-01; `plainHeads` on its view): its "Gear xN" headings
    look like its rows, on the light stripes, with no rule and their numbers in their colours; the high-return tint stays.
    A picked row (the Charts' picked one, the Disenchant panel's next piece) has the gold band but is no heading
    (`picked`, not `group`): it sorts with the other rows, and a click on a row never changes their order.
22. Money columns that can be one unit's or a row's say which in the title (the Ledger's Sales: "Price each", "Price
    total", "Actual profit total", "Avg actual profit each"; its Open auctions, not sold yet: "Expected profit total", "Avg
    expected profit each"); "You get" and "Cost total" are the row's, and their help says so. A comparison of
    values sits next to the comparison of profits it explains. No record is set apart as "bought under a pricing fault"
    (the user, 2026-11-29, SDD 147a).

23. A last-scan table (the Materials Breakdown window's last table, the Auction window's Buy tab, SDD 132): Price each
    | Yours | Units | Total units up to here, cheapest first and sortable; the age of the scan in the heading ("Auction
    house  last scan 3 min ago", live). No Seller in either (the user, 2026-11-29: a buyer does not care who sells;
    2026-12-01: "For the auction house table we don't need a column with the seller names"): Price each first (the
    first column: left-aligned, it takes the spare width) and your units in "Yours". Never scanned: "No scan of <material> yet: click Scan <material> at the auction house." Under it in the Breakdown window, the market depth
    of that scan: "Units within 5% 920   Within 10% 1288   of the cheapest 4s 37c" (SDD 139b).
24. Market depth (SDD 139b): a line under the Breakdown window's last-scan table, "Units within 5% 920   Within 10%
    1288   of the cheapest 4s 37c": the other sellers' units at most that much over the cheapest of their listings at
    the last scan; "*" when the scan is older than a day or has fewer than 3 price lines, "N+" when the scan kept only
    its cheapest lines and all are within, "-" with no scan. No columns in the Materials tab or window (the user,
    2026-11-29: "We dont need the units within 5% and units within 10% columns").

25. A chart keeps 12 px of its plot free right of its last moment (SDD 153, the user 2026-11-29): the last point is
    never at the frame's edge, and the mouse finds it without leaving the plot.

26. Rows the player selects for an action (the Ledger's Open auctions, SDD 155): a click selects the row alone (a click
    on the only one selected clears it), Ctrl-click adds or removes it, Shift-click adds every row from the last one
    clicked to it, in the order shown. Selected rows have the picked band (Tables 21), never a column of check boxes;
    the table's title says how many are selected; the action that uses them is off with "Nothing selected" while
    none is, and its tooltip says what it costs. Rows that cannot take the action are not selectable.
27. One left edge for the first column (the user, 2026-11-30, SDD 159): its title, its top-level rows and its totals
    row start at one x, after the icon and the open/close arrow of the top-level rows; a row under a heading (and a
    heading under a heading) is one step (22 px) right of that heading's text, each level one step further (the
    user, 2026-12-02: "Expanded items should always be indented from their parent header. Check everywhere this is
    true."; it replaced "never deeper"): `Widgets.IndentLevels`, and the self-check `Widgets.IndentProblem` logs a
    row that is not right of its heading's text; a table without headings has no indent.
    One place decides it: `Widgets.List` (`list.textX`, `list.titleLead`), the cards and the main window alike.
    One exception (the user, 2026-11-30): in a table grouped by date each level is one step right of its parent
    heading's text (year, month, day, the rows of the day; `row.depth`), and a heading shows only its own part of the
    date: "2026", "Nov", "30" (`Util.DateHeading`); its hover keeps the full date (YYYY-MM-DD).
28. The game's item tooltip shows over an item's name cell only, never over the rest of its row (the user, 2026-11-30:
    "the normal tooltip for items only shows when hovering the item name, not the entire row"). The other cells show
    the row's own lines (its notes, an auction's facts, a bag place) under the name, or nothing; a cell with its own
    tooltip keeps it. The row keeps its highlight and its click over the name. One place: `Widgets.NameArea`
    (Widgets.List, Widgets.CardList and the main window's table).

29. A click on a row opens what the row is about (the user, 2026-12-01: "These windows should open any time we click
    on a piece of material/gear anywhere", SDD 167; one place, `ns.RowClick`): a material's row the Salvager Materials
    Breakdown, a gear's row the Salvager Gear Breakdown, a band range's row (`row.bandRef`; every table grouped by
    `ns.GroupedRows`, the Limits, Gear Details' "Its band") the Salvager Disenchant Odds window of that band alone,
    Armor and Weapons where the row has no gear type. The row's hover says so. A row with a click of its own keeps
    it: a heading opens and closes, the Scan tab's auction opens its Gear Details (the gear's name there opens the
    Gear Breakdown), an open auction is selected, a Charts row picks its series, a day's row of the Charts' Profit opens the Salvager
    Day Details of that day (the user, 2026-12-02; SDD 186): what sold on it, in two subtabs, Materials and Gear (the
    gear the units sold came from, whenever it was bought), each adding up to the day's profit; only real sales
    count, a deposit lost only lowers the profit.
    Both breakdown windows hold three tables in one order: By gear (a material) or By material (a gear), By item
    level band, Auction house; they share the height, two bars move the borders, each keeps its titles and two rows.
30. A table that shows gear has an "Item level" column right after the gear's name, its second column (the user,
    2026-12-01: "Any table showing gear should have an item level column after the gear name"; SDD 169): the Scan
    tab (Gear | Item level | Type ...), the Ledger's Purchases (All purchases, Mail, Pending), the Reports' gear
    tables, the Disenchant panel's bags and results, a material's "By gear" breakdown, the Gear Details' history.
    One definition, `Widgets.ItemLevelColumn(note)`; the level of a record is `ns.GearLevel` (what was recorded with
    it, else its link's, else the one learned for the item; a grey "-" when not known, never a band's bound). A
    heading of several pieces shows theirs when they all have the same, else nothing; a row that is no gear (a
    band, a day, the totals) has none. A table is one of gear when its first column's title is "Gear" (or starts
    with it) or the column says `gear = true`; `Widgets.GearProblem` checks it in the self-check, so a new table
    of gear without the column fails the specs and the sim. A table about one gear whose rows are not gear (the
    Gear Breakdown's auctions, the Gear Details' other auctions) has no name column and is not one.

## Statements

1. The heading says what it is, for which character and for which time. One exception (the user, 2026-11-29, SDD
   152): the Reports' Gold statement and Competition summary have no heading rows: their tab and subtab say what
   they are, the first section heading's hover for which character and which time.
2. Labels at the left; amounts in one column that ends at the right edge of the panel, centred in it as every
   column but the first (Tables 8, the user 2026-12-01). The label column takes the spare width. Faint stripes or a highlight carry the eye across.
3. A section is a heading row with its total in it (bold; no amount where it has no total); its lines are indented
   one step under it; the heading opens and closes, a closed one keeps its total (the user, 2026-11-29, SDD 147f).
   Or a section is an inset of its own (the Arcane Salvager tab, SDD 131f): its title band holds its name and its
   total, its lines indented under it, other lines of that inset not indented.
4. No separate total rows, no "=" lines.
5. One sign rule in the whole statement: "+" comes in, "-" goes out, on every amount. Every total is the sum of the
   lines under its heading.
6. Every line reads without the pointer; the hover says how it is computed.
7. A comparison with another time is a second amount column at the right, with the same rows.

## Words

1. The game's own words: Uncommon, Rare, Epic; Armor, Weapons; disenchant; buyout; auction; item level.
   Never the color names for qualities.
   Gear = what you buy and disenchant (armor, weapons): "gear", "a piece of gear", "the Gear filter". Materials = what a
   disenchant gives (dust, essence, shard). Never "item" for gear ("All gear you bought", not "Every item you
   bought"), never "mats" or "resources" for materials. "Item" stays for a game item in general (a tooltip, a link).
2. Trading terms, the same everywhere (the user, 2026-11-30, SDD 159). "Expected" = not realized yet (a forecast,
   materials not sold); "Actual" = realized (sold); prices paid, costs and counts have no prefix. Purchase price (PP:
   the buyout or what you paid), Expected disenchant value (EDV: what one disenchant is worth on average when you
   buy; only the value saved with the purchase: none saved is a grey "-", the piece left out of the sums and
   averages made from it, never the value at the disenchant in its place), Expected materials value (EMV: the materials you got, at their prices then), Actual disenchant value (ADV:
   what they really sold for: each unit at the net of the sale that took it, first in, first out, less its part of
   the deposits lost; only a piece whose every unit sold or went into a craft has one, a unit not sold has no actual
   value and no stand-in: the other pieces are left out, the row's hover says "N of M pieces", a row with none a grey
   "-", SDD 181), Expected profit (EP = EDV - PP), Expected materials profit (EMP = EMV - PP), Actual
   profit (AP = ADV - PP), Expected return (ER % = EP / PP), Actual return (AR % = AP / PP), Expected return per day
   (ER/day %), Expected loss and Actual loss (EL, AL), Loss risk (the chance one disenchant is worth less than its
   price), Break-even, Result rate, Avg units (the average units when a material came), Pessimistic and Optimistic (the outcomes 9 in 10 and 1 in 10 disenchants reach), Sell
   price ratio (what a unit really sold for against its price when posted), Time to
   sell (from the post to the sale), Weighted results (the weight of your results, recent ones counting more),
   Salvager shape (how the Salvager's extra unit falls, learned per material kind), Lowest at and Highest at (the
   hours of the lowest and highest price, the Charts too). One thing has one name in every window.
   What a disenchant gives is materials (never a "drop", never "reagents", the user 2026-11-30); a money value of
   what is not sold yet (an open auction) is grey and its hover says "expected".
   An average is never shown without saying it is one (the user, 2026-11-27: "never show average numbers without
   reflecting that they are averages"): its title or label says "average" or "avg", and its help says it is the
   average over many pieces while one disenchant gives one of the outcomes; a sum of averages is an average too. A
   quantity is whole units; an average of units says "Avg units". The old names (Avg value, Disenchant value, Sold
   value, Avg return, Loss chance, Gear tab) are gone; a spec scans for them.
   Every value says what it is (the user, 2026-12-01: "No value, doesn't matter if it's a price or WHATEVER IT IS, IN
   ANY WINDOW, MUST say whether it's an average or a calculated product in its title to not give the impression that
   this is factual data"): every shown value of any kind (money, counts, rates, %, times, units, quantities, risks,
   returns, ages, days to sell) that is an average, median, blend, estimate, forecast, sum, ratio or any other
   calculation says so in its title or label, with a word of its kind: average (Average, Avg, Median, Mean, Weighted),
   estimate (Expected, Estimated, Forecast, Pessimistic, Optimistic, Projected), calculated (Calculated, Total, Sum,
   Net, Ratio, Rate, Share, Difference): "Average Price Each", "Calculated break-even", "Estimated time to sell", "Avg
   units". Its hover gives the formula and its inputs. Only raw facts stand without the word: one listing's buyout,
   one sale's amount, a count of real records, a time, a name. Every table column declares `kind` (raw | average |
   estimate | calculated; "label" for a statement's amounts, each named by its line's label, which carries the word)
   and, unless raw, `formula` (shown last in its title's hover, "How it is made: ...");
   `Widgets.KindProblem` checks it in the self-check (specs and sim). Every money text declares its kind as the last
   argument of `ns.Money` / `ns.MoneyColumn` ("column": a cell, its column declares it), and a non-raw one has its
   word in its label (`spec/valuekinds_spec.lua`).
   A value's title is its full name with its abbreviation ("Purchase price (PP)"); a percent or ratio column is its
   full name with the abbreviations of its parts: Expected return (ER %), Actual Return (AR %; the user, 2026-12-01:
   "Rename \"Calculated actual return\" to \"Actual Return\"": "return" is a word of the calculated kind), Expected materials
   deviation (EDV/EMV %), and in the Reports' Bands Breakdown (SDD 147c) Average purchase price (APP), Average expected
   disenchant value (EDV), Average actual disenchant value (ADV), Average disenchant value deviation (EDV/ADV %),
   Average loss deviation (EL/AL %), Average profit deviation (EP/AP %), and its three returns, each the average of
   the pieces' own returns so that ER + deviation = AR (SDD 179): Average expected return (ER %), Average actual
   return (AR %), Average return deviation (ER/AR %). Never "Diff" or a nickname. Where the
   title wraps, the abbreviation is its grey line (Tables 12). The help's first line is the full name; a percent's
   help gives the formula ("Expected return (ER %)": "EP / PP: ...").
3. A title says what the column holds ("Price now", not "Price"). No verbs as titles ("Got",
   "Came").
4. Every title that is not obvious has help on hover. Static explanations are behind the "?"
   button; the screen keeps only live information. In every help (a hover, a "?" box): a title, then each explanation
   on its own line, one empty line between them (the user, 2026-11-28); one builder, `Widgets.AddHelp`.

## Layout

1. A setting lives in one place. What the main window sets is not in the options.
2. Windows remember their place, size, tab and filters. A window that only lists content fits it (Tables 2);
   a window with long lists is resizable in the direction that helps.
3. Secondary views are subtabs of the view they belong to, the main one first. Two levels at most; subtabs look
   different from tabs: each is a segment of a segmented control (a small box with an edge, so it reads as
   clickable; the selected one filled gold), smaller and flatter than a tab, never a red button.
4. Live values (countdowns, gold) update while they show.
5. The main window leads: the windows it opened close with it (X, Escape) and come back with it. Its Minimize
   button hides it alone (the mini panel stays: it is always on unless the player hid it); the windows opened from
   the mini panel, or while the main window is closed, are independent of it. The game's auction house is one click
   away (the main window's X), and Salvager one click back (its button on the auction house window). Hiding windows never stops a scan.
6. Nothing overlaps, at the smallest size a window allows (its smallest width is its controls', measured: Tables 2). Two or more tables in a view share the height, each at
   least its titles and two rows (a closed one: its titles); a bar between two of them moves the border (drag it; a right-click resets it). A filter row that is full wraps to a second filter row,
   or the window's smallest width grows; a control never moves to a row of tabs. A text that can grow either wraps
   and pushes what is under it down, or is one line cut at the next control.
7. A window can be dragged partly off the screen, until 40 px of its title bar are left, so it can always be
   dragged back. `/salv windows reset` brings every window back on the screen.
8. Only a question about a destructive action blocks the game. Every other window leaves the game usable.
9. Every window has the close button at its top right. Escape closes the windows (`UISpecialFrames`).
10. A window's title is "Salvager <Name>", the name capitalized like a name, every word: "Salvager Ledger",
    "Salvager Gear Details", "Salvager Materials Breakdown", "Salvager Gear Breakdown" (the user, 2026-12-01). The main window is "Salvager Scan" (its mini panel button "Scan", the user 2026-11-29);
    the mini panel is "Salvager".
11. A window opens by itself only on an event the player expects, once per event (the user, 2026-11-28: "The
    disenchant window opens seemingly random after I close it"). Closed by the player, it stays closed until that
    event is over (the Disenchant panel: until the batch is done, SDD 130); a /reload never opens it; an Options box
    turns the opening off; opened by hand it always opens. Each opening by itself is one Log line with its reason.

12. The Salvager Auction window (SDD 132): one item, tabs Sell (the Post form) and Buy, opened by one function,
    `ns.Auction.Open(itemID, "sell" | "buy")` (no tab: Sell when you hold some, else Buy). It stays open away from the
    auction house; Post, Buy and the searches are off there, with the reason.

13. Every main tab of every window pops out into a window of its own (SDD 138, the user 2026-11-28), one mechanism
    (`Widgets.PopOuts`): the pop-out icon in the window's title bar, left of its close button (and of the main
    window's Options), pops out the tab on show ("Pop out <Tab>"); the last tab stays, its button off with the reason.
    One exception (the user, 2026-11-29): the main window's Scan tab (Gear until 0.4.22, SDD 152) is the main
    window's own tab and never pops out; on Scan the icon is off with "Scan is the main window's own tab: it stays
    here."
    The popped window is titled "Salvager <Window> – <Tab>" ("Salvager – Materials" for the main window's), has the tab's
    subtabs, filters and content and no tabs, its own place and size, and its parent's width rules (fixed width where
    the parent has one). In the parent the tab is dimmed, "(popped out)" on its hover; a click on it, the pop-out's X
    or its Put back icon (the same place) puts the tab back. Several are out at once; each stays out after a /reload.
    The tab's state (subtab, filters, sort, scroll) is one object, read in both places. A row of tabs never holds the
    icon (Controls 3): many views have no filter row, and an icon that moved with the subtab would jump.

14. Tooltips show where the player set (Options, UI, "Tooltips show", SDD 151): at the edge of the window the
    hovered control is in (the default), at one place he chose, or at the mouse. Every tooltip the addon opens goes
    through `Widgets.TipOwner`, never `GameTooltip:SetOwner` (a spec checks it); the game's and other addons' tooltips
    are left where they are.

## Data

1. What the player is told to pay for is checked against the thing itself (the auction's own
   item), never trusted from the context it arrived in.
2. A number that rests on few samples says so. Learned numbers weigh recent results more (SDD 118): where the
   count matters, it shows as a weight ("Weighted 533.3", "12 sales (weight 11.6)"), and "few results" or "few
   sales" compares the weight with the floor.
3. Times follow the Times option (Options, "Times shown in": Follow clock settings (the default: the game clock's
   local or server time and its 12 or 24 hours), local or server time, SDD 110, 143): every shown time and day goes
   through `ns.Date`, and where the clock matters (a time column's help, a statement's period on its first heading's
   hover) it says which one.
   A date is always YYYY-MM-DD ("2026-11-29"), from one formatter, `Util.FormatDate(t)`; a time of day `ns.Clock(t)`
   ("14:05", "2:05 PM" on a 12-hour game clock), both `Util.FormatDateTime(t)`. No weekday, no month name, no "11-29"
   (the user, 2026-11-29; `spec/times_spec.lua` fails on any other date format). A whole hour of the day (an hour
   axis, "Lowest at", "Active hours") is `Util.FormatHour(h)` ("04:00", "4 AM"); the spec fails on a "%02d:00" of
   its own. A change of the game clock's settings draws the windows again (0.4.32).
