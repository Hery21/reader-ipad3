# How the KyBook 2 (v1.2.8) reader works, and how to build your own for iPad 3

Source: static analysis of the IPA. I unzipped it, read the bundled CSS, JSON and .strings files, and dumped Objective-C class, ivar and method metadata from the armv7 main binary and its 13 embedded frameworks.
Everything below comes from names, types and resources. **No code was decompiled or run**, so the algorithms inside the methods are inferred from their signatures.

---

## 1. The big picture

KyBook has **two rendering engines** and picks one per format:

| Family | Formats | Engine | Page = |
|---|---|---|---|
| **Reflowable text** | EPUB, FB2/FBZ, MOBI/AZW3/PRC, TXT, RTF, KyBook `.kb`, (DOCX/HTML import) | Own HTML parser + **libcss** (NetSurf) → `NSAttributedString` → **TextKit** (`NSLayoutManager`) | one `NSTextContainer` |
| **Fixed layout** | PDF, DjVu, CBZ/CBR/CBT | **PDFium**, **DjVuLibre** (`ddjvu_*`), image decoding from zip/rar/tar | one rendered bitmap |
| (web) | URLs/HTML pages | `UIWebView` (`RockBookWebController`) | browser scroll |

The same layering applies to every format:

```
RockXxxFormat        – detects/parses the file          (cfg/fileformats.json maps ext/mime → format)
RockBookAdapterXxx   – turns it into chapters/pages     (Epub, Fb, Mobi, PlainText, RTF, Pdf, Comics, Audio, Web)
RockBookXxxPaginateController – UIPageViewController that serves page view controllers
RockBookXxxPageController     – one page on screen
RockBookConfTheme / ConfText / ConfPage / ConfDocument / ConfComics – user settings
```

---

## 2. Reflowable books (EPUB / FB2 / MOBI / TXT / RTF)

### 2.1 Import: convert once, cache to disk
`RockBookAdapterText` has `+bookAdapterText:bookFmt:filePath:progress:error:`, `+richTextFolder:`, `+saveRichText:itemPath:destFolder:`, `+chaptersPath:` and `+anchorsFolder:`.
→ When a book is opened the first time, **each chapter is parsed into a `KxRichText` tree and archived to disk (NSCoding)**, together with a chapter list and an anchor map (for links and footnotes). Later opens skip the parsing.

Per-format front ends:
- **EPUB**: own parser (`RockEPubContainerParser` reads container.xml, `RockEPubPackagedParser` reads the OPF manifest/spine/guide, `RockEPubNavParser` reads NCX/nav). One spine item becomes one `RockBookTextEpubChapter`.
- **FB2**: `RockFB2Format` / `RockBookAdapterFb`. FB2 XML is mapped onto HTML-ish nodes with classes like `.title`, `.epigraph`, `.poem`, `.stanza`, `.v`, `.annotation`, `.emptyline` (see `fb2/style.css`).
- **MOBI/AZW3**: `KxMobiKit` wraps **libmobi** (`MOBIData`, `MOBIPart`, `MOBIExthHeader` structs) and pulls out HTML parts plus the TOC. DRM is detected (`hasDRM`, `setDevicePID:`).
- **TXT/RTF**: `RockBookAdapterPlainText` / `RockBookAdapterRTF`.

### 2.2 HTML + CSS → attributed string (`KxRichTextKit`)
- `KxHTMLParser` builds the DOM.
- `KxCSSStylesheet` / `KxCSSSelectContext` wrap **libcss** (`css_stylesheet`, `css_computed_style`, `lwc_string` = libwapcaplet). Up to three stylesheets cascade:
  1. **default sheet**: `epub/style.css`, `fb2/style.css` or `mobi/style.css` (a UA stylesheet: block/inline display, h1–h6 sizes, margins)
  2. **book's own CSS** (can be switched off: `disablePageStyles` / `passBookStyles`)
  3. **user sheet** (`userStyle` in text settings, `setupUserStylesheetWithPath:`)
