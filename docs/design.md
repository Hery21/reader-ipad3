# Reader for iPad 3: design

Status: **approved** (Dec 16 2026), **built** (Dec 19). Plan: [plan.md](plan.md).

> **Changed Dec 19:** EPUBs no longer render in a `UIWebView` (§3.1, §3.2's JS parts, §4's "one web view"). The iPad 3 painted web pages too slowly, so chapters are now native text laid out with TextKit (`RDTextFlow`, `RDTextChapter`) and turned with a page curl, as KyBook does (`kybook-reader-architecture.md`). Locations and annotations keep the same text offsets (§3.2). Paged mode uses a page curl rather than a slide, at the user's request. See handoff.md for the current design.

## 1. Goal and constraints

A personal reader for the owner's EPUB and PDF files, on one device: an **iPad3,3 (A5X, 32-bit armv7, 1 GB RAM), iOS 9.3.6**. There is no store, no accounts and no cloud.

The constraints were proven by the feasibility test (see CLAUDE.md):

- **Build:** Theos on Linux, Objective-C with ARC, the iOS 9.3 SDK, armv7. No Swift, no Xcode.
- **Install:** the iPad is jailbroken with Carbon and has **AppSync Unified**. The app is fake-signed by `ldid` and installed with `ideviceinstaller` over USB. **The app opens only while the jailbreak is active**, so Carbon must be re-run after every reboot. This is accepted.
- **APIs:** only what iOS 9 has. That means `UIWebView` (no `WKWebView` file access worth relying on), no PDFKit, no document picker.

## 2. Requirements (v1)

### Library
- A grid of books showing cover, title and progress %. A PDF's cover is a thumbnail of page 1.
- Sort by last read (the default), title or date added.
- Delete a book. You choose whether its annotations are deleted with it or kept.
- Expected size: under 100 books. There is no library search in v1.

### Import
- **"Open in…"** from Safari, Mail and other apps, for `.epub` and `.pdf`.
- **USB inbox:** files dropped into `/var/mobile/Media/451/Inbox/` are imported on the next launch or return to the foreground, then moved out of the inbox. *Verified in M1:* the sandboxed app can list, read and write `/var/mobile/Media/`. The route that the first draft assumed, `afcclient --documents <bundle id>`, is refused (house_arrest error -12) for a fake-signed app.
- **`push-book.sh`** (Linux): `afcclient put` into that inbox. This takes the place of iTunes file sharing.

### EPUB reader
- Reflowable EPUB 2 and 3 only. No fixed layout, no media, no scripts inside books.
- **Scroll mode** and **paged mode**. In paged mode you tap the left or right edge, or swipe, to turn the page, with a slide animation and no page curl.
- **Position** is stored as a text location (chapter plus character offset), not a page number. It survives font changes and rotation.
- **Progress** is shown as a % through the book plus the current chapter name. There are no page numbers.
- **Themes:** 6 presets of text and paper colour: White, Sepia, Gray, Dark, Black, Night.
- **Font settings:** family (iOS 9 built-in fonts only), size, line spacing, margins.
- **Brightness** slider in the reader settings.
- **Both orientations.**
- **Table of contents**, built from the NCX for EPUB 2 or `nav.xhtml` for EPUB 3.
- **Dictionary:** the system **Define** item in the text-selection menu.

### Annotations (EPUB)
- **Highlight:** select text, then pick one of 5 colours. Tapping a highlight lets you change its colour, add a note, or delete it.
- **Note:** select text, then tap **Note**, and a popup editor opens. The text gets highlighted, and a **note icon appears in the margin beside the paragraph**. Tapping the icon reopens the note. Several notes in one paragraph stack into one icon that opens a list.
- **Bookmark:** one tap, with an optional label.
- **Per-book annotations list**, with highlights, notes and bookmarks in reading order. Tapping an entry jumps to it.
- Annotations anchor to the text, never to a page.

### PDF reader (view only)
- Vertical scrolling with pinch zoom.
- A page-thumbnail strip, and jump to a page number.
- **Bookmarks** per page, and **note pins** placed at a point on a page.
- There are no text highlights on PDFs.

### Out of scope
- **Out entirely:** cloud sync, stores, DRM, MOBI/AZW, non-Latin and right-to-left layout.
- **Planned for v2:** in-book and library search, collections, reading status, Markdown export of annotations, backup and restore UI, text-to-speech, a two-page landscape spread, and Wi-Fi upload.

## 3. Architecture

