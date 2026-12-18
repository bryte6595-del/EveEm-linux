#!/usr/bin/env bash
# Boot the ISO's text installer in QEMU and require that it finds the CD, loads its components
# (including the kernel modules that must match the installer kernel) and reaches the first question.
# Usage: scripts/qemu-installer-test.sh path/to/eveem.iso [outdir]
set -Eeuo pipefail
ISO=$(readlink -f "${1:?iso}"); OUT=${2:-build/qemu-installer}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
xorriso -osirrox on -indev "$ISO" -extract /install/vmlinuz "$OUT/vmlinuz" -extract /install/initrd.gz "$OUT/initrd.gz" >/dev/null 2>&1
[ -s "$OUT/vmlinuz" ] && [ -s "$OUT/initrd.gz" ] || { echo "FAIL (installer): installer kernel/initrd missing from the ISO" >&2; exit 1; }
ACCEL=tcg; [ -w /dev/kvm ] && ACCEL=kvm; [ "$ACCEL" = kvm ] && CPU=host || CPU=max
LIMIT=$([ "$ACCEL" = kvm ] && echo 400 || echo 1500)
qemu-system-x86_64 -machine "pc,accel=$ACCEL" -cpu $CPU -m 2048 -cdrom "$ISO" -kernel "$OUT/vmlinuz" -initrd "$OUT/initrd.gz" \
  -append "console=ttyS0,115200 priority=critical" -display none -serial "file:$OUT/serial.log" >"$OUT/qemu.log" 2>&1 &
Q=$!; t=0
while kill -0 $Q 2>/dev/null; do
  sleep 5; t=$((t+5))
  grep -qiE "No kernel modules were found|Failed to load installer component|installation media not found|cannot find the installation" "$OUT/serial.log" 2>/dev/null && { kill $Q; echo "FAIL (installer): $(grep -iE 'No kernel modules|Failed to load|not found|cannot find' "$OUT/serial.log" | head -2)" >&2; exit 1; }
  grep -qiE "Choose language|Select a language|Language" "$OUT/serial.log" 2>/dev/null && grep -qiE "Loading additional components|Detecting hardware|Scanning" "$OUT/serial.log" && { kill $Q; echo "PASS (installer): found the ISO, loaded components and reached the first question in ${t}s"; exit 0; }
  [ $t -ge $LIMIT ] && { kill $Q; echo "FAIL (installer): did not reach the first question in ${LIMIT}s" >&2; tail -20 "$OUT/serial.log" >&2; exit 1; }
done
echo "FAIL (installer): QEMU exited early" >&2; tail -20 "$OUT/serial.log" >&2; exit 1
