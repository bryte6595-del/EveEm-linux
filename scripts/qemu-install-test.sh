#!/usr/bin/env bash
# Full unattended install of the ISO onto a blank disk in QEMU, then inspect the INSTALLED system.
# This catches problems the live boot never shows (packages the installer removes, missing branding, apt sources).
# Usage: scripts/qemu-install-test.sh path/to/eveem.iso [outdir]   (needs root for the loop mount)
set -Eeuo pipefail
ISO=$(readlink -f "${1:?iso}"); OUT=${2:-build/qemu-install}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
fail() { echo "FAIL (install): $*" >&2; exit 1; }
xorriso -osirrox on -indev "$ISO" -extract /install/vmlinuz "$OUT/vmlinuz" -extract /install/initrd.gz "$OUT/initrd.gz" >/dev/null 2>&1
[ -s "$OUT/vmlinuz" ] || fail "installer kernel missing"
cat > "$OUT/preseed.cfg" <<'PS'
d-i debian-installer/locale string en_US.UTF-8
d-i keyboard-configuration/xkb-keymap select us
d-i netcfg/choose_interface select auto
d-i netcfg/get_hostname string eveem
d-i netcfg/get_domain string local
d-i mirror/country string manual
d-i passwd/root-login boolean false
d-i passwd/user-fullname string EveEm Test
d-i passwd/username string tester
d-i passwd/user-password password testpass
d-i passwd/user-password-again password testpass
d-i clock-setup/utc boolean true
d-i time/zone string Africa/Accra
d-i clock-setup/ntp boolean false
d-i partman-auto/disk string /dev/sda
d-i partman-auto/method string regular
d-i partman-auto/choose_recipe select atomic
d-i partman-auto/init_automatically_partition select biggest_free
d-i partman-partitioning/default_label string msdos
d-i partman-partitioning/confirm_write_new_label boolean true
d-i partman-basicfilesystems/no_swap boolean false
d-i partman/choose_partition select finish
d-i partman/confirm boolean true
d-i partman/confirm_nooverwrite boolean true
d-i grub-installer/only_debian boolean true
d-i grub-installer/with_other_os boolean false
d-i grub-installer/bootdev string /dev/sda
d-i debian-installer/exit/poweroff boolean true
d-i finish-install/reboot_in_progress note
PS
( cd "$OUT" && echo preseed.cfg | cpio -H newc -o 2>/dev/null | gzip > pre.gz && cat initrd.gz pre.gz > initrd-pre.gz )
qemu-img create -f raw "$OUT/disk.img" 12G >/dev/null
ACCEL=tcg; [ -w /dev/kvm ] && ACCEL=kvm; [ "$ACCEL" = kvm ] && CPU=host || CPU=max
LIMIT=$([ "$ACCEL" = kvm ] && echo 1500 || echo 6000)
timeout "$LIMIT" qemu-system-x86_64 -machine "pc,accel=$ACCEL" -cpu $CPU -smp 2 -m 2048 -cdrom "$ISO" -drive file="$OUT/disk.img",format=raw,if=ide \
  -kernel "$OUT/vmlinuz" -initrd "$OUT/initrd-pre.gz" -append "console=ttyS0,115200 auto=true priority=critical" \
  -display none -serial "file:$OUT/serial.log" -no-reboot >"$OUT/qemu.log" 2>&1 || { tail -c 1500 "$OUT/serial.log" >&2; fail "installer did not finish (timeout or crash)"; }
# Boot the INSTALLED disk once, shut it down cleanly, then look at what first boot did.
rm -f "$OUT/mon.sock"
qemu-system-x86_64 -machine "pc,accel=$ACCEL" -cpu $CPU -smp 2 -m 2048 -drive file="$OUT/disk.img",format=raw,if=ide \
  -display none -serial "file:$OUT/boot-serial.log" -monitor "unix:$OUT/mon.sock,server,nowait" -no-reboot >"$OUT/qemu-boot.log" 2>&1 &
QPID=$!
sleep $([ "$ACCEL" = kvm ] && echo 100 || echo 600)
echo system_powerdown | socat - "UNIX-CONNECT:$OUT/mon.sock" >/dev/null 2>&1 || true
for _ in $(seq 60); do kill -0 $QPID 2>/dev/null || break; sleep 2; done
kill $QPID 2>/dev/null || true; wait $QPID 2>/dev/null || true
LOOP=$(losetup -fP --show "$OUT/disk.img"); MNT="$OUT/mnt"; mkdir -p "$MNT"
trap 'umount "$MNT" 2>/dev/null || true; losetup -d "$LOOP" 2>/dev/null || true' EXIT
mount -o ro "${LOOP}p1" "$MNT" || fail "installed root partition would not mount"
chk() { local what=$1; shift; if "$@"; then echo "PASS (install): $what"; else fail "$what"; fi; }
inst() { grep -qE "^Package: $1\$" "$MNT/var/lib/dpkg/status" && awk -v p="$1" '$1=="Package:"{c=($2==p)} c&&$1=="Status:"{print $0}' "$MNT/var/lib/dpkg/status" | grep -q 'install ok installed'; }
chk "ca-certificates survived the install" inst ca-certificates
chk "openssl survived the install" inst openssl
chk "chromium is installed" inst chromium
chk "vlc is installed" inst vlc
chk "openttd is installed" inst openttd
if inst codium; then echo "PASS (install): optional VSCodium package survived the install"; else echo "SKIP (install): optional VSCodium package was unavailable in this build"; fi
chk "os-release says EveEm" grep -q 'NAME="EveEm"' "$MNT/etc/os-release"
chk "installed GRUB menu is EveEm" grep -q 'EveEm' "$MNT/boot/grub/grub.cfg"
chk "GRUB theme installed" test -s "$MNT/boot/grub/themes/eveem/theme.txt"
chk "quiet splash on the installed kernel line" grep -q 'quiet splash' "$MNT/boot/grub/grub.cfg"
chk "first-boot service present" test -e "$MNT/etc/systemd/system/multi-user.target.wants/eveem-firstboot.service"
chk "tester user exists" grep -q '^tester:' "$MNT/etc/passwd"
chk "first boot ran on the installed system" test -f "$MNT/var/lib/eveem/firstboot.done"
chk "Debian apt sources written" grep -q 'deb.debian.org' "$MNT/etc/apt/sources.list.d/debian.sources"
chk "cdrom apt source disabled" bash -c "! grep -q '^deb cdrom' '$MNT/etc/apt/sources.list'"
chk "memory tuning installed" grep -q "vm.swappiness" "$MNT/etc/sysctl.d/90-eveem.conf"
chk "boot-slowing timers disabled" bash -c "! test -e \"$MNT/etc/systemd/system/timers.target.wants/apt-daily.timer\""
chk "login screen style installed" test -s "$MNT/var/lib/lightdm/.config/gtk-3.0/gtk.css"
chk "welcome window installed" test -x "$MNT/usr/local/bin/eveem-welcome"
chk "login screen started on the installed system" test -d "$MNT/var/log/lightdm"
echo "PASS (install): full install completed and the installed system looks right"
