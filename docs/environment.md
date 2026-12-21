# Environment, device and tooling notes

Everything about *this machine and this iPad* that is not in the code. Written Dec 2026; the iPad is the user's own.

## The machine

- Ubuntu 26.04 ("resolute"), x86-64, native (not WSL). The user runs anything that needs `sudo`; Claude never types passwords.
- **Theos** at `~/theos` (`THEOS=~/theos` is exported in `~/.bashrc`; non-interactive shells need `export THEOS=~/theos`; `build-ipa.sh` defaults it). Toolchain: L1ghtmann LLVM 11 for Linux, links armv7 fine. Installed with a patched copy of the Theos installer (Ubuntu renamed `libxml2` to `libxml2-16`); run the installer as a normal user.
- **iOS 9.3 SDK** at `~/theos/sdks/iPhoneOS9.3.sdk` (`install-sdk iPhoneOS9.3`). It needs two fixes, both outside the repo; redo them on a fresh install:
  - `usr/lib/system/liblaunch.tbd` is missing, though `libSystem.tbd` re-exports it: add an empty stub tbd.
  - `usr/lib/system/libsystem_platform.tbd` lists only `__platform_*` names, so `memcpy`, `memmove`, `memset`, `bzero`, `memcmp`, `memchr`, `strcmp`, `strchr`, `strncmp` fail to link ("Undefined symbols: _memset"). They exist on the device. Add them to the stub's `symbols:` list (original kept as `.orig`).
- Host test dependencies: `sudo apt install gobjc libgnustep-base-dev gnustep-make zlib1g-dev`; Node 22 with `npm install` (jsdom, dev only). Host Core tests compile with the Theos clang as x86-64 against GNUstep and gcc's libobjc, so **no ARC and no blocks runtime**; see "Core rules" in `plan.md`.
- Linker prints many "building for iOS, but linking in .tbd file built for iOS Simulator" warnings. Harmless.
- `git` has no identity configured. Commit with `git -c user.name=Hery21 -c user.email=Hery21@users.noreply.github.com commit ...` (matches the first commit), plus the `Co-Authored-By` trailer the harness asks for.
- The session scratchpad (`/tmp/claude-1000/s/.../scratchpad`) is **cleaned between sessions**. Anything worth keeping lives in the repo (`tools/`).
- The same iPad is also used by another project (`/run/media/hery21/Backup/experiment/CTML-screen-extender`, a separate Claude session that installs a `.deb` over SSH). That session once restarted `usbmuxd`, which drops USB for everything else. If `deploy.sh` or `idevicesyslog` suddenly fails, check `idevice_id -l`.

## The iPad

- **iPad3,3** (3rd gen, cellular, A5X, 32-bit armv7, 1 GB RAM, 2048x1536 retina), **iOS 9.3.6 (13G37)**.
- **Jailbroken with Carbon**, which must be **re-run after every reboot** (fake-signed apps only open while jailbroken). Cydia works; adding new sources fails with "Verification Error" (cause unknown), built-in sources are fine.
- **AppSync Unified 116.0** installed (the `iphoneos-arm` `.deb` from github.com/akemin-dayo/AppSync, copied over and installed with Filza). With it, the `ldid` fake signature Theos makes is enough: no Apple ID.
- **xtool does not work on this iPad** (it is in `~/.local/bin/xtool` but unused): free-Apple-ID installs fail at the device's online authorization (`online-auth-agent: Could not find device identity, error -25300`, then `installd: MIS: Auth agent contact failure`, code `0xe800800d`). The keychain has no device identity; why is unknown (the only other report is a device with bypassed activation). Even if it installs, it spends the free certificate for nothing now. It also needs the anisette host `mac-ani.jkcoxson.com`; Tailscale's DNS failed to resolve it (`sudo tailscale set --accept-dns=false`). Moot now.
- OpenSSH is installed from Cydia but port 22 stayed closed on this project's attempts. Not needed.
- **Installing:** `./deploy.sh` = `build-ipa.sh` + `ideviceinstaller install Reader.ipa` over USB. No SSH, no network, no password.
- **Files over USB:** `afcclient put/get/ls/rm/mkdir` reach `/var/mobile/Media/`. `afcclient --documents <bundle id>` (house_arrest) is **refused** for this fake-signed app. The sandboxed app can read and write `/var/mobile/Media/` (verified), so the book inbox is `/var/mobile/Media/451/Inbox/`. `deploy.sh --tests` also uses `/var/mobile/Media/451/run-tests` and `test-results.txt`.
- **Installed apps of ours:** `dev.local.reader` (display name "Vidya", formerly "451"). The old HelloPad and Spikes apps were uninstalled.

