import socket, sys, time
ser, log, out, accel = sys.argv[1:5]
fast = accel == "kvm"
s = socket.socket(socket.AF_UNIX); s.connect(ser); s.settimeout(1)
buf = ""; lf = open(log, "w")
def pump(sec):
    global buf
    end = time.time() + sec
    while time.time() < end:
        try: d = s.recv(65536).decode("utf8", "replace")
        except socket.timeout: continue
        if not d: break
        buf += d; lf.write(d); lf.flush()
def wait_for(pat, sec):
    end = time.time() + sec
    while time.time() < end:
        if pat in buf: return True
        pump(2)
    return pat in buf
res = []
diag = []
def check(name, ok): res.append(("PASS" if ok else "FAIL", name))
def run(cmd, tag, sec=20):
    global buf
    buf = ""; s.send((cmd + f"; echo {tag}_$?_END\n").encode())
    end = time.time() + sec
    while time.time() < end and f"{tag}_" not in buf.split(cmd)[-1] and not buf.rstrip().endswith("_END"):
        pump(1)
    pump(1); return buf
if not wait_for("eveem login:", 900 if fast else 2400):
    check("reached login prompt (kernel, initrd, live-boot, systemd)", False)
else:
    check("reached login prompt (kernel, initrd, live-boot, systemd)", True)
    time.sleep(3); s.send(b"eveem\n"); pump(4); s.send(b"live\n")
    logged = wait_for("eveem@eveem", 120 if fast else 600)
    check("live user 'eveem' exists and can log in", logged)
    if logged:
        ok = False; end = time.time() + (300 if fast else 1500)
        while time.time() < end and not ok:
            ok = "DESK_0_END" in run("pgrep -u eveem -x xfce4-session >/dev/null && pgrep -u eveem -x xfce4-panel >/dev/null", "DESK")
            if not ok: pump(10)
        check("desktop session auto-starts (xfce4-session + xfce4-panel)", ok)
        if not ok:
            for c in ("ps -eo user,pid,comm | grep -Ei 'Xorg|lightdm|xfce|greeter' | head -20",
                      "tail -n 40 /var/log/lightdm/lightdm.log", "tail -n 40 /var/log/lightdm/seat0-greeter.log",
                      "tail -n 30 /var/log/lightdm/x-0.log", "tail -n 40 /var/log/Xorg.0.log", "journalctl -b -p warning --no-pager | tail -n 40",
                      "ls /dev/dri; lspci | grep -i vga"):
                diag.append("$ " + c + "\n" + run(c, "DIAG", 25))
        wp = False; end = time.time() + (120 if fast else 600)
        while time.time() < end and not wp:
            wp = "WP_0_END" in run("grep -q eveem-glow /home/eveem/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml", "WP")
            if not wp: pump(10)
        check("EveEm Eclipse wallpaper is applied at first login", wp)
        check("Wi-Fi helper installed (wpasupplicant)", "PK_0_END" in run("dpkg -s wpasupplicant >/dev/null 2>&1", "PK"))
        au = False; end = time.time() + (90 if fast else 400)
        while time.time() < end and not au:
            au = "AU_0_END" in run("pgrep -u eveem -x pipewire >/dev/null && pgrep -u eveem -x wireplumber >/dev/null", "AU")
            if not au: pump(10)
        check("audio server running (pipewire + wireplumber)", au)
        for pkg in ("vlc", "geany", "openttd", "openttd-opengfx", "pychess", "gnuchess", "kcheckers", "gnome-software", "flatpak", "synaptic", "tlp", "timeshift"):
            check(f"package installed: {pkg}", "PKG_0_END" in run(f"dpkg -s {pkg} >/dev/null 2>&1", "PKG"))
        check("Flathub store source configured (info)", "FH_0_END" in run("flatpak remotes 2>/dev/null | grep -q flathub", "FH"))
        check("compressed RAM swap active (info)", "ZR_0_END" in run("grep -q zram /proc/swaps", "ZR"))
        check("dock panel and app icons configured", "DK_0_END" in run('grep -q panel-3 $HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml && test $(ls $HOME/.config/xfce4/panel/launcher-9*/*.desktop | wc -l) -ge 5', "DK"))
        check("lightdm active", "LDM_0_END" in run("systemctl is-active --quiet lightdm", "LDM"))
        for what, cmd in (("password-prompt agent running", "pgrep -u eveem lxpolkit"), ("Chromium installed", "test -x /usr/bin/chromium"), ("VSCodium installed", "command -v codium")):
            check(what, "W_0_END" in run(cmd + " >/dev/null", "W"))
with open(out, "w") as f:
    for r, n in res: f.write(f"{r}: {n}\n")
    f.write("\n".join(diag))
sys.exit(0 if all(r == "PASS" for r, n in res if "Plank" not in n and "(info)" not in n) else 1)
