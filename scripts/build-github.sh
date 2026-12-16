#!/bin/bash
set -Eeuo pipefail
cd /work

mkdir -p build
exec > >(tee build/build.log) 2>&1
fail() { echo "ERROR: $*" >&2; exit 1; }

echo "== Kestrel source audit =="
bash scripts/audit-source.sh

echo "== Install Debian Trixie build tools =="
apt-get update
apt-get install -y --no-install-recommends \
  live-build debootstrap ca-certificates xorriso squashfs-tools \
  dosfstools mtools grub-pc-bin grub-efi-amd64-bin file libxml2-utils

for cmd in apt-get lb xorriso sha256sum stat grep xmllint unsquashfs; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Required command not found: $cmd"
done

echo "== Validate XML configuration =="
find config/includes.chroot -type f -name '*.xml' -print0 | xargs -0 -r xmllint --noout

lb --version | tee build/live-build-version.txt
VERSION_VALUE=$(tr -d '[:space:]' < VERSION)
printf 'Kestrel version: %s\n' "$VERSION_VALUE" > build/build-info.txt
printf 'Build date (UTC): %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> build/build-info.txt
printf 'Builder: Debian Trixie container\n' >> build/build-info.txt

# Remove stale outputs and generated configuration for a clean, reproducible run.
rm -f ./*.iso build/*.iso build/SHA256SUMS build/boot-report.txt build/live-directory.txt build/filesystem.squashfs
rm -f config/binary config/bootstrap config/chroot config/common config/source
rm -rf config/hooks

echo "== Configure and build the live system =="
lb config
lb config --validate
lb build

shopt -s nullglob
isos=( ./*.iso )
(("${#isos[@]}" > 0)) || fail 'Live Build completed without producing an ISO.'

ISO_OUT="build/kestrel-linux-amd64.iso"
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

MARKER=$(unsquashfs -cat build/filesystem.squashfs etc/kestrel-release) || fail 'Kestrel release marker is missing from the live filesystem.'
printf '%s\n' "$MARKER"
grep -Fq "Kestrel Linux $VERSION_VALUE" <<< "$MARKER" || fail 'Live filesystem Kestrel version does not match source VERSION.'

OS_RELEASE=$(unsquashfs -cat build/filesystem.squashfs etc/os-release) || fail 'Live filesystem os-release is missing.'
grep -Fq 'VERSION_CODENAME=trixie' <<< "$OS_RELEASE" || fail 'Live filesystem is not Debian Trixie.'
grep -Fq 'ID=debian' <<< "$OS_RELEASE" || fail 'Live filesystem base is not Debian.'

unsquashfs -cat build/filesystem.squashfs usr/share/backgrounds/kestrel/kestrel-wallpaper.svg >/dev/null || fail 'Kestrel wallpaper is missing from live filesystem.'
unsquashfs -cat build/filesystem.squashfs usr/local/bin/kestrel-desktop-setup >/dev/null || fail 'Kestrel desktop setup script is missing from live filesystem.'
unsquashfs -cat build/filesystem.squashfs etc/xdg/autostart/kestrel-desktop-setup.desktop >/dev/null || fail 'Kestrel desktop autostart entry is missing from live filesystem.'

printf 'ISO_BYTES=%s\n' "$ISO_BYTES" >> build/build-info.txt
sha256sum "$ISO_OUT" | tee build/SHA256SUMS

cat > build/runtime-test-matrix.txt <<'EOF'
Kestrel automated artifact checks:
- Source audit: PASS (required files, shell syntax, duplicate package scan)
- XML configuration: PASS (xmllint)
- Debian base: PASS (Debian 13 Trixie os-release inside squashfs)
- Kestrel branding: PASS (release marker, wallpaper, desktop setup and autostart inside squashfs)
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
