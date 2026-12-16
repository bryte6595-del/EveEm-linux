# Kestrel release gates

A source audit is not an ISO build test. A successful ISO build is not a boot test. A virtual-machine boot is not proof of compatibility with the Dell Latitude E6510.

A release may be called a bootable Kestrel ISO only after all applicable gates pass:

1. Source audit: shell syntax, required configuration, package-list checks.
2. Configuration validation: XML is well formed and Debian Live Build accepts the configuration.
3. Build: clean build in Debian Trixie; record exact live-build version and logs.
4. Artifact inspection: ISO exists, is below the size limit, SHA-256 is recorded, expected live filesystem and boot entries are present.
5. In-image inspection: Debian Trixie identity, Kestrel release marker, wallpaper and desktop setup are present in the SquashFS.
6. BIOS VM boot: reaches the live desktop.
7. UEFI VM boot: reaches the live desktop.
8. Installer VM test: installation completes and installed system boots.
9. Hardware test: E6510 boots, display works, Wi-Fi and audio are checked, suspend/resume is checked.

Any gate not actually executed must be marked UNTESTED, never PASS.
