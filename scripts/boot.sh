#!/usr/bin/env bash
# Boots a qcow2 disk in QEMU (KVM, daemonized) with the same cloud-init datasource Rocket uses:
# NoCloud over the network, seed at http://10.0.2.2:8000/seed/<name>/. In QEMU's user networking,
# 10.0.2.2 is the host's loopback, so the seed server only listens on 127.0.0.1.
#
# usage: boot.sh <disk> <seedroot dir> <instance name> <work dir>
# Writes <work dir>/qemu.pid, <work dir>/console.log and <work dir>/seed-http.pid.
set -euo pipefail

DISK="$1"; SEEDROOT="$2"; NAME="$3"; WORK="$4"
CPUS="${CPUS:-4}"
MEM_MB="${MEM_MB:-4096}"   # the desktop profile's memoryMB in Rocket's seed.js

python3 -m http.server 8000 --bind 127.0.0.1 --directory "$SEEDROOT" >"$WORK/seed-http.log" 2>&1 &
echo $! > "$WORK/seed-http.pid"

# Rocket's qemuArgs(), with the same machine, drive, network and SMBIOS seed string.
qemu-system-x86_64 \
  -name "$NAME" \
  -machine q35,accel=kvm -cpu max -smp "$CPUS" -m "$MEM_MB" \
  -drive "file=$DISK,format=qcow2,if=virtio,discard=unmap" \
  -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22" \
  -device virtio-net-pci,netdev=net0 \
  -smbios "type=1,serial=ds=nocloud-net;s=http://10.0.2.2:8000/seed/$NAME/" \
  -display none -monitor none \
  -serial "file:$WORK/console.log" \
  -rtc base=utc \
  -pidfile "$WORK/qemu.pid" \
  -daemonize

echo "QEMU started: pid $(cat "$WORK/qemu.pid"), accel kvm, ${CPUS} vCPU, ${MEM_MB} MiB"
