# Reader for iPad 3: implementation plan

Implements [design.md](design.md) (approved Dec 16 2026). Work in the order below. Every task is test-first and ends in a commit.

## 1. How we work

### TDD loop
1. Write one failing test for the next behaviour. Run it and **see it fail for the right reason**.
2. Write the least code that passes. Run it.
3. Refactor with the tests green.
4. Commit. One behaviour per commit, so history can be reverted piece by piece.

Fixing a bug starts with a test that reproduces it.

### Where each kind of code is tested
UIKit code can't be unit tested on Linux, and the device can't run a test loop unattended (no developer disk image on iOS 9, so `idevicedebug run` fails). So the code is split on purpose:

| Layer | Contents | Tested with | Where it runs |
|---|---|---|---|
| `src/Core/` | Foundation-only logic: SHA-1, zip, EPUB parsing, stores, location math | A small ObjC test runner built with GNUstep on the host | Linux host, in seconds |
| `web/` | `reader.js`, `reader.css`: anchoring, highlights, pagination maths | `node --test` plus jsdom | Linux host, in seconds |
| `src/UI/` | View controllers, the web view bridge. Kept thin, with no logic that could live in Core or `web/` | Manual checklist, `docs/device-checklist.md` | iPad |

Rules that follow from this:
- **`src/Core/` imports only Foundation and zlib.** No UIKit, no CommonCrypto. That is what keeps it testable on the host and the device with one source.
- Logic never goes into a view controller. If a view controller needs an `if` that matters, move it into Core or `web/` and test it there.
- Before a milestone is done, its UI is walked through on the iPad with the checklist. Host tests passing doesn't prove the UIWebView works.

### Core rules (a consequence of the host toolchain)
The host build uses the Theos clang against GNUstep's gcc runtime (the only one the Ubuntu packages support). It gives blocks, literals, generics and nullability, but **no ARC**. The app itself is built with ARC. So `src/Core/` must behave the same under both:
- No explicit `retain`, `release` or `autorelease`, and no `__weak` or `__strong`.
- Properties use `retain`, `copy` or `assign`, never `strong` or `weak`. Ivars are only assigned directly for primitive types.
- Never keep an autoreleased object in a plain ivar. Assign through the property setter.
- Objects created by `alloc`/`init` leak in host tests. That is accepted; the test process is short-lived.
- **No blocks** (the host has no blocks runtime): use plain functions and function pointers.
- No `@YES`/`@(n)` boxing and no `array[i]`/`dict[key]` subscripts: the host runtime mishandles them. Use `[NSNumber numberWithBool:]`, `objectAtIndex:` and `objectForKey:`. Dictionary and array *literals* are fine.
- Each test runs inside its own autorelease pool, which exposes dangling-pointer bugs.
- The host's legacy runtime has **no ivars in class extensions or `@implementation`, and no automatic property synthesis**. Declare every instance variable in the public `@interface` under `@private`, and give each property an explicit `@synthesize name = _name;`. For private state, prefer a plain `@private` ivar assigned from a `copy` over a property.

### Conventions
- **Objective-C:** ARC (the app; Core also follows the rules above), `NS_ASSUME_NONNULL_BEGIN/END`, class prefix `RD`, one class per file named after it, `@property` over ivars, lightweight generics on collections. Fallible methods return `nil` or `NO` with an `NSError **`. No force-unwrapping, no `@try`, no silent failures.
- **JavaScript:** ES5 only (iOS 9 Safari), `'use strict'`, one IIFE exposing a single `Reader` global, no dependencies in the shipped code.
- **Formatting:** `.clang-format` in the repo (the Theos toolchain ships `clang-format`). `make format-check` fails on a diff.
- **Comments** only for the why. Known shortcuts get `shortcut: <limit>, <when to upgrade>`.
- **Commits:** `subsystem: imperative description`, for example `core: parse EPUB spine`. Subsystems: `core`, `web`, `ui`, `build`, `docs`.
- **Dependencies:** none in the app. Dev-only: GNUstep (host Objective-C tests), Node 22 with jsdom (JS tests).

