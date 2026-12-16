# Kestrel Linux 0.1.4

- Adds a GRUB configuration override that explicitly searches for the live
  filesystem SquashFS before loading the live kernel. This targets the observed
  GRUB kernel-loading failure; it is a corrective source change, not a verified
  boot fix until a rebuilt ISO is tested on the Dell Latitude E6510.
- Adds the `file` utility to the build container, required by Debian Live Build's
  Debian Installer stage.
- Removes stale root-level ISO files before building.
- Replaces the fragile `find -exec` ISO copy with a quoted shell loop.
- Keeps the Debian 13 Trixie amd64, XFCE, hybrid ISO and BIOS/UEFI design.
