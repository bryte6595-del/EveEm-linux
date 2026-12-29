#!/bin/bash
set -Eeuo pipefail
cd /work

mkdir -p build
exec > >(tee build/build.log) 2>&1
fail() { echo "ERROR: $*" >&2; exit 1; }

echo "== EveEm source audit =="
bash scripts/audit-source.sh

echo "== Install Debian Trixie build tools =="
apt-get update
apt-get install -y --no-install-recommends \
  live-build debootstrap ca-certificates xorriso squashfs-tools \
  dosfstools mtools grub-common grub-pc-bin grub-efi-amd64-bin file libxml2-utils

for cmd in apt-get lb xorriso sha256sum stat grep xmllint unsquashfs; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Required command not found: $cmd"
done

echo "== Validate XML configuration =="
find config/includes.chroot -type f -name '*.xml' -print0 | xargs -0 -r xmllint --noout

lb --version | tee build/live-build-version.txt
VERSION_VALUE=$(tr -d '[:space:]' < VERSION)
printf 'EveEm version: %s\n' "$VERSION_VALUE" > build/build-info.txt
printf 'Build date (UTC): %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> build/build-info.txt
printf 'Builder: Debian Trixie container\n' >> build/build-info.txt

# Remove stale outputs and generated configuration for a clean, reproducible run.
rm -f ./*.iso build/*.iso build/SHA256SUMS build/boot-report.txt build/live-directory.txt build/filesystem.squashfs
rm -f config/binary config/bootstrap config/chroot config/common config/source
find config/hooks -type f ! -name '*eveem*' -delete 2>/dev/null || true

echo "== Boot menu font =="
# Without this file the boot menu prints "unicode.pf2 not found" for a moment before it draws.
install -D -m 0644 /usr/share/grub/unicode.pf2 config/bootloaders/grub-pc/fonts/unicode.pf2 || fail 'GRUB font not found in the build container.'

echo "== Configure and build the live system =="
lb config
lb config --validate
lb build

shopt -s nullglob
isos=( ./*.iso )
(("${#isos[@]}" > 0)) || fail 'Live Build completed without producing an ISO.'

ISO_OUT="build/eveem-amd64.iso"
cp -- "${isos[0]}" "$ISO_OUT"
[ -s "$ISO_OUT" ] || fail 'ISO is empty.'

ISO_BYTES=$(stat -c %s "$ISO_OUT")
echo "ISO size: ${ISO_BYTES} bytes"
(( ISO_BYTES < 3000000000 )) || fail 'ISO is not strictly below 3,000,000,000 bytes.'

echo "== Inspect boot catalogue and live filesystem =="
xorriso -indev "$ISO_OUT" -report_el_torito plain > build/boot-report.txt 2>&1
xorriso -indev "$ISO_OUT" -ls /live > build/live-directory.txt 2>&1
grep -Eiq 'BIOS|no-emul-boot' build/boot-report.txt || fail 'No recognizable BIOS El Torito boot entry.'
grep -Eiq 'UEFI|UEFI.*boot|platform.*0xef' build/boot-report.txt || fail 'No recognizable UEFI El Torito boot entry.'
grep -Fq 'filesystem.squashfs' build/live-directory.txt || fail 'Live filesystem.squashfs is missing.'

xorriso -osirrox on -indev "$ISO_OUT" -extract /live/filesystem.squashfs build/filesystem.squashfs >/dev/null 2>&1
[ -s build/filesystem.squashfs ] || fail 'Could not extract the live filesystem for inspection.'

MARKER=$(unsquashfs -cat build/filesystem.squashfs etc/eveem-release) || fail 'EveEm release marker is missing from the live filesystem.'
printf '%s\n' "$MARKER"
grep -Fq "EveEm $VERSION_VALUE" <<< "$MARKER" || fail 'Live filesystem EveEm version does not match source VERSION.'

OS_RELEASE=$(unsquashfs -cat build/filesystem.squashfs etc/os-release) || fail 'Live filesystem os-release is missing.'
grep -Fq 'VERSION_CODENAME=trixie' <<< "$OS_RELEASE" || fail 'Live filesystem is not Debian Trixie.'
grep -Fq 'ID_LIKE=debian' <<< "$OS_RELEASE" || fail 'Live filesystem is not declared as Debian-based.'
grep -Fq 'NAME="EveEm"' <<< "$OS_RELEASE" || fail 'Live filesystem os-release is not EveEm.'

unsquashfs -cat build/filesystem.squashfs usr/share/backgrounds/eveem/eveem-glow.jpg >/dev/null || fail 'EveEm wallpaper is missing from live filesystem.'
for w in eveem-violet.jpg eveem-planet.jpg; do
  unsquashfs -cat build/filesystem.squashfs "usr/share/backgrounds/eveem/$w" >/dev/null || fail "EveEm wallpaper $w is missing from live filesystem."
done
unsquashfs -cat build/filesystem.squashfs usr/share/icons/hicolor/scalable/apps/eveem.svg >/dev/null || fail 'EveEm logo is missing from live filesystem.'
for b in usr/bin/chromium usr/bin/plank usr/bin/rofi; do
  unsquashfs -cat build/filesystem.squashfs "$b" >/dev/null 2>&1 || fail "$b is missing from live filesystem."
done
unsquashfs -l build/filesystem.squashfs > build/squashfs-list.txt 2>/dev/null || true
if grep -Eq 'squashfs-root/usr/(bin|share/codium)/codium$' build/squashfs-list.txt; then
  echo 'VSCodium: present'
else
  echo 'WARNING: VSCodium is not in the image (its package source may have been unreachable). The build continues.'
fi
unsquashfs -cat build/filesystem.squashfs usr/local/bin/eveem-desktop-setup >/dev/null || fail 'EveEm desktop setup script is missing from live filesystem.'
unsquashfs -cat build/filesystem.squashfs etc/xdg/autostart/eveem-desktop-setup.desktop >/dev/null || fail 'EveEm desktop autostart entry is missing from live filesystem.'

unsquashfs -cat build/filesystem.squashfs var/lib/dpkg/status > build/dpkg-status.txt 2>/dev/null || fail 'Cannot read the package database from the live filesystem.'
grep -Eq '^Package: user-setup$' build/dpkg-status.txt || fail 'user-setup is not installed: live-config would not create the live user.'
for package in network-manager wpasupplicant bluez udisks2 gvfs gvfs-backends gvfs-fuse dosfstools exfatprogs ntfs-3g usbutils chromium file-roller geany; do
  grep -Eq "^Package: ${package}$" build/dpkg-status.txt || fail "${package} is missing from the built live image."
  awk -v p="${package}" '$1=="Package:"{c=($2==p)} c&&$1=="Status:"{print $0}' build/dpkg-status.txt | grep -q 'install ok installed' || fail "${package} is not installed in the built live image."
done
echo 'PASS: core network, Bluetooth, removable-storage, filesystem and desktop apps are installed in the live image.'
rm -f build/dpkg-status.txt

# Every kernel/initrd referenced by the GRUB menu must exist on the ISO.
xorriso -osirrox on -indev "$ISO_OUT" -extract /boot/grub/grub.cfg build/grub.cfg >/dev/null 2>&1 || fail 'Cannot read /boot/grub/grub.cfg from the ISO.'
xorriso -indev "$ISO_OUT" -find / -type f > build/iso-files.txt 2>/dev/null
xorriso -osirrox on -indev "$ISO_OUT" -extract /boot/grub/live-theme/theme.txt build/grub-theme.txt >/dev/null 2>&1 || fail 'GRUB theme missing from the ISO.'
grep -Fq '#D9B26A' build/grub-theme.txt || fail 'GRUB theme is not the EveEm theme.'

xorriso -osirrox on -indev "$ISO_OUT" -extract /boot/grub/splash.png build/splash.png >/dev/null 2>&1
cmp -s build/splash.png config/bootloaders/grub-pc/splash.png || fail 'GRUB splash on the ISO is not the EveEm splash.'
REFS=$(grep -E '^[[:space:]]*(linux|initrd)[[:space:]]' build/grub.cfg | awk '{print $2}' | grep '^/' | sort -u)
[ -n "$REFS" ] || fail 'grub.cfg references no kernel or initrd.'
for f in $REFS; do grep -Fxq "'$f'" build/iso-files.txt || fail "grub.cfg references $f but it is not on the ISO."; done
grep -Fxq "'/boot/grub/fonts/unicode.pf2'" build/iso-files.txt && echo 'PASS: boot menu font is on the ISO' || echo 'WARNING: the boot menu font is missing from the ISO'
echo "GRUB references verified: $(echo $REFS | wc -w) files exist"
# Installer: its kernel version must match the module packages shipped on the ISO.
xorriso -osirrox on -indev "$ISO_OUT" -extract /install/gtk/vmlinuz build/di-vmlinuz >/dev/null 2>&1 || fail 'Installer kernel missing.'
DI_VER=$(file -b build/di-vmlinuz | grep -oE 'version [0-9][^ ]*' | awk '{print $2}')
[ -n "$DI_VER" ] || fail 'Cannot read the installer kernel version.'
grep -Fq "ext4-modules-${DI_VER}-di" build/iso-files.txt || fail "Installer kernel is $DI_VER but the ISO has no matching udeb modules."
echo "Installer kernel $DI_VER matches the udeb modules on the ISO"
rm -f build/di-vmlinuz

rm -f build/filesystem.squashfs build/squashfs-list.txt
printf 'ISO_BYTES=%s\n' "$ISO_BYTES" >> build/build-info.txt
sha256sum "$ISO_OUT" | tee build/SHA256SUMS

cat > build/runtime-test-matrix.txt <<'EOF'
EveEm automated artifact checks:
- Source audit: PASS (required files, shell syntax, duplicate package scan)
- XML configuration: PASS (xmllint)
- Debian base and EveEm identity: PASS (os-release says EveEm, based on Debian 13 Trixie)
- EveEm branding: PASS (release marker, wallpaper, desktop setup and autostart inside squashfs)
- ISO size: PASS (strictly below 3,000,000,000 bytes)
- BIOS/UEFI El Torito entries: PASS (catalogue inspection)

Not tested by this cloud build:
- Actual BIOS boot to desktop
- Actual UEFI boot to desktop
- Live desktop interaction
- Installer completion and installed-system boot
- Dell Latitude E6510 Wi-Fi, graphics acceleration, audio, suspend/resume
EOF

printf '\nBuild artifact prepared: %s\n' "$ISO_OUT"
printf 'Automated structure and content checks passed. Hardware and interactive boot tests remain untested.\n'
 build/dpkg-status.txt || fail 'user-setup is not installed: live-config would not create the live user.'
# Confirm essential connectivity, removable-storage and desktop packages are installed.
for package in network-manager wpasupplicant bluez udisks2 gvfs gvfs-backends gvfs-fuse dosfstools exfatprogs ntfs-3g usbutils chromium file-roller geany; do
  grep -Eq "^Package: ${package}$" build/dpkg-status.txt || fail "${package} is missing from the built live image."
  awk -v p="${package}" '$1=="Package:"{c=($2==p)} c&&$1=="Status:"{print $0}' build/dpkg-status.txt | grep -q 'install ok installed' || fail "${package} is not installed in the built live image."
done
echo 'PASS: core network, Bluetooth, removable-storage, filesystem and desktop apps are installed in the live image.'
rm -f build/dpkg-status.txt

# Every kernel/initrd referenced by the GRUB menu must exist on the ISO.
xorriso -osirrox on -indev "$ISO_OUT" -extract /boot/grub/grub.cfg build/grub.cfg >/dev/null 2>&1 || fail 'Cannot read /boot/grub/grub.cfg from the ISO.'
xorriso -indev "$ISO_OUT" -find / -type f > build/iso-files.txt 2>/dev/null
xorriso -osirrox on -indev "$ISO_OUT" -extract /boot/grub/live-theme/theme.txt build/grub-theme.txt >/dev/null 2>&1 || fail 'GRUB theme missing from the ISO.'
grep -Fq '#D9B26A' build/grub-theme.txt || fail 'GRUB theme is not the EveEm theme.'

xorriso -osirrox on -indev "$ISO_OUT" -extract /boot/grub/splash.png build/splash.png >/dev/null 2>&1
cmp -s build/splash.png config/bootloaders/grub-pc/splash.png || fail 'GRUB splash on the ISO is not the EveEm splash.'
REFS=$(grep -E '^[[:space:]]*(linux|initrd)[[:space:]]' build/grub.cfg | awk '{print $2}' | grep '^/' | sort -u)
[ -n "$REFS" ] || fail 'grub.cfg references no kernel or initrd.'
for f in $REFS; do grep -Fxq "'$f'" build/iso-files.txt || fail "grub.cfg references $f but it is not on the ISO."; done
grep -Fxq "'/boot/grub/fonts/unicode.pf2'" build/iso-files.txt && echo 'PASS: boot menu font is on the ISO' || echo 'WARNING: the boot menu font is missing from the ISO'
echo "GRUB references verified: $(echo $REFS | wc -w) files exist"
# Installer: its kernel version must match the module packages shipped on the ISO.
xorriso -osirrox on -indev "$ISO_OUT" -extract /install/gtk/vmlinuz build/di-vmlinuz >/dev/null 2>&1 || fail 'Installer kernel missing.'
DI_VER=$(file -b build/di-vmlinuz | grep -oE 'version [0-9][^ ]*' | awk '{print $2}')
[ -n "$DI_VER" ] || fail 'Cannot read the installer kernel version.'
grep -Fq "ext4-modules-${DI_VER}-di" build/iso-files.txt || fail "Installer kernel is $DI_VER but the ISO has no matching udeb modules."
echo "Installer kernel $DI_VER matches the udeb modules on the ISO"
rm -f build/di-vmlinuz

rm -f build/filesystem.squashfs build/squashfs-list.txt
printf 'ISO_BYTES=%s\n' "$ISO_BYTES" >> build/build-info.txt
sha256sum "$ISO_OUT" | tee build/SHA256SUMS

cat > build/runtime-test-matrix.txt <<'EOF'
EveEm automated artifact checks:
- Source audit: PASS (required files, shell syntax, duplicate package scan)
- XML configuration: PASS (xmllint)
- Debian base and EveEm identity: PASS (os-release says EveEm, based on Debian 13 Trixie)
- EveEm branding: PASS (release marker, wallpaper, desktop setup and autostart inside squashfs)
- ISO size: PASS (strictly below 3,000,000,000 bytes)
- BIOS/UEFI El Torito entries: PASS (catalogue inspection)

Not tested by this cloud build:
- Actual BIOS boot to desktop
- Actual UEFI boot to desktop
- Live desktop interaction
- Installer completion and installed-system boot
- Dell Latitude E6510 Wi-Fi, graphics acceleration, audio, suspend/resume
EOF

printf '\nBuild artifact prepared: %s\n' "$ISO_OUT"
printf 'Automated structure and content checks passed. Hardware and interactive boot tests remain untested.\n'