### Repo layout (after M0)
```
Makefile               Theos app (Reader)
Resources/Info.plist
src/Core/  src/UI/     Objective-C
web/                   reader.js, reader.css (copied into the bundle)
tests/core/            ObjC tests + RDTest.h runner     (run: make test-core)
tests/web/             node tests                        (run: make test-web)
tests/fixtures/        tiny hand-made EPUB/XHTML inputs
docs/                  design, plan, device checklist
samples/               real books and PDFs, gitignored
```
`make test` runs both suites. `make check` runs formatting, both suites and the device build; run it before every commit. Nothing is merged to main with a red test.

## 2. Milestones

### M0: harness and repo restructure
**Done when:** `make test` is green on a trivial test in each suite, and `make` still builds an installable IPA.
1. **You run:** `sudo apt install gobjc libgnustep-base-dev gnustep-make zlib1g-dev`. Then I build a hello test against GNUstep. *Risk:* GNUstep's Foundation differs from Apple's in corners (`NSXMLParser`, `NSJSONSerialization` formatting). If it is unusable, the fallback is a Core test runner on the device, and the loop gets slower and manual. I'll tell you if we get there.
2. `RDTest.h`, a runner of about 40 lines with `RDAssertEqual`, `RDAssertTrue` and a test-discovery macro. XCTest isn't available on Linux.
3. `tests/web` with Node's built-in test runner plus jsdom. The first test loads a fixture chapter and finds its text nodes.
4. Rename HelloPad into the `Reader` app (done) (`dev.local.reader`, a placeholder; see design §7). Move the code into `src/`. Keep `build-ipa.sh`. Add `.clang-format`, `make format-check`, `docs/device-checklist.md` (empty headings).
5. A deploy script `deploy.sh`: build, `ideviceinstaller install`.

### M1: spikes (done, see design.md §5 for the results)
Built `web/anchor.js` and `web/position.js` test-first (15 passing tests), plus a throwaway `Spikes` app with an unattended **Run all** suite. All four spikes passed with design changes, none of them a blocker. Decision gate: approved by the user before M2 (see below).

Carried into later milestones:
- **M3:** native `UIScrollView` paging, page count from the last visible character, paper-coloured web view, no scroll indicators or tap highlight, `<html>` clickable, a relayout hides the page for about 250 ms, and a layout change clears the selection. Reading position follows `web/position.js`.
- **M5:** the USB inbox is `/var/mobile/Media/451/Inbox/`, not `afcclient --documents` (refused for this app).
- **M6:** whole-page bitmaps, one serial render queue that draws the visible page first and drops stale work, retained pages and generation tokens, 1x scale by default. Expect about 0.7 s per image-heavy page.
- **M2 onward:** keep a "Run tests" row in a debug settings section that runs the device-only checks and logs JSON. It replaces typing results into chat.

### M2: Core logic (done)
All of it test-first, 144 tests, passing on the host **and on the iPad** (Dec 17 2026). Built: `RDSHA1`, `RDZipArchive` (stored and deflated entries, hostile and damaged input refused, safe extraction), `RDXMLElement`, `RDEPUBPackage` (metadata, spine, cover, EPUB 2 and 3 contents, safe href resolution), `RDLocation` and `RDBookProgress`, `RDAnnotationStore` (highlights, notes, bookmarks, PDF pins, position; atomic saves, corrupt files set aside, newer files untouched), `RDJSONFile` and `RDLibrary` (import, sort, progress, delete, recovery).

Every guard was checked by breaking it and watching a test fail. Known limits: atomic writes and a few arithmetic clamps cannot be observed by a host test; PDF titles come from the file name; a corrupt `library.json` means re-adding books by hand (their notes reattach, since ids are file hashes).

