#!/usr/bin/env bash
# Builds the core archive and the .deb (TV client and core) into dist/.
set -euo pipefail

VERSION="${1:?usage: package-linux.sh <version>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DIST="$ROOT/dist"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

cd "$ROOT"
mkdir -p "$DIST"

# Resolving the whole workspace also generates the translations.
scripts/clients.sh get
(cd clients/apps/tv && flutter build linux --release --build-name "${VERSION%%-*}")
scripts/extensions.sh build
dotnet publish core/src/Offscreen.Host -c Release -r linux-x64 -p:Version="$VERSION" -o "$STAGE/offscreen-core"
rm -f "$STAGE"/offscreen-core/{*.pdb,*.dbg,*.staticwebassets.*,appsettings.Development.json}

python3 scripts/check-licenses.py --output "$STAGE/THIRD-PARTY.md" >/dev/null
cat scripts/packaging/native-libraries.md >>"$STAGE/THIRD-PARTY.md"

cp LICENSE "$STAGE/THIRD-PARTY.md" "$STAGE/offscreen-core/"
tar -C "$STAGE" -czf "$DIST/offscreen-core-$VERSION-linux-x64.tar.gz" offscreen-core

package="$STAGE/deb"
install -d "$package/DEBIAN" "$package/opt/offscreen" "$package/usr/bin"
cp -r clients/apps/tv/build/linux/x64/release/bundle "$package/opt/offscreen/tv"
cp -r "$STAGE/offscreen-core" "$package/opt/offscreen/core"
ln -s /opt/offscreen/tv/offscreen_tv "$package/usr/bin/offscreen"
# The core reads appsettings.json from its content root, which defaults to the current directory.
cat >"$package/usr/bin/offscreen-core" <<'WRAPPER'
#!/bin/sh
exec /opt/offscreen/core/offscreen-core --contentRoot /opt/offscreen/core "$@"
WRAPPER
chmod 755 "$package/usr/bin/offscreen-core"
install -Dm644 scripts/packaging/offscreen.desktop "$package/usr/share/applications/offscreen.desktop"
install -Dm644 LICENSE "$package/usr/share/doc/offscreen/copyright"

install -d "$STAGE/shlibs/debian"
printf 'Source: offscreen\n\nPackage: offscreen\nArchitecture: amd64\n' >"$STAGE/shlibs/debian/control"
depends="$(cd "$STAGE/shlibs" && dpkg-shlibdeps -O --ignore-missing-info \
  -l"$package/opt/offscreen/tv/lib" \
  "$package/opt/offscreen/tv/offscreen_tv" \
  "$package/opt/offscreen/tv/lib/"*.so \
  "$package/opt/offscreen/core/offscreen-core" \
  "$package/opt/offscreen/core/"*.so | sed -n 's/^shlibs:Depends=//p')"

# Flutter loads OpenGL, and .NET loads ICU and OpenSSL, at run time, so dpkg-shlibdeps cannot see them.
cat >"$package/DEBIAN/control" <<CONTROL
Package: offscreen
Version: ${VERSION/-/\~}
Architecture: amd64
Maintainer: Offscreen contributors
Section: video
Priority: optional
Homepage: https://github.com/hvrp3r/Offscreen
Depends: $depends, libegl1, libgles2, libicu74 | libicu76 | libicu78, libssl3t64 | libssl3
Description: Free and open source media center
 TV client and core service of Offscreen.
CONTROL

dpkg-deb --root-owner-group --build "$package" "$DIST/offscreen_${VERSION}_amd64.deb"
