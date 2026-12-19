# reader-ipad3 ("451")

A personal EPUB/PDF reader for the user's own **iPad 3 (A5X, 32-bit armv7, iOS 9.3.6)**. Objective-C + a web view, built on Linux with Theos, installed over USB onto a **jailbroken** iPad. No store, no accounts. App display name **451**, bundle id `dev.local.reader`.

## Read these, in this order

1. This file (rules, commands).
2. `docs/handoff.md` — **state of play**: status, code map, how the reader works, known problems, next steps, lessons.
3. `docs/environment.md` — this machine, the iPad, the SDK fixes, logs, iOS 9 / UIWebView facts.
4. `docs/design.md` (approved design, spike results) and `docs/plan.md` (milestones M0-M7, host-runtime rules).

## Where we are (Dec 19 2026)

M0-M2 done (222 host tests). **M3 changed direction on Dec 19**: the web-view reader could not get smooth on the iPad 3, so EPUBs now open in a **native reader** modelled on KyBook (`docs/kybook-reader-architecture.md`): `RDTextFlow` (Core) turns chapter XHTML into text + style runs with source offsets, `RDTextChapter` lays it out in pages with TextKit, `RDNativeReaderViewController` turns pages with a page curl. It is **built and installed but not yet verified on the iPad**. The web reader (`RDReaderViewController`, `RDPageStore`, `RDPageRenderer`, `web/`) is still in the tree, unused, until the native one is proven; then delete it. Next: verify with the user, then the settings panel, then highlights (TextKit selection is our own now, like KyBook's).

## Commands

- `make check` — format check + Core tests (host, ObjC/GNUstep) + web tests (node/jsdom) + device build. **Run before every commit.** `make test`, `make test-core`, `make test-web`, `make format`.
- `./deploy.sh` — build and install on the USB-connected iPad (it must be jailbroken: re-run **Carbon** after every reboot). `./deploy.sh --tests` also runs the Core tests on the iPad (open the app once).
- Books go in `/var/mobile/Media/451/Inbox/` (`afcclient put file.epub /451/Inbox/file.epub`); the app imports them when it opens.
- Read the app on the device: `idevicesyslog --syslog-relay -m 'RD '` (replays recent history); crashes: `idevicecrashreport -e -k <dir>`. Details in `docs/environment.md`.
- Mutation check a guard: `python3 -I tools/mutate.py <file> "<label>" "<old text>" "<new text>"` (Core) or `tools/mutate_js.py` (web).
- Commit with `git -c user.name=Hery21 -c user.email=Hery21@users.noreply.github.com commit ...` (no git identity is configured), subject `subsystem: imperative description` (`core`, `web`, `ui`, `build`, `docs`, `test`), plus the `Co-Authored-By` trailer the harness asks for. Keep commits small and meaningful.

## Rules for this repo

- **Test-first** (red, green, refactor). Core logic goes in `src/Core/`, **Foundation only**, so the host can test it. UI glue stays thin; check it on the device. Say plainly what is *built and tested* versus *seen working on the iPad*.
- **Host runtime limits** (Core and its tests): no blocks, no ARC-only code, no `@YES`/`@(n)` boxing, no `array[i]`/`dict[key]` subscripts, ivars declared in the `@interface` (`@private`), explicit `@synthesize`, no `CGSize` (use width/height numbers), `#ifdef GNUSTEP` where Foundation differs. Full list: `docs/plan.md` "Core rules".
- clang-format prints `@property (nonatomic, ...)` with a space and reflows long lines, which breaks text-matching patches: read the formatted line before patching.
- Never type or handle the user's passwords; `sudo` is the user's to run. Do not use xtool (see `docs/environment.md`). Do not copy other apps' code.
- Keep solutions minimal ("ponytail" mode); finish with what was skipped or unverified.

## Layout

`src/Core/` logic · `src/UI/` screens, page store and renderer · `web/` page-side JS (ES5) · `tests/core`, `tests/web`, `tests/fixtures` · `samples/` (gitignored real books) · `tools/` mutation helpers · `docs/` · `Resources/Info.plist` · `Makefile`, `build-ipa.sh`, `deploy.sh`.
