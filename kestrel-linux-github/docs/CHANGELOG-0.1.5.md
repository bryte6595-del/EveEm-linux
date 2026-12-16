# Kestrel Linux 0.1.5

- Set Podman's container DNS explicitly to 1.1.1.1, following successful connectivity testing from the user's Mint host.
- Persist the build container's APT package archive and package index directories under `build/apt-cache/` across container runs.
- Keep stale ISO artifacts from being mistaken for a successful build.
- Preserve the 0.1.4 GRUB bootloader configuration change.

This is a source/build-script update. It is not a boot-tested ISO release.
