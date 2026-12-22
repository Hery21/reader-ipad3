#!/usr/bin/env bash
# Builds MuPDF (AGPLv3) as static libraries for armv7 / iOS 9 with the Theos clang, and puts the
# headers and libraries in third_party/mupdf/{include,lib}, which the app's Makefile links.
# Needs the Theos toolchain and SDK (see docs/environment.md). The source is downloaded once from
# mupdf.com (about 55 MB); set MUPDF_TARBALL to a copy you already have to skip that.
#
#   tools/build-mupdf.sh
set -euo pipefail
VERSION=1.25.6
cd "$(dirname "$0")/.."
ROOT=$(pwd)
THEOS="${THEOS:-$HOME/theos}"
T="$THEOS/toolchain/linux/iphone/bin"
# ARCH=armv7 (default): the iPad 3, iOS 9.3 SDK, into third_party/mupdf.
# ARCH=arm64: a 64-bit iPhone, iOS 16.5 SDK, into third_party/mupdf-arm64.
ARCH="${ARCH:-armv7}"
if [ "$ARCH" = arm64 ]; then SDKNAME=iPhoneOS16.5; MIN=14.0; DEST=mupdf-arm64
else SDKNAME=iPhoneOS9.3; MIN=9.0; DEST=mupdf; fi
SDK="$THEOS/sdks/$SDKNAME.sdk"
[ -x "$T/clang" ] && [ -d "$SDK" ] || { echo "Theos toolchain or $SDKNAME SDK not found under $THEOS" >&2; exit 1; }

WORK="$ROOT/third_party/mupdf-src"
mkdir -p "$ROOT/third_party"
if [ ! -f "$WORK/Makefile" ]; then
    tarball="${MUPDF_TARBALL:-$ROOT/third_party/mupdf-$VERSION-source.tar.gz}"
    if [ ! -f "$tarball" ]; then
        echo "Downloading MuPDF $VERSION (about 55 MB)..."
        curl -fL -o "$tarball" "https://casper.mupdf.com/downloads/archive/mupdf-$VERSION-source.tar.gz"
    fi
    mkdir -p "$WORK"
    tar xzf "$tarball" -C "$WORK" --strip-components=1
fi

cd "$WORK"
FLAGS="-target $ARCH-apple-ios$MIN -arch $ARCH -isysroot $SDK -miphoneos-version-min=$MIN"
# Only PDF is wanted: no other formats, no JavaScript, no ICC, and no huge CJK fallback fonts.
FEATURES="-DFZ_ENABLE_XPS=0 -DFZ_ENABLE_SVG=0 -DFZ_ENABLE_CBZ=0 -DFZ_ENABLE_IMG=0 -DFZ_ENABLE_HTML=0 \
-DFZ_ENABLE_EPUB=0 -DFZ_ENABLE_FB2=0 -DFZ_ENABLE_MOBI=0 -DFZ_ENABLE_OFFICE=0 -DFZ_ENABLE_TXT=0 \
-DFZ_ENABLE_JS=0 -DFZ_ENABLE_ICC=0 -DFZ_ENABLE_OCR_OUTPUT=0 -DFZ_ENABLE_DOCX_OUTPUT=0 \
-DFZ_ENABLE_ODT_OUTPUT=0 -DFZ_ENABLE_HTML_ENGINE=0 -DTOFU -DTOFU_CJK -DTOFU_CJK_EXT -DTOFU_CJK_LANG"
# llvm-ar writes no Mach-O symbol table, so the toolchain's ranlib is run afterwards.
make -j"$(nproc)" OS=ios build=small OUT=build/ios-$ARCH \
    CC="$T/clang" CXX="$T/clang++" AR="$T/llvm-ar" LD="$T/ld" RANLIB="$T/ranlib" \
    XCFLAGS="$FLAGS $FEATURES" \
    HAVE_X11=no HAVE_GLUT=no HAVE_CURL=no HAVE_LIBCRYPTO=no USE_SYSTEM_LIBS=no libs
"$T/ranlib" build/ios-$ARCH/libmupdf.a build/ios-$ARCH/libmupdf-third.a 2>/dev/null

rm -rf "$ROOT/third_party/$DEST"
mkdir -p "$ROOT/third_party/$DEST/lib"
cp -R include "$ROOT/third_party/$DEST/include"
cp build/ios-$ARCH/libmupdf.a build/ios-$ARCH/libmupdf-third.a "$ROOT/third_party/$DEST/lib/"
echo "OK: $ROOT/third_party/$DEST"
