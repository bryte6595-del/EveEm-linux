#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
fail() { echo "FAIL: $*" >&2; exit 1; }

[ -x auto/config ] || fail 'auto/config missing or not executable'
[ -f config/package-lists/kestrel.list.chroot ] || fail 'package list missing'
[ -s config/includes.chroot/usr/share/backgrounds/kestrel/kestrel-wallpaper.svg ] || fail 'wallpaper missing'
[ -s config/includes.chroot/usr/share/icons/hicolor/scalable/apps/kestrel.svg ] || fail 'logo missing'
[ -s config/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml ] || fail 'XFCE desktop defaults missing'
[ -s config/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml ] || fail 'XFCE theme defaults missing'
[ -x config/includes.chroot/usr/local/bin/kestrel-desktop-setup ] || fail 'Kestrel desktop setup script missing or not executable'
[ -s config/includes.chroot/etc/xdg/autostart/kestrel-desktop-setup.desktop ] || fail 'Kestrel desktop autostart entry missing'
[ -s config/includes.chroot/etc/kestrel-release ] || fail 'Kestrel release marker missing'
[ -s config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf ] || fail 'LightDM branding missing'
[ -s .github/workflows/build-iso.yml ] || fail 'GitHub Actions workflow missing'
[ -s scripts/build-github.sh ] || fail 'GitHub build script missing'

sh -n auto/config || fail 'auto/config syntax error'
sh -n scripts/audit-source.sh || fail 'audit script syntax error'
sh -n scripts/build.sh || fail 'local build script syntax error'
sh -n config/includes.chroot/usr/local/bin/kestrel-desktop-setup || fail 'desktop setup script syntax error'
bash -n scripts/build-github.sh || fail 'GitHub build script syntax error'

DUPES=$(awk '!/^[[:space:]]*#/ && NF {print $1}' config/package-lists/kestrel.list.chroot | sort | uniq -d)
[ -z "$DUPES" ] || fail "duplicate package entries: $DUPES"

if grep -nE '^(ubuntu-desktop|ubuntu-minimal|linux-generic)([[:space:]]|$)' config/package-lists/kestrel.list.chroot; then
  fail 'Ubuntu-specific package found in Debian package list'
fi

echo 'PASS: required source and branding files present'
echo 'PASS: shell syntax'
echo 'PASS: no duplicate package entries'
echo 'NOTE: static audit only; it does not build or boot an ISO'
