# reader-ipad3 ("Vidya")

A personal EPUB/PDF reader for the user's own **iPad 3 (A5X, 32-bit armv7, iOS 9.3.6)**. Objective-C + a web view, built on Linux with Theos, installed over USB onto a **jailbroken** iPad. No store, no accounts. App display name **Vidya** (was 451; the on-device folder `/451` and the repo name stay), bundle id `dev.local.reader`.

## Read these, in this order

1. This file (rules, commands).
2. `docs/handoff.md` — **state of play**: status, code map, how the reader works, known problems, next steps, lessons.
3. `docs/environment.md` — this machine, the iPad, the SDK fixes, logs, iOS 9 / UIWebView facts.
4. `docs/design.md` (approved design, spike results) and `docs/plan.md` (milestones M0-M7, host-runtime rules).

## Where we are (Dec 19 2026)

M0-M6 are built (211 host tests): a **native EPUB reader** modelled on KyBook (`docs/kybook-reader-architecture.md`; the web-view reader was deleted on Dec 19, last in `746c770`), annotations (selection, highlights, notes, highlighter, bookmarks, notes list), the library grid with import, and the PDF reader. Most of it is seen working on the iPad; what is not is marked ☐ in `docs/device-checklist.md`. Next: walk those ☐ items with the user, a memory soak, then whatever the user asks (see handoff §7).

## Commands

- `make check` — format check + Core tests (host, ObjC/GNUstep) + device build. **Run before every commit.** `make test`, `make test-core`, `make format`.
- `./deploy.sh` — build and install on the USB-connected iPad (it must be jailbroken: re-run **Carbon** after every reboot). `./deploy.sh --tests` also runs the Core tests on the iPad (open the app once).
- iPhone (64-bit, experimental): `ARCH=arm64 tools/build-mupdf.sh` once, then `tools/build-phone.sh --install` (signs with xtool; free Apple ID, so it expires after 7 days). xtool is for the iPhone only.
- Books: `./push-book.sh book.epub ...` copies them to `/var/mobile/Media/451/Inbox/` over USB; the app imports them when it opens or comes back. "Open in..." from other apps also works (`application:openURL:options:`).
- Read the app on the device: `idevicesyslog --syslog-relay -m 'RD '` (replays recent history); crashes: `idevicecrashreport -e -k <dir>`. Details in `docs/environment.md`.
- Mutation check a guard: `python3 -I tools/mutate.py <file> "<label>" "<old text>" "<new text>"`.
- Commit with `git -c user.name=Hery21 -c user.email=Hery21@users.noreply.github.com commit ...` (no git identity is configured), subject `subsystem: imperative description` (`core`, `web`, `ui`, `build`, `docs`, `test`), plus the `Co-Authored-By` trailer the harness asks for. Keep commits small and meaningful.

## Rules for this repo

- **Test-first** (red, green, refactor). Core logic goes in `src/Core/`, **Foundation only**, so the host can test it. UI glue stays thin; check it on the device. Say plainly what is *built and tested* versus *seen working on the iPad*.
- **Host runtime limits** (Core and its tests): no blocks, no ARC-only code, no `@YES`/`@(n)` boxing, no `array[i]`/`dict[key]` subscripts, ivars declared in the `@interface` (`@private`), explicit `@synthesize`, no `CGSize` (use width/height numbers), `#ifdef GNUSTEP` where Foundation differs. Full list: `docs/plan.md` "Core rules".
- clang-format prints `@property (nonatomic, ...)` with a space and reflows long lines, which breaks text-matching patches: read the formatted line before patching.
- Never type or handle the user's passwords; `sudo` is the user's to run. Do not use xtool (see `docs/environment.md`). Do not copy other apps' code.
- Keep solutions minimal ("ponytail" mode); finish with what was skipped or unverified.

## Layout

`src/Core/` logic · `src/UI/` screens, TextKit layout and drawing · `tests/core`, `tests/fixtures` · `samples/` (gitignored real books) · `tools/` mutation helpers · `docs/` · `Resources/Info.plist` · `Makefile`, `build-ipa.sh`, `deploy.sh`.
