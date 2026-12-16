# Kestrel release gates

A source audit is not an ISO build test. A successful ISO build is not a boot test. A virtual-machine boot is not proof of compatibility with the Dell Latitude E6510.

A release may be called a bootable Kestrel ISO only after all applicable gates pass:

1. Source audit: shell syntax, configuration review, package-list checks.
2. Build: clean build in Debian Trixie container; record exact live-build version and build logs.
3. Artifact inspection: ISO exists, nonzero size, SHA-256 recorded, expected live filesystem and boot files present.
4. BIOS VM boot: reaches live desktop.
5. UEFI VM boot: reaches live desktop.
6. Installer VM test: installation completes and installed system boots.
7. Hardware test: E6510 boots, display works, Wi-Fi and audio are checked, suspend/resume is checked.

Any gate not actually executed must be marked UNTESTED, never PASS.
