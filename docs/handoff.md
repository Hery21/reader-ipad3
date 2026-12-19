# Handoff: where the reader app stands (Dec 19 2026)

> **Update, Dec 19 (evening): the web reader is deleted** (last in `746c770`); §4-§6 below describe it and are history. EPUB reading is native: `src/Core/RDTextFlow` (XHTML -> one string with "\n" paragraphs, style runs, id -> index anchors, a segment map from string index to the source offsets `RDLocation` stores, `wordRangeAtIndex:`; whitespace collapsed like a browser; book CSS ignored), `src/UI/RDTextChapter` (attributed string from `RDReaderSettings`, one `NSTextContainer` per page on one `NSLayoutManager`, images scaled once to at most 85% of a page), `src/UI/RDTextPageView` (draws one container plus highlights and the selection; hit-tests characters), `RDTextPageBackView` (the themed back of a curling page), `src/UI/RDNativeReaderViewController` (double-sided `UIPageViewController` page curl; iOS 9 wants **one** controller in `setViewControllers` without animation and **two** (front, back) with animation; taps: left/right fifth turn (`kTurnZone`), the rest toggles the bar; chapters laid out on one serial queue, neighbours prepared ahead, 4 kept; rotation and settings re-lay out and show the page holding the anchor; long press selects words, drag extends, menu Copy / Define / Highlight, tap a highlight for Remove), `src/UI/RDSettingsViewController` (popover from "Aa"). Seen working on the iPad: opening at the saved place, smooth turns, tap and swipe turns, rotation, contents, settings, themed curl, selection, Copy, Define (the first lookup takes seconds: Apple's dictionary loading), highlight and remove. Still to do in M4: highlight colours, notes with margin icons, bookmarks, the per-book list.  **Dec 19 later:** M5 library done (`RDLibraryViewController` cover grid, sort, hold to delete, Open in..., `push-book.sh`), seen working. M6 PDF reader (`RDPDFReaderViewController`: column of whole-page pictures via `RDPDFLayout`; `RDPDFDrawPlan` draws missing pages at 1x first, then re-draws on-screen pages at 2x if their 1x draw took < 0.15 s; 80 MB cache; place = page + thousandths; Go to Page, Bookmark with ribbon, `RDPDFPagesViewController` thumbnails drawn on the reader's queue) built; the first version was seen working (text pages draw in 30-140 ms at 1x, an image-heavy cover 840 ms at 2x). Still open in M6: note pins, sharper rendering when zoomed in. M4 left: re-anchoring highlights by quote (only matters if a book's text changes). Timings (log `RD native:`): a 27k-character chapter parses in ~0.15 s and lays out in ~0.5 s.

Read `CLAUDE.md` first (rules and commands), then this. The design is in `design.md`, the plan in `plan.md`, device facts in `environment.md`. This file is the *state of play*: what exists, how the reader works, what is broken, and what to do next.

## 1. The user and how they work

- Owner of an **iPad 3 (iOS 9.3.6)**; wants a personal EPUB/PDF reader for it, no store, no accounts. App name **451**.
- Benchmark: **KyBook** on the same iPad is fast, with a paper-curl page turn, and "page turns have no noticeable rendering". The user dislikes KyBook's UI, not its speed. Smoothness is the product.
- The user tests on the iPad and reports in chat; Claude reads the iPad's log and crash reports itself. Plain language; short answers; say what was skipped and what is unverified.
- They asked for **TDD, best practice, frequent meaningful commits**. Established practice: failing test first, then code, then break the code on purpose to prove the test fails (`tools/mutate.py`), `make check`, commit.
- They approved the design (Dec 16) and each milestone gate so far. Keep going milestone by milestone; ask only when a decision is theirs.
- "Ponytail" mode (smallest change that fully works) is on.

## 2. Status by milestone

| | State |
|---|---|
| M0 harness, M1 spikes | Done. Results in `design.md` §5. |
| M2 Core logic | Done. 144 tests at the time, now 203 (host and iPad). |
| **M3 EPUB reader** | **Mostly built, not smooth enough.** See §4-§6. |
| M4 annotations (highlights, notes, bookmarks UI) | **Not started.** The storage (`RDAnnotationStore`) is done and tested; there is no UI and no page-side code. |
| M5 library grid | Not started. A plain list exists. Inbox import works. `push-book.sh` not written. |
| M6 PDF reader | Not started. The spike proved the method (see `environment.md`). |
| M7 polish | Not started. `docs/device-checklist.md` is nearly empty. |

M3 still lacks: the **settings panel** (theme, font, size, spacing, margins, paged/scroll, brightness; the logic and CSS are done and tested in `RDReaderSettings`, there are no controls), swiping past the end of a chapter in **scroll mode** (only a tap does it), and anything that makes first visits fast.

## 3. Code map

- `src/Core/` (Foundation only, host-testable, see the host rules in `plan.md`): `RDSHA1`, `RDZipArchive`, `RDXMLElement`, `RDEPUBPackage` (+`RDEPUBItem`, `RDEPUBTOCEntry`, `RDEPUBResolvePath`), `RDLocation` + `RDBookProgress`, `RDAnnotationStore` (+highlight, bookmark, pin), `RDJSONFile`, `RDJSONValues.h`, `RDLibrary` (+`RDBook`), `RDInbox`, `RDBookCache`, `RDChapterHTML`, `RDReaderSettings` (themes, fonts, CSS, `layoutKey`), `RDPageKey` (file name of a page picture), `RDPaintCheck` (is a captured picture a finished page).
- `src/UI/`: `RDAppDelegate` (opens the library under `Documents/Library`, imports the inbox, runs device tests on a trigger file), `RDBookListViewController` (plain list), `RDReaderViewController` (~800 lines, the heart), `RDContentsViewController`, `RDPageStore` (page pictures: memory + JPEG on disk under `Caches/Pages`), `RDPageRenderer` (background drawing of the whole book).
- `web/` (ES5, runs inside each chapter page, also copied into the app bundle by `Reader_RESOURCE_DIRS`): `anchor.js` (text offsets <-> DOM ranges), `layout.js` (page arithmetic, pure), `position.js` (the reading-position rule), `reader.js` (the glue; posts `reader://kind?json` to the app via hidden iframes).
- `tests/core/` (ObjC, own runner `RDTest.h`), `tests/web/` (node --test + jsdom), `tests/fixtures/`, `samples/` (gitignored: three real EPUBs and two PDFs from the user's Books folder).
- `tools/mutate.py`, `tools/mutate_js.py`: apply one edit, run the tests, restore, report whether a test noticed. **Check the pattern applied** ("NOT APPLIED" means clang-format reflowed the line; "DID NOT COMPILE" often means an unused variable under `-Werror`; "CRASHED" counts as caught).

## 4. How the reader works

**A chapter** is one web page: `RDChapterHTML` rewrites its XHTML (HTML mode, standards doctype, our CSS in the head, our four scripts at the end of the body, body untouched so text offsets match). Files are unpacked once by `RDBookCache` (`Caches/Books/<id>/`). `RDReaderViewController` loads it with `loadHTMLString:baseURL:`.

**Position** is a stored *anchor*: the text offset of the first visible character at the last time the *reader* moved (`web/position.js`; design §3.2a). A relayout (font change, rotation) never changes it; it only re-places the view on the page containing it, so A+ then A- returns to the same page. Saved as `RDLocation` (chapter index + offset) in the book's annotation file; progress is the share of text before it (`RDBookProgress`, chapter lengths from `textLengthOfChapterData:`).

**Paged mode** lays the chapter out in CSS columns, one per page, with an empty column before and after (`body.rd-paged::before/::after`). The web view's own scroll view pages it natively. Swiping onto the empty screen means "previous/next chapter". Taps in the left/right thirds turn, the middle toggles the top bar. The page counts screens as the larger of "last visible character" and `scrollWidth / step`, never below 3 (a cover with no text broke this once).

**Messages page -> app:** `ready`, `moved`, `advance`, `tap` (each carries a generation number so stale ones are ignored, and the page's inner size, strip width and layout timings). **App -> page:** `Reader.start/relayout/goToOffset/goToFragment/hold`. Rotation resizes the web view at the start, hides it, and calls `relayout` when finished; the page waits until its inner size equals the size the app asked for.

**Speed design (the current effort).** The iPad paints slowly and forgets pages, so the app keeps **a picture of every page** and shows pictures instead of waiting:
1. `RDPageStore` keeps pictures keyed by book, layout (`RDReaderSettings layoutKey`), screen size, chapter and page (`RDPageKey`). Different layouts never mix; stale layouts are deleted.
2. `RDPageRenderer` is a second web view hidden *behind* the reader's. It draws every chapter nearest the reader first, scrolls to each page, waits 0.45 s, photographs it, and keeps the picture only if `RDPaintCheck` says the margins are the page colour and something is written inside (else retries up to 3 times). It writes a "done" marker per chapter so finished chapters are skipped in later sessions. It pauses while the reader touches the screen, loads, or rotates, and empties its page when stopped.
3. The reader lays pictures over the screens either side of the current one (overlays inside the web view's scroll view; the empty end screens show the neighbouring chapter's page). When a chapter changes, the target page's picture covers the web view until the live page is painted (checked with the same paint check, not a timer).
4. Leaving a page photographs it if it had been showing for 0.6 s.

## 5. Decisions and why (so they are not relitigated)

- EPUB renders in `UIWebView` (not PDFKit-like, not WKWebView: iOS 9 `WKWebView` cannot load local files well). No Swift (not viable on armv7/iOS 9).
- Native `UIScrollView` paging, not CSS transform (smoothness measured).
- Core is plain Foundation so it runs on the host test rig; device-only checks use `deploy.sh --tests`.
- Highlights are *offset ranges with the quoted text*, anchored to text not pages; a note is a highlight with a note.
- Library import path is `/var/mobile/Media/451/Inbox` (house_arrest refused).
- Jailbreak + AppSync install, not xtool.

## 6. Known problems (newest first; the last six commits are **unverified on the iPad**)

1. **Crash on rotation** (`0x8badf00d`, main thread blocked ~10 s, while the background renderer was laying out a chapter). Cause: all web views share one web thread. Fix in `8154824`: renderer stops and blanks its page on rotation/load/touch, one resume path, longer first paint wait. *Unverified.*
2. **A page showed half-drawn for a split second** when a cover/overlay came off on a timer. Now removed only when the live page passes the paint check. *Unverified.*
3. **Pages "darken" sometimes.** Probable cause: a picture taken before the page finished painting was saved and shown later. Now every picture is checked first (`RDPaintCheck`). *Unverified.*
4. **Chapter changes are still slow on first visit**, and while the renderer is working (shared web thread). Pictures only help for pages already drawn. The next chapter's live page is not preloaded.
5. **Rotation takes 0.5 s when idle, 1.7-5 s for large chapters or under contention** (the whole chapter must be re-laid-out in columns; landscape painting is ~3x slower). Layout timings are in the `ready` message (`timings`).
6. Renderer speed: ~1 page per second (a 300-page book is ~5 minutes of background work the first time).
7. Not measured: memory with two web views plus the picture cache; behaviour with very long books.
8. Scroll mode is barely exercised. First visit to the reader after install: nothing is pictured until the renderer reaches pages.

**If the web-view approach cannot get to KyBook-like smoothness**, the options considered are: (a) a "Preparing pages..." pass when a book is opened or the layout changes, then everything is a picture; (b) a native CoreText layout engine for EPUB text (own pagination, pages drawn straight to bitmaps, selection and highlights by text offset are natural; CSS/images/fonts coverage is the cost); (c) lower render scale (fast but soft text). The page-picture pipeline is useful for all of them.

## 7. Next steps, in order

1. **Verify the unverified builds with the user** (rotation several times in a row including right after a turn; chapter boundaries back and forth; the cover; any darkening; read the log with `idevicesyslog` history). Do not build more speed work until this is known.
2. **Settings panel** (small; also exercises relayout and the position rule). A form-sheet table: theme (6), font, size A-/A+, line spacing, margins, scroll/paged, brightness. Persist with `NSUserDefaults` key `RDReaderSettings`. On change: update the CSS in the page, `resetSnapshots`, `Reader.relayout`.
3. Speed, if still needed (see §6).
4. **M4 annotations**, test-first: highlight drawing in `web/` (jsdom tests, multi-node wrapping, re-anchoring by `quote`), the selection menu items (already proven: add `Highlight`/`Note` `UIMenuItem`s on a `UIWebView` subclass), the colour picker, margin note icons grouped per paragraph, bookmarks, the per-book list with jump-to.
5. M5 library grid (covers are saved by import in `Covers/`), delete, sort, "Open in...", `push-book.sh` (`afcclient put` into the inbox).
6. M6 PDF reader (bitmap pages, visible page first, retained pages and generation tokens, 1x scale; see `design.md` §3.3).
7. M7 polish, device checklist, memory profile, keep docs current. Paper curl is optional and last.

## 8. Process lessons

- clang-format reflows lines, so text-matching patches fail with `NOT APPLIED`: re-read the formatted line first, or anchor on comment lines.
- A "must commit" chain should be `&&`, not `;` (a failed check once still committed).
- Run `make check` (format, host tests, device build) before every commit; the host cannot see link errors (a missing `-lz` slipped through once).
- Mutation checks found ~25 weak tests; they are worth the time. Some guards cannot be observed on the host (atomic writes, an arithmetic clamp); those carry a comment.
- When reporting to the user, separate "built and unit tested" from "seen working on the iPad".
