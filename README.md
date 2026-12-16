# EveEm

A calm, dark desktop for Linux. EveEm is based on Debian 13 and is dressed with its own name, logo, gold-lined dark look and wallpapers.

EveEm is a Debian 13 (Trixie) live desktop project using XFCE, aimed at a broad range of 64-bit Intel and AMD PCs, including older integrated-graphics laptops.

## Current development target

- Debian GNU/Linux 13 (Trixie), amd64
- XFCE desktop with EveEm wallpaper and Arc-Dark / Papirus-Dark defaults
- Live USB image with BIOS and UEFI boot entries
- Debian Installer live mode
- Firmware packages for common Intel, Broadcom, Realtek, Atheros and miscellaneous devices
- ISO target strictly below 3 GB

## Build

The supported cloud build runs through GitHub Actions. Open the **Actions** tab and run **Build EveEm ISO**, or push a commit to `main`.

The build performs a source audit, validates XML, builds in Debian Trixie, checks the ISO boot catalogue, extracts and inspects the live SquashFS, confirms the Debian Trixie base and EveEm branding, enforces the size limit, and records a SHA-256 checksum.

## Testing status

A successful cloud build proves that the image was assembled and passed the listed structural checks. It does not prove that a physical PC boots, that every device works, or that installation completes. See [docs/RELEASE-GATES.md](docs/RELEASE-GATES.md).

## Project

https://github.com/bryte6595-del/kestrel-linux
