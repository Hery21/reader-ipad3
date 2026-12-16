#!/usr/bin/env bash
# Build Reader and install it on the USB-connected iPad. Needs the jailbreak (Carbon) active:
# AppSync accepts the fake-signed app. See CLAUDE.md "Feasibility test results".
set -euo pipefail
cd "$(dirname "$0")"
./build-ipa.sh
ideviceinstaller install Reader.ipa
