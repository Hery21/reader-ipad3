# Library screen: "Sunrise & Midnight" (spec)

One Library screen, two colour themes. Layout of the dark mockup ("Midnight"), look of the light
one ("Sunrise"). Mockups: `docs/mockups/library-light.webp` and `library-dark.webp` (generated
pictures: the layout and style are the reference, the book art in them is not).

Status: **built** (Dec 20 2026; seen on the iPad: not yet, see `device-checklist.md`). It replaced the
old library screen. Built as specified, with these choices made on the way: the status bar is
hidden on this screen (as in the readers); the featured card is hidden while a search is typed; the
header is a view above the books (so typing in the search never rebuilds it); a small "PDF" tag sits
on PDF covers; the three open decisions went the recommended way (Georgia + system fonts, one-line
title under each cover, light first).

## 1. What changed from the first draft of this spec

The first draft was written for a generic reader. For this app:

| First draft | Here, and why |
|---|---|
| Illustrated flat-vector covers | **The book's own cover** (EPUB cover image, PDF first page, drawn fallback). The mockup art is not ours to ship. The fallback cover (section 7) takes on the flat style. |
| Cover or title opens "book details" | **Dropped.** There is no details screen. Tapping the featured card continues reading. |
| Newsreader + Inter bundled | **Georgia + the system sans** by default (both already on iOS 9, nothing to bundle). Bundling is a choice in section 6. |
| "Chapter 7 of 14" | Needs the library to remember a place label (section 8). Falls back to just the percentage. |
| Landscape only | **Both orientations**; the reader rotates, so the library does. |
| Didn't mention existing features | **Kept**: import (Inbox, Open in…), PDF first-page covers, hold-to-delete with "Keep Notes", missing-file handling, empty state. |
| 20 named components | Reuse `RDLibraryViewController` + `RDBookCell`; add only what is new (section 9). |
| "Finished" undefined | Progress ≥ 0.95 (section 8). A finished PDF ends at (n-1)/n, so 1.0 is never reached. |

## 2. Screen

Target: iPad 3, 1024 × 768 pt landscape, 768 × 1024 portrait. 8 pt grid. Touch targets ≥ 44 pt.
**No navigation bar, no bottom bar.** One vertically scrolling page: header, featured card and
books all scroll together (the header is not pinned).

```
Good morning!      [ 🔍 Search your library… ]  [▦][☰]  [≡ filter]  [☾]     header ~72
┌──────────────────────────────────────────────────────────────┐
│ [cover]  The Morning Light                          ╭──────╮ │  featured ~220
│          by Eleanor Hartwell                        │ 75%  │ │  (only if a book
│          Chapter 7 of 14                            ╰──────╯ │   is in progress)
│          (Continue reading)                                  │
└──────────────────────────────────────────────────────────────┘
Your books  · 24 books                                                       heading ~48
[cover][cover][cover][cover][cover]     5 per row landscape, 4 portrait
 ▬▬▬──  60%  …                          scrolls vertically, no "See all", no paging
```

Margins 40 pt left/right. Header, card and heading are the collection view's header, so one scroll
view does everything (no nested scrolling).

## 3. Header

- **Greeting**, left, serif 32 pt: "Good morning!" (5-11), "Good afternoon!" (12-16),
  "Good evening!" (17-4). By the device clock, when the screen appears.
- **Search**, pill, magnifier inside, placeholder "Search your library…", clear (✕) when it has
  text. Matches title or author, ignoring case and accents, updating as you type. Width flexes;
  min 240 pt. Fill: the card colour. Portrait: the search drops to its own line under the greeting.
- **Grid / list toggle**, one 44 pt outlined round button that shows the icon of the view it switches
  *to* (three lines while in the grid, four squares while in the list), like the theme button.
  Remembered. (Changed after the first try: two buttons were wasteful.)
- **Sort / filter**, one 44 pt button with the Midnight icon (three lines, shortening). Opens the
  app's **own panel** (`RDLibraryMenuView`: a rounded themed card under the button, headings, rows,
  an accent tick on the chosen ones; a tap outside closes it) with two groups:
  - Sort by: Recently opened (default), Title A-Z, Title Z-A, Author, Reading progress, Date added.
  - Show: All books (default), Currently reading, Not started, Finished.
  The button shows a small accent dot when anything but the defaults is chosen. Both remembered.
