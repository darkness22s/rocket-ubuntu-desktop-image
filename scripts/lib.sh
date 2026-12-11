# Shared helpers for the image build. Source this file. It needs W, the build work dir.
# Nothing here prints a secret.

SSH_KEY="$W/id_ed25519"
SSH_OPTS=(
  -i "$SSH_KEY" -p 2222
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
  -o LogLevel=ERROR -o ConnectTimeout=10 -o BatchMode=yes -o ServerAliveInterval=30
)

# Runs a command in the guest as the login user (ubuntu, passwordless sudo).
vm() { ssh "${SSH_OPTS[@]}" ubuntu@127.0.0.1 "$@"; }

# Copies a script into the guest and runs it as root. The script runs with stdin closed, so no command in
# it can read the rest of the script. Extra arguments go to the script.
#   vm_sudo_script <script> [args...]
vm_sudo_script() {
  local script="$1"; shift
  local remote="/tmp/rocket-$(basename "$script")"
  vm "cat > $remote" < "$script"
  vm "sudo bash $remote $* </dev/null; rc=\$?; sudo rm -f $remote; exit \$rc"
}

# Waits until sshd in the guest answers. Fails early if QEMU has already exited.
#   wait_for_ssh <work dir> <timeout seconds>
wait_for_ssh() {
  local work="$1" timeout_s="$2" start now
  start=$(date +%s)
  while true; do
    if vm true 2>/dev/null; then
      echo "ssh is up after $(( $(date +%s) - start ))s"
      return 0
    fi
    if ! kill -0 "$(cat "$work/qemu.pid")" 2>/dev/null; then
      echo "QEMU exited before ssh came up" >&2
      return 1
    fi
    now=$(date +%s)
    if [ $((now - start)) -gt "$timeout_s" ]; then
      echo "ssh did not come up within ${timeout_s}s" >&2
      return 1
    fi
    sleep 10
  done
}

# Waits for QEMU to exit (the guest powered off). Kills it after the timeout and stops the seed server.
#   wait_qemu_exit <work dir> <timeout seconds>
wait_qemu_exit() {
  local work="$1" timeout_s="$2" start
  start=$(date +%s)
  while kill -0 "$(cat "$work/qemu.pid")" 2>/dev/null; do
    if [ $(( $(date +%s) - start )) -gt "$timeout_s" ]; then
      echo "guest did not power off within ${timeout_s}s; killing QEMU" >&2
      kill "$(cat "$work/qemu.pid")" 2>/dev/null || true
      sleep 5
      break
    fi
    sleep 5
  done
  kill "$(cat "$work/seed-http.pid")" 2>/dev/null || true
  echo "QEMU has exited"
}
