#!/bin/bash
# Builds Sheptune and installs it into /Applications, replacing any earlier copy.
# Safe to run again after `git pull` to update.
set -euo pipefail
cd "$(dirname "$0")/.."

# Local signing certificate, so macOS keeps the permissions across updates. Does nothing
# when the certificate already exists.
scripts/make-cert.sh
scripts/bundle.sh

pkill -x Sheptune 2>/dev/null || true
sleep 1
rm -rf /Applications/Sheptune.app
cp -R build/Sheptune.app /Applications/
open /Applications/Sheptune.app
echo "Installed /Applications/Sheptune.app and opened it."
