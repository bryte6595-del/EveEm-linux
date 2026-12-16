#!/bin/bash
set -Eeuo pipefail
cd /work

mkdir -p build
exec > >(tee build/build.log) 2>&1

fail() { echo "ERROR: $*" >&2; exit 1; }

for cmd in apt-get lb xorriso sha256sum stat find grep; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Required command not found: $cmd"
done

apt-get update
apt-get install -y --no-install-recommends \
  live-build debootstrap ca-certificates xorriso squashfs-tools \
  dosfstools mtools grub-pc-bin grub-efi-amd64-bin file

lb --version | tee build/live-build-version.txt
printf 'Kestrel version: %s\n' "$(cat VERSION)" > build/build-info.txt
printf 'Build date (UTC): %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> build/build-info.txt
printf 'Builder: Debian Trixie container\n' >> build/build-info.txt

# Remove stale outputs and generated configuration so this is a clean build.
rm -f ./*.iso build/*.iso build/SHA256SUMS build/boot-report.txt
rm -f config/binary config/bootstrap config/chroot config/common config/source
rm -rf config/hooks

# Parse the project configuration with the actual Debian Live Build version.
lb config
lb config --validate
lb build

shopt -s nullglob
isos=( ./*.iso )
((${#isos[@]} > 0)) || fail 'Live Build completed without producing an ISO.'

# Keep one unambiguous named artifact.
ISO_SRC="${isos[0]}"
ISO_OUT="build/kestrel-linux-amd64.iso"
cp -- "$ISO_SRC" "$ISO_OUT"
[ -s "$ISO_OUT" ] || fail 'ISO is empty.'
ISO_BYTES=$(stat -c %s "$ISO_OUT")
echo "ISO size: ${ISO_BYTES} bytes"
(( ISO_BYTES < 3000000000 )) || fail 'ISO is not strictly below 3,000,000,000 bytes.'

# Inspect the ISO's El Torito boot catalogue and live filesystem directory.
xorriso -indev "$ISO_OUT" -report_el_torito plain > build/boot-report.txt 2>&1
xorriso -indev "$ISO_OUT" -ls /live > build/live-directory.txt 2>&1
cat build/boot-report.txt
cat build/live-directory.txt

grep -Eiq 'BIOS|no-emul-boot' build/boot-report.txt || fail 'No recognizable BIOS El Torito boot entry was reported.'
grep -Eiq 'UEFI|UEFI.*boot|platform.*0xef' build/boot-report.txt || fail 'No recognizable UEFI El Torito boot entry was reported.'
grep -Fq 'filesystem.squashfs' build/live-directory.txt || fail 'Live filesystem.squashfs is missing from the ISO.'

echo "ISO_BYTES=${ISO_BYTES}" >> build/build-info.txt
sha256sum "$ISO_OUT" | tee build/SHA256SUMS
printf '\nBuild artifact prepared: %s\n' "$ISO_OUT"
printf 'Structural checks passed. Actual BIOS/UEFI boot and installer operation remain untested until runtime tests are run.\n'
