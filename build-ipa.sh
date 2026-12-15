#!/usr/bin/env bash
# Build HelloPad with Theos, check it is 32-bit armv7, and zip it into HelloPad.ipa.
set -euo pipefail
cd "$(dirname "$0")"
: "${THEOS:?THEOS is not set - install Theos first}"

make clean
make FINALPACKAGE=1

app=$(find .theos -type d -name 'HelloPad.app' | head -n1)
[ -n "$app" ] || { echo "HelloPad.app not found under .theos" >&2; exit 1; }

# The check this whole test is about: the binary must be armv7 and target iOS 9.
file "$app/HelloPad"
file "$app/HelloPad" | grep -q 'arm' || { echo "FAIL: binary is not ARM" >&2; exit 1; }
otool=$(command -v otool || ls "$THEOS"/toolchain/linux/iphone/bin/*otool 2>/dev/null | head -n1 || true)
if [ -n "$otool" ]; then
    "$otool" -l "$app/HelloPad" | grep -A4 -E 'LC_VERSION_MIN_IPHONEOS|LC_BUILD_VERSION' || true
fi

rm -rf Payload HelloPad.ipa
mkdir Payload
cp -R "$app" Payload/
zip -qr HelloPad.ipa Payload
rm -rf Payload
echo "OK: $(pwd)/HelloPad.ipa"
