#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

if ! command -v podman >/dev/null 2>&1; then
    echo "ERROR: Podman is required. Install it before building." >&2
    exit 1
fi
if ! command -v sudo >/dev/null 2>&1; then
    echo "ERROR: sudo is required to run the build container with mount capabilities." >&2
    exit 1
fi

HOST_UID=$(id -u)
HOST_GID=$(id -g)
mkdir -p build/apt-cache/archives/partial build/apt-cache/lists/partial

# Rootful Podman is used because live-build needs mount/chroot operations.
# Keep the container's APT indexes and downloaded .deb files on the host so
# interrupted builds do not throw away completed downloads.
restore_ownership() {
    sudo chown -R "$HOST_UID:$HOST_GID" "$ROOT" 2>/dev/null || true
}
trap restore_ownership EXIT HUP INT TERM

ROOTLESS=$(sudo podman info --format '{{.Host.Security.Rootless}}')
if [ "$ROOTLESS" != "false" ]; then
    echo "ERROR: Podman did not report a rootful engine; refusing an unreliable build." >&2
    exit 1
fi

# Never let a stale ISO make a failed build look successful.
rm -f build/*.iso build/SHA256SUMS build/live-build-version.txt

sudo podman run --rm --privileged --dns 1.1.1.1 \
    -v "$ROOT:/work" \
    -v "$ROOT/build/apt-cache/archives:/var/cache/apt/archives" \
    -v "$ROOT/build/apt-cache/lists:/var/lib/apt/lists" \
    -w /work \
    docker.io/library/debian:trixie-slim \
    sh -euxc '
        apt-get update
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
            live-build debootstrap ca-certificates xorriso squashfs-tools \
            dosfstools mtools grub-pc-bin grub-efi-amd64-bin file

        mkdir -p build
        lb --version | tee build/live-build-version.txt

        # Remove generated configuration and Live Build generated hook links.
        rm -f ./*.iso
        rm -f config/binary config/bootstrap config/chroot config/common config/source
        find config/hooks -type f ! -name '*eveem*' -delete 2>/dev/null || true

        # auto/config applies the complete project configuration.
        lb config --validate
        lb build

        found_iso=false
        for ISO_FILE in ./*.iso; do
            [ -f "$ISO_FILE" ] || continue
            cp -f "$ISO_FILE" build/
            found_iso=true
        done
        [ "$found_iso" = true ]
        ISO=$(find build -maxdepth 1 -type f -name "*.iso" -print -quit)
        test -n "$ISO"
        test -s "$ISO"
        ISO_BYTES=$(stat -c %s "$ISO")
        echo "ISO size: $ISO_BYTES bytes"
        if [ "$ISO_BYTES" -ge 3000000000 ]; then
            echo "ERROR: ISO exceeds the 3 GB release limit." >&2
            exit 1
        fi
        sha256sum "$ISO" | tee build/SHA256SUMS
    '

restore_ownership
trap - EXIT HUP INT TERM

echo "Build completed. ISO artifact and SHA-256 are in build/."
