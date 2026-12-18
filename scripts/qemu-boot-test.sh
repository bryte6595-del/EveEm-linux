#!/usr/bin/env bash
# Boot the built ISO in QEMU (legacy BIOS or UEFI) through the real GRUB menu,
# then check over a serial console that the live system really comes up.
# Usage: scripts/qemu-boot-test.sh <bios|uefi> path/to/eveem.iso [outdir]
set -Eeuo pipefail
MODE=${1:?bios|uefi}; ISO=${2:?iso path}; OUT=${3:-build/qemu-$MODE}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd); ISO=$(readlink -f "$ISO")
MON="$OUT/mon"; SER="$OUT/ser"; LOG="$OUT/serial.log"; rm -f "$MON" "$SER" "$LOG"
fail(){ echo "FAIL ($MODE): $*" >&2; shot final || true; kill_qemu; exit 1; }
kill_qemu(){ [ -n "${QPID:-}" ] && kill "$QPID" 2>/dev/null || true; [ -n "${RPID:-}" ] && kill "$RPID" 2>/dev/null || true; }
mon(){ echo "$1" | socat - "UNIX-CONNECT:$MON" >/dev/null 2>&1 || true; }
shot(){ mon "screendump $OUT/$1.ppm"; sleep 1; python3 -c "from PIL import Image;Image.open('$OUT/$1.ppm').save('$OUT/$1.png')" 2>/dev/null && rm -f "$OUT/$1.ppm"; }
typestr(){ local s=$1 i c; for ((i=0;i<${#s};i++)); do c=${s:i:1}; case $c in
  ' ') c=spc;; [A-Z]) c="shift-${c,,}";; '=') c=equal;; ',') c=comma;; '.') c=dot;; '-') c=minus;; esac; mon "sendkey $c"; sleep 0.15; done; }
ACCEL=tcg; [ -w /dev/kvm ] && ACCEL=kvm
case $MODE in
  bios) FW=(-machine "pc,accel=$ACCEL");;
  uefi) CODE=/usr/share/OVMF/OVMF_CODE_4M.fd; cp /usr/share/OVMF/OVMF_VARS_4M.fd "$OUT/vars.fd"
        FW=(-machine "q35,accel=$ACCEL" -drive "if=pflash,format=raw,readonly=on,file=$CODE" -drive "if=pflash,format=raw,file=$OUT/vars.fd");;
  *) echo "mode?"; exit 2;; esac
[ "$ACCEL" = kvm ] && CPU=host || CPU=max
qemu-system-x86_64 "${FW[@]}" -cpu $CPU -smp 2 -m 3072 -cdrom "$ISO" -boot d -vga std -display none \
  -monitor "unix:$MON,server,nowait" -serial "unix:$SER,server,nowait" >"$OUT/qemu.log" 2>&1 &
QPID=$!
for i in $(seq 30); do [ -S "$SER" ] && break; sleep 1; done
# One serial client does everything: logs the console, logs in, runs the checks.
python3 -I "$(dirname "$0")/qemu-serial-checks.py" "$SER" "$LOG" "$OUT/checks.txt" "$ACCEL" & DPID=$!
sleep 20; shot grub-menu
# Edit the first menu entry (the live system) to add a serial console, then boot it.
mon "sendkey e"; sleep 2; mon "sendkey down"; sleep 1; mon "sendkey down"; sleep 1; mon "sendkey end"; sleep 1
typestr " console=ttyS0,115200"; sleep 1; shot grub-edit
mon "sendkey ctrl-x"
LIMIT=$([ "$ACCEL" = kvm ] && echo 900 || echo 2400)
t=0; while kill -0 $DPID 2>/dev/null; do sleep 5; t=$((t+5)); [ $t -ge $LIMIT ] && { kill $DPID; fail "timed out after ${LIMIT}s"; }; done
wait $DPID && rc=0 || rc=$?
cat "$OUT/checks.txt" 2>/dev/null || true
shot final
kill_qemu
[ $rc -eq 0 ] || fail "see $OUT/checks.txt and $LOG"
echo "PASS ($MODE): GRUB -> kernel+initrd -> live user created -> desktop session running"
