#!/bin/bash
# Creates a self-signed code-signing certificate named "Sheptune Dev" in your login keychain.
# Run once. It exists only so rebuilt copies of the app keep the same identity, which is what
# macOS uses to remember the Accessibility permission. The certificate is not trusted for
# anything else and never leaves this Mac.
set -euo pipefail

IDENTITY="Sheptune Dev"
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    echo "\"$IDENTITY\" already exists; nothing to do."
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PASS="$(uuidgen)"

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" \
    -subj "/CN=$IDENTITY" \
    -addext "basicConstraints=critical,CA:false" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null

# -legacy keeps the file readable by the macOS keychain when OpenSSL 3 is installed.
LEGACY=""
openssl pkcs12 -help 2>&1 | grep -q -- "-legacy" && LEGACY="-legacy"
openssl pkcs12 -export $LEGACY -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$IDENTITY" -out "$WORK/identity.p12" -passout "pass:$PASS"

security import "$WORK/identity.p12" -k "$HOME/Library/Keychains/login.keychain-db" \
    -P "$PASS" -T /usr/bin/codesign

echo "Created \"$IDENTITY\". Now run scripts/bundle.sh."
echo "The first time it signs, macOS asks to let codesign use the key: choose Always Allow."
