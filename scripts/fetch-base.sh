#!/usr/bin/env bash
# Downloads the Ubuntu 24.04 (noble) amd64 cloud image and verifies it.
#   1. SHA256SUMS must carry a valid signature from Canonical's cloud image key (gpgv).
#   2. The image must match its line in that signed SHA256SUMS (sha256).
# usage: fetch-base.sh <dir>
set -euo pipefail

OUT_DIR="${1:?usage: fetch-base.sh <dir>}"
BASE_URL="https://cloud-images.ubuntu.com/noble/current"
IMG="noble-server-cloudimg-amd64.img"
KEYRING="/usr/share/keyrings/ubuntu-cloudimage-keyring.gpg"

mkdir -p "$OUT_DIR"
cd "$OUT_DIR"

test -s "$KEYRING" || { echo "missing $KEYRING (install the ubuntu-keyring package)" >&2; exit 1; }

curl -fsSL --retry 3 -o SHA256SUMS "$BASE_URL/SHA256SUMS"
curl -fsSL --retry 3 -o SHA256SUMS.gpg "$BASE_URL/SHA256SUMS.gpg"
gpgv --keyring "$KEYRING" SHA256SUMS.gpg SHA256SUMS
echo "SHA256SUMS signature: good"

curl -fsSL --retry 3 -o "$IMG" "$BASE_URL/$IMG"
grep -E " \*?${IMG}\$" SHA256SUMS | sha256sum -c -

# Record what was built from, for build-info.txt.
sha256sum "$IMG" | awk '{print $1}' > base-image.sha256
echo "base image: $(cat base-image.sha256)"
