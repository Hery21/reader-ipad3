# Handoff: where the reader app stands (Dec 19 2026, evening)

Read `CLAUDE.md` first (rules and commands), then this. Device facts are in `environment.md`, the
original design in `design.md` (its EPUB pipeline, §3.1, is superseded by the native reader below),
milestones in `plan.md`, what to walk through on the iPad in `device-checklist.md`, and the model
the native reader follows in `kybook-reader-architecture.md`.

## 1. The user and how they work

- Owner of an **iPad 3 (iOS 9.3.6)**; a personal EPUB/PDF reader, no store, no accounts. App name
  **451**.
- Benchmark: KyBook on the same iPad (fast, paper curl). Smoothness is the product.
- The user tests on the iPad and reports in chat; Claude reads the iPad's log and crash reports
  itself. Plain language; short answers; say what was skipped and what is unverified.
- **TDD, small meaningful commits**: failing test first, then code, then break the code on purpose
  (`tools/mutate.py`), `make check`, commit. "Ponytail" mode (smallest change that fully works).
- The user shapes UI by trying it: e.g. tap zones narrowed to a fifth, the highlighter reworked to
  "pick a colour first, the bar stays, tap again to stop". Expect and welcome such changes.

## 2. Status by milestone

| | State |
|---|---|
| M0-M2 | Done (harness, spikes, Core). |
| M3 EPUB reader | **Done, native** (the web-view reader was deleted on Dec 19; last in `746c770`). Seen working. |
| M4 annotations | Done: selection, Copy/Define, highlights in 5 colours, notes with margin icons, highlighter mode, bookmarks, notes list, repair by quote. Seen working except the repair (needs a changed book). |
| M5 library | Done: cover grid, hold to delete, Open in..., `push-book.sh`. Redesigned Dec 20 (Sunrise/Midnight, search, list/grid, filter, Continue-reading card): built, not yet seen on the iPad (`docs/library-ui-spec.md`). |
| M6 PDF reader | Done: page column, sharpen cheap pages, Go to Page, Pages thumbnails, bookmarks. **Built, not yet seen:** note pins, PDF notes list, sharp zoomed-in pieces. |
| M7 polish | Device checklist written (`device-checklist.md`, with ✓/☐). Not done: a long memory soak, Core tests on the iPad for this build. |

## 3. Code map

- `src/Core/` (Foundation only, host-tested, see the host rules in `plan.md`):
  - Books and storage: `RDSHA1`, `RDZipArchive`, `RDXMLElement` (has `content`: text and elements
    in order), `RDLibraryQuery` (search, filter, sorts, featured book, greeting, dates, places), `RDEPUBPackage`, `RDBookCache` (unpacked EPUBs), `RDLibrary` (+`RDBook`), `RDInbox`,
    `RDJSONFile`, `RDAnnotationStore` (highlights, notes, bookmarks, PDF pins, position;
    `bookmarksInSpine:from:to:`, `annotationsInReadingOrder`, `pdfMarksInPageOrder`).
  - Places: `RDLocation` + `RDBookProgress`; `RDChapterHTML` (only `textLengthOfChapterData:` now,
    for book progress; counts "\r\n" as one).
  - EPUB text: `RDTextFlow` (XHTML -> one string with "\n" between paragraphs, style runs, id ->
    index anchors, a segment map index <-> source offset, `wordRangeAtIndex:`,
    `paragraphStartAtIndex:`, `rangeOfHighlightFrom:to:quote:`). Whitespace collapses like a
    browser; the book's CSS is ignored; broken XML falls back to tag stripping.
  - Settings: `RDReaderSettings` (themes, fonts, size ladder `fontSizeAfter:step:`, `layoutKey`).
  - PDF: `RDPDFLayout` (page column maths), `RDPDFDrawPlan` (which page next, how sharp).
