# Build decisions

## Why Debian 13 Trixie

Debian 13 is the current Stable major release at project start. Kestrel tracks the stable codename `trixie`, not the moving `stable` alias, so a future Debian release does not silently change the build base.

## Why build in a container

The user's Mint installation may contain an old `live-build`. Building inside a Debian Trixie container isolates the build tools from the host and avoids relying on the host's package versions. The container is disposable; the project directory is the only mounted working directory. Rootful Podman is used for live-build mount/chroot operations. A privileged container shares the host kernel and is not equivalent to a full virtual machine.

## Why XFCE

XFCE is a practical starting point for an older laptop with integrated graphics. Visual customization will be layered on after the unmodified base image builds and boots.

## Installer decision

The initial configuration requests Debian Installer's `live` mode. This is intended to install the live system itself. It must be validated in a virtual machine before the project claims to be installable.

## Firmware

The `non-free-firmware` archive component is enabled and firmware packages are selected because wireless and other laptop devices may require redistributable firmware. Exact E6510 device IDs still need to be checked on the target machine.