**Running the tests on the iPad:** `./deploy.sh --tests` builds the app with the Core tests inside (`make DEVICE_TESTS=1`) and places `/var/mobile/Media/451/run-tests`. Open the app once: it runs the tests, shows the report on screen, logs `RDTEST` lines (`idevicesyslog --syslog-relay -m RDTEST`) and writes `/451/test-results.txt` (`afcclient get`). Do this before calling a milestone done.

> **Dec 19:** EPUB rendering moved from `UIWebView` to native TextKit after the web view could not get smooth on the iPad 3 (see handoff.md and kybook-reader-architecture.md). The web-only parts of the M3/M4 items below (reader.js, jsdom tests, CSS columns, highlights by DOM spans) no longer apply; their native equivalents are built.

### M3: EPUB reader (UI) (done, native; see handoff.md)
Built: settings and CSS (`RDReaderSettings`), chapter loading with prepared HTML, scroll and paged modes (native paging with an empty screen at each end of a chapter), position save and restore, rotation, progress label, contents screen, links between chapters, the page-picture store, the paint check, and a background renderer. **Not built:** the settings panel (theme, font, size, spacing, margins, paged/scroll, brightness controls) and swiping past the end of a chapter in scroll mode. **Not yet smooth:** page painting on the iPad 3 (see handoff §6).
1. ~~`reader.css` and `ReaderSettings`~~ done. 2. ~~Reader screen, chapter navigation~~ done. 3. ~~Scroll and paged modes~~ built. 4. ~~Position, rotation, progress~~ built. 5. TOC done; **settings panel and brightness slider still to do.**

### M4: annotations (done)
1. Highlights: JS draws and removes them (jsdom tests), the selection menu item, the colour picker, tap-to-edit.
2. Notes: popup editor, margin icon placement, stacking several notes in one paragraph (the grouping logic is tested in `web/`).
3. Bookmarks.
4. The per-book annotations list, with jump-to.
5. Re-anchoring: when `quote` doesn't match at the stored offset, search nearby (tested).

### M5: library and import (done)
1. Grid UI with cover, title and progress, plus sort options and delete.
2. "Open in…" handler.
3. ~~Inbox scan on launch and on return to the foreground~~ done (`/var/mobile/Media/451/Inbox`).
4. `push-book.sh` on the Linux side (`afcclient put` into the inbox; `--documents` is refused for this app).
5. Cover extraction for EPUB, thumbnail for PDF.

### M6: PDF reader (done; pins and zoom detail not yet seen on the iPad)
1. Tiled page rendering with ±1 page kept in memory.
2. Thumbnail strip, jump to page.
3. Bookmarks and note pins (`x`, `y` normalised, tested in Core).
4. Memory check against the large sample from Spike D.

### M7: polish and acceptance (checklist written: device-checklist.md)
- Walk the whole checklist on the iPad, on both orientations.
- Profile against the design §4 budget: page turn under 100 ms, a typical book opens in under 1.5 s.
- Update `CLAUDE.md` and `design.md` with what was learned.

## 3. Risks and what we do about them
| Risk | Handling |
|---|---|
| GNUstep results differ from Apple's Foundation | Core tests also run once on the device before each milestone is called done (a "Run tests" row in a debug section of the settings screen, which writes results to `Documents/test-results.txt`, fetched with `afcclient`) |
| Paged mode too slow or janky in UIWebView | Spike A, then the JS-measured fallback |
| Selection menu can't be customised on iOS 9 | Spike B, then a floating toolbar of our own over the selection |
| Carbon jailbreak lost after a reboot | Accepted. Re-run Carbon before opening the app |
| A bug corrupts annotations | Atomic writes, a version field, `.bad` quarantine, and tests for each (M2.5) |

## 4. Not in this plan
Everything in design §2 "Out of scope" and the v2 list. No CI: there is no remote yet and the device can't be reached from one.
