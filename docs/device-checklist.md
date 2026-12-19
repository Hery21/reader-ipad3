# Device checklist

Walked through on the iPad (iOS 9.3.6, jailbroken, Carbon active) before a milestone is called done.
Run both orientations. Add a check here in the same commit as the feature it covers. Afterwards,
`idevicesyslog --syslog-relay -m 'RD '` replays what happened, and `idevicecrashreport -e -k <dir>`
fetches any crash.

✓ = seen working on the iPad (Dec 19 2026). ☐ = built, not yet seen.

## Install and library
- ✓ `./deploy.sh` installs the app; it opens without crashing.
- ✓ `./push-book.sh book.epub` puts a book in the inbox; opening the app adds it (a duplicate is
  recognised and cleared).
- ✓ The library is a grid of covers with title and progress ("New" for unopened books).
- ✓ Sort by Recent / Title / Added; the choice is remembered.
- ✓ Holding a book offers "Delete Book, Keep Notes" and "Delete Book and Its Notes".
- ☐ A PDF's cover is its first page.
- ☐ "Open in 451" from another app (Safari, Mail, a files app) adds an .epub or .pdf.
- ☐ Delete a book keeping its notes, add it again: its highlights and place come back.

## EPUB reader
- ✓ Opens at the saved place; progress % at the bottom of each page.
- ✓ Page curl by swipe and by tapping the outer fifth of either side; the middle shows the bar.
- ✓ The back of a curling page is in the theme's colour.
- ✓ Crossing chapters forwards and back has no visible wait.
- ✓ Rotating keeps the same text on screen (the page containing it).
- ✓ Contents jumps to a chapter; Done closes it.
- ✓ Settings ("Aa"): theme, text size A−/A+, line spacing, margins, brightness, font; A+ then A−
  returns to the same page; settings are remembered.

## EPUB annotations
- ✓ Long-press selects a word; dragging extends by whole words; pages do not turn meanwhile.
- ✓ Menu: Copy, Define (the first lookup takes seconds), Highlight, Note.
- ✓ Tapping a highlight offers Colour, Note, Remove; colours change.
- ✓ Notes: the editor opens; a margin icon appears; several notes in a paragraph share one icon
  with a count and a list.
- ✓ Highlighter: pick a colour first, drag to highlight, the bar stays, tap the button to stop.
- ✓ Bookmark marks the page with a ribbon; tapping it again on that page removes it.
- ☐ The ribbon is wider now (EPUB and PDF).
- ☐ Rotating (and changing the font size) in Curl or Slide shows the page with the most of what
  was on screen, not the page holding its first line; rotating back or A+ then A- returns to the
  same page.
- ☐ In the EPUB and PDF scrolls the ribbon is fixed in the top-right corner and shows only while
  most of a bookmarked page is on screen; Bookmark acts on that page.
- ☐ Aa → Page turn: Curl and Slide turn pages by swipe and edge tap; the choice is kept after
  closing the book; the highlighter and text selection still stop swipes.
- ☐ Page turn Scroll: one continuous column across chapters (no jumps when a chapter is added
  above or below); edge taps scroll a screen; the place comes back after closing, rotating and
  changing the font; hold to select, highlight, notes and the highlighter work on any page on
  screen; Bookmark marks the page at the top.
- ✓ Notes list: highlights, notes and bookmarks in reading order; tap jumps; swipe deletes.
- ☐ Highlights stay on their words after a font change and a rotation.
- ☐ (Repair) a highlight whose offsets drifted is still drawn on its quote. Only testable with a
  book whose text changed; not expected to happen.

## PDF reader
- ✓ Pages scroll smoothly; a page still being drawn shows white, never grey bars.
- ✓ Go to Page jumps; the page number shows at the bottom.
- ✓ The place (page and how far down) is kept when leaving and reopening, and after rotating.
- ✓ Text pages sharpen to retina a moment after appearing; image-heavy pages stay 1x.
- ☐ Turn (top bar) → Curl / Slide: one page at a time, swipe or edge tap; pinch zoom on a page;
  hold to pin, ribbons and pins show; Notes, Pages and Go to Page jump; rotate keeps the page;
  Zoomed in, dragging pans the page (does not turn it) and the visible part sharpens when you
  stop; zoom back out and swiping turns again.
  Scroll brings the column back at the same page. The choice is shared with EPUB's Aa.
- ✓ Bookmark adds a ribbon; Pages shows thumbnails (current page outlined, bookmarks marked); tap
  jumps.
- ☐ Holding a spot pins a note there; the pin stays put when zooming and rotating.
- ☐ Tapping a pin opens its note; emptying it removes the pin.
- ☐ Notes lists bookmarks and pins by page; tap jumps; swipe deletes.
- ☐ Zoomed in (pinch), the visible part sharpens a moment after the zoom or a scroll ends.
- ☐ Zooming out again, then rotating: no stray sharp pieces left over.

## Robustness
- ☐ Read a long book for a few minutes, cross many chapters, rotate several times: no crash, no
  memory warning in the log (`grep -i memory`).
- ☐ A large image-heavy PDF (The Broken Buddha): jump around with Go to Page and Pages; no crash.
- ☐ `./deploy.sh --tests`, open the app once: the Core tests pass on the iPad too (then
  `./deploy.sh` to put the normal app back).

## Library screen (Sunrise and Midnight, spec: `docs/library-ui-spec.md`)

- ☐ Light and dark look like the mockups (`docs/mockups/`); the sun/moon button switches and the
  choice is kept after closing the app.
- ☐ Greeting matches the time of day. Search narrows as you type (title or author, no accents
  needed); ✕ clears; "No books match" with its Clear button.
- ☐ One grid/list button (shows the view it switches to) switches the view and is remembered; the
  list shows cover, title, author, progress and "Last read: …".
- ☐ Tapping the search field does not move the page; the books can still be scrolled with the
  keyboard up; the filter opens our own panel (ticks on the chosen rows, tap outside closes).
- ☐ Theme button: yellow sun / grey-blue moon; tapping squashes the button and wipes the new theme in
  from the right; touches are ignored for that half second.
- ☐ Filter button: sort (6) and show (4) choices work, a ✓ marks the current ones, a dot shows on
  the button when they are not the defaults; remembered.
- ☐ "Continue reading" card appears only for a book in progress (hidden while searching and when
  nothing is in progress), shows the right percent ring and "Chapter n of m" / "Page n of m" (after
  the book has been opened once with this build), and opens the book at its place.
- ☐ Rotating: 5 columns landscape, 4 portrait; the search moves to its own line in portrait.
- ☐ Books without a cover get a flat coloured cover with a sun and hills; PDFs show their first page
  and a PDF tag. 25+ books scroll smoothly.
- ☐ Hold-to-delete, import from the Inbox and "Open in 451" still work; the reader's top bar still
  shows and hides, and coming back to the library hides the bar again without a flicker.
