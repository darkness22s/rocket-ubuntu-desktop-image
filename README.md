# Rocket Ubuntu desktop image

A disk image of **Ubuntu 24.04 (noble, amd64)** with **Rocket's desktop profile** applied, built on GitHub
Actions. Rocket applies the desktop profile at first boot with cloud-init. This image has those first-boot
changes already made, so a VM started from it does not need to install them again.

The image is published on the [Releases](../../releases) page as a qcow2 file. If it is over 2 GiB it is
split into parts, which are joined with `cat`.

## What is in the image

The stock Ubuntu cloud image, plus everything Rocket's desktop profile does on first boot. The list comes from
`src/seed.js` (`ubuntuUserData`, `SETUP_DESKTOP`, `INSTALL_CUA`, `INSTALL_BROWSER`) and `src/look.js` at the
Rocket commit named in the release (`a8dfb281831bea855bbd6048acbf2caa35a02207` for the first build).

- **Packages (apt):** `xserver-xorg-core`, `xserver-xorg-video-dummy`, `xinit`, `openbox`, `xterm`, `tint2`,
  `pcmanfm`, `gnupg`, `at-spi2-core`, `dbus-x11`, `dbus-user-session`, `libxi6`, `x11-utils`, `xdotool`,
  `x11vnc`, `docker.io`, `git`, `curl`, `ca-certificates`, `jq`.
- **Browser:** Google Chrome (`google-chrome-stable`), from Google's apt repository. If that install fails, the
  Chromium snap is installed instead. Rocket's desktop menu calls it "Google Chrome".
- **CUA Driver:** installed for the `ubuntu` user at `/home/ubuntu/.local/bin/cua-driver` by running
  `https://cua.ai/driver/install.sh` with `--no-connect --no-test`. Telemetry is turned off, as Rocket does.
- **Desktop services (systemd, enabled):** `vmctl-xorg` (X on `:0`, 1280x800, dummy driver),
  `vmctl-session` (D-Bus, AT-SPI, openbox, `pcmanfm --desktop`, an xterm), `vmctl-taskbar` (tint2),
  `vmctl-vnc` (x11vnc on port 5900, for the live screen).
- **Look:** the Rocket wallpaper (`/usr/share/backgrounds/rocket/wallpaper.png`), flat monochrome icons,
  the tint2 taskbar with four launchers, an empty desktop, the openbox root menu, and the pcmanfm config.
- **Users and access:** `ubuntu` is in the `docker` and `input` groups. The uinput module is set to load.
  Docker is enabled.
- **Helpers:** `/usr/local/bin/vmctl-install-cua`, `vmctl-install-browser`, `vmctl-setup-desktop`,
  `vmctl-browser`.

Rocket makes these per VM, on that VM's own first boot, so they are **not** in the image:

- the VNC password (`/etc/vmctl-vnc.pass`) and the SSH key for the `ubuntu` user;
- the `vmctl-vnc` service is saved disabled. Each VM's cloud-init enables it again.

A new VM started from this image still runs its own cloud-init on first boot, because the image is saved with
cloud-init's state cleared. That first boot sets the hostname, the SSH key and the VNC password, and runs
Rocket's desktop steps again (the apt installs, the CUA Driver installer and the browser install). This build
does not test that second run on an already-built image.

## Secrets and credentials

- No token, password, SSH key, account or API key from the owner is in the image or in this repository.
- The build makes its own throwaway SSH key and VNC password on each run. Both are deleted before the image is saved.
- Before saving, the build scans the whole disk for the throwaway SSH key and VNC password. The build fails if either is found.
- `user-data.redacted.yaml` in each release is the desktop user-data Rocket generates, with the two per-VM
  values replaced by `<VNC_PASSWORD>` and `<SSH_PUBLIC_KEY>`.
- SSH host keys are removed, so each VM generates its own on first boot.
- The machine ID is cleared, so VMs made from the image do not share one.