- Computed styles become `KxRichTextStyle` (font family, size, style, colours, decoration, baseline, kerning) and `KxRichTextBlockStyle` (an `NSParagraphStyle` plus insets).
- `KxRichText -mkString:… / mkWithImage: / mkWithSVG: / mkWithTableAsImage: / mkWithAudio:` emits an `NSAttributedString`. Images, SVG (own `KxSVGRender` into a CGContext) and **tables (rendered to an image** or approximated with text, per the `renderTable` setting) become `NSTextAttachment`s.

### 2.3 Theme: a colour table fed into the CSS
The stylesheets use **colour names, not hex values**:
```css
a { color: accent; }
tr:nth-child(odd) { background-color: secondbackg; }
blockquote { border-left: 5px solid selection; }
```
`RockBookConfTheme` has exactly these fields: `accentColor, textColor, backColor, secondTextColor, secondBackColor, selectionColor`, plus `backgroundImage`/`patternColor` (paper textures in `/textures`). The theme is passed to the CSS parser as a **`colorTable`** (`+stylesheetWithURL:encoding:colorTable:error:`, `KxRichTextParameters.colorTable`), so `accent` resolves to the theme's accent colour at parse time.
→ **Changing the theme means rebuilding the attributed strings and laying them out again.** The page background is the theme's back colour or image (`RockBookTextPageController -setupBackground`).

For PDF and DjVu the theme is applied at **render time**: `PDFIUM_RenderTheme` / `KxDjvuRenderTheme` each hold just `foreColor` + `backColor`, so the page bitmap is recoloured (e.g. a night mode) instead of re-laid out.

### 2.4 Font size, line height, margins: the layout parameters
`RockBookConfText` fields: `fontName, fontSizeMod, lineHeightScale, lineSpacing, paraIndent, paraSpacing, justification, hyphenation, kerning, userStyle, renderTable, passBookStyles`.
They are bundled into `KxRichTextParameters initWithForeColor:fontFamily:fontSize:zoomScale:lineHeight:lineSpacing:textAlign:hyphen:paraSpacing:paraIndent:kerning:viewSize:colorTable:language:`.
- Font size is a **modifier** applied to CSS `medium` (`body { font-size: medium }` in every UA sheet), so the book's relative sizes (`em`, `%`, `smaller`) still work.
- Hyphenation uses TextKit: `setHyphenationFactor:` and `layoutManager:shouldBreakLineByHyphenatingBeforeCharacterAtIndex:`.
- Pinch-to-zoom text is supported in Curl mode (string `SCALE_TEXT_VIA_PINCH_HINT`), mapped to `zoomScale`.
- Fonts: system fonts plus downloadable ones (`cfg/fonts.json`: Lato, Bitter, Roboto, Liberation, Droid…), registered at runtime.
- Margins live in `RockBookConfPage` (`left/top/right/bottomMargin`, `hideHeader`, `hideFooter`) and set the page's text container size.

### 2.5 Pagination (the heart of it)
`RockRichTextChapterLayout` owns `NSTextStorage` + `NSLayoutManager` + a size + `pageHeight`, with these methods:
- `layoutForWidth:pageHeight:` → add `NSTextContainer(size: width × pageHeight)` objects until all text is laid out (`layoutManager:didCompleteLayoutForTextContainer:atEnd:`).
- `textRangeForTextContainerIndex:` → the character range of page N.
- `textContainerIndexForLocation:` → which page a character (bookmark or cursor) is on.
- `readProgressForLocation:`.

`RockRichTextLayouter` runs this **per chapter on a background `NSOperationQueue`** (`RockRichTextLayoutOperation`, `+operationQueue`). Before a chapter finishes, it uses `hintPageCount`/`hintHeight` from a cached `_layoutHint` dictionary as an **estimate**, so the slider and page numbers work immediately. `richTextLayouter:didLayoutChapter:` then fixes up the real counts.
Each chapter stores `firstPage` (global page index), so **page index ↔ (chapter, textContainerIndex)** goes through `chapterWithPageIndex:` / `pageWithIndex:chapter:textContainerIndex:`.

Positions are saved as a `RockBookCursor` (chapter href + character location), **not** page numbers, so a bookmark survives a font change. After re-layout, `pageIndexWithCursor:` finds the new page.

