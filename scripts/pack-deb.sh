#!/usr/bin/env bash
# Make a Debian package of an installed Weststar.
#
#   scripts/pack-deb.sh <installed-prefix> <output.deb>
#
# <installed-prefix> is what `meson install` left under its prefix: bin/
# and share/. The package installs it under /usr, where the browser finds
# its data in /usr/share/weststar beside /usr/bin, as it does in the
# folder. Unlike the AppImage it bundles no library: its Depends are
# worked out by dpkg-shlibdeps from the libraries the browser links, so
# apt installs them, and it installs where the build machine's libraries
# (Ubuntu 26.04's, for a release) or newer ones are packaged.
#
# The version is meson.build's unless VERSION is set. Needs dpkg-dev
# (dpkg-deb, dpkg-shlibdeps), which build-essential brings.
set -euo pipefail

if [ $# -ne 2 ]; then
    echo "usage: $0 <installed-prefix> <output.deb>" >&2
    exit 2
fi
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PREFIX=$(cd "$1" && pwd)
OUT=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
VERSION=${VERSION:-$(sed -n "/^project(/,/^)/s/^ *version: *'\([^']*\)'.*/\1/p" "$ROOT/meson.build")}

if [ ! -x "$PREFIX/bin/weststar" ] || [ ! -d "$PREFIX/share/weststar" ]; then
    echo "pack-deb: $PREFIX holds no installed Weststar (bin/weststar, share/weststar)" >&2
    exit 1
fi
for tool in dpkg-deb dpkg-shlibdeps; do
    command -v "$tool" > /dev/null || { echo "pack-deb: $tool is needed (apt install dpkg-dev)" >&2; exit 1; }
done
# A Debian version starts with a digit; "-dev" becomes "~dev", which
# sorts before the release it leads to.
case "$VERSION" in
    [0-9]*) ;;
    *) echo "pack-deb: no usable version ('$VERSION')" >&2; exit 1 ;;
esac
DEBVERSION=$(printf '%s' "$VERSION" | sed 's/-/~/g')
DEBARCH=$(dpkg --print-architecture)

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
PKG="$WORK/pkg"
DOC="$PKG/usr/share/doc/weststar"

mkdir -p "$PKG/usr" "$PKG/DEBIAN" "$DOC"
cp -a "$PREFIX/bin" "$PREFIX/share" "$PKG/usr/"
cp "$ROOT/README.md" "$ROOT/THIRD-PARTY-LICENSES.md" "$DOC/"
gzip -9n < "$ROOT/Changelog.md" > "$DOC/changelog.gz"
{
    echo 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/'
    echo 'Upstream-Name: Weststar SDL Browser'
    echo 'Source: https://github.com/nordstjernen-web/weststar-sdl-browser'
    echo
    echo 'Files: *'
    echo 'Copyright: 2026 Andreas Røsdal'
    echo 'License: GPL-3.0-or-later'
    echo ' On Debian systems the full text of the GNU General Public License'
    echo ' version 3 is in /usr/share/common-licenses/GPL-3. The libraries and'
    echo ' fonts built into the browser, and their licences, are listed in'
    echo ' /usr/share/doc/weststar/THIRD-PARTY-LICENSES.md.'
} > "$DOC/copyright"
find "$PKG/usr" -type d -exec chmod 755 {} +
find "$PKG/usr" -type f -exec chmod 644 {} +
chmod 755 "$PKG/usr/bin/weststar"

# The packages that hold the libraries the browser links, at the versions
# they have here or newer. dpkg-shlibdeps reads debian/control from the
# directory it runs in.
mkdir -p "$WORK/shlibs/debian"
printf 'Source: weststar\n\nPackage: weststar\nArchitecture: any\n' > "$WORK/shlibs/debian/control"
DEPENDS=$(cd "$WORK/shlibs" && dpkg-shlibdeps -O "$PKG/usr/bin/weststar" |
          sed -n 's/^shlibs:Depends=//p')
if [ -z "$DEPENDS" ]; then
    echo "pack-deb: dpkg-shlibdeps found no dependencies" >&2
    exit 1
fi

cat > "$PKG/DEBIAN/control" <<EOF
Package: weststar
Version: $DEBVERSION
Architecture: $DEBARCH
Maintainer: Andreas Røsdal
Installed-Size: $(du -sk "$PKG/usr" | cut -f1)
Depends: $DEPENDS
Section: web
Priority: optional
Homepage: https://github.com/nordstjernen-web/weststar-sdl-browser
Description: small, hand-written web browser on SDL
 Weststar SDL Browser is a fork of the Northstar Web Browser in which the
 GTK user interface and the Cairo renderer are replaced by SDL3. The page
 engine (HTML, CSS, JavaScript) is the same hand-written C engine as
 Northstar's. Licensed GPL-3.0-or-later.
EOF

# Offered as x-www-browser, the Debian name for the system's browser. The
# icon and desktop caches are refreshed by dpkg triggers of their own.
cat > "$PKG/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
    update-alternatives --install /usr/bin/x-www-browser x-www-browser \
        /usr/bin/weststar 40
fi
EOF
cat > "$PKG/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = deconfigure ]; then
    update-alternatives --remove x-www-browser /usr/bin/weststar
fi
EOF
chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/prerm"

rm -f "$OUT"
dpkg-deb --root-owner-group -Zxz --build "$PKG" "$OUT" > /dev/null
dpkg-deb --info "$OUT"
echo "Built $OUT ($(du -h "$OUT" | cut -f1))"
