#!/usr/bin/env bash
# Build the throwaway Spikes app and install it on the USB-connected iPad (jailbreak active).
set -euo pipefail
cd "$(dirname "$0")"
export THEOS="${THEOS:-$HOME/theos}"
node make-chapter.js "${1:-12000}"
cp ../web/anchor.js ../web/position.js Resources/
cp ../samples/*.pdf Resources/ 2>/dev/null || true # Spike D reads PDFs from the bundle
make clean >/dev/null
make FINALPACKAGE=1 2>&1 | grep -v 'built for iOS Simulator'
rm -rf Payload Spikes.ipa && mkdir Payload
cp -R .theos/obj/Spikes.app Payload/
zip -qr Spikes.ipa Payload && rm -rf Payload
ideviceinstaller install Spikes.ipa | tail -1
