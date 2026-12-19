# Reader screens: plan from the two reference images

Status: **plan only, nothing built.** References: `docs/mockups/reader-epub.webp` (the EPUB page with
the controls showing) and `docs/mockups/reader-states.webp` (four panels: Aa settings, Contents and
Notes, highlighter mode in the Night theme, the PDF reader). They are generated pictures: take the
layout and style, not the details (section 1 lists what to ignore).

Goal: give the readers the same look as the new library (cream paper, orange accent, outlined round
buttons, serif + system sans, press-shrink buttons) without losing anything they do today.

## 1. Reading the images

What they show, screen by screen:

1. **Top bar** (floating pill-shaped bar, 1 pt border, translucent cream): a "‹ Library" capsule on
   the left; centred serif book title with the chapter name under it in small grey; five outlined
   round 44 pt icon buttons on the right: **Aa**, Contents (list), Highlighter (marker), Bookmark
   (ribbon outline), Notes (speech bubble).
2. **Bookmark ribbon**: coral-red, hanging from the bar's bottom edge at the top right, notched bottom.
3. **Page**: cream paper, dark-brown serif ~22 pt, wide margins, paragraph indents, a centred small
   "42%" at the bottom. Highlights are soft translucent bands with **rounded corners** (yellow, green,
   blue, pink; orange too). A small outline speech-bubble sits in the right margin by a note.
4. **Selection**: blue translucent band with **drag handles** (a dot and a stem at each end). Above it
   a dark capsule menu: Highlight | Colour | Note | Define | Copy, then five colour dots on the same
   capsule.
5. **Edge hints**: faint "‹" and "›" at the middle of the left and right edges (the tap zones).
6. **Aa panel**: a rounded card under the Aa button (the Aa button turns orange): Theme as six round
   swatches with names (the chosen one ringed in orange); Text size as − [20 pt] + ; Line spacing
   1.2-2.0 as five segments; Margins Narrow / Medium / Wide; Brightness slider with sun icons;
   Page turn Curl / Slide / Scroll; a font list with a tick, each name in its own typeface. Chosen
   segments are filled orange.
7. **Contents / Notes** as centred rounded sheets (serif title, orange "Done"). Contents: chapter rows
   with a chevron, the current one tinted. Notes: a colour dot, the quote in serif, the note under it
   in small sans, a position on the right, a red **Delete** revealed by swiping, a bookmark row with a
   red ribbon icon.
8. **Highlighter mode** (Night theme: navy page, cream text, amber accent): the Highlighter button is
   filled amber, the bar stays, a highlight is being dragged across two lines with a grey touch dot.
9. **PDF reader**: dark grey backdrop, white page, bar with Turn / Go to Page / Pages / Bookmark /
   Notes, yellow round pins with a pencil, a **callout bubble** next to a pin showing its note text and
   page, a "204 / 311" pill at the bottom, the ribbon at the top right.

**Ignore these generation slips:** garbled words around the selection ("dhalin", "vnest"), the stray
box and misplaced arrow under the menu, the odd tinted strips at the page edges, the extra "." after
"Ishmael", the PDF bar drawn in a different (square, system-like) style from the EPUB bar with a "‹
Turn" button, "p. 4" page numbers (EPUBs have no pages), fonts such as Literata and Source Serif Pro
(not on iOS 9), the two sheets shown side by side (they are separate).

## 2. What the readers already have, and what is new