```
AppDelegate
 ├─ LibraryViewController       (UICollectionView grid)
 │    └─ BookImporter            (Open in…, Inbox-USB scan)
 ├─ EPUBReaderViewController     (UIWebView + reader.js)
 │    ├─ EPUBBook                (unzip + OPF/TOC parse)
 │    ├─ ReaderSettings          (theme, font, mode → CSS)
 │    └─ AnnotationStore         (per-book JSON)
 └─ PDFReaderViewController      (UIScrollView + whole-page bitmaps)
      └─ AnnotationStore
```

Everything is plain UIKit and Objective-C in one Theos app target. There are no third-party dependencies except one small zip reader (see §3.1).

### 3.1 EPUB pipeline
1. **Unzip on import** into `Library/Caches/Books/<bookID>/`. iOS 9 has no unzip API. **Decision:** write a minimal zip reader of about 200 lines that reads the central directory and inflates with the system `libz`. This is preferred over vendoring SSZipArchive. If the cache is purged, the book is unzipped again from the original file.
2. **Parse** `META-INF/container.xml`, then the OPF, with `NSXMLParser`. The OPF gives the metadata (title, author, cover), the manifest, the spine, and the TOC (NCX or nav).
3. **Render one spine item (chapter) at a time** in a `UIWebView` loaded from a `file://` URL. The app injects:
   - `reader.css`: theme and font through CSS variables, plus margins.
   - `reader.js`: pagination, position, highlights, margin notes and the bridge to the native app.
4. **Paged mode:** CSS multi-column layout with one column per page, and the web view's own `UIScrollView` does the paging (`pagingEnabled`, horizontal). *Decided in M1:* paging by a CSS transform dropped 9% of frames (worst 267 ms), while native paging dropped none in 836 frames. Edge taps are sent to the app over the bridge, which animates `setContentOffset:`. At a chapter edge, the next or previous chapter loads.
   - The page count is the position of the **last visible character** divided by the page width. `scrollWidth` is unreliable on iOS 9, and collapsed whitespace has no position (its box sits at the top-left).
   - Paint the web view and its scroll view in the **paper colour**: tiles the web view hasn't painted yet otherwise show a dark default background as grey bars. Turn off the scroll indicators and the tap highlight, and mark `<html>` clickable so iOS delivers edge taps.
   - After a relayout, hide the page for about 250 ms while the scroll view catches up, to avoid a flash of a wrong page. The scroll view itself lands on the right page within 50 ms.
5. **Scroll mode:** normal vertical scrolling within a chapter. Overscrolling at the end loads the next chapter.
6. **Bridge:** JS calls native by navigating to `reader://…` URLs, which `webView:shouldStartLoadWithRequest:` intercepts. Native calls JS with `stringByEvaluatingJavaScriptFromString:`.

### 3.2 Text locations and annotations
- **Location** = `{spine: n, offset: k}`. `k` is a character offset into the chapter's text content, counting text nodes in document order. This is simpler than EPUB CFI and stable as long as the book file doesn't change.
- **Annotation range** = `{spine, start, end, quote}`. `quote` holds the selected text, so a range can be re-checked and repaired with a nearby search if offsets drift.
- **Highlights** are drawn by JS wrapping the range in `<span class="hl hl-yellow" data-id="…">` after each chapter load.
- **Margin note icons** are absolutely positioned elements in the page margin, level with the paragraph's top. Notes in the same block element are grouped into one icon. The margin setting always reserves room for the icon.
- **Selection menu:** a `UIWebView` subclass adds **Highlight** and **Note** items with `UIMenuController`, and keeps the system Copy and Define items.

### 3.2a Reading position rule (decided in M1)
- The reader stores one **anchor**: the text offset of the first visible character, as of the last time the reader turned a page or scrolled.
- After a font-size change or rotation, the view lands on **the page that contains the anchor**. The text the reader was on is therefore always on screen, though the page may start a little earlier.
- A layout change **never changes the anchor**. Only the reader turning or scrolling to another page does, and scroll events that merely echo our own placement are ignored (`web/position.js`).
- Result: **A+ then A- returns to exactly the same page**, with no drift however many times the size changes.
- The anchor is what is saved as the book's position (§3.4).
- Selection: iOS's selection overlay does not reflow when the layout changes, so a layout change clears the selection.