## Reading what the app does

- Live log: `idevicesyslog --syslog-relay -m 'RD '` (the default mode is iOS 10+ and fails). It **replays recent history when it connects**, so you can read what happened while nobody was recording: run it for ~15 s with `-o file`.
- Long recordings are started in the background (`timeout 1500 idevicesyslog ... &` via the tool's `run_in_background`); they end with exit code 124 when the timeout hits, which is not an error.
- Crash reports: `idevicecrashreport -e -k <dir>`, then look for `Reader-*.ips`. `0x8badf00d` means the main thread was blocked too long (the watchdog killed the app).
- App log lines start with `RD`: `RD page says <kind> <json>` (every message from the page, with inner size, strip width, timings), `RD moving to chapter N`, `RD rotating`, `RD rotation took N ms`, `RD renderer: ...`.
- Core tests on the device: `./deploy.sh --tests`, open the app once, read `idevicesyslog -m RDTEST` or `afcclient get /451/test-results.txt`.

## Facts about iOS 9 / UIWebView learned the hard way

- **All UIWebViews in an app share one web thread.** `stringByEvaluatingJavaScriptFromString:` blocks the main thread until that thread is free, so a second web view doing a layout or paint makes the reader's own calls wait (slow chapter changes, and a rotation during that killed the app with `0x8badf00d`).
- The iPad 3 **paints a page only when it scrolls into view** and then forgets it: 250-450 ms per page in portrait, ~1.1 s in landscape. Unpainted tiles show the web view's background (so paint it the paper colour or you see dark bars).
- A page laid out in CSS columns is `strip = [empty screen][page 0]...[page n-1][empty screen]`; the web view's own `UIScrollView` (`pagingEnabled`) pages it smoothly (0 slow frames); paging by CSS transform drops 9% of frames. `document.documentElement.scrollWidth` is a fair strip width; `body.scrollWidth` is not. The last character of a chapter is usually collapsed whitespace with no box: measure the last *visible* character.
- iOS only delivers `click` for elements it thinks are clickable (`cursor: pointer` on `<html>`), and paints a grey tap highlight on them (turn it off). Scroll indicators look like dark bars while swiping: turn them off.
- Two JS navigations in one turn lose the first: post messages through one hidden iframe each.
- The native text selection overlay does not reflow when the layout changes: clear the selection on a layout change. `UIMenuController` custom items ("Highlight", "Note") do appear next to Copy/Define/Share.
- A cover styled `height: 98%` has nothing definite to be 98% of in a fixed-height column: cap every image at the page size.
- PDF: `CATiledLayer` redraws the whole page per tile (slow); draw whole pages to bitmaps on one background queue (~0.7 s/page for an image-heavy 59 MB book, 30-60 ms for a text book, memory fine). A quarter-size preview costs as much as a full page (the cost is decoding, not pixels). Retain a `CGPDFPage` for as long as anything draws it (use after free crashed it).

## Ruled out

- A Mac with Xcode 13.x (needs macOS 11/12; the user has no Mac; GitHub Actions dropped macOS 12). A macOS VM. A PWA on Safari 9. Swift on armv7/iOS 9. Patching xtool to build 32-bit.
