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

## 8. The PDF reader, redone (most of the books are PDFs)

### 8.1 Why it looks different today
- It was built separately (milestone M6) as a column of page pictures on a plain scroll view, with the
  system navigation bar and a flat grey backdrop (#595959): the stock "document viewer" look.
- The EPUB reader draws its own text, so the reading themes (Sepia, Night...) apply to it. A PDF is
  fixed pictures of pages: nothing about them is themed, so it stays white on grey in every theme.
- Text size, spacing, margins and font cannot apply to a PDF (the layout is fixed); the Aa panel is not
  even offered there.
- The PDF panel in the generated reference (grey backdrop, white page) came from my image prompt, which
  asked for exactly that, so it looks like Adobe/Chrome. It should be regenerated (prompt in the chat).
- Features: EPUBs have selection, five highlight colours, notes; PDFs have only page bookmarks and
  yellow pins. For a library that is mostly PDFs this is the biggest gap in feel.

### 8.2 Principle
Same bar, same themes, same colours, same tools, same panels as the EPUB reader. Only what a fixed
layout cannot do is left out (size, spacing, margins, font).

### 8.3 What it becomes
- **Backdrop** = the reading theme's paper, a touch deeper (about 4% darker) so each page reads as a
  sheet; the page is a sheet with 6 pt corners and a 1 pt hairline border (theme border colour), no
  shadow; 16 pt between pages in the scroll.
- **Page tone**: the theme is applied to the page picture itself, in the drawing step
  (`RDRenderPDFPageRegion`, blend modes in the bitmap context, no extra cost per frame):
  White = as is; Sepia and Gray = the page multiplied by the paper colour (white becomes cream, ink
  stays); Dark, Black, Night = the page inverted and then fitted to the theme's paper and ink (white
  becomes the paper, black becomes the ink). Limit: photos invert too in the dark themes. Cached
  pictures are filed per theme; changing theme redraws the pages on screen (old picture shown until
  the new one is ready).
- **Bar**: the same `RDReaderBar`. Buttons: **Aa** (panel: Theme, Brightness, Page turn, and two PDF
  options: Trim margins, Fit width / Fit page), **Pages**, **Go to Page**, **Highlighter**, Bookmark,
  Notes; "Turn" moves into the Aa panel's Page turn row. Subtitle "Page 204 of 311".
- **Page scrubber** at the bottom while the bar is shown: a thin track (accent fill) with a draggable
  knob; dragging shows a bubble with the page number and a small thumbnail of that page, and jumps
  there on release. It replaces the small "204 / 311" pill, which stays as a brief label while scrolling.
- **Marker highlights** (new): with the Highlighter on, dragging a finger along the text draws a
  translucent marker stroke (about 16 pt thick, multiply blend, the five colours), straightened when
  nearly horizontal. Stored per page as strokes in page-relative coordinates, so they survive zoom and
  rotation. Tapping a stroke shows the same floating capsule as the EPUB reader (Note | Remove | colour
  dots). They appear in Notes with a colour dot, a small picture of the marked area (drawn from the
  page) and "p. 204". PDFs have no text selection on iOS 9 (no PDFKit), so a stroke marks an area, not
  words: no Define or Copy, and no search by quote. Reading the text itself from a PDF could come
  later but is unreliable for scanned books.
- **Pins**: kept, restyled (round accent pin with a pencil); a tap shows a callout with the note text
  and an Edit button, then the editor, as in 4.7's earlier plan.
- **Trim margins** (optional): many book PDFs have wide white margins, so the text is small on an iPad.
  Find each page's content box (look at a small drawing of the page, cached) and fit that to the width.
  The box-finding is pure arithmetic on pixel bytes, so it is tested on the host first.
- Curl and Slide page turns stay; each page in them is the same themed sheet.

### 8.4 Build order for the PDF side (after step 1, the shared bar)
- **P1 Look**: themed backdrop, sheet pages, page tone per theme (+ cache key), Aa panel for PDFs, bar.
- **P2 Scrubber** with the page bubble and thumbnail.
- **P3 Marker highlights**: Core store and tests first (strokes per page), then drawing, the highlighter
  mode, the menu, Notes rows with the area picture.
- **P4 Trim margins** (Core box-finder, tests first) and Fit page.
- **P5 Pin callout.**

### 8.5 PDF decisions
1. **Page tone in the dark themes**: invert whole pages (recommended, simple), or only offer it as an
   "Invert pages" switch.
2. **Marker highlights**: build them (recommended, P3) or leave PDFs without highlights.
3. **Trim margins**: yes (recommended; likely the biggest comfort gain for book PDFs) or later.
4. **Scrubber thumbnail**: with a preview picture (recommended) or number only.
