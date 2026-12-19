# Library screen spec: "Sunrise & Midnight"

Status: draft for approval, 2026-12-17. One screen, two themes. Covers only the Library; the reader, settings and annotations screens are separate specs.

## 1. Scope

- One scrolling Library screen showing **all** books, with a "Continue reading" card on top.
- No bottom navigation, no "See all", no book-details screen.
- Light theme ("Sunrise") and dark theme ("Midnight"): same layout, only colors change.
- Visual references: the light mock-up (type, search field, grid/list toggle) and the dark mock-up (layout, filter icon, big progress ring on the right).

## 2. Platform constraints (iPad 3, iOS 9.3.5)

- 1024 x 768 pt landscape, 768 x 1024 pt portrait. Retina @2x only; no @1x or @3x assets.
- Native UIKit in Objective-C. Library list/grid is a `UICollectionView`; the reader (separate) is a web view.
- 1 GB RAM, A5X chip: flat fills, hairlines, simple rounded rectangles, simple fades. **No** blur, large shadows, gradients or parallax.
- Touch targets at least 44 x 44 pt. Layout on an 8 pt grid.
- Fonts are bundled (`UIAppFonts`), as **static** files. iOS 9 does not support variable fonts.

## 3. Layout

Side margin 32 pt. Vertical order, all in one scroll view (header scrolls away with the content):

| Area | Height | Notes |
|---|---|---|
| Header | 72 pt | greeting left; search, view toggle, filter, theme button right |
| Continue reading card | about 220 pt | hidden if no book is in progress |
| "Your books" heading + count | 48 pt | |
| Collection | rest, scrolls | grid or list |

### Grid
- Landscape: **5 columns**, 24 pt gap, cover width (960 - 4 x 24) / 5 = **172 pt**, ratio 2:3 (height 258 pt).
- Portrait: **4 columns**, 24 pt gap, cover width (704 - 3 x 24) / 4 = **158 pt**, height 237 pt.
- Below each cover: a thin progress bar (4 pt high) and the percentage (14 pt). No title caption.
- Cover corner radius 10 pt. Row gap 24 pt.

### List
- Row height 88 pt. Left to right: 44 x 66 pt thumbnail, title (serif 18 pt), author (sans 14 pt, muted), progress bar + percent, last opened date (right).
- 1 px hairline dividers, no card backgrounds.

## 4. Header

- **Greeting:** serif 32 pt, changes with time of day ("Good morning!", "Good afternoon!", "Good evening!").
- **Search:** pill field, search icon inside, placeholder "Search your library...". Matches title and author as you type (debounce 150 ms). Clear button when not empty.
- **View toggle:** two separate rounded 44 x 44 buttons, grid and list. The active one uses the accent fill. Only one is active.
- **Sort/filter:** the thin descending-lines icon from the dark mock-up. Opens a popover with:
  - Sort by: Recently opened (default), Title A-Z, Title Z-A, Author, Reading progress
  - Show: All books (default), Currently reading, Not started, Finished
- **Theme button:** sun/moon icon, 44 x 44, toggles light/dark. This is the *library* theme only; the reader keeps its own 6 reader themes.

## 5. Continue reading card

- Shown only when at least one book has progress above 0% and below 100%. It shows the most recently opened such book. Otherwise it is hidden and the collection moves up.
- Left: cover, about 110 x 165 pt. Middle: title (serif 28 pt), "by Author" (sans 16 pt, muted), position line, then the **Continue reading** pill button (44 pt high). Right: progress ring, **112 pt** diameter, 6 pt stroke, percentage in serif 28 pt centered.
- Position line: "Chapter 7 of 14" for EPUB, "Page 83 of 312" for PDF.
- Tapping the button, the cover or the title opens the reader at the saved position.

## 6. Themes

Values marked * are proposals; the rest come from the supplied spec.

| Token | Light (Sunrise) | Dark (Midnight) |
|---|---|---|
| background | #FFFFFF | #14173A |
| card / surface | #F7F5F2 | #1E2250 |
| text primary | #242833 | #F4EDE0 |
| text secondary | #666A73 | #A7A8C9 |
| hairline / border | #E8E5E0 | #2E3370 |
| accent | #FF9B2F | #FFB830 |
| button text | #242833 | #14173A |
| active control fill | #FF9B2F | #5A4A1E |
| active control icon * | #242833 | #FFB830 |
| inactive control fill * | #F3EEE8 | #1E2250 |
| search field fill * | #F3EEE8 | #1E2250 |
| progress track * | #E8E5E0 | #2E3370 |

