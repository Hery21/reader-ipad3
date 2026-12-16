# reader-ipad3: handoff context

Read this first. It records what was decided in the first planning session (on Windows, Dec 15 2026) so the next session can pick up without re-asking.

## Goal

A personal book-reader app for the user's own **iPad 3 (3rd gen, Apple A5X, 32-bit armv7, iOS 9.3.5)**. For the user's own PDF/EPUB files. No store, no accounts.

## Where we are

We are in the **design** stage. **The feasibility test passed (Dec 16 2026):** HelloPad, built on Linux with Theos, runs on the iPad and shows "Running iOS 9.3.6". The working install route is jailbreak + AppSync, not a free Apple ID: see "Feasibility test results". The design is approved (**`docs/design.md`**) and the plan is written (**`docs/plan.md`**). **M1 (spikes) is done**: results are in `docs/design.md` §5 (native paging, bitmap PDF pages, media-folder inbox `/var/mobile/Media/451/Inbox/`, reading-position rule). The `spikes/` app is throwaway and is deleted when M2 starts (git history keeps it). **M2 (Core logic) is done**: 144 tests, passing on the host and on the iPad (`./deploy.sh --tests`, see plan.md). `make check` before every commit. Next: M3, the EPUB reader (UI). The user asked for best practice, good code convention and **TDD**: the plan's "How we work" section is binding.

**M0 (test harness, repo restructure) is done.** The repo is now the Reader app skeleton:

- `Makefile`: Theos app `Reader` (armv7, ARC), builds `src/UI/*.m` and `src/Core/*.m`. Also `make test`, `make test-core`, `make test-web`, `make format`, `make format-check`.
- `src/UI/main.m`: placeholder screen from the feasibility test. `src/Core/` is empty; Core logic goes there, test-first.
- `tests/core/`: ObjC tests and the `RDTest.h` runner, built for the host by `tests/Makefile` (Theos clang + GNUstep, no ARC; see the "Core rules" in `docs/plan.md`). `tests/web/`: node + jsdom tests (`npm install` once).
- `build-ipa.sh` builds `Reader.ipa`; `deploy.sh` builds and installs it with `ideviceinstaller`. Bundle id `dev.local.reader` (a placeholder).

## How to work in this repo now

- `make check` = format check + host tests (Core in ObjC/GNUstep, web in node) + device build. Run it before every commit; commit with `subsystem: imperative` messages.
- Core code follows the host-runtime rules in `docs/plan.md` (no blocks, no `@YES`, no `[i]` subscripts, ivars declared in the `@interface`, explicit `@synthesize`).
- Check new tests by breaking the code they guard and confirming a test fails.
- `./deploy.sh` installs; `./deploy.sh --tests` also runs the Core tests on the iPad. The iPad must be jailbroken (Carbon) first. xtool is not used.
- In clang-format, properties print as `@property (nonatomic, ...)` with a space.

## Next steps (on Ubuntu)

