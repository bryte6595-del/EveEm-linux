#!/usr/bin/env bash
set -Eeuo pipefail
# Keep one authoritative cloud-build implementation.
exec bash scripts/build-github.sh