- `src/UI/`:
  - `RDAppDelegate` (library, inbox on launch and on return, Open in..., deletes the old web
    reader's page pictures once).
  - Library: `RDLibraryViewController` (header view above a flow-layout collection; grid or list),
    `RDLibraryHeaderView`, `RDBookCell`, `RDBookRowCell`, `RDProgressRingView`, `RDLibraryTheme`,
    `RDLibraryIcons` (drawn in code), `RDCoverLoader` (covers, PDF first pages, drawn stand-ins).
    Each book keeps a `place` label ("Chapter 7 of 14") written by the readers when they save.
  - EPUB: `RDNativeReaderViewController` (the heart), `RDTextChapter` (TextKit: one
    `NSTextContainer` per page on one `NSLayoutManager`), `RDTextPageView` (+`RDTextPageBackView`),
    `RDSettingsViewController`, `RDContentsViewController`, `RDNoteViewController`,
    `RDAnnotationsViewController` (EPUB and PDF).
  - PDF: `RDPDFReaderViewController`, `RDPDFPagesViewController`, `RDPDFRender`.
- `tests/core/` (own runner `RDTest.h`, 211 tests), `tests/fixtures/`, `samples/` (gitignored: three
  EPUBs, two PDFs), `tools/mutate.py`, `push-book.sh`, `deploy.sh`, `build-ipa.sh`.

## 4. How the EPUB reader works

- **Opening:** the book is unpacked once (`RDBookCache`); each chapter's XHTML becomes an
  `RDTextFlow` (cached per chapter in memory), then an `RDTextChapter`: an attributed string built
  from `RDReaderSettings` (font family by `UIFontDescriptor`, sizes, theme colours, justified with
  hyphenation, images scaled once to at most 85% of a page) laid out into page-sized containers.
- **Threads:** chapters are laid out on one serial queue; the neighbours of the current chapter are
  prepared ahead; 4 laid-out chapters are kept. The main thread waits (`dispatch_sync`) only for a
  chapter that is not ready. A 27k-character chapter: ~0.15 s to parse, ~0.3-0.5 s to lay out.
- **Pages:** `RDReaderSettings.pageTurn` (Aa → Page turn, shared with the PDF reader) picks Curl,
  Slide or Scroll; `buildPager` rebuilds on change. Curl is a double-sided `UIPageViewController`
  whose back is plain theme paper: iOS 9 wants **one** view controller in `setViewControllers`
  without animation and **two** (front, back) with animation; anything else throws. Slide is the
  pager's scroll style, single-sided.
- **Scroll:** a plain `UIScrollView`; pages are stacked edge to edge, each as tall as the text area,
  with the margins as insets. `RDScrollStrip` (Core) numbers the pages of the chapters held (up to
  3 normally); chapters are added within a screen of either end and dropped when far off, shifting
  the offset. Only the page views on screen exist. The anchor is the character on the top line;
  gestures act on the page the touch lands on (`touchedPage`).
- **Position:** an anchor = chapter + source offset of the first character of the page the reader
  turned to, plus `anchorEnd` (where that page ended). Rotation and settings changes re-lay out and
  show the page sharing the most characters with [anchor, anchorEnd) (`RDPageOverlap`, Core), not
  just the page holding the first line; only turning moves the anchor. A jump or the scroll has no
  end, so the page holding the anchor is shown (and its end recorded). Same offsets as the old web reader, so saved places carried over.
- **Taps:** the outer fifth of each side turns (`kTurnZone`), the rest shows or hides the bar
  (which holds Aa, Contents, Highlighter, Bookmark, Notes). The pager's own taps are disabled.
- **Selection:** long press picks a word (`RDTextFlow wordRangeAtIndex:`), dragging extends by
  words, the pager's swipes are disabled until the selection is cleared. `UIMenuController` items:
  Highlight, Colour, Note, Define, Remove (+ system Copy), shown by `canPerformAction:`.
- **Highlighter:** the bar button asks for a colour, then a pan recognizer highlights drags; the
  bar stays; tapping the button again stops it. Jumps keep the bar while it is on.
- **Notes:** margin icons per paragraph (`paragraphStartAtIndex:`), drawn by the page view.

## 5. How the PDF reader works

- **MuPDF** (since Dec 20; AGPLv3, personal use) draws the pages: `RDPDFDocument` wraps it (open, page
  sizes at open, `imageOfPage:size:region:scale:ink:paper:corner:`; a lock inside; black becomes the
  theme's ink and white its paper through `fz_tint_pixmap`; whole pages get rounded corners baked in).
  Build it once with `tools/build-mupdf.sh` (downloads ~55 MB, builds into `third_party/mupdf`, which is
  gitignored; the Makefile stops with a message if it is missing). Spike results and the plan for
  text, highlights and reflow are in `docs/reader-ui-spec.md` section 8.
- The PDF reader follows the reading theme (shared `RDReaderSettings`): backdrop = paper darkened 8%,
  each page a sheet; Aa shows the settings panel with only theme, brightness and page turn
  (`fixedLayout`). Pictures are cached per theme (`themeEpoch` drops pictures drawn in an old one).
- Trim margins: `RDPDFDocument detectCrop` samples ~24 pages (200 px wide, gray) and `RDMargins` (Core)
  finds the union box; saved per book in `NSUserDefaults` key `RDPDFCrops`; `document.crop` makes
  `sizeOfPage:`, drawing and text coordinates all relative to the cropped part.
- `RDPDFLayout` stacks pages scaled to the width.
- Only the pages on screen ±1 have image views. One serial queue draws whole pages; `RDPDFDrawPlan`
  picks: missing pages at 1x (on screen first, then the next, then the previous), then on-screen
  pages again at 2x if their 1x drawing took < 0.15 s. Pictures are cached (80 MB, by cost).
  Measured: text pages 30-140 ms at 1x, an image-heavy cover 840 ms at 2x.
- Zoomed in, the visible piece of each page is drawn again at the zoom's sharpness over the page
  (`RDRenderPDFPageRegion`, ~one screen of pixels), dropped when zooming again (generation number).
- Curl / Slide (Turn button): a `UIPageViewController` of `RDPDFPageController`s, each a zoomable
  page fitted to the screen; drawn 1x then 2x if cheap, the pages either side drawn ahead. Zoomed
  in, the pager's swipes are switched off (`setPagerSwipes:`) and the visible part is drawn sharp
  over the page (`drawPagedDetail:`), as in the column.
- Place: page + thousandths down it (`RDLocation`). Bookmarks: `(page, 0)`. Pins: x, y in 0...1.
- Thumbnails (`RDPDFPagesViewController`) are drawn on the reader's queue (never two threads on
  one PDF), only if still on screen when their turn comes.

## 6. Known limits

- The book's CSS is ignored (classes that centre, bold or hide text are lost); "Original" font
  means Georgia. Tables become text runs.
- A selection or highlight cannot run past the end of a page. A note whose highlight starts on the
  previous page has no margin icon on the next.
- The first Define of a session takes seconds (Apple's dictionary loading).
- Each chapter is laid out whole when first needed: a very long chapter (hundreds of pages) would
  make the first visit and each rotation slow. Not seen with the sample books. Lay out lazily if it
  happens.
- Not measured: memory over a long session with many chapters and big PDFs.
- `RDReaderSettings.paged` is unused (from the web reader); `pageTurn` replaced it.
- In the EPUB scroll a short last page of a chapter leaves a gap before the next chapter, and the
  bookmark ribbon is drawn at each page's top inside the column.
- Repaired highlight places are found again on each draw, not saved.

## 7. Next steps

1. Walk the ☐ items of `device-checklist.md` with the user and read the log.
2. A memory soak (long reading, many chapters, the big PDF) while recording the log.
3. Whatever the user asks next; ideas that were mentioned: a remembered highlighter colour,
   two-page spread in landscape, faint text on the curl's back, EPUB scroll mode.

## 8. Process lessons

- clang-format reflows lines, so text-matching patches fail: re-read the formatted line first, or
  keep big patches in a script file and anchor on short unique text. A failed `assert` in a patch
  script writes nothing; check `git diff --stat`.
- A "must commit" chain should be `&&`, not `;`. Never `git stash --keep-index` in a commit chain
  (it set edits aside once); add files by name.
- Run `make check` before every commit; the host cannot see link errors.
- Mutation checks keep finding weak tests (most recently: a bookmark in an earlier chapter at a
  larger offset, a hyphen at a chapter's start). Guards that only save time get a comment saying
  no test can see them.
- iOS API rules found by crashes are written down in this file (the double-sided pager rule).
- When reporting to the user, separate "built and unit tested" from "seen working on the iPad".