1. Install Theos: `bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"`. It needs sudo, which the user runs.
2. Add the **iOS 9.3 SDK**. The installer only adds the latest SDKs. Try `$THEOS/bin/install-sdk` with 9.3 (unverified that it accepts this). Otherwise copy `iPhoneOS9.3.sdk` from https://github.com/theos/sdks into `$THEOS/sdks/`.
3. `./build-ipa.sh`. **Main risk:** nobody has confirmed that Theos's Linux toolchain (L1ghtmann llvm) can link armv7. If it fails, the next fallback is cctools-port (https://github.com/tpoechtrager/cctools-port), which does support armv7.
4. Install xtool (https://github.com/xtool-org/xtool). Then run `xtool auth`, which the **user** does with a throwaway Apple ID; Claude must not type passwords. Then plug in the iPad and run `xtool install HelloPad.ipa`. On native Ubuntu, usbmuxd handles USB. Under WSL, usbipd is needed.
5. The test passes if the app opens on the iPad and shows "Running iOS 9.3.x". If it passes, go back to requirements, then a design doc, then a plan.

## Feasibility test results (Ubuntu 26.04, Dec 15 2026)

The iPad is actually an **iPad3,3 (cellular), iOS 9.3.6 (13G37)**.

- **Building: works.** Theos on Linux links armv7. `build-ipa.sh` gives a `Mach-O armv7` binary, `LC_VERSION_MIN_IPHONEOS` 9.0, SDK 9.3. Lots of "linking .tbd built for iOS Simulator" linker warnings are harmless.
- Gotchas hit on the way:
  - The Theos installer asks apt for `libxml2`, which Ubuntu 26.04 renamed to `libxml2-16`. A patched copy of the installer fixed it. Run the installer as a normal user, not with sudo.
  - `install-sdk iPhoneOS9.3` works. That SDK lacks `usr/lib/system/liblaunch.tbd`, which `libSystem.tbd` re-exports, so linking failed. An empty stub tbd was added to `~/theos/sdks/iPhoneOS9.3.sdk` (outside the repo).
  - The same SDK's `usr/lib/system/libsystem_platform.tbd` is missing the public `_memcpy`, `_memmove`, `_memset`, `_bzero`, `_memcmp`, `_memchr`, `_strcmp`, `_strchr`, `_strncmp` (only the `__platform_*` names are listed), so any code that calls them fails to link ("Undefined symbols: _memset"). They exist on the device. Fixed by adding them to that stub's `symbols:` list (original kept as `libsystem_platform.tbd.orig`). Redo this on a fresh SDK install.
  - Theos's finished bundle is `.theos/obj/HelloPad.app`. `.theos/obj/armv7/HelloPad.app` is an intermediate with no Info.plist, and xtool rejects it as `invalidApp`. `build-ipa.sh` now packages the right one.
  - xtool is the AppImage at `~/.local/bin/xtool` (1.24.0). Its signer is **zsign**, not rcodesign. It needs the anisette host `mac-ani.jkcoxson.com`. Tailscale MagicDNS failed to resolve that host, and `tailscale set --accept-dns=false` worked around it. xtool crashes inside Claude's Bash sandbox (`epoll_ctl` EPERM), so the user runs `xtool install` in their own terminal.
  - The `idevicesyslog` default service is iOS 10+. Use `idevicesyslog --syslog-relay` for iOS 9.
- **Installing with a free Apple ID (xtool): blocked on this iPad.** The first install succeeded, but **Verify App** in Settings failed ("needs internet"). Every reinstall since fails at the device's verification stage (`0xe800800d`). The iPad log shows the cause: `online-auth-agent: MIS: Could not find device identity, got error -25300` and then `installd: MIS: Auth agent contact failure`. The iPad's keychain has no device identity, so free-developer-certificate apps can't be authorized. The iPad reports itself as normally activated. The reason the identity is missing is unknown. The only other report found with this signature is a device with bypassed activation (github.com/overcast302/hacktiv8/issues/48).

- **Installing via jailbreak: works. This is the route we use.**
  - The iPad is jailbroken with **Carbon** (re-run after every reboot; fake-signed apps only open while jailbroken). Cydia works, but adding new sources fails with "Verification Error" (cause unknown; the akemi.ai certificate chains to GlobalSign Root CA, which iOS 9 trusts). Packages from the built-in sources install fine.
  - **AppSync Unified 116.0** (`iphoneos-arm` .deb from github.com/akemin-dayo/AppSync releases) is installed. Theos's `ldid` fake-signature is then enough. No Apple ID needed.
  - **Deploy loop:** `./build-ipa.sh && ideviceinstaller install HelloPad.ipa`, over USB. It works from Claude's sandbox and needs no Apple ID or network. The fallback is `afcclient put` into `/Downloads/`, then installing from Filza on the iPad.
  - `xtool install` also works now, but only because AppSync skips the iPad's checks; the device identity is still missing. Don't use xtool: it spends the free Apple ID's certificate and adds a 7-day profile for nothing.
  - OpenSSH is installed from Cydia, but port 22 stays closed even after a reboot and re-jailbreak. A tunnel over USB through usbmuxd was written for it (a small Python `ssh` ProxyCommand, kept only in the session scratchpad). SSH is no longer needed for deploys.

## Findings about xtool (from reading its source)

- **Building with xtool: no.** It is 64-bit only. `arm64-apple-ios` is the only device triple (`Sources/XToolSupport/SDKBuilder.swift`). It forces `UIRequiredDeviceCapabilities = arm64` (`Sources/PackLib/Packer.swift`). The default minimum is iOS 13 (`Sources/PackLib/Planner.swift`). It builds with the current Xcode SDK, which has no armv7. Swift on iOS 9 would also need a bundled runtime. Do not try to patch this.
- **Installing with xtool: probably yes.** `xtool install <ipa>` signs with a free Apple ID and installs over USB. The install code has handling for devices before iOS 9.3 (`Sources/XKit/Installation/ProfileManager.swift`). The signer is zsign (1.24.0). (An earlier note said rcodesign; that was wrong for this version.) Signing and install worked on the device; the block was the iPad's online authorization, see above.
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
- Test-first: red, then green, then refactor, one commit per behaviour. Core logic stays Foundation-only so it can be tested on the host; see `docs/plan.md` §1.
- Keep solutions minimal (the "ponytail" mode is on). Say what was skipped and what is unverified.