| Reference | Today | Verdict |
|---|---|---|
| Five tools: Aa, Contents, Highlighter, Bookmark, Notes | Same five, as **text** items on the system navigation bar | Restyle: custom bar, icons |
| Back to Library | System back button | Restyle (part of the bar) |
| Title + chapter in the bar | Book title only | **New**: chapter line |
| Ribbon at the top right | Same (fixed in the scroll, on the page in curl/slide) | Colour and position tweak |
| "42%" footer | Same | Keep |
| Five highlight colours | Same | Keep; **round the band corners** |
| Margin note icon | Same (per paragraph) | Restyle to the outline bubble |
| Selection menu: Highlight / Colour / Note / Define / Copy + colour dots | System `UIMenuController`: Highlight, Colour, Note, Define, Remove, Copy | **New**: our own floating menu with the dots on it |
| Selection drag handles | None (long press, then drag from the first word) | **New**, the largest item (section 4.3) |
| Aa panel with every setting | Same settings in a system popover (segmented controls, list) | Restyle into our own card; swatches instead of segments |
| Contents / Notes sheets | System form sheets with plain table rows | Restyle (themed rows, dots, tint, Delete) |
| Highlighter mode: button filled, bar stays | Same behaviour; button title gets "✓" and a tint | Restyle (filled amber/orange button) |
| PDF bar: Turn / Go to Page / Pages / Bookmark / Notes | Same five as text items | Same restyle and icons; **and much more, see section 8** (the reference's PDF panel is the weakest part: it is the generic grey viewer look) |
| PDF pin callout | Tap a pin opens the editor at once | **New**: a small callout first (note text, Edit) |
| Page counter pill, ribbon | Same | Keep |
| Edge chevrons | None | **New**, short-lived hints (4.9) |

So most of this is a **restyle**; the genuinely new things are the custom bar with the chapter line,
our own selection menu, drag handles and the pin callout.

## 3. Design language (shared with the library)

- **Follows the reading theme**, not the library theme: the bar, panels and sheets take their paper
  and ink from the chosen reading theme (White, Sepia, Gray, Dark, Black, Night). Bar fill = the page
  colour at ~94% opacity (no blur: `UIVisualEffectView` is too heavy on the A5X), border = ink at 12%,
  icons and text = ink. Accent: orange #FF9B2F on the light themes, amber #FFB830 on Dark, Black, Night.
  Ribbon: #E0604F (softer than today's #D94040).
- **Buttons**: outlined round 44 pt, 1 pt border, `RDSquashButton` (shrink on press). Active tool
  (Highlighter on, Aa while its panel is open) = filled accent with the dark icon.
- **Type**: Georgia for titles and quotes, system sans for controls, as in the library.
- **Icons** drawn in code (extend `RDLibraryIcons`): back chevron, Aa, contents list, highlighter,
  bookmark (outline and filled), notes bubble, PDF: turn, go to page, pages grid, pin pencil.
- **Motion**: bar slides down 12 pt and fades (0.25 s) on show, the reverse on hide; panels pop in with
  the library menu's spring; no motion that needs a full-screen mask.

## 4. Screens

### 4.1 Top bar (both readers)
A custom view (`RDReaderBar`) replacing the navigation bar in the readers, floating 12 pt below the top
edge, 24 pt in from each side, 64 pt tall, 28 pt corners. Left capsule "‹ Library" (44 pt high).
Centre: title (Georgia bold 18) over a subtitle (system 13, secondary): **EPUB** the current contents
entry ("Chapter 1: Loomings"); **PDF** "Page 204 of 311". Right: the five round buttons, 8 pt apart.
Tap the middle of the page to show or hide it, as now. The bar covers the first lines of text while it
is shown (as the navigation bar does now). While the highlighter is on, it stays.
Bookmark icon is filled red when the page is bookmarked.

### 4.2 Page
Unchanged layout (margins 16/48/96 from settings, footer "42%"). New: the ribbon hangs under the
bar's right end when the bar is shown, and from the top edge when hidden; highlight bands get 4 pt
rounded corners; the margin note icon becomes the outline bubble in the secondary colour.

### 4.3 Selection and highlight menu, handles
Replace `UIMenuController` with a floating dark capsule above the selection (below it if there is no
room), with a small caret: **Highlight | Note | Define | Copy | ● ● ● ● ●**. "Colour" goes, as the dots
do that job: a tap on a dot highlights the selection in that colour at once; "Highlight" uses the last
colour. For an existing highlight (tap it): **Note | Copy | Remove | dots** (a dot changes its colour).
Handles: after a long-press selection, a dot and stem at each end of the selection can be dragged to
move that end (words snap, as now); the menu follows and hides while dragging. Limit as today: a
selection cannot cross a page.

### 4.4 Aa panel
Our own card (generalising `RDLibraryMenuView`), 360 pt wide, anchored under the Aa button, **no dim**
so the page can be seen changing. Rows as in the reference. Theme swatches show each theme's paper with
an "Aa" in its ink. Text size: round − and + buttons around "20 pt". Fonts: the current list (Original
= Georgia, Georgia, Palatino, Times New Roman, Baskerville, Helvetica Neue, Avenir Next, Verdana),
each in its own face, tick on the chosen one. A tap outside closes it.

### 4.5 Contents and Notes
Centred sheets, ~560 × 620 pt, rounded 20 pt, paper colour, serif title, "Done" in the accent.
**Contents**: row 52 pt, chevron, the current chapter tinted. **Notes**: row = colour dot, the quote
(serif italic), the note under it (sans, secondary), on the right the chapter name in short form (an
EPUB has no page numbers; "42%" is the fallback), bookmark rows with the red ribbon. Swipe left reveals
a red Delete. Empty: the current message, restyled. Built by theming the existing table view
controllers (nav bar title and tint, cell colours and fonts), not by rewriting them.

### 4.6 Highlighter mode
The Highlighter button is filled with the accent and shows the chosen colour as a small dot; the bar
stays; the drag highlight is drawn in the chosen colour; tap the button to stop. Behaviour as today.

### 4.7 PDF reader
See section 8: the PDF reader gets the same bar, themes and tools, and a fuller plan of its own.

### 4.8 Edge hints
Faint "‹" and "›" at the middle of the left and right edges, shown for 1.5 s whenever the bar appears
(never constantly), to show where the tap zones are.

## 5. Constraints

- iOS 9, armv7, A5X: no blur, no SF Symbols, avoid full-screen masks and shadows on many layers;
  drawn icons and solid translucent fills only.
- The page curl and slide pagers sit under the bar; the bar is a sibling view above them, so it never
  turns with a page.
- The navigation controller stays (push/pop to the library) with its bar hidden; the swipe-back
  gesture needs its delegate set once the bar is custom.
- Reader themes and settings are unchanged (`RDReaderSettings`); the new chrome only reads them.

## 6. Build order (each step stands alone and is installed and tried before the next)

1. **Bar and icons**: `RDReaderBar`, icons, chapter subtitle (a small tested Core function: current
   contents entry for a spine index), wired into both readers, edge hints.
2. **Selection menu**: custom capsule with colour dots, existing-highlight menu, rounded bands, outline
   note icon.
3. **Aa panel**: own card with swatches, stepper, segments, fonts.
4. **Contents and Notes**: themed sheets and rows, Delete swipe style.
5. **PDF**: see section 8.4 (it follows step 1, the bar).
6. **Handles**: drag handles for the selection (the riskiest; last, on its own).
7. Polish from use on the iPad.

## 7. Decisions needed

1. **Handles**: build them (step 6) or keep long-press-then-drag? Recommended: build, last.
2. **"Colour" in the menu**: drop it in favour of the dots (recommended), or keep both.
3. **Edge hints**: brief when the bar shows (recommended), never, or always.
4. **Fonts**: keep the system list (recommended) or bundle Literata / Source Serif Pro (a download,
   open licence, ~1-2 MB each).
5. **Notes right column**: chapter name (recommended) or the percentage.
6. **Chrome colour**: follow the reading theme (recommended) or always the library's light/dark.
7. **Bar over text**: keep covering the first lines while shown (recommended) or push the text down.

## 8. The PDF reader: the same reader, with separate pages (most books are PDFs)

### 8.1 Requirement
Exactly like the EPUB reader (same bar, icons, themes, tools, panels, menus, notes, highlights,
page turns). The only difference: the vertical scroll shows separate pages (sheets), not one
continuous column of text. All features and all six themes.

### 8.0 What KyBook does (read from its binary on Dec 20; ideas only, none of its code)
- **Engine**: PDFium (a 3.2 MB armv7 framework), for drawing *and* text. Each page has a text page:
  character count, the character at an index, the index at a point, the box of a character, the
  boxes of a range, search by pattern, plus the page's links and the document's outline.
- **Theme**: a render theme of just a *fore colour* and a *back colour* handed to the page renderer, so
  the page bitmap comes out already in the theme's ink and paper (not a separate overlay). The same
  theme object drives the text formats, so one theme list serves every format.
- **Selection and highlights**: one shared selection record for every format: (page or chapter id,
  position, length), where for a PDF the position and length are character indexes in that page's
  text. One shared "document view" base class draws the page picture, the note highlights (from the
  rectangles of each character range), the link rectangles and the selection, and uses the same
  selection unit (word snapping, a magnifier while dragging) and menu as the text formats: Copy,
  Mark, Note, Define, Translate, Share, Speak, Search. Fixed-layout formats (PDF, DjVu, comics) all
  share it.
- **Layout**: a vertical "roll" (a recycling scroll view with a height per page) and a paginated mode
  (one zoomable page per screen); pages are re-rendered at the new scale when a zoom ends; fit modes
  Text (margins cropped away), Width, Page; automatic margin cropping inside the engine.
- **Also**: contents from the PDF outline, search, text-to-speech from the page text.

What this changes in our plan: the design is confirmed (a text layer under page pictures, ranges
stored per page, rectangles drawn from the range), and two parts get simpler: highlights reuse the
record we already keep (section 8.4), and the theme is a two-colour map rather than my earlier
multiply-and-invert idea.

### 8.2 Why it looks and works differently today
- Built separately (milestone M6): a column of page pictures, a flat grey backdrop (#595959), the
  system navigation bar. The stock document-viewer look.
- The pages are pictures, so the reading themes cannot reach them (white on grey in every theme).
- The reader knows nothing about the *words* on a page, so it has no selection, highlights, Define,
  Copy, or quotes in Notes: only page bookmarks and pins.
- The generated PDF mockup came from my prompt asking for a grey backdrop and a white page.

### 8.3 What "the same" needs: a text layer
Everything word-based needs each page's text with the position of every character. iOS 9 has no
PDFKit. The two sample PDFs do have real text (checked with `pdftotext`: *The Broken Buddha* reads
cleanly; *Architecture: Form, Space and Order* too, except one font with no Unicode map, whose words
would not extract), so a text layer is feasible. Scanned PDFs (pictures only) have none: they keep
pins, bookmarks and themes, but no word selection or reflow.

### 8.4 Feature by feature (PDF page view)
| Feature | In the PDF reader |
|---|---|
| Bar, icons, edge hints, ribbon, page label, squash buttons | Same (shared `RDReaderBar`) |
| Six reading themes | As KyBook: the page is drawn through a two-colour map, **ink and paper** (dark pixels become the theme's ink, white pixels its paper, greys in between), so a dark theme needs no inversion and the paper is exact. Photos become two-tone. Backdrop = the theme's paper, a touch deeper; each page a sheet (6 pt corners, hairline border, no shadow). |
| Page turn: Curl / Slide / Scroll | Same. Scroll = the stack of separate sheets, 16 pt apart (the one stated difference). |
| Select text, handles, floating menu | Through the text layer: long press picks a word, drag by words, same capsule: Highlight, Note, Define, Copy, five colour dots |
| Highlights (5 colours), highlighter mode | By words through the text layer; drawn as rounded bands from the rectangles of the range. Stored in the **existing annotation store** exactly like an EPUB highlight: page number where the EPUB has the chapter, character range in that page's text, the quote, the colour, the note. So Notes, the library card counts, and quote repair work unchanged. |
| Notes, notes list | Quote text, note, colour dot, "p. 204"; Delete swipe; bookmarks |
| Contents | The PDF's own outline when it has one (many books do); else a list of pages |
| Bookmarks, reading place, library card ("Page 204 of 311", "107 pages left") | Same |
| Pins with a callout | Kept (also the only note tool on scanned pages) |
| Settings panel | Theme, Brightness, Page turn: same. Text size, line spacing, margins, font cannot change a fixed layout: **pinch zoom** instead, and the **Reflow** switch below (trimming margins was built and then dropped on Dec 20: not wanted) |
| Page scrubber with thumbnail bubble | PDF extra: useful in 300-page books |

### 8.5 Reflow view (dropped Dec 20: not wanted for PDFs; kept here for the record)
A switch in the Aa panel, "Reflow text". The PDF's text is rebuilt as paragraphs and chapters and
shown by the EPUB reader itself (same TextKit pages, text size, spacing, margins, fonts, themes and
every tool). The original layout is one tap away. Rebuilding needs: lines joined into paragraphs,
hyphenated words joined, running headers, footers and page numbers dropped, column order, chapters
from the outline (or fixed runs of pages without one). Limits: tables, figures, maths and multi-column
layouts reflow poorly; scanned PDFs cannot. Highlights are stored against the extracted text (page +
position), so they show in both views.

### 8.6 Getting text out of a PDF on iOS 9
- **A. Our own extractor** on `CGPDFScanner` plus our own font and Unicode-map handling. No new
  library or licence; but fonts, encodings and odd files are ours to get right, and it is the least
  reliable on strange PDFs.
- **B. MuPDF as a static library** (C, AGPLv3: fine for a personal app that is not distributed; sharing
  the app would mean offering its source). Gives character boxes, the outline, and fast rendering. It
  must be built for armv7 / iOS 9 with the Theos clang (it is portable C with a plain Makefile; the
  source tarball is about 50-60 MB and bundles its own dependencies) and adds a few MB to the app
  (KyBook's whole PDFium kit is 3.2 MB, so size is not the worry).
- **PDFium itself** (what KyBook uses; BSD licence, no AGPL) is the closest match, but it builds with
  Chromium's own build system, which expects Xcode on a Mac for iOS and has no ready armv7 build, so
  building it from this Linux machine is the harder road. MuPDF first.
- **Recommended: B, after a one-session spike**: build it, extract a page of each sample PDF on the
  iPad, measure time on the A5X and the size. If the spike fails, fall back to A. Either way the logic
  that is ours (word ranges, paragraph rebuilding, anchoring highlights, outline to chapters) is
  Foundation-only, host-tested, and sits behind a small interface so the extractor can be swapped.

### 8.6b Spike result (Dec 20 2026): MuPDF works on the iPad 3
MuPDF 1.25.6 was built for armv7 / iOS 9 with the Theos clang (no changes to its code; formats we do
not need switched off; build recipe in `/run/media/hery21/Backup/experiment/mupdf-spike/build.sh`, full
output in `spike-result.txt` there) and run on the iPad on both sample PDFs:

| Measure | Result |
|---|---|
| Added to the app | about 3.2 MB (the test app is 3.7 MB, ours 0.45 MB) |
| Memory | 11 MB at start, 21-23 MB after both books |
| Open a PDF | 6 ms (0.9 MB, 209 pages), 87 ms (56.6 MB, 466 pages) |
| Contents (outline) | 130 entries in 0.9 s for the 466-page book; *The Broken Buddha* has none |
| Text of one page | 4-88 ms; 12 ms/page average over 120 pages of the architecture book, 17.5 ms/page for the other: 120 pages in 1.4-2.1 s, a whole 400-page book in about 6-7 s |
| Drawing a page, 768 px wide | usually 80-140 ms (up to 350 ms for a picture page); at 2x 170-340 ms (up to 750 ms). Same range as today's drawing. |
| Character positions | per character quads in page points, top-left origin (e.g. a 11 pt header at x 72, y 38): exactly what highlight rectangles need |
| Readable text | *The Broken Buddha*: 215,915 characters in 120 pages, **0 unreadable**. *Architecture*: 8% of the characters in the first 120 pages are unreadable (U+FFFD), in headings, captions and some body pages (a font with no Unicode map); other pages 0%. Their positions are still known, so they can be highlighted, but their text (quote, Define, Copy, reflow) is lost. This is the file's fault: KyBook meets the same limit. |

Conclusions: go with MuPDF. Draw the pages with it too (not CoreGraphics), so the picture and the
text layer always agree on the page box. It has `fz_tint_pixmap(pix, black, white)`: it maps black to
one colour and white to another, which is exactly the ink and paper map of section 8.4, done in one
call after drawing. Reading a whole book's text takes seconds, so do it in the background the first
time a book is opened and keep it in a cache file next to the book's notes. Load the outline in the
background (it is the slowest call). Unreadable characters are dropped from reflowed text and shown
as a gap in quotes. Licence: MuPDF is AGPLv3; fine for this personal app; do not share the app
without offering its source. The libraries are about 9 MB of build output, so keep them out of git and
rebuild them with the build script.

### 7b. Built: the shared top bar (Dec 20)
`RDReaderBar` replaces the system navigation bar in both readers: a floating rounded bar in the
reading theme's paper and ink, a "‹ Library" button, the title over the chapter (EPUB: the contents
entry the reader is in, `RDLibraryQuery titleForSpineIndex:entries:`) or "Page n of N" (PDF), and
round icon buttons that shrink when pressed (EPUB: Aa, Contents, Highlighter, Bookmark, Notes; PDF:
Aa, Contents, Highlighter, Pages, Bookmark, Notes (Go to page was removed Dec 20; the bar is 52 pt tall)). The highlighter button fills with
the chosen colour while on; the bookmark icon turns red and solid when the page is bookmarked. A tap
in the middle shows or hides the bar; "‹" and "›" show faintly at the page edges for a moment when it
appears (where those edges turn pages). The system bar is never shown in the readers now.
### 7c. Built: the floating selection menu (Dec 20)
`RDSelectionMenu` replaces the system menu in both readers: a dark rounded bar above the selection
(below if there is no room) with a pointer. On a new selection: Highlight | Note | Define | Copy and
five colour dots; a dot highlights in that colour and becomes the colour Highlight uses from then on
(remembered). On a tapped highlight: Note | Copy | Remove and the dots (its colour ringed; a dot
changes it). There is no "Colour" word any more. It closes on any tap elsewhere, on scrolling and on
rotation. EPUB highlight bands have rounded corners now (the PDF's already had).
### 7d. Built: the Aa card (Dec 20)
`RDSettingsPanel` replaces the system table in a popover (that class is deleted): a rounded card
under the Aa button in the reading theme's colours, not dimming the page. Theme as six round swatches
(each the theme's paper with an Aa in its ink, the chosen one ringed), text size with round − and +
buttons around "20 pt", line spacing and margins and page turn as pill segments, a brightness slider,
and the fonts each in its own face with a tick. A PDF gets only theme, brightness and page turn. The
Aa button on the bar fills while the card is open; a tap outside, or turning the iPad, closes it.
### 7e. Built: the Contents and Notes sheets (Dec 20)
`RDThemedSheet` dresses the form sheets in the reading theme (paper bar, serif title, the theme's
accent for Done; 560 x 620). Contents: rows of 52 pt in Georgia, sub-entries in the system face, the
chapter being read bold on an accent tint, a disclosure arrow on rows that go somewhere. Notes: round
colour dots, quotes in Georgia italic, the note and place in small grey under it, a solid red ribbon
for bookmarks, swipe to delete as before. The sheets still close themselves on Done or after a pick.
### 7f. Built: drag handles, and the Pages screen in the theme (Dec 20)
After a long-press selection, a dot-and-stem handle sits at each end (`RDSelectionHandles`, the
theme's accent); dragging one takes its end to the word under the finger while the other end stays
(they may cross); the menu closes while dragging and comes back when it lifts. Both readers; a
selection still cannot cross a page. The PDF Pages screen's bar, thumbnails' numbers and current-page
ring follow the reading theme.
That completes the reader design in this plan (sections 4.1-4.7).

### 8.6c Built so far (Dec 20)
- **Look (P1)**: MuPDF drawing, six themes on pages, sheet pages, Aa panel for PDFs.
- **Text layer, stage 1 (P2)**: each page's text and character boxes are read in the background
  (`RDPDFDocument textOfPage:` into the Core `RDPageText`: hit-testing, words, one box per line);
  long-press a word to select it (drag to take in more words), then the same menu as the EPUB reader
  (Highlight, Colour, Note, Define, Remove, Copy); tap a highlight for its menu, tap a note icon to
  open the note; highlights are stored in the existing annotation store with the page number where an
  EPUB has the chapter; Notes lists them with the bookmarks and pins. A long press on blank page still
  pins a note. Also built: **Contents** (the PDF's own outline, read in the background the first time the
  button is tapped: about a second for a 466-page book) and the **Highlighter** (colour sheet, then one
  finger drags across text to highlight it and two fingers scroll or zoom; the button shows a tick).
  (Trim margins was built, tried and removed again on Dec 20: the user does not want pages altered.)
  **Page scrubber**: shown with the top bar (the small page label goes while it shows); drag the knob
  and a bubble gives the page number and a small picture of that page; lifting goes there. The
  position/page arithmetic is Core (`RDScrub`).
  The scrubber runs along the right edge for the vertical Scroll and along the bottom for Curl and
  Slide. **Note callout**: tapping a pin, or the ✎ icon of a highlight with a note (PDF and EPUB),
  shows the note in a small bubble with an Edit button (`RDNoteCallout`); Edit opens the editor.
  Not yet: drag handles, the new bar.

### 8.7 Build order for the PDF side
- **P0 Spike**: text out of the two sample PDFs on the iPad (timing, accuracy, size).
- **P1 Look** (after the shared bar): themed backdrop, sheet pages, ink/paper colour map per theme (done in the drawing code with CoreGraphics, or Core Image's false-colour filter; chosen when built), the PDF Aa panel.
- **P2 Text layer in the page view**: word hit-testing, selection, handles, floating menu, highlights,
  highlighter mode, Define and Copy, quotes in Notes.
- **P3 Scrubber and outline contents.**
- **P4 Reflow view.** (Dropped Dec 20: PDFs need no font or size changes.)
- **P5 Pin callout.** (Trim margins and Fit page: dropped.)
(The freehand marker strokes planned earlier are dropped, except possibly as a fallback for scanned
pages.)

### 8.8 PDF decisions
1. **Text layer**: spike MuPDF first (recommended; needs a source download), or write our own (A).
2. **Reflow view**: yes, after P2 (recommended), or never.
3. **Photos in themed pages**: two-tone like KyBook (recommended, simplest) or keep their colours (more work, later).
4. **Scrubber thumbnail**: with a preview picture (recommended) or the page number only.
