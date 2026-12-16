# GitHub cloud build

The workflow is `.github/workflows/build-iso.yml`. It uses a GitHub-hosted Ubuntu runner and builds inside `debian:trixie-slim` so the build tools come from Debian 13 rather than the runner's Ubuntu package set.

The runner invokes `scripts/build-github.sh`, which installs Debian Live Build and ISO inspection tools, applies `auto/config`, builds the live image, enforces the decimal 3 GB cap, inspects the El Torito boot catalogue, checks for `/live/filesystem.squashfs`, and creates a SHA-256 checksum.

The workflow uploads the ISO and evidence as one Actions artifact. Artifacts expire after 14 days under the current workflow setting.

## Limits

- The workflow has run successfully on GitHub for the plain Debian version; the EveEm version's first result is recorded in the changelog once it is booted and tested.
- ISO structure checks cannot replace actual BIOS and UEFI boots.
- A virtual-machine boot does not replace a test on the Dell Latitude E6510.
- Do not describe the ISO as a verified release until all release gates in `RELEASE-GATES.md` have passed.
