#!/usr/bin/env bash
# Make an AppImage of an installed Weststar.
#
#   scripts/pack-appimage.sh <installed-prefix> <output.AppImage>
#
# <installed-prefix> is what `meson install` left under its prefix: bin/
# and share/. The AppImage holds it as usr/, with the shared libraries the
# browser links that a desktop system cannot be counted on to have (SDL 3
# first of all) in usr/lib, found through an $ORIGIN run path so that no
# LD_LIBRARY_PATH reaches the programs the browser starts. The libraries
# every desktop has (glibc, OpenGL, X11, FreeType, HarfBuzz, fontconfig,
# zlib: the AppImage project's exclude list) stay the system's, and so do
# the ones SDL loads by itself at run time (Wayland, X11, audio).
#
# It runs on systems with a glibc at least as new as the build machine's.
# Needs patchelf, and curl to fetch appimagetool and the AppImage runtime.
set -euo pipefail

if [ $# -ne 2 ]; then
    echo "usage: $0 <installed-prefix> <output.AppImage>" >&2
    exit 2
fi
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PREFIX=$(cd "$1" && pwd)
OUT=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
ARCH=$(uname -m)

if [ ! -x "$PREFIX/bin/weststar" ] || [ ! -d "$PREFIX/share/weststar" ]; then
    echo "pack-appimage: $PREFIX holds no installed Weststar (bin/weststar, share/weststar)" >&2
    exit 1
fi
command -v patchelf > /dev/null || { echo "pack-appimage: patchelf is needed" >&2; exit 1; }

# The tools are pinned to fixed releases and verified by SHA-256 before
# they are run; never whatever a moving "continuous" tag serves.
APPIMAGETOOL_TAG=1.9.1
RUNTIME_TAG=20251108
case "$ARCH" in
    x86_64)
        APPIMAGETOOL_SHA256=ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0
        RUNTIME_SHA256=2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d
        ;;
    aarch64)
        APPIMAGETOOL_SHA256=f0837e7448a0c1e4e650a93bb3e85802546e60654ef287576f46c71c126a9158
        RUNTIME_SHA256=00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444
        ;;
    *)
        echo "pack-appimage: no pinned tool checksums for $ARCH" >&2
        exit 1
        ;;
esac

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
APPDIR="$WORK/AppDir"
APPIMAGETOOL="$WORK/appimagetool"
RUNTIME="$WORK/runtime"

fetch_verified() {
    local dest=$1 sum=$2 url=$3
    echo "Fetching $url"
    curl -sSL --fail --retry 3 --proto '=https' --tlsv1.2 -o "$dest" "$url"
    if ! echo "$sum  $dest" | sha256sum -c --status; then
        echo "pack-appimage: checksum mismatch for $url" >&2
        exit 1
    fi
}
fetch_verified "$APPIMAGETOOL" "$APPIMAGETOOL_SHA256" \
    "https://github.com/AppImage/appimagetool/releases/download/${APPIMAGETOOL_TAG}/appimagetool-${ARCH}.AppImage"
fetch_verified "$RUNTIME" "$RUNTIME_SHA256" \
    "https://github.com/AppImage/type2-runtime/releases/download/${RUNTIME_TAG}/runtime-${ARCH}"
chmod +x "$APPIMAGETOOL"

mkdir -p "$APPDIR/usr/lib" "$APPDIR/usr/share/doc/weststar"
cp -a "$PREFIX/bin" "$PREFIX/share" "$APPDIR/usr/"
cp "$ROOT/LICENSE" "$ROOT/THIRD-PARTY-LICENSES.md" "$APPDIR/usr/share/doc/weststar/"
EXE="$APPDIR/usr/bin/weststar"

# A library the system provides: not bundled.
is_system_lib() {
    case "$1" in
        ld-linux*|libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*) return 0 ;;
        libresolv.so.*|libutil.so.*|libnsl.so.*|libanl.so.*|libBrokenLocale.so.*) return 0 ;;
        libnss_*|libgcc_s.so.*|libstdc++.so.*) return 0 ;;
        libGL.so.*|libEGL.so.*|libGLX.so.*|libGLdispatch.so.*|libOpenGL.so.*) return 0 ;;
        libdrm.so.*|libgbm.so.*|libglapi.so.*) return 0 ;;
        libX11.so.*|libX11-xcb.so.*|libxcb.so.*|libxcb-dri2.so.*|libxcb-dri3.so.*) return 0 ;;
        libICE.so.*|libSM.so.*|libwayland-*.so.*) return 0 ;;
        libasound.so.*|libjack.so.*|libpipewire-*.so.*|libpulse*.so.*) return 0 ;;
        libfontconfig.so.*|libfreetype.so.*|libharfbuzz.so.*|libfribidi.so.*) return 0 ;;
        libz.so.*|libexpat.so.*|libcom_err.so.*|libgpg-error.so.*) return 0 ;;
        libusb-1.0.so.*|libuuid.so.*|libp11-kit.so.*) return 0 ;;
    esac
    return 1
}

# The libraries to bundle: what the executable needs, and what those need
# in turn, stopping at each system library (what a system library needs
# is the system's too). ldd tells where each name is found.
ldd "$EXE" | awk '$2 == "=>" && $3 ~ /^\// {print $1, $3}' > "$WORK/resolved"
needed() { patchelf --print-needed "$1"; }
queue=$(needed "$EXE")
while [ -n "$queue" ]; do
    next=
    for name in $queue; do
        is_system_lib "$name" && continue
        [ -e "$APPDIR/usr/lib/$name" ] && continue
        path=$(awk -v n="$name" '$1 == n {print $2; exit}' "$WORK/resolved")
        if [ -z "$path" ]; then
            echo "pack-appimage: $name is needed and was not found" >&2
            exit 1
        fi
        cp -L "$path" "$APPDIR/usr/lib/$name"
        chmod 644 "$APPDIR/usr/lib/$name"
        next="$next $(needed "$APPDIR/usr/lib/$name" | tr '\n' ' ')"
        patchelf --set-rpath '$ORIGIN' "$APPDIR/usr/lib/$name"
    done
    queue=$next
done
patchelf --set-rpath '$ORIGIN/../lib' "$EXE"

# The loader must now take each of them from the AppDir.
ldd "$EXE" | awk '$2 == "=>" {print $1, $3}' |
while read -r name path; do
    [ -e "$APPDIR/usr/lib/$name" ] || continue
    if [ "$(readlink -f "$path")" != "$(readlink -f "$APPDIR/usr/lib/$name")" ]; then
        echo "pack-appimage: $name is loaded from $path, not from the AppDir" >&2
        exit 1
    fi
done
echo "Bundled libraries:"
ls "$APPDIR/usr/lib"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
here=$(dirname "$(readlink -f "$0")")
exec "$here/usr/bin/weststar" "$@"
EOF
chmod 755 "$APPDIR/AppRun"
cp "$ROOT/data/weststar.desktop" "$APPDIR/weststar.desktop"
cp "$ROOT/data/icons/hicolor/scalable/apps/weststar.svg" "$APPDIR/weststar.svg"

rm -f "$OUT"
# --appimage-extract-and-run: no FUSE is needed to run the tool itself.
ARCH="$ARCH" TMPDIR="$WORK" "$APPIMAGETOOL" --appimage-extract-and-run \
    --runtime-file "$RUNTIME" --no-appstream "$APPDIR" "$OUT"
chmod 755 "$OUT"
echo "Built $OUT ($(du -h "$OUT" | cut -f1))"
