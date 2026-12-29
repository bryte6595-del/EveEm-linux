#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
fail() { echo "FAIL: $*" >&2; exit 1; }

[ -x auto/config ] || fail 'auto/config missing or not executable'
[ -f config/package-lists/eveem.list.chroot ] || fail 'package list missing'
[ -s config/includes.chroot/usr/share/backgrounds/eveem/eveem-glow.jpg ] || fail 'wallpaper missing'
[ -s config/includes.chroot/usr/share/icons/hicolor/scalable/apps/eveem.svg ] || fail 'logo missing'
[ -s config/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml ] || fail 'XFCE desktop defaults missing'
[ -s config/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml ] || fail 'XFCE theme defaults missing'
[ -x config/includes.chroot/usr/local/bin/eveem-desktop-setup ] || fail 'EveEm desktop setup script missing or not executable'
[ -s config/includes.chroot/etc/xdg/autostart/eveem-desktop-setup.desktop ] || fail 'EveEm desktop autostart entry missing'
[ -s config/includes.chroot/etc/eveem-release ] || fail 'EveEm release marker missing'
[ -s config/includes.chroot/etc/os-release ] || fail 'EveEm os-release missing'
for w in glow violet planet; do
  [ -s config/includes.chroot/usr/share/backgrounds/eveem/eveem-$w.jpg ] || fail "wallpaper $w missing"
done
[ -s config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf ] || fail 'LightDM branding missing'
[ -s config/includes.chroot/var/lib/lightdm/.config/gtk-3.0/gtk.css ] || fail 'login screen style missing'
[ -s config/includes.chroot/etc/sysctl.d/90-eveem.conf ] || fail 'sysctl tuning missing'
[ -x config/hooks/normal/0650-eveem-tidy-apps.hook.chroot ] || fail 'app-menu tidy hook missing'
[ -s .github/workflows/build-iso.yml ] || fail 'GitHub Actions workflow missing'
[ -s scripts/build-github.sh ] || fail 'GitHub build script missing'

sh -n auto/config || fail 'auto/config syntax error'
sh -n scripts/audit-source.sh || fail 'audit script syntax error'
sh -n scripts/build.sh || fail 'local build script syntax error'
bash -n config/includes.chroot/usr/local/bin/eveem-desktop-setup || fail 'desktop setup script syntax error'
for f in eveem-launcher eveem-refresh eveem-touchpad eveem-dock-start; do
  [ -x config/includes.chroot/usr/local/bin/$f ] || fail "$f missing or not executable"
  sh -n config/includes.chroot/usr/local/bin/$f || fail "$f syntax error"
done
[ -x config/includes.chroot/usr/local/bin/eveem-quick-settings ] || fail 'eveem-quick-settings missing or not executable'
if command -v python3 >/dev/null 2>&1; then
  for py in eveem-quick-settings eveem-welcome eveem-wallpaper; do
    [ -x config/includes.chroot/usr/local/bin/$py ] || fail "$py missing or not executable"
    python3 -m py_compile config/includes.chroot/usr/local/bin/$py || fail "$py syntax error"
  done
  rm -rf config/includes.chroot/usr/local/bin/__pycache__
else
  echo 'NOTE: python3 not available here; skipping the eveem-quick-settings syntax check'
fi
for h in config/hooks/normal/*.hook.chroot; do
  [ -x "$h" ] || fail "$h is not executable"
  sh -n "$h" || fail "$h syntax error"
done
[ -s config/includes.chroot/usr/share/plymouth/themes/eveem/eveem.script ] || fail 'boot screen theme missing'
[ -s config/includes.chroot/usr/share/eveem/rofi/eveem.rasi ] || fail 'launcher theme missing'
[ -s config/includes.chroot/usr/share/plank/themes/EveEm/dock.theme ] || fail 'dock theme missing'
bash -n scripts/build-github.sh || fail 'GitHub build script syntax error'

if grep -rn '✦' config/includes.chroot/usr/local/bin config/includes.chroot/usr/share/eveem >/dev/null 2>&1; then
  fail 'sparkle character found in the launcher (no stars wanted)'
fi

DUPES=$(awk '!/^[[:space:]]*#/ && NF {print $1}' config/package-lists/eveem.list.chroot | sort | uniq -d)
[ -z "$DUPES" ] || fail "duplicate package entries: $DUPES"

if grep -nE '^(ubuntu-desktop|ubuntu-minimal|linux-generic)([[:space:]]|$)' config/package-lists/eveem.list.chroot; then
  fail 'Ubuntu-specific package found in Debian package list'
fi

# Keep essential desktop, networking, Bluetooth and removable-storage support explicit.
for p in chromium network-manager network-manager-applet nm-connection-editor wpasupplicant \
         bluez blueman rfkill udisks2 gvfs gvfs-backends gvfs-fuse dosfstools exfatprogs \
         ntfs-3g usbutils file-roller geany user-setup; do
  grep -qx "$p" config/package-lists/eveem.list.chroot || fail "required package missing: $p"
done

# Keep firmware coverage explicit; package presence is checked again in the built image.
for p in firmware-iwlwifi firmware-brcm80211 firmware-realtek firmware-atheros firmware-misc-nonfree; do
  grep -qx "$p" config/package-lists/eveem.list.chroot || fail "firmware package missing: $p"
done

echo 'PASS: required source and branding files present'
echo 'PASS: shell syntax'
echo 'PASS: no duplicate package entries'
echo 'PASS: essential browser, network, Bluetooth, storage and file-format packages listed'
echo 'PASS: common firmware package entries listed'
grep -q '^user-setup$' config/package-lists/eveem.list.chroot || fail 'user-setup missing: live user would not be created'
echo 'NOTE: static audit only; it does not build or boot an ISO'
