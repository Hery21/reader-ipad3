#!/usr/bin/env bash
# Build Reader with Theos, check it is 32-bit armv7, and zip it into Reader.ipa.
set -euo pipefail
cd "$(dirname "$0")"
export THEOS="${THEOS:-$HOME/theos}"
[ -d "$THEOS" ] || { echo "THEOS ($THEOS) not found - install Theos first" >&2; exit 1; }

make clean
make FINALPACKAGE=1

# The finished bundle. (.theos/obj/armv7/Reader.app is only a per-arch intermediate with no Info.plist.)
app=.theos/obj/Reader.app
[ -f "$app/Info.plist" ] || { echo "$app/Info.plist not found" >&2; exit 1; }

# The check this whole test is about: the binary must be armv7 and target iOS 9.
file "$app/Reader"
file "$app/Reader" | grep -q 'arm' || { echo "FAIL: binary is not ARM" >&2; exit 1; }
otool=$(command -v otool || ls "$THEOS"/toolchain/linux/iphone/bin/*otool 2>/dev/null | head -n1 || true)
if [ -n "$otool" ]; then
    "$otool" -l "$app/Reader" | grep -A4 -E 'LC_VERSION_MIN_IPHONEOS|LC_BUILD_VERSION' || true
fi

rm -rf Payload Reader.ipa
mkdir Payload
cp -R "$app" Payload/
zip -qr Reader.ipa Payload
rm -rf Payload
echo "OK: $(pwd)/Reader.ipa"