### 2.6 Drawing one page
`RockBookTextPageController` holds `chapter`, `textContainerIndex`, `confTheme`, `confPage`. Its content view (`RockBookTextViewBase`, `KxRichTextView`) draws only that container's glyphs from the shared `NSLayoutManager` in `drawRect:`. A **`CATiledLayer`** variant (`RockBookTextViewBaseTiled`) is used for large or zoomed pages.
Selection is fully custom (`KxRichTextSelectionUnit`, grabbers, loupe/magnifier images in `KxRichText.bundle`) because a non-editable TextKit view has no built-in selection. Highlights are drawn from `bezierPathForCharRange:drawMode:inTextContainer:`.

---

## 3. Page movement

`RockBookConfPage.pageTurn` is an enum with three modes (localized strings `PAGE_TURN_CURL / SLIDE / SCROLL`):

| Mode | How |
|---|---|
| **Curl** | `UIPageViewController(transitionStyle: .pageCurl)`, page-curl sound `sounds/pagecurl`. **Double-page spread in landscape** via `pageViewController:spineLocationForInterfaceOrientation:` (`pageSpreadInLandscape`). |
| **Slide** | `UIPageViewController(transitionStyle: .scroll)`, horizontal. |
| **Scroll** | Own `KxPageScrollView`: a vertical recycling scroll view whose items are pages with per-item heights (`heightForItemAtIndex`, `itemAtIndexCached`). Used for text and for PDF/DjVu "roll" mode (`RockBookPdfRollController`, `RockBookDjvuRollController`). |

The base `RockBookPaginateController` implements the `UIPageViewController` data source (`viewControllerBefore/After` → `pageWithIndex:forward:`), plus `selectPageWithIndex:animated:` and `setBookCursor:animated:`.
Navigation inputs, from `RockBookBaseController`: a tap recognizer (tap zones), left/right `UIScreenEdgePanGestureRecognizer` for side menus, `KxPageSlider`, TOC, and **auto-scroll** (`KxAutoScrolling`, with a dimmer view).
`KxFlip*` is a custom modal "flip" transition used for presenting screens. It is **not** the page turn.

---

## 4. Fixed-layout books

- **PDF**: `PDFIUM_Document`/`PDFIUM_Page`, rendered asynchronously (`AsyncPDFIUM renderDocument:pageIndex:options:theme:block:`) into a `UIImage`. `PDFIUM_RenderOptions`: `scale, fitMode (page/width/text), cropMargin, annotation, smoothOff, size`. Each page sits in a zooming `UIScrollView` (`RockBookPdfScrollView`) and is **re-rendered at the new scale when zooming ends** (`scrollViewDidEndZooming:` → `renderPage:zoomScale:`). It preloads the next page and keeps a page cache. Text for selection and search comes from PDFium's text page.
- **DjVu**: same design with DjVuLibre (`KxDjvuPage renderWithOptions:theme:`, `KxAsyncDjvu` + render cache, tiled view).
- **Comics**: `RockComicsZip/Rar/TarArchive` → `RockComicsImageLoader` (an operation queue that decodes images at screen size and scale, with an LRU `renderCache`). The background can adapt to the page colours (`adaptiveBackColor`).

---

## 5. Building your own for an iPad 3

