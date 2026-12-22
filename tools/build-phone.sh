#!/usr/bin/env bash
# Builds the 64-bit iPhone version (arm64, iOS 14+) into Vidya-phone.ipa and, with --install,
# signs it with the Apple ID xtool is logged in to and installs it on the USB iPhone.
# The iPad build is untouched (./deploy.sh). Needs: ARCH=arm64 tools/build-mupdf.sh run once.
set -euo pipefail
cd "$(dirname "$0")/.."
export THEOS="${THEOS:-$HOME/theos}"
[ -f third_party/mupdf-arm64/lib/libmupdf.a ] || { echo "run: ARCH=arm64 tools/build-mupdf.sh" >&2; exit 1; }

# Resources for the phone: the same files, with an Info.plist for a 64-bit iPhone.
rm -rf build-phone && mkdir -p build-phone
cp -R Resources build-phone/Resources
python3 -I - <<'PY'
import plistlib
p = 'build-phone/Resources/Info.plist'
d = plistlib.load(open(p, 'rb'))
d['CFBundleIdentifier'] = 'dev.hery21.vidya'
d['UIDeviceFamily'] = [1, 2]
d['UIRequiredDeviceCapabilities'] = ['arm64']
d['MinimumOSVersion'] = '14.0'
d['UIFileSharingEnabled'] = True   # so push-book.sh --phone can reach Documents
d['UILaunchScreen'] = {}          # without it iOS runs the app letterboxed
d['UISupportedInterfaceOrientations'] = ['UIInterfaceOrientationPortrait',
    'UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight']
# The Resources icons are iPad sizes; a phone wants its own.
from PIL import Image
art = Image.open('docs/icon-vidya-1024.png')
for points, scale in ((60, 2), (60, 3), (40, 3), (29, 3)):
    art.resize((points * scale,) * 2, Image.LANCZOS).save('build-phone/Resources/Icon-%d@%dx.png' % (points, scale))
d['CFBundleIcons'] = {'CFBundlePrimaryIcon': {'CFBundleIconFiles': ['Icon-60', 'Icon-40', 'Icon-29']}}
plistlib.dump(d, open(p, 'wb'))
PY

make clean >/dev/null
make PHONE=1 FINALPACKAGE=1
app=.theos/obj/Reader.app
file "$app/Reader" | grep -q arm64 || { echo "FAIL: not arm64" >&2; exit 1; }
rm -rf Payload Vidya-phone.ipa && mkdir Payload && cp -R "$app" Payload/ && zip -qr Vidya-phone.ipa Payload && rm -rf Payload
make clean >/dev/null   # leave no arm64 objects behind for the iPad build
echo "OK: $(pwd)/Vidya-phone.ipa"
if [ "${1:-}" = "--install" ]; then
    udid=""
    for u in $(idevice_id -l); do
        case "$(ideviceinfo -u "$u" -k CPUArchitecture)" in arm64*) udid=$u ;; esac
    done
    [ -n "$udid" ] || { echo "no 64-bit device on USB" >&2; exit 1; }
    xtool install --udid "$udid" Vidya-phone.ipa
fi
