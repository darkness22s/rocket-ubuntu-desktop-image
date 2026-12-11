#!/usr/bin/env bash
# Packages the finished image for a GitHub release.
#   usage: package.sh <image> <work dir> <rocket commit> <this repo commit> <run url>
# Output in <work dir>/dist:
#   rocket-ubuntu-desktop-24.04-amd64.qcow2            the image, if it is under 2 GiB
#   rocket-ubuntu-desktop-24.04-amd64.qcow2.part-NN    the image in parts of 1900 MiB, if it is not
#   SHA256SUMS                                         sha256 of the whole image and of each part
#   user-data.redacted.yaml                            the desktop user-data, with placeholders for the two per-VM values
#   installed-packages.txt.gz                          dpkg package list of the built image
#   build-info.txt                                     what the image was built from
#   notes.md                                           the release notes
set -euo pipefail

IMAGE="$1"; W="$2"; ROCKET_SHA="$3"; REPO_SHA="$4"; RUN_URL="$5"
NAME="rocket-ubuntu-desktop-24.04-amd64.qcow2"
PART_SIZE="1900M"        # GitHub release assets are limited to 2 GiB each
DIST="$W/dist"
mkdir -p "$DIST"

cp "$IMAGE" "$DIST/$NAME"
cd "$DIST"

size_bytes=$(stat -c %s "$NAME")
full_sha=$(sha256sum "$NAME" | awk '{print $1}')
qemu-img info "$NAME" > qemu-info.txt
virtual=$(awk -F': ' '/^virtual size/ {print $2}' qemu-info.txt)

parts=()
if [ "$size_bytes" -gt $((1900 * 1024 * 1024)) ]; then
  split -d -a 2 -b "$PART_SIZE" "$NAME" "$NAME.part-"
  rm -f "$NAME"
  parts=("$NAME".part-*)
  upload=("${parts[@]}")
else
  upload=("$NAME")
fi

{
  echo "$full_sha  $NAME   (whole image; after joining the parts, if any)"
  for f in "${upload[@]}"; do
    sha256sum "$f"
  done
} > SHA256SUMS
cp "$W/user-data.redacted.yaml" .

ubuntu_build_info=$(tr '\n' ' ' < "$W/build.info" 2>/dev/null || echo unknown)
{
  echo "image: $NAME"
  echo "virtual size: $virtual"
  echo "image file size bytes: $size_bytes"
  echo "image sha256: $full_sha"
  echo "rocket commit (seed.js, desktop profile): $ROCKET_SHA"
  echo "ubuntu base image: noble-server-cloudimg-amd64.img, sha256 $(cat "$W/base/base-image.sha256")"
  echo "ubuntu base image verified with: SHA256SUMS.gpg (Canonical cloud image key) and SHA256SUMS"
  echo "guest /etc/cloud/build.info: $ubuntu_build_info"
  echo "qemu: $(qemu-system-x86_64 --version | head -1)"
  echo "built by: $RUN_URL"
  echo "build workflow commit: $REPO_SHA"
} > build-info.txt

gzip -9 -c "$W/installed-packages.txt" > installed-packages.txt.gz
rm -f qemu-info.txt

{
  echo "## Rocket Ubuntu desktop image"
  echo
  echo "Ubuntu 24.04 (noble, amd64) with Rocket's desktop profile applied, built from darkness22s/rocket at \`$ROCKET_SHA\`."
  echo "The README in the repository has the rebuild steps, what is installed, and the licence notes."
  echo
  echo "Files:"
  echo
  echo '| File | Bytes |'
  echo '| --- | --- |'
  for f in "${upload[@]}"; do
    echo "| \`$f\` | $(stat -c %s "$f") |"
  done
  echo "| \`SHA256SUMS\` | $(stat -c %s SHA256SUMS) |"
  echo "| \`user-data.redacted.yaml\` | $(stat -c %s user-data.redacted.yaml) |"
  echo "| \`installed-packages.txt.gz\` | $(stat -c %s installed-packages.txt.gz) |"
  echo "| \`build-info.txt\` | $(stat -c %s build-info.txt) |"
  echo
  if [ "${#parts[@]}" -gt 0 ]; then
    echo "The image is split into parts (GitHub limits each asset to 2 GiB). Join them, then check:"
    echo
    echo '```'
    echo "cat $NAME.part-* > $NAME"
    echo "sha256sum -c SHA256SUMS --ignore-missing"
    echo '```'
  else
    echo "Check: \`sha256sum -c SHA256SUMS --ignore-missing\`"
  fi
  echo
  echo "Image sha256: \`$full_sha\`"
  echo
  echo "Built by $RUN_URL"
} > notes.md

echo "packaged: $(ls -1 | tr '\n' ' ')"
cat SHA256SUMS
