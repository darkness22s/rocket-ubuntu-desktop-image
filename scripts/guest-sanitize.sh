#!/usr/bin/env bash
# Runs inside the build guest as root, after verification and before shutdown:
#   ssh ... 'sudo bash -s' < scripts/guest-sanitize.sh
# It removes everything specific to this build (the SSH key, the throwaway VNC password, cloud-init
# state, SSH host keys, logs, caches), then scans the whole disk for the throwaway secrets. The scan
# must find nothing. It reads the needles from /run/rocket-needles, which the workflow copies in
# (one secret per line) and this script deletes.
set -euo pipefail

NEEDLES=/run/rocket-needles
HITS=/run/rocket-needle-hits
test -s "$NEEDLES" || { echo "FAIL: no needles to scan for" >&2; exit 1; }
if grep -q '^$' "$NEEDLES"; then echo "FAIL: empty line in needles file" >&2; exit 1; fi

# The VNC server is enabled by Rocket's runcmd on every new VM, so a new VM's cloud-init turns it on again.
systemctl disable --now vmctl-vnc.service || true
rm -f /etc/vmctl-vnc.pass

# SSH: the build's key must not stay authorised. Host keys are regenerated on the first boot of a VM.
rm -f /home/ubuntu/.ssh/authorized_keys /root/.ssh/authorized_keys
rm -f /etc/ssh/ssh_host_*

# cloud-init: a clean state, so a new VM runs its own user-data (instance-id = VM name) on first boot.
# --machine-id also clears /etc/machine-id, so VMs made from this image do not share one.
cloud-init clean --logs --seed --machine-id

# Logs, journal, caches, shell history, temporary files.
rm -rf /var/log/journal/* 2>/dev/null || true
find /var/log -type f -exec truncate -s 0 {} + 2>/dev/null || true
apt-get clean
rm -rf /var/lib/apt/lists/*
rm -f /home/ubuntu/.bash_history /root/.bash_history
rm -rf /var/tmp/* 2>/dev/null || true
find /tmp -mindepth 1 -maxdepth 1 ! -name '.X11-unix' ! -name '.ICE-unix' -exec rm -rf {} + 2>/dev/null || true

# Scan the disk for the throwaway secrets. Only file names are printed, never content.
# grep exits 2 on unreadable files even when it also found matches, so the hits file is what decides.
set +e
grep -rlF -f "$NEEDLES" --exclude-dir=proc --exclude-dir=sys --exclude-dir=dev --exclude-dir=run / >"$HITS" 2>/dev/null
set -e
rm -f "$NEEDLES"
if [ -s "$HITS" ]; then
  echo "FAIL: build secrets found on disk in:" >&2
  cat "$HITS" >&2
  rm -f "$HITS"
  exit 1
fi
rm -f "$HITS"
echo "scan: no build secrets on disk"

fstrim -av || true
sync
echo "sanitize: done"
# The SSH key is gone, so this session is the last way in. Power off from here; the workflow waits for QEMU to exit.
systemctl --no-block poweroff