Check contrast (4.5:1 or better for text) when the real values are applied. The choice is saved and applies at next launch, with no system-follow in v1.

## 7. Typography (bundled, static, OFL)

- **Serif (Newsreader):** greeting 32, featured title 28, section heading 26, list titles 18, percentage in ring 28, generated cover titles.
- **Sans (Inter):** author 16, chapter 15, button 16, UI labels and percentages 14.
- Three hierarchy levels at most. Ship the OFL license files in the app.

## 8. Covers

- Real covers come from the file: EPUB cover image, or page 1 of a PDF rendered to an image.
- **Thumbnails:** generated once on import at 344 x 516 px (@2x of the largest grid size), saved to disk, loaded asynchronously, never decoded at full size on the main thread. Pre-round the corners when generating the thumbnail instead of masking live in scrolling cells.
- **Fallback cover** when there is no cover: flat color from a 6-color palette (chosen by a hash of the title so it is stable), title in serif, author in sans. The illustrated look of the mock-ups is **sample artwork only**.
- Covers look the same in both themes.

## 9. Behavior and states

| Situation | Behavior |
|---|---|
| Launch / return to app | Scan the Documents folder (iTunes file sharing) for new `.epub` / `.pdf`; add new books, keep the rest |
| Tap a book | Open the reader at the saved position |
| Long-press a book | Menu: Mark as finished / Mark as not started / Delete (with confirmation) |
| Progress 0% | Empty progress bar, "0%" |
| Progress 100% | Full bar with a check mark |
| Search with no match | "No books match 'xyz'" with a Clear search button |
| Library empty | Short message: add books through iTunes file sharing or "Open in..." |
| Import in progress | Placeholder cover with a thin spinner until the thumbnail is ready |
| Rotation | Re-layout, keep scroll position at the same book |

Remembered across launches: view mode (default grid), sort, filter, theme.

## 10. Components (UIKit)

- Layout: `LibraryViewController`, `LibraryHeaderView`, `ContinueReadingCardView`, `LibraryEmptyStateView`
- Collection: `BookGridCell`, `BookListCell` (one `UICollectionView`, two layouts)
- Progress: `ProgressRingView` (`CAShapeLayer`), `ProgressBarView`
- Controls: `LibrarySearchField`, `ViewModeToggle`, `SortFilterPopover`, `ThemeToggleButton`, `PillButton`
- Foundations: `Theme` (the two token sets), `Typography`, `Spacing`
- Data (decide in the plan): book record with id, title, author, format, file path, cover path, progress, position, last opened, status.

## 11. Assets checklist

- [ ] Newsreader static files (Regular, SemiBold)
- [ ] Inter static files (Regular, Medium)
- [ ] Line icons as @2x template PNGs, 24 pt, 1.5 px stroke: search, clear, grid, list, filter, sun, moon, check
- [ ] Two theme token sets (section 6)
- [ ] Six fallback cover colors
- [ ] Cover thumbnail generator (EPUB cover, PDF page 1)
- [ ] Empty-state and no-results text
- [ ] OFL license files
- [ ] Sample covers for development (use the mock-up artwork)

## 12. Decisions that differ from the draft you supplied

1. 5 columns at 172 pt, not 140-150 pt (the two numbers contradicted each other).
2. Portrait layout added.
3. Fallback covers and thumbnail cache added; illustrated covers are sample art.
4. Folder scan on launch replaces an import button.
5. Book-details screen removed; long-press menu added.
6. Theme toggle button added to the header; library theme is separate from reader themes.
7. Static fonts required.
8. Extra color tokens added (section 6).

## 13. Open questions

- Should the header (and search) stay pinned while scrolling a long library? Current call: it scrolls away.
- Should the library theme follow the reader theme later?
- Library size to design for: assumed up to a few hundred books.

## 14. Acceptance checks

- Scrolls smoothly (no visible stutter) with 200 books on the iPad 3.
- Both themes pass text contrast checks.
- Search, sort and filter work together, and survive relaunch.
- Rotation keeps the same books on screen.
- Opens a book from the card and from the grid.