- **Theme**, one 44 pt button toggling Light / Dark: a yellow sun in the dark theme, a grey-blue
  crescent moon in the light one (the icon shows where a tap goes). Remembered. Changing theme
  squashes the button and springs it back while a circular wipe grows from it (the
  old page is a picture with a circular hole growing from the button, edged by a thin accent ring).
  Every library button shrinks to 90% when pressed, as if pushed in, and springs back past its size
  (`RDSquashButton`). The reader keeps
  its own themes; this is the library's only.
- **Search focus:** typing in the search never scrolls the page (UIKit would slide it to put the
  field above the keyboard); the page only gains room at the bottom for the keyboard.

## 4. Featured "Continue reading" card

Shown only when a book is **in progress**: 0 < progress < 0.95. It is the one read most recently.
Otherwise it is hidden and the books move up.

- Left: cover, 100 × 150 pt, 10 pt corners.
- Next: title (serif bold 24, up to two lines), "by author", the place ("Chapter 7 of 14"), then the
  **Continue reading** pill (44 pt high, accent fill, dark text 16 semibold).
- Middle (when the card is wide enough, else hidden): up to four short facts: "Last read 3 days
  ago", what is left ("7 chapters left" / "107 pages left", from the place label), what is marked
  ("12 highlights · 3 notes", "2 bookmarks"), "Started 2 weeks ago"; and, if there is room for it
  (landscape), the last highlight as an italic quote with an accent bar.
- Right: progress ring, 96 pt, 5 pt stroke, accent over the muted track, percentage in the middle.
- Tap the pill or anywhere on the card: open the book at its saved place.
- Card height 170 pt (it was 220 with big empty gaps); the books stay the larger part of the screen.

## 5. Books

- **Grid:** columns = floor((width − 80 + 24) / (140 + 24)); cover width = (width − 80 −
  (columns − 1) × 24) / columns. That gives 5 columns × 169 pt (landscape) and 4 × 154 pt (portrait).
  Cover aspect 2:3, 8 pt corners, thin border in the border colour, **no shadow** (shadows cost
  offscreen rendering on the A5X).
  Under each cover: a 4 pt progress bar (accent over the track, nothing for a new book), then a line
  "60%" / "New" / "Finished", with " · PDF" for PDFs. One-line title under the cover too: real
  covers often have no title on them (unlike the mockups). *Decision 2.*
- **List:** one full-width row per book, 88 pt: 48 × 72 thumbnail, title (serif 18), author (14,
  secondary), progress bar + percent, "Last read: 3 days ago" (relative, or "Never opened").
  Hairline dividers, no cards. Same collection view with a different item size, not a second view.
- Tap a book: open it (EPUB or PDF reader). Hold: the existing menu (Delete Book, Keep Notes /
  Delete Book and Its Notes / Cancel). A missing file keeps its current alert.
- **Empty library:** the current hint (how to add books), centred, in the theme colours.
- **No results** (search or filter hides everything): "No books match" with the search text, and a
  "Clear" button that resets search and filter.

## 6. Typography

| Use | Font | Size |
|---|---|---|
| Greeting | Georgia Bold | 32 |
| Featured title, ring percentage | Georgia Bold | 28 |
| "Your books" | Georgia Bold | 26 |
| List title, fallback cover title | Georgia | 18 / by cover width |
| Author, chapter, button | system sans | 16 / 15 / 16 semibold |
| Labels, percentages, menu | system sans | 14 |

*Decision 1, fonts:* Georgia is on iOS 9 and is what the reader already uses for "Original", so
this costs nothing and is close to the mockup's look. To get Newsreader and Inter exactly, they must
be downloaded (both are SIL Open Font License, free to bundle), added to the app and listed in
`UIAppFonts`; I would need your OK to download them. Everything else in this spec is unchanged
either way.

## 7. Colours

Both themes share layout, spacing and type; only these differ.

| Token | Sunrise (light) | Midnight (dark) |
|---|---|---|
| Background | #FAF4E8 (warm paper, not white) | #14173A |
| Card / search fill | #F1E9D8 | #1E2250 |
| Text | #2E2A24 | #F4EDE0 |
| Secondary text | #6B665C | #A7A8C9 |
| Border / divider / bar track | #E2D8C3 | #2E3370 |
| Accent (ring, bars, pill fill) | #FF9B2F | #FFB830 |
| Active toggle fill | #FF9B2F | #5A4A1E (icon in accent) |
| Text on accent | #2E2A24 | #14173A |

- The accent is a **fill and a stroke, never body text** on white (orange on white is too faint to
  read). Percentages and links use the text colours.
