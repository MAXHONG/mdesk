#!/usr/bin/env bash
# Reuse only the verified runtime payload. Ship no upstream service,
# maintainer scripts, autostart or privileged installation helper.
set -euo pipefail
case "$DEB_ARCH" in amd64|arm64) ;; *) exit 1 ;; esac
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
mkdir -p "$out"/{DEBIAN,opt/mdesk,usr/bin,usr/share/applications,usr/share/icons/hicolor/256x256/apps,usr/share/doc/mdesk}
cp -a "$app"/{lib,data} "$out/opt/mdesk/"
install -m 755 "$app/rustdesk" "$out/opt/mdesk/mdesk"
ln -s /opt/mdesk/mdesk "$out/usr/bin/mdesk"
install -m 644 flutter/assets/mdesk.png "$out/usr/share/icons/hicolor/256x256/apps/mdesk.png"
cp LICENCE "$out/usr/share/doc/mdesk/copyright"
printf '%s/tree/%s\n' "$GITHUB_SERVER_URL/$GITHUB_REPOSITORY" "$GITHUB_SHA" > "$out/usr/share/doc/mdesk/SOURCE.txt"
cat > "$out/DEBIAN/control" <<EOF
Package: mdesk
Version: 1.0.0~preview.$GITHUB_RUN_NUMBER
Architecture: $DEB_ARCH
Maintainer: MDesk <noreply@users.noreply.github.com>
Section: net
Priority: optional
Description: MDesk 1.0 preview, based on RustDesk (AGPL-3.0)
EOF
dpkg-deb -f "dist/$PACKAGE.deb" Depends | sed '/^$/d;s/^/Depends: /' >> "$out/DEBIAN/control"
cat > "$out/usr/share/applications/mdesk.desktop" <<'EOF'
[Desktop Entry]
Name=MDesk
Type=Application
Exec=/opt/mdesk/mdesk %u
Terminal=false
Icon=mdesk
Categories=Network;RemoteAccess;
MimeType=x-scheme-handler/mdesk;
EOF
chmod 755 "$out" "$out/DEBIAN"
dpkg-deb --root-owner-group -b "$out" "dist/$PACKAGE.deb"
test "$(dpkg-deb -f "dist/$PACKAGE.deb" Package)" = mdesk
dpkg-deb -c "dist/$PACKAGE.deb" > "$RUNNER_TEMP/contents.list"
grep -Fq './opt/mdesk/mdesk' "$RUNNER_TEMP/contents.list"
! grep -Eq '(/rustdesk[./]|systemd/|autostart/)' "$RUNNER_TEMP/contents.list"
