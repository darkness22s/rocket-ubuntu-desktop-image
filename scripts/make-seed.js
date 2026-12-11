'use strict';
// Builds the cloud-init user-data for the desktop image build, using Rocket's own seed.js (desktop profile).
//
// usage: node make-seed.js <rocket src dir> <work dir> <ssh public key file>
//
// Writes, all under <work dir>:
//   seedroot/seed/rocket-image-build/user-data  the boot-time user-data, with secrets. Served on 127.0.0.1 only.
//   seedroot/seed/rocket-image-build/meta-data instance-id = VM name, the same scheme as Rocket's server.js.
//   vnc-password.txt                           this build's throwaway VNC password (mode 0600). Never published.
//   user-data.redacted.yaml                    the published copy: the two per-build values become placeholders.
//
// The VNC password is generated the way Rocket's vm.js create() does it. It is random per run, so nothing
// secret is ever committed to this repository.

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const [srcDir, workDir, pubKeyFile] = process.argv.slice(2);
if (!srcDir || !workDir || !pubKeyFile) {
  console.error('usage: make-seed.js <rocket src dir> <work dir> <ssh public key file>');
  process.exit(2);
}

const seed = require(path.resolve(srcDir, 'seed.js'));
const NAME = 'rocket-image-build';

const desktop = seed.PROFILES.desktop;
if (!desktop || desktop.base !== 'ubuntu') {
  throw new Error('the desktop profile is missing or is not an ubuntu profile in this Rocket commit');
}

const sshPublicKey = fs.readFileSync(pubKeyFile, 'utf8').trim();
if (!/^ssh-ed25519 [A-Za-z0-9+/=]+( .*)?$/.test(sshPublicKey)) {
  throw new Error('expected one ssh-ed25519 public key');
}
const vncPassword = crypto.randomBytes(12).toString('base64url');

const userData = seed.userData({ name: NAME, profile: 'desktop', sshPublicKey, vncPassword });
if (!userData.startsWith('#cloud-config\n')) throw new Error('user-data does not start with #cloud-config');

const seedDir = path.join(workDir, 'seedroot', 'seed', NAME);
fs.mkdirSync(seedDir, { recursive: true });
fs.writeFileSync(path.join(seedDir, 'user-data'), userData, { mode: 0o600 });
fs.writeFileSync(path.join(seedDir, 'meta-data'), `instance-id: ${NAME}\nlocal-hostname: ${NAME}\n`);
fs.writeFileSync(path.join(workDir, 'vnc-password.txt'), `${vncPassword}\n`, { mode: 0o600 });

const redacted = userData
  .split(vncPassword).join('<VNC_PASSWORD>')
  .split(sshPublicKey).join('<SSH_PUBLIC_KEY>');
if (redacted.includes(vncPassword) || redacted.includes(sshPublicKey)) {
  throw new Error('redaction left a per-build value in the published user-data');
}
fs.writeFileSync(path.join(workDir, 'user-data.redacted.yaml'), redacted);

console.log(`user-data: ${userData.length} bytes from Rocket seed.js (desktop profile); secrets kept in the work dir`);