- Status bar: dark text on light, light on dark.
- **Fallback cover** for a book with no cover: flat colour from a fixed palette chosen by a hash of
  the identifier (golden #F6B53C, ocean #2B6CB0, forest #2F7D4F, peach #F4A58A, orange #F08A24,
  plum #6B4C9A), a simple flat horizon-and-sun shape, and the title in white Georgia Bold. Same in
  both themes. Real covers are shown as they are.

## 8. Behaviour and data (the testable part, in Core)

New Foundation-only `RDLibraryQuery` (host-tested, written test-first):

- `status(book)`: new (progress 0), reading (0 < p < 0.95), finished (p ≥ 0.95).
- `filter` by status; `search` by title or author (case- and accent-insensitive, trimmed, empty
  text matches all); combined as search AND status.
- Sorts: the existing three plus Title Z-A, Author (books without one last), Progress (high first).
  Ties fall back to title, then to the identifier, so the order never flickers.
- `continueReading(books)`: the most recently read book in progress, or nil.
- `greeting(hour)`: the three greetings above (hour 0-23).
- `relativeDate(date, now)` for the list ("Today", "Yesterday", "3 days ago", "Never opened").

Library data: `RDBook` gains an optional **`place`** (string, e.g. "Chapter 7 of 14" or "Page 204 of
311"), saved by `recordReadingOfBook:progress:place:at:` and written in `library.json`. A missing
value reads as nil, so old files load unchanged (additive; no version bump needed). The EPUB reader
fills it from the table of contents (the entry holding the current chapter, of the top-level
entries; no label if the book has fewer than two); the PDF reader from the page number.

Saved preferences (`NSUserDefaults`): theme, view mode (grid/list), sort, status filter. Search text
is not saved.

## 9. What to build (reusing what exists)

| Piece | Plan |
|---|---|
| `RDLibraryViewController` | Keep (collection view, import, delete, open). Hide the nav bar here (the reader shows it again on its own). Add the header, search, filter/sort sheet, theme and view mode. Sort moves out of the nav bar title. |
| `RDBookCell` | Restyle: cover, bar, percent line, theme colours. |
| New `RDBookRowCell` | The list row. |
| New `RDLibraryHeaderView` | Greeting, search, toggle, sort/filter, theme buttons, the featured card and the "Your books" heading, as the collection's header. |
| New `RDProgressRingView` | `CAShapeLayer` stroke + a label. |
| New `RDLibraryTheme` | The table in section 7 as two instances; views read it. UI-only, not Core. |
| New `RDLibraryQuery` | Section 8, in `src/Core`. |
| Icons | Drawn in code with `UIBezierPath` (magnifier, grid, list, filter, sun, moon, ✕); no image files, sharp at any size. |
| Cover images | Decoded and shrunk to the cell size once, kept in an `NSCache`; scrolling must stay smooth on the A5X. |

## 10. Build order

1. **Core:** `RDLibraryQuery` + `place` on `RDBook` (tests first, mutation-checked, `make check`).
2. **Theme and header:** theme object, header with search, toggle, sort/filter sheet, theme button;
   books grid restyled. Library usable end to end, no featured card yet.
3. **Featured card and ring**, with the places saved by both readers.
4. **List view** and its row.
5. **Fallback covers**, empty and no-results states.
6. **Check on the iPad** (below), fix, docs.

## 11. Checks on the iPad (to add to `device-checklist.md` when built)

- Both themes look like the mockups; the toggle, sort/filter and theme buttons all work and are
  remembered after closing the app.
- Search narrows as you type; ✕ clears; no-results message and its Clear button.
- Rotating keeps the layout right (5 or 4 columns; search on its own line in portrait).
- Featured card appears only for a book in progress, with the right percent and place; Continue
  reading opens at the saved page; it disappears when the book is finished.
- 25+ books scroll smoothly (no stutter while covers appear).
- Hold-to-delete, import from Inbox and "Open in 451" still work; the reader's bar still shows and
  hides.

## 12. Decisions I need from you

1. **Fonts:** Georgia + system (recommended, nothing to download), or bundle Newsreader + Inter.
2. **Title under each cover:** keep a one-line title (recommended, real covers don't always show
   it), or drop it like the mockup.
3. **Default theme:** Light first (recommended), or follow the time of day.

Not in this screen: a details page, collections or tags, cloud sync, a store, reading statistics
(the "Search / Library / Bookmarks" bottom bar from the mockups is deliberately gone).
