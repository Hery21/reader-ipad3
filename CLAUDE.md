# reader-ipad3: handoff context

Read this first. It records what was decided in the first planning session (on Windows, Dec 15 2026) so the next session can pick up without re-asking.

## Goal

A personal book-reader app for the user's own **iPad 3 (3rd gen, Apple A5X, 32-bit armv7, iOS 9.3.5)**. For the user's own PDF/EPUB files. No store, no accounts.

## Where we are

We are in the **feasibility test** stage. The requirements below are agreed in conversation but not yet written up as a design doc, and they are not formally approved. Nothing has been compiled yet.

This repo holds a **throwaway hello-world test** that answers one question: can we build a 32-bit iOS 9 app on Linux, without a Mac, and install it on the iPad?

- `Makefile`: Theos app, `TARGET := iphone:clang:9.3:9.0`, `ARCHS := armv7`, Objective-C with ARC.
- `main.m`: one screen. A `UIWebView` on sepia "paper", which is how the reader would render EPUB.
- `Resources/Info.plist`: iPad only, `MinimumOSVersion` 9.0, requires `armv7`.
- `build-ipa.sh`: runs `make`, checks that the binary is ARM, prints the min-OS load command if `otool` exists, and zips `Payload/HelloPad.app` into `HelloPad.ipa`.

## Next steps (on Ubuntu)

1. Install Theos: `bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"`. It needs sudo, which the user runs.
2. Add the **iOS 9.3 SDK**. The installer only adds the latest SDKs. Try `$THEOS/bin/install-sdk` with 9.3 (unverified that it accepts this). Otherwise copy `iPhoneOS9.3.sdk` from https://github.com/theos/sdks into `$THEOS/sdks/`.
3. `./build-ipa.sh`. **Main risk:** nobody has confirmed that Theos's Linux toolchain (L1ghtmann llvm) can link armv7. If it fails, the next fallback is cctools-port (https://github.com/tpoechtrager/cctools-port), which does support armv7.
4. Install xtool (https://github.com/xtool-org/xtool). Then run `xtool auth`, which the **user** does with a throwaway Apple ID; Claude must not type passwords. Then plug in the iPad and run `xtool install HelloPad.ipa`. On native Ubuntu, usbmuxd handles USB. Under WSL, usbipd is needed.
5. The test passes if the app opens on the iPad and shows "Running iOS 9.3.x". If it passes, go back to requirements, then a design doc, then a plan.

## Findings about xtool (from reading its source)

- **Building with xtool: no.** It is 64-bit only. `arm64-apple-ios` is the only device triple (`Sources/XToolSupport/SDKBuilder.swift`). It forces `UIRequiredDeviceCapabilities = arm64` (`Sources/PackLib/Packer.swift`). The default minimum is iOS 13 (`Sources/PackLib/Planner.swift`). It builds with the current Xcode SDK, which has no armv7. Swift on iOS 9 would also need a bundled runtime. Do not try to patch this.
- **Installing with xtool: probably yes.** `xtool install <ipa>` signs with a free Apple ID and installs over USB. The install code has handling for devices before iOS 9.3 (`Sources/XKit/Installation/ProfileManager.swift`). The signer is rcodesign. Its source switches to SHA-1 plus SHA-256 code directories when an app's min iOS is below 11, which is what iOS 9 needs. This is read from source and untested on a device.
- **Free Apple ID costs:** each signing revokes existing free certificates, which breaks other sideload tools on the same ID. Apps expire after 7 days and must be re-installed.

## Ruled out

- **A Mac with Xcode 13.x:** Xcode 13 is the last version that builds armv7, and it needs macOS 11/12. The user has no Mac, and GitHub Actions no longer offers macOS 12.
- **A macOS VM:** unofficial, and Apple's license restricts it.
- **A web app (PWA) on Safari 9:** no service workers and weak file and storage support.
- **Swift:** not viable for armv7 on iOS 9.

## Agreed requirements (draft, v1 unless marked)

- **Library:** a list or grid of books, with title, cover and progress. Import through iTunes/Finder file sharing or "Open in…", since iOS 9 has no file picker.
- **Reader:** **scroll** mode and **paged (horizontal)** mode. Remembers the last position. For EPUB, store the position as a text location, not a page number, so it survives font changes and rotation.
- **Themes:** about 6 **preset text/paper combinations**, like KyBook: White, Sepia, Gray, Dark, Black, Night. There is no separate text and paper color picker.
- **Font settings (EPUB):** family, size, line spacing, margins.
- **Formats:** EPUB, rendered as HTML in a web view, with full features. PDF on iOS 9 has no PDFKit (that is iOS 11+), so PDF is **view-only**, with bookmarks and "note pins" on a page. There are no text highlights on PDF.
- **Highlights:** select text, then pick one of 4–5 colors. Tapping a highlight lets you change its color, add a note, or delete it.
- **Inline notes:** select text, tap **Note**, and a popup editor appears. The text gets highlighted, and a **note icon appears in the margin beside that paragraph**. Tapping the icon reopens the popup to read, edit or delete. Several notes in one paragraph stack into one icon that opens a list. Notes anchor to the text, not to a page.
- **Bookmarks:** one tap, with an optional label.
- **Annotations list per book:** tapping an entry jumps to it. Plus a table of contents.
- **v2:** in-book and library search, collections, reading status, export of highlights and notes as Markdown, backup and restore, dictionary, text-to-speech, two-page landscape spread.
- **Out:** cloud sync, stores, DRM, MOBI/AZW.
- **Watch for:** speed on the iPad 3 (1 GB RAM), with large or image-heavy PDFs.

## Working style the user expects

- Focus on requirements before code. Brainstorm, then a design doc, then the user's approval, then a plan.
- Keep solutions minimal (the "ponytail" mode is on). Say what was skipped and what is unverified.