**Constraints:** the iPad 3 stops at **iOS 9.3.5** and is 32-bit **armv7** (A5X, 1 GB RAM, 2048×1536 screen).
- You need an Xcode that still builds armv7 with a deployment target ≤ 9.3. **Xcode 13.x is the last one** (Xcode 14 dropped armv7 and iOS < 11). Xcode 13 needs macOS 11/12.
- No PDFKit (that's iOS 11+). Use **CoreGraphics `CGPDFDocument`** (built in, good enough), or PDFium like KyBook.
- `WKWebView` exists on iOS 8+, but memory is tight. KyBook's choice of native TextKit over web views is the right call on this hardware.

### Minimal plan that mirrors KyBook without writing a CSS engine
1. **EPUB**: unzip (e.g. ZIPFoundation or minizip), parse `container.xml` → OPF → spine with `NSXMLParser`.
2. **HTML → attributed string**: KyBook uses libcss to get theme colours and speed. The lazy route is `NSAttributedString(data:options:[.documentType: NSHTMLTextDocumentType])` per chapter, with **your own CSS string prepended**. Substitute theme colours into that string (`a{color:#c33} body{color:#222;background:#f4ecd8;font-size:20px;line-height:1.4}`), just as KyBook's `colorTable` does. Caveats: it must run on the main thread and it's slow on an A5X, so **convert once and cache** the result (`NSKeyedArchiver`) like KyBook's `richTextFolder`. Switch to libcss + your own builder only if this gets too slow.
3. **Paginate with TextKit**, one container per page:
   ```swift
   let storage = NSTextStorage(attributedString: chapter)
   let lm = NSLayoutManager(); storage.addLayoutManager(lm)
   var pages: [NSTextContainer] = []
   repeat {
       let tc = NSTextContainer(size: pageSize)   // view size minus margins
       lm.addTextContainer(tc); pages.append(tc)
   } while NSMaxRange(lm.glyphRange(for: pages.last!)) < lm.numberOfGlyphs
   // page i draws: lm.drawGlyphs(forGlyphRange: lm.glyphRange(for: pages[i]), at: margin.origin)
   ```
   Do this per chapter, lazily, and on a background thread (TextKit layout is safe off the main thread when the objects aren't attached to views).
4. **Page turning**: `UIPageViewController` with `.pageCurl` or `.scroll`. The data source returns a small view controller for (chapter, pageIndex). For a 2-page spread, return `.mid` from `spineLocationFor`.
5. **Save position as (chapter, character offset)**, never as a page number. After any font, margin or theme change, re-layout and jump to the page containing that offset.
6. **Theme** = `{text, background, accent, secondaryBackground, selection}`. Rebuild the CSS → re-convert (or just re-colour the attributed string's foreground attributes for speed) → re-layout.
7. **FB2**: XML → small HTML (map `<section>`, `<title>`, `<epigraph>`, `<poem>`, `<v>` to divs with classes) → same pipeline. **MOBI**: libmobi (C, builds for armv7) → HTML → same pipeline. **PDF**: `CGPDFPage` drawn into a zooming scroll view, re-rendered on zoom end, with a `CATiledLayer` for sharpness. **Comics**: unzip and show images. **DjVu**: DjVuLibre (C++, a bigger porting job, so leave it for last).

Order of value: EPUB → TXT → FB2 → PDF → comics → MOBI → DjVu.


## PDF in depth (added Dec 20 2026, from the class dumps of `KxPdfiumKit` and `RockBookPdf*`)

- **Engine**: PDFium in its own framework (`PDFIUM_Document`, `PDFIUM_Page`, `PDFIUM_TextPage`,
  `PDFIUM_OutlineItem`, `PDFIUM_Link`), 3.2 MB for armv7. Pages are rendered with
  `renderWithOptions:theme:`; options are scale, fit mode (page / width / text), crop margin,
  annotations, smoothing off; the theme is just a fore colour and a back colour.
- **Text layer** (`PDFIUM_TextPage`): `length`, `charAtIndex:`, `charIndexAtPoint:`, `string`,
  `stringWithRange:`, `boundsForCharAtIndex:`, `rectsWithRange:`, `boundsWithRange:`, `textBox`,
  `searchWithPattern:`. Pages also give links; the document gives an outline.
- **One shared selection record** for all formats: `RockBookSelection` = (href, position, length,
  progress). For a PDF the href names the page and position/length are character indexes in the page text.
- **One shared view for fixed layouts** (`RockBookDocumentView`, subclassed by `RockBookPdfView` and
  a CATiledLayer variant): draws the page image, the notes (rectangles from `rectsWithCharRange:`),
  link rectangles and the selection layer; uses the same selection unit (word ranges, magnifier) and
  menu as the text formats (Copy, Mark, Note, Define, Translate, Share, Speak, Search).
- **Modes**: a vertical roll (`RockBookPdfRollController` on a recycling `KxPageScrollView` with a
  height per page) and a paginated mode (`RockBookPdfPageController`, one zoomable page each); pages
  re-render when zooming ends; a page cache; thumbnails; search controller; speech from page text.
- **Configuration** is shared with the text formats: one theme object (back, text, second colours,
  selection colour...), one page conf, one document conf (fit mode, brightness...).