The scan only looks for the throwaway values. It does not search for other secrets. The inputs are public
(Ubuntu's signed cloud image, Google's apt repository, cua.ai's installer), so nothing secret goes into the build.

## Licences

This image is a modified build of third-party software. The upstream licences apply to the parts they cover.

- **Ubuntu 24.04 cloud image:** Canonical and the package authors. Each package has its own licence. Ubuntu
  trademarks belong to Canonical and are not licensed by this repository.
- **Google Chrome:** proprietary. It is installed from Google's apt repository and is governed by Google's
  Terms of Service. **This image contains Google Chrome.** Check that redistributing it in a public release
  is allowed before using the release for anything else. The Chromium snap fallback is open source, but it is
  only used when the Chrome install fails.
- **CUA Driver:** `AGENTS.md` in the Rocket repository says MIT. The licence was not checked against the CUA
  Driver source for this build.
- **Rocket (wallpaper, icons, desktop configuration):** `package.json` in `darkness22s/rocket` says MIT. The
  repository has **no LICENSE file** at the pinned commit, so the licence of those files is only declared in
  `package.json`.
- **This repository (scripts and workflow):** no licence has been chosen yet.

## How the image is built

Everything runs on GitHub-hosted Linux runners. Nothing is built on a personal machine.

1. The workflow downloads the Ubuntu 24.04 cloud image (`cloud-images.ubuntu.com/noble/current`) and checks
   `SHA256SUMS.gpg` against the Ubuntu cloud image keyring, then the image's sha256.
2. `scripts/make-seed.js` loads `src/seed.js` from `darkness22s/rocket` at the pinned commit and calls
   `userData()` with the desktop profile. The VNC password and SSH key are made for this run.
3. QEMU boots a copy of the image (KVM, 4 vCPU, 4 GiB RAM, a 25 GiB disk, as Rocket's desktop profile sets
   them). The datasource is Rocket's own: NoCloud over the network, with the seed served from the runner at
   `10.0.2.2` (QEMU's host address). The seed server listens on loopback only.
4. The workflow waits for `cloud-init status --wait`. It reads the status and `/run/cloud-init/result.json`,
   and **fails on any cloud-init error, including recoverable (degraded) errors**.
5. `scripts/guest-verify.sh` checks that the services are active, no unit has failed, X answers on `:0`,
   AT-SPI runs, Docker answers, a browser and CUA Driver are installed, and the look files are in place.
6. `scripts/guest-sanitize.sh` removes the build's SSH key, VNC password, cloud-init state, SSH host keys,
   machine ID, logs and caches. It then scans the disk for the throwaway secrets. It shuts the guest down.
7. The disk is converted to a flattened qcow2 with compressed clusters, and `qemu-img check` runs on it.
8. `scripts/verify-boot.sh` boots a throwaway overlay of the finished image to check that it boots, that
   SSH host keys are regenerated, that cloud-init finishes with no errors, and that the services start on boot.
9. The release has the image (split if it is over 1900 MiB), `SHA256SUMS`, `user-data.redacted.yaml`,
   `installed-packages.txt.gz` and `build-info.txt`.

### Rebuild

With the GitHub CLI:

```
gh workflow run build-desktop-image.yml -R darkness22s/rocket-ubuntu-desktop-image \
  -f rocket_ref=a8dfb281831bea855bbd6048acbf2caa35a02207 -f publish=true
```

By hand (Linux x86_64 with `/dev/kvm`, `qemu-system-x86`, `qemu-utils`, `ubuntu-keyring`, `gpgv`, Node 18+):

```
git clone https://github.com/darkness22s/rocket rocket && git -C rocket checkout a8dfb281831bea855bbd6048acbf2caa35a02207
W=$PWD/build && mkdir -p $W
bash scripts/fetch-base.sh $W/base
ssh-keygen -q -t ed25519 -N '' -C rocket-image-build -f $W/id_ed25519
node scripts/make-seed.js rocket/src $W $W/id_ed25519.pub
qemu-img create -f qcow2 -F qcow2 -b $W/base/noble-server-cloudimg-amd64.img $W/build.qcow2 25G
bash scripts/boot.sh $W/build.qcow2 $W/seedroot rocket-image-build $W
# then follow the steps in .github/workflows/build-desktop-image.yml, in order
```

Builds are not byte-for-byte reproducible. The Ubuntu image URL points at `current`, and the cua.ai installer,
Google's Chrome package and the apt archive change over time. The release records the base image's sha256, the
Rocket commit, the package list and the Ubuntu build info, so each build can be traced.

## Using the image with Rocket

Rocket creates each VM as an overlay on a base image. The base file is named `noble-server-cloudimg-amd64.img`
in Rocket's `images` data folder. If that file is already there, Rocket uses it **without checking its
checksum**. So check the sha256 in `SHA256SUMS` first, then place the joined file under that name. This
image has not been tested with `rocket create --profile desktop` on a Rocket host. The CI boot test uses the
same datasource and seed, but not Rocket's own host code.

## Limits

- The image is not signed. Trust comes from the SHA256 checksums in the release and from the public build log.
- The CUA Driver installer and its second script (`_install-rust.sh`) are fetched from cua.ai at build time
  and are not pinned to a version or hash.
- The build does not test the desktop with a screen-level check or GUI automation. It checks services, the
  X display, AT-SPI, Docker and the installed files.
