#!/usr/bin/env bash
# Boot-tests the finished image. It boots a throwaway overlay of the image with a minimal seed (only the
# build's SSH key), so the published file itself is never changed. Checks that:
#   - the image boots and sshd comes up (so the SSH host keys were regenerated on boot),
#   - cloud-init finishes with no errors on a new instance,
#   - the desktop services the image enables start on their own,
#   - the build's VNC password file is gone and the VNC service is disabled, ready for each VM's own first boot.
# usage: verify-boot.sh <finished image> <work dir>
set -euo pipefail

IMAGE="$1"; W="$2"
source "$(dirname "$0")/lib.sh"

VDIR="$W/verify"
mkdir -p "$VDIR/seedroot/seed/rocket-verify"
qemu-img create -f qcow2 -F qcow2 -b "$IMAGE" "$VDIR/overlay.qcow2" >/dev/null
{
  echo '#cloud-config'
  echo 'ssh_authorized_keys:'
  echo "  - $(cat "$W/id_ed25519.pub")"
} > "$VDIR/seedroot/seed/rocket-verify/user-data"
printf 'instance-id: rocket-verify\nlocal-hostname: rocket-verify\n' > "$VDIR/seedroot/seed/rocket-verify/meta-data"

bash "$(dirname "$0")/boot.sh" "$VDIR/overlay.qcow2" "$VDIR/seedroot" rocket-verify "$VDIR"
wait_for_ssh "$VDIR" 900

vm 'test -s /etc/ssh/ssh_host_ed25519_key.pub' || { echo "FAIL: no SSH host key after boot"; exit 1; }
echo "ok: SSH host keys regenerated"

vm 'sudo cloud-init status --wait >/dev/null 2>&1; true'
vm 'sudo cloud-init status --format json' > "$VDIR/status.json" || true
vm 'sudo cat /run/cloud-init/result.json' > "$VDIR/result.json"
python3 -I "$(dirname "$0")/check-cloud-init.py" "$VDIR/status.json" "$VDIR/result.json"

vm 'systemctl is-active --quiet vmctl-xorg.service && systemctl is-active --quiet vmctl-session.service' \
  || { echo "FAIL: X or the desktop session did not start on boot"; exit 1; }
echo "ok: X display and desktop session start on boot"

if vm 'systemctl is-enabled --quiet vmctl-vnc.service'; then
  echo "FAIL: vmctl-vnc.service is still enabled in the image"; exit 1
fi
if vm 'sudo test -e /etc/vmctl-vnc.pass'; then
  echo "FAIL: /etc/vmctl-vnc.pass is still in the image"; exit 1
fi
echo "ok: VNC service disabled and no VNC password in the image"

vm 'sudo systemctl poweroff' || true
wait_qemu_exit "$VDIR" 300
echo "verify-boot: passed"
