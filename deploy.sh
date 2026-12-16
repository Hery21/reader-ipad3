#!/usr/bin/env bash
# Build Reader and install it on the USB-connected iPad. Needs the jailbreak (Carbon) active:
# AppSync accepts the fake-signed app. See CLAUDE.md "Feasibility test results".
#
#   ./deploy.sh           the app
#   ./deploy.sh --tests   the app with the Core tests built in, plus a trigger file: open the app once and it
#                         runs them on the iPad, logging "RDTEST ..." lines and writing test-results.txt
set -euo pipefail
cd "$(dirname "$0")"

if [ "${1:-}" = "--tests" ]; then export DEVICE_TESTS=1; fi
./build-ipa.sh
ideviceinstaller install Reader.ipa

if [ "${1:-}" = "--tests" ]; then
    afcclient mkdir /451 >/dev/null 2>&1 || true
    : > "${TMPDIR:-/tmp}/rd-run-tests"
    afcclient put "${TMPDIR:-/tmp}/rd-run-tests" /451/run-tests
    echo "Now open 451 on the iPad. Results: idevicesyslog --syslog-relay -m RDTEST, or afcclient get /451/test-results.txt"
fi