### 3.3 PDF pipeline
- `CGPDFDocumentRef`. A vertical `UIScrollView` holds one `UIImageView` per page, and only the visible pages ±1 exist. *Decided in M1:* `CATiledLayer` is rejected: it redraws the whole page once per tile and showed up as boxes arriving one by one.
- Each page is drawn **once, whole, into a bitmap** on a single serial background queue and kept in an `NSCache` of about 90 MB, with the next page prefetched. Draw the **visible page first**, and drop queued work for pages already scrolled past.
- **Render scale 1x by default.** Cost is dominated by decoding the page's content, not by pixels: on an image-heavy PDF a page took 0.69 s at 1x and 0.78 s at 2x, and a quarter-size preview took 0.66 s, so progressive previews don't help. Text-only pages are cheap (30 to 60 ms), so 2x is affordable there. Choose the scale per page from its measured cost.
- **Lifetime rules (found by a crash):** retain each `CGPDFPage` for as long as a render job or view uses it (a page keeps its document alive), tag jobs with a generation number, and ignore results from an earlier document.
- A jump to a far page shows a blank page until it is drawn: about 1 s on an image-heavy book. Keep the page blank white (not dark) meanwhile.
- Thumbnails are rendered lazily on a background queue and cached as JPEGs in `Library/Caches/Thumbs/<bookID>/`.
- **Note pins** = `{page, x, y, text}`, with x and y normalised from 0 to 1 so they survive zoom.

### 3.4 Storage
- **Book ID:** the SHA-1 of the file contents. Re-importing the same file keeps its annotations.
- **Original files:** `Documents/Books/<bookID>.<ext>`.
- **Library index:** `Documents/library.json`, holding title, author, format, date added, last read, and progress.
- **Annotations and position:** `Documents/Annotations/<bookID>.json`, one file per book. It holds the position, highlights, notes, bookmarks and PDF pins. Files are written atomically.
- **Global settings:** `NSUserDefaults` (theme, font, mode, brightness).
- **Why JSON and not SQLite:** with fewer than 100 books, small files are fast enough and readable. They are the basis for v2's export.
- **Backup over USB:** `afcclient --documents` is refused for this app, so copy the data to the media folder. The app mirrors `Documents/Annotations/` to `/var/mobile/Media/451/Backup/` after each save, and `afcclient get` reads it from there.

## 4. Performance budget (A5X, 1 GB)
- **One web view, one chapter at a time.** Very long chapters (over 1 MB of HTML) are an accepted risk, to be measured in a spike.
- **PDF:** whole-page bitmaps in a cache of about 90 MB, thumbnails at about 150 px wide. Measured: peak memory 57 MB on a 466-page, 59 MB image-heavy book, with no memory warnings.
- **Unzip and SHA-1 off the main thread** during import.
- **Target:** an EPUB page turn under 100 ms (native paging measured at a steady 17 ms frames), and opening a book under 1.5 s. A PDF page turn is instant only when the page is already drawn; an image-heavy page needs about 0.7 s, so prefetch the next page.

## 5. Spike results (M1, done on the iPad 3, iOS 9.3.6)
| Spike | Result |
|---|---|
| **A. Paged mode** | CSS columns work. Paging by CSS transform is janky (9% slow frames, worst 267 ms); **native UIScrollView paging is smooth** (0 slow of 836). Decided: native paging. |
| **B. Selection menu** | **Works.** `Highlight` and `Note` appear in the menu beside Copy, Define and Share, and both reach the app. No custom toolbar needed. |
| **C. Anchoring** | **Works.** Text offsets, highlights and the reading-position rule all pass 18 automated checks, in both paging modes, including 6 font changes and a rotation there and back. The selection overlay does not reflow, so a layout change clears the selection. |
| **D. Large PDF** | **Whole-page bitmaps beat tiled layers.** Peak memory 57 MB, main thread never stalls. An image-heavy page needs about 0.7 s to draw, so prefetch and a visible-first queue matter. |
| **Import path** | `afcclient --documents` is refused; the app **can read and write `/var/mobile/Media/`**, so that is the inbox. |

The automated device suite that produced these numbers is in git history (`spikes/`, commit `a8718e4`).

## 6. Development and testing
- **Deploy:** `./build-ipa.sh && ideviceinstaller install <App>.ipa`.
- **Logs:** `idevicesyslog --syslog-relay`.
- **`reader.js`** is plain ES5, because iOS 9 Safari has partial ES6 at best. It can be tested in a desktop browser against sample chapters.
- **Native code** is tested by hand on the device, with a short checklist per feature. The M1 suite showed that an unattended on-device run, with the app doing the native steps and logging JSON, is cheap and reliable: plan on keeping a "Run tests" row for the device checks that host tests can't do (see plan.md).
- A few sample books (public domain EPUBs and one large PDF) are kept in `samples/`, which is gitignored.

## 7. Open points (decide during planning)
- ~~The app name~~: decided, **451** (display name). The executable and bundle ID stay `Reader` / `dev.local.reader`.
- The exact colour values of the 6 themes and 5 highlight colours.
