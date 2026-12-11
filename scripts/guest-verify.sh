#!/usr/bin/env bash
# Runs inside the build guest as root:  ssh ... 'sudo bash -s' < scripts/guest-verify.sh
# Checks that the desktop profile's first boot left a working system. Each check must pass.
# The first failure stops the script with a non-zero exit, so the build fails.
set -euo pipefail

ok() { echo "ok: $*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

# 1. The services the desktop profile enables are running.
for unit in vmctl-xorg.service vmctl-session.service vmctl-taskbar.service vmctl-vnc.service docker.service; do
  systemctl is-active --quiet "$unit" || fail "$unit is not active"
  ok "$unit active"
done

# 2. No unit failed, anywhere.
failed=$(systemctl --failed --no-legend --plain || true)
[ -z "$failed" ] || fail "failed units: $failed"
ok "no failed units"

# 3. The X display answers, and the desktop user can use it.
geom=$(sudo -u ubuntu env DISPLAY=:0 xdotool getdisplaygeometry 2>/dev/null || true)
[ -n "$geom" ] || fail "X display :0 does not answer"
ok "X display :0 answers: $geom"

# 4. The AT-SPI accessibility bus is running (the desktop session starts it).
pgrep -x at-spi-bus-launcher >/dev/null || fail "at-spi-bus-launcher is not running"
ok "AT-SPI bus running"

# 5. Docker answers, and the desktop user is in the docker group.
docker info >/dev/null 2>&1 || fail "docker info fails"
case " $(id -nG ubuntu) " in *" docker "*) ;; *) fail "ubuntu is not in the docker group" ;; esac
ok "docker answers; ubuntu is in the docker group"

# 6. A browser is installed: Google Chrome, or the Chromium snap as the documented fallback.
if command -v google-chrome-stable >/dev/null 2>&1; then
  ok "browser: $(google-chrome-stable --version 2>/dev/null | head -1)"
elif snap list chromium >/dev/null 2>&1; then
  ok "browser: Chromium snap (Chrome fallback)"
else
  fail "no browser installed (neither google-chrome-stable nor the chromium snap)"
fi

# 7. CUA Driver is installed for the desktop user.
test -x /home/ubuntu/.local/bin/cua-driver || fail "CUA Driver is not installed at /home/ubuntu/.local/bin/cua-driver"
ok "CUA Driver installed: $(sudo -u ubuntu /home/ubuntu/.local/bin/cua-driver --version 2>/dev/null | head -1 || echo 'version not reported')"

# 8. Rocket's look is in place.
test -s /usr/share/backgrounds/rocket/wallpaper.png || fail "wallpaper missing"
test -s /usr/local/share/applications/vmctl-apps.desktop || fail "taskbar launcher missing"
test -s /home/ubuntu/.config/tint2/tint2rc || fail "tint2 config missing"
ok "wallpaper, launchers and taskbar config present"

echo "verify: all checks passed"
