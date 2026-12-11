#!/usr/bin/env bash
# Runs inside the built guest (root): lists the installed packages and the Ubuntu build info.
#   ssh ... 'sudo bash -s' < scripts/guest-packages.sh
set -euo pipefail
dpkg-query -W -f='${Package}\t${Version}\n'
echo "--- snap"
snap list 2>/dev/null || true
